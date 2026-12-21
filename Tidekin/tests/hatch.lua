-- First launch: egg, helping it hatch, the hatch sequence and naming.
--   lua5.1 tests/hatch.lua [SHOTDIR]
local out = arg[1]
local mock = dofile("tests/wowmock.lua")
local ns = mock.load(".")
local db = TidekinDB
local f = TidekinHome
local function shot(name) if out then mock.dump(f, out .. "/" .. name .. ".txt") end end
assert(f:IsShown(), "window opens on first launch")
assert(not db.hatched and db.egg and db.egg.ready > time(), "starts with an egg")
mock.advance(1)
shot("01-egg")
-- Tabs are locked while the egg waits.
mock.press("Shop")
assert(ns.UI and db.hatched == false)
local before = db.egg.ready
mock.press("Warm")
assert(db.egg.ready == before - 20, "warm takes 20 s off")
mock.press("Sing")
assert(db.egg.ready == before - 20, "help has a cooldown")
mock.advance(4.1)
mock.press("Sing")
assert(db.egg.ready == before - 30)
-- Wait it out.
local left = db.egg.ready - time()
mock.advance(left - 1, 0.25)
assert(ns.Hatch.State() == "egg")
mock.advance(1.2, 0.05)
assert(ns.Hatch.State() == "shaking", "shakes when ready: " .. ns.Hatch.State())
mock.advance(1.3, 0.02)
shot("02-shaking")
mock.advance(0.5, 0.02)
assert(ns.Hatch.State() == "popping")
shot("03-pop")
mock.advance(1.5, 0.02)
assert(ns.Hatch.State() == "naming")
shot("04-naming")
-- Bad names are refused, a good one finishes the hatch.
local edit = ns.Hatch.Edit()
edit:SetText("")
ns.Hatch.Confirm()
assert(not db.hatched, "empty name refused")
edit:SetText("|cffff0000Evil")
ns.Hatch.Confirm()
assert(not db.hatched, "escape codes refused")
edit:SetText("  Pebble  ")
mock.press("That's you!")
assert(db.hatched and db.name == "Pebble", "named Pebble")
mock.advance(1.2)
shot("05-hatched")
mock.press("Feed")
mock.advance(0.8)
shot("06-feed")
io.write("HATCH OK\n")
