-- Pocket Murloc: the handheld device window: shell, logo, icon bands, screen and
-- the status window below them. The screen contents live in Screens.lua.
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
    local f = CreateFrame("Frame", "PocketMurlocFrame", UIParent)
    Device.frame = f
    f:SetSize(Device.W, Device.H)
    f:SetPoint("CENTER", UIParent, "CENTER", 260, 0)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    -- Drop a fish or food item from your bags on the device to feed it.
    f:SetScript("OnReceiveDrag", function() ns.Bags.FromCursor() end)
    f:SetScript("OnMouseUp", function() if GetCursorInfo and GetCursorInfo() then ns.Bags.FromCursor() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, rp, x, y = self:GetPoint()
        ns.db.settings.pos = {p, rp, x, y}
    end)
    table.insert(UISpecialFrames, "PocketMurlocFrame")
    -- Escape goes back one step (menu, game); with nothing open the key
    -- passes on and UISpecialFrames closes the device as usual. Keyboard
    -- propagation can't be changed in combat, so there Escape just closes.
    f:EnableKeyboard(true)
    if f.SetPropagateKeyboardInput then f:SetPropagateKeyboardInput(true) end
    f:SetScript("OnKeyDown", function(self, key)
        if not self.SetPropagateKeyboardInput or (InCombatLockdown and InCombatLockdown()) then return end
        local used = key == "ESCAPE" and ns.Screens.Escape()
        self:SetPropagateKeyboardInput(not used)
    end)
    -- Never leave keys swallowed: back to pass-through as soon as the key is
    -- up, and right before combat locks the setting.
    f:SetScript("OnKeyUp", function(self)
        if self.SetPropagateKeyboardInput and not (InCombatLockdown and InCombatLockdown()) then
            self:SetPropagateKeyboardInput(true)
        end
    end)
    f:RegisterEvent("PLAYER_REGEN_DISABLED")
    f:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" and self.SetPropagateKeyboardInput then
            pcall(self.SetPropagateKeyboardInput, self, true)
        end
    end)

    local shell = f:CreateTexture(nil, "BACKGROUND")
    shell:SetTexture(ns.MEDIA .. ns.Art.DeviceFile(ns.db and ns.db.settings.skin))
    shell:SetTexCoord(0, 1, 0, 0.75)
    shell:SetAllPoints(f)

    Device.shell = shell

    -- The Pocket Murloc name is painted onto the plate by tools/art.py (bent to its arch).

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

    -- Status window, painted where the toy has its buttons: hunger and
    -- happy hearts, age, weight, discipline and what the murloc is up to.
    local st = CreateFrame("Frame", nil, f)
    local r = Art.STATUS
    st:SetSize(px(r[3] - r[1] - 24), px(r[4] - r[2] - 20))
    st:SetPoint("CENTER", f, "TOPLEFT", px((r[1] + r[3]) / 2), -px((r[2] + r[4]) / 2))
    st:EnableMouse(true)
    st:SetScript("OnMouseUp", function() ns.Screens.Icon("status") end)
    st:SetScript("OnEnter", function(self) tooltip(self, "Status", "Click for the full status book.") end)
    st:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local function label(size, r_, g, b_)
        local fs = st:CreateFontString(nil, "OVERLAY")
        fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
        fs:SetTextColor(r_, g, b_)
        fs:SetShadowOffset(1, -1)
        return fs
    end
    st.rows = {}
    for row, key in ipairs({"feed", "play"}) do
        local icon = st:CreateTexture(nil, "ARTWORK")
        Art.Icon(icon, key)
        icon:SetSize(16, 16)
        local x = row == 1 and 8 or 100
        icon:SetPoint("TOPLEFT", st, "TOPLEFT", x, -2)
        local hearts = {}
        for i = 1, 4 do
            local h = st:CreateTexture(nil, "ARTWORK")
            h:SetSize(13, 13)
            h:SetPoint("LEFT", icon, "RIGHT", 2 + (i - 1) * 14, 0)
            hearts[i] = h
        end
        st.rows[row] = {icon = icon, hearts = hearts}
    end
    st.line = label(10, 0.85, 0.92, 1)
    st.line:SetPoint("TOP", st, "TOP", 0, -22)
    st.mood = label(11, 1, 0.84, 0.35)
    st.mood:SetPoint("TOP", st, "TOP", 0, -21)
    st.mood:SetWidth(px(r[3] - r[1] - 40))
    st.mood:SetWordWrap(false)
    Device.status = st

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
local MOOD = {sick = "Feeling sick...", hungry = "Hungry! Feed me.", unhappy = "Bored. Play with me!",
              lights = "Sleepy. Lights off, please.", fake = "Calling for attention..."}

function Device.UpdateStatus()
    local st, p = Device.status, ns.db and ns.db.pet
    if not st or not p then return end
    local Sim = ns.Sim
    local alive = p.stage ~= "egg" and p.stage ~= "dead"
    for row, data in ipairs(st.rows) do
        local v = row == 1 and p.hunger or p.happy
        data.icon:SetShown(alive)
        for i, h in ipairs(data.hearts) do
            -- empty hearts as dim full hearts: the outline-only picture
            -- vanishes on the dark glass
            Art.Icon(h, "heart")
            if v >= i - 0.5 then h:SetVertexColor(1, 1, 1, 1) else h:SetVertexColor(0.32, 0.38, 0.5, 0.9) end
            h:SetShown(alive)
        end
    end
    if p.stage == "egg" then
        st.line:SetText("Generation " .. (p.gen or 1))
        st.mood:SetText(p.picking and "Pick an egg to look after" or ("An egg! Hatching in " .. ns.FormatTime(p.eggT or 0)))
    elseif p.stage == "dead" then
        st.line:SetText((p.name or "Your murloc") .. ", " .. ns.FormatAge(p.age))
        st.mood:SetText("Resting in the sea")
    else
        st.line:SetText(string.format("%s  |cff7f8fa6\194\183|r  %d oz  |cff7f8fa6\194\183|r  Discipline %d%%",
            ns.FormatAge(p.age), math.floor((p.weight or 0) + 0.5), p.discipline or 0))
        local need = Sim.Calling(p)[1]
        local mood
        if need then mood = MOOD[need]
        elseif ns.Adventure.InInstance() then mood = "Waiting for you outside"
        elseif p.asleep then mood = "Sleeping... zzz"
        elseif p.wish then mood = "Has a wish! See the bubble"
        elseif p.hunger >= 3 and p.happy >= 3 then mood = "Happy as a clam"
        else mood = "Doing fine" end
        st.mood:SetText(mood)
        if need then st.mood:SetTextColor(1, 0.55, 0.45) else st.mood:SetTextColor(1, 0.84, 0.35) end
    end
    -- One line under the hearts: the mood, taking turns every 5 seconds with
    -- the numbers (a need always stays on screen).
    local need = alive and ns.Sim.Calling(p)[1]
    local numbers = not need and ((Device.t or 0) % 10) >= 5
    st.line:SetShown(numbers)
    st.mood:SetShown(not numbers)
end

function Device.Update(dt, calling)
    Device.t = (Device.t or 0) + dt
    Device.st = (Device.st or 0) - dt
    if Device.st <= 0 then Device.st = 0.25; Device.UpdateStatus() end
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

-- Device skins: the same shell layout in other colours (Shop, Settings).
function Device.SetSkin(key)
    ns.db.settings.skin = key
    if Device.shell then Device.shell:SetTexture(ns.MEDIA .. ns.Art.DeviceFile(key)) end
end
