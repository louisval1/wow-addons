-- Logging back in after a long break: time passes slowly, nothing dies.
local mock = dofile("tests/wowmock.lua")
local ns0 = {}
_G.time = os.time
assert(loadfile("Core.lua"))("PocketMurloc", ns0)
assert(loadfile("Sim.lua"))("PocketMurloc", ns0)
local p = ns0.Sim.New(1)
p.stage, p.name, p.age = "baby", "Blub", 60
local saved = {pet = p, gen = 1, lastSeen = os.time() - 3 * 86400, settings = {awayPace = 0.25, canDie = true}}
mock.setWall(os.time())
local ns = mock.load(".", saved)
local q = PocketMurlocDB.pet
assert(q.stage ~= "dead", "still alive")
assert(q.stage ~= "baby", "grew while away: " .. q.stage)
assert(q.total == 0)
local said = table.concat(mock.printed, "\n")
assert(said:find("While you were away"), said)
io.write("login ok: " .. q.stage .. ", age " .. ns.FormatAge(q.age) .. "\n")
-- Fresh install greets the player
local mock2 = dofile("tests/wowmock.lua")

-- A save from when the addon was called TamaWOW (file renamed by the player)
do
    local old = PocketMurlocDB
    local m3 = dofile("tests/wowmock.lua")
    m3.setWall(os.time())
    _G.TamaWOWDB, _G.TamaWOWCharDB = old, {own = false}
    local ns3 = m3.load(".", nil, nil)
    assert(ns3.db == old and PocketMurlocDB == old and TamaWOWDB == nil, "TamaWOW save carried over")
    assert(PocketMurlocCharDB and TamaWOWCharDB == nil)
    io.write("rename ok: kept " .. tostring(old.pet.name or old.pet.stage) .. "\n")
end
