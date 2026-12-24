-- Session: the message protocol, the host role and the player role.
--
-- Every addon is a player. The player who opens a table is also its host:
-- the host runs the Engine, deals, and broadcasts the public table state.
-- The host is also a player at its own table and receives its own
-- messages through a local loopback.
--
-- Messages (fields joined with "^"):
--   Q                      anyone -> group     who is hosting?
--   T^sb^bb^stack^max^n^scope^rebuys  host -> group/guild  a table is open
--     (rebuys: -1 unlimited, 0 off, N per player; then two more fields:
--     tournament minutes per blind level or 0, and 1 once it has started)
--
-- A table is either a group table (party or raid channel) or a guild table
-- (guild channel). Whispers carry everything private either way.
--   J^version / L / B      player -> host      join / leave / rebuy
--   B^t                    player -> host      top up a short stack
--   S^1 / S^0              player -> host      sit out from next hand / back
--   E^n^target             player -> host      emote n: 1-16 a reaction over my seat,
--                                              17-24 something thrown at target
--   O^name^n^target        host   -> group     name shows emote n (thrown at target)
--   V^hand                 player -> host      show my cards (after the hand)
--   P^hand^name            host   -> group     name chose to show their cards
--   G^1 / G^0              player -> host      muck my losing hands / show them
--   N                      watcher -> host     send me the table as it stands
--   K^hand^seed            player -> host      my random seed for this hand
--   A^hand^kind^amount     player -> host      fold / check / call / raise
--   U^...                  host   -> group     public table state (seats are
--                          name:chips:rebuys:flags:place; the last field is
--                          the tournament "minutes:level:seconds left")
--   H^hand^commit          host   -> group     new hand, sha256 of the secret
--   D^hand^order^seeds     host   -> group     seat order and seeds used
--   C^hand^cards           host   -> player    your hole cards (two, or four in Omaha)
--   R^hand^secret^winners^shown^wait^s  host -> group  reveal after the hand
--                          (wait: seconds until the next deal; s: there was
--                          a showdown, even if only the winner showed)
--   W^name^version         host   -> player    welcome: your seat name
--   M^text                 host   -> player    error message for you
--   X                      host   -> group     table closed

local _, ns = ...
local Engine, Cards = ns.Engine, ns.Cards

local Session = {}
Session.__index = Session
ns.Session = Session

Session.SEED_WAIT = 2.5      -- seconds the host waits for players' seeds
Session.NEXT_HAND = 7        -- seconds between hands when everyone folded
Session.SHOWDOWN_WAIT = 14   -- after a showdown: time to see what won,
                             -- plus a second for each card still to run out
Session.TABLE_TTL = 30       -- seconds a discovered table stays listed
-- The host picks how long the table rests between hands:
-- { after everyone folded, after a showdown }.
Session.CLOSE_AFTER = 30     -- a finished game's table closes this long after the winner is named
Session.PACES = { fast = { 4, 9 }, normal = { 7, 14 }, slow = { 10, 20 } }
Session.PACE_ORDER = { "fast", "normal", "slow" }
Session.AFK_TIMEOUTS = 2     -- turns missed in a row before you're sat out
Session.EMOTES = 16          -- reactions shown by your own seat
Session.THROWS = 8           -- things thrown at another player (ids 17 to 24)
Session.THROW_NAMES = { "a tomato", "a snowball", "a rose", "a mug of ale", "a fish", "a cream pie",
    "a sack of gold", "a firework" }
Session.EMOTE_EVERY = 2      -- seconds between one player's emotes
Session.INVITE_EVERY = 30    -- seconds between invite lines in chat

-- Versions look like 1.6.7 or 1.6.7-dev2 (a dev build comes before its
-- release). Returns -1, 0 or 1; nil when either can't be read.
function Session.CompareVersions(a, b)
    local function key(v)
        local x, y, z, rest = tostring(v or ""):match("^(%d+)%.(%d+)%.(%d+)(.*)$")
        if not x then return end
        -- any suffix (-dev2, -rc1) marks a build from before that release
        local dev = rest:match("^%-%a+(%d*)$")
        if rest ~= "" and not dev then return end
        return { tonumber(x), tonumber(y), tonumber(z), rest == "" and 1 or 0, tonumber(dev) or 0 }
    end
    local ka, kb = key(a), key(b)
    if not ka or not kb then return end
    for i = 1, 5 do
        if ka[i] ~= kb[i] then return ka[i] < kb[i] and -1 or 1 end
    end
    return 0
end

local SEP = "^"

local function split(str, sep)
    local out, pos = {}, 1
    while true do
        local i = str:find(sep, pos, true)
        if not i then out[#out + 1] = str:sub(pos) break end
        out[#out + 1] = str:sub(pos, i - 1)
        pos = i + 1
    end
    return out
end
Session.split = split

local function join(...)
    local t = { ... }
    for i = 1, select("#", ...) do t[i] = tostring(t[i] == nil and "" or t[i]) end
    return table.concat(t, SEP)
end

-- env: { net = {Broadcast, Whisper, Me, InGroupWith}, now = fn, after = fn(sec, cb),
--        random = fn() -> hex string, onChange = fn(session, what), settings = table }
function Session.New(env)
    local s = setmetatable({}, Session)
    s.env = env
    s.me = env.net.Me()
    s.tables = {}
    s.log = {}
    s:ResetTable()
    return s
end

function Session:ResetTable()
    self.host = nil          -- host of the table we sit at (may be me)
    self.pendingHost = nil
    self.isHost = false
    self.engine = nil
    self.view = nil          -- last public state
    self.hand = nil          -- my view of the current hand
    self.lastHand = nil      -- the finished hand, kept for display
    self.paused = false
    self.nextHandPending = nil
    self.versionTold = nil
    self.spectating = nil    -- watching a table without a seat
    self.champSaid = nil
    self.tableKOs, self.tourneyCounted = nil, nil
    self.practice, self.bots = nil, nil
    self.migrating, self.pinged, self.watchdog, self.handover = nil, nil, nil, nil
    self.dealSoon, self.hostVersion, self.oldEmoteTold = nil, nil, nil
    self.closing = nil       -- { champ=, at= } once the game is won and the table is about to close
    self.timeouts = {}       -- host: turns each player has missed in a row
    self.versionSeen = {}    -- host: players already told about a version gap
    self.clientVer = {}      -- host: the Hold'em version of each player and watcher
    self.fullOnly, self.hostBase, self.baseU, self.resyncAt = nil, nil, nil, nil
    self.timerKey, self.deadline = nil, nil
    self.scope = "group"     -- "group" or "guild"
    self.me = self.env.net.Me()   -- the host may tell us how it spells our name
end

function Session:Changed(what, data)
    if self.env.onChange then self.env.onChange(self, what, data) end
end

-- Writes the held "X wins" lines of a finished hand into the log, once.
function Session:FlushWinLog(no)
    local h = self.hand
    if not h or (no and h.no ~= no) or not h.winLines then return end
    local lines = h.winLines
    h.winLines = nil
    for _, l in ipairs(lines) do self:Log(l) end
    local ids = h.achLater
    h.achLater = nil
    if ids then self:Unlocked(ids) end
end

function Session:Log(text)
    if not text or text == "" then return end
    table.insert(self.log, text)
    if #self.log > 60 then table.remove(self.log, 1) end
    self:Changed("log")
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

function Session:HostBroadcast(msg)
    if not self.practice then self.env.net.Broadcast(msg, self.scope) end      -- a practice table is private
    self:OnPlayerMessage(msg, self.me)       -- loopback for the host's own seat
end

function Session:HostSendTo(name, msg)
    if self.bots and self.bots[name] then return end        -- computer players have no addon to tell
    if name == self.me then
        self:OnPlayerMessage(msg, self.me)
    else
        self.env.net.Whisper(name, msg)
    end
end

function Session:SendToHost(msg)
    local host = self.host or self.pendingHost
    if not host then return end
    if host == self.me then
        self:OnHostMessage(msg, self.me)
    else
        self.env.net.Whisper(host, msg)
    end
end

function Session:Same(a, b)
    local net = self.env.net
    if net.SameName then return net.SameName(a, b) end
    return a == b
end

function Session:IsMe(name)
    local net = self.env.net
    if net.IsMe then return net.IsMe(name) end
    return name == self.me
end

function Session:OnMessage(body, sender, isWhisper)
    if not isWhisper and self:IsMe(sender) then return end   -- our own broadcast echo
    local kind = body:sub(1, 1)
    if kind == "F" then return self:OnBoardMessage(body, sender) end     -- guild leaderboard
    if kind == "Q" or kind == "J" or kind == "L" or kind == "B" or kind == "K" or kind == "A" or kind == "Y" or kind == "S" or kind == "E"
        or kind == "V" or kind == "G" or kind == "N" then
        if self.isHost then self:OnHostMessage(body, sender) end
    else
        self:OnPlayerMessage(body, sender)
    end
end

---------------------------------------------------------------------------
-- Host role
---------------------------------------------------------------------------

function Session:OpenTable(opts)
    if self.host then return false, "You are already at a table." end
    self.engine = Engine.New(opts)
    self.history, self.stats = {}, {}
    self.engine:AddPlayer(self.me)
    self.isHost, self.host = true, self.me
    self.turnTime = opts.turnTime or 45
    self.theme = opts.theme or "tavern"
    self.scope = opts.scope == "guild" and "guild" or "group"
    self.pace = Session.PACES[opts.pace] and opts.pace or "normal"
    self.levelStart = nil
    self.engine.seats[1].muck = self.muckPref and true or nil
    if opts.practice then
        -- Practice: a private table against computer players. Nothing is
        -- sent to anyone and nothing counts towards the lifetime record.
        self.practice, self.bots, self.scope = true, {}, "group"
        self.pace = "fast"      -- nobody to wait for
        local n = math.max(1, math.min(self.engine.maxSeats - 1, tonumber(opts.bots) or 3))
        for i = 1, n do
            local bot = Session.BOTS[i]
            if self.engine:AddPlayer(bot.name) then self.bots[bot.name] = bot end
        end
        self:BroadcastState("Practice table opened. Nothing here counts towards your record.")
        if self.engine.tourney == 0 then
            local e = self.engine
            self.env.after(2, function()
                if self.isHost and self.engine == e and not e.hand and e:CanStart() then self:StartHand() end
            end)
        end
        return true
    end
    self:AdvertiseTable()
    self:BroadcastState(self.me .. " opened a table.")
    return true
end

function Session:AdvertiseTable(target)
    if self.practice then return end
    local e = self.engine
    local msg = join("T", e.sb, e.bb, e.stack, e.maxSeats, #e.seats, self.scope, e.rebuys,
        e.tourney, (e.tourney > 0 and e.handNo > 0) and 1 or 0, e.game == "omaha" and "o" or "")
    if target then self.env.net.Whisper(target, msg) else self.env.net.Broadcast(msg, self.scope) end
end

function Session:CloseTable()
    if not self.isHost then return end
    self.env.net.Broadcast("X", self.scope)
    if self.env.save then self.env.save(nil) end
    self:ResetTable()
    self:Log("You closed the table.")
    self:Changed("table")
end

function Session:EncodeState(event)
    local st = self.engine:PublicState()
    local seats = {}
    for _, s in ipairs(self.engine.seats) do
        seats[#seats + 1] = s.name .. ":" .. s.chips .. ":" .. (s.rebuys or 0) .. ":"
            .. (s.away and "a" or "") .. (s.topup and "t" or "") .. ":" .. (s.place or "")
    end
    local players = {}
    for _, p in ipairs(st.players or {}) do
        players[#players + 1] = table.concat({ p.name, p.bet,
            (p.folded and "f" or "") .. (p.allin and "a" or "") .. (p.noRaise and "n" or ""), p.last or "",
            p.total or 0 }, ":")       -- total: chips in the pot this hand, for a new host to hand back
    end
    local timeLeft = ""
    if st.toAct and self.deadline then
        timeLeft = math.max(0, math.floor(self.deadline - self.env.now() + 0.5))
    end
    return join("U", st.handNo, st.sb, st.bb, self.engine.stack, st.button, st.street,
        st.board, st.pot, st.currentBet, st.minRaise, st.toAct, timeLeft,
        table.concat(seats, ";"), table.concat(players, ";"), event,
        self.engine.maxSeats, self.paused and "p" or "", self.theme or "", self.scope, self.engine.rebuys,
        self:TourneyField(), self:ClosingField(),
        (st.pots and #st.pots > 1) and table.concat(st.pots, ",") or "",
        -- what a new host needs to carry the table on: turn time, pace, base blinds
        table.concat({ self.turnTime or 45, self.pace or "normal", self.engine.baseSb or self.engine.sb,
            self.engine.baseBb or self.engine.bb }, ":"),
        self.engine.game == "omaha" and "o" or "")
end

-- "seconds left:winner" while a finished game counts down to closing.
function Session:ClosingField()
    local c = self.closing
    if not c or not c.at then return "" end
    return math.max(0, math.floor(c.at - self.env.now() + 0.5)) .. ":" .. c.champ
end

-- Host: the one player left with chips, when nobody else can come back in.
-- A tournament has its champion; a cash game ends this way only when the
-- others are out of chips and out of rebuys (never with unlimited rebuys).
function Session:LastStanding()
    local e = self.engine
    if not e or e.handNo == 0 then return end
    if e.hand and e.hand.street < Engine.DONE then return end
    if e.tourney > 0 then return e:Champion() end
    if e.rebuys < 0 or #e.seats < 2 then return end
    local left
    for _, s in ipairs(e.seats) do
        if s.chips > 0 then
            if left then return end
            left = s
        elseif e.rebuys > 0 and (s.rebuys or 0) < e.rebuys then
            return
        end
    end
    return left and left.name
end

---------------------------------------------------------------------------
-- Host migration: the table outlives its host
--
-- Every player has the public state, so when the host leaves or drops out
-- the next seated player rebuilds the table from it and carries on. A hand
-- that was being played is called off and its bets handed back: its deck
-- was sealed by the old host and nobody else can (or should) know it.
---------------------------------------------------------------------------

Session.WATCHDOG_EVERY = 5      -- seconds between checks that the host is still there
Session.HOST_SILENT = 20        -- a turn's deadline passed this long ago with no word
Session.HOST_PING_WAIT = 8      -- how long the host has to answer when asked
Session.TAKEOVER_STEP = 6       -- each later candidate waits this much longer
Session.MIGRATE_GIVE_UP = 60

function Session:HostOnline(name)
    local net = self.env.net
    if net.HostOnline then return net.HostOnline(name, self.scope) end
    return self:Reachable(name)
end

-- Player: keep an eye on the host. If the game has plainly stalled, ask
-- for the state; no answer means the host is gone.
function Session:ArmWatchdog()
    if self.watchdog or self.isHost then return end
    local token = {}
    self.watchdog = token
    local function check()
        if self.watchdog ~= token or self.isHost or not self.host then
            if self.watchdog == token then self.watchdog = nil end
            return
        end
        self.env.after(Session.WATCHDOG_EVERY, check)
        local v, now = self.view, self.env.now()
        if not v or self.migrating or v.paused or v.closing then return end
        if self.pinged then
            if now - self.pinged >= Session.HOST_PING_WAIT then self:HostLost("silent") end
            return
        end
        local stalled = false
        local inHand = v.street and v.street >= 0 and v.street < Engine.DONE
        if inHand and v.toAct and v.timeLeft then
            stalled = now > v.receivedAt + v.timeLeft + Session.HOST_SILENT
        elseif inHand then
            stalled = now > v.receivedAt + 60
        end
        if stalled then
            self.pinged = now
            self:SendToHost(join("N", self.env.version))
        end
    end
    self.env.after(Session.WATCHDOG_EVERY, check)
end

-- Player: the host is gone. The seated players take over in seat order,
-- each waiting a little longer than the one before.
-- Who may take a lost host's table, in seat order. Kept for a while after
-- the hand-over so that two take-overs at once can be settled.
function Session:HandoverOrder(old)
    local order = {}
    for _, seat in ipairs(self.view and self.view.seats or {}) do
        if not self:Same(seat.name, old) then order[#order + 1] = seat.name end
    end
    return { old = old, order = order, at = self.env.now() }
end

function Session:HostLost(reason)
    if self.isHost or not self.host or self.migrating then return end
    local v, old = self.view, self.host
    -- An older host's table can't be carried on: its state lacks the bets
    -- and settings a new host needs, so it closes as it always did.
    if not v or not v.cfg then
        self:ResetTable()
        self:Log("The host is gone, so the table closed.")
        self:Changed("table")
        return
    end
    self.migrating = { old = old, at = self.env.now() }
    local rank, k = nil, 0
    for _, seat in ipairs(v.seats) do
        if not self:Same(seat.name, old) then
            k = k + 1
            if seat.name == self.me then rank = k end
        end
    end
    self:Log(reason == "handover" and (old .. " left. Passing the table to the next player...")
        or ("Lost the host (" .. old .. "). Passing the table to the next player..."))
    self:Changed("table")
    local mig = self.migrating
    if rank and not self.spectating then
        local delay = (reason == "handover" and 1 or 3) + (rank - 1) * Session.TAKEOVER_STEP
        self.env.after(delay, function()
            if self.migrating == mig and self.host == old then self:TakeOver() end
        end)
    end
    self.env.after(Session.MIGRATE_GIVE_UP, function()
        if self.migrating ~= mig then return end
        self:ResetTable()
        self:Log("Nobody could take the table over, so it closed.")
        self:Changed("table")
    end)
end

-- Player: become the host of the table I am sitting at, from what the
-- old host last told everyone.
function Session:TakeOver()
    local v, mig = self.view, self.migrating
    if not v or not mig or self.isHost then return false end
    local old = mig.old
    local cut = v.street ~= nil and v.street >= 0 and v.street < Engine.DONE
    local back = {}
    if cut then for _, p in ipairs(v.players or {}) do back[p.name] = p.total or 0 end end
    local seats, button = {}, 0
    for _, seat in ipairs(v.seats) do
        if not self:Same(seat.name, old) then
            seats[#seats + 1] = { name = seat.name, chips = seat.chips + (back[seat.name] or 0), rebuys = seat.rebuys,
                away = seat.away, place = seat.place }
            if seat.name == v.button then button = #seats end
        end
    end
    local cfg = v.cfg or {}
    local save = {
        opts = { sb = cfg.sb or v.sb, bb = cfg.bb or v.bb, stack = v.stack, maxSeats = v.maxSeats, rebuys = v.rebuys,
            tourney = v.tourney and v.tourney.minutes or 0, turnTime = cfg.turnTime or 45, theme = v.theme,
            scope = self.scope, pace = cfg.pace or "normal", game = v.game },
        seats = seats, button = button, handNo = v.handNo, level = v.tourney and v.tourney.level or 1,
    }
    if v.tourney and v.handNo > 0 then
        local left = math.max(0, v.tourney.left - (self.env.now() - v.receivedAt))
        save.levelElapsed = math.max(0, v.tourney.minutes * 60 - left)
    end
    local history, stats, scope = self.history, self.stats, self.scope
    local ho = self:HandoverOrder(old)
    self:ResetTable()
    self.scope, self.handover = scope, ho
    if not self:RestoreTable(save, { old = old, cut = cut }) then
        self:Log("Could not take the table over, so it closed.")
        self:Changed("table")
        return false
    end
    self.history, self.stats = history or {}, stats or {}
    self:Changed("table")
    return true
end

---------------------------------------------------------------------------
-- Practice mode: computer players
---------------------------------------------------------------------------

-- loose: how light they call; bold: how often they bet and bluff.
Session.BOTS = {
    { name = "Grukka", loose = 0.7, bold = 0.6, art = "Ks" },
    { name = "Lunaria", loose = 0.3, bold = 0.3, art = "Qh" },
    { name = "Dorgrim", loose = 0.5, bold = 0.2, art = "Kc" },
    { name = "Zanjira", loose = 0.6, bold = 0.5, art = "Jd" },
    { name = "Brakka", loose = 0.4, bold = 0.7, art = "Kd" },
}
Session.BOT_THINK = { 0.9, 2.2 }       -- seconds a computer player takes

-- How good the bot's hand looks, 0..1. A rule of thumb, not a solver.
-- Omaha: four cards, and made hands run much bigger, so one pair is
-- nearly nothing and only the top of each kind of hand is strong.
local function OmahaStrength(c, b)
    if #b == 0 then
        local s, suits, ranks = 0, {}, {}
        for _, x in ipairs(c) do
            local r, su = Cards.Rank(x), Cards.Suit(x)
            s = s + r / 110
            suits[su] = (suits[su] or 0) + 1
            ranks[r] = (ranks[r] or 0) + 1
        end
        for _, n in pairs(suits) do if n == 2 then s = s + 0.07 elseif n >= 3 then s = s + 0.02 end end
        for r, n in pairs(ranks) do
            if n == 2 then s = s + 0.05 + r / 90 elseif n >= 3 then s = s - 0.08 end
            if ranks[r + 1] then s = s + 0.035 end
        end
        return math.max(0.05, math.min(0.95, s))
    end
    local _, cat, five = Cards.BestOf(c, b)
    local s = ({ 0.08, 0.2, 0.42, 0.56, 0.7, 0.76, 0.9, 0.97, 0.99 })[cat] or 0.1
    if cat == 6 then        -- a flush: how high is mine?
        local top = 0
        for _, x in ipairs(c) do
            if Cards.Suit(x) == Cards.Suit(five[3]) then top = math.max(top, Cards.Rank(x)) end
        end
        s = 0.62 + (top - 2) / 12 * 0.26
    end
    if #b < 5 and cat < 5 then
        -- two of my suit and two on the table: a draw worth staying for
        local mine, table_ = {}, {}
        for _, x in ipairs(c) do local su = Cards.Suit(x) mine[su] = (mine[su] or 0) + 1 end
        for _, x in ipairs(b) do local su = Cards.Suit(x) table_[su] = (table_[su] or 0) + 1 end
        for su, n in pairs(mine) do if n >= 2 and table_[su] == 2 then s = s + 0.14 end end
    end
    return math.min(1, s)
end

function Session.BotStrength(hole, board)
    local c = Cards.Split(hole)
    if #c == 4 then return OmahaStrength(c, Cards.Split(board or "")) end
    local r1, r2 = Cards.Rank(c[1]), Cards.Rank(c[2])
    if r1 < r2 then r1, r2 = r2, r1 end
    local suited = Cards.Suit(c[1]) == Cards.Suit(c[2])
    local b = Cards.Split(board or "")
    if #b == 0 then
        if r1 == r2 then return math.min(1, 0.5 + r1 / 28) end
        local s = (r1 + r2) / 40
        if suited then s = s + 0.06 end
        if r1 - r2 <= 2 then s = s + 0.04 end
        if r1 == 14 then s = s + 0.08 end
        return math.min(0.95, s)
    end
    local all = { c[1], c[2] }
    for _, x in ipairs(b) do all[#all + 1] = x end
    local _, cat, five = Cards.Best(all)
    local _, boardCat = nil, 0
    if #b >= 5 then _, boardCat = Cards.Best(b) end
    local mine = false      -- does the made hand use one of my cards?
    for _, x in ipairs(five) do if x == c[1] or x == c[2] then mine = true end end
    local s
    if cat >= 7 then s = 0.95
    elseif cat == 6 then s = 0.87
    elseif cat == 5 then s = 0.82
    elseif cat == 4 then s = 0.75
    elseif cat == 3 then s = 0.62
    elseif cat == 2 then
        local top = 0
        for _, x in ipairs(b) do top = math.max(top, Cards.Rank(x)) end
        local pairRank = 0
        if r1 == r2 then pairRank = r1 else
            for _, x in ipairs(b) do
                local r = Cards.Rank(x)
                if r == r1 or r == r2 then pairRank = math.max(pairRank, r) end
            end
        end
        if pairRank == 0 then s = 0.22                  -- the pair is on the board
        elseif pairRank >= top then s = 0.55
        else s = 0.36 + pairRank / 100 end
    else
        s = 0.12 + (r1 >= 13 and 0.06 or 0)
    end
    if cat >= 3 and (not mine or cat == boardCat) then s = math.min(s, 0.3) end   -- playing the board
    if #b < 5 and cat < 5 then
        -- four to a flush is worth chasing
        local suits = {}
        for _, x in ipairs(all) do local su = Cards.Suit(x) suits[su] = (suits[su] or 0) + 1 end
        for _, n in pairs(suits) do if n == 4 then s = s + 0.12 end end
    end
    return math.min(1, s)
end

-- What a computer player does: returns kind ("fold", "call", "check",
-- "raise") and the amount to raise to. rnd is a function giving 0..1.
function Session.BotDecide(bot, o, s, pot, bb, stack, rnd)
    local function raiseTo(frac)
        local to = math.floor((o.bet or (o.maxTo - stack)) + o.call + pot * frac + 0.5)     -- my bet so far + call + a share of the pot
        to = math.max(o.minTo, math.min(o.maxTo, to))
        return "raise", to
    end
    if o.check then
        if o.canRaise and (s > 0.62 or rnd() < bot.bold * 0.18) then return raiseTo(0.5 + rnd() * 0.25) end
        return "check"
    end
    local odds = o.call / (pot + o.call)
    local need = odds + 0.14 - bot.loose * 0.12
    if o.call > stack * 0.4 then need = math.max(need, 0.62 - bot.loose * 0.1) end       -- a big call needs a real hand
    if s > 0.8 and o.canRaise and rnd() < 0.35 + bot.bold * 0.4 then return raiseTo(0.6 + rnd() * 0.3) end
    if s >= need or (o.call <= bb and s > 0.25) then return "call" end
    return "fold"
end

-- Host: if it is a computer player's turn, it acts after a short think.
function Session:BotTurn(key)
    if not self.bots then return end
    local e = self.engine
    local h = e.hand
    local p = h.order[h.toAct]
    local bot = p and self.bots[p.name]
    if not bot then return end
    local rnd = self.env.rnd or math.random
    local think = Session.BOT_THINK[1] + rnd() * (Session.BOT_THINK[2] - Session.BOT_THINK[1])
    self.env.after(think, function()
        if not self.isHost or self.engine ~= e or e.hand ~= h then return end
        local o = e:Options()
        if not o or o.name ~= p.name then return end
        if (h.no .. ":" .. h.toAct .. ":" .. h.street .. ":" .. h.currentBet) ~= key then return end
        local s = Session.BotStrength(p.hole, h.board)
        local kind, amount = Session.BotDecide(bot, o, s, e:Pot(), e.bb, p.seat.chips, rnd)
        if kind == "check" or kind == "call" then
            kind = o.check and "check" or "call"
        end
        if not self:HostAct(p.name, kind, amount) then
            self:HostAct(p.name, o.check and "check" or "fold")
        end
    end)
end

-- Host, between hands: a computer player out of chips buys back in when
-- the table allows it, and one with chips sometimes reacts to the hand.
function Session:BotUpkeep()
    if not self.bots then return end
    local e = self.engine
    local rnd = self.env.rnd or math.random
    local h = e.hand
    for _, p in ipairs(h and h.order or {}) do
        if self.bots[p.name] and rnd() < 0.3 then
            local id
            if (p.won or 0) >= 10 * e.bb then id = ({ 2, 9, 16, 1 })[1 + math.floor(rnd() * 4) % 4]
            elseif p.seat and p.seat.chips == 0 then id = ({ 4, 5, 8 })[1 + math.floor(rnd() * 3) % 3] end
            if id then self:HostBroadcast(join("O", p.name, id, "")) end
        end
    end
    for _, seat in ipairs(e.seats) do
        if self.bots[seat.name] and seat.chips == 0 and e.tourney == 0 then
            if e:Rebuy(seat.name) then self:BroadcastState(seat.name .. " buys back in.") end
        end
    end
end

-- Host, optional: a big moment at the table is told in guild (or group)
-- chat, once the hand has been seen. At most one line a minute.
Session.HIGHLIGHT_EVERY = 60
Session.HUGE_POT_BB = 100
function Session:Highlight(h)
    local best
    for _, p in ipairs(h.order) do
        if (p.won or 0) > 0 then
            local rank, text = 0, nil
            if not h.results.uncontested and p.hole then
                local score, cat, five = Cards.BestOf(p.hole, h.fullBoard)
                local royal = false
                if cat == 9 then
                    local hasA, hasK = false, false
                    for _, c in ipairs(five) do
                        if c:sub(1, 1) == "A" then hasA = true elseif c:sub(1, 1) == "K" then hasK = true end
                    end
                    royal = hasA and hasK
                end
                if royal then rank, text = 4, "hit a ROYAL FLUSH"
                elseif cat == 9 then rank, text = 3, "hit a straight flush"
                elseif cat == 8 then rank, text = 2, "hit four of a kind" end
            end
            if rank == 0 and p.won >= Session.HUGE_POT_BB * self.engine.bb then
                rank, text = 1, "won a huge pot of " .. p.won .. " chips"
            end
            if text and (not best or rank > best.rank) then best = { rank = rank, name = p.name, text = text } end
        end
    end
    return best
end

function Session:PostHighlights(h, showdown, hold)
    if self.practice then return end
    if not (self.env.highlights and self.env.highlights()) or not self.env.net.Chat then return end
    local hl = self:Highlight(h)
    if not hl then return end
    local now = self.env.now()
    if self.lastHighlight and now - self.lastHighlight < Session.HIGHLIGHT_EVERY then return end
    self.lastHighlight = now
    local e = self.engine
    local line = "[Hold'em] " .. hl.name .. " " .. hl.text .. " at " .. self.me .. "'s table!"
    self.env.after(hold or 0, function()
        if self.isHost and self.engine == e then self.env.net.Chat(line, self.scope) end
    end)
end

-- Host: once a close has begun, is it still true that nobody but the
-- winner can play on? (Losers leaving doesn't change that; a new player
-- sitting down at a cash table does.)
function Session:OnlyOneLeft(name)
    local e = self.engine
    if not e then return false end
    if e.tourney > 0 then return e:Champion() == name end
    for _, s in ipairs(e.seats) do
        if s.name ~= name and (s.chips > 0 or e.rebuys < 0 or (e.rebuys > 0 and (s.rebuys or 0) < e.rebuys)) then
            return false
        end
    end
    local _, seat = e:FindSeat(name)
    return seat ~= nil and seat.chips > 0
end

-- Host: the game is won. After `hold` seconds (time for the last showdown
-- to be seen) everyone is told, and the table closes CLOSE_AFTER later.
function Session:StartClosing(name, hold, text)
    if not self.isHost or self.closing then return end
    local e = self.engine
    local c = { champ = name }
    self.closing = c
    local function go()
        if not self.isHost or self.engine ~= e or self.closing ~= c then return end
        if not self:OnlyOneLeft(name) then self.closing = nil return end
        c.at = self.env.now() + Session.CLOSE_AFTER
        local line = ("The table closes in %d seconds."):format(Session.CLOSE_AFTER)
        if e.tourney <= 0 then line = name .. " is the last player with chips and wins the game! " .. line end
        self:BroadcastState(((text and text ~= "") and (text .. " ") or "") .. line)
        self.env.after(Session.CLOSE_AFTER, function()
            if not self.isHost or self.engine ~= e or self.closing ~= c then return end
            if not self:OnlyOneLeft(name) then
                -- someone new sat down in a cash game: play on
                self.closing = nil
                self:BroadcastState("")
                return
            end
            self:CloseTable()
        end)
    end
    if hold and hold > 0 then self.env.after(hold, go) else go() end
end

-- Tournament part of the state: "minutes:level:seconds left in the level".
function Session:TourneyField()
    local e = self.engine
    if e.tourney <= 0 then return "" end
    local left = e.tourney * 60
    if self.levelStart then left = math.max(0, math.floor(e.tourney * 60 - (self.env.now() - self.levelStart) + 0.5)) end
    if e.level >= #Engine.LEVELS then left = 0 end
    return e.tourney .. ":" .. e.level .. ":" .. left
end

-- Host: what is needed to put the table back after a /reload. Taken only
-- between hands, so a hand cut off by the reload is simply called off.
function Session:SaveTable()
    if not self.isHost or not self.env.save or self.practice then return end
    local e = self.engine
    if e.hand and e.hand.street < Engine.DONE then return end
    local seats = {}
    for _, s in ipairs(e.seats) do
        seats[#seats + 1] = { name = s.name, chips = s.chips, rebuys = s.rebuys or 0, away = s.away, place = s.place, muck = s.muck }
    end
    self.lastSave = {
        at = self.env.clock and self.env.clock() or 0,
        opts = { sb = e.baseSb, bb = e.baseBb, stack = e.stack, maxSeats = e.maxSeats, rebuys = e.rebuys,
            tourney = e.tourney, turnTime = self.turnTime, theme = self.theme, scope = self.scope, pace = self.pace,
            game = e.game },
        seats = seats, button = e.button, handNo = e.handNo, level = e.level, paused = self.paused,
        levelElapsed = self.levelStart and (self.env.now() - self.levelStart) or nil,
    }
    self.env.save(self.lastSave)
end

-- Host, after a /reload: seat everyone again with the chips they had when
-- the last finished hand ended, and carry on.
function Session:RestoreTable(save, takeover)
    if self.host or type(save) ~= "table" or type(save.opts) ~= "table" or type(save.seats) ~= "table" then return false end
    local mine
    for _, s in ipairs(save.seats) do if self:IsMe(s.name) then mine = s.name end end
    if not mine then return false end
    local o = save.opts
    local e = Engine.New(o)
    for _, s in ipairs(save.seats) do
        e.seats[#e.seats + 1] = { name = s.name, chips = tonumber(s.chips) or 0, rebuys = tonumber(s.rebuys) or 0,
            away = s.away and true or nil, place = tonumber(s.place), muck = s.muck and true or nil }
    end
    e.button = math.max(0, math.min(#e.seats, tonumber(save.button) or 0))
    -- Skip the number of a hand that was cut off. A table that hadn't dealt
    -- yet stays at zero, so a tournament still counts as not started.
    local played = tonumber(save.handNo) or 0
    e.handNo = played > 0 and played + 1 or 0
    e:SetLevel(save.level or 1)
    self.engine, self.me = e, mine
    self.history, self.stats = {}, {}
    self.isHost, self.host = true, mine
    self.turnTime = tonumber(o.turnTime) or 45
    self.theme = o.theme or "tavern"
    self.scope = o.scope == "guild" and "guild" or "group"
    self.pace = Session.PACES[o.pace] and o.pace or "normal"
    self.paused = save.paused and true or false
    self.levelStart = save.levelElapsed and (self.env.now() - save.levelElapsed) or nil
    self:AdvertiseTable()
    if takeover then
        -- I am taking the table over from a host who left or dropped out.
        self:HostBroadcast(join("I", takeover.old))
        self:BroadcastState(mine .. " is hosting the table now." .. (takeover.cut and " The hand in progress was called off and its bets returned." or ""))
    else
        self:BroadcastState(mine .. " is back, the table carries on. A hand cut off by the reload was called off and its bets returned.")
    end
    -- The game was already won before the reload: finish closing the table.
    local last = self:LastStanding()
    if last then self:StartClosing(last, 0, "") end
    self.env.after(4, function()
        local cur = e.hand
        if self.isHost and self.engine == e and not self.paused and (not cur or cur.street == Engine.DONE) and e:CanStart() then
            self:StartHand()
        end
    end)
    return true
end

-- Short table updates -------------------------------------------------------
-- A full "U" names every seat twice and repeats the table's settings, so at
-- a full table it takes two or three messages, and the game lets about one a
-- second through. After the first full update of a hand, players on 1.6.10
-- get a short "u" with only what moves (bets, chips, turn); their addon
-- fills in the rest from the last full one.
Session.SLIM_FROM = "1.6.10-dev2"
local SLIM_FIELDS = { 7, 8, 9, 10, 11, 12, 13, 16, 24 }     -- street ... event, pots
local SLIM_SKIP = { [14] = true, [15] = true }
for _, i in ipairs(SLIM_FIELDS) do SLIM_SKIP[i] = true end
local LAST_CODE = { fold = "f", check = "k", call = "c", bet = "b", raise = "r", allin = "a" }
local LAST_NAME = {}
for k, c in pairs(LAST_CODE) do LAST_NAME[c] = k end
Session.U_FIELDS = 26

local function seatParts(str)
    local out = {}
    if str == "" then return out end
    for _, one in ipairs(split(str, ";")) do out[#out + 1] = split(one, ":") end
    return out
end

function Session:CanSlim()
    if self.fullOnly or self.practice or not self.env.version then return false end
    for _, s in ipairs(self.engine.seats) do
        if not s.bot and not self:IsMe(s.name) then
            local v = self.clientVer[s.name]
            if not v or (Session.CompareVersions(v, Session.SLIM_FROM) or -1) < 0 then return false end
        end
    end
    return true
end

-- The short form of a full update, or nil when it doesn't sit on the last
-- full one that went out (a new hand, a seat or a setting changed).
function Session:SlimState(f)
    local b = self.hostBase
    if not b then return nil end
    for i = 1, Session.U_FIELDS do
        if not SLIM_SKIP[i] and (f[i] or "") ~= (b[i] or "") then return nil end
    end
    local seats, bs = seatParts(f[14] or ""), seatParts(b[14] or "")
    local players, bp = seatParts(f[15] or ""), seatParts(b[15] or "")
    if #seats ~= #bs or #players ~= #bp then return nil end
    local chips, acts = {}, {}
    for i, s in ipairs(seats) do
        local o = bs[i]
        if s[1] ~= o[1] or s[3] ~= o[3] or s[4] ~= o[4] or s[5] ~= o[5] then return nil end
        chips[i] = s[2]
    end
    for i, p in ipairs(players) do
        if p[1] ~= bp[i][1] then return nil end
        local total = (p[5] == p[2]) and "" or p[5]          -- same as the bet on the first street
        acts[i] = (p[2] == "0" and "" or p[2]) .. ":" .. (p[3] or "") .. ":" .. (LAST_CODE[p[4]] or p[4] or "") .. ":" .. (total or "")
    end
    return join("u", f[2], f[7], f[8], f[9], f[10], f[11], f[12], f[13],
        table.concat(chips, ","), table.concat(acts, ";"), f[16], f[24])
end

-- A player's side: the full update a short one stands for.
function Session:Unslim(u)
    local b = self.baseU
    if not b or b[2] ~= u[2] then return nil end
    local bs, bp = seatParts(b[14] or ""), seatParts(b[15] or "")
    local chips = (u[10] or "") ~= "" and split(u[10], ",") or {}
    local acts = (u[11] or "") ~= "" and split(u[11], ";") or {}
    if #chips ~= #bs or #acts ~= #bp then return nil end
    local f = {}
    for i = 1, Session.U_FIELDS do f[i] = b[i] or "" end
    f[7], f[8], f[9], f[10], f[11], f[12], f[13] = u[3], u[4], u[5], u[6], u[7], u[8], u[9]
    f[16], f[24] = u[12] or "", u[13] or ""
    local seats, players = {}, {}
    for i, s in ipairs(bs) do
        seats[i] = table.concat({ s[1], chips[i], s[3] or "", s[4] or "", s[5] or "" }, ":")
    end
    for i, p in ipairs(bp) do
        local a = split(acts[i], ":")
        local bet = (a[1] == "" or not a[1]) and "0" or a[1]
        local total = (a[4] == "" or not a[4]) and bet or a[4]
        players[i] = table.concat({ p[1], bet, a[2] or "", LAST_NAME[a[3]] or a[3] or "", total }, ":")
    end
    f[14], f[15] = table.concat(seats, ";"), table.concat(players, ";")
    return f
end

function Session:BroadcastState(event)
    local h = self.engine.hand
    if h and h.street >= 0 and h.street < Engine.DONE then
        self:StartTurnTimer()
        self.boardShown = #(h.board or "") / 2   -- board cards players have seen
    else
        self.deadline = nil
    end
    self:SaveTable()
    local full = self:EncodeState(event)
    local f = split(full, SEP)
    local slim = self:CanSlim() and self:SlimState(f) or nil
    if slim then
        self:HostBroadcast(slim)
    else
        self.hostBase = f
        self:HostBroadcast(full)
    end
end

function Session:StartTurnTimer()
    local h = self.engine.hand
    local key = h.no .. ":" .. h.toAct .. ":" .. h.street .. ":" .. h.currentBet
    if self.timerKey == key then return end
    self:BotTurn(key)
    self.timerKey = key
    -- Sitting out in a tournament: still dealt in, folded straight away.
    local cur = h.order[h.toAct]
    local quick = self.engine.tourney > 0 and cur and cur.seat.away
    local turnTime = quick and 1.5 or self.turnTime
    self.deadline = self.env.now() + turnTime
    local e = self.engine
    self.env.after(turnTime + 0.2, function()
        -- same table, same turn: a timer from a table since closed means nothing
        if self.timerKey ~= key or not self.isHost or self.engine ~= e or e.hand ~= h then return end
        local o = self.engine:Options()
        if not o then return end
        local name = o.name
        if quick then
            self:HostAct(name, o.check and "check" or "fold")
            return
        end
        local missed = (self.timeouts[name] or 0) + 1
        self.timeouts[name] = missed
        self:HostAct(name, o.check and "check" or "fold", nil, name .. " ran out of time.")
        -- Away from the keyboard: sit them out so the table isn't held up
        -- every hand. They untick Sit out to come back.
        local _, seat = self.engine:FindSeat(name)
        if missed >= Session.AFK_TIMEOUTS and seat and not seat.away then
            self.timeouts[name] = nil
            self.engine:SetAway(name, true)
            self:BroadcastState(name .. " missed " .. missed .. " turns in a row and is sitting out.")
        end
    end)
end

-- manual: the host pressed Deal. A tournament's first hand is only dealt
-- that way, so everyone has time to sit down before the doors close.
-- Host: deal in a moment if the table is idle and able to play. Safe to
-- call whenever something may have made a game possible again (a join, a
-- rebuy, someone sitting back in); the between-hands timer still owns the
-- normal rhythm, and a tournament still waits for its host to start it.
function Session:DealSoon(delay)
    if not self.isHost or self.paused or self.nextHandPending or self.dealSoon then return end
    local e = self.engine
    local h = e.hand
    if (h and h.street ~= Engine.DONE) or not e:CanStart() then return end
    self.dealSoon = true
    self.env.after(delay or 2, function()
        self.dealSoon = nil
        if not self.isHost or self.engine ~= e or self.paused or self.nextHandPending then return end
        local cur = e.hand
        if (not cur or cur.street == Engine.DONE) and e:CanStart() then self:StartHand() end
    end)
end

function Session:StartHand(manual)
    if not self.isHost then return false end
    if self.engine.tourney > 0 and self.engine.handNo == 0 and not manual then return false end
    -- Tournament: the clock starts with the first hand, and blinds go up
    -- between hands once a level's time is used up.
    local e = self.engine
    if e.tourney > 0 and e:CanStart() then
        local now, len = self.env.now(), e.tourney * 60
        if not self.levelStart then
            self.levelStart = now
        else
            local before = e.level
            while now - self.levelStart >= len and e.level < #Engine.LEVELS do
                e:SetLevel(e.level + 1)
                self.levelStart = self.levelStart + len
            end
            if e.level ~= before then
                self.levelNote = "Blinds go up to " .. e.sb .. "/" .. e.bb .. " (level " .. e.level .. ")."
            end
        end
    end
    local secret = self.env.random() .. self.env.random()
    local commit, err = self.engine:BeginHand(secret)
    if not commit then
        self:Log(err)
        return false, err
    end
    local h = self.engine.hand
    self:HostBroadcast(join("H", h.no, commit))
    local no = h.no
    if self.practice then
        self.env.after(0.5, function() self:DealIfReady(no, true) end)     -- no seeds to wait for
    else
        self.env.after(Session.SEED_WAIT, function() self:DealIfReady(no, true) end)
    end
    return true
end

function Session:DealIfReady(no, force)
    local h = self.engine and self.engine.hand
    if not h or h.no ~= no or h.street ~= -1 then return end
    if not force then
        for _, p in ipairs(h.order) do
            if not h.seeds[p.name] and not self:IsMe(p.name) and not (self.bots and self.bots[p.name]) then return end
        end
    end
    self.engine:Deal()
    local order = {}
    for _, p in ipairs(h.order) do order[#order + 1] = p.name end
    self:HostBroadcast(join("D", h.no, table.concat(order, ","), table.concat(h.seedList, ",")))
    for _, p in ipairs(h.order) do
        self:HostSendTo(p.name, join("C", h.no, p.hole))
    end
    local event = "Hand #" .. h.no .. " dealt. Blinds " .. self.engine.sb .. "/" .. self.engine.bb .. "."
    if self.levelNote then event = self.levelNote .. " " .. event self.levelNote = nil end
    for _, name in ipairs(self.engine.toppedUp or {}) do
        event = event .. " " .. name .. " topped up to " .. self.engine.stack .. "."
    end
    self.engine.toppedUp = nil
    self:AfterChange(event)
end

local VERBS = { fold = "folds", check = "checks", call = "calls", bet = "bets", raise = "raises to", allin = "goes all-in" }

function Session:HostAct(name, kind, amount, prefix)
    local ok, err = self.engine:Act(name, kind, amount)
    if not ok then return false, err end
    local a = self.engine.lastAction
    local text = name .. " " .. (VERBS[a.last] or a.last)
    if a.last == "allin" then
        text = text .. " (" .. a.amount .. ")"
    elseif a.last == "bet" or a.last == "raise" or a.last == "call" then
        text = text .. " " .. a.amount
    end
    self:AfterChange((prefix and (prefix .. " ") or "") .. text .. ".")
    return true
end

function Session:AfterChange(event)
    local h = self.engine.hand
    if h and h.street == Engine.DONE and not h.revealed then
        h.revealed = true
        local showdown = not h.results.uncontested
        local runout = math.max(0, #(h.board or "") / 2 - (self.boardShown or 0))
        local pace = Session.PACES[self.pace] or Session.PACES.normal
        -- An all-in run-out is shown street by street with the hands face
        -- up, which takes longer than a board that is already out.
        local streets = 0
        if showdown and runout > 0 then
            local seen = self.boardShown or 0
            streets = (seen < 3 and 1 or 0) + (seen < 4 and 1 or 0) + 1
        end
        local wait = showdown and (pace[2] + runout + streets * 2) or pace[1]
        self:BroadcastState(event)
        local winners, shown = {}, {}
        for _, w in ipairs(h.results.winners) do
            winners[#winners + 1] = w.name .. ":" .. w.amount .. ":" .. (w.hand or "")
        end
        -- which pot went to whom: "amount:name+name;amount:name"
        local pots = {}
        for _, pt in ipairs(h.results.pots or {}) do
            pots[#pots + 1] = pt.amount .. ":" .. table.concat(pt.winners, "+")
        end
        self:HostBroadcast(join("R", h.no, h.secret, table.concat(winners, ";"),
            table.concat(h.results.shown, ","), wait, showdown and "s" or "", table.concat(pots, ";"),
            (showdown and runout > 0) and (self.boardShown or 0) or ""))
        -- Tournament: say who went out, and who won it all.
        local outs = {}
        for _, o in ipairs(h.results.out or {}) do
            if o.place > 1 then outs[#outs + 1] = o.name .. " is out in " .. Session.Ordinal(o.place) .. " place." end
        end
        if h.results.champion and self.champSaid ~= h.results.champion then
            self.champSaid = h.results.champion
            outs[#outs + 1] = h.results.champion .. " wins the tournament!"
        end
        -- Said only once the showdown has been seen, so it doesn't give the
        -- result away while the cards are still turning.
        local text = table.concat(outs, " ")
        local hold = showdown and math.max(0, math.min(wait - 1, 9 + runout + streets * 2)) or 3
        self:PostHighlights(h, showdown, hold)
        local last = self:LastStanding()
        if last then
            self:StartClosing(last, hold, text)
        elseif #outs > 0 then
            if hold > 0 then
                self.env.after(hold, function() if self.isHost then self:BroadcastState(text) end end)
            else
                self:BroadcastState(text)
            end
        end
        local no = h.no
        self.nextHandPending = true
        self.env.after(wait, function()
            self.nextHandPending = nil
            if not self.isHost or self.paused then return end
            local cur = self.engine.hand
            if cur and cur.no ~= no then return end
            self:BotUpkeep()
            if self.engine:CanStart() then self:StartHand() end
        end)
    else
        self:BroadcastState(event)
    end
end

function Session:SetPaused(paused)
    if not self.isHost then return end
    self.paused = paused
    self:BroadcastState(paused and "The host paused dealing after this hand." or "The host resumed dealing.")
    if not paused then
        local h = self.engine.hand
        if (not h or h.street == Engine.DONE) and self.engine:CanStart() then self:StartHand() end
    end
end

function Session.Ordinal(n)
    local last, last2 = n % 10, n % 100
    if last == 1 and last2 ~= 11 then return n .. "st" end
    if last == 2 and last2 ~= 12 then return n .. "nd" end
    if last == 3 and last2 ~= 13 then return n .. "rd" end
    return n .. "th"
end

-- Host: how long the table rests between hands ("fast", "normal", "slow").
function Session:SetPace(pace)
    if not self.isHost or not Session.PACES[pace] or pace == self.pace then return false end
    self.pace = pace
    self:BroadcastState("The host set the pause between hands to " .. pace .. ".")
    return true
end

-- Host: tell the group or guild in chat that a table is open.
function Session:Invite()
    if not self.isHost then return false end
    local now = self.env.now()
    local wait = Session.INVITE_EVERY - (now - (self.lastInvite or -1000))
    if wait > 0 then
        self:Log(("You can invite again in %d seconds."):format(math.ceil(wait)))
        return false
    end
    local e = self.engine
    local text = ("I opened a Hold'em table: blinds %d/%d, %d of %d seats taken. Type /holdem to join (needs the Hold'em addon)."):format(
        e.sb, e.bb, #e.seats, e.maxSeats)
    local chat = self.env.net.Chat
    if not chat or not chat(text, self.scope) then
        self:Log(self.scope == "guild" and "You're not in a guild to invite." or "You're not in a group to invite.")
        return false
    end
    self.lastInvite = now
    self:Log("Invite posted to " .. (self.scope == "guild" and "guild" or "group") .. " chat.")
    return true
end

-- Host: a player joined with another version of the addon. Both are told
-- who should update; once per player per table.
function Session:CheckVersion(name, theirs)
    local mine = self.env.version
    if not mine or self.versionSeen[name] or self:IsMe(name) then return end
    self.versionSeen[name] = true
    local cmp = theirs and Session.CompareVersions(theirs, mine)
    if theirs == mine or cmp == 0 then return end
    if not theirs or theirs == "" then
        self:Log("|cffffd100" .. name .. " has an older Hold'em than yours (" .. mine .. ") and should update.|r")
        self:HostSendTo(name, join("M", "Your Hold'em is older than the host's (" .. mine .. "). Please update it, or some things may not work."))
    elseif cmp == 1 then
        self:Log("|cffffd100" .. name .. " has a newer Hold'em (" .. theirs .. ") than yours (" .. mine .. "). Please update yours.|r")
    else
        self:Log("|cffffd100" .. name .. " has an older Hold'em (" .. theirs .. ") than yours (" .. mine .. ") and should update.|r")
    end
end

function Session:OnHostMessage(body, sender)
    local f = split(body, SEP)
    local kind = f[1]
    local e = self.engine
    if kind == "Q" then
        self:AdvertiseTable(sender ~= self.me and sender or nil)
    elseif kind == "J" then
        if not self:Reachable(sender) then return end
        local _, seated = e:FindSeat(sender)
        -- Tell the player how the host spells their name: that is their seat.
        self:HostSendTo(sender, join("W", sender, self.env.version or ""))
        self:CheckVersion(sender, f[2])
        self.clientVer[sender] = f[2]
        if seated then
            -- A seated player rejoining (usually after /reload): resend their hand.
            local h = e.hand
            local p = e:InHand(sender)
            if h and p and h.street >= 0 then
                local order = {}
                for _, q in ipairs(h.order) do order[#order + 1] = q.name end
                self:HostSendTo(sender, join("H", h.no, h.commit, "r"))
                self:HostSendTo(sender, join("D", h.no, table.concat(order, ","), table.concat(h.seedList, ",")))
                self:HostSendTo(sender, join("C", h.no, p.hole))
            end
            self:BroadcastState()
            return
        end
        -- Omaha came with 1.6.9: an older addon would show two of the four
        -- cards and fail every deck check, so it can't be seated.
        if e.game == "omaha" and (Session.CompareVersions(f[2], "1.6.9-dev3") or -1) < 0 then
            self:HostSendTo(sender, join("M", "This is an Omaha table. Update Hold'em to 1.6.9 or newer to play Omaha."))
            self:Log("|cffffd100" .. sender .. " could not join: their Hold'em is too old for Omaha.|r")
            self:Changed("table")
            return
        end
        local ok, err = e:AddPlayer(sender)
        if not ok then
            self:HostSendTo(sender, join("M", err))
            return
        end
        self.clientVer[sender] = f[2]
        local h = e.hand
        local wait = (h and h.street < Engine.DONE) and " and will be dealt in next hand" or ""
        -- Someone sat down while the table was counting down to close:
        -- there is a game again, so the countdown is called off.
        local reopened = false
        if self.closing and not self:OnlyOneLeft(self.closing.champ) then
            reopened = self.closing.at ~= nil
            self.closing = nil
        end
        self:BroadcastState(sender .. " joined the table" .. wait .. "." .. (reopened and " The table stays open." or ""))
        -- A table that was waiting for players (or whose seated players are
        -- sitting out or out of chips) deals as soon as there are two to play.
        self:DealSoon(2)
    elseif kind == "L" then
        self:RemovePlayer(sender, sender .. " left the table.")
    elseif kind == "S" then
        local away = f[2] == "1"
        local _, seat = e:FindSeat(sender)
        if seat and (seat.away or false) ~= away and e:SetAway(sender, away) then
            local h = e.hand
            local running = h and h.street < Engine.DONE
            self:BroadcastState(sender .. (away and (running and " will sit out from the next hand." or " is sitting out.")
                or " is back in."))
            -- Someone coming back may let a stalled game deal again.
            if not away then self:DealSoon(2) end
        end
    elseif kind == "B" and f[2] == "t" then
        local ok, how = e:TopUp(sender)
        if not ok then
            self:HostSendTo(sender, join("M", how))
        elseif how == "queued" then
            self:BroadcastState(sender .. " will top up to " .. e.stack .. " after this hand.")
        elseif how == "cancelled" then
            self:BroadcastState(sender .. " cancelled the top-up.")
        else
            self:BroadcastState(sender .. " topped up to " .. e.stack .. ".")
        end
    elseif kind == "B" then
        local ok, err = e:Rebuy(sender)
        if not ok then
            self:HostSendTo(sender, join("M", err))
        else
            self:BroadcastState(sender .. " rebought for " .. e.stack .. ".")
            -- If the game was stalled for lack of players, deal again soon;
            -- otherwise the usual between-hands timer deals the next hand.
            self:DealSoon(2)
        end
    elseif kind == "K" then
        local no = tonumber(f[2])
        -- The host adds no seed of its own: it could pick one after seeing
        -- everyone else's. Its sealed secret is its share of the shuffle.
        if e.hand and e.hand.no == no and not self:IsMe(sender) then
            e:AddSeed(sender, f[3])
            self:DealIfReady(no)
        end
    elseif kind == "Y" then
        self:HostSetTheme(f[2], sender)
    elseif kind == "N" then
        -- Someone watching: send them the table as it stands.
        if not self:Reachable(sender) or self:IsMe(sender) then return end
        -- one answer every couple of seconds each is plenty
        local now = self.env.now()
        self.pingAt = self.pingAt or {}
        if now - (self.pingAt[sender] or -100) < 2 then return end
        self.pingAt[sender] = now
        self.clientVer[sender] = f[2]
        if not e:FindSeat(sender) and (Session.CompareVersions(f[2], Session.SLIM_FROM) or -1) < 0 then
            self.fullOnly = true        -- an older addon is watching: it only reads full updates
        end
        local h = e.hand
        if h and h.street >= 0 and h.street < Engine.DONE then
            local order = {}
            for _, q in ipairs(h.order) do order[#order + 1] = q.name end
            self:HostSendTo(sender, join("H", h.no, h.commit, "r"))
            self:HostSendTo(sender, join("D", h.no, table.concat(order, ","), table.concat(h.seedList, ",")))
            -- a seated player catching up gets their own cards again too
            for _, p in ipairs(h.order) do
                if p.hole and self:Same(p.name, sender) then self:HostSendTo(sender, join("C", h.no, p.hole)) end
            end
        end
        self:HostSendTo(sender, self:EncodeState())
    elseif kind == "G" then
        local _, seat = e:FindSeat(sender)
        if seat then seat.muck = f[2] == "1" or nil end
    elseif kind == "V" then
        -- A player turns their cards over after the hand (they don't have to).
        local h = e.hand
        local no = tonumber(f[2])
        if h and h.no == no and h.street == Engine.DONE and e:InHand(sender) then
            h.volShown = h.volShown or {}
            local already = h.volShown[sender]
            for _, name in ipairs(h.results.shown or {}) do if name == sender then already = true end end
            if not already then
                h.volShown[sender] = true
                self:HostBroadcast(join("P", no, sender))
            end
        end
    elseif kind == "E" then
        -- Emotes: seated players only, one every couple of seconds each.
        local n = tonumber(f[2])
        local now = self.env.now()
        self.emoteAt = self.emoteAt or {}
        if n and n >= 1 and n <= Session.EMOTES + Session.THROWS and n == math.floor(n) and e:FindSeat(sender)
            and now - (self.emoteAt[sender] or -100) >= Session.EMOTE_EVERY then
            local target
            if n > Session.EMOTES then
                -- thrown at someone: they must be seated here, and not the thrower
                local _, seat = e:FindSeat(f[3] or "")
                if not seat or self:Same(seat.name, sender) then return end
                target = seat.name
            end
            self.emoteAt[sender] = now
            self:HostBroadcast(join("O", sender, n, target or ""))
            if target then self:BotHit(target, sender) end
        end
    elseif kind == "A" then
        local no = tonumber(f[2])
        if not e.hand or e.hand.no ~= no then return end
        local ok, err = self:HostAct(sender, f[3], tonumber(f[4]))
        if ok then self.timeouts[sender] = nil       -- they're at the keyboard
        else self:HostSendTo(sender, join("M", err)) end
    end
end

-- The table style is shared: whoever presses Change table changes it for
-- everybody seated, and the host sends it out with the state.
function Session:HostSetTheme(id, sender)
    if type(id) ~= "string" or not id:match("^[a-z]+$") or #id > 16 then return end
    if not self:Same(sender, self.me) and not self.engine:FindSeat(sender) then return end
    if id == self.theme then return end
    self.theme = id
    self:BroadcastState(sender .. " changed the table.")
end

function Session:SetTheme(id)
    if self.isHost then
        self:HostSetTheme(id, self.me)
    elseif self.host then
        self:SendToHost(join("Y", id))
    end
end

function Session:RemovePlayer(name, event)
    local e = self.engine
    if not e or not e:FindSeat(name) then return end
    if name == self.me then return end
    local sealing = e.hand and e.hand.street == -1
    e:RemovePlayer(name)
    -- During a hand the saved table isn't rewritten, so take the leaver out
    -- of it by hand: a reload mustn't bring their seat back.
    local sv = self.lastSave
    if sv and self.env.save and e.hand and e.hand.street < Engine.DONE then
        for i, seat in ipairs(sv.seats) do
            if seat.name == name then
                table.remove(sv.seats, i)
                if (sv.button or 0) >= i then sv.button = sv.button - 1 end
                break
            end
        end
        self.env.save(sv)
    end
    -- Leaving a tournament can leave one player holding all the chips.
    local champ = e:Champion()
    if champ and self.champSaid ~= champ then
        self.champSaid = champ
        event = event .. " " .. champ .. " wins the tournament!"
    end
    self:AfterChange(event)
    local last = self:LastStanding()
    if last then self:StartClosing(last, 0, "") end
    -- They left between the seal and the deal: that hand was called off, so
    -- start a fresh one for whoever is still here.
    if sealing and not e.hand and not self.paused then
        self.env.after(1, function()
            local cur = e.hand
            if self.isHost and (not cur or cur.street == Engine.DONE) and e:CanStart() then self:StartHand() end
        end)
    end
end

function Session:Reachable(name)
    if self.bots and self.bots[name] then return true end
    local net = self.env.net
    if net.Reachable then return net.Reachable(name, self.scope) end
    if net.InGroupWith then return net.InGroupWith(name) end
    return true
end

-- Host: drop seated players who left the group (or, at a guild table,
-- went offline).
function Session:CheckRoster()
    if not self.isHost then return end
    local gone = {}
    for _, s in ipairs(self.engine.seats) do
        if not self:Reachable(s.name) then gone[#gone + 1] = s.name end
    end
    for _, name in ipairs(gone) do
        self:RemovePlayer(name, name .. (self.scope == "guild" and " went offline." or " left the group."))
    end
end

---------------------------------------------------------------------------
-- Player role
---------------------------------------------------------------------------

function Session:FindTables()
    local now = self.env.now()
    for host, t in pairs(self.tables) do
        if now - t.seen > Session.TABLE_TTL then self.tables[host] = nil end
    end
    self.lastQuery = now
    self.env.net.Broadcast("Q", "group")
    self.env.net.Broadcast("Q", "guild")
end

function Session:Join(host)
    if self.host then return false, "You are already at a table." end
    self.pendingHost = host
    self.history, self.stats = {}, {}
    local t = self.tables[host]
    self.scope = t and t.scope or self.scope or "group"
    self:SendToHost(join("J", self.env.version or ""))
    -- No answer from the host in 10 seconds: give up so Join can be tried again.
    self.env.after(10, function()
        if self.pendingHost == host and not self.host then
            self.pendingHost = nil
            self:Log(host .. " didn't answer. Try Join again, or Refresh the list.")
            self:Changed("table")
        end
    end)
    return true
end

-- Host: leave, and let the next player carry the table on. Closes it
-- instead when nobody else is seated.
function Session:HandOver()
    if not self.isHost then return end
    local others = 0
    for _, seat in ipairs(self.engine.seats) do
        if not self:IsMe(seat.name) and not (self.bots and self.bots[seat.name]) then others = others + 1 end
    end
    if others == 0 or self.practice or (self.closing and self.closing.at) then return self:CloseTable() end
    self.env.net.Broadcast("X^h", self.scope)
    if self.env.save then self.env.save(nil) end
    self:ResetTable()
    self:Log("You left the table. Another player is hosting it now.")
    self:Changed("table")
end

function Session:Leave()
    if self.isHost then return self:HandOver() end
    if self.host or self.pendingHost then self:SendToHost("L") end
    self:ResetTable()
    self:Log("You left the table.")
    self:Changed("table")
end

-- Watch a table without sitting down. The host broadcasts everything a
-- watcher needs anyway; hole cards go by whisper and are never seen.
function Session:Watch(host)
    if self.host then return false, "You are already at a table." end
    local t = self.tables[host]
    self.history, self.stats = {}, {}
    self.scope = t and t.scope or self.scope or "group"
    self.host, self.pendingHost, self.spectating = host, nil, true
    self:Log("You are watching " .. host .. "'s table.")
    self:SendToHost(join("N", self.env.version))
    self:Changed("table")
    return true
end

-- A watcher asks for a seat.
function Session:TakeSeat()
    if self.spectating and self.host then self:SendToHost(join("J", self.env.version or "")) end
end

-- After the hand: turn my cards over for the table.
function Session:ShowCards()
    local h = self.hand
    if h and h.done and h.order then self:SendToHost(join("V", h.no)) end
end

-- "Muck losing hands": beaten at a showdown, my cards stay face down.
function Session:SetMuck(on)
    self.muckPref = on and true or false
    if self.host and not self.spectating then self:SendToHost(join("G", on and "1" or "0")) end
end

function Session:Act(kind, amount)
    if not self.hand then return end
    self:SendToHost(join("A", self.hand.no, kind, amount or ""))
end

function Session:Rebuy()
    self:SendToHost("B")
end

function Session:Emote(n, target)
    if not self.host then return end
    -- A host on 1.6.8 or older only knows the first eight emotes.
    if n > 8 and not self.isHost and self.hostVersion ~= nil
        and (Session.CompareVersions(self.hostVersion, "1.6.9-dev6") or -1) < 0 then
        if not self.oldEmoteTold then
            self.oldEmoteTold = true
            self:Log("|cffffd100The host has an older Hold'em, so the new emotes and throws don't work at this table.|r")
            self:Changed("table")
        end
        return
    end
    self:SendToHost(join("E", n, target or ""))
end

-- Host, practice: a computer player who has something thrown at them
-- answers in kind, or just makes a face.
function Session:BotHit(target, from)
    if not self.bots or not self.bots[target] then return end
    local rnd = self.env.rnd or math.random
    local e = self.engine
    self.env.after(1.2 + rnd() * 1.4, function()
        if not self.isHost or self.engine ~= e or not e:FindSeat(target) or not e:FindSeat(from) then return end
        if rnd() < 0.5 then
            self:HostBroadcast(join("O", target, Session.EMOTES + 1 + math.floor(rnd() * Session.THROWS) % Session.THROWS, from))
        else
            local faces = { 2, 3, 5, 12 }
            self:HostBroadcast(join("O", target, faces[1 + math.floor(rnd() * #faces) % #faces], ""))
        end
    end)
end

function Session:TopUp()
    self:SendToHost("B^t")
end

function Session:SetAway(away)
    self:SendToHost(join("S", away and "1" or "0"))
end

local function decodeState(f)
    local v = {
        handNo = tonumber(f[2]) or 0, sb = tonumber(f[3]), bb = tonumber(f[4]), stack = tonumber(f[5]),
        button = f[6] ~= "" and f[6] or nil, street = tonumber(f[7]), board = f[8] or "",
        pot = tonumber(f[9]) or 0, currentBet = tonumber(f[10]) or 0, minRaise = tonumber(f[11]) or 0,
        toAct = f[12] ~= "" and f[12] or nil, timeLeft = tonumber(f[13]),
        seats = {}, players = {}, event = f[16], maxSeats = tonumber(f[17]) or 6, paused = f[18] == "p",
        theme = f[19] ~= "" and f[19] or nil,
        scope = f[20] == "guild" and "guild" or "group",
        rebuys = tonumber(f[21]) or -1,
        pots = {},
        game = f[26] == "o" and "omaha" or nil,
    }
    for amount in (f[24] or ""):gmatch("%d+") do v.pots[#v.pots + 1] = tonumber(amount) end
    local tt, pace, bsb, bbb = (f[25] or ""):match("^(%d+):(%a+):(%d+):(%d+)$")
    if tt then v.cfg = { turnTime = tonumber(tt), pace = pace, sb = tonumber(bsb), bb = tonumber(bbb) } end
    local tm, tl, ts = (f[22] or ""):match("^(%d+):(%d+):(%d+)$")
    if tm then v.tourney = { minutes = tonumber(tm), level = tonumber(tl), left = tonumber(ts) } end
    for entry in (f[14] or ""):gmatch("[^;]+") do
        local p = split(entry, ":")
        v.seats[#v.seats + 1] = { name = p[1], chips = tonumber(p[2]) or 0, rebuys = tonumber(p[3]) or 0,
            away = (p[4] or ""):find("a") ~= nil, topup = (p[4] or ""):find("t") ~= nil,
            place = tonumber(p[5]) }
    end
    for entry in (f[15] or ""):gmatch("[^;]+") do
        local p = split(entry, ":")
        v.players[#v.players + 1] = {
            name = p[1], bet = tonumber(p[2]) or 0,
            folded = (p[3] or ""):find("f") ~= nil, allin = (p[3] or ""):find("a") ~= nil,
            noRaise = (p[3] or ""):find("n") ~= nil,
            last = p[4] ~= "" and p[4] or nil,
            total = tonumber(p[5]) or 0,
        }
    end
    return v
end
Session.DecodeState = decodeState

function Session:OnPlayerMessage(body, sender)
    local f = split(body, SEP)
    local kind = f[1]

    if kind == "T" then
        local now = self.env.now()
        local isNew = not self.tables[sender]
        self.tables[sender] = {
            host = sender, sb = tonumber(f[2]), bb = tonumber(f[3]), stack = tonumber(f[4]),
            maxSeats = tonumber(f[5]), count = tonumber(f[6]) or 0, seen = now,
            scope = f[7] == "guild" and "guild" or "group",
            rebuys = tonumber(f[8]) or -1,
            tourney = tonumber(f[9]) or 0, started = f[10] == "1",
            game = f[11] == "o" and "omaha" or nil,
        }
        -- A table that showed up without us asking: someone just opened one.
        if isNew and not self.host and now - (self.lastQuery or -100) > 5 then
            self:Changed("newtable", self.tables[sender])
        end
        self:Changed("tables")
        return
    end

    -- "I am hosting <old host>'s table now." Believed only from someone
    -- seated at my table, and only when my host really is gone.
    if kind == "I" then
        -- Someone says they host <old host>'s table now. Seat order decides:
        -- if two players took it over at once, the one seated first keeps it
        -- and the other, with anyone who followed them, comes across.
        -- That only holds for a short while after the old host went: later, a
        -- settled table can't be claimed.
        local ho = self.handover
        if ho and self.env.now() - (ho.at or 0) > Session.MIGRATE_GIVE_UP then ho, self.handover = nil, nil end
        if ho and self:Same(f[2], ho.old) and self.host and not self:Same(sender, self.host) then
            local function rank(name)
                for k, n in ipairs(ho.order) do if self:Same(n, name) then return k end end
            end
            local theirs, mine = rank(sender), rank(self.host)
            if not theirs or (mine and mine <= theirs) then return end
            if self.isHost then
                local scope = self.scope
                self:ResetTable()           -- no close message: the table lives on with them
                self.handover, self.scope = ho, scope
            end
            self.migrating, self.pinged, self.hand = nil, nil, nil
            self.host = sender
            self:Log(sender .. " is hosting the table now.")
            self:SendToHost(join("N", self.env.version))
            self:Changed("table")
            return
        end
        local v = self.view
        if not v or self.isHost or not self.host or not self:Same(f[2], self.host) then return end
        local seated = false
        for _, seat in ipairs(v.seats) do if self:Same(seat.name, sender) and not self:Same(seat.name, self.host) then seated = true end end
        if not seated then return end
        if not self.migrating and self:HostOnline(self.host) then return end
        self.handover = self:HandoverOrder(self.host)
        self.migrating = nil
        self.host = sender
        self.hand = nil
        self.pinged = nil
        self:Log(sender .. " is hosting the table now.")
        self:SendToHost(join("N", self.env.version))
        self:Changed("table")
        return
    end

    local myHost = self.host or self.pendingHost
    if not self:Same(sender, myHost) then return end

    if kind == "u" then
        -- a short update: rebuilt from the last full one, or asked for again
        local full = self:Unslim(f)
        if not full then
            local now = self.env.now()
            if not self.isHost and now - (self.resyncAt or -100) >= 3 then
                self.resyncAt = now
                self:SendToHost(join("N", self.env.version))
            end
            return
        end
        f, kind = full, "U"
    end

    if kind == "W" then
        if f[2] and f[2] ~= "" then self.me = f[2] end
        -- The host's version: say so when one of us is behind.
        local mine, theirs = self.env.version, f[3]
        self.hostVersion = theirs
        if mine and not self.isHost and not self.versionTold then
            self.versionTold = true
            local cmp = theirs and theirs ~= "" and Session.CompareVersions(mine, theirs)
            if not theirs or theirs == "" then
                self:Log("|cffffd100The host has an older Hold'em than yours (" .. mine .. ") and should update. Some new things won't work at this table.|r")
            elseif cmp == -1 then
                self:Log("|cffffd100Your Hold'em (" .. mine .. ") is older than the host's (" .. theirs .. "). Please update it.|r")
                self:Changed("notice", "Your Hold'em (" .. mine .. ") is older than the host's (" .. theirs .. "). Please update it.")
            elseif cmp == 1 then
                self:Log("|cffffd100The host's Hold'em (" .. theirs .. ") is older than yours (" .. mine .. ") and should update.|r")
            end
        end
        if not self.host then
            self.host, self.pendingHost = sender, nil
            self:Log("You joined " .. sender .. "'s table.")
        end
        if self.muckPref and not self.isHost then self:SendToHost("G^1") end
        self:Changed("table")
    elseif kind == "U" then
        self.baseU = f
        local v = decodeState(f)
        local seated = false
        for _, s in ipairs(v.seats) do if s.name == self.me then seated = true end end
        if not seated and not self.host then
            -- No welcome yet: fall back to a looser name match.
            for _, s in ipairs(v.seats) do
                if self:IsMe(s.name) then seated = true self.me = s.name end
            end
        end
        if seated and self.spectating then
            self.spectating = nil
            self:Log("You took a seat.")
        end
        if not seated and not self.spectating then
            if self.host then
                self:ResetTable()
                self:Log("You are no longer seated at " .. sender .. "'s table.")
                self:Changed("table")
            end
            return
        end
        if not self.host then
            self.host, self.pendingHost = sender, nil
            self:Log("You joined " .. sender .. "'s table.")
        end
        v.receivedAt = self.env.now()
        self.pinged = nil
        self:ArmWatchdog()
        -- the game is won and the table is counting down to closing
        local secs, champ = (f[23] or ""):match("^(%d+):(.+)$")
        if secs then v.closing = { champ = champ, at = v.receivedAt + tonumber(secs) } end
        local closingNow = v.closing ~= nil
        if not self.isHost then self.scope = v.scope end
        self.view = v
        if closingNow then self:RecordTourney() end
        if v.event and v.event ~= "" then self:Log(v.event) end
        if self.hand and self.hand.no == v.handNo and v.street and v.street >= 0 then
            self.hand.lastBoard = v.board
        end
        self:Changed("state")
    elseif kind == "H" then
        local no = tonumber(f[2])
        if f[4] == "r" and self.hand and self.hand.no == no and self.hand.commit == f[3] then
            -- the hand I'm already in, sent again: my cards and seed stay
            self:Changed("hand")
            return
        end
        if self.hand and self.hand.no ~= no then self.lastHand = self.hand end
        self.hand = { no = no, commit = f[3], seed = self.env.random(), resync = f[4] == "r" }
        if not self.hand.resync and not self.spectating then self:SendToHost(join("K", no, self.hand.seed)) end
        self:Changed("hand")
    elseif kind == "D" then
        local h = self.hand
        if not h or h.no ~= tonumber(f[2]) then return end
        h.order = split(f[3] or "", ",")
        h.seedList = (f[4] or "") ~= "" and split(f[4], ",") or {}
        h.inHand = false
        for _, n in ipairs(h.order) do if n == self.me then h.inHand = true end end
        -- my chips going into the hand, for the lifetime record
        for _, seat in ipairs(self.view and self.view.seats or {}) do
            if seat.name == self.me then h.myStart = seat.chips end
        end
        if h.inHand and not h.resync and not self.isHost then   -- the host adds no seed
            h.seedUsed = false
            for _, entry in ipairs(h.seedList) do
                if entry == self.me .. "=" .. h.seed then h.seedUsed = true end
            end
            if not h.seedUsed then
                self:Log("Note: your shuffle seed arrived too late for this hand.")
            end
        end
        self:Changed("hand")
    elseif kind == "C" then
        local h = self.hand
        if h and h.no == tonumber(f[2]) then
            h.hole = f[3]
            self:Changed("hand")
        end
    elseif kind == "R" then
        local h = self.hand
        if not h or h.no ~= tonumber(f[2]) then return end
        h.secret = f[3]
        h.winners = {}
        for entry in (f[4] or ""):gmatch("[^;]+") do
            local p = split(entry, ":")
            h.winners[#h.winners + 1] = { name = p[1], amount = tonumber(p[2]), hand = p[3] ~= "" and p[3] or nil }
        end
        h.shown = (f[5] or "") ~= "" and split(f[5], ",") or {}
        h.showdown = f[7] == "s" or #h.shown > 1
        h.runFrom = tonumber(f[9])       -- all-in run-out: table cards out when the betting ended
        h.pots = {}
        for entry in (f[8] or ""):gmatch("[^;]+") do
            local amount, names = entry:match("^(%d+):(.+)$")
            if amount then h.pots[#h.pots + 1] = { amount = tonumber(amount), winners = split(names, "+") } end
        end
        self:Verify(h)
        -- The chat line that names the winner waits until the table has
        -- shown the cards (the window says when; this timer is the backstop).
        h.winLines = {}
        for _, w in ipairs(h.winners) do
            h.winLines[#h.winLines + 1] = w.name .. " wins " .. w.amount .. (w.hand and (" with " .. w.hand) or "") .. "."
        end
        local wait = tonumber(f[6]) or (h.showdown and Session.SHOWDOWN_WAIT or Session.NEXT_HAND)
        if self.env.holdWinLog then
            local no = h.no
            self.env.after(math.max(0, wait - 1), function() self:FlushWinLog(no) end)
        else
            self:FlushWinLog(h.no)
        end
        if h.verified == false then self:Log("|cffff4040Deck check FAILED: " .. h.verifyText .. "|r") end
        self:RecordHistory(h)
        self:RecordStats(h)
        self:RecordLife(h)
        h.done = true
        h.doneAt = self.env.now()
        h.nextIn = tonumber(f[6]) or (h.showdown and Session.SHOWDOWN_WAIT or Session.NEXT_HAND)
        self:Changed("hand")
    elseif kind == "P" then
        local h = self.hand
        local name = f[3]
        if h and h.no == tonumber(f[2]) and h.done and name and h.revealedHoles and h.revealedHoles[name] then
            h.volShown = h.volShown or {}
            if not h.volShown[name] then
                h.volShown[name] = true
                local cards = Cards.Split(h.revealedHoles[name])
                for i, c in ipairs(cards) do cards[i] = Cards.Pretty and Cards.Pretty(c) or c end
                self:Log(name .. " shows the " .. table.concat(cards, " and the ") .. ".")
                self:Changed("hand")
            end
        end
    elseif kind == "O" then
        local n = tonumber(f[3])
        if f[2] and n then
            local target = f[4] ~= "" and f[4] or nil
            if n > Session.EMOTES and target and Session.THROW_NAMES[n - Session.EMOTES] then
                self:Log(f[2] .. " throws " .. Session.THROW_NAMES[n - Session.EMOTES] .. " at " .. target .. ".")
            end
            self:Changed("emote", { name = f[2], id = n, target = target })
        end
    elseif kind == "M" then
        self:Log("|cffff8040" .. (f[2] or "") .. "|r")
    elseif kind == "X" then
        if f[2] == "h" and self.view and #self.view.seats > 1 then
            -- the host left but the table lives on with a new host
            self:HostLost("handover")
            return
        end
        self:ResetTable()
        self:Log(sender .. " closed the table.")
        self:Changed("table")
    end
end

-- Hand history, newest first, for the side panel. A winner's cards are kept
-- only when the hand went to a showdown (the others paid to see them).
Session.HISTORY_MAX = 50
function Session:RecordHistory(h)
    self.history = self.history or {}
    local showdown = h.showdown and h.revealedHoles ~= nil
    local entry = { no = h.no, winners = {}, showdown = showdown, board = showdown and h.fullBoard or nil }
    local pot = 0
    for _, w in ipairs(h.winners or {}) do
        pot = pot + (w.amount or 0)
        entry.winners[#entry.winners + 1] = {
            name = w.name, amount = w.amount or 0, hand = showdown and w.hand or nil,
            hole = showdown and h.revealedHoles[w.name] or nil,
        }
    end
    entry.pot = pot
    table.insert(self.history, 1, entry)
    while #self.history > Session.HISTORY_MAX do table.remove(self.history) end
    self:Changed("history")
end

---------------------------------------------------------------------------
-- Lifetime record, achievements and the guild leaderboard (see Life.lua)
---------------------------------------------------------------------------

Session.BOARD_SHARE_EVERY = 300     -- my record goes to the guild at most this often
Session.BOARD_ASK_EVERY = 30

function Session:Unlocked(ids)
    -- An achievement can name the winner ("Royal flush"), so it waits with
    -- the "X wins" line until the cards have been shown.
    local h = self.hand
    if #ids > 0 and h and h.winLines then
        h.achLater = h.achLater or {}
        for _, id in ipairs(ids) do h.achLater[#h.achLater + 1] = id end
        return
    end
    for _, id in ipairs(ids) do
        local a = ns.Life.BY_ID[id]
        self:Log("|cffffd100Achievement unlocked: " .. a.name .. "|r  " .. a.text)
        self:Changed("achievement", id)
    end
    if #ids > 0 then self.boardDirty = true end
end

-- My side of a finished hand goes into my lifetime record.
function Session:RecordLife(h)
    local life, Life = self.env.life, ns.Life
    if not life or not Life or self.spectating or self.practice then return end
    local v = self.view or {}
    local info = { dealt = h.inHand and h.hole ~= nil, won = 0, hole = h.hole, start = h.myStart, bb = v.bb }
    if not info.dealt then return end
    for _, w in ipairs(h.winners or {}) do if w.name == self.me then info.won = w.amount or 0 end end
    local shownMe = false
    for _, n in ipairs(h.shown or {}) do if n == self.me then shownMe = true end end
    local folded = false
    for _, p in ipairs(v.players or {}) do
        if p.name == self.me then folded, info.allin = p.folded, p.allin end
    end
    info.showdown = h.showdown and not folded
    if info.showdown and h.fullBoard and #h.fullBoard >= 10 then
        local _, cat, five = Cards.BestOf(h.hole, h.fullBoard)
        info.cat = cat
        if cat == 9 then
            local hasA, hasK = false, false
            for _, c in ipairs(five) do
                if c:sub(1, 1) == "A" then hasA = true elseif c:sub(1, 1) == "K" then hasK = true end
            end
            info.royal = hasA and hasK
        end
    end
    -- Tournament knock-outs: players in this hand left with nothing, when
    -- the main pot was mine.
    if v.tourney and info.won > 0 then
        local mine = not h.pots or not h.pots[1]
        for _, n in ipairs((h.pots and h.pots[1] and h.pots[1].winners) or {}) do if n == self.me then mine = true end end
        if mine then
            local inHand = {}
            for _, n in ipairs(h.order or {}) do inHand[n] = true end
            local kos = 0
            for _, seat in ipairs(v.seats or {}) do
                if seat.name ~= self.me and inHand[seat.name] and seat.chips == 0 then kos = kos + 1 end
            end
            self.tableKOs = (self.tableKOs or 0) + kos
            info.knockouts, info.koTotal = kos, self.tableKOs
        end
    end
    self:Unlocked(Life.Hand(life, info, self.env.clock and self.env.clock() or nil))
    self.boardDirty = true
end

-- A tournament I sat in has been won (called once per table).
function Session:RecordTourney()
    local life, Life, v = self.env.life, ns.Life, self.view
    if not life or not Life or not v or not v.tourney or not v.closing or self.tourneyCounted or self.practice then return end
    for _, seat in ipairs(v.seats) do
        if seat.name == self.me and (seat.place or seat.name == v.closing.champ) then
            self.tourneyCounted = true
            local place = seat.name == v.closing.champ and 1 or seat.place
            self:Unlocked(Life.Tourney(life, place, self.env.clock and self.env.clock() or nil))
            self.boardDirty = true
            self:ShareLife()
        end
    end
end

-- Tell the guild my record (throttled), so their leaderboards have it.
function Session:ShareLife(force)
    local life, Life = self.env.life, ns.Life
    if not life or not Life or life.hands == 0 then return false end
    local now = self.env.now()
    local every = force and Session.BOARD_ASK_EVERY or Session.BOARD_SHARE_EVERY
    if self.boardSent and now - self.boardSent < every then return false end
    if not force and not self.boardDirty and self.boardSent then return false end
    if not self.env.net.Broadcast("F^" .. Life.Encode(life), "guild") then return false end
    self.boardSent, self.boardDirty = now, false
    return true
end

-- Ask guild members who are online to send their records.
function Session:AskBoard()
    local now = self.env.now()
    if self.boardAsked and now - self.boardAsked < Session.BOARD_ASK_EVERY then return false end
    self.boardAsked = now
    self:ShareLife(true)
    return self.env.net.Broadcast("F?", "guild")
end

function Session:OnBoardMessage(body, sender)
    local board, Life = self.env.board, ns.Life
    if not board or not Life then return end
    if body == "F?" then
        -- Everyone in the guild hears the question at once: answer after a
        -- short random wait so the replies don't all land in the same second.
        local rnd = self.env.rnd or math.random
        self.env.after(0.5 + rnd() * 6, function() self:ShareLife(true) end)
        return
    end
    local f = split(body, "^")
    table.remove(f, 1)
    local entry = Life.Decode(f)
    if not entry then return end
    Life.Store(board, sender, entry, self.env.clock and self.env.clock() or 0)
    self:Changed("board")
end

-- The guild top list with my own record in it.
function Session:Board(sortKey, n)
    local Life, board, life = ns.Life, self.env.board or {}, self.env.life
    local all = {}
    for name, e in pairs(board) do all[name] = e end
    if life and life.hands > 0 then
        local me = self.env.net.Me()
        for name in pairs(all) do if self:IsMe(name) then all[name] = nil end end
        all[me] = { hands = life.hands, won = life.won, biggest = life.biggest, tourneyWins = life.tourneyWins,
            tourneys = life.tourneys, bestCat = life.bestCat, ach = Life.AchCount(life) }
    end
    return Life.Top(all, sortKey or "tourneyWins", n or 10, self.env.clock and self.env.clock() or nil)
end

-- Session stats, kept by every player from what the table was shown:
-- hands played and won and the biggest pot taken, per player.
function Session:RecordStats(h)
    self.stats = self.stats or {}
    local function st(name)
        local t = self.stats[name]
        if not t then t = { hands = 0, won = 0, biggest = 0 } self.stats[name] = t end
        return t
    end
    for _, name in ipairs(h.order or {}) do
        local t = st(name)
        t.hands = t.hands + 1
    end
    for _, w in ipairs(h.winners or {}) do
        local t = st(w.name)
        t.won = t.won + 1
        t.biggest = math.max(t.biggest, w.amount or 0)
    end
end

-- The leaderboard: everyone seated, best first. "net" is chips won or lost
-- against everything they bought in for (first stack, rebuys, top-ups).
function Session:Standings()
    local v = self.view
    local out = {}
    if not v then return out end
    for i, s in ipairs(v.seats) do
        local t = (self.stats or {})[s.name] or {}
        out[#out + 1] = {
            name = s.name, chips = s.chips, seat = i, place = s.place,
            net = s.chips - (v.stack or 0) * (1 + (s.rebuys or 0)),
            hands = t.hands or 0, won = t.won or 0, biggest = t.biggest or 0,
        }
    end
    local tourney = v.tourney ~= nil
    table.sort(out, function(a, b)
        if tourney then
            -- still in by chips, then those who are out by finishing place
            if (a.chips > 0) ~= (b.chips > 0) then return a.chips > 0 end
            if a.chips ~= b.chips then return a.chips > b.chips end
            if (a.place or 99) ~= (b.place or 99) then return (a.place or 99) < (b.place or 99) end
        end
        if a.net ~= b.net then return a.net > b.net end
        return a.seat < b.seat
    end)
    return out
end

-- Host: post the standings to group or guild chat.
function Session:PostStandings()
    if not self.isHost or not self.view then return false end
    local now = self.env.now()
    local wait = Session.INVITE_EVERY - (now - (self.lastStandings or -1000))
    if wait > 0 then
        self:Log(("You can post the standings again in %d seconds."):format(math.ceil(wait)))
        return false
    end
    local parts = {}
    for i, r in ipairs(self:Standings()) do
        parts[#parts + 1] = ("%d. %s %s%d"):format(i, r.name, r.net >= 0 and "+" or "", r.net)
    end
    local chat = self.env.net.Chat
    local lines, line = {}, "Hold'em standings after " .. (self.view.handNo or 0) .. " hands: "
    for i, part in ipairs(parts) do
        local add = part .. (i < #parts and ", " or "")
        if #line + #add > 240 then lines[#lines + 1] = line line = "" end
        line = line .. add
    end
    lines[#lines + 1] = line
    for _, l in ipairs(lines) do
        if not chat or not chat(l, self.scope) then
            self:Log(self.scope == "guild" and "You're not in a guild to post to." or "You're not in a group to post to.")
            return false
        end
    end
    self.lastStandings = now
    self:Log("Standings posted to " .. (self.scope == "guild" and "guild" or "group") .. " chat.")
    return true
end

-- Rebuilds the deck from the revealed secret and checks what we were shown.
function Session:Verify(h)
    local function fail(text) h.verified, h.verifyText = false, text end
    if not h.order or not h.secret then return fail("the host never announced the seat order.") end
    if ns.sha256(h.secret) ~= h.commit then return fail("the revealed deck does not match the sealed one.") end
    local deck = Cards.ShuffledDeck(h.secret, h.seedList)
    local per = (h.hole and #h.hole / 2) or ((self.view and self.view.game == "omaha") and 4 or 2)
    local holes, board = Cards.Deal(deck, #h.order, per)
    h.revealedHoles = {}
    for i, name in ipairs(h.order) do
        h.revealedHoles[name] = holes[i]
        if name == self.me and h.hole and h.hole ~= holes[i] then
            return fail("your cards were not the ones in the sealed deck.")
        end
    end
    local seen = (self.view and self.view.handNo == h.no) and self.view.board or ""
    if board:sub(1, #seen) ~= seen then return fail("the board was not the one in the sealed deck.") end
    h.fullBoard = board
    -- The best hand that was shown must be among the winners.
    if h.showdown and #h.shown > 0 then
        local best, bestNames = -1, {}
        for _, name in ipairs(h.shown) do
            local score = Cards.BestOf(h.revealedHoles[name], board)
            if score > best then best, bestNames = score, { name }
            elseif score == best then bestNames[#bestNames + 1] = name end
        end
        local winnerSet = {}
        for _, w in ipairs(h.winners) do winnerSet[w.name] = true end
        for _, name in ipairs(bestNames) do
            if not winnerSet[name] then return fail(name .. " had the best hand but was not paid.") end
        end
    end
    h.verified, h.verifyText = true, "Deck verified: the shuffle matched the seal."
end

-- What the UI needs to show the local player's options.
function Session:MyOptions()
    local v, h = self.view, self.hand
    if not v or not h or v.toAct ~= self.me or v.handNo ~= h.no then return end
    local me
    for _, p in ipairs(v.players) do if p.name == self.me then me = p end end
    local chips = 0
    for _, s in ipairs(v.seats) do if s.name == self.me then chips = s.chips end end
    if not me then return end
    local toCall = v.currentBet - me.bet
    local o = {}
    o.check = toCall <= 0
    o.call = math.min(math.max(toCall, 0), chips)
    o.maxTo = me.bet + chips
    if v.game == "omaha" then       -- pot limit
        local cap = v.currentBet + v.pot + math.max(toCall, 0)
        if cap < o.maxTo then o.maxTo, o.potLimit = cap, true end
    end
    o.minTo = math.min(v.currentBet + math.max(v.minRaise, v.bb), o.maxTo)
    o.canRaise = o.maxTo > v.currentBet and not me.noRaise
    o.isBet = v.currentBet == 0
    o.pot, o.currentBet, o.myBet = v.pot, v.currentBet, me.bet
    return o
end
