-- Saves from 1.0.x (and broken ones) load, skip the egg and open every page.
local mock = dofile("tests/wowmock.lua")
local function ns_ui() return mock.ns.UI end
mock.load(".", {name="Coral", born=1766000000, last=1766000000, stats={50, 50, 50}, xp=120, shells=5, skin=9,
    reduced=true, miniEnabled=true, hat=2,
    life={active=1, pets={{name="Coral", health=42, bond=17}}, fish=7, kelp=1, berry=0},
    home={log={}, zoom=1.2}, world={quests=2}})
local db = TidekinDB
assert(db.hatched and db.name == "Coral" and not db.egg, "old pet kept, no egg")
assert(db.bond == 17 and db.pantry.fish == 7 and db.life == nil, "1.0 nursery data carried over")
assert(db.settings.reduced and db.settings.mini and db.settings.zoom == 1.2, "settings moved")
assert(type(db.stats[4]) == "number" and db.skin == 1 and db.owned[1], "repaired")
TidekinHome:Show()
mock.advance(1)
for t = 1, 5 do
    mock.press(({"Care", "Play", "Explore", "Shop", "Journal"})[t])
    for i = 1, 5 do ns_ui().SetPage(i) mock.advance(0.2) end
end
io.write("MIGRATE OK\n")
