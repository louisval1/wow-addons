-- Plays through every loop with the real UI code in the mock client and,
-- given a folder, dumps layouts for tools/render.py.
--   lua5.1 tests/loops.lua [OUTDIR]
local mock = dofile("tests/wowmock.lua")
local out = arg[1]
math.randomseed(11)
local ns = mock.load(".")
local db = TamaWOWDB
local Sim, S = ns.Sim, ns.Screens.S
local shots = {}
local function shot(name)
    if not out then return end
    mock.dump(TamaWOWFrame, out .. "/" .. name .. ".txt")
    shots[#shots + 1] = name
end
local function adv(s) mock.advance(s, 1 / 30) end
-- Picks a menu row by its label, scrolling to it like a player would.
local function pick(label)
    for i, d in ipairs(S.ov.list) do
        if d.label == label then
            ns.Screens.Scroll(i - 1 - S.ov.offset - 2)
            mock.press(label)
            return
        end
    end
    error("no row " .. label)
end
local p = db.pet
assert(p.stage == "egg")
SlashCmdList.TAMAWOW("")
assert(TamaWOWFrame:IsShown())
adv(1)
shot("01-egg")
-- Clicking the egg warms it.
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
shot("03-baby")

-- Feed
p.hunger, p.happy = 1.5, 3
mock.click(ns.Device.icons.feed)
assert(S.ov.mode == "list")
shot("04-feed-menu")
mock.press("Grilled Fish")
adv(0.9)
shot("05-eating")
adv(2)
assert(p.hunger > 2)

-- Status pages
mock.click(ns.Device.icons.status)
shot("06-status-care")
mock.press("Info"); shot("07-status-info")
mock.press("Shop"); shot("08-shop")
db.shells = 200
mock.press("Clam Chowder")
assert(db.pantry.chowder == 1, "bought chowder")
pick("Rubber Duck")
assert(db.owned.duck)
pick("Coral Cove")
assert(db.settings.bg == "reef")
mock.press("Hall"); shot("09-hall")
ns.Screens.Button("C")
assert(not S.ov:IsShown())

-- Games through their buttons
for _, g in ipairs(ns.Games.LIST) do
    p.happy, p.sick, p.fake = 2, 0, nil
    mock.click(ns.Device.icons.play)
    if g.key == "which" then shot("10-play-menu") end
    mock.press(g.name)
    assert(S.game and S.game.key == g.key)
    adv(0.5)
    if g.key == "bubbles" then
        adv(3)
        shot("12-bubbles")
        local popped = 0
        for _ = 1, 400 do
            for _, b in ipairs(S.game and {} or {}) do end
            adv(0.05)
            if not S.game then break end
            -- pop every bubble on screen
            for _, w in ipairs(mock.all) do
                if w.kind == "Button" and w.scripts.OnMouseDown and w:IsVisible() and w.gold ~= nil then
                    w.scripts.OnMouseDown(w); popped = popped + 1
                end
            end
        end
        assert(popped >= 12, "popped " .. popped)
    else
        if g.key == "which" then shot("11-which-way") end
        if g.key == "pearl" then shot("13-pearl") end
        for _ = 1, 5 do
            ns.Screens.Button("A")
            adv(1.7)
        end
    end
    assert(not S.game, g.key .. " finished")
    assert(S.ov:IsShown() and S.ov.mode == "card", "result card")
    if g.key == "pearl" then shot("14-result") end
    mock.press("Done")
end
assert(db.stats.gamesPlayed == 3)

-- Mess, sickness and a call
p.poops = {{x = 0.2}, {x = 0.75}, {x = 0.86}}
p.sick = 1
p.hunger = 0
adv(2)
assert(p.calls.sick and p.calls.hungry)
shot("15-sick-mess")
mock.click(ns.Device.icons.medicine)
adv(1.2)
assert(p.sick == 0)
mock.click(ns.Device.icons.clean)
adv(0.7); shot("16-cleaning")
adv(1.5)
assert(#p.poops == 0)
mock.click(ns.Device.icons.attention)

-- Discipline
p.stage = "child"; p.fake = true
mock.click(ns.Device.icons.feed); mock.press("Grilled Fish")
assert(p.refused)
adv(0.3); shot("17-refuse")
adv(1.5)
mock.click(ns.Device.icons.scold)
assert(p.discipline == 25)
p.stage = "baby"
adv(1.5)

-- Sleep with lights
p.awakeFor = Sim.STAGES.baby.awake + 1
adv(1.2)
assert(p.asleep)
mock.click(ns.Device.icons.lights)
adv(1.5)
shot("18-sleeping")
p.sleepLeft = 0.5
adv(2)
assert(not p.asleep)

-- Growing up through every stage
p.hunger, p.happy = 4, 4
for _, stage in ipairs({"child", "teen", "adult"}) do
    local st = Sim.STAGES[p.stage]
    p.age = st.until_ - 0.5
    p.awakeFor = 0
    adv(1.2)
    assert(p.stage == stage, "now " .. p.stage)
    adv(1.2); shot("19-evolve-" .. stage .. "-flash")
    adv(2.5)
    if stage == "adult" then shot("20-adult-card"); ns.Screens.Button("C") end
    adv(1)
    shot("21-" .. stage)
end

-- Every adult form draws
for form in pairs(Sim.FORMS) do p.form = form; adv(0.3); if out then shot("22-form-" .. form) end end

-- Settings
mock.click(ns.Device.icons.status); ns.Screens.Button("C")
ns.Screens.OpenSettings(); shot("23-settings")
mock.press("Sounds"); assert(db.settings.sound == false); mock.press("Sounds"); assert(db.settings.sound)
ns.Screens.Button("C")

-- Death and a new egg
p.lifespan = p.age + 0.5
adv(1.5)
assert(p.stage == "dead")
adv(1.5); shot("24-ghost")
adv(3)
shot("25-farewell")
mock.press("New egg")
assert(db.pet.stage == "egg" and db.pet.gen == 2 and #db.memorial == 1)
adv(1); shot("26-new-egg")

-- Mini pet while closed
ns.Device.Hide()
assert(TamaWOWMini:IsShown())
adv(1)
if out then mock.dump(TamaWOWMini, out .. "/27-mini.txt"); shots[#shots + 1] = "27-mini" end

-- Offline catch-up on a fresh login
io.write("loops ok ", #shots, " shots\n")
if out then
    local f = io.open(out .. "/list.txt", "w")
    f:write(table.concat(shots, "\n"), "\n")
    f:close()
end
