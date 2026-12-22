-- Engine: the host's authoritative game of No-Limit Texas Hold'em.
-- Pure Lua (no WoW calls), so the whole game can be simulated offline.
-- Only the host runs an Engine; everyone else renders the state it sends.

local _, ns = ...
local Cards = ns.Cards

local Engine = {}
Engine.__index = Engine
ns.Engine = Engine

Engine.PREFLOP, Engine.FLOP, Engine.TURN, Engine.RIVER, Engine.DONE = 0, 1, 2, 3, 4
Engine.STREET_NAMES = { [0] = "Pre-flop", "Flop", "Turn", "River", "Hand over" }
local BOARD_COUNT = { [0] = 0, 3, 4, 5, 5 }

function Engine.New(opts)
    local e = setmetatable({}, Engine)
    e.sb = opts.sb or 10
    e.bb = opts.bb or 20
    e.stack = opts.stack or 1000
    e.maxSeats = opts.maxSeats or 6
    -- Rebuys each player may take: -1 unlimited, 0 off, N a set number.
    e.rebuys = tonumber(opts.rebuys) or -1
    -- Tournament: minutes per blind level (0 = an ordinary cash game). No
    -- rebuys, nobody joins once it has started, and players who run out of
    -- chips are out and get a finishing place.
    e.tourney = math.max(0, tonumber(opts.tourney) or 0)
    if e.tourney > 0 then e.rebuys = 0 end
    e.baseSb, e.baseBb, e.level = e.sb, e.bb, 1
    -- The game: Hold'em (two cards each, no limit) unless "omaha" (four
    -- cards each, exactly two of them count, and no bet bigger than the pot).
    e.game = opts.game == "omaha" and "omaha" or nil
    e.holeCards = e.game == "omaha" and 4 or 2
    e.seats = {}        -- { name=, chips=, rebuys=used }
    e.button = 0        -- index into seats
    e.handNo = 0
    e.hand = nil
    return e
end

---------------------------------------------------------------------------
-- Seating
---------------------------------------------------------------------------

-- Blind levels: the starting blinds times these.
Engine.LEVELS = { 1, 1.5, 2, 3, 4, 6, 8, 12, 16, 24, 32, 48, 64, 96, 128 }

-- Sets the blind level. Call it between hands only.
function Engine:SetLevel(n)
    n = math.max(1, math.min(#Engine.LEVELS, math.floor(tonumber(n) or 1)))
    self.level = n
    local m = Engine.LEVELS[n]
    self.sb = math.max(1, math.floor(self.baseSb * m + 0.5))
    self.bb = math.max(self.sb, math.floor(self.baseBb * m + 0.5))
end

-- The one player left with chips once a tournament has been played down.
function Engine:Champion()
    if self.tourney <= 0 or self.handNo == 0 then return end
    if self.hand and self.hand.street < Engine.DONE then return end
    local left
    for _, s in ipairs(self.seats) do
        if s.chips > 0 then
            if left then return end
            left = s
        end
    end
    if left then left.place = 1 return left.name end
end

function Engine:FindSeat(name)
    for i, s in ipairs(self.seats) do
        if s.name == name then return i, s end
    end
end

function Engine:AddPlayer(name)
    if self:FindSeat(name) then return true end
    if #self.seats >= self.maxSeats then return false, "The table is full." end
    if self.tourney > 0 and self.handNo > 0 then return false, "The tournament has already started. You can watch it." end
    table.insert(self.seats, { name = name, chips = self.stack, rebuys = 0 })
    return true
end

-- Removes a player. If they are in the current hand they are folded first.
function Engine:RemovePlayer(name)
    local i = self:FindSeat(name)
    if not i then return end
    local h = self.hand
    if h and h.street == -1 then
        -- Sealed but not dealt yet: nothing has been bet, so call the hand
        -- off. The host starts a fresh one without this player.
        if self:InHand(name) then self.hand = nil end
    elseif h and h.street < Engine.DONE then
        local p = self:InHand(name)
        if p and not p.folded then
            if h.order[h.toAct] == p then
                self:Act(name, "fold")
            else
                p.folded, p.last = true, "fold"
                self:Advance(true)
            end
        end
    end
    table.remove(self.seats, i)
    if self.button >= i then self.button = self.button - 1 end
end

-- Rebuys left for a seat: nil means unlimited.
function Engine:RebuysLeft(s)
    if self.rebuys < 0 then return nil end
    return math.max(0, self.rebuys - (s.rebuys or 0))
end

-- A busted player can take a fresh stack, but only between hands.
function Engine:Rebuy(name)
    local _, s = self:FindSeat(name)
    if not s then return false, "You're not at this table." end
    if s.chips > 0 then return false, "You still have chips." end
    if self.hand and self.hand.street < Engine.DONE then
        return false, "You can rebuy once this hand is over."
    end
    if self.rebuys == 0 then return false, "Rebuys are off at this table." end
    local left = self:RebuysLeft(s)
    if left and left <= 0 then return false, "You have no rebuys left." end
    s.chips = self.stack
    s.rebuys = (s.rebuys or 0) + 1
    return true
end

-- Top up: a short stack goes back to the starting amount. It uses one of
-- the player's rebuys and, like a rebuy, only happens between hands: asked
-- for during a hand it waits until the next deal. Asking again while it
-- waits cancels it. Returns true plus "done", "queued" or "cancelled".
function Engine:TopUp(name)
    local _, s = self:FindSeat(name)
    if not s then return false, "You're not at this table." end
    if s.topup then s.topup = nil return true, "cancelled" end
    if s.chips <= 0 then return self:Rebuy(name) end
    if s.chips >= self.stack then return false, "You already have a full stack." end
    if self.rebuys == 0 then return false, "Rebuys and top-ups are off at this table." end
    local left = self:RebuysLeft(s)
    if left and left <= 0 then return false, "You have no rebuys left." end
    if self.hand and self.hand.street < Engine.DONE then
        s.topup = true
        return true, "queued"
    end
    s.chips = self.stack
    s.rebuys = (s.rebuys or 0) + 1
    return true, "done"
end

-- Gives out the top-ups that were waiting for the hand to end.
function Engine:ApplyTopUps()
    local names = {}
    if self.hand and self.hand.street < Engine.DONE then return names end
    for _, s in ipairs(self.seats) do
        if s.topup then
            s.topup = nil
            local left = self:RebuysLeft(s)
            if s.chips < self.stack and self.rebuys ~= 0 and not (left and left <= 0) then
                s.chips = self.stack
                s.rebuys = (s.rebuys or 0) + 1
                names[#names + 1] = s.name
            end
        end
    end
    return names
end

function Engine:InHand(name)
    if not self.hand then return end
    for _, p in ipairs(self.hand.order) do
        if p.name == name then return p end
    end
end

---------------------------------------------------------------------------
-- Starting a hand: BeginHand (commit) -> AddSeed (per player) -> Deal
---------------------------------------------------------------------------

-- A seat is dealt in when it has chips and isn't sitting out.
-- (In a tournament sitting out doesn't spare you the blinds: you are dealt
-- in and folded.)
local function Active(s, e) return s.chips > 0 and (not s.away or (e ~= nil and e.tourney > 0)) end
Engine.Active = Active

-- Sit out from the next hand on (or come back). A hand in progress is not
-- affected: you play it out, or fold it yourself.
function Engine:SetAway(name, away)
    local _, s = self:FindSeat(name)
    if not s then return false end
    s.away = away and true or nil
    return true
end

function Engine:CanStart()
    if self.hand and self.hand.street < Engine.DONE then return false, "A hand is in progress." end
    -- Top-ups asked for during the last hand are given out first: one of
    -- them may be what lets the next hand start.
    local given = self:ApplyTopUps()
    if #given > 0 then
        self.toppedUp = self.toppedUp or {}
        for _, name in ipairs(given) do self.toppedUp[#self.toppedUp + 1] = name end
    end
    local n = 0
    for _, s in ipairs(self.seats) do
        if Active(s, self) then n = n + 1 end
    end
    if n < 2 then return false, "Need at least 2 players with chips who aren't sitting out." end
    return true
end

-- secret: host's random secret string. Returns the commitment hash.
function Engine:BeginHand(secret)
    local ok, err = self:CanStart()
    if not ok then return nil, err end
    -- Move the button to the next seat that has chips.
    local n = #self.seats
    for step = 1, n do
        local i = ((self.button + step - 1) % n) + 1
        if Active(self.seats[i], self) then self.button = i break end
    end
    -- Players in this hand, starting left of the button, button last.
    local order = {}
    for step = 1, n do
        local s = self.seats[((self.button + step - 1) % n) + 1]
        if Active(s, self) then
            order[#order + 1] = { name = s.name, seat = s, bet = 0, total = 0, start = s.chips }
        end
    end
    self.handNo = self.handNo + 1
    self.hand = {
        no = self.handNo, order = order, secret = secret,
        commit = ns.sha256(secret), seeds = {}, street = -1, board = "",
    }
    return self.hand.commit
end

function Engine:AddSeed(name, seed)
    local h = self.hand
    if not h or h.street ~= -1 then return end
    if type(seed) ~= "string" or not seed:match("^%x+$") or #seed > 32 then return end
    if self:InHand(name) then h.seeds[name] = seed end
end

-- The seeds actually used, in seat order, as "name=seed" strings.
function Engine:SeedList()
    local list = {}
    for _, p in ipairs(self.hand.order) do
        local s = self.hand.seeds[p.name]
        if s then list[#list + 1] = p.name .. "=" .. s end
    end
    return list
end

function Engine:Deal()
    local h = self.hand
    if not h or h.street ~= -1 then return end
    h.seedList = self:SeedList()
    local deck = Cards.ShuffledDeck(h.secret, h.seedList)
    local holes, board = Cards.Deal(deck, #h.order, self.holeCards)
    for k, p in ipairs(h.order) do p.hole = holes[k] end
    h.fullBoard = board
    h.street = Engine.PREFLOP
    h.minRaise = self.bb
    h.currentBet = 0

    local n = #h.order
    local sbP, bbP, first
    if n == 2 then
        sbP, bbP, first = h.order[2], h.order[1], 2     -- button is small blind
    else
        sbP, bbP, first = h.order[1], h.order[2], (3 - 1) % n + 1
    end
    self:Post(sbP, self.sb, "sb")
    self:Post(bbP, self.bb, "bb")
    h.currentBet = math.max(sbP.bet, bbP.bet, self.bb)
    h.toAct = first
    -- Blinds have not "acted": the big blind keeps its option.
    if not self:CanAct(h.order[first]) or self:StreetComplete() then
        self:Advance(true)
    end
    return true
end

function Engine:Post(p, amount, label)
    local pay = math.min(amount, p.seat.chips)
    p.seat.chips = p.seat.chips - pay
    p.bet = p.bet + pay
    p.total = p.total + pay
    p.last = label
    if p.seat.chips == 0 then p.allin = true end
end

---------------------------------------------------------------------------
-- Betting
---------------------------------------------------------------------------

function Engine:CanAct(p)
    return p and not p.folded and not p.allin
end

-- What the player to act may do: { check=bool, call=amount, minTo=, maxTo= }
-- Pot limit (Omaha): the most anyone may raise to is a call plus what the
-- pot would then hold. No limit otherwise.
function Engine:PotLimit(toCall)
    if self.game ~= "omaha" then return math.huge end
    return self.hand.currentBet + self:Pot() + math.max(toCall, 0)
end

function Engine:Options()
    local h = self.hand
    if not h or h.street < 0 or h.street >= Engine.DONE then return end
    local p = h.order[h.toAct]
    local o = { name = p.name, bet = p.bet }
    local toCall = h.currentBet - p.bet
    o.check = toCall <= 0
    o.call = math.min(math.max(toCall, 0), p.seat.chips)
    o.maxTo = math.min(p.bet + p.seat.chips, self:PotLimit(toCall))
    o.potLimit = o.maxTo < p.bet + p.seat.chips
    o.minTo = math.min(h.currentBet + h.minRaise, o.maxTo)
    -- noRaise: an all-in smaller than a full raise came after this player
    -- acted, so they may call or fold but not raise again.
    o.canRaise = o.maxTo > h.currentBet and not p.noRaise
    return o
end

-- kind: "fold" | "check" | "call" | "raise" (amount = total bet this street)
function Engine:Act(name, kind, amount)
    local h = self.hand
    if not h or h.street < 0 or h.street >= Engine.DONE then return false, "No hand in progress." end
    local p = h.order[h.toAct]
    if p.name ~= name then return false, "Not your turn." end
    local toCall = h.currentBet - p.bet

    if kind == "fold" then
        p.folded, p.last = true, "fold"
    elseif kind == "check" then
        if toCall > 0 then return false, "You can't check, there is a bet." end
        p.last = "check"
    elseif kind == "call" then
        if toCall <= 0 then
            p.last = "check"
        else
            self:Post(p, toCall, "call")
            if p.allin then p.last = "allin" end
        end
    elseif kind == "raise" then
        amount = tonumber(amount) or 0
        -- not-a-number or infinite amounts (a tampered addon) are no bet at all
        if amount ~= amount or amount == math.huge or amount == -math.huge then
            return false, "That is not an amount."
        end
        amount = math.floor(amount)
        local maxTo = p.bet + p.seat.chips         -- all-in: may fall short of a full raise
        local cap = math.min(maxTo, self:PotLimit(toCall))
        if amount > cap then amount = cap end
        if amount <= h.currentBet then return false, "A raise must be more than the current bet." end
        if p.noRaise then return false, "You can only call or fold: the all-in was less than a full raise." end
        local raiseBy = amount - h.currentBet
        if raiseBy < h.minRaise and amount < maxTo then
            return false, "The minimum raise is to " .. (h.currentBet + h.minRaise) .. "."
        end
        local wasBet = h.currentBet == 0
        self:Post(p, amount - p.bet, wasBet and "bet" or "raise")
        if p.allin then p.last = "allin" end
        h.aggressor = p            -- called at showdown, they must show
        local full = raiseBy >= h.minRaise
        if full then h.minRaise = raiseBy end
        h.currentBet = amount
        for _, q in ipairs(h.order) do
            if q ~= p then
                if full then
                    q.acted, q.noRaise = false, nil     -- a real raise reopens the betting
                elseif q.acted then
                    q.noRaise = true                     -- short all-in: call or fold only
                end
            end
        end
    else
        return false, "Unknown action."
    end
    p.acted = true
    -- Remember the action before Advance() clears bets for a new street.
    self.lastAction = { name = p.name, last = p.last, amount = p.bet }
    self:Advance()
    return true
end

function Engine:ActiveCount()
    local n = 0
    for _, p in ipairs(self.hand.order) do if not p.folded then n = n + 1 end end
    return n
end

function Engine:StreetComplete()
    local h = self.hand
    local canAct = 0
    for _, p in ipairs(h.order) do
        if self:CanAct(p) then
            canAct = canAct + 1
            if not p.acted or p.bet < h.currentBet then
                -- Exception: the only player left who can act, already matching
                -- the bet, has nothing to decide.
                if not (p.bet >= h.currentBet and self:OthersAllIn(p)) then return false end
            end
        end
    end
    return true
end

-- True when every other player still in the hand is all-in.
function Engine:OthersAllIn(p)
    for _, q in ipairs(self.hand.order) do
        if q ~= p and not q.folded and not q.allin then return false end
    end
    return true
end

function Engine:Advance(includeCurrent)
    local h = self.hand
    if self:ActiveCount() == 1 then
        return self:Finish()
    end
    if not self:StreetComplete() then
        -- Next player who still needs to act. includeCurrent is used right
        -- after the deal and when someone folds out of turn.
        local n = #h.order
        local first = includeCurrent and 0 or 1
        for step = first, first + n - 1 do
            local i = ((h.toAct + step - 1) % n) + 1
            local q = h.order[i]
            if self:CanAct(q) and (not q.acted or q.bet < h.currentBet) then
                h.toAct = i
                return
            end
        end
    end
    -- Street over: next street, or showdown.
    for _, q in ipairs(h.order) do q.bet, q.acted, q.noRaise = 0, false, nil end
    h.currentBet, h.minRaise = 0, self.bb
    if h.street == Engine.RIVER then
        return self:Finish()
    end
    h.street = h.street + 1
    h.aggressor = nil
    h.board = h.fullBoard:sub(1, BOARD_COUNT[h.street] * 2)
    for _, q in ipairs(h.order) do
        if not q.folded and not q.allin then q.last = nil end
    end
    -- Post-flop the first player left of the button acts first.
    h.toAct = #h.order
    for i, q in ipairs(h.order) do
        if self:CanAct(q) then h.toAct = i break end
    end
    -- If nobody (or only one player) can still bet, run the board out.
    local canAct = 0
    for _, q in ipairs(h.order) do if self:CanAct(q) then canAct = canAct + 1 end end
    if canAct <= 1 then
        h.ranOut = true      -- no more betting possible: hands go face up
        return self:Advance()
    end
end

---------------------------------------------------------------------------
-- Showdown and pots
---------------------------------------------------------------------------

function Engine:Pot()
    local t = 0
    for _, p in ipairs(self.hand.order) do t = t + p.total end
    return t
end

-- Main and side pots as they stand during a hand: a new pot starts above
-- each all-in player's stake. Returns a list of amounts, main pot first.
function Engine:Pots()
    local h = self.hand
    local caps = {}
    for _, p in ipairs(h.order) do
        if p.allin and not p.folded then caps[#caps + 1] = p.total end
    end
    table.sort(caps)
    local out, floor = {}, 0
    local function slice(cap)
        local amount, givers = 0, 0
        for _, p in ipairs(h.order) do
            local part = math.max(0, math.min(p.total, cap) - floor)
            amount = amount + part
            if part > 0 then givers = givers + 1 end
        end
        -- chips only one player has put in are an unmatched bet, not a pot
        if amount > 0 and (givers > 1 or #out == 0) then out[#out + 1] = amount end
        floor = cap
    end
    for _, cap in ipairs(caps) do if cap > floor then slice(cap) end end
    slice(math.huge)
    return out
end

function Engine:Finish()
    local h = self.hand
    h.street = Engine.DONE
    local results = { winners = {}, shown = {} }
    h.results = results
    local alive = {}
    for _, p in ipairs(h.order) do if not p.folded then alive[#alive + 1] = p end end

    local function pay(p, amount)
        p.seat.chips = p.seat.chips + amount
        p.won = (p.won or 0) + amount
    end

    -- A bet nobody matched goes straight back and is not "won": the part of
    -- the biggest contribution above the second biggest (folded players'
    -- chips count, they are in the pot).
    local top, second
    for _, p in ipairs(h.order) do
        if not top or p.total > top.total then top, second = p, top
        elseif not second or p.total > second.total then second = p end
    end
    if top and second and top.total > second.total then
        local back = top.total - second.total
        top.total = top.total - back
        top.seat.chips = top.seat.chips + back
        results.returned = { name = top.name, amount = back }
    end

    if #alive == 1 then
        results.pots = { { amount = self:Pot(), winners = { alive[1].name } } }
        pay(alive[1], self:Pot())
        results.uncontested = true
    else
        h.board = h.fullBoard
        local boardCards = Cards.Split(h.board)
        for _, p in ipairs(alive) do
            local score, cat = Cards.BestOf(p.hole, boardCards)
            p.score, p.handName = score, Cards.HAND_NAMES[cat]
        end
        -- Build main and side pots from each player's total contribution.
        results.pots = {}
        local remaining = {}
        for i, p in ipairs(h.order) do remaining[i] = p.total end
        while true do
            local level
            for i, p in ipairs(h.order) do
                if not p.folded and remaining[i] > 0 and (not level or remaining[i] < level) then
                    level = remaining[i]
                end
            end
            if not level then break end
            local pot, eligible = 0, {}
            for i, p in ipairs(h.order) do
                local take = math.min(remaining[i], level)
                pot = pot + take
                remaining[i] = remaining[i] - take
                if not p.folded and take == level then eligible[#eligible + 1] = p end
            end
            local best = -1
            for _, p in ipairs(eligible) do if p.score > best then best = p.score end end
            local winners = {}
            for _, p in ipairs(eligible) do if p.score == best then winners[#winners + 1] = p end end
            local share = math.floor(pot / #winners)
            local odd = pot - share * #winners
            local names = {}
            for i, p in ipairs(winners) do
                pay(p, share + ((i <= odd) and 1 or 0))   -- odd chips go left of the button first
                names[i] = p.name
            end
            -- Pots that go to the same winners are shown as one.
            local last = results.pots[#results.pots]
            if last and table.concat(last.winners, "+") == table.concat(names, "+") then
                last.amount = last.amount + pot
            else
                results.pots[#results.pots + 1] = { amount = pot, winners = names }
            end
        end
        -- Chips nobody still in the hand could win go back to whoever put them in.
        for i, p in ipairs(h.order) do
            if remaining[i] > 0 then p.seat.chips = p.seat.chips + remaining[i] end
        end
        -- Who turns their cards over. Winners always do, and so does the
        -- last player to bet or raise on the final round (they were called).
        -- A beaten player who chose "muck losing hands" keeps theirs hidden.
        results.mucked = {}
        for _, p in ipairs(alive) do
            if (p.won or 0) == 0 and p.seat.muck and p ~= h.aggressor and not h.ranOut then
                results.mucked[#results.mucked + 1] = p.name
            else
                results.shown[#results.shown + 1] = p.name
            end
        end
    end
    for _, p in ipairs(h.order) do
        if p.won and p.won > 0 then
            results.winners[#results.winners + 1] = { name = p.name, amount = p.won, hand = p.handName }
        end
    end
    -- Tournament: whoever ran out of chips this hand is out. Going out in
    -- the same hand, the bigger stack at the start of it places higher.
    if self.tourney > 0 then
        local out, left = {}, 0
        for _, s in ipairs(self.seats) do if s.chips > 0 then left = left + 1 end end
        for _, p in ipairs(h.order) do
            if p.seat.chips == 0 and not p.seat.place then out[#out + 1] = p end
        end
        table.sort(out, function(a, b) return a.start > b.start end)
        results.out = {}
        for i, p in ipairs(out) do
            p.seat.place = left + i
            results.out[#results.out + 1] = { name = p.name, place = p.seat.place }
        end
        results.champion = self:Champion()
    end
    return results
end

---------------------------------------------------------------------------
-- Public snapshot (never contains hole cards)
---------------------------------------------------------------------------

function Engine:PublicState()
    local h = self.hand
    local st = {
        handNo = self.handNo, sb = self.sb, bb = self.bb,
        seats = {}, button = self.seats[self.button] and self.seats[self.button].name,
    }
    for _, s in ipairs(self.seats) do
        st.seats[#st.seats + 1] = { name = s.name, chips = s.chips }
    end
    if h and h.street >= 0 then
        st.street, st.board, st.pot = h.street, h.board, self:Pot()
        if h.street < Engine.DONE then st.pots = self:Pots() end
        st.currentBet, st.minRaise = h.currentBet, h.minRaise
        st.toAct = h.street < Engine.DONE and h.order[h.toAct].name or nil
        st.players = {}
        for _, p in ipairs(h.order) do
            st.players[#st.players + 1] = {
                name = p.name, bet = p.bet, folded = p.folded, allin = p.allin, last = p.last,
                noRaise = p.noRaise,
                total = p.total,
            }
        end
    end
    return st
end
