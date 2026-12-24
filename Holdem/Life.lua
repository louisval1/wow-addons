-- Life: a player's lifetime record, achievements, and the guild leaderboard
-- entries others share. Pure Lua (no WoW UI calls), so it can be tested
-- outside the game. Everything here is about pretend chips.

local _, ns = ...

local Life = {}
ns.Life = Life

-- Order matches the badge sheet Media/panel/achievements.blp (4 x 2).
Life.ACH = {
    { id = "champion", name = "Champion", text = "Win a tournament." },
    { id = "royal", name = "Royal flush", text = "Win a showdown with a royal flush." },
    { id = "quads", name = "Four of a kind", text = "Win a showdown with four of a kind." },
    { id = "hammer", name = "The Hammer", text = "Win a showdown holding 7-2." },
    { id = "chipchair", name = "A chip and a chair", text = "Win an all-in after starting the hand with less than one big blind." },
    { id = "hunter", name = "Headhunter", text = "Knock out 3 players in one tournament." },
    { id = "regular", name = "Regular", text = "Play 100 hands." },
    { id = "roller", name = "High roller", text = "Win a pot of 10,000 chips or more." },
}
Life.BY_ID = {}
for i, a in ipairs(Life.ACH) do a.index = i Life.BY_ID[a.id] = a end

Life.BIG_POT = 10000
Life.REGULAR_HANDS = 100
Life.HUNTER_KOS = 3
Life.BOARD_DAYS = 30        -- guild entries older than this are dropped

local FIELDS = { "hands", "won", "showdowns", "showdownsWon", "biggest", "bestCat", "tourneys", "tourneyWins", "knockouts" }

-- Makes sure a saved record has every field; returns it.
function Life.Init(db)
    db = db or {}
    for _, k in ipairs(FIELDS) do db[k] = tonumber(db[k]) or 0 end
    db.ach = db.ach or {}
    return db
end

local function unlock(db, id, when, out)
    if not db.ach[id] then
        db.ach[id] = when or true
        out[#out + 1] = id
    end
end

-- One finished hand, from this player's side. info:
--   dealt      was I dealt in
--   won        chips I won (0 if none)
--   showdown   did the hand go to a showdown that I was part of
--   cat        my hand category at the showdown (Cards.HAND_NAMES index)
--   royal      my hand was a royal flush
--   hole       my two cards, e.g. "7h2c"
--   start      my chips before the hand, bb the big blind
--   allin      I was all-in
--   knockouts  players I knocked out this hand (tournament), koTotal so far at this table
-- Returns the ids of achievements unlocked by this hand.
function Life.Hand(db, info, when)
    local out = {}
    if not info.dealt then return out end
    db.hands = db.hands + 1
    local won = (info.won or 0) > 0
    if info.showdown then db.showdowns = db.showdowns + 1 end
    if won then
        db.won = db.won + 1
        db.biggest = math.max(db.biggest, info.won)
        if info.showdown then
            db.showdownsWon = db.showdownsWon + 1
            db.bestCat = math.max(db.bestCat, info.cat or 0)
            if info.royal then unlock(db, "royal", when, out) end
            if info.cat == 8 then unlock(db, "quads", when, out) end
            local h = info.hole or ""
            local r1, r2 = h:sub(1, 1), h:sub(3, 3)
            if #h == 4 and ((r1 == "7" and r2 == "2") or (r1 == "2" and r2 == "7")) then unlock(db, "hammer", when, out) end
            if info.allin and info.start and info.bb and info.start > 0 and info.start < info.bb then
                unlock(db, "chipchair", when, out)
            end
        end
        if info.won >= Life.BIG_POT then unlock(db, "roller", when, out) end
    end
    if (info.knockouts or 0) > 0 then
        db.knockouts = db.knockouts + info.knockouts
        if (info.koTotal or 0) >= Life.HUNTER_KOS then unlock(db, "hunter", when, out) end
    end
    if db.hands >= Life.REGULAR_HANDS then unlock(db, "regular", when, out) end
    return out
end

-- A tournament I played has ended; place 1 is the winner.
function Life.Tourney(db, place, when)
    local out = {}
    db.tourneys = db.tourneys + 1
    if place == 1 then
        db.tourneyWins = db.tourneyWins + 1
        unlock(db, "champion", when, out)
    end
    return out
end

function Life.AchCount(db)
    local n = 0
    for _, a in ipairs(Life.ACH) do if db.ach[a.id] then n = n + 1 end end
    return n
end

---------------------------------------------------------------------------
-- Guild leaderboard: everyone shares a short summary of their own record.
-- It is what each player's own addon reports, so it is for fun, not proof.
---------------------------------------------------------------------------

-- "hands^won^biggest^tourneyWins^tourneys^bestCat^achievements"
-- Each character keeps its own record. `db` is the saved-variables table;
-- the single account-wide record from before 1.6.10 goes to the first
-- character that logs in.
function Life.ForCharacter(db, key)
    if type(db.lives) ~= "table" then db.lives = {} end
    if type(db.lives[key]) ~= "table" then
        if type(db.life) == "table" and next(db.lives) == nil then db.lives[key] = db.life end
    end
    db.lives[key] = Life.Init(db.lives[key])
    db.life = nil
    return db.lives[key]
end

function Life.Encode(db)
    return table.concat({ db.hands, db.won, db.biggest, db.tourneyWins, db.tourneys, db.bestCat, Life.AchCount(db) }, "^")
end

local function num(x, max)
    x = tonumber(x) or 0
    if x ~= x or x == math.huge then x = 0 end      -- not a number: nothing
    x = math.floor(x)
    if x < 0 then x = 0 end
    if max and x > max then x = max end
    return x
end

-- fields: the parts after the message letter. Returns an entry or nil.
function Life.Decode(fields)
    if #fields < 7 then return nil end
    local e = {
        hands = num(fields[1], 9999999), won = num(fields[2], 9999999), biggest = num(fields[3], 999999999),
        tourneyWins = num(fields[4], 999999), tourneys = num(fields[5], 999999),
        bestCat = num(fields[6], 9), ach = num(fields[7], #Life.ACH),
    }
    if e.won > e.hands or e.tourneyWins > e.tourneys then return nil end      -- can't be right
    return e
end

function Life.Store(board, name, entry, now)
    entry.at = now
    board[name] = entry
end

Life.SORTS = {
    { key = "tourneyWins", label = "Tournaments won" },
    { key = "won", label = "Hands won" },
    { key = "biggest", label = "Biggest pot" },
}

-- The top n of the board (plus my own record under my name), best first.
function Life.Top(board, sortKey, n, now)
    local list = {}
    for name, e in pairs(board) do
        if not now or not e.at or now - e.at <= Life.BOARD_DAYS * 86400 then
            list[#list + 1] = { name = name, hands = e.hands, won = e.won, biggest = e.biggest,
                tourneyWins = e.tourneyWins, tourneys = e.tourneys, bestCat = e.bestCat, ach = e.ach }
        end
    end
    table.sort(list, function(a, b)
        if a[sortKey] ~= b[sortKey] then return a[sortKey] > b[sortKey] end
        if a.won ~= b.won then return a.won > b.won end
        return a.name < b.name
    end)
    local out = {}
    for i = 1, math.min(n or 10, #list) do out[i] = list[i] end
    return out
end

function Life.Prune(board, now)
    for name, e in pairs(board) do
        if e.at and now - e.at > Life.BOARD_DAYS * 86400 then board[name] = nil end
    end
end
