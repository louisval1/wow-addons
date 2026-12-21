-- TamaWOW: the handheld device window: shell, logo, icon bands, screen and
-- the three A/B/C buttons. The screen contents live in Screens.lua.
local ADDON, ns = ...
local Device = {}
ns.Device = Device
local Art = ns.Art

Device.W = 440
local K = Device.W / Art.DEVICE_W
Device.H = Art.DEVICE_H * K
Device.TOP = {"feed", "lights", "play", "medicine"}
Device.BOTTOM = {"clean", "status", "scold", "attention"}
Device.TIPS = {
    feed = {"Feed", "Meals fill hunger hearts, snacks fill happy hearts."},
    lights = {"Lights", "Turn the lights off when your murloc falls asleep."},
    play = {"Play", "Mini-games make it happy, keep its weight down and earn shells."},
    medicine = {"Medicine", "Cures sickness. Bad colds need two doses."},
    clean = {"Clean", "Wash away the poop before it makes your murloc sick."},
    status = {"Status", "Hearts, age, weight, discipline, shop and memorial."},
    scold = {"Discipline", "Scold it when it calls for nothing or refuses food. Never when it really needs you."},
    attention = {"Attention", "Lights up when your murloc needs you. Ignored calls are care mistakes."},
}
Device.ORDER = {"feed", "lights", "play", "medicine", "clean", "status", "scold", "attention"}

local function px(x) return x * K end
Device.px = px

-- Places `region` over a rectangle given in device pixels.
local function place(region, parent, l, t, r, b)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", px(l), -px(t))
    region:SetSize(px(r - l), px(b - t))
end

local function sound(name)
    if ns.db and ns.db.settings.sound then
        PlaySoundFile(ns.SOUNDS .. name .. ".ogg", "SFX")
    end
end
ns.Sound = sound

local function tooltip(owner, title, text)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 0.85, 0.3)
    if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
end
Device.Tooltip = tooltip

local function iconButton(parent, key, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.glow = b:CreateTexture(nil, "BACKGROUND")
    Art.Fx(b.glow, "glow")
    b.glow:SetBlendMode("ADD")
    b.glow:SetPoint("CENTER")
    b.glow:SetSize(size * 1.7, size * 1.7)
    b.glow:SetAlpha(0)
    b.ring = b:CreateTexture(nil, "BORDER")
    Art.Fx(b.ring, "ring")
    b.ring:SetPoint("CENTER")
    b.ring:SetSize(size * 1.32, size * 1.32)
    b.ring:SetVertexColor(1, 0.85, 0.35, 1)
    b.ring:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    Art.Icon(b.icon, key)
    b.icon:SetPoint("CENTER")
    b.icon:SetSize(size, size)
    b.key, b.size = key, size
    b:SetScript("OnEnter", function(self)
        self.hover = true
        local tip = Device.TIPS[key]
        tooltip(self, tip[1], tip[2])
    end)
    b:SetScript("OnLeave", function(self) self.hover = false; GameTooltip:Hide() end)
    b:SetScript("OnClick", function() Device.Activate(key) end)
    return b
end

function Device.Create()
    local f = CreateFrame("Frame", "TamaWOWFrame", UIParent)
    Device.frame = f
    f:SetSize(Device.W, Device.H)
    f:SetPoint("CENTER", UIParent, "CENTER", 260, 0)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        ns.db.settings.pos = {p, rp, x, y}
    end)
    table.insert(UISpecialFrames, "TamaWOWFrame")

    local shell = f:CreateTexture(nil, "BACKGROUND")
    shell:SetTexture(ns.MEDIA .. "device")
    shell:SetTexCoord(0, 1, 0, 0.75)
    shell:SetAllPoints(f)

    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(ns.MEDIA .. "logo")
    logo:SetTexCoord(0, 1, 0, 0.666)
    local pl = Art.PLATE
    local lw = px(pl[3] - pl[1])
    logo:SetSize(lw, lw / 3)
    logo:SetPoint("CENTER", f, "TOPLEFT", px((pl[1] + pl[3]) / 2), -px((pl[2] + pl[4]) / 2))
    Device.logo = logo

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("CENTER", f, "TOPLEFT", px(880), -px(92))
    close:SetScript("OnClick", function() Device.Hide() end)
    Device.close = close

    -- Screen: everything inside is clipped to it.
    local s = Art.SCREEN
    local screen = CreateFrame("Frame", nil, f)
    place(screen, f, s[1], s[2], s[3], s[4])
    screen:SetClipsChildren(true)
    Device.screen = screen

    -- Icon bands, four icons each, evenly spread.
    Device.icons = {}
    local function band(keys, rect)
        local w = rect[3] - rect[1]
        local cy = (rect[2] + rect[4]) / 2
        for i, key in ipairs(keys) do
            local b = iconButton(f, key, 50)
            local cx = rect[1] + w * (i - 0.5) / #keys
            b:SetPoint("CENTER", f, "TOPLEFT", px(cx), -px(cy))
            Device.icons[key] = b
        end
    end
    band(Device.TOP, Art.TOP_BAND)
    band(Device.BOTTOM, Art.BOTTOM_BAND)

    -- A / B / C: cycle, select, cancel, like the toy.
    Device.abc = {}
    local tips = {
        A = {"A: Next", "Moves the selection to the next icon or menu row."},
        B = {"B: Select", "Uses the selected icon or menu row."},
        C = {"C: Back", "Closes menus and clears the selection."},
    }
    for i, letter in ipairs({"A", "B", "C"}) do
        local pos = Art.BUTTONS[i]
        local b = CreateFrame("Button", nil, f)
        local size = px(Art.BUTTON_SIZE)
        b:SetSize(size, size)
        b:SetPoint("CENTER", f, "TOPLEFT", px(pos[1]), -px(pos[2]))
        b.down = b:CreateTexture(nil, "ARTWORK")
        b.down:SetTexture(ns.MEDIA .. "button_pressed")
        b.down:SetSize(px(Art.BUTTON_ART), px(Art.BUTTON_ART))
        b.down:SetPoint("CENTER")
        b.down:Hide()
        b.label = b:CreateFontString(nil, "OVERLAY")
        b.label:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        b.label:SetPoint("TOP", b, "BOTTOM", 0, -1)
        b.label:SetText(letter)
        b.label:SetTextColor(1, 0.9, 0.6, 0.8)
        b:SetScript("OnMouseDown", function(self) self.down:Show() end)
        b:SetScript("OnMouseUp", function(self) self.down:Hide() end)
        b:SetScript("OnClick", function() sound("tap"); ns.Screens.Button(letter) end)
        b:SetScript("OnEnter", function(self) tooltip(self, tips[letter][1], tips[letter][2]) end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        Device.abc[letter] = b
    end

    f:SetScale(ns.db.settings.scale or 1)
    local pos = ns.db.settings.pos
    if pos then f:ClearAllPoints(); f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) end
    f:SetScript("OnShow", function() ns.Fire("DEVICE_SHOWN") end)
    f:SetScript("OnHide", function() ns.Fire("DEVICE_HIDDEN") end)
    f:Hide()
    return f
end

function Device.Show() Device.frame:Show(); sound("open") end
function Device.Hide() Device.frame:Hide() end
function Device.Toggle() if Device.frame:IsShown() then Device.Hide() else Device.Show() end end

-- Selected icon for the A/B buttons (nil = none).
function Device.Select(key)
    Device.sel = key
    for k, b in pairs(Device.icons) do b.ring:SetShown(k == key) end
end
function Device.SelectNext()
    local idx = 0
    for i, k in ipairs(Device.ORDER) do if k == Device.sel then idx = i end end
    idx = idx % #Device.ORDER + 1
    Device.Select(Device.ORDER[idx])
end

function Device.Activate(key)
    Device.Select(key)
    sound("tap")
    ns.Screens.Icon(key)
end

-- Glow pulses: the attention icon while calling, the hovered icon softly.
function Device.Update(dt, calling)
    Device.t = (Device.t or 0) + dt
    for k, b in pairs(Device.icons) do
        local target = 0
        if b.hover then target = 0.45 end
        if k == Device.sel then target = math.max(target, 0.35) end
        if k == "attention" then
            if calling then
                target = 0.55 + 0.45 * math.sin(Device.t * 6)
                b.icon:SetVertexColor(1, 1, 1, 1)
            else
                b.icon:SetVertexColor(0.55, 0.55, 0.6, 0.75)
            end
        end
        b.gl = ns.Approach(b.gl or 0, target, 14, dt)
        b.glow:SetAlpha(b.gl)
        local s = b.size * (1 + (b.hover and 0.08 or 0) + (k == "attention" and calling and 0.06 * math.sin(Device.t * 6) or 0))
        b.cur = ns.Approach(b.cur or b.size, s, 18, dt)
        b.icon:SetSize(b.cur, b.cur)
    end
end
