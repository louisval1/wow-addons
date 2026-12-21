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
