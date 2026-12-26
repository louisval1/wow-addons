--[[ Dotkeeper - saved data, spell lookups and turning a rotation into macro text.

  DotkeeperDB = { active, rotations = { rotation... }, bar = {...}, minimap = {...}, warn, sound }
  rotation    = { id, name, key, skills = { skill... }, forms = { [form name] = { skill... } },
                  mods = { skip, move, restart = "ALT"|"CTRL"|"SHIFT" }, attack, target, pet }
  skill       = { kind = nil (a spell)|"slot"|"item", id, cd = built-in cooldown in seconds,
                  mode = "loop"|"once"|"any", channel, finisher }
]]

local ADDON, DK = ...
Dotkeeper = DK
DK.version = "0.2.0-dev1"
DK.FALLBACK_ICON = 134400
DK.MAX_SKILLS = 14
DK.MAX_ROTATIONS = 7
DK.MACRO_LIMIT = 1023
DK.MIN_DOT = 6   -- shortest effect in seconds that is suggested as a built-in cooldown

local isSecret = _G.issecretvalue or function() return false end
DK.isSecret = isSecret

function DK.Print(msg) print("|cffa6d86eDotkeeper:|r " .. tostring(msg)) end

DK.MODES = { "loop", "once", "any" }
DK.MODE_LABEL = { loop = "In rotation", once = "Once per target", any = "Whenever ready" }
DK.MODE_HELP = {
    loop = "Waits out its built-in cooldown before it comes back. At 0 seconds it is a filler.",
    once = "Cast one time on each new target, like Hunter's Mark.",
    any  = "Tried on about half your presses. For long cooldowns, procs and trinkets.",
}

------------------------------------------------------------------------
-- Spells and items
------------------------------------------------------------------------
local function Try(f, ...)
    if not f then return nil end
    local ok, a, b = pcall(f, ...)
    if not ok or isSecret(a) or isSecret(b) then return nil end
    return a, b
end
DK.Try = Try

-- name, icon, spell id, cast time in seconds. By name, the game gives the highest rank you know.
function DK.Spell(idOrName)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = Try(C_Spell.GetSpellInfo, idOrName)
        if info and not isSecret(info.name) then
            local cast = info.castTime
            if isSecret(cast) then cast = 0 end
            return info.name, info.iconID, info.spellID, (cast or 0) / 1000
        end
    elseif GetSpellInfo then
        local name, _, icon, cast, _, _, id = GetSpellInfo(idOrName)
        return name, icon, id, (cast or 0) / 1000
    end
end

local function KnownId(id)
    if Try(IsPlayerSpell, id) or Try(IsSpellKnown, id) then return true end
    return C_SpellBook and Try(C_SpellBook.IsSpellKnown, id) and true or false
end

-- The spell as your character has it now: name, icon, id of your rank, cast time. Nil if unknown.
function DK.MySpell(idOrName)
    local name, icon, id, cast = DK.Spell(idOrName)
    if not name then return nil end
    local name2, icon2, id2, cast2 = DK.Spell(name)
    if id2 and KnownId(id2) then return name2, icon2, id2, cast2 end
    if id and KnownId(id) then return name, icon, id, cast end
end

DK.SLOT_NAME = { [13] = "Top trinket", [14] = "Bottom trinket" }

-- What the lists show for a skill: name, icon, and whether you can use it now
function DK.Describe(skill)
    if skill.kind == "slot" then
        local icon = Try(GetInventoryItemTexture, "player", skill.id)
        return DK.SLOT_NAME[skill.id] or ("Slot " .. skill.id), icon or DK.FALLBACK_ICON, icon ~= nil
    elseif skill.kind == "item" then
        local name = Try((C_Item and C_Item.GetItemNameByID) or GetItemInfo, skill.id)
        local icon = Try((C_Item and C_Item.GetItemIconByID) or GetItemIcon, skill.id)
        return name or ("Item " .. skill.id), icon or DK.FALLBACK_ICON, true
    end
    local name, icon = DK.MySpell(skill.id)
    if name then return name, icon or DK.FALLBACK_ICON, true end
    name, icon = DK.Spell(skill.id)
    return name or ("Spell " .. skill.id), icon or DK.FALLBACK_ICON, false
end

-- real cooldown and global cooldown, in seconds
function DK.BaseCooldown(id)
    local cd, gcd = Try((C_Spell and C_Spell.GetSpellBaseCooldown) or GetSpellBaseCooldown, id)
    return (tonumber(cd) or 0) / 1000, tonumber(gcd) and gcd / 1000 or 1.5
end

local function Harmful(id)
    return Try((C_Spell and C_Spell.IsSpellHarmful) or IsHarmfulSpell, id) and true or false
end
DK.Harmful = Harmful

local function IsChanneled(id)
    local data = C_TooltipInfo and Try(C_TooltipInfo.GetSpellByID, id)
    if not data or not data.lines or not SPELL_CAST_CHANNELED then return false end
    for _, line in ipairs(data.lines) do
        for _, text in ipairs({ line.leftText or false, line.rightText or false }) do
            if not isSecret(text) and text == SPELL_CAST_CHANNELED then return true end
        end
    end
    return false
end

-- What the tooltip says: seconds an effect lasts ("... damage over 15 sec."), whether that is
-- a channel, and whether it is a finishing move. Starting values the player can change.
function DK.ReadTooltip(id)
    local text = Try((C_Spell and C_Spell.GetSpellDescription) or GetSpellDescription, id)
    if type(text) ~= "string" then return 0, false, false end
    local finisher = text:find("[Ff]inishing move") ~= nil
    local seconds = 0
    for value in text:gmatch("over (%d+%.?%d*) sec") do
        -- a finisher lists a length per combo point: plan for the longest
        if seconds == 0 or finisher then seconds = math.max(seconds, tonumber(value)) end
    end
    return seconds, IsChanneled(id), finisher
end

------------------------------------------------------------------------
-- Stances and forms
------------------------------------------------------------------------
local FORM_CLASSES = { WARRIOR = true, DRUID = true, ROGUE = true, PRIEST = true }

function DK.Class()
    local _, class = UnitClass("player")
    return class
end

-- { index on the stance bar, name, icon } for classes that fight differently per form
function DK.Forms()
    local out = {}
    if not FORM_CLASSES[DK.Class()] then return out end
    for index = 1, Try(GetNumShapeshiftForms) or 0 do
        local ok, icon, _, _, spell = pcall(GetShapeshiftFormInfo, index)
        if ok and spell and not isSecret(spell) then
            local name = DK.Spell(spell)
            -- Bear Form becomes Dire Bear Form later on and keeps its list
            if name then out[#out + 1] = { index = index, name = name:gsub("^Dire ", ""), icon = icon } end
        end
    end
    return out
end

------------------------------------------------------------------------
-- Rotations
------------------------------------------------------------------------
-- These start their shots or wand themselves, and a melee swing would get in the way
local RANGED = { HUNTER = true, MAGE = true, PRIEST = true, WARLOCK = true }

function DK.NewRotation(name)
    local db = DotkeeperDB
    if #db.rotations >= DK.MAX_ROTATIONS then return nil end
    db.nextId = (db.nextId or 0) + 1
    local r = { id = db.nextId, name = name or ("Rotation " .. db.nextId), skills = {}, forms = {},
        mods = { skip = "ALT", move = "CTRL" }, attack = not RANGED[DK.Class()], target = false, pet = false }
    table.insert(db.rotations, r)
    return r
end

function DK.Active()
    local db = DotkeeperDB
    return db.rotations[db.active] or db.rotations[1]
end

-- The list being edited: the chosen stance's own list, or the general one
function DK.EditList(create)
    local r = DK.Active()
    if DK.editForm then
        if create and not r.forms[DK.editForm] then r.forms[DK.editForm] = {} end
        return r.forms[DK.editForm] or {}
    end
    return r.skills
end

local function Same(a, b)
    if (a.kind or "spell") ~= (b.kind or "spell") then return false end
    return a.id == b.id or (not a.kind and DK.Spell(a.id) ~= nil and DK.Spell(a.id) == DK.Spell(b.id))
end

function DK.Find(list, skill)
    for i, s in ipairs(list) do if Same(s, skill) then return i end end
end

-- Returns a new skill with sensible settings, or nil and why not
function DK.NewSkill(kind, id)
    if kind == "slot" or kind == "item" then
        return { kind = kind, id = id, cd = 0, mode = "any" }
    end
    local name, _, mine, cast = DK.MySpell(id)
    if not name then return nil, "You don't know that spell." end
    if Try((C_Spell and C_Spell.IsSpellPassive) or IsPassiveSpell, mine) then
        return nil, name .. " is passive, so there is nothing to cast."
    end
    local base, gcd = DK.BaseCooldown(mine)
    local seconds, channeled, finisher = DK.ReadTooltip(mine)
    -- a few seconds of burning after a Fireball is no reason to hold the next one back
    local skill = { id = mine, cd = seconds >= DK.MIN_DOT and seconds or 0, mode = "loop" }
    if channeled then
        skill.cd, skill.channel = 0, seconds > 0 and seconds or nil
    elseif base >= 45 or (gcd == 0 and cast == 0) then
        skill.mode = "any"
    end
    if finisher then
        skill.finisher = true
        if skill.cd == 0 then skill.cd = 10 end
    end
    return skill
end

function DK.AddSkill(list, kind, id)
    if #list >= DK.MAX_SKILLS then return nil, "This list is full (" .. DK.MAX_SKILLS .. " skills)." end
    local skill, problem = DK.NewSkill(kind, id)
    if not skill then return nil, problem end
    if DK.Find(list, skill) then return nil, DK.Describe(skill) .. " is already in this list." end
    list[#list + 1] = skill
    return skill
end

------------------------------------------------------------------------
-- From a skill list to macro text
------------------------------------------------------------------------
-- Skills the planner works with, in list order
local function PlannerSkills(list)
    local out = {}
    for _, s in ipairs(list) do
        if s.mode == "loop" and not s.kind then
            local name, icon, id, cast = DK.MySpell(s.id)
            if name then
                local base, gcd = DK.BaseCooldown(id)
                out[#out + 1] = { name = name, icon = icon, id = id, cd = s.cd or 0, base = base,
                    cast = cast or 0, gcd = gcd, channel = s.channel, finisher = s.finisher }
            end
        end
    end
    return out
end

-- Left out while "skip DoTs" is held: effects the addon waits on. A finisher that only deals
-- damage has a built-in cooldown for its combo points, so it stays.
function DK.IsLasting(skill)
    if (skill.cd or 0) <= (skill.base or 0) then return false end
    return not skill.finisher or DK.ReadTooltip(skill.id) > 0
end

-- Planning takes a moment, so the same question is only worked out once
local plans = {}
local function Plan(skills)
    local parts = {}
    for i, s in ipairs(skills) do
        parts[i] = table.concat({ s.name, s.cd, s.base, s.cast, s.gcd, s.channel or 0, s.finisher and 1 or 0 }, ":")
    end
    local key = table.concat(parts, ";")
    if not plans[key] then
        local plan, problem = DK.Planner.Plan(skills)
        plans[key] = { plan, problem }
    end
    return plans[key][1], plans[key][2]
end

local function Sequence(skills, plan, reset)
    local names, harm = {}, false
    for n, i in ipairs(plan.steps) do
        names[n] = skills[i].name
        harm = harm or Harmful(skills[i].id)
    end
    local text = reset .. " " .. table.concat(names, ", ")
    return "/castsequence " .. (harm and "[harm,nodead] " or "") .. text, text
end

local function Join(...)
    local out = {}
    for _, text in ipairs({ ... }) do if text ~= "" then out[#out + 1] = text end end
    return table.concat(out, "\n")
end

--[[ Everything one list needs:
     { main, skip = macro text; mainAny, skipAny, move = { macro text... };
       plan, skills, problem, sequence = the text after /castsequence } ]]
function DK.BuildList(r, list)
    local skills = PlannerSkills(list)
    local plan, problem = Plan(skills)
    local out = { plan = plan, problem = problem, skills = skills, mainAny = {}, skipAny = {}, move = {} }

    local head = {}
    if r.target then head[#head + 1] = "/targetenemy [noexists][dead][help]" end
    head[#head + 1] = "/stopmacro [channeling]"
    if r.attack then head[#head + 1] = "/startattack [harm,nodead]" end
    if r.pet then head[#head + 1] = "/petattack [harm,nodead]" end
    local top = table.concat(head, "\n")

    local once, onceMoving, any, move = {}, {}, {}, {}
    for _, s in ipairs(list) do
        if s.kind then
            local line = "/use [combat,harm,nodead] " .. (s.kind == "item" and "item:" or "") .. s.id
            any[#any + 1] = line
            move[#move + 1] = line
        else
            local name, _, id, cast = DK.MySpell(s.id)
            if name then
                local cond = Harmful(id) and "[harm,nodead] " or ""
                local instant = cast == 0 and not s.channel
                if s.mode == "once" then
                    -- "null" is not a spell, so the sequence rests there until the target changes
                    local line = "/castsequence " .. cond .. "reset=target " .. name .. ", null"
                    once[#once + 1] = line
                    if instant then onceMoving[#onceMoving + 1] = line end
                elseif s.mode == "any" then
                    any[#any + 1] = "/cast " .. cond .. name
                    if instant then move[#move + 1] = "/cast " .. cond .. name end
                elseif instant and not DK.IsLasting({ id = id, cd = s.cd, base = DK.BaseCooldown(id), finisher = s.finisher }) then
                    move[#move + 1] = "/cast " .. cond .. name
                end
            end
        end
    end
    local onceText = table.concat(once, "\n")

    local main, skip = "", ""
    if plan then
        local restart = r.mods.restart and "/" .. r.mods.restart:lower() or ""
        main, out.sequence = Sequence(skills, plan, "reset=target/combat" .. restart)
    end
    local rest = {}
    for _, s in ipairs(skills) do if not DK.IsLasting(s) then rest[#rest + 1] = s end end
    local restPlan = Plan(rest)
    if restPlan then skip = Sequence(rest, restPlan, "reset=target/combat") end
    out.canSkip = restPlan ~= nil or #any > 0
    out.canMove = #move > 0

    local function Finish(body)
        if body == "" then return "" end
        local text = Join(top, body)
        if #text > DK.MACRO_LIMIT then out.problem = "text" end
        return text
    end
    out.main = Finish(Join(onceText, main))
    out.skip = Finish(Join(onceText, skip))
    for n, line in ipairs(any) do
        out.mainAny[n] = Finish(Join(line, onceText, main))
        out.skipAny[n] = Finish(Join(line, onceText, skip))
    end
    for n, line in ipairs(move) do
        out.move[n] = Finish(Join(table.concat(onceMoving, "\n"), line))
    end
    out.empty = out.main == "" and #any == 0
    if out.problem == "text" then
        out.plan, out.empty = nil, true
        out.main, out.skip, out.mainAny, out.skipAny, out.move = "", "", {}, {}, {}
    end
    return out
end

-- { general, [form index] = list } for one rotation
function DK.Build(r)
    local built = { general = DK.BuildList(r, r.skills), forms = {}, byName = {} }
    built.empty = built.general.empty
    for _, form in ipairs(DK.Forms()) do
        local list = r.forms[form.name]
        if list and #list > 0 then
            local b = DK.BuildList(r, list)
            built.forms[form.index], built.byName[form.name] = b, b
            built.empty = built.empty and b.empty
        end
    end
    return built
end

function DK.ProblemText(built, list)
    if #list == 0 then return "Add skills to see the order they are cast in." end
    if built.problem == "filler" then
        return "There is nothing to cast while your cooldowns run. Add a filler: a skill set to 0 seconds."
    elseif built.problem == "long" then
        return "One of these cooldowns is too long to plan around. Set that skill to Once per target."
    elseif built.problem == "text" then
        return "This list is too long for one key. Remove a skill."
    end
    return "No skill is set to In rotation, so there is no order to plan."
end

-- The rotation whose key you pressed last. The one open in the window may be another.
function DK.Current()
    for _, r in ipairs(DotkeeperDB.rotations) do if r.id == DK.pressed then return r end end
    return DK.Active()
end

-- The built list your key uses right now
function DK.CurrentList()
    local built = DK.built[DK.Current().id]
    if not built then return nil end
    return built.forms[Try(GetShapeshiftForm) or 0] or built.general
end

------------------------------------------------------------------------
-- Updates
------------------------------------------------------------------------
DK.built = {}
local pending = false

-- Secure buttons can't change in combat, so changes wait until it ends
function DK.Refresh()
    if InCombatLockdown() then
        pending = true
    else
        pending = false
        for _, r in ipairs(DotkeeperDB.rotations) do DK.built[r.id] = DK.Build(r) end
        DK.SyncSecure()
    end
    if DK.RefreshUI then DK.RefreshUI() end
    if DK.RefreshBar then DK.RefreshBar() end
end

function DK.HasPendingChanges() return pending end

-- Several game events can arrive together, so one refresh answers them all
local queued = false
local function RefreshSoon()
    if queued then return end
    queued = true
    C_Timer.After(0.2, function() queued = false; DK.Refresh() end)
end

local function Upgrade(db)
    db.rotations = db.rotations or {}
    db.bar = db.bar or { shown = true }
    db.minimap = db.minimap or { shown = true, angle = 215 }
    if db.warn == nil then db.warn = true end
    if db.sound == nil then db.sound = true end
    for _, r in ipairs(db.rotations) do
        r.forms = r.forms or {}
        if not r.mods then
            r.mods = { skip = "ALT", move = "CTRL", restart = r.shift and "SHIFT" or nil }
            r.shift = nil
        end
    end
    if #db.rotations == 0 then DK.NewRotation("Main") end
    db.active = db.rotations[db.active or 0] and db.active or 1
end

local events = CreateFrame("Frame")
local ready = false
for _, event in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED",
    "UPDATE_SHAPESHIFT_FORMS", "PLAYER_EQUIPMENT_CHANGED" }) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        DotkeeperDB = DotkeeperDB or {}
        Upgrade(DotkeeperDB)
    elseif event == "PLAYER_LOGIN" then
        ready = true
        DK.CreateBar()
        DK.CreateMinimapButton()
        DK.Refresh()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if ready and pending then DK.Refresh() end
    elseif ready then
        RefreshSoon()
    end
end)

SLASH_DOTKEEPER1 = "/dot"
SLASH_DOTKEEPER2 = "/dotkeeper"
SlashCmdList.DOTKEEPER = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "bar" then
        DotkeeperDB.bar.shown = not DotkeeperDB.bar.shown
        DK.Refresh()
    elseif msg == "check" then
        DK.PrintGaps()
    elseif msg == "macro" then
        local list = DK.CurrentList()
        DK.Print(list and list.main ~= "" and list.main or "No rotation yet.")
    elseif msg == "guide" or msg == "help" then
        DK.ShowPage("guide")
    else
        DK.ToggleUI()
    end
end

function Dotkeeper_OnCompartmentClick() DK.ToggleUI() end
