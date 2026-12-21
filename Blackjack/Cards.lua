-- Cards: the shoe, the sealed shuffle, and blackjack hand values.
-- Pure Lua (no WoW UI calls), so it can be tested outside the game.

local _, ns = ...

local Cards = {}
ns.Cards = Cards

Cards.RANKS = "23456789TJQKA"
Cards.SUITS = "shdc"            -- spades, hearts, diamonds, clubs
Cards.DECKS = 6                 -- decks in the shoe

-- A card is a 2-character string such as "As" or "Td". "??" is a card
-- that is face down (the dealer's hole card before it is turned).
function Cards.Rank(card)
    return card:sub(1, 1)
end

-- Blackjack value of one card: 2-10, faces 10, aces 11 (made soft later).
function Cards.Value(card)
    local r = card:sub(1, 1)
    if r == "A" then return 11 end
    if r == "T" or r == "J" or r == "Q" or r == "K" then return 10 end
    return tonumber(r) or 0
end

-- Splits "AsKd" into { "As", "Kd" }.
function Cards.Split(str)
    local out = {}
    for i = 1, #(str or ""), 2 do out[#out + 1] = str:sub(i, i + 1) end
    return out
end

-- Best total of a hand (list of cards or a card string) and whether it is
-- soft (an ace still counted as 11). Face-down cards are skipped.
function Cards.Total(cards)
    if type(cards) == "string" then cards = Cards.Split(cards) end
    local total, aces = 0, 0
    for _, c in ipairs(cards) do
        if c ~= "??" then
            local v = Cards.Value(c)
            total = total + v
            if v == 11 then aces = aces + 1 end
        end
    end
    while total > 21 and aces > 0 do
        total, aces = total - 10, aces - 1
    end
    return total, aces > 0
end

-- A natural: exactly two cards making 21.
function Cards.IsBlackjack(cards)
    if type(cards) == "string" then cards = Cards.Split(cards) end
    return #cards == 2 and Cards.Total(cards) == 21
end

-- "17", "Soft 17", "Blackjack" or "Bust 24" for display.
function Cards.Describe(cards, fromSplit)
    if type(cards) == "string" then cards = Cards.Split(cards) end
    local total, soft = Cards.Total(cards)
    if not fromSplit and Cards.IsBlackjack(cards) then return "Blackjack" end
    if total > 21 then return "Bust " .. total end
    if soft and total < 21 then return "Soft " .. total end
    return tostring(total)
end

-- Should the dealer draw? Stands on 17, or hits a soft 17 when h17 is on.
function Cards.DealerHits(cards, h17)
    local total, soft = Cards.Total(cards)
    if total < 17 then return true end
    if total == 17 and soft and h17 then return true end
    return false
end

function Cards.NewShoe(decks)
    local shoe = {}
    for _ = 1, decks or Cards.DECKS do
        for s = 1, 4 do
            for r = 1, 13 do
                shoe[#shoe + 1] = Cards.RANKS:sub(r, r) .. Cards.SUITS:sub(s, s)
            end
        end
    end
    return shoe
end

---------------------------------------------------------------------------
-- Sealed shuffle
--
-- The host picks a secret and announces only sha256(secret) before the
-- round. Every player's addon then sends a random seed of its own. The shoe
-- order is a pure function of (secret, everyone's seeds), so the host
-- cannot pick the cards after seeing the players' seeds. After the round
-- the host reveals the secret and every addon rebuilds the shoe and checks
-- every card that was dealt, in order.
---------------------------------------------------------------------------

local function RandomStream(key)
    local counter, buffer, pos = 0, "", 1
    local function nextByte()
        if pos > #buffer then
            counter = counter + 1
            buffer = ns.sha256(key .. ":" .. counter)
            pos = 1
        end
        local b = tonumber(buffer:sub(pos, pos + 1), 16)
        pos = pos + 2
        return b
    end
    -- Uniform integer in 1..n (n <= 65536), by rejection so there is no bias.
    return function(n)
        local limit = 65536 - (65536 % n)
        while true do
            local v = nextByte() * 256 + nextByte()
            if v < limit then return (v % n) + 1 end
        end
    end
end

-- seeds: list of strings in the order the host announced them.
function Cards.ShuffledShoe(secret, seeds, decks)
    local key = secret .. "|" .. table.concat(seeds, ",")
    local rand = RandomStream(key)
    local shoe = Cards.NewShoe(decks)
    for i = #shoe, 2, -1 do
        local j = rand(i)
        shoe[i], shoe[j] = shoe[j], shoe[i]
    end
    return shoe
end

---------------------------------------------------------------------------
-- Side bets (decided by the first two cards, and the dealer's up card)
---------------------------------------------------------------------------

local RED = { h = true, d = true }

-- Perfect Pairs on your first two cards. Returns a code and what it pays
-- to 1: "P" perfect pair (same suit) 25, "C" coloured pair 12, "M" mixed
-- pair 6; nil when the cards aren't a pair.
Cards.PP_NAMES = { P = "Perfect pair", C = "Coloured pair", M = "Mixed pair" }
function Cards.PerfectPairs(a, b)
    if not a or not b or a:sub(1, 1) ~= b:sub(1, 1) then return nil, 0 end
    local sa, sb = a:sub(2, 2), b:sub(2, 2)
    if sa == sb then return "P", 25 end
    if RED[sa] == RED[sb] then return "C", 12 end
    return "M", 6
end

-- 21+3: your first two cards and the dealer's up card as a three-card
-- poker hand. "U" suited trips 100, "F" straight flush 40, "T" three of a
-- kind 30, "S" straight 10, "L" flush 5; nil for nothing.
Cards.T3_NAMES = { U = "Suited trips", F = "Straight flush", T = "Three of a kind", S = "Straight", L = "Flush" }
function Cards.TwentyOnePlus3(a, b, c)
    if not a or not b or not c or c == "??" then return nil, 0 end
    local cards = { a, b, c }
    local idx, suits = {}, {}
    for i, card in ipairs(cards) do
        idx[i] = Cards.RANKS:find(card:sub(1, 1), 1, true)
        suits[card:sub(2, 2)] = true
    end
    table.sort(idx)
    local nsuits = 0
    for _ in pairs(suits) do nsuits = nsuits + 1 end
    local flush = nsuits == 1
    local trips = idx[1] == idx[3]
    local straight = (idx[2] == idx[1] + 1 and idx[3] == idx[2] + 1)
        or (idx[1] == 1 and idx[2] == 2 and idx[3] == 13)      -- A-2-3
    if trips and flush then return "U", 100 end
    if straight and flush then return "F", 40 end
    if trips then return "T", 30 end
    if straight then return "S", 10 end
    if flush then return "L", 5 end
    return nil, 0
end

---------------------------------------------------------------------------
-- Basic strategy (several decks, double after split, late surrender)
---------------------------------------------------------------------------

-- The textbook move for a hand against the dealer's up card: "hit",
-- "stand", "double", "split" or "surrender". can = { double=, split=,
-- surrender= } says which moves are allowed right now; h17 = the dealer
-- hits soft 17.
function Cards.Hint(cards, up, can, h17)
    can = can or {}
    local d = Cards.Value(up)                    -- 2..11 (ace = 11)
    local total, soft = Cards.Total(cards)
    local function dbl(otherwise) return can.double and "double" or otherwise end
    -- surrender first
    if can.surrender and #cards == 2 and not soft then
        local pairOf8 = Cards.Value(cards[1]) == 8 and Cards.Value(cards[2]) == 8
        if not pairOf8 then
            if total == 16 and d >= 9 then return "surrender" end
            if total == 15 and (d == 10 or (h17 and d == 11)) then return "surrender" end
            if total == 17 and h17 and d == 11 then return "surrender" end
        end
    end
    -- pairs
    if can.split and #cards == 2 and Cards.Value(cards[1]) == Cards.Value(cards[2]) then
        local v = Cards.Value(cards[1])
        local split = false
        if v == 11 or v == 8 then split = true
        elseif v == 9 then split = d ~= 7 and d ~= 10 and d ~= 11
        elseif v == 7 then split = d <= 7
        elseif v == 6 then split = d <= 6
        elseif v == 4 then split = d == 5 or d == 6
        elseif v == 3 or v == 2 then split = d <= 7 end
        if split then return "split" end
    end
    if soft then
        if total >= 20 then return "stand" end
        if total == 19 then return (h17 and d == 6) and dbl("stand") or "stand" end
        if total == 18 then
            if d <= 6 and (d >= 3 or (h17 and d == 2)) then return dbl("stand") end
            if d <= 8 then return "stand" end
            return "hit"
        end
        if total == 17 then return (d >= 3 and d <= 6) and dbl("hit") or "hit" end
        if total == 15 or total == 16 then return (d >= 4 and d <= 6) and dbl("hit") or "hit" end
        return (d == 5 or d == 6) and dbl("hit") or "hit"           -- soft 13, 14
    end
    if total >= 17 then return "stand" end
    if total >= 13 then return d <= 6 and "stand" or "hit" end
    if total == 12 then return (d >= 4 and d <= 6) and "stand" or "hit" end
    if total == 11 then return (d ~= 11 or h17) and dbl("hit") or "hit" end
    if total == 10 then return d <= 9 and dbl("hit") or "hit" end
    if total == 9 then return (d >= 3 and d <= 6) and dbl("hit") or "hit" end
    return "hit"
end
