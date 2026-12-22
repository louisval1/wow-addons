-- Plays through every loop with the real UI code in the mock client and,
-- given a folder, dumps layouts for tools/render.py.
--   lua5.1 tests/loops.lua [OUTDIR]
local mock = dofile("tests/wowmock.lua")
local out = arg[1]
math.randomseed(11)
local ns = mock.load(".")
local db = PocketMurlocDB
local Sim, S, Screens = ns.Sim, ns.Screens.S, ns.Screens
local shots = {}
local function shot(name)
    if not out then return end
    if S.ov.fade then mock.advance(0.2, 1 / 30) end
    mock.dump(PocketMurlocFrame, out .. "/" .. name .. ".txt")
    shots[#shots + 1] = name
end
local function adv(s) mock.advance(s, 1 / 30) end
local function page(name) Screens.Status(Screens.PageIndex(name)); mock.advance(0.25, 1 / 30) end
-- Picks a menu row by its label, scrolling to it like a player would.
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

local p = db.pet
assert(p.stage == "egg" and #p.traits >= 1)
SlashCmdList.POCKETMURLOC("")
assert(PocketMurlocFrame:IsShown())
-- Choose a starter egg
assert(p.picking, "egg picker first")
adv(1)
shot("00-pick-egg")
local t0p = p.eggT
adv(5)
assert(p.eggT == t0p, "egg waits while picking")
mock.click(S.picker.eggs[2])
assert(p.variant == "coral" and not p.picking)
adv(1)
shot("01-egg")
local t0 = p.eggT
mock.click(S.patBtn)
assert(p.eggT < t0 - 3)
adv(Sim.EGG_TIME)
assert(p.stage == "baby")
adv(1.6)
assert(S.ov:IsShown() and S.ov.mode == "name", "naming card")
shot("02-name")
S.ov.edit:SetText("Blub")
mock.press("Name it")
assert(p.name == "Blub")
adv(2.5)
assert(S.ov:IsShown() and S.ov.title:GetText():find("Feed"), "tour starts")
shot("03-tour")
for _ = 1, 7 do mock.press("Next") end
mock.press("Done")
assert(db.toured and not S.ov:IsShown())
adv(2)
shot("04-baby")

-- Feed
p.hunger, p.happy = 1.5, 3
mock.click(ns.Device.icons.feed)
assert(S.ov.mode == "list")
shot("05-feed-menu")
mock.press("Grilled Fish")
adv(0.5)
shot("06-eating")
adv(2.4)
assert(p.hunger > 2)

-- Status book
mock.click(ns.Device.icons.status)
shot("07-care")
page("Info"); shot("08-info")
page("Shop")
db.shells = 400
mock.press("Clam Chowder")
assert(db.pantry.chowder == 1, "bought chowder")
pick("Rubber Duck")
assert(db.owned.duck)
pick("Coral Cove")
assert(db.settings.bg == "reef")
shot("09-shop")
page("Wardrobe")
pick("Pirate Tricorn")
assert(db.hats.pirate and p.hat == "pirate")
shot("10-wardrobe")
page("Hall"); shot("11-hall")
page("Help")
-- the arrows flip pages
mock.click(S.ov.pager[2])
assert(S.ov.page == 1)
ns.Screens.Button("C")
assert(not S.ov:IsShown())

-- Games through their buttons
for _, g in ipairs(ns.Games.LIST) do
    p.happy, p.sick, p.fake, p.hunger = 2, 0, nil, 4
    p.awakeFor = 0
    mock.click(ns.Device.icons.play)
    if g.key == "which" then shot("12-play-menu") end
    mock.press(g.name)
    assert(S.game and S.game.key == g.key, "started " .. g.key)
    adv(0.5)
    local cur = S.game
    if g.key == "bubbles" then
        adv(3)
        shot("14-bubbles")
        for _ = 1, 400 do
            adv(0.05)
            if not S.game then break end
            for _, w in ipairs(mock.all) do
                if w.kind == "Button" and w.scripts.OnMouseDown and w:IsVisible() and w.gold ~= nil then w.scripts.OnMouseDown(w) end
            end
        end
    elseif g.key == "fish" then
        -- A perfect catcher: stand under the lowest fish, away from boots.
        for i = 1, 900 do
            if not S.game then break end
            local best
            for _, w in ipairs(mock.all) do
                if w.what and w.what ~= "boot" and w.y and w:IsVisible() and (not best or w.y < best.y) then best = w end
            end
            if best then S.actor.x = best.x end
            if i == 200 then shot("16-fish") end
            adv(1 / 30)
        end
    elseif g.key == "song" then
        for round = 1, 6 do
            for _ = 1, 200 do if not S.game or cur.listening then break end adv(0.05) end
            if not S.game then break end
            if round == 2 then shot("17-song") end
            for _, n in ipairs(cur.song) do ns.Screens.Button(({"A", "B", "C"})[n]) end
            adv(0.1)
        end
        for _ = 1, 60 do if not S.game then break end adv(0.05) end
    else
        if g.key == "which" then shot("13-which-way") end
        if g.key == "pearl" then shot("15-pearl") end
        for _ = 1, 5 do ns.Screens.Button("A"); adv(1.7) end
    end
    assert(not S.game, g.key .. " finished")
    assert(S.ov:IsShown() and S.ov.mode == "card", "result card " .. g.key)
    if g.key == "song" then shot("18-result") end
    io.write(g.key, ": ", S.ov.title:GetText(), "\n")
    mock.press("Done")
end
assert(db.stats.gamesPlayed == 5)

-- Mess, sickness and a call
p.poops = {{x = 0.2}, {x = 0.75}, {x = 0.86}}
p.sick, p.hunger = 1, 0
adv(2)
assert(p.calls.sick and p.calls.hungry)
shot("19-sick-mess")
mock.click(ns.Device.icons.medicine)
adv(1.2)
assert(p.sick == 0)
mock.click(ns.Device.icons.clean)
adv(0.9); shot("20-cleaning")
adv(2)
assert(#p.poops == 0 and db.stats.cleaned == 3)

-- Fair play: in combat nothing becomes a mistake, and you get one summary after.
p.hunger, p.happy = 4, 4; p.calls = {}; adv(1); p.hunger, p.happy = 0, 2
local before = p.total
mock.combat = true
adv(1)
mock.printed = {}
mock.advance(Sim.CALL_LIMIT + 60, 0.5)
assert(p.total == before, "no mistakes in combat")
assert(#mock.printed == 0 or not table.concat(mock.printed):find("is hungry"), "no alert in combat")
mock.combat = false
adv(1)
assert(table.concat(mock.printed, "\n"):find("You're free"), "summary after combat")
p.hunger = 4

-- Discipline
p.stage = "child"; p.fake = true
mock.click(ns.Device.icons.feed); mock.press("Grilled Fish")
assert(p.refused)
adv(0.3); shot("21-refuse")
adv(1.5)
mock.click(ns.Device.icons.scold)
assert(p.discipline == 25)
adv(1.5)

-- Tricks (child): teach Wave until learned, then show off.
for _ = 1, 12 do
    if (p.tricks.wave or 0) >= 100 then break end
    p.sick, p.fake, p.asleep = 0, nil, false
    mock.click(ns.Device.icons.play)
    pick("Teach: Wave")
    adv(0.6)
    adv(1.5)
end
assert(p.tricks.wave >= 100, "learned wave")
p.tricks.dance = 100
Screens.Perform("dance", function() end)
adv(0.5); shot("22-dance")
adv(3)

-- Wishes (teen)
p.stage = "teen"; p.age = Sim.STAGES.child.until_ + 1
p.wish = {kind = "food", key = "chowder", left = Sim.WISH_TIME}
adv(1); shot("23-wish")
local shells = db.shells
mock.click(ns.Device.icons.feed); mock.press("Clam Chowder")
adv(2.5)
assert(not p.wish and db.stats.wishes == 1 and db.shells >= shells + 10, "wish granted")

-- Adventures
local s0 = db.shells
mock.fire("QUEST_TURNED_IN", 1)
assert(db.shells == s0 + 3)
mock.map = 1436; mock.zoneName = "Westfall"
mock.fire("ZONE_CHANGED_NEW_AREA")
assert(db.owned.westfall, "souvenir")
adv(1); shot("24-souvenir")
mock.map = nil; mock.zoneName = nil

-- Friends: hello, visit, gift, race
msg("H^1.0.0-dev2^Gloop^warrior^Mrgler^2^crown^30^28^3^sporty,hardy^0")
assert(ns.Net.friends.Friendo and ns.Net.friends.Friendo.petName == "Gloop")
page("Friends"); shot("25-friends")
mock.press("Gloop  |cffaabbccMrgler|r")
shot("26-friend-card")
mock.press("Wave")
assert(lastSent():find("^W"))
adv(2)
ns.Screens.CloseOverlay(); ns.Screens.CloseOverlay()
msg("W^Gloop")
adv(1.2); shot("27-visit")
adv(6)
local candyBefore = db.pantry.candy or 0
msg("G^candy")
assert(db.pantry.candy == candyBefore + 1)
page("Friends"); mock.press("Gloop  |cffaabbccMrgler|r"); mock.press("More"); mock.press("Race")
local seed = tonumber(lastSent():match("^R%^(%d+)"))
assert(seed)
msg("A^" .. seed .. "^28^3")
adv(3); shot("28-race")
adv(10)
assert(S.ov:IsShown() and S.ov.mode == "card", "race result")
shot("29-race-result")
mock.press("OK")
adv(3)

-- Growing up through every stage
p.hunger, p.happy = 4, 4
for _, stage in ipairs({"adult"}) do
    local st = Sim.STAGES[p.stage]
    p.age = st.until_ - 0.5
    p.awakeFor = 0
    adv(1.2)
    assert(p.stage == stage, "now " .. p.stage)
    adv(3.5)
    if stage == "adult" then shot("30-adult-card"); ns.Screens.Button("C") end
    adv(1)
end
shot("31-adult-hat")

-- Pairing: a friend asks, we accept.
msg("M^sporty,hardy^deepsea")
adv(0.5)
assert(S.ov:IsShown(), "pair invite")
shot("32-pair-invite")
mock.press("Yes")
assert(p.mate and p.mate.name == "Gloop" and lastSent():find("^K"))
page("Album"); shot("33-album")
page("Awards"); shot("34-awards")
page("Tree"); shot("34b-tree")
page("Colours"); shot("34c-colours")
page("Leaders"); shot("34d-leaders")
ns.Screens.Button("C")

-- Every adult form draws, with a hat, in a different colour each
local colourKeys, ci = Sim.VARIANT_ORDER, 0
local keepVariant = p.variant
for form in pairs(Sim.FORMS) do
    ci = ci % #colourKeys + 1
    p.form, p.variant, p.shiny = form, colourKeys[ci], ci == 3
    adv(0.6)
    if out then shot("35-form-" .. form .. "-" .. colourKeys[ci]) end
end
p.variant, p.shiny = keepVariant, false

-- Settings
ns.Screens.OpenSettings(); shot("36-settings")
mock.press("Sounds"); assert(db.settings.sound == false); mock.press("Sounds"); assert(db.settings.sound)
ns.Screens.Button("C")

-- Death and a new egg that inherits
p.lifespan = p.age + 0.5
adv(1.5)
assert(p.stage == "dead")
adv(1.5); shot("37-ghost")
adv(3.5)
shot("38-farewell")
mock.press("New egg")
local egg = db.pet
assert(egg.stage == "egg" and egg.gen == 2 and #db.memorial == 1)
assert(not egg.picking, "a paired egg needs no picking")
assert(({coral = 1, deepsea = 1, orchid = 1, abyss = 1})[egg.variant], "egg colour from coral + deepsea: " .. tostring(egg.variant))
adv(1); shot("38b-paired-egg")
assert(#egg.traits >= 1)
page("Hall"); shot("39-hall")
ns.Screens.Button("C")

-- Mini pet while closed
ns.Device.Hide()
assert(PocketMurlocMini:IsShown())
adv(1)
if out then mock.dump(PocketMurlocMini, out .. "/40-mini.txt"); shots[#shots + 1] = "40-mini" end

ns.Awards.Check()
local n = 0
for _ in pairs(db.awards) do n = n + 1 end
io.write("loops ok ", #shots, " shots, ", n, " achievements\n")
if out then
    local f = io.open(out .. "/list.txt", "w")
    f:write(table.concat(shots, "\n"), "\n")
    f:close()
end

-- Escape backs out of menus before it closes the device.
do
    local f = ns.Device.frame
    ns.Device.Show()
    mock.click(ns.Device.icons.status)
    assert(S.ov:IsShown())
    f.scripts.OnKeyDown(f, "ESCAPE")
    assert(not S.ov:IsShown() and f.propagate == false, "escape closes the menu")
    f.scripts.OnKeyDown(f, "ESCAPE")
    assert(f.propagate == true, "escape passes on with nothing open")
    io.write("escape ok\n")
end
