-- Runs the real addon files against a small model of the game. From the addon folder:
--   lua5.1 tests/run.lua game          the addon in play
--   lua5.1 tests/run.lua random 1      the planner on random rotations, with a seed
-- With no arguments it runs both.
local now, combat = 0, false
local frames, named = {}, {}

-- Frames: any unknown method does nothing. Anything the tests look at is modelled.
local methods = {}
local meta = { __index = function(_, k) return methods[k] or (k:match("^%u") and function() end) or nil end }
local function Frame(name)
    local f = setmetatable({ attr = {}, scripts = {}, shown = true, events = {}, text = "" }, meta)
    if name then f.name = name; named[name] = f; _G[name] = f end
    frames[#frames + 1] = f
    return f
end
function methods:SetAttribute(k, v)
    assert(not combat or self.secure, "blocked: attribute changed in combat")
    self.attr[k] = v
end
function methods:GetAttribute(k) return self.attr[k] end
function methods:SetScript(k, v) self.scripts[k] = v end
function methods:WrapScript(_, _, body) self.pre = assert(loadstring("local self = ... " .. body)) end
function methods:RegisterEvent(e) self.events[e] = true end
function methods:RegisterUnitEvent(e) self.events[e] = true end
function methods:CreateTexture() return Frame() end
function methods:CreateFontString() return Frame() end
function methods:SetText(t) self.text = t end
function methods:GetText() return self.text end
function methods:GetName() return self.name end
function methods:IsShown() return self.shown end
function methods:SetShown(v) self.shown = v and true or false end
function methods:Show() self.shown = true end
function methods:Hide() self.shown = false end
function methods:HasFocus() return false end
function methods:GetChecked() return self.checked end
function methods:SetChecked(v) self.checked = v end
function methods:SetEnabled(v) self.enabled = v end

local function Fire(event, ...)
    for i = 1, #frames do
        local f = frames[i]
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

-- Spells
local spells = {
    [1978] = { name = "Serpent Sting", text = "Stings the target, causing 20 Nature damage over 15 sec." },
    [3044] = { name = "Arcane Shot", base = 6 },
    [2643] = { name = "Multi-Shot", base = 10 },
    [56641] = { name = "Steady Shot", cast = 1.5 },
    [1130] = { name = "Hunter's Mark" },
    [3045] = { name = "Rapid Fire", base = 300 },
    [172] = { name = "Corruption", cast = 2, text = "Corrupts the target, causing 40 Shadow damage over 12 sec." },
    [348] = { name = "Immolate", cast = 2, text = "Burns, then 20 Fire damage over 15 sec." },
    [686] = { name = "Shadow Bolt", cast = 2.5 },
}
local byName = {}
for id, s in pairs(spells) do s.id = id; byName[s.name] = s end

-- Globals
unpack = unpack or table.unpack
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function InCombatLockdown() return combat end
random = math.random
function GetTime() return now end
function CreateFrame(_, name) return Frame(name) end
bindings = {}
function ClearOverrideBindings() assert(not combat); wipe(bindings) end
function SetOverrideBindingClick(_, _, key, button) assert(not combat); bindings[key] = button end
C_Spell = {
    GetSpellInfo = function(x)
        local s = spells[x] or byName[x]
        if s then return { name = s.name, iconID = s.id, spellID = s.id, castTime = (s.cast or 0) * 1000 } end
    end,
    GetSpellBaseCooldown = function(id) return (spells[id].base or 0) * 1000, 1500 end,
    GetSpellDescription = function(id) return spells[id].text or "" end,
    IsSpellHarmful = function(id) return id ~= 3045 end,
}
function IsPlayerSpell(id) return spells[id] ~= nil end
UIParent, GameTooltip, UISpecialFrames, SlashCmdList = Frame(), Frame(), {}, {}
local printed = {}
local realPrint = print
function print(t) printed[#printed + 1] = t end

local DK = {}
for file in io.lines("Dotkeeper.toc") do
    if file:match("%.lua$") then assert(loadfile(file))("Dotkeeper", DK) end
end
Fire("ADDON_LOADED", "Dotkeeper")
Fire("PLAYER_LOGIN")

-- The game: global cooldown, cast times, real cooldowns, /castsequence rules
local game
local function ResetGame() game = { free = 0, cds = {}, seq = {}, log = {} } end

local function StartCast(name, sequence)
    local s = byName[name]
    if not s or game.casting or now < game.free or now < (game.cds[name] or 0) then return false end
    game.free = now + 1.5
    game.casting = { spell = s, done = now + (s.cast or 0), sequence = sequence }
    return true
end
local function Advance(to)
    local c = game.casting
    if c and c.done <= to then
        now = math.max(now, c.done)
        game.casting = nil
        game.cds[c.spell.name] = now + (c.spell.base or 0)
        game.log[#game.log + 1] = { name = c.spell.name, at = now }
        if c.sequence then
            local e = c.sequence
            e.index = e.index % #e + 1
        end
        Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "x", c.spell.id)
    end
    now = to
end
local function RunMacro(text)
    assert(#text <= 1023, "macro too long: " .. #text)
    for line in text:gmatch("[^\n]+") do
        local cmd, rest = line:match("^(/%a+)%s*(.*)$")
        rest = rest:gsub("^%[.-%]%s*", "")
        if cmd == "/castsequence" then
            local e = game.seq[rest]
            if not e then
                e = { index = 1, reset = rest:match("^reset=(%S+)") }
                for name in rest:gsub("^reset=%S+%s*", ""):gmatch("[^,]+") do
                    e[#e + 1] = name:match("^%s*(.-)%s*$")
                end
                game.seq[rest] = e
            end
            if not (game.casting and game.casting.sequence == e) then StartCast(e[e.index], e) end
        elseif cmd == "/cast" then
            StartCast(rest)
        end
    end
end
local function Press()
    local b = assert(named[bindings["1"] or 0], "no binding; " .. tostring(DK.built[DotkeeperDB.rotations[1].id].problem))
    b.secure = true
    b.pre(b)
    b.secure = false
    RunMacro(b.attr.macrotext)
end
local function NewTarget()
    for _, e in pairs(game.seq) do if e.reset:find("target") then e.index = 1 end end
    Fire("PLAYER_TARGET_CHANGED")
end
local function Fight(seconds, gap)
    combat = true
    local stop = now + seconds
    while now < stop do Press(); Advance(now + gap()) end
    combat = false
end
local function Gaps(name)
    local last, short, long, n = nil, math.huge, 0, 0
    for _, c in ipairs(game.log) do
        if c.name == name then
            n = n + 1
            if last then short = math.min(short, c.at - last); long = math.max(long, c.at - last) end
            last = c.at
        end
    end
    return short, long, n
end

local tests = 0
local part = arg[1]
local function Test(name, f, group)
    if part and part ~= (group or "game") then return end
    ResetGame()
    DotkeeperDB.rotations, DotkeeperDB.active = {}, 1
    local r = DK.NewRotation("Test")
    r.key = "1"
    f(r)
    tests = tests + 1
    realPrint("ok   " .. name)
end
local function Use(r, ...)
    for _, id in ipairs({ ... }) do assert(DK.AddSkill(r, id)) end
    DK.Refresh()
end
local function Every(s) return function() return s end end

math.randomseed(tonumber(arg[2]) or 7)
for _, speed in ipairs({ { "20 presses a second", Every(0.05) }, { "3 presses a second", Every(0.33) },
    { "1 press a second", Every(1) }, { "uneven presses", function() return 0.04 + math.random() * 0.9 end } }) do
    Test("Serpent Sting never comes back before 15 s, " .. speed[1], function(r)
        Use(r, 1978, 3044, 56641)
        assert(r.skills[1].cd == 15, "15 s is suggested from the tooltip")
        Fight(180, speed[2])
        local short, long, n = Gaps("Serpent Sting")
        realPrint(("       %d casts, %.2f to %.2f s apart"):format(n, short, long))
        assert(short >= 15 - 1e-6, short)
        assert(n >= 4)
    end)
end

Test("two DoTs with cast times and a slow filler", function(r)
    Use(r, 172, 348, 686)
    Fight(300, Every(0.1))
    for name, cd in pairs({ Corruption = 12, Immolate = 15 }) do
        local short, long, n = Gaps(name)
        realPrint(("       %s: %d casts, %.2f to %.2f s apart"):format(name, n, short, long))
        assert(short >= cd - 1e-6)
    end
end)

Test("no filler: waits on the real cooldown of Arcane Shot", function(r)
    Use(r, 1978, 3044)
    assert(DK.built[r.id].plan)
    Fight(180, Every(0.1))
    assert(Gaps("Serpent Sting") >= 15 - 1e-6)
end)

Test("a DoT alone is refused with a reason", function(r)
    Use(r, 1978)
    assert(DK.built[r.id].problem == "filler")
    assert(not bindings["1"], "a key with nothing to cast is left alone")
end)

Test("a new target starts from the top", function(r)
    Use(r, 1978, 56641)
    Fight(5, Every(0.1))
    Advance(now + 2)
    NewTarget()
    local before = #game.log
    Fight(4, Every(0.1))
    assert(game.log[before + 1].name == "Serpent Sting")
end)

Test("once per target, and a long cooldown that never blocks the rotation", function(r)
    Use(r, 1130, 1978, 56641, 3045)
    assert(r.skills[4].mode == "any", "long real cooldowns start outside the rotation")
    r.skills[1].mode = "once"
    DK.Refresh()
    Fight(120, Every(0.1))
    local _, _, marks = Gaps("Hunter's Mark")
    local _, _, rapid = Gaps("Rapid Fire")
    assert(marks == 1 and rapid == 1, marks .. " " .. rapid)
    assert(Gaps("Serpent Sting") >= 15 - 1e-6)
    local _, _, n = Gaps("Serpent Sting")
    assert(n >= 6, n)
end)

Test("changes made in combat wait until it ends", function(r)
    Use(r, 1978, 56641)
    local before = named[bindings["1"]].attr.macrotext
    combat = true
    r.skills[1].cd = 21
    DK.Refresh()
    assert(named[bindings["1"]].attr.macrotext == before)
    combat = false
    Fire("PLAYER_REGEN_ENABLED")
    assert(named[bindings["1"]].attr.macrotext ~= before)
end)

Test("window and bar open and refresh", function(r)
    Use(r, 1978, 3044, 56641)
    SlashCmdList.DOTKEEPER("")
    r.skills[1].cd = 18
    DK.Refresh()
    for i = 1, #frames do
        local click = frames[i].scripts.OnClick
        if click and not frames[i].pre then click(frames[i], "LeftButton") end
        if frames[i].scripts.OnEnter then frames[i].scripts.OnEnter(frames[i]) end
    end
    SlashCmdList.DOTKEEPER("check")
    SlashCmdList.DOTKEEPER("macro")
    SlashCmdList.DOTKEEPER("bar")
end)

Test("every random rotation keeps every cooldown", function()
    local P, planned = DK.Planner, 0
    for _ = 1, 1000 do
        local skills = {}
        for i = 1, math.random(1, 6) do
            local cast = math.random() < 0.4 and math.random(2, 6) / 2 or 0
            skills[i] = { name = "Skill " .. i, cast = cast, gcd = math.random() < 0.8 and 1.5 or 1,
                cd = math.random() < 0.6 and math.random(3, 30) or 0,
                base = math.random() < 0.3 and math.random(4, 20) or 0 }
        end
        local plan = P.Plan(skills)
        if plan then
            planned = planned + 1
            -- independent check: play it with only the rules the game enforces, and stalls
            local t, last = 0, {}
            for _ = 1, 6 do
                for _, i in ipairs(plan.steps) do
                    local s = skills[i]
                    if math.random() < 0.1 then t = t + math.random(1, 20) end -- the player stalls
                    if last[i] then t = math.max(t, last[i] + s.base) end
                    local at = t + s.cast
                    assert(not last[i] or at - last[i] >= s.cd - 0.01,
                        ("skill %d: %.2f under %.2f"):format(i, last[i] and at - last[i] or 0, s.cd))
                    last[i] = at
                    t = t + math.max(s.gcd, s.cast)
                end
            end
        end
    end
    realPrint("       " .. planned .. " of 1000 had a workable order")
    assert(planned > 600)
end, "random")

realPrint(tests .. " tests passed")
