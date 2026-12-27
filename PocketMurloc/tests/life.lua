-- dev7 features in the mock client: bond, tastes, diary, chatter, mailbox
-- gifts, tooltips, weekly quests, treasure hunt, egg basket and gifts, net
-- haul with a friend, decorating, skins, collection, per-character murlocs.
--   lua5.1 tests/life.lua [OUTDIR]
local mock = dofile("tests/wowmock.lua")
local out = arg[1]
math.randomseed(21)
mock.setWall(os.time({year = 2026, month = 12, day = 22, hour = 15}))
local ns = mock.load(".")
local db = PocketMurlocDB
local Sim, S, Screens = ns.Sim, ns.Screens.S, ns.Screens
local function adv(s) mock.advance(s, 1 / 30) end
local shots = {}
local function shot(name) if out and S.ov.fade then mock.advance(0.2, 1 / 30) end if out then mock.dump(PocketMurlocFrame, out .. "/" .. name .. ".txt"); shots[#shots + 1] = name end end
local function page(name) Screens.Status(Screens.PageIndex(name)); mock.advance(0.25, 1 / 30) end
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
local function msg(text, from) mock.fire("CHAT_MSG_ADDON", "PocketMurloc1", text, "WHISPER", (from or "Friendo") .. "-Realm") end
local function lastSent() return mock.sent[#mock.sent][2] end
SlashCmdList.POCKETMURLOC("")
adv(4)
-- a friend's hello so social quests and gifts have someone
msg("H^1.0.0-dev7^Gloop^warrior^Mrgler^2^crown^30^28^3^sporty,hardy^0^orchid^1^2^3^40")

-- Egg basket: a gifted egg shows in the picker and is used up when chosen
msg("E^pearl")
assert(db.eggs[1] == "pearl", "gift egg in basket")
msg("E^nonsense")
assert(#db.eggs == 1)
adv(1)
assert(#Screens.PickList(db.pet) == 6)
shot("00-pick-with-basket")
Screens.ChooseEgg("pearl")
local p = db.pet
assert(p.variant == "pearl" and #db.eggs == 0, "basket egg used")
adv(Sim.EGG_TIME + 2)
S.ov.edit:SetText("Blub"); mock.press("Name it")
adv(2)
for _ = 1, 8 do Screens.Escape() end
assert(p.diary and #p.diary >= 2, "diary: hatched and named")
assert(p.likes and p.hates and p.likes ~= p.hates)

-- Tastes: the favourite is found by feeding it
p.hunger, p.happy = 1, 1
db.pantry[p.likes] = 3; db.pantry[p.hates] = 3
local h0 = p.happy
Sim.Feed(p, p.likes)
assert(p.knowLikes and p.happy > h0)
adv(2)
Sim.Feed(p, p.hates)
assert(p.knowHates)
adv(3)
page("Info"); shot("01-info-bond-tastes")
Screens.CloseOverlay()

-- Bond grows with care, and best friends greet you
local b0 = p.bond
for _ = 1, 10 do p.hunger = 1; Sim.Feed(p, "fish"); Sim.Played(p, true) end
assert(p.bond > b0 + 10, "bond grows " .. p.bond)
p.bond = 80
ns.Device.Hide(); adv(1); ns.Device.Show(); adv(2.5)
assert(Sim.BondLevel(p) == 4)

-- Chatter
db.settings.chatter = true
p.hunger, p.happy = 4, 4
ns.Life.Say(ns.Life.Line(p))
adv(0.5)
assert(S.say:IsShown())
shot("02-chatter")
adv(6)
-- memory of the last zone
mock.zoneName = "Westfall"; mock.fire("ZONE_CHANGED_NEW_AREA")
mock.zoneName = "Duskwood"; mock.fire("ZONE_CHANGED_NEW_AREA")
assert(p.memZone == "Westfall")
mock.zoneName = nil

-- Mailbox gift: once a day, only teens and adults
p.stage, p.form = "adult", "warrior"
local shells = db.shells
local g = ns.Life.MailGift(0.1)
assert(g and db.shells > shells and db.gifts[g.key] == 1, "mail gift")
assert(ns.Life.MailGift(0.1) == nil, "once a day")

-- Tooltips
mock.tipUnit, mock.tipUnitName = "mouseover", "Friendo"
_G.UnitName = function(u) if u == "mouseover" then return "Friendo" end return "Tester" end
GameTooltip.lines = {}
GameTooltip.scripts.OnTooltipSetUnit(GameTooltip)
assert(GameTooltip.lines[1] and GameTooltip.lines[1]:find("Gloop the Orchid Mrgler"), tostring(GameTooltip.lines[1]))
_G.UnitName = function() return "Tester" end

-- Weekly quests: finishing all three pays a bonus and a spare egg
local w = ns.Quests.Ensure()
assert(#w.quests == 3)
for _, e in ipairs(w.quests) do
    local q = ns.Quests.BY[e.key]
    db.stats[q.stat] = (db.stats[q.stat] or 0) + q.n
end
ns.Quests.Check()
assert(w.done[1] and w.done[2] and w.done[3] and w.bonus and #db.eggs == 1, "weekly bonus")
page("Quests"); shot("03-quests")

-- Treasure hunt: four clues, then the dig
local h = w.hunt
local guard = 0
while h.step <= 4 and guard < 10 do
    guard = guard + 1
    page("Treasure"); if guard == 1 then shot("04-treasure") end
    local before = h.step
    local c = ns.Quests.Clue(h.clues[h.step])
    if c.stat then db.stats[c.stat] = (db.stats[c.stat] or 0) + c.n
    elseif c.key == "night" then mock.setWall(os.time({year = 2026, month = 12, day = 22, hour = 23}))
    elseif c.key == "inn" then mock.resting = true end
    ns.Quests.Check()
    mock.resting = false
    mock.setWall(os.time({year = 2026, month = 12, day = 22, hour = 15}))
    assert(h.step > before, "clue " .. c.key)
end
page("Treasure"); shot("05-treasure-dig")
mock.press("Dig!")
assert(h.found and db.furniture.loot)
adv(3); shot("06-dig")
adv(6)

-- Decorating: buy, place, and a device skin
db.shells = 1000
page("Decorate")
pick("Treasure Chest")
pick("Fishbowl")
assert(db.decor.left == "chest" and db.decor.back == "fishbowl", "furniture placed")
pick("Right spot: empty")
assert(db.decor.right ~= nil)
pick("Device: Coral Pink")
assert(db.skins.coral and db.settings.skin == "coral")
Screens.CloseOverlay()
adv(1); shot("07-decorated-coral")
page("Decorate"); pick("Device: Reef Teal"); Screens.CloseOverlay()

-- Net haul with a friend: invite, accept, scores both ways
ns.Net.Haul({owner = "Friendo"})
local id = tonumber(lastSent():match("^C%^(%d+)"))
msg("D^" .. id)
assert(S.game and S.game.key == "haul", "haul started")
adv(3); shot("08-haul")
msg("Q^" .. id .. "^25")
for _ = 1, 80 do
    adv(0.5)
    if not S.game then break end
    S.game.score = 10
end
assert(not S.game and db.stats.coop == 1, "haul finished")
adv(0.3)
shot("09-haul-result")
Screens.CloseOverlay()
-- an invite from them
msg("C^777", "Friendo")
assert(ns.Net.pending and ns.Net.pending.kind == "haul")
ns.Net.Answer(true)
assert(lastSent() == "D^777" and S.game and S.game.key == "haul")
ns.Games.Stop()

-- Gift an egg from the basket to the friend
local n0 = #db.eggs
local ok = ns.Net.GiftEgg({owner = "Friendo"}, db.eggs[1])
assert(ok and #db.eggs == n0 - 1 and lastSent():find("^E%^"))

-- Collection: an adult is recorded
p.stage, p.form = "teen", nil
p.age = Sim.STAGES.teen.until_ + 1
p.stageAge = 99999
for _ = 1, 3 do Sim.Tick(p, 1, true, false) end
assert(p.stage == "adult" and db.collection[p.form .. ":pearl"], "collection")
adv(1)
page("Collection"); shot("10-collection")
page("Diary"); shot("11-diary")
page("Help"); shot("12-help")
Screens.CloseOverlay()

-- Escape swallows only itself: keys pass through again once it's up, and
-- entering combat never leaves movement keys blocked
page("Help")
PocketMurlocFrame.scripts.OnKeyDown(PocketMurlocFrame, "ESCAPE")
assert(PocketMurlocFrame.propagate == false and not S.ov:IsShown())
PocketMurlocFrame.scripts.OnKeyUp(PocketMurlocFrame, "ESCAPE")
assert(PocketMurlocFrame.propagate == true)
page("Help")
PocketMurlocFrame.scripts.OnKeyDown(PocketMurlocFrame, "ESCAPE")
mock.fire("PLAYER_REGEN_DISABLED")
assert(PocketMurlocFrame.propagate == true)

-- Home button: shown on menus and games, one click back to the murloc
mock.advance(0.2, 0.1)
assert(not S.home:IsShown(), "no home button at home")
page("Diary")
mock.advance(0.1, 0.1)
assert(S.home:IsShown())
mock.click(S.home)
mock.advance(0.1, 0.1)
assert(not S.ov:IsShown() and not S.home:IsShown(), "home closes the book")
p.happy, p.hunger, p.awakeFor, p.sick = 3, 4, 0, 0
ns.Games.Start("bubbles")
mock.advance(0.1, 0.1)
assert(S.game and S.home:IsShown())
mock.click(S.home)
assert(not S.game and not S.ov:IsShown(), "home quits a game without a menu")

-- The mini bubble shows the murloc in its own colour
do
    local mini = _G.PocketMurlocMini
    local v0 = p.variant
    p.variant = "coral"; p.sick = 0
    ns.Device.Hide(); ns.Mini.Refresh(); mock.advance(0.2, 0.1)
    assert(mini.skin:IsShown(), "mini murloc is tinted")
    p.variant = "midnight"; mock.advance(0.2, 0.1)
    assert(mini.marks:IsShown(), "mini murloc has markings")
    p.variant = v0; ns.Device.Show(); mock.advance(0.2, 0.1)
end

-- Tooltips never touch secret values
do
    local realIs, realGet = UnitIsPlayer, GameTooltip.GetUnit
    _G.issecretvalue = function(v) return v == "SECRET" end
    _G.UnitIsPlayer = function(u) if u == "SECRET" then error("Secret values are only allowed during untainted execution") end return realIs(u) end
    GameTooltip.GetUnit = function() return "Gloop", "SECRET" end
    local ok, err = pcall(ns.Life.OnTooltipUnit, GameTooltip)
    assert(ok, err)
    _G.issecretvalue, _G.UnitIsPlayer, GameTooltip.GetUnit = nil, realIs, realGet
end

-- Battlegrounds and arenas pause the needs too
for _, kind in ipairs({"pvp", "arena", "raid"}) do
    mock.instance = kind
    assert(ns.Adventure.InInstance(), kind)
    local h0, j0 = p.hunger, p.happy
    mock.advance(120, 0.1)
    assert(p.hunger == h0 and p.happy == j0, kind .. " pauses")
end
mock.instance = false

-- Dying in a raid costs no happiness
mock.instance = true
local hp0 = p.happy
mock.fire("PLAYER_DEAD")
assert(p.happy == hp0)
mock.instance = false

-- Bigger text
db.settings.bigText = true; Screens.ApplyTextSize()
Screens.OpenSettings(); adv(0.3); shot("13-settings-big")
db.settings.bigText = false; Screens.ApplyTextSize()
Screens.CloseOverlay()

mock.slash("log stats")
assert(table.concat(mock.printed, "\n", #mock.printed - 5):find("Playtest stats"))
-- Per-character murloc
local mock2 = dofile("tests/wowmock.lua")
local ns2 = mock2.load(".", {pet = Sim.New(1), gen = 1}, {own = true})
assert(ns2.charOwn and ns2.db == PocketMurlocCharDB.db and ns2.db.pet and ns2.db.pet.picking, "own character murloc")

io.write("life ok: bond " .. math.floor(p.bond) .. ", diary " .. #p.diary .. " entries\n")
if out then
    local f = io.open(out .. "/list.txt", "a")
    f:write(table.concat(shots, "\n"), "\n")
    f:close()
end
