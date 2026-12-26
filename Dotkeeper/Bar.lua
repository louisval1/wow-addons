--[[ Dotkeeper - what you see while you fight: the skill bar, and the minimap button. Display only. ]]

local _, DK = ...

local W = DK.W
local C = W.COLORS

local bar
local step = 1       -- used where the game doesn't offer QueryCastSequence
local NEXT, SMALL, GAP = 46, 34, 6

local function Icon(size, corner)
    local f = CreateFrame("Frame", nil, bar)
    f:SetSize(size, size)
    f.back = W.Shape(f, "Round", C.dark, 0.85, corner, "BACKGROUND", 2)
    f.tex = W.GameIcon(f, size)
    f.tex:SetAllPoints()
    f.ring = W.Shape(f, "Ring", C.accent, 0, corner, "OVERLAY", 2)
    return f
end

local function NextSkill(list)
    if not list or not list.plan then return nil end
    local index = step
    if QueryCastSequence then
        local ok, n = pcall(QueryCastSequence, list.sequence)
        if ok and not DK.isSecret(n) and type(n) == "number" then index = n end
    end
    return list.skills[list.plan.steps[index] or list.plan.steps[1]]
end

-- Our own count of the steps: name = a skill that was cast, nil = start over
function DK.BarStep(name)
    local list = DK.CurrentList()
    if not name or not list or not list.plan then step = 1 return end
    local expected = list.skills[list.plan.steps[step]]
    if expected and expected.name == name then step = step % #list.plan.steps + 1 end
end

local function HeldLabel(r)
    if not r.key or not DK.CanUseModifiers(r) then return nil end
    local held = IsAltKeyDown() and "ALT" or IsControlKeyDown() and "CTRL" or IsShiftKeyDown() and "SHIFT"
    if not held then return nil end
    return held == r.mods.move and "Moving" or held == r.mods.skip and "Skipping DoTs"
        or held == r.mods.restart and "Start over" or nil
end

local shown -- the list the icons are laid out for

local function Layout(list)
    shown = list
    local n = 0
    for _, s in ipairs(list and list.skills or {}) do
        if (s.cd or 0) > 0 and n < 8 then
            n = n + 1
            local f = bar.icons[n]
            if not f then
                f = Icon(SMALL, 7)
                f:SetPoint("BOTTOMLEFT", NEXT + GAP + 4 + (n - 1) * (SMALL + GAP), 5)
                f.line = f:CreateTexture(nil, "OVERLAY")
                f.line:SetPoint("BOTTOMLEFT", 0, -5)
                f.line:SetHeight(3)
                f.text = W.Text(f, 14, C.text, true)
                W.SetFont(f.text, 14, true, "OUTLINE")
                f.text:SetPoint("CENTER")
                bar.icons[n] = f
            end
            f.skill = s
            f.line:SetColorTexture(unpack(W.LANES[(n - 1) % #W.LANES + 1]))
            f.tex:SetTexture(s.icon or DK.FALLBACK_ICON)
            f:Show()
        end
    end
    for i = n + 1, #bar.icons do bar.icons[i]:Hide() end
    bar:SetWidth(NEXT + (n > 0 and GAP + 4 + n * (SMALL + GAP) - GAP or 0))
end

local function Update()
    local r, list = DK.Current(), DK.CurrentList()
    if list ~= shown then step = 1; Layout(list) end
    local skill = NextSkill(list)
    bar.next.tex:SetTexture(skill and skill.icon or DK.FALLBACK_ICON)
    local now = GetTime()
    local warning = DotkeeperDB.warn and DK.warning and DK.warning.untilTime > now and DK.warning.name
    for _, f in ipairs(bar.icons) do
        if f:IsShown() then
            local left = DK.TimeLeft(f.skill.name, f.skill.cd)
            local flash = warning == f.skill.name
            f.text:SetText(flash and "!" or left > 0 and ("%d"):format(math.ceil(left)) or "")
            f.tex:SetDesaturated(left <= 0 and not flash)
            f.tex:SetVertexColor(1, flash and 0.35 or 1, flash and 0.3 or 1)
            f.line:SetWidth(math.max(0.1, SMALL * left / f.skill.cd))
            f.line:SetShown(left > 0 and not flash)
            f.ring:SetColor(C.bad, flash and 0.55 + 0.45 * math.sin(now * 12) or 0)
        end
    end
    local label = warning and warning .. " didn't land" or HeldLabel(r)
    bar.label:SetText(label or "")
    bar.label:SetTextColor(unpack(warning and C.bad or C.text))
end

function DK.CreateBar()
    if bar then return end
    W.UseClassColor()
    local db = DotkeeperDB.bar
    bar = CreateFrame("Frame", "DotkeeperBar", UIParent)
    bar:SetSize(NEXT, NEXT)
    if db.point then
        bar:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
    else
        bar:SetPoint("CENTER", UIParent, "CENTER", 0, -190)
    end
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", bar.StartMoving)
    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
    end)
    bar:SetScript("OnMouseUp", function(_, mouse) if mouse == "RightButton" then DK.ToggleUI() end end)
    W.Tip(bar, "Dotkeeper", "Next cast, then the time left on your DoTs. Drag to move, right-click to open the window.")
    bar.next = Icon(NEXT, 9)
    bar.next:SetPoint("BOTTOMLEFT")
    bar.next.ring:SetColor(C.accent, 1)
    bar.label = W.Text(bar, 12, C.text, true)
    W.SetFont(bar.label, 12, true, "OUTLINE")
    bar.label:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 7)
    bar.icons = {}
    local wait = 0
    bar:SetScript("OnUpdate", function(_, elapsed)
        wait = wait + elapsed
        if wait >= 0.05 then wait = 0; Update() end
    end)
end

function DK.RefreshBar()
    if not bar then return end
    step = 1
    local db = DotkeeperDB.bar
    local list = DK.CurrentList()
    Layout(list)
    bar:SetScale(db.scale or 1)
    bar:EnableMouse(not db.locked)
    bar:SetShown(db.shown and list ~= nil and list.plan ~= nil)
    Update()
end

------------------------------------------------------------------------
-- Minimap button
------------------------------------------------------------------------
local button

local function Place()
    local angle = math.rad(DotkeeperDB.minimap.angle or 215)
    local radius = Minimap:GetWidth() / 2 + 8
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

function DK.CreateMinimapButton()
    if button or not Minimap then return end
    button = CreateFrame("Button", "DotkeeperMinimapButton", Minimap)
    button:SetSize(30, 30)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    local logo = button:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(W.MEDIA .. "Logo")
    logo:SetAllPoints()
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnClick", function() DK.ToggleUI() end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            local scale, mx, my = Minimap:GetEffectiveScale(), Minimap:GetCenter()
            DotkeeperDB.minimap.angle = math.deg(math.atan2(y / scale - my, x / scale - mx))
            Place()
        end)
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    W.Tip(button, "Dotkeeper", "Click to open. Drag to move this button.")
    Place()
    DK.RefreshMinimapButton()
end

function DK.RefreshMinimapButton()
    if button then button:SetShown(DotkeeperDB.minimap.shown) end
end
