-- An old or partial save must load and every tab must open.
local mock = dofile("tests/wowmock.lua")
mock.load(".", {name="Pip", born=1766000000, last=1766000000, stats={50,50,50}, xp=10, shells=5, skin=9,
    home={log={}}, world={quests=2}})
TidekinHome:Show()
mock.advance(1)
for _, t in ipairs({"Care", "Play", "Explore", "Shop", "Journal"}) do
    mock.press(t)
    for _ = 1, 6 do mock.press("More >") end
end
assert(type(TidekinDB.stats[4]) == "number" and TidekinDB.skin == 1 and TidekinDB.owned[1])
io.write("MIGRATE OK\n")
