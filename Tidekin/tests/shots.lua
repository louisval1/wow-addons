-- Dumps layouts of several screens for tools/render.py.
--   lua5.1 tests/shots.lua OUTDIR    (run from the Tidekin folder)
local out = arg[1] or "/tmp/tidekin-shots"
local mock = dofile("tests/wowmock.lua")
mock.load(".")
local f = TidekinHome
f:Show()
mock.advance(1)
local function shot(name)
    mock.advance(0.6)
    mock.dump(f, out .. "/" .. name .. ".txt")
end
local function more(n) for _ = 1, n do mock.press("More >") end end

shot("care")
mock.press("Play") shot("play")
mock.press("Fish") mock.advance(0.4) shot("fishing")
mock.press("Explore") shot("explore")
mock.press("Shop") shot("shop")
mock.press("Journal") shot("journal")
mock.press("Care") more(1) shot("family")
more(1) shot("nursery")
more(1) shot("clinic")
more(1) shot("kitchen")
mock.press("Play") more(2) mock.press("Play") shot("pearlrace")
mock.press("Explore") more(2) shot("festivals")
mock.press("Shop") more(1) shot("hats")
mock.press("Journal") more(1) shot("honors")
mock.slash("settings") shot("settings")
print("shots written to " .. out)
TidekinDB.shells = 500
mock.press("Shop") more(1) mock.press("Pirate 18") shot("hat")
more(2) mock.press("Sailor 30") shot("hat-belt")
mock.advance(5) shot("hat-belt-walk")
