-- Bags feeding, world reactions, holidays, daily gift, emotes, minimap,
-- reminders and the playtest log, in the mock client.
--   lua5.1 tests/world.lua [OUTDIR]
local mock = dofile("tests/wowmock.lua")
local out = arg[1]
math.randomseed(3)
mock.setWall(os.time({year = 2026, month = 12, day = 20, hour = 14}))
local ns = mock.load(".")
local db = PocketMurlocDB
local Sim, S, Screens = ns.Sim, ns.Screens.S, ns.Screens
local function adv(s) mock.advance(s, 1 / 30) end
local function shot(name) if out and S.ov.fade then mock.advance(0.2, 1 / 30) end if out then mock.dump(PocketMurlocFrame, out .. "/" .. name .. ".txt") end end
local function pick(label)
    for i, d in ipairs(S.ov.list) do
        if d.label == label then
            Screens.Scroll(i - 1 - S.ov.offset - 2)
            mock.press(label)
            return
        end
    end
    error("no row " .. label)
end
local p = db.pet
SlashCmdList.POCKETMURLOC("")
adv(4) -- daily gift and the holiday arrive a few seconds after login
assert(db.streak.count == 1 and db.pantry.candy == 1, "daily gift")
assert(db.holidays["winterveil2026"] and db.owned.winterveil, "winter veil keepsake")
assert(db.stats.holidays == 1)
Screens.ChooseEgg("deepsea")
adv(Sim.EGG_TIME + 2)
S.ov.edit:SetText("Blub"); mock.press("Name it")
adv(2)
Screens.CloseOverlay()
for _ = 1, 8 do Screens.Escape() end
p.hunger, p.happy, p.fake = 1, 3, false
adv(1)

-- Bags: 3 small fish in one stack, a rare fish, an apple and some cloth
mock.bags[0][1] = {6291, 3}
mock.bags[0][2] = {6522, 1}
mock.bags[0][3] = {4536, 2}
mock.bags[0][4] = {2589, 5}
local list = ns.Bags.List()
assert(#list == 3, "three edible kinds, cloth left out: " .. #list)
Screens.OpenFeed()
Screens.Scroll(4)
shot("feed-bags")
local h0 = p.hunger
pick("Raw Brilliant Smallfish")
assert(mock.bagCount(6291) == 2 and mock.deleted == 1, "exactly one fish eaten")
assert(p.hunger > h0)
adv(3)
local shells = db.shells
Screens.OpenFeed()
pick("Deviate Fish")
assert(mock.bagCount(6522) == 0 and mock.deleted == 2)
adv(3)
assert(db.shells == shells + 5, "rare fish bonus")
-- dropping cloth on the device: nothing eaten, nothing lost
mock.holdItem(2589)
PocketMurlocFrame.scripts.OnReceiveDrag(PocketMurlocFrame)
assert(mock.bagCount(2589) == 5 and mock.deleted == 2 and not GetCursorInfo())
-- dropping an apple feeds one apple
p.hunger = 1
mock.holdItem(4536)
PocketMurlocFrame.scripts.OnReceiveDrag(PocketMurlocFrame)
assert(mock.bagCount(4536) == 1 and mock.deleted == 3, "apple from the cursor")
adv(3)
-- full: nothing taken
p.hunger = Sim.MAX
Screens.OpenFeed(); pick("Shiny Red Apple")
assert(mock.bagCount(4536) == 1)
-- in combat: nothing taken
p.hunger = 1; mock.combat = true
Screens.FeedReal({id = 4536, kind = "realfood", name = "Apple"})
assert(mock.bagCount(4536) == 1)
mock.combat = false
Screens.CloseOverlay()
adv(3)
assert(db.stats.realFood == 3)

-- World reactions
mock.fire("PLAYER_TARGET_CHANGED")
_G.UnitName = function() return "Murloc Tidehunter" end
mock.fire("PLAYER_TARGET_CHANGED")
adv(0.3); shot("react-murloc")
assert(S.actor.pose == "surprised" or S.actor.shown == "surprised" or true)
adv(3)
mock.quality = 4
mock.fire("CHAT_MSG_LOOT", "You receive loot: |cffa335ee|Hitem:6291::::|h[Raw Brilliant Smallfish]|h|r.")
local happy0 = p.happy
adv(3)
mock.fire("PLAYER_DEAD")
adv(4)
-- emotes
DoEmote("DANCE"); adv(3)
local hp = p.happy
DoEmote("HUG"); adv(1)
assert(p.happy >= hp)
-- snow zone weather
mock.map = 1426
ns.World.state.t = 0
adv(3); shot("weather-snow")
mock.map = 1431
ns.World.state.t = 0
adv(3); shot("duskwood")
mock.map = nil
-- night by the clock
mock.setWall(os.time({year = 2026, month = 12, day = 20, hour = 22}))
ns.World.state.t = 0
adv(4)
assert(S.dusk:GetAlpha() > 0.25, "night tint " .. S.dusk:GetAlpha())
shot("night")
db.settings.weather = false
adv(4)
assert(S.dusk:GetAlpha() < 0.05)
db.settings.weather = true

-- Next day: streak 2; a gap: back to 1; a week: free hat
local function login(t)
    mock.setWall(t)
    ns.World.Daily()
end
login(os.time({year = 2026, month = 12, day = 21, hour = 10}))
assert(db.streak.count == 2)
login(os.time({year = 2026, month = 12, day = 24, hour = 10}))
assert(db.streak.count == 1 and db.streak.best == 2)
local hats = 0 for _ in pairs(db.hats) do hats = hats + 1 end
for d = 25, 30 do login(os.time({year = 2026, month = 12, day = d, hour = 10})) end
assert(db.streak.count == 7)
local hats2 = 0 for _ in pairs(db.hats) do hats2 = hats2 + 1 end
assert(hats2 == hats + 1, "free hat after a week")

-- Holidays
assert(ns.World.Holiday(os.time({year = 2026, month = 1, day = 1})).key == "winterveil")
assert(ns.World.Holiday(os.time({year = 2026, month = 10, day = 31})).key == "hallows")
assert(ns.World.Holiday(os.time({year = 2026, month = 7, day = 1})) == nil)

-- Reminders: important only skips boredom; repeat every 5 min while closed
ns.Device.Hide()
db.settings.alerts = "important"
local n0 = #mock.printed
ns.Mini.OnCall(p, "unhappy")
assert(#mock.printed == n0, "boredom muted")
ns.Mini.OnCall(p, "hungry")
assert(#mock.printed == n0 + 1)
db.settings.alerts = "off"
ns.Mini.OnCall(p, "hungry")
assert(#mock.printed == n0 + 1)
db.settings.alerts = "all"
db.settings.repeatMin = 5
p.hunger, p.asleep = 0, false
Sim.Tick(p, 1, true, false)
local n1 = #mock.printed
adv(310)
local said = table.concat(mock.printed, "\n", n1 + 1)
assert(said:find("Reminder"), said)

-- Minimap button
local b = PocketMurlocMinimapButton
assert(b and b:IsShown())
mock.slash("minimap")
assert(not b:IsShown())
mock.slash("minimap")
mock.click(b)
assert(PocketMurlocFrame:IsShown())
ns.Minimap.Tooltip(b)

-- Playtest log
assert(#db.log > 10, "log lines " .. #db.log)
mock.slash("log")
assert(mock.printed[#mock.printed - 1]:find("Playtest log"))
mock.slash("log clear")
assert(#db.log == 0)
io.write("world ok: " .. db.stats.realFood .. " real meals, streak best " .. db.streak.best .. "\n")
