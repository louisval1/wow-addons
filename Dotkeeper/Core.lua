--[[ Dotkeeper - saved data, spell lookups and turning a rotation into macro text.

  DotkeeperDB = { active, rotations = { rotation... }, bar = {...} }
  rotation    = { id, name, key, shift, pet, attack, target, skills = { skill... } }
  skill       = { id = spell id, cd = built-in cooldown in seconds, mode = "loop"|"once"|"any" }
]]

local ADDON, DK = ...
Dotkeeper = DK
DK.version = "0.1.0-dev1"
DK.FALLBACK_ICON = 134400

local isSecret = _G.issecretvalue or function() return false end
DK.isSecret = isSecret

function DK.Print(msg) print("|cff7fd45cDotkeeper:|r " .. tostring(msg)) end

DK.MODES = { "loop", "once", "any" }
DK.MODE_LABEL = { loop = "Rotation", once = "Once per target", any = "Whenever ready" }
DK.MODE_HELP = {
    loop = "Part of the rotation. Waits out its built-in cooldown before it is cast again. With a cooldown of 0 it is a filler, cast while the others wait.",
    once = "Cast one time on each new target, such as Hunter's Mark.",
    any  = "Tried on about half of your presses, outside the rotation. For long real cooldowns such as Rapid Fire. The built-in cooldown is not used here.",
}

------------------------------------------------------------------------
-- Spells
------------------------------------------------------------------------
local function Try(f, ...)
    if not f then return nil end
    local ok, a, b = pcall(f, ...)
    if not ok or isSecret(a) or isSecret(b) then return nil end
    return a, b
end

-- name, icon, spell id, cast time in seconds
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

function DK.Known(id)
    if Try(IsPlayerSpell, id) or Try(IsSpellKnown, id) then return true end
    return C_SpellBook and Try(C_SpellBook.IsSpellKnown, id) and true or false
end

-- real cooldown and global cooldown, in seconds
function DK.BaseCooldown(id)
    local cd, gcd = Try((C_Spell and C_Spell.GetSpellBaseCooldown) or GetSpellBaseCooldown, id)
    return (tonumber(cd) or 0) / 1000, gcd and tonumber(gcd) and gcd / 1000 or 1.5
end

local function Harmful(id)
    return Try((C_Spell and C_Spell.IsSpellHarmful) or IsHarmfulSpell, id)
end

-- "... Nature damage over 15 sec." -> 15. Only a starting value; the player can change it.
function DK.SuggestedCooldown(id)
    local text = Try((C_Spell and C_Spell.GetSpellDescription) or GetSpellDescription, id)
    local seconds = type(text) == "string" and text:match("over (%d+%.?%d*) sec")
    return tonumber(seconds) or 0
end

------------------------------------------------------------------------
-- Rotations
------------------------------------------------------------------------
function DK.NewRotation(name)
    local db = DotkeeperDB
    db.nextId = (db.nextId or 0) + 1
    local r = { id = db.nextId, name = name or ("Rotation " .. db.nextId), skills = {},
        attack = true, target = false, pet = false, shift = false }
    table.insert(db.rotations, r)
    return r
end

function DK.Active()
    local db = DotkeeperDB
    return db.rotations[db.active] or db.rotations[1]
end

DK.MAX_SKILLS = 10

function DK.AddSkill(r, idOrName)
    if #r.skills >= DK.MAX_SKILLS then return nil, "A rotation holds up to " .. DK.MAX_SKILLS .. " skills." end
    local name, _, id = DK.Spell(idOrName)
    if not id or not DK.Known(id) then return nil, "You don't know that spell." end
    for _, s in ipairs(r.skills) do
        if DK.Spell(s.id) == name then return nil, name .. " is already in this rotation." end
    end
    local base = DK.BaseCooldown(id)
    local skill = { id = id, cd = DK.SuggestedCooldown(id), mode = base >= 45 and "any" or "loop" }
    table.insert(r.skills, skill)
    return skill
end

-- Skills the planner works with, in list order
function DK.PlannerSkills(r)
    local out = {}
    for _, s in ipairs(r.skills) do
        local name, icon, _, cast = DK.Spell(s.id)
        if s.mode == "loop" and name and DK.Known(s.id) then
            local base, gcd = DK.BaseCooldown(s.id)
            out[#out + 1] = { name = name, icon = icon, id = s.id, cd = s.cd or 0, base = base,
                cast = cast or 0, gcd = gcd }
        end
    end
    return out
end

--[[ Everything one key needs: { main = macro text, any = { macro text... }, plan, skills,
     sequence = the text after /castsequence, problem = reason there is no plan } ]]
function DK.Build(r)
    local skills = DK.PlannerSkills(r)
    local plan, problem = DK.Planner.Plan(skills)
    local head, main, any = {}, {}, {}
    if r.target then head[#head + 1] = "/targetenemy [noexists][dead][help]" end
    head[#head + 1] = "/stopmacro [channeling]"
    if r.attack then head[#head + 1] = "/startattack [harm,nodead]" end
    if r.pet then head[#head + 1] = "/petattack [harm,nodead]" end

    for _, s in ipairs(r.skills) do
        local name = DK.Spell(s.id)
        if name and DK.Known(s.id) then
            local cond = Harmful(s.id) and "[harm,nodead] " or ""
            if s.mode == "once" then
                -- "null" is not a spell, so the sequence rests there until the target changes
                main[#main + 1] = "/castsequence " .. cond .. "reset=target " .. name .. ", null"
            elseif s.mode == "any" then
                any[#any + 1] = "/cast " .. cond .. name
            end
        end
    end

    local out = { plan = plan, problem = problem, skills = skills, any = {} }
    if plan then
        local names, harm = {}, false
        for n, i in ipairs(plan.steps) do
            names[n] = skills[i].name
            harm = harm or Harmful(skills[i].id)
        end
        out.sequence = "reset=target/combat" .. (r.shift and "/shift" or "") .. " " .. table.concat(names, ", ")
        main[#main + 1] = "/castsequence " .. (harm and "[harm,nodead] " or "") .. out.sequence
    end
    local top, body = table.concat(head, "\n") .. "\n", table.concat(main, "\n")
    out.main = body ~= "" and top .. body or ""
    for n, line in ipairs(any) do out.any[n] = top .. line .. "\n" .. body end
    return out
end

function DK.ProblemText(problem, r)
    if problem == "filler" then
        return "Nothing to cast while your cooldowns run. Add a filler: a skill with a cooldown of 0."
    elseif problem == "long" then
        return "One of these cooldowns is too long for the rotation. Set that skill to \"Once per target\"."
    elseif #r.skills == 0 then
        return "Drag a skill here from your spellbook."
    end
    return "None of these skills are part of the rotation yet."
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

local events = CreateFrame("Frame")
local ready = false
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("SPELLS_CHANGED")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        DotkeeperDB = DotkeeperDB or {}
        local db = DotkeeperDB
        db.rotations = db.rotations or {}
        db.bar = db.bar or { shown = true }
        if #db.rotations == 0 then DK.NewRotation("Main") end
        db.active = db.rotations[db.active or 0] and db.active or 1
    elseif event == "PLAYER_LOGIN" then
        ready = true
        DK.CreateBar()
        DK.Refresh()
    elseif ready and event == "SPELLS_CHANGED" then
        DK.Refresh()
    elseif ready and pending then
        DK.Refresh()
    end
end)

SLASH_DOTKEEPER1 = "/dot"
SLASH_DOTKEEPER2 = "/dotkeeper"
SlashCmdList.DOTKEEPER = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "bar" then
        DotkeeperDB.bar.shown = not DotkeeperDB.bar.shown
        DK.RefreshBar()
    elseif msg == "check" then
        DK.PrintGaps()
    elseif msg == "macro" then
        local built = DK.built[DK.Active().id]
        DK.Print(built and built.main ~= "" and built.main or "No rotation yet.")
    else
        DK.ToggleUI()
    end
end
