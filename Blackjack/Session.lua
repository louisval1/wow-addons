-- Session: the message protocol, the host role and the player role.
--
-- Every addon is a player. The player who opens a table is also its host:
-- the host runs the Engine (the dealer), and broadcasts the public table
-- state. The host is also a player at its own table and receives its own
-- messages through a local loopback. The house never runs out of chips.
--
-- Messages (fields joined with "^"):
--   Q                      anyone -> group/guild  who is hosting?
--   T^min^max^stack^seats^n^scope^rebuys^rules    host -> group/guild  a table is open
--     (rebuys: -1 unlimited, 0 off, N per player; rules: "h" dealer hits
--      soft 17, "s" late surrender allowed, "b" side bets offered)
--   J / L / B              player -> host      join / leave / rebuy
--   S^1 / S^0              player -> host      sit out from next round / back
--   Y^theme                player -> host      change the table style
--   P^round^amount^pp^t3   player -> host      my bet and side bets (0 takes it all back)
--   K^round^seed           player -> host      my random seed for this round
--   I^round^1|0            player -> host      insurance yes / no
--   A^round^kind           player -> host      hit / stand / double / split / surrender
--   U^...                  host   -> all       public table state
--   H^round^commit         host   -> all       bets closed, sha256 of the secret
--   D^round^order^seeds    host   -> all       who is in and the seeds used
--   R^round^secret^cards^wait  host -> all     reveal after the round: every
--                          card drawn in order (wait: seconds to next round)
--   W^name                 host   -> player    welcome: your seat name
--   M^text                 host   -> player    error message for you
--   X                      host   -> all       table closed
--
-- No message is private: in blackjack every card is dealt face up except
-- the dealer's hole card, which stays in the host's addon until the dealer
-- turns it over.

local _, ns = ...
local Engine, Cards = ns.Engine, ns.Cards

local Session = {}
Session.__index = Session
ns.Session = Session

Session.SEED_WAIT = 2.5      -- seconds the host waits for players' seeds
Session.BET_TIME = 15        -- after the first bet, seconds the others get
Session.BET_GRACE = 1.5      -- everyone has bet: deal after this pause
Session.INSURANCE_TIME = 12  -- seconds to decide on insurance
Session.NEXT_ROUND = 6       -- seconds from the result to the next bets,
                             -- plus a second for each card the dealer drew
Session.TABLE_TTL = 30       -- seconds a discovered table stays listed

local SEP = "^"
local E = Engine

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

-- env: { net = {Broadcast, Whisper, Me, SameName, IsMe, Reachable}, now = fn,
--        after = fn(sec, cb), random = fn() -> hex string, onChange = fn(session, what, data) }
function Session.New(env)
    local s = setmetatable({}, Session)
    s.sides = { pp = false, t3 = false }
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
    self.round = nil         -- my record of the current round (seal, seeds)
    self.paused = false
    self.deadline = nil
    self.scope = "group"     -- "group" or "guild"
    self.me = self.env.net.Me()   -- the host may tell us how it spells our name
end

function Session:Changed(what, data)
    if self.env.onChange then self.env.onChange(self, what, data) end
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
    self.env.net.Broadcast(msg, self.scope)
    self:OnPlayerMessage(msg, self.me)       -- loopback for the host's own seat
end

function Session:HostSendTo(name, msg)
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

local TO_HOST = { Q = true, J = true, L = true, B = true, S = true, Y = true, P = true, K = true, I = true, A = true }

function Session:OnMessage(body, sender, isWhisper)
    if not isWhisper and self:IsMe(sender) then return end   -- our own broadcast echo
    local kind = body:sub(1, 1)
    if TO_HOST[kind] then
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
    self.history = {}
    self.stats = Session.NewStats()
    self.engine:AddPlayer(self.me)
    self.isHost, self.host = true, self.me
    self.turnTime = math.max(10, tonumber(opts.turnTime) or 30)
    self.theme = opts.theme or "tavern"
    self.scope = opts.scope == "guild" and "guild" or "group"
    self.engine:OpenBetting()
    self:AdvertiseTable()
    self:BroadcastState(self.me .. " opened a blackjack table.")
    return true
end

function Session:Rules()
    local e = self.engine
    return (e.h17 and "h" or "") .. (e.surrender and "s" or "") .. (e.sideBets and "b" or "")
end

function Session:AdvertiseTable(target)
    local e = self.engine
    local msg = join("T", e.minBet, e.maxBet, e.stack, e.maxSeats, #e.seats, self.scope, e.rebuys, self:Rules())
    if target then self.env.net.Whisper(target, msg) else self.env.net.Broadcast(msg, self.scope) end
end

function Session:CloseTable()
    if not self.isHost then return end
    self.env.net.Broadcast("X", self.scope)
    self:ResetTable()
    self:Log("You closed the table.")
    self:Changed("table")
end

local function EncodeHand(h)
    local flags = (h.doubled and "d" or "") .. (h.split and "s" or "") .. (h.aces and "a" or "")
        .. (h.bj and "j" or "") .. (h.bust and "b" or "") .. (h.surrendered and "r" or "")
        .. (h.done and "x" or "")
    return table.concat({ table.concat(h.cards), h.bet, flags, h.result or "", h.payout or "" }, ",")
end

function Session:EncodeState(event)
    local e = self.engine
    local r = e.round
    local seats = {}
    for _, s in ipairs(e.seats) do
        seats[#seats + 1] = table.concat({ s.name, s.chips, s.rebuys or 0, s.away and "a" or "", s.bet or 0,
            s.pp or 0, s.t3 or 0 }, ":")
    end
    local players = {}
    local dealer = ""
    if r and r.order then
        for _, p in ipairs(r.order) do
            local hands = {}
            for _, h in ipairs(p.hands) do hands[#hands + 1] = EncodeHand(h) end
            local ins = p.insurance == nil and "" or p.insurance
            local side = ""
            if (p.pp or 0) > 0 or (p.t3 or 0) > 0 then
                side = table.concat({ p.pp or 0, p.ppCode or "", p.ppPay or "", p.t3 or 0, p.t3Code or "", p.t3Pay or "" }, ",")
            end
            players[#players + 1] = table.concat({ p.name, ins, p.net or "", table.concat(hands, "/"), p.left and "l" or "", side }, ":")
        end
        if r.dealer then
            local cards = {}
            for i, c in ipairs(r.dealer.cards) do
                cards[i] = (i == 2 and not r.dealer.revealed) and "??" or c
            end
            dealer = table.concat(cards)
        end
    end
    local timeLeft = ""
    if self.deadline then
        timeLeft = math.max(0, math.floor(self.deadline - self.env.now() + 0.5))
    end
    local toAct = r and r.phase == E.PLAY and r.order[r.toAct] and r.order[r.toAct].name or ""
    return join("U", r and r.no or 0, r and r.phase or 0, e.minBet, e.maxBet, e.stack,
        toAct, r and r.handIdx or "", timeLeft,
        table.concat(seats, ";"), table.concat(players, ";"), dealer, event,
        e.maxSeats, self.paused and "p" or "", self.theme or "", self.scope, e.rebuys, self:Rules())
end

function Session:BroadcastState(event)
    self:HostBroadcast(self:EncodeState(event))
end

-- A timer that only fires if nothing else has replaced it meanwhile.
function Session:SetDeadline(key, secs, fn)
    self.timerKey = key
    self.deadline = self.env.now() + secs
    self.env.after(secs + 0.2, function()
        if self.timerKey ~= key or not self.isHost then return end
        self.deadline = nil
        fn()
    end)
end

function Session:ClearDeadline()
    self.timerKey, self.deadline = nil, nil
end

-- Sets the timer that fits the phase we're in. Called after every change.
function Session:ArmTimers()
    local e = self.engine
    local r = e.round
    if not r then return self:ClearDeadline() end
    if r.phase == E.BETTING then
        if e:HasBets() and not self.paused then
            local key = "bet:" .. r.no
            if e:BettingComplete() then
                key = key .. ":all"
                if self.timerKey ~= key then
                    self.timerKey = key
                    self.env.after(Session.BET_GRACE, function()
                        if self.timerKey == key then self:CloseBets() end
                    end)
                end
            elseif self.timerKey ~= key then
                self:SetDeadline(key, Session.BET_TIME, function() self:CloseBets() end)
            end
        elseif self.timerKey and self.timerKey:find("^bet:") then
            self:ClearDeadline()          -- the only bet was taken back
        end
    elseif r.phase == E.INSURANCE then
        local key = "ins:" .. r.no
        if self.timerKey ~= key then
            self:SetDeadline(key, Session.INSURANCE_TIME, function()
                e:EndInsurance()
                self:AfterChange("Insurance closed.")
            end)
        end
    elseif r.phase == E.PLAY then
        local p = r.order[r.toAct]
        local key = "turn:" .. r.no .. ":" .. r.toAct .. ":" .. r.handIdx .. ":" .. #(p.hands[r.handIdx].cards)
        if self.timerKey ~= key then
            self:SetDeadline(key, self.turnTime, function()
                local o = e:Options()
                if not o then return end
                self:HostAct(o.name, "stand", p.name .. " ran out of time.")
            end)
        end
    else
        self:ClearDeadline()
    end
end

-- Bets are in: lock them, seal the shoe, and ask for seeds.
function Session:CloseBets()
    local e = self.engine
    if not self.isHost or not e.round or e.round.phase ~= E.BETTING then return end
    local secret = self.env.random() .. self.env.random()
    local commit, err = e:CloseBetting(secret)
    if not commit then return self:Log(err) end
    local r = e.round
    self:ClearDeadline()
    self:BroadcastState("Bets are in. Shuffling...")
    self:HostBroadcast(join("H", r.no, commit))
    local no = r.no
    self.env.after(Session.SEED_WAIT, function() self:DealIfReady(no, true) end)
end

function Session:DealIfReady(no, force)
    local e = self.engine
    local r = e and e.round
    if not r or r.no ~= no or r.phase ~= E.SEALING then return end
    if not force and not e:HaveAllSeeds() then return end
    e:Deal()
    -- how long the players' screens take to show the deal
    r.dealShownAt = self.env.now() + 1 + 0.42 * #r.seq
    local order = {}
    for _, p in ipairs(r.order) do order[#order + 1] = p.name end
    self:HostBroadcast(join("D", r.no, table.concat(order, ","), table.concat(r.seedList, ",")))
    local up = r.dealer.cards[1]
    local event = "Round #" .. r.no .. " dealt. The dealer shows " .. Cards.Describe({ up }) .. "."
    if r.phase == E.INSURANCE then event = "The dealer shows an ace. Insurance?" end
    self:AfterChange(event)
end

local VERBS = { hit = "hits", stand = "stands", double = "doubles down", split = "splits", surrender = "surrenders" }

function Session:HostAct(name, kind, prefix)
    local e = self.engine
    local ok, err = e:Act(name, kind)
    if not ok then return false, err end
    local a = e.lastAction
    local text = name .. " " .. (VERBS[a.kind] or a.kind)
    self:AfterChange((prefix and (prefix .. " ") or "") .. text .. ".")
    return true
end

-- After every change: send the state, set timers, and when the round is
-- over reveal the seal and schedule the next round.
function Session:AfterChange(event)
    local e = self.engine
    local r = e.round
    if r and r.phase == E.DONE and not r.revealed then
        r.revealed = true
        self:ClearDeadline()
        local drawn = math.max(0, #r.dealer.cards - 2)
        local wait = Session.NEXT_ROUND + drawn + #r.order * 0.5
            + math.max(0, (r.dealShownAt or 0) - self.env.now())
        self:BroadcastState(event)
        self:HostBroadcast(join("R", r.no, r.secret, table.concat(r.seq), wait))
        local no = r.no
        self.env.after(wait, function() self:NextRound(no) end)
    else
        self:ArmTimers()
        self:BroadcastState(event)
    end
end

function Session:NextRound(no)
    local e = self.engine
    if not self.isHost or not e.round or (no and e.round.no ~= no) or e.round.phase ~= E.DONE then return end
    if self.paused then return end
    e:OpenBetting()
    self:AfterChange("Place your bets for round #" .. e.round.no .. ".")
end

function Session:SetPaused(paused)
    if not self.isHost then return end
    self.paused = paused
    local r = self.engine.round
    if paused and r and r.phase == E.BETTING then self:ClearDeadline() end
    self:BroadcastState(paused and "The host paused the game after this round." or "The host resumed the game.")
    if not paused then
        if r and r.phase == E.DONE then self:NextRound() else self:ArmTimers() self:BroadcastState() end
    end
end

-- Host button: close the bets now instead of waiting for the timer.
function Session:DealNow()
    local r = self.engine and self.engine.round
    if self.isHost and r and r.phase == E.BETTING and self.engine:HasBets() then self:CloseBets() end
end

function Session:OnHostMessage(body, sender)
    local f = split(body, SEP)
    local kind = f[1]
    local e = self.engine
    local r = e.round
    if kind == "Q" then
        self:AdvertiseTable(sender ~= self.me and sender or nil)
    elseif kind == "J" then
        if not self:Reachable(sender) then return end
        local _, seated = e:FindSeat(sender)
        -- Tell the player how the host spells their name: that is their seat.
        self:HostSendTo(sender, join("W", sender))
        if seated then
            -- A seated player rejoining (usually after /reload): resend the seal.
            if r and r.order and r.phase > E.BETTING then
                self:HostSendTo(sender, join("H", r.no, r.commit, "r"))
                if r.seedList then
                    local order = {}
                    for _, p in ipairs(r.order) do order[#order + 1] = p.name end
                    self:HostSendTo(sender, join("D", r.no, table.concat(order, ","), table.concat(r.seedList, ",")))
                end
            end
            self:BroadcastState()
            return
        end
        local ok, err = e:AddPlayer(sender)
        if not ok then
            self:HostSendTo(sender, join("M", err))
            return
        end
        local wait = (r and r.phase ~= E.BETTING) and " and can bet next round" or ""
        self:AfterChange(sender .. " joined the table" .. wait .. ".")
    elseif kind == "L" then
        self:RemovePlayer(sender, sender .. " left the table.")
    elseif kind == "S" then
        local away = f[2] == "1"
        local _, seat = e:FindSeat(sender)
        if seat and (seat.away or false) ~= away and e:SetAway(sender, away) then
            self:AfterChange(sender .. (away and " is sitting out." or " is back in."))
        end
    elseif kind == "B" then
        local ok, err = e:Rebuy(sender)
        if not ok then
            self:HostSendTo(sender, join("M", err))
        else
            self:AfterChange(sender .. " rebought for " .. e.stack .. ".")
        end
    elseif kind == "P" then
        if not r or r.no ~= tonumber(f[2]) then return end
        local amount = tonumber(f[3]) or 0
        local pp, t3 = tonumber(f[4]) or 0, tonumber(f[5]) or 0
        local ok, err = e:PlaceBet(sender, amount, pp, t3)
        if not ok then
            self:HostSendTo(sender, join("M", err))
        else
            local _, seat = e:FindSeat(sender)
            local sides = {}
            if seat and (seat.pp or 0) > 0 then sides[#sides + 1] = seat.pp .. " on Perfect Pairs" end
            if seat and (seat.t3 or 0) > 0 then sides[#sides + 1] = seat.t3 .. " on 21+3" end
            local extra = #sides > 0 and (" (+" .. table.concat(sides, ", ") .. ")") or ""
            self:AfterChange(amount > 0 and (sender .. " bets " .. amount .. extra .. ".") or (sender .. " took their bet back."))
        end
    elseif kind == "K" then
        if r and r.no == tonumber(f[2]) then
            e:AddSeed(sender, f[3])
            self:DealIfReady(r.no)
        end
    elseif kind == "I" then
        if not r or r.no ~= tonumber(f[2]) then return end
        local yes = f[3] == "1"
        local ok, err = e:Insure(sender, yes)
        if not ok then
            self:HostSendTo(sender, join("M", err))
        else
            local ended = r.phase ~= E.INSURANCE
            local text = sender .. (yes and " takes insurance." or " declines insurance.")
            if ended then
                text = text .. (r.dealerBJ and " The dealer has blackjack!" or " The dealer doesn't have blackjack.")
            end
            self:AfterChange(text)
        end
    elseif kind == "Y" then
        self:HostSetTheme(f[2], sender)
    elseif kind == "A" then
        if not r or r.no ~= tonumber(f[2]) then return end
        local ok, err = self:HostAct(sender, f[3])
        if not ok then self:HostSendTo(sender, join("M", err)) end
    end
end

-- The table style is shared: whoever presses Table style changes it for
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
    e:RemovePlayer(name)
    self:AfterChange(event)
end

function Session:Reachable(name)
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
    self.history = {}
    self.stats = Session.NewStats()
    local t = self.tables[host]
    self.scope = t and t.scope or self.scope or "group"
    self:SendToHost("J")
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

function Session:Leave()
    if self.isHost then return self:CloseTable() end
    if self.host or self.pendingHost then self:SendToHost("L") end
    self:ResetTable()
    self:Log("You left the table.")
    self:Changed("table")
end

-- Side bets ride along with the main bet: self.sides.pp / .t3 switch the
-- Perfect Pairs and 21+3 bets on, each for the table's minimum bet, while
-- there are chips to cover them.
function Session:SideAmounts(amount)
    local v = self.view
    local seat = self:MySeat()
    if not v or not v.sideBets or not seat or (amount or 0) <= 0 then return 0, 0 end
    local avail = seat.chips + (seat.bet or 0) + (seat.pp or 0) + (seat.t3 or 0) - amount
    local pp, t3 = 0, 0
    if self.sides.pp and avail >= v.minBet then pp, avail = v.minBet, avail - v.minBet end
    if self.sides.t3 and avail >= v.minBet then t3 = v.minBet end
    return pp, t3
end

function Session:Bet(amount)
    local v = self.view
    if not v then return end
    self.lastBet = (amount or 0) > 0 and amount or self.lastBet
    local pp, t3 = self:SideAmounts(amount)
    self:SendToHost(join("P", v.round, amount or 0, pp, t3))
end

function Session:Insure(yes)
    local v = self.view
    if not v then return end
    self:SendToHost(join("I", v.round, yes and 1 or 0))
end

function Session:Act(kind)
    local v = self.view
    if not v then return end
    self:SendToHost(join("A", v.round, kind))
end

function Session:Rebuy()
    self:SendToHost("B")
end

function Session:SetAway(away)
    self:SendToHost(join("S", away and "1" or "0"))
end

local function DecodeHand(str)
    local f = split(str, ",")
    local flags = f[3] or ""
    return {
        cards = Cards.Split(f[1] or ""), bet = tonumber(f[2]) or 0,
        doubled = flags:find("d") ~= nil, split = flags:find("s") ~= nil, aces = flags:find("a") ~= nil,
        bj = flags:find("j") ~= nil, bust = flags:find("b") ~= nil, surrendered = flags:find("r") ~= nil,
        done = flags:find("x") ~= nil,
        result = (f[4] or "") ~= "" and f[4] or nil, payout = tonumber(f[5]),
    }
end

local function DecodeState(f)
    local v = {
        round = tonumber(f[2]) or 0, phase = tonumber(f[3]) or 0,
        minBet = tonumber(f[4]) or 1, maxBet = tonumber(f[5]) or 1, stack = tonumber(f[6]) or 0,
        toAct = f[7] ~= "" and f[7] or nil, handIdx = tonumber(f[8]),
        timeLeft = tonumber(f[9]),
        seats = {}, players = {}, dealer = Cards.Split(f[12] or ""), event = f[13],
        maxSeats = tonumber(f[14]) or 6, paused = f[15] == "p",
        theme = (f[16] or "") ~= "" and f[16] or nil,
        scope = f[17] == "guild" and "guild" or "group",
        rebuys = tonumber(f[18]) or -1,
        h17 = (f[19] or ""):find("h") ~= nil, surrender = (f[19] or ""):find("s") ~= nil,
        sideBets = (f[19] or ""):find("b") ~= nil,
    }
    for entry in (f[10] or ""):gmatch("[^;]+") do
        local p = split(entry, ":")
        v.seats[#v.seats + 1] = {
            name = p[1], chips = tonumber(p[2]) or 0, rebuys = tonumber(p[3]) or 0,
            away = p[4] == "a", bet = tonumber(p[5]) or 0, pp = tonumber(p[6]) or 0, t3 = tonumber(p[7]) or 0,
        }
    end
    for entry in (f[11] or ""):gmatch("[^;]+") do
        local p = split(entry, ":")
        local pl = { name = p[1], insurance = tonumber(p[2]), net = tonumber(p[3]), hands = {}, left = p[5] == "l" }
        for hs in (p[4] or ""):gmatch("[^/]+") do pl.hands[#pl.hands + 1] = DecodeHand(hs) end
        if (p[6] or "") ~= "" then
            local sd = split(p[6], ",")
            pl.pp, pl.ppCode, pl.ppPay = tonumber(sd[1]) or 0, (sd[2] or "") ~= "" and sd[2] or nil, tonumber(sd[3])
            pl.t3, pl.t3Code, pl.t3Pay = tonumber(sd[4]) or 0, (sd[5] or "") ~= "" and sd[5] or nil, tonumber(sd[6])
        end
        v.players[#v.players + 1] = pl
    end
    return v
end
Session.DecodeState = DecodeState

function Session:OnPlayerMessage(body, sender)
    local f = split(body, SEP)
    local kind = f[1]

    if kind == "T" then
        local now = self.env.now()
        local isNew = not self.tables[sender]
        self.tables[sender] = {
            host = sender, minBet = tonumber(f[2]), maxBet = tonumber(f[3]), stack = tonumber(f[4]),
            maxSeats = tonumber(f[5]) or 6, count = tonumber(f[6]) or 0, seen = now,
            scope = f[7] == "guild" and "guild" or "group",
            rebuys = tonumber(f[8]) or -1,
            h17 = (f[9] or ""):find("h") ~= nil, surrender = (f[9] or ""):find("s") ~= nil,
            sideBets = (f[9] or ""):find("b") ~= nil,
        }
        -- A table that showed up without us asking: someone just opened one.
        if isNew and not self.host and now - (self.lastQuery or -100) > 5 then
            self:Changed("newtable", self.tables[sender])
        end
        self:Changed("tables")
        return
    end

    local myHost = self.host or self.pendingHost
    if not self:Same(sender, myHost) then return end

    if kind == "W" then
        if f[2] and f[2] ~= "" then self.me = f[2] end
        if not self.host then
            self.host, self.pendingHost = sender, nil
            self:Log("You joined " .. sender .. "'s table.")
        end
        self:Changed("table")
    elseif kind == "U" then
        local v = DecodeState(f)
        local seated = false
        for _, s in ipairs(v.seats) do if s.name == self.me then seated = true end end
        if not seated and not self.host then
            -- No welcome yet: fall back to a looser name match.
            for _, s in ipairs(v.seats) do
                if self:IsMe(s.name) then seated = true self.me = s.name end
            end
        end
        if not seated then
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
        if not self.isHost then self.scope = v.scope end
        self.view = v
        if v.event and v.event ~= "" then self:Log(v.event) end
        self:Changed("state")
    elseif kind == "H" then
        local no = tonumber(f[2])
        self.round = { no = no, commit = f[3], seed = self.env.random(), resync = f[4] == "r" }
        if not self.round.resync then self:SendToHost(join("K", no, self.round.seed)) end
        self:Changed("round")
    elseif kind == "D" then
        local rd = self.round
        if not rd or rd.no ~= tonumber(f[2]) then return end
        rd.order = split(f[3] or "", ",")
        rd.seedList = (f[4] or "") ~= "" and split(f[4], ",") or {}
        if not rd.resync then
            rd.inRound = false
            for _, n in ipairs(rd.order) do if n == self.me then rd.inRound = true end end
            if rd.inRound then
                local used = false
                for _, entry in ipairs(rd.seedList) do
                    if entry == self.me .. "=" .. rd.seed then used = true end
                end
                if not used then self:Log("Note: your shuffle seed arrived too late for this round.") end
            end
        end
        self:Changed("round")
    elseif kind == "R" then
        local rd = self.round
        if not rd or rd.no ~= tonumber(f[2]) then return end
        rd.secret = f[3]
        rd.seq = Cards.Split(f[4] or "")
        self:Verify(rd)
        if rd.verified == false then self:Log("|cffff4040Shoe check FAILED: " .. rd.verifyText .. "|r") end
        self:RecordHistory(rd)
        rd.done = true
        rd.doneAt = self.env.now()
        rd.nextIn = tonumber(f[5]) or Session.NEXT_ROUND
        self:Changed("reveal")
    elseif kind == "M" then
        self:Log("|cffff8040" .. (f[2] or "") .. "|r")
    elseif kind == "X" then
        self:ResetTable()
        self:Log(sender .. " closed the table.")
        self:Changed("table")
    end
end

-- Round history, newest first, for the side panel.
Session.HISTORY_MAX = 50
-- Your results since you sat down at this table.
function Session.NewStats()
    return { rounds = 0, net = 0, best = 0, worst = 0, bj = 0, W = 0, L = 0, P = 0 }
end

-- Everyone at the table, most chips won first: net counts chips in front
-- of them and on the table, less every stack they bought.
function Session:Leaderboard()
    local v = self.view
    local list = {}
    if not v then return list end
    for _, s in ipairs(v.seats) do
        local held = s.chips + (s.bet or 0) + (s.pp or 0) + (s.t3 or 0)
        for _, p in ipairs(v.players) do
            if p.name == s.name and v.phase < E.DONE then
                for _, h in ipairs(p.hands) do held = held + h.bet end
                held = held + (p.insurance or 0) + (p.pp or 0) + (p.t3 or 0)
            end
        end
        list[#list + 1] = { name = s.name, chips = held, net = held - v.stack * (1 + (s.rebuys or 0)) }
    end
    table.sort(list, function(a, b) return a.net > b.net or (a.net == b.net and a.name < b.name) end)
    return list
end

function Session:RecordHistory(rd)
    local v = self.view
    if not v or v.round ~= rd.no then return end
    self.history = self.history or {}
    local entry = { no = rd.no, dealer = table.concat(v.dealer), players = {} }
    for _, p in ipairs(v.players) do
        local results = {}
        for _, h in ipairs(p.hands) do results[#results + 1] = h.result or "?" end
        entry.players[#entry.players + 1] = { name = p.name, net = p.net or 0, results = results }
        if p.name == self.me then entry.mine = entry.players[#entry.players] end
    end
    if entry.mine then
        local st = self.stats or Session.NewStats()
        self.stats = st
        local net = entry.mine.net
        st.rounds, st.net = st.rounds + 1, st.net + net
        if net > st.best then st.best = net end
        if net < st.worst then st.worst = net end
        for _, code in ipairs(entry.mine.results) do
            if code == "B" then st.bj, st.W = st.bj + 1, st.W + 1
            elseif code == "W" then st.W = st.W + 1
            elseif code == "P" then st.P = st.P + 1
            else st.L = st.L + 1 end
        end
    end
    -- one line in the log for the round, coloured by who won and lost
    local parts = {}
    for _, pl in ipairs(entry.players) do
        local who = pl == entry.mine and "you" or (pl.name:match("^%S+") or pl.name)
        local n = pl.net
        local col = n > 0 and "60e060" or n < 0 and "ff7060" or "c8c8c8"
        local amt = n > 0 and ("+" .. n) or n < 0 and tostring(n) or "even"
        parts[#parts + 1] = "|cff" .. col .. who .. " " .. amt .. "|r"
    end
    local dealerCards = Cards.Split(entry.dealer)
    self:Log("Round #" .. rd.no .. ": dealer " .. Cards.Describe(dealerCards):lower() .. ". " .. table.concat(parts, ", ") .. ".")
    table.insert(self.history, 1, entry)
    while #self.history > Session.HISTORY_MAX do table.remove(self.history) end
    self:Changed("history")
end

-- Rebuilds the shoe from the revealed secret and checks every card that was
-- dealt, the dealer's play, and every payout.
function Session:Verify(rd)
    local v = self.view
    local function fail(text) rd.verified, rd.verifyText = false, text end
    if not rd.seedList or not rd.order then return fail("the host never announced the seeds.") end
    if ns.sha256(rd.secret) ~= rd.commit then return fail("the revealed shoe does not match the sealed one.") end
    if not v or v.round ~= rd.no or v.phase ~= E.DONE then return fail("the final table state went missing.") end
    local shoe = Cards.ShuffledShoe(rd.secret, rd.seedList)
    for i, c in ipairs(rd.seq) do
        if shoe[i] ~= c then return fail("card " .. i .. " was not the next card in the sealed shoe.") end
    end
    -- Every card on the table was drawn, and nothing else was.
    local count = {}
    for _, c in ipairs(rd.seq) do count[c] = (count[c] or 0) + 1 end
    local function take(c)
        if not count[c] or count[c] == 0 then return false end
        count[c] = count[c] - 1
        return true
    end
    for _, c in ipairs(v.dealer) do
        if not take(c) then return fail("the dealer had a card that was never drawn.") end
    end
    for _, p in ipairs(v.players) do
        for _, h in ipairs(p.hands) do
            for _, c in ipairs(h.cards) do
                if not take(c) then return fail(p.name .. " had a card that was never drawn.") end
            end
        end
    end
    for _, n in pairs(count) do
        if n ~= 0 then return fail("a drawn card never reached the table.") end
    end
    -- The dealer's two cards came from the right places in the deal.
    local n = #rd.order
    if v.dealer[1] ~= rd.seq[n + 1] or v.dealer[2] ~= rd.seq[2 * n + 2] then
        return fail("the dealer's first two cards were out of order.")
    end
    -- The dealer drew by the house rules.
    local needs = false
    for _, p in ipairs(v.players) do
        for _, h in ipairs(p.hands) do
            if not (h.bust or h.surrendered or h.bj) and not p.left then needs = true end
        end
    end
    local dealerBJ = Cards.IsBlackjack({ v.dealer[1], v.dealer[2] })
    if needs and not dealerBJ then
        for k = 2, #v.dealer do
            local sofar = { unpack(v.dealer, 1, k) }
            local hits = Cards.DealerHits(sofar, v.h17)
            if (k < #v.dealer) ~= hits then return fail("the dealer didn't follow the drawing rules.") end
        end
    elseif #v.dealer ~= 2 then
        return fail("the dealer drew cards it didn't need.")
    end
    -- Every hand was paid what the rules say.
    for _, p in ipairs(v.players) do
        if not p.left then
            for _, h in ipairs(p.hands) do
                local result, payout = Engine.Settle(h, v.dealer)
                if result ~= h.result or payout ~= h.payout then
                    return fail(p.name .. " was paid the wrong amount.")
                end
            end
        end
    end
    -- Side bets were paid what the rules say.
    -- (A player's first two cards are the k-th and (n+1+k)-th cards drawn,
    -- whatever splits did to the hands afterwards.)
    for k, name in ipairs(rd.order) do
        local p
        for _, q in ipairs(v.players) do if q.name == name then p = q end end
        if p and not p.left and ((p.pp or 0) > 0 or (p.t3 or 0) > 0) then
            local check = { pp = p.pp, t3 = p.t3, hands = { { cards = { rd.seq[k], rd.seq[n + 1 + k] } } } }
            Engine.SettleSides(check, v.dealer[1])
            if check.ppPay ~= (p.ppPay or 0) or check.t3Pay ~= (p.t3Pay or 0) then
                return fail(p.name .. "'s side bets were paid the wrong amount.")
            end
        end
    end
    rd.verified, rd.verifyText = true, "Shoe verified: every card matched the seal."
end

---------------------------------------------------------------------------
-- Helpers for the UI
---------------------------------------------------------------------------

function Session:MySeat()
    local v = self.view
    if not v then return end
    for _, s in ipairs(v.seats) do if s.name == self.me then return s end end
end

function Session:MyPlayer()
    local v = self.view
    if not v then return end
    for _, p in ipairs(v.players) do if p.name == self.me then return p end end
end

-- What the local player may do right now (mirrors Engine:Options).
function Session:MyOptions()
    local v = self.view
    if not v or v.phase ~= E.PLAY or v.toAct ~= self.me then return end
    local p, s = self:MyPlayer(), self:MySeat()
    local hand = p and p.hands[v.handIdx or 0]
    if not hand or not s then return end
    local two = #hand.cards == 2
    return {
        hand = v.handIdx, hit = true, stand = true,
        double = two and s.chips >= hand.bet,
        split = two and Cards.Value(hand.cards[1]) == Cards.Value(hand.cards[2]) and s.chips >= hand.bet
            and #p.hands < Engine.MAX_HANDS,
        surrender = v.surrender and two and #p.hands == 1 and not hand.split,
        bet = hand.bet, total = Cards.Total(hand.cards),
    }
end

-- Insurance question for me: returns its cost, or nil when not asked.
function Session:MyInsurance()
    local v = self.view
    if not v or v.phase ~= E.INSURANCE then return end
    local p, s = self:MyPlayer(), self:MySeat()
    if not p or p.insurance ~= nil or not s then return end
    local cost = math.max(1, math.floor(p.hands[1].bet / 2))
    return cost, s.chips >= cost
end
