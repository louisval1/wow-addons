-- Cards: deck encoding, the sealed-deck shuffle, and hand ranking.
-- Pure Lua (no WoW UI calls), so it can be tested outside the game.

local _, ns = ...

local Cards = {}
ns.Cards = Cards

Cards.RANKS = "23456789TJQKA"
Cards.SUITS = "shdc"            -- spades, hearts, diamonds, clubs
Cards.SUIT_NAMES = { s = "Spades", h = "Hearts", d = "Diamonds", c = "Clubs" }

-- A card is a 2-character string such as "As" or "Td".
function Cards.Rank(card)   -- 2..14
    return Cards.RANKS:find(card:sub(1, 1), 1, true) + 1
end

function Cards.Suit(card)
    return card:sub(2, 2)
end

local RANK_WORDS = { ["2"] = "2", ["3"] = "3", ["4"] = "4", ["5"] = "5", ["6"] = "6", ["7"] = "7", ["8"] = "8",
    ["9"] = "9", T = "10", J = "Jack", Q = "Queen", K = "King", A = "Ace" }
local SUIT_WORDS = { s = "spades", h = "hearts", d = "diamonds", c = "clubs" }

-- "Kh" -> "King of hearts", for the event log.
function Cards.Pretty(card)
    local r, s = RANK_WORDS[card:sub(1, 1)], SUIT_WORDS[card:sub(2, 2)]
    if not r or not s then return card end
    return r .. " of " .. s
end

function Cards.NewDeck()
    local deck = {}
    for s = 1, 4 do
        for r = 1, 13 do
            deck[#deck + 1] = Cards.RANKS:sub(r, r) .. Cards.SUITS:sub(s, s)
        end
    end
    return deck
end

-- Splits "AsKd" into { "As", "Kd" }.
function Cards.Split(str)
    local out = {}
    for i = 1, #(str or ""), 2 do out[#out + 1] = str:sub(i, i + 1) end
    return out
end

---------------------------------------------------------------------------
-- Sealed-deck shuffle
--
-- The host picks a secret seed and announces only sha256(secret) before
-- the hand. Every player's addon then sends a random seed of its own. The
-- deck order is a pure function of (secret, everyone's seeds), so the host
-- cannot pick the deck after seeing the players' seeds, and nobody but the
-- host can predict it. After the hand the host reveals the secret and every
-- addon rebuilds the deck and checks the cards it was shown.
---------------------------------------------------------------------------

-- A stream of random integers from SHA-256(key .. counter).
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
function Cards.ShuffledDeck(secret, seeds)
    local key = secret .. "|" .. table.concat(seeds, ",")
    local rand = RandomStream(key)
    local deck = Cards.NewDeck()
    for i = #deck, 2, -1 do
        local j = rand(i)
        deck[i], deck[j] = deck[j], deck[i]
    end
    return deck
end

-- Fixed dealing order, so every addon can rebuild who got what.
-- Seat k (1-based, counted from the first player left of the button) gets
-- deck[k] and deck[k + n]; the board is the next five cards.
-- per: cards each player gets (2 in Hold'em, 4 in Omaha), dealt one at a
-- time around the table.
function Cards.Deal(deck, n, per)
    per = per or 2
    local holes = {}
    for k = 1, n do
        holes[k] = ""
        for r = 0, per - 1 do holes[k] = holes[k] .. deck[k + r * n] end
    end
    local board = ""
    for i = per * n + 1, per * n + 5 do board = board .. deck[i] end
    return holes, board
end

---------------------------------------------------------------------------
-- Hand ranking
---------------------------------------------------------------------------

Cards.HAND_NAMES = {
    [1] = "High card", [2] = "Pair", [3] = "Two pair", [4] = "Three of a kind",
    [5] = "Straight", [6] = "Flush", [7] = "Full house", [8] = "Four of a kind",
    [9] = "Straight flush",
}

-- Score of exactly five cards: a number where bigger is better.
-- category * 15^5 + tie-breaker ranks in base 15.
local function Score5(c)
    local ranks, counts, flush = {}, {}, true
    local suit = Cards.Suit(c[1])
    for i = 1, 5 do
        local r = Cards.Rank(c[i])
        ranks[i] = r
        counts[r] = (counts[r] or 0) + 1
        if Cards.Suit(c[i]) ~= suit then flush = false end
    end
    -- Group ranks by (count desc, rank desc).
    local groups = {}
    for r, n in pairs(counts) do groups[#groups + 1] = { r = r, n = n } end
    table.sort(groups, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.r > b.r
    end)

    local straightHigh
    if #groups == 5 then
        table.sort(ranks, function(a, b) return a > b end)
        if ranks[1] - ranks[5] == 4 then
            straightHigh = ranks[1]
        elseif ranks[1] == 14 and ranks[2] == 5 then
            straightHigh = 5    -- wheel: A-2-3-4-5
        end
    end

    local cat
    local kick = {}
    if straightHigh and flush then
        cat, kick = 9, { straightHigh }
    elseif groups[1].n == 4 then
        cat = 8
    elseif groups[1].n == 3 and groups[2].n == 2 then
        cat = 7
    elseif flush then
        cat = 6
    elseif straightHigh then
        cat, kick = 5, { straightHigh }
    elseif groups[1].n == 3 then
        cat = 4
    elseif groups[1].n == 2 and groups[2].n == 2 then
        cat = 3
    elseif groups[1].n == 2 then
        cat = 2
    else
        cat = 1
    end
    if #kick == 0 then
        for _, g in ipairs(groups) do kick[#kick + 1] = g.r end
    end
    local score = cat
    for i = 1, 5 do score = score * 15 + (kick[i] or 0) end
    return score, cat
end

-- Best five-card score out of 5-7 cards. Returns score, category, best5.
function Cards.Best(cards)
    local n = #cards
    local best, bestCat, bestHand = -1, nil, nil
    local pick = {}
    local function rec(start, depth)
        if depth > 5 then
            local s, cat = Score5(pick)
            if s > best then
                best, bestCat = s, cat
                bestHand = { pick[1], pick[2], pick[3], pick[4], pick[5] }
            end
            return
        end
        for i = start, n - (5 - depth) do
            pick[depth] = cards[i]
            rec(i + 1, depth + 1)
        end
    end
    rec(1, 1)
    return best, bestCat, bestHand
end

-- The best hand a player can make from their own cards and the table's.
-- Both may be strings ("AsKd") or lists. With two cards any five of the
-- seven count (Hold'em). With four it is Omaha: exactly two from the hand
-- and exactly three from the table. Returns score, category, the five cards
-- (score -1 when there are not enough cards yet).
function Cards.BestOf(hole, board)
    if type(hole) == "string" then hole = Cards.Split(hole) end
    if type(board) == "string" then board = Cards.Split(board) end
    if #hole ~= 4 then
        local all = {}
        for _, c in ipairs(hole) do all[#all + 1] = c end
        for _, c in ipairs(board) do all[#all + 1] = c end
        return Cards.Best(all)
    end
    local best, bestCat, bestHand = -1, nil, nil
    local nb = #board
    local five = {}
    for a = 1, 3 do
        for b = a + 1, 4 do
            five[1], five[2] = hole[a], hole[b]
            for x = 1, nb - 2 do
                for y = x + 1, nb - 1 do
                    for z = y + 1, nb do
                        five[3], five[4], five[5] = board[x], board[y], board[z]
                        local sc, cat = Score5(five)
                        if sc > best then
                            best, bestCat = sc, cat
                            bestHand = { five[1], five[2], five[3], five[4], five[5] }
                        end
                    end
                end
            end
        end
    end
    return best, bestCat, bestHand
end

function Cards.HandName(cards)
    local _, cat = Cards.Best(cards)
    return Cards.HAND_NAMES[cat]
end

---------------------------------------------------------------------------
-- Win chances when the hands are face up (an all-in being run out)
---------------------------------------------------------------------------

-- A job that works out each hand's chance to win from here. It is cut into
-- steps so the game never stalls: call job:Step(n) until it returns true,
-- then read job:Result() (a list of 0..1, ties shared).
--   holes  list of hole-card strings ("AsKd"), board  list of cards so far
-- With one or two cards to come every outcome is counted; before the flop
-- a fixed number are sampled, from a generator seeded by the cards so
-- that every player's screen shows the same numbers.
function Cards.EquityJob(holes, board, samples)
    local used, seed = {}, 7
    local function mark(c)
        used[c] = true
        seed = (seed * 31 + Cards.Rank(c) * 4 + Cards.SUITS:find(Cards.Suit(c), 1, true)) % 2147483647
    end
    local hands = {}
    for i, h in ipairs(holes) do
        hands[i] = Cards.Split(h)
        for _, c in ipairs(hands[i]) do mark(c) end
    end
    for _, c in ipairs(board) do mark(c) end
    local deck = {}
    for _, c in ipairs(Cards.NewDeck()) do if not used[c] then deck[#deck + 1] = c end end
    local need = 5 - #board
    local job = { wins = {}, total = 0 }
    for i = 1, #hands do job.wins[i] = 0 end

    local function score(extra)
        local best, winners = -1, {}
        for i, hand in ipairs(hands) do
            local cards = {}
            for _, c in ipairs(board) do cards[#cards + 1] = c end
            for _, c in ipairs(extra) do cards[#cards + 1] = c end
            local s = Cards.BestOf(hand, cards)
            if s > best then best, winners = s, { i }
            elseif s == best then winners[#winners + 1] = i end
        end
        for _, i in ipairs(winners) do job.wins[i] = job.wins[i] + 1 / #winners end
        job.total = job.total + 1
    end

    local n = #deck
    local exact = need <= 2
    local i1, i2 = 1, 2             -- exact: next pair (or single) to count
    local left = samples or 400     -- sampled: boards still to draw
    local function rand(m)          -- 1..m
        seed = (seed * 48271) % 2147483647
        return (seed % m) + 1
    end

    function job:Step(count)
        if need == 0 then
            if self.total == 0 then score({}) end
            return true
        end
        for _ = 1, count do
            if exact then
                if need == 1 then
                    if i1 > n then return true end
                    score({ deck[i1] })
                    i1 = i1 + 1
                else
                    if i1 >= n then return true end
                    score({ deck[i1], deck[i2] })
                    i2 = i2 + 1
                    if i2 > n then i1 = i1 + 1 i2 = i1 + 1 end
                end
            else
                if left <= 0 then return true end
                left = left - 1
                -- draw `need` different cards by a partial shuffle
                local extra = {}
                for k = 1, need do
                    local j = k - 1 + rand(n - k + 1)
                    deck[k], deck[j] = deck[j], deck[k]
                    extra[k] = deck[k]
                end
                score(extra)
            end
        end
        if exact then
            return (need == 1 and i1 > n) or (need == 2 and i1 >= n)
        end
        return left <= 0
    end

    function job:Result()
        local out = {}
        for i = 1, #hands do out[i] = self.total > 0 and self.wins[i] / self.total or 0 end
        return out
    end
    return job
end

-- The whole job at once (tests, and small cases).
function Cards.Equity(holes, board, samples)
    local job = Cards.EquityJob(holes, board, samples)
    while not job:Step(1000) do end
    return job:Result()
end
