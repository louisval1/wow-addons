-- Checks for the fixes in 1.0.1.
local mock = dofile("tests/wowmock.lua")
mock.load(".")
local f, db = TidekinHome, TidekinDB
f:Show() mock.advance(1)

-- Fishing: three presses with the needle in the green zone win.
mock.press("Play")
local wins = db.wins
mock.press("Fish")
for _ = 1, 3 do
    -- The needle crosses the centre 1/2.9 s after each start.
    mock.advance(1 / 2.9, 0.01)
    mock.press(_ == 1 and "Catch!" or "Catch!")
end
assert(db.wins == wins + 1, "fishing win not counted")

-- Cuddles add joy at most once every 30 seconds.
db.stats[2] = 40
local pet
for _, r in ipairs(mock.all) do if r.kind == "Button" and r.w > 100 and r.h > 100 and r.w == r.h then pet = r end end
mock.click(pet)
local joy = db.stats[2]
for _ = 1, 10 do mock.click(pet) end
assert(db.stats[2] == joy, "cuddle spam raised joy to " .. db.stats[2])

-- A round in progress can finish even with low energy.
mock.press("Play") mock.press("More >") mock.press("More >")
mock.press("Play", true)        -- the game's own Play button starts Pearl Race
db.stats[4] = 1
local before = db.arcade.race.round.total
mock.press("+1")
assert(db.arcade.race.round == nil or db.arcade.race.round.total > before, "move blocked by energy")

-- Warming an egg is limited to once every 20 seconds.
mock.press("Care") mock.press("More >") mock.press("More >")
local egg = db.life.egg
local ready = egg.ready
mock.press("Warm") mock.press("Warm") mock.press("Warm")
assert(egg.ready == ready - 30, "warm spam")
io.write("RULES OK\n")
