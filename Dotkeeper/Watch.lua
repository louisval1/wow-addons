--[[ Dotkeeper - watches your own casts. Display only: nothing here reaches the key.
  Keeps a countdown per enemy, notices a DoT that didn't land, and measures the real time
  between casts for /dot check. ]]

local _, DK = ...

local isSecret, Try = DK.isSecret, DK.Try
local FORGET = 90          -- seconds before an enemy you left is forgotten
local LAND_TIME = 1.2      -- seconds a shot may fly before its debuff is looked for
local FAILS = { RESIST = true, MISS = true, DODGE = true, PARRY = true, IMMUNE = true, EVADE = true,
    DEFLECT = true, REFLECT = true, ABSORB = false, BLOCK = false }

local enemies = {}         -- enemy -> { seen, landed = { [spell name] = { at, cd, checked } } }
local target = "none"
local stretch = 0          -- goes up whenever the order starts over
local shortest = {}        -- spell name -> { gap, cd }
local lastFail = 0         -- when your target last avoided something
local countWorks = false   -- the game has shown us our own debuffs at least once
DK.warning = nil           -- { name, untilTime }

local function Enemy()
    local e = enemies[target]
    if not e then e = { landed = {} }; enemies[target] = e end
    e.seen = GetTime()
    return e
end

-- Seconds left before a skill comes back on this target
function DK.TimeLeft(name, cd)
    local e = enemies[target]
    local cast = e and e.landed[name]
    return cast and math.max(0, cast.at + cd - GetTime()) or 0
end

local function SetTarget()
    local guid = Try(UnitExists, "target") and Try(UnitGUID, "target")
    -- an enemy the game won't name starts blank each time
    target = type(guid) == "string" and guid or "none"
    enemies.none = nil
    stretch = stretch + 1
    local now = GetTime()
    for id, e in pairs(enemies) do
        if id ~= target and now - e.seen > FORGET then enemies[id] = nil end
    end
end

------------------------------------------------------------------------
-- Did it land?
------------------------------------------------------------------------
-- How many debuffs of yours are on the target. In combat the game hides which ones they are.
-- Nil if it won't say.
local function CountMine()
    if not C_UnitAuras or not C_UnitAuras.GetAuraDataByIndex then return nil end
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL|PLAYER")
        if not ok then return nil end
        if aura == nil then return i - 1 end
    end
    return 40
end

local function Check(enemy, name, cast)
    if target ~= enemy or enemies[enemy] == nil or enemies[enemy].landed[name] ~= cast then return end
    local now, running = GetTime(), 0
    for _, c in pairs(enemies[enemy].landed) do
        if c.lasting and c.at + c.cd > now then running = running + 1 end
    end
    local mine = CountMine()
    if mine and mine > 0 then countWorks = true end
    local missed
    if mine and countWorks then
        missed = mine < running
    else
        missed = lastFail >= cast.at - 0.1
    end
    if missed then
        enemies[enemy].landed[name] = nil
        DK.warning = { name = name, untilTime = now + 4 }
        if DotkeeperDB.warn and DotkeeperDB.sound and PlaySound then
            pcall(PlaySound, SOUNDKIT and SOUNDKIT.IG_QUEST_FAILED or 847)
        end
    end
end

local function OnCast(spellID)
    if isSecret(spellID) then return end
    local name = DK.Spell(spellID)
    local list = DK.CurrentList()
    if not name or not list then return end
    if DK.BarStep then DK.BarStep(name) end
    for _, s in ipairs(list.skills) do
        if s.name == name and (s.cd or 0) > 0 then
            local e, now = Enemy(), GetTime()
            local before = e.landed[name]
            if before and before.stretch == stretch then
                local gap, old = now - before.at, shortest[name]
                if not old or old.cd ~= s.cd or gap < old.gap then shortest[name] = { gap = gap, cd = s.cd } end
            end
            local lasting = DK.Harmful(s.id) and DK.ReadTooltip(s.id) >= DK.MIN_DOT
            local cast = { at = now, cd = s.cd, stretch = stretch, lasting = lasting }
            e.landed[name] = cast
            if DK.warning and DK.warning.name == name then DK.warning = nil end
            if lasting and DotkeeperDB.warn and target ~= "none" then
                local enemy = target
                C_Timer.After(LAND_TIME, function() Check(enemy, name, cast) end)
            end
        end
    end
end

function DK.PrintGaps()
    local any = false
    for name, s in pairs(shortest) do
        any = true
        DK.Print(("%s: shortest time between two casts on one enemy %.1f s (built-in cooldown %g s)"):format(
            name, s.gap, s.cd))
    end
    if not any then DK.Print("Nothing measured yet. Fight one enemy long enough for a skill to be cast twice.") end
end

local function RestartHeld()
    local modifier = DK.Current().mods.restart
    return modifier == "ALT" and IsAltKeyDown() or modifier == "CTRL" and IsControlKeyDown()
        or modifier == "SHIFT" and IsShiftKeyDown()
end

local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(events.RegisterUnitEvent, events, "UNIT_COMBAT", "target")
events:SetScript("OnEvent", function(_, event, _, action, spellID)
    if not DotkeeperDB or not DotkeeperDB.rotations then return end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if RestartHeld() then stretch = stretch + 1 end
        OnCast(spellID)
    elseif event == "UNIT_COMBAT" then
        if not isSecret(action) and FAILS[action] then lastFail = GetTime() end
    else
        if event == "PLAYER_REGEN_ENABLED" then stretch = stretch + 1 else SetTarget() end
        DK.warning = nil
        if DK.BarStep then DK.BarStep(nil) end
    end
end)
