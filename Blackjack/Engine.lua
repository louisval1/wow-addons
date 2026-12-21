-- Engine: the host's authoritative game of blackjack against the house.
-- Pure Lua (no WoW calls), so whole rounds can be simulated offline.
-- Only the host runs an Engine; everyone else renders the state it sends.
--
-- A round goes BETTING -> SEALING (waiting for shuffle seeds) -> (INSURANCE
-- when the dealer shows an ace) -> PLAY (each hand in seat order) -> the
-- dealer draws -> DONE (everything settled).
--
-- House rules: 6-deck shoe shuffled every round, blackjack pays 3 to 2,
-- dealer stands on soft 17 (or hits it, a table option), dealer peeks for
-- blackjack under an ace or a ten, double on any two cards and after a
-- split, split any two cards of the same value up to 4 hands, split aces
-- get one card each, late surrender (a table option), insurance pays 2 to 1.
-- Side bets (a table option): Perfect Pairs and 21+3, settled on the deal.

local _, ns = ...
local Cards = ns.Cards

local Engine = {}
Engine.__index = Engine
ns.Engine = Engine

Engine.BETTING, Engine.SEALING, Engine.INSURANCE, Engine.PLAY, Engine.DEALER, Engine.DONE = 1, 2, 3, 4, 5, 6
Engine.PHASE_NAMES = {
    [0] = "Waiting", "Place your bets", "Shuffling", "Insurance?", "Players' turn", "Dealer's turn", "Round over",
}
Engine.MAX_HANDS = 4     -- per player, after splits

-- Result codes for a settled hand.
Engine.RESULT_NAMES = {
    B = "Blackjack", W = "Win", P = "Push", L = "Lose", X = "Bust", S = "Surrender",
}

function Engine.New(opts)
    local e = setmetatable({}, Engine)
    e.stack = math.max(1, tonumber(opts.stack) or 1000)
    e.minBet = math.max(1, tonumber(opts.minBet) or 10)
    e.maxBet = math.max(e.minBet, tonumber(opts.maxBet) or 500)
    e.maxSeats = math.max(1, math.min(6, tonumber(opts.maxSeats) or 6))
    -- Rebuys each player may take: -1 unlimited, 0 off, N a set number.
    e.rebuys = tonumber(opts.rebuys) or -1
    e.h17 = opts.h17 and true or false
    e.surrender = opts.surrender ~= false
    e.sideBets = opts.sideBets and true or false
    e.decks = opts.decks or Cards.DECKS
    e.seats = {}        -- { name=, chips=, rebuys=used, bet=wager placed this round, pp=, t3= side bets, away= }
    e.roundNo = 0
    e.round = nil
    return e
end

---------------------------------------------------------------------------
-- Seating
---------------------------------------------------------------------------

-- Everything a seat has staked this round (main bet and side bets).
local function Staked(s) return (s.bet or 0) + (s.pp or 0) + (s.t3 or 0) end
Engine.Staked = Staked

function Engine:FindSeat(name)
    for i, s in ipairs(self.seats) do
        if s.name == name then return i, s end
    end
end

function Engine:AddPlayer(name)
    if self:FindSeat(name) then return true end
    if #self.seats >= self.maxSeats then return false, "The table is full." end
    table.insert(self.seats, { name = name, chips = self.stack, rebuys = 0, bet = 0 })
    return true
end

function Engine:InRound(name)
    local r = self.round
    if not r or not r.order then return end
    for _, p in ipairs(r.order) do
        if p.name == name then return p end
    end
end

function Engine:Running()
    local r = self.round
    return r and r.phase > Engine.BETTING and r.phase < Engine.DONE
end

-- Removes a player. A bet still open is handed back; hands already dealt
-- are forfeited.
function Engine:RemovePlayer(name)
    local i, s = self:FindSeat(name)
    if not i then return end
    local r = self.round
    local p = self:InRound(name)
    if p and r.phase < Engine.DONE then
        p.left = true
        for _, hand in ipairs(p.hands) do hand.done = true end
        if r.phase == Engine.INSURANCE then
            p.insurance = p.insurance or 0
            self:CheckInsurance()
        elseif r.phase == Engine.PLAY and r.order[r.toAct] == p then
            self:Advance()
        end
    end
    s.chips = s.chips + Staked(s)
    s.bet, s.pp, s.t3 = 0, 0, 0
    table.remove(self.seats, i)
end

-- Rebuys left for a seat: nil means unlimited.
function Engine:RebuysLeft(s)
    if self.rebuys < 0 then return nil end
    return math.max(0, self.rebuys - (s.rebuys or 0))
end

-- Too few chips for the smallest bet (counting a bet already placed).
function Engine:Broke(s)
    return (s.chips + Staked(s)) < self.minBet
end

-- A player who can't cover the minimum bet can take a fresh stack, but
-- only between rounds.
function Engine:Rebuy(name)
    local _, s = self:FindSeat(name)
    if not s then return false, "You're not at this table." end
    if not self:Broke(s) then return false, "You still have chips." end
    if self:Running() and self:InRound(name) then
        return false, "You can rebuy once this round is over."
    end
    if self.rebuys == 0 then return false, "Rebuys are off at this table." end
    local left = self:RebuysLeft(s)
    if left and left <= 0 then return false, "You have no rebuys left." end
    s.chips = self.stack
    s.bet, s.pp, s.t3 = 0, 0, 0
    s.rebuys = (s.rebuys or 0) + 1
    return true
end

-- Sit out from the next round on (or come back). A round already dealt
-- plays out as normal; a bet not yet dealt is handed back.
function Engine:SetAway(name, away)
    local _, s = self:FindSeat(name)
    if not s then return false end
    s.away = away and true or nil
    if away and self.round and self.round.phase == Engine.BETTING and (s.bet or 0) > 0 then
        s.chips, s.bet, s.pp, s.t3 = s.chips + Staked(s), 0, 0, 0
    end
    return true
end

---------------------------------------------------------------------------
-- Betting
---------------------------------------------------------------------------

-- A seat that is expected to bet before the deal.
function Engine:Eligible(s)
    return not s.away and not self:Broke(s)
end

function Engine:OpenBetting()
    local r = self.round
    if r and r.phase < Engine.DONE then return false, "A round is in progress." end
    self.roundNo = self.roundNo + 1
    for _, s in ipairs(self.seats) do s.bet, s.pp, s.t3 = 0, 0, 0 end
    self.round = { no = self.roundNo, phase = Engine.BETTING }
    return true
end


-- amount 0 takes a bet back (and any side bets). A new amount replaces the
-- old one. pp and t3 are the Perfect Pairs and 21+3 side bets (0 for none),
-- only taken with a main bet, each at most the table maximum.
function Engine:PlaceBet(name, amount, pp, t3)
    local r = self.round
    if not r or r.phase ~= Engine.BETTING then return false, "Bets are closed for this round." end
    local _, s = self:FindSeat(name)
    if not s then return false, "You're not at this table." end
    amount = math.floor(tonumber(amount) or -1)
    pp = self.sideBets and math.max(0, math.floor(tonumber(pp) or 0)) or 0
    t3 = self.sideBets and math.max(0, math.floor(tonumber(t3) or 0)) or 0
    local avail = s.chips + Staked(s)
    if amount == 0 then
        s.chips, s.bet, s.pp, s.t3 = avail, 0, 0, 0
        return true
    end
    if amount < self.minBet then return false, "The minimum bet is " .. self.minBet .. "." end
    if amount > self.maxBet then return false, "The maximum bet is " .. self.maxBet .. "." end
    if pp > self.maxBet or t3 > self.maxBet then return false, "A side bet can be at most " .. self.maxBet .. "." end
    if amount + pp + t3 > avail then return false, "You don't have that many chips." end
    s.chips, s.bet, s.pp, s.t3 = avail - amount - pp - t3, amount, pp, t3
    s.away = nil
    return true
end

function Engine:HasBets()
    for _, s in ipairs(self.seats) do
        if (s.bet or 0) > 0 then return true end
    end
    return false
end

-- Everyone who can play has a bet down.
function Engine:BettingComplete()
    if not self:HasBets() then return false end
    for _, s in ipairs(self.seats) do
        if self:Eligible(s) and (s.bet or 0) == 0 then return false end
    end
    return true
end

-- secret: host's random secret string. Locks the bets in and returns the
-- commitment hash of the secret.
function Engine:CloseBetting(secret)
    local r = self.round
    if not r or r.phase ~= Engine.BETTING then return nil, "Bets aren't open." end
    if not self:HasBets() then return nil, "Nobody has placed a bet." end
    r.order = {}
    for _, s in ipairs(self.seats) do
        if (s.bet or 0) > 0 then
            r.order[#r.order + 1] = {
                name = s.name, seat = s,
                hands = { { cards = {}, bet = s.bet } },
                pp = s.pp or 0, t3 = s.t3 or 0,
            }
            s.bet, s.pp, s.t3 = 0, 0, 0
        end
    end
    r.secret = secret
    r.commit = ns.sha256(secret)
    r.seeds = {}
    r.phase = Engine.SEALING
    return r.commit
end

function Engine:AddSeed(name, seed)
    local r = self.round
    if not r or r.phase ~= Engine.SEALING then return end
    if type(seed) ~= "string" or not seed:match("^%x+$") or #seed > 32 then return end
    if self:InRound(name) then r.seeds[name] = seed end
end

function Engine:HaveAllSeeds()
    local r = self.round
    for _, p in ipairs(r.order) do
        if not r.seeds[p.name] then return false end
    end
    return true
end

-- The seeds actually used, in seat order, as "name=seed" strings.
function Engine:SeedList()
    local list = {}
    for _, p in ipairs(self.round.order) do
        local s = self.round.seeds[p.name]
        if s then list[#list + 1] = p.name .. "=" .. s end
    end
    return list
end

---------------------------------------------------------------------------
-- The deal
---------------------------------------------------------------------------

-- Next card off the shoe. Every card is recorded in draw order, so players
-- can check them all against the sealed shoe after the round.
function Engine:Draw()
    local r = self.round
    r.pos = r.pos + 1
    local card = r.shoe[r.pos]
    r.seq[#r.seq + 1] = card
    return card
end

local function TenValue(card) return Cards.Value(card) == 10 end

function Engine:Deal()
    local r = self.round
    if not r or r.phase ~= Engine.SEALING then return end
    r.seedList = self:SeedList()
    r.shoe = Cards.ShuffledShoe(r.secret, r.seedList, self.decks)
    r.pos, r.seq = 0, {}
    r.dealer = { cards = {} }
    -- One card each and the dealer's up card, then a second card each and
    -- the dealer's hole card (face down).
    for pass = 1, 2 do
        for _, p in ipairs(r.order) do
            local hand = p.hands[1]
            hand.cards[#hand.cards + 1] = self:Draw()
        end
        r.dealer.cards[pass] = self:Draw()
        if pass == 2 then r.holePos = #r.seq end
    end
    for _, p in ipairs(r.order) do
        local hand = p.hands[1]
        if Cards.IsBlackjack(hand.cards) then hand.bj, hand.done = true, true end
        Engine.SettleSides(p, r.dealer.cards[1])
    end
    local up = r.dealer.cards[1]
    if Cards.Rank(up) == "A" then
        r.phase = Engine.INSURANCE
        for _, p in ipairs(r.order) do
            if p.seat.chips < self:InsuranceCost(p) or p.left then p.insurance = 0 end
        end
        self:CheckInsurance()
    elseif TenValue(up) and Cards.IsBlackjack(r.dealer.cards) then
        self:Finish()          -- the dealer peeked: blackjack, round over
    else
        self:StartPlay()
    end
    return true
end

---------------------------------------------------------------------------
-- Insurance (dealer shows an ace)
---------------------------------------------------------------------------

function Engine:InsuranceCost(p)
    return math.max(1, math.floor(p.hands[1].bet / 2))
end

function Engine:Insure(name, yes)
    local r = self.round
    if not r or r.phase ~= Engine.INSURANCE then return false, "Insurance is closed." end
    local p = self:InRound(name)
    if not p then return false, "You're not in this round." end
    if p.insurance ~= nil then return false, "You already decided." end
    if yes then
        local cost = self:InsuranceCost(p)
        if p.seat.chips < cost then return false, "You don't have enough chips for insurance." end
        p.seat.chips = p.seat.chips - cost
        p.insurance = cost
    else
        p.insurance = 0
    end
    self:CheckInsurance()
    return true
end

function Engine:InsuranceComplete()
    for _, p in ipairs(self.round.order) do
        if p.insurance == nil then return false end
    end
    return true
end

function Engine:CheckInsurance()
    if self.round.phase == Engine.INSURANCE and self:InsuranceComplete() then self:EndInsurance() end
end

-- Closes insurance (anyone still undecided declines), then the dealer peeks.
function Engine:EndInsurance()
    local r = self.round
    if not r or r.phase ~= Engine.INSURANCE then return end
    for _, p in ipairs(r.order) do
        if p.insurance == nil then p.insurance = 0 end
    end
    if Cards.IsBlackjack(r.dealer.cards) then
        self:Finish()
    else
        self:StartPlay()
    end
end

---------------------------------------------------------------------------
-- Playing the hands
---------------------------------------------------------------------------

function Engine:StartPlay()
    local r = self.round
    r.phase = Engine.PLAY
    r.toAct, r.handIdx = 1, 0
    self:Advance()
end

function Engine:Current()
    local r = self.round
    if not r or r.phase ~= Engine.PLAY then return end
    local p = r.order[r.toAct]
    return p, p and p.hands[r.handIdx]
end

-- Moves to the next hand that still needs a decision. A split hand gets
-- its second card when its turn comes. With nobody left, the dealer plays.
function Engine:Advance()
    local r = self.round
    local pi, hi = r.toAct, r.handIdx + 1
    while pi <= #r.order do
        local p = r.order[pi]
        while hi <= #p.hands do
            local hand = p.hands[hi]
            if not hand.done and #hand.cards < 2 then
                hand.cards[#hand.cards + 1] = self:Draw()
                if Cards.Total(hand.cards) >= 21 then hand.done = true end
            end
            if not hand.done then
                r.toAct, r.handIdx = pi, hi
                return
            end
            hi = hi + 1
        end
        pi, hi = pi + 1, 1
    end
    r.toAct, r.handIdx = nil, nil
    self:DealerPlay()
end

local function SameValue(a, b)
    return Cards.Value(a) == Cards.Value(b)
end

-- What the player to act may do with their current hand.
function Engine:Options()
    local p, hand = self:Current()
    if not hand then return end
    local chips = p.seat.chips
    local two = #hand.cards == 2
    return {
        name = p.name, hand = self.round.handIdx,
        hit = true, stand = true,
        double = two and chips >= hand.bet,
        split = two and SameValue(hand.cards[1], hand.cards[2]) and chips >= hand.bet
            and #p.hands < Engine.MAX_HANDS,
        surrender = self.surrender and two and #p.hands == 1 and not hand.split,
    }
end

function Engine:Act(name, kind)
    local p, hand = self:Current()
    if not hand then return false, "It's not time to act." end
    if p.name ~= name then return false, "It's not your turn." end
    local o = self:Options()
    if not o[kind] then return false, "You can't " .. tostring(kind) .. " now." end
    local card
    if kind == "hit" then
        card = self:Draw()
        hand.cards[#hand.cards + 1] = card
        local total = Cards.Total(hand.cards)
        if total > 21 then hand.bust, hand.done = true, true
        elseif total == 21 then hand.done = true end
    elseif kind == "stand" then
        hand.done = true
    elseif kind == "double" then
        p.seat.chips = p.seat.chips - hand.bet
        hand.bet = hand.bet * 2
        hand.doubled = true
        card = self:Draw()
        hand.cards[#hand.cards + 1] = card
        if Cards.Total(hand.cards) > 21 then hand.bust = true end
        hand.done = true
    elseif kind == "split" then
        p.seat.chips = p.seat.chips - hand.bet
        local aces = Cards.Rank(hand.cards[1]) == "A"
        local new = { cards = { hand.cards[2] }, bet = hand.bet, split = true, aces = aces }
        hand.cards = { hand.cards[1] }
        hand.split, hand.aces = true, aces
        table.insert(p.hands, self.round.handIdx + 1, new)
        hand.cards[2] = self:Draw()
        if aces then
            -- Split aces get one card each and no more.
            new.cards[2] = self:Draw()
            hand.done, new.done = true, true
        elseif Cards.Total(hand.cards) == 21 then
            hand.done = true
        end
    elseif kind == "surrender" then
        hand.surrendered, hand.done = true, true
    end
    self.lastAction = { name = name, kind = kind, card = card, hand = self.round.handIdx }
    if hand.done then self:Advance() end
    return true
end

---------------------------------------------------------------------------
-- The dealer and settling up
---------------------------------------------------------------------------

-- Does any hand still need the dealer to finish drawing?
function Engine:NeedsDealer()
    for _, p in ipairs(self.round.order) do
        if not p.left then
            for _, hand in ipairs(p.hands) do
                if not (hand.bust or hand.surrendered or hand.bj) then return true end
            end
        end
    end
    return false
end

function Engine:DealerPlay()
    local r = self.round
    r.phase = Engine.DEALER
    if self:NeedsDealer() then
        while Cards.DealerHits(r.dealer.cards, self.h17) do
            r.dealer.cards[#r.dealer.cards + 1] = self:Draw()
        end
    end
    self:Finish()
end

-- Result code and total paid back (stake included) for one hand.
function Engine.Settle(hand, dealerCards)
    local bet = hand.bet
    local dealerBJ = Cards.IsBlackjack(dealerCards)
    local dt = Cards.Total(dealerCards)
    local total = Cards.Total(hand.cards)
    if hand.surrendered then return "S", math.floor(bet / 2) end
    if hand.bj then
        if dealerBJ then return "P", bet end
        return "B", bet + math.floor(bet * 3 / 2)
    end
    if total > 21 then return "X", 0 end
    if dealerBJ then return "L", 0 end
    if dt > 21 or total > dt then return "W", bet * 2 end
    if total == dt then return "P", bet end
    return "L", 0
end

-- Side bets are decided as soon as the first two cards and the dealer's
-- up card are out. Payouts include the stake.
function Engine.SettleSides(p, up)
    local c = p.hands[1].cards
    local code, mult = Cards.PerfectPairs(c[1], c[2])
    p.ppCode, p.ppPay = code, ((p.pp or 0) > 0 and code) and p.pp * (mult + 1) or 0
    code, mult = Cards.TwentyOnePlus3(c[1], c[2], up)
    p.t3Code, p.t3Pay = code, ((p.t3 or 0) > 0 and code) and p.t3 * (mult + 1) or 0
end

function Engine:Finish()
    local r = self.round
    r.dealer.revealed = true
    r.dealerBJ = Cards.IsBlackjack(r.dealer.cards)
    for _, p in ipairs(r.order) do
        local staked, back = 0, 0
        for _, hand in ipairs(p.hands) do
            hand.done = true
            hand.result, hand.payout = Engine.Settle(hand, r.dealer.cards)
            if p.left then hand.result, hand.payout = "L", 0 end
            staked, back = staked + hand.bet, back + hand.payout
        end
        local ins = p.insurance or 0
        p.insurancePaid = (ins > 0 and r.dealerBJ and not p.left) and ins * 3 or 0
        staked, back = staked + ins, back + p.insurancePaid
        staked = staked + (p.pp or 0) + (p.t3 or 0)
        if not p.left then back = back + (p.ppPay or 0) + (p.t3Pay or 0) end
        p.net = back - staked
        if not p.left then p.seat.chips = p.seat.chips + back end
    end
    r.toAct, r.handIdx = nil, nil
    r.phase = Engine.DONE
end
