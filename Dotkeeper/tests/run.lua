-- Runs the real addon files against tests/mock.lua. From the addon folder:
--   lua5.1 tests/run.lua game          the addon in play
--   lua5.1 tests/run.lua random 1      the planner on random rotations, with a seed
-- With no arguments it runs both.
local M = dofile("tests/mock.lua")
local part = arg[1]
math.randomseed(tonumber(arg[2]) or 7)
M.book = {}
local DK
local tests = 0

local function Fresh(class, forms)
    if not DK or M.class ~= class or M.forms ~= forms then
        DotkeeperDB = nil
        for _, f in ipairs(M.frames) do f.events = {} end
        DK = M.Load(class, forms)
    end
    M.ResetGame()
    M.timers, M.sounds = {}, 0
    M.combat = false
    DotkeeperDB.rotations, DotkeeperDB.active, DK.editForm = {}, 1, nil
    DotkeeperDB.warn, DotkeeperDB.sound = true, true
    local r = DK.NewRotation("Test")
    M.Target("mob0"); M.Target("mob1")
    r.key = "1"
    return r
end
local function Test(name, f, group)
    if part and part ~= (group or "game") then return end
    f(Fresh("HUNTER"))
    tests = tests + 1
    M.print("ok   " .. name)
end
local function Use(r, ...)
    for _, name in ipairs({ ... }) do assert(DK.AddSkill(r.skills, "spell", name)) end
    DK.Refresh()
end
local function Kept(name, cd)
    local short, long, n = M.Gaps(name)
    assert(short >= cd - 1e-6, ("%s came back after %.2f s"):format(name, short))
    return n, short, long
end
local function Last() return M.game.log[#M.game.log] end

for _, speed in ipairs({ { "20 presses a second", 0.05 }, { "3 presses a second", 0.33 },
    { "1 press a second", 1 }, { "uneven presses", function() return 0.04 + math.random() * 0.9 end } }) do
    Test("Serpent Sting never comes back before 15 s, " .. speed[1], function(r)
        Use(r, "Serpent Sting", "Arcane Shot", "Steady Shot")
        assert(r.skills[1].cd == 15, "15 s is suggested from the tooltip")
        M.Fight(180, speed[2])
        local n, short, long = Kept("Serpent Sting", 15)
        M.print(("       %d casts, %.2f to %.2f s apart"):format(n, short, long))
        assert(n >= 4)
    end)
end

Test("DoTs with cast times and a slow filler", function(r)
    Use(r, "Corruption", "Immolate", "Shadow Bolt")
    M.Fight(300)
    Kept("Corruption", 18)
    Kept("Immolate", 15)
end)

Test("a channeled filler is planned with its length", function(r)
    Use(r, "Shadow Word: Pain", "Mind Flay")
    assert(r.skills[2].cd == 0 and r.skills[2].channel == 3)
    M.Fight(200)
    local _, _, long = Kept("Shadow Word: Pain", 24)
    assert(long < 28, long)
end)

Test("no filler: waits on the real cooldown of Arcane Shot", function(r)
    Use(r, "Serpent Sting", "Arcane Shot")
    M.Fight(180)
    Kept("Serpent Sting", 15)
end)

Test("a DoT alone is refused with a reason", function(r)
    Use(r, "Serpent Sting")
    assert(DK.built[r.id].general.problem == "filler")
    assert(not bindings["1"], "a key with nothing to cast is left alone")
end)

Test("a new target starts from the top", function(r)
    Use(r, "Serpent Sting", "Steady Shot")
    M.Fight(5)
    M.Advance(M.now + 2)
    M.Target("mob2")
    local before = #M.game.log
    M.Fight(4)
    assert(M.game.log[before + 1].name == "Serpent Sting")
end)

Test("once per target, and long cooldowns that never block the rotation", function(r)
    Use(r, "Hunter's Mark", "Serpent Sting", "Steady Shot", "Rapid Fire")
    assert(r.skills[4].mode == "any")
    r.skills[1].mode = "once"
    DK.Refresh()
    M.Fight(120)
    assert(select(3, M.Gaps("Hunter's Mark")) == 1 and select(3, M.Gaps("Rapid Fire")) == 1)
    assert(Kept("Serpent Sting", 15) >= 6)
end)

Test("Alt skips the DoTs, and letting go never brings one back early", function(r)
    Use(r, "Serpent Sting", "Arcane Shot", "Steady Shot")
    M.combat = true
    M.Press(); M.Advance(M.now + 0.1)
    assert(Last().name == "Serpent Sting")
    for _ = 1, 40 do
        M.mods.ALT = math.random() < 0.5
        local stop = M.now + math.random(1, 9)
        while M.now < stop do
            local before = #M.game.log
            M.Press(); M.Advance(M.now + 0.1)
            if M.mods.ALT and #M.game.log > before and M.game.free > M.now + 1.3 then
                assert(Last().name ~= "Serpent Sting")
            end
        end
    end
    Kept("Serpent Sting", 15)
end)

Test("Ctrl gets past a skill you can't cast, with instants only", function(r)
    Use(r, "Serpent Sting", "Steady Shot", "Arcane Shot", "Hunter's Mark")
    r.skills[4].mode = "any"
    DK.Refresh()
    M.cannot["Steady Shot"] = true
    M.Fight(20)
    M.game.log = {}
    M.mods.CTRL = true
    M.Fight(20)
    assert(#M.game.log > 3)
    for _, c in ipairs(M.game.log) do assert(c.name == "Arcane Shot" or c.name == "Hunter's Mark", c.name) end
end)

Test("Start over goes back to the top", function(r)
    Use(r, "Serpent Sting", "Steady Shot")
    DK.SetModifier(r, "restart", "SHIFT")
    M.Fight(6)
    M.Advance(M.now + 3)
    M.game.log = {}
    M.combat = true
    M.mods.SHIFT = true
    M.Press(); M.Advance(M.now + 0.1)
    assert(Last().name == "Serpent Sting")
end)

Test("one modifier does one thing, and none with a key that has its own", function(r)
    Use(r, "Serpent Sting", "Steady Shot")
    DK.SetModifier(r, "move", "ALT")
    assert(r.mods.skip == nil and r.mods.move == "ALT" and bindings["ALT-1"] and not bindings["CTRL-1"])
    DK.SetKey(r, "SHIFT-F")
    assert(bindings["SHIFT-F"] and not bindings["ALT-SHIFT-F"] and not bindings["1"])
end)

Test("a resist is noticed, by counting debuffs", function(r)
    Use(r, "Serpent Sting", "Steady Shot")
    M.combat = true
    M.Press(); M.Advance(M.now + 1.3)
    assert(not DK.warning and DK.TimeLeft("Serpent Sting", 15) > 13)
    M.combat = false; M.Fire("PLAYER_REGEN_ENABLED"); M.Target("mob2")
    M.resist["Serpent Sting"] = true
    M.game.free, M.combat = 0, true
    M.game.seq = {}
    M.Press(); M.Advance(M.now + 1.3)
    assert(DK.warning and DK.warning.name == "Serpent Sting" and M.sounds == 1)
    assert(DK.TimeLeft("Serpent Sting", 15) == 0)
end)

Test("a resist is noticed when debuffs can't be read, and a hit is not", function(r)
    M.hideAuras = true
    Use(r, "Serpent Sting", "Steady Shot")
    M.combat = true
    M.Press(); M.Advance(M.now + 1.3)
    assert(not DK.warning)
    M.combat = false; M.Target("mob3"); M.game.seq, M.game.free = {}, 0
    M.resist["Serpent Sting"] = true
    M.combat = true
    M.Press(); M.Advance(M.now + 1.3)
    assert(DK.warning)
    M.hideAuras = false
    DK.warning = nil
end)

Test("countdowns are remembered per enemy", function(r)
    Use(r, "Serpent Sting", "Steady Shot")
    M.Fight(2)
    M.Target("mob2")
    assert(DK.TimeLeft("Serpent Sting", 15) == 0)
    M.Target("mob1")
    assert(DK.TimeLeft("Serpent Sting", 15) > 10)
end)

Test("trinkets and items are used without stopping the rotation", function(r)
    Use(r, "Serpent Sting", "Steady Shot")
    assert(DK.AddSkill(r.skills, "slot", 13) and DK.AddSkill(r.skills, "item", 555))
    assert(not DK.AddSkill(r.skills, "slot", 13), "only once")
    DK.Refresh()
    M.used = 0
    M.Fight(60)
    assert(M.used > 10)
    assert(Kept("Serpent Sting", 15) >= 4)
end)

Test("the bar follows the rotation whose key you press", function(r)
    Use(r, "Serpent Sting", "Steady Shot")
    local two = DK.NewRotation("Two")
    DK.AddSkill(two.skills, "spell", "Multi-Shot"); DK.AddSkill(two.skills, "spell", "Steady Shot")
    DK.SetKey(two, "2")
    M.Press("2")
    assert(DK.CurrentList() == DK.built[two.id].general)
    M.Press("1")
    assert(DK.CurrentList() == DK.built[r.id].general)
end)

Test("a list too long for one key is refused, not cut off", function(r)
    Use(r, "Serpent Sting", "Steady Shot")
    DK.MACRO_LIMIT = 150
    DK.Refresh()
    DK.MACRO_LIMIT = 1023
    local built = DK.built[r.id]
    assert(built.general.problem == "text" and built.empty and built.general.main == "" and not bindings["1"])
end)

Test("passive and unknown spells are refused", function(r)
    assert(not DK.AddSkill(r.skills, "spell", "Trueshot Aura"))
    assert(not DK.AddSkill(r.skills, "spell", "No Such Spell"))
end)

Test("changes made in combat wait until it ends", function(r)
    Use(r, "Serpent Sting", "Steady Shot")
    local b = M.named[bindings["1"]]
    local before = b.attr["dk0-main"]
    M.combat = true
    r.skills[1].cd = 21
    DK.Refresh()
    assert(b.attr["dk0-main"] == before)
    M.combat = false
    M.Fire("PLAYER_REGEN_ENABLED")
    assert(b.attr["dk0-main"] ~= before)
end)

Test("a rotation saved by 0.1.0 still works", function()
    DotkeeperDB = { nextId = 1, active = 1, rotations = { { id = 1, name = "Main", key = "2", shift = true, attack = true,
        skills = { { id = M.byName["Serpent Sting"].id, cd = 15, mode = "loop" }, { id = M.byName["Steady Shot"].id, cd = 0, mode = "loop" } } } } }
    M.Fire("ADDON_LOADED", "Dotkeeper")
    DK.Refresh()
    assert(bindings["2"] and bindings["SHIFT-2"] and DotkeeperDB.rotations[1].mods.restart == "SHIFT")
end)

local ROGUE, WARRIOR = { "Stealth" }, { "Battle Stance", "Defensive Stance", "Berserker Stance" }
Test("stances use their own list, and General where there is none", function()
    local r = Fresh("WARRIOR", WARRIOR)
    Use(r, "Rend", "Slam")
    r.forms["Berserker Stance"] = {}
    assert(DK.AddSkill(r.forms["Berserker Stance"], "spell", "Whirlwind"))
    assert(DK.AddSkill(r.forms["Berserker Stance"], "spell", "Sunder Armor"))
    DK.Refresh()
    M.form = 1
    M.Fight(5)
    assert(M.game.log[1].name == "Rend")
    M.Advance(M.now + 3)
    M.game.log, M.form = {}, 3
    M.Fight(5)
    assert(M.game.log[1].name == "Whirlwind")
end)

Test("finishing moves wait for combo points", function()
    local r = Fresh("ROGUE", ROGUE)
    DK.UsePreset(DK.PRESETS.ROGUE[3])
    M.form = 1
    M.combat = true; M.Press(); M.Advance(M.now + 1.1)
    assert(Last().name == "Ambush")
    M.form = 0
    M.Fight(200)
    local before = 0
    for _, c in ipairs(M.game.log) do
        if M.byName[c.name].finisher then assert(before >= 5, c.name .. " after " .. before); before = 0 else before = before + 1 end
    end
    Kept("Rupture", 16); Kept("Slice and Dice", 18)
end)

Test("every starter rotation plans, fits the key and keeps its cooldowns", function()
    local FORMS = { WARRIOR = WARRIOR, ROGUE = ROGUE, DRUID = { "Dire Bear Form", "Cat Form" } }
    for class, presets in pairs(DK.PRESETS) do
        for _, preset in ipairs(presets) do
            local r = Fresh(class, FORMS[class])
            assert(DK.UsePreset(preset))
            local built = DK.built[r.id]
            local lists = { [0] = built.general }
            for index, list in pairs(built.forms) do lists[index] = list end
            for index, list in pairs(lists) do
                assert(list.plan, class .. " " .. preset.name .. " " .. tostring(list.problem))
                assert(#list.plan.missing == 0, class .. " " .. preset.name .. " has a skill without a turn")
                M.ResetGame()
                M.form = index
                M.Fight(150)
                assert(#M.game.log > 15, class .. " " .. preset.name .. " casts " .. #M.game.log)
                for _, s in ipairs(list.skills) do if s.cd > 0 then Kept(s.name, s.cd) end end
            end
        end
    end
end)

Test("the window: every control works on every page", function(r)
    M.book = {}
    for id in pairs(M.spells) do M.book[#M.book + 1] = id end
    Use(r, "Serpent Sting", "Arcane Shot", "Steady Shot", "Rapid Fire")
    SlashCmdList.DOTKEEPER("")
    local function ClickAll()
        for i = 1, #M.frames do
            local f = M.frames[i]
            if f.ftype == "Button" and not f.pre and f.enabled and M.Visible(f) then
                if f.scripts.OnEnter then f.scripts.OnEnter(f) end
                if f.scripts.OnClick then f.scripts.OnClick(f, "LeftButton") end
                if f.scripts.OnLeave then f.scripts.OnLeave(f) end
            elseif f.ftype == "EditBox" and M.Visible(f) then
                f:SetFocus(); f:SetText("7"); f.scripts.OnEnterPressed(f)
            end
        end
    end
    for _, page in ipairs({ "skills", "options", "guide", "skills" }) do DK.ShowPage(page); ClickAll() end
    DK.ShowPage("skills")
    DK.OpenPicker(); ClickAll()
    DK.ShowPage("skills")
    DK.OpenStarters(); ClickAll()
    for _, msg in ipairs({ "check", "macro", "bar", "bar", "guide", "" }) do SlashCmdList.DOTKEEPER(msg) end
end)

Test("choosing a key", function(r)
    Use(r, "Serpent Sting", "Steady Shot")
    DK.ShowPage("skills")
    local b
    for _, f in ipairs(M.frames) do if f.scripts.OnKeyDown and M.Visible(f) then b = f end end
    b.scripts.OnClick(b, "LeftButton")
    b.scripts.OnKeyDown(b, "LALT")
    b.scripts.OnKeyDown(b, "F")
    assert(r.key == "F" and bindings["F"] and bindings["ALT-F"])
    b.scripts.OnClick(b, "LeftButton")
    b.scripts.OnKeyDown(b, "ESCAPE")
    assert(r.key == "F")
    b.scripts.OnClick(b, "LeftButton")
    b.scripts.OnClick(b, "Button4")
    assert(r.key == "BUTTON4")
    b.scripts.OnClick(b, "RightButton")
    assert(r.key == nil)
end)

Test("a number typed for one skill is never saved on another", function(r)
    Use(r, "Serpent Sting", "Arcane Shot", "Steady Shot")
    DK.ShowPage("skills")
    local box
    for _, f in ipairs(M.frames) do
        if f.ftype == "EditBox" and M.Visible(f) and f.text == "15" then box = f end
    end
    box:SetFocus(); box.text = "18"
    for _, f in ipairs(M.frames) do -- the first row's "lower priority" arrow
        if f.ftype == "Button" and f.parent == box.parent.parent and f.icon and f.icon.texture:find("Down") then
            f.scripts.OnClick(f, "LeftButton")
        end
    end
    assert(DK.Spell(r.skills[2].id) == "Serpent Sting" and r.skills[2].cd == 18 and r.skills[1].cd == 0)
end)

Test("random rotations keep every cooldown, also when the player stalls", function()
    local P, planned = DK.Planner, 0
    for _ = 1, 1000 do
        local skills = {}
        for i = 1, math.random(1, 6) do
            local cast = math.random() < 0.4 and math.random(2, 6) / 2 or 0
            skills[i] = { name = "Skill " .. i, cast = cast, gcd = math.random() < 0.8 and 1.5 or 1,
                channel = math.random() < 0.1 and 3 or nil, finisher = math.random() < 0.1,
                cd = math.random() < 0.6 and math.random(3, 30) or 0,
                base = math.random() < 0.3 and math.random(4, 20) or 0 }
        end
        local plan = P.Plan(skills)
        if plan then
            planned = planned + 1
            local t, last, built = 0, {}, 0
            for _ = 1, 6 do
                for _, i in ipairs(plan.steps) do
                    local s = skills[i]
                    if math.random() < 0.1 then t = t + math.random(1, 20) end
                    if last[i] then t = math.max(t, last[i] + s.base) end
                    local at = t + s.cast
                    assert(not last[i] or at - last[i] >= s.cd - 0.01,
                        ("skill %d: %.2f under %.2f"):format(i, last[i] and at - last[i] or 0, s.cd))
                    if s.finisher then assert(built >= P.BUILDERS); built = 0 else built = built + 1 end
                    last[i] = at
                    t = t + math.max(s.gcd, s.cast + (s.channel or 0))
                end
            end
        end
    end
    M.print("       " .. planned .. " of 1000 had a workable order")
    assert(planned > 500)
end, "random")

M.print(tests .. " tests passed")
