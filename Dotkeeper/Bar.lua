--[[ Dotkeeper - the small bar: next skill, and a countdown per skill with a built-in cooldown.
  Display only. It also measures the real time between casts, for /dot check. ]]

local _, DK = ...

local bar
local landed = {}    -- spell name -> time of the last cast on this target
local shortest = {}  -- spell name -> { gap, cd }
local step = 1       -- used where the game doesn't offer QueryCastSequence

local function Icon(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.edge = f:CreateTexture(nil, "BACKGROUND")
    f.edge:SetPoint("TOPLEFT", -1, 1)
    f.edge:SetPoint("BOTTOMRIGHT", 1, -1)
    f.edge:SetColorTexture(0, 0, 0, 1)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.text = f:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    f.text:SetPoint("CENTER")
    return f
end

local function Current()
    local r = DK.Active()
    return r, r and DK.built[r.id]
end

local function NextSkill(built)
    if not built or not built.plan then return nil end
    local index = step
    if QueryCastSequence then
        local ok, n = pcall(QueryCastSequence, built.sequence)
        if ok and not DK.isSecret(n) and type(n) == "number" then index = n end
    end
    return built.skills[built.plan.steps[index] or built.plan.steps[1]]
end

local function Update()
    local _, built = Current()
    local skill = NextSkill(built)
    bar.next.tex:SetTexture(skill and skill.icon or DK.FALLBACK_ICON)
    local now = GetTime()
    for _, f in ipairs(bar.icons) do
        if f:IsShown() then
            local left = landed[f.name] and landed[f.name] + f.cd - now or 0
            f.text:SetText(left > 0 and ("%d"):format(math.ceil(left)) or "")
            f.tex:SetDesaturated(left > 0)
        end
    end
end

function DK.CreateBar()
    if bar then return end
    local db = DotkeeperDB.bar
    bar = CreateFrame("Frame", "DotkeeperBar", UIParent)
    bar:SetSize(44, 44)
    if db.point then
        bar:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
    else
        bar:SetPoint("CENTER", 0, -180)
    end
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", bar.StartMoving)
    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
    end)
    bar.next = Icon(bar, 44)
    bar.next:SetPoint("LEFT")
    bar.icons = {}
    local wait = 0
    bar:SetScript("OnUpdate", function(_, elapsed)
        wait = wait + elapsed
        if wait >= 0.1 then wait = 0; Update() end
    end)
end

function DK.RefreshBar()
    if not bar then return end
    step = 1
    local _, built = Current()
    local n = 0
    for _, s in ipairs(built and built.skills or {}) do
        local cd = DK.Planner.Cooldown(s)
        if cd > 0 then
            n = n + 1
            local f = bar.icons[n]
            if not f then
                f = Icon(bar, 30)
                f:SetPoint("LEFT", bar.next, "RIGHT", 6 + (n - 1) * 34, 0)
                bar.icons[n] = f
            end
            f.name, f.cd = s.name, cd
            f.tex:SetTexture(s.icon or DK.FALLBACK_ICON)
            f:Show()
        end
    end
    for i = n + 1, #bar.icons do bar.icons[i]:Hide() end
    bar:SetWidth(44 + (n > 0 and 6 + n * 34 or 0))
    bar:SetShown(DotkeeperDB.bar.shown and built ~= nil and built.plan ~= nil)
    Update()
end

------------------------------------------------------------------------
-- Watching your own casts
------------------------------------------------------------------------
local function OnCast(spellID)
    if DK.isSecret(spellID) then return end
    local name = DK.Spell(spellID)
    local _, built = Current()
    if not name or not built or not built.plan then return end
    local now = GetTime()
    for _, s in ipairs(built.skills) do
        if s.name == name and (s.cd or 0) > 0 then
            if landed[name] then
                local gap = now - landed[name]
                local old = shortest[name]
                if not old or old.cd ~= s.cd or gap < old.gap then shortest[name] = { gap = gap, cd = s.cd } end
            end
            landed[name] = now
        end
    end
    local expected = built.skills[built.plan.steps[step]]
    if expected and expected.name == name then step = step % #built.plan.steps + 1 end
end

function DK.PrintGaps()
    local any = false
    for name, s in pairs(shortest) do
        any = true
        DK.Print(("%s: shortest time between two casts on one target %.1f s (built-in cooldown %g s)"):format(
            name, s.gap, s.cd))
    end
    if not any then DK.Print("Nothing measured yet. Fight one target long enough for a skill to be cast twice.") end
end

local events = CreateFrame("Frame")
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, _, _, spellID)
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        OnCast(spellID)
    else
        step = 1
        wipe(landed)
    end
end)
