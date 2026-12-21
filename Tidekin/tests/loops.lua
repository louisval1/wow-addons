-- Plays every game loop and care loop through the real buttons, checking
-- that wins and losses pay out (or not) as promised.
--   lua5.1 tests/loops.lua [SHOTDIR]
local out = arg[1]
local mock = dofile("tests/wowmock.lua")
local ns = mock.load(".", {name = "Pip", born = 1766000000, last = 1767000000, stats = {80, 70, 80, 90}, xp = 0, shells = 200})
local db = TidekinDB
local f = TidekinHome
local press = mock.press
local function shot(name) if out then mock.advance(0.3) mock.dump(f, out .. "/" .. name .. ".txt") end end
local function chip(name) press(name, true) end
local function strip()
    for _, r in ipairs(mock.all) do
        if r.kind == "FontString" and r:IsVisible() and r.w == 398 then return r.text end
    end
end
local function check(cond, msg) if not cond then error(msg .. " | strip: " .. tostring(strip()), 2) end end
local function rest() db.stats = {90, 70, 90, 100} end
assert(db.hatched, "old saves skip the egg")
f:Show() mock.advance(1)
shot("10-care")

-- Fishing --------------------------------------------------------------
press("Play") chip("Fishing")
local shells, wins = db.shells, db.wins
press("Fish")
for n = 1, 3 do
    if n == 2 then shot("11-fishing") end
    local r = db.arcade.fish.round
    -- wait until the needle is near the centre, moving right
    local guard = 0
    while math.abs(ns.Games.Needle(r) - 0.5) > r.zone * 0.5 do mock.advance(0.01, 0.01) guard = guard + 1 assert(guard < 2000) end
    press("Catch!")
end
check(db.wins == wins + 1 and db.shells == shells + 12, "fishing win pays 12 shells")
check(db.arcade.fish.round == nil, "round ends after the win")
-- a miss ends the round
press("Fish")
mock.advance(0.05)
press("Catch!")
check(db.arcade.fish.round == nil and db.wins == wins + 1, "miss ends the round without pay")
-- low energy blocks starting
db.stats[4] = 2
press("Fish")
check(db.arcade.fish.round == nil, "too tired to fish")
rest()

-- Echo Cove ------------------------------------------------------------
chip("Echo Cove")
press("Play", true)
local r = db.arcade.echo.round
check(r and #r.sequence >= 4, "echo starts")
shot("12-echo-show")
press("Hide")
shot("13-echo-repeat")
local names = {"Fish", "Moon", "Star"}
shells = db.shells
for _, v in ipairs(r.sequence) do press(names[v]) end
check(db.arcade.echo.round == nil and db.shells > shells, "echo win pays")
press("Play", true)
r = db.arcade.echo.round
press("Hide")
press(names[r.sequence[1] % 3 + 1])
check(db.arcade.echo.round == nil and db.arcade.echo.streak == 0, "echo mistake ends round")

-- Pearl Race (always leave the crab a multiple of four) -----------------
chip("Pearl Race")
local raceWins = 0
for round = 1, 12 do
    rest()
    press("Play", true)
    local guard = 0
    while db.arcade.race.round do
        local rr = db.arcade.race.round
        local left = rr.target - rr.total
        local pick = left % 4 ~= 0 and left % 4 or 1
        if left <= 3 then pick = left end
        press("+" .. pick)
        if round == 1 and guard == 0 then shot("14-race") end
        guard = guard + 1
        check(guard < 30, "race never ends")
    end
    if db.arcade.race.streak > 0 then raceWins = raceWins + 1 end
end
check(raceWins >= 5, "smart play wins most races (" .. raceWins .. "/12)")

-- Reef Lights (solve by search) -----------------------------------------
chip("Reef Lights")
local function solve(lamps)
    local best
    for mask = 0, 15 do
        local l = {lamps[1], lamps[2], lamps[3], lamps[4]}
        local moves = {}
        for i = 1, 4 do
            if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then
                moves[#moves + 1] = i
                for j = 1, 4 do if math.abs(i - j) ~= 2 then l[j] = not l[j] end end
            end
        end
        if l[1] and l[2] and l[3] and l[4] and (not best or #moves < #best) then best = moves end
    end
    return best
end
for round = 1, 5 do
    rest()
    press("Play", true)
    if round == 1 then shot("15-lights") end
    local lr = db.arcade.lights.round
    local moves = solve(lr.lamps)
    check(moves and #moves <= lr.moves, "every scramble is solvable in the move limit")
    local before = db.arcade.lights.wins
    for _, i in ipairs(moves) do
        press(i .. (db.arcade.lights.round.lamps[i] and " Lit" or " Dark"))
    end
    check(db.arcade.lights.wins == before + 1, "lights solved")
end

-- Deep Dive ---------------------------------------------------------------
chip("Deep Dive")
local diveWins = 0
for round = 1, 12 do
    rest()
    press("Play", true)
    local guard = 0
    while db.arcade.dive.round do
        local d = db.arcade.dive.round
        if d.pearls >= 9 then press("Surface")
        elseif d.air >= 3 then press("Cave")
        elseif d.air >= 2 then press("Shallows")
        else press("End") end
        if round == 1 and guard == 1 then shot("16-dive") end
        guard = guard + 1
        check(guard < 20, "dive never ends")
    end
    if db.arcade.dive.streak > 0 then diveWins = diveWins + 1 end
end
check(diveWins >= 2, "a sensible dive plan usually wins (" .. diveWins .. "/12)")

-- Care -------------------------------------------------------------------
press("Care") chip("Care")
db.stats = {40, 40, 40, 40}
local xp = db.xp
press("Feed") press("Wash")
check(db.stats[1] == 75 and db.stats[3] == 75 and db.xp == xp + 10, "feed and wash")
press("Nap")
check(db.sleep, "napping")
press("Feed")
check(db.stats[1] == 75, "no feeding while asleep")
mock.skip(1801) mock.advance(1.1)
check(not db.sleep and db.stats[4] > 90, "nap restores energy and wakes: " .. db.stats[4])
shells = db.shells
press("Treat")
check(db.shells == shells - 3, "treat costs 3")
chip("Kitchen")
local p = db.pantry
local fish = p.fish
db.stats[1] = 30
press("Chowder")
check(p.fish == fish - 2 and db.stats[1] >= 79, "chowder")
press("Forage")
chip("Clinic")
db.health = 40
press("Remedy")
check(db.health >= 84, "remedy heals")
shot("17-clinic")

-- Explore ------------------------------------------------------------------
press("Explore") chip("Shore")
rest()
shells = db.shells
press("Reef")
check(db.shells == shells + 9 and db.stats[4] == 85, "reef trip")
shot("18-shore")
chip("Voyages")
mock.fire("QUEST_TURNED_IN") mock.fire("QUEST_TURNED_IN") mock.advance(1.1)
press("Quests 2/2")
check(db.world.tokens == 1, "quest bounty pays a token")
mock.map = 1 mock.fire("ZONE_CHANGED_NEW_AREA") mock.map = 2 mock.fire("ZONE_CHANGED_NEW_AREA") mock.advance(1.1)
press("Travel 2/2")
chip("Festivals")
shot("19-festival")
local tokens = db.world.tokens
mock.press(mock.button("Album") and "Album")

-- Shop ---------------------------------------------------------------------
press("Shop") chip("Coats")
press("Rose 30")
check(db.skin == 3, "coat bought and worn")
chip("Hats") press("Wizard 40")
check(db.hat == 4, "hat")
chip("Habitat") press("Palm 30")
check(db.home.placed[8], "palm placed")
chip("Belts") press("Bloom 35")
check(db.home.belt == 11, "belt")
shot("20-dressed")

-- Journal --------------------------------------------------------------------
press("Journal") chip("Daily")
press("Gift")
check(db.gift, "gift after three different tasks")
chip("Honors") chip("Diary") press("Older")
chip("Friends") press("Enable")
check(db.world.enabled, "greetings on")
mock.group = true
press("Wave")
check(#mock.sent == 1 and mock.sent[1][3] == "PARTY", "greeting sent to party")
chip("Settings") press("Vacation")
check(db.home.away, "vacation")
local food = db.stats[1]
mock.skip(6 * 3600) mock.advance(1.1)
check(db.stats[1] == food, "vacation pauses needs")
press("Resume")
mock.skip(6 * 3600) mock.advance(1.1)
check(db.stats[1] < food, "needs fall again")
shot("21-settings")
io.write("LOOPS OK  race " .. raceWins .. "/12  dive " .. diveWins .. "/12\n")
