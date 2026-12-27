-- Pocket Murloc: what happens on the screen: the pet's little world, the menus
-- (overlay) and every care action with its animation.
local ADDON, ns = ...
local Screens = {}
ns.Screens = Screens
local Sim, Art, Anim, Device = ns.Sim, ns.Art, ns.Anim, ns.Device
local Fire = ns.Fire
local rand = math.random

local S = {}          -- widgets
Screens.S = S
local W, H           -- screen size
local GROUND = 18    -- pet feet above the screen bottom
local PET_SIZE = 132

local function pet() return ns.db.pet end
local function sound(n) ns.Sound(n) end

local function text(parent, size, layer, r, g, b)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    fs:SetTextColor(r or 1, g or 1, b or 1, 1)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.8)
    return fs
end
Screens.Text = text

local function nameOf(p) return p.name or "Your murloc" end

---------------------------------------------------------------- toast
local function toast(msg, secs, force)
    local p = ns.db and ns.db.pet
    if p and p.picking and not force then
        S.toastLater = S.toastLater or {}
        if #S.toastLater < 3 then S.toastLater[#S.toastLater + 1] = {msg, secs} end
        return
    end
    local t = S.toast
    t.text:SetWidth(0)
    t.text:SetText(msg)
    local full = t.text:GetStringWidth()
    if full + 26 <= W - 16 then
        t:SetSize(full + 26, 22)
    else
        t.text:SetWidth(W - 40)
        t:SetSize(W - 16, 48)
    end
    t.left = secs or 2.6
    t.a = t.a or 0
end
Screens.Toast = toast

local function updateToast(dt)
    local t = S.toast
    if S.toastLater and (t.left or 0) <= 0 and not (ns.db.pet and ns.db.pet.picking) then
        local nxt = table.remove(S.toastLater, 1)
        if nxt then toast(nxt[1], nxt[2]) end
        if #S.toastLater == 0 then S.toastLater = nil end
    end
    local target = (t.left or 0) > 0 and 1 or 0
    if t.left then t.left = t.left - dt end
    t.a = ns.Approach(t.a or 0, target, 10, dt)
    t:SetAlpha(t.a)
    t:SetShown(t.a > 0.02)
end

---------------------------------------------------------------- overlay
-- One panel over the screen for menus, cards, status pages and naming.
local ROWS, ROW_H = 5, 36

local function pill(parent, w)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or 100, 26)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture(ns.MEDIA .. "pill")
    b.bg:SetAllPoints(b)
    b.label = text(b, 12, "OVERLAY", 1, 0.92, 0.7)
    b.label:SetPoint("CENTER", 0, 1)
    b:SetScript("OnEnter", function(self) self.bg:SetVertexColor(1.25, 1.2, 1) end)
    b:SetScript("OnLeave", function(self) self.bg:SetVertexColor(1, 1, 1) end)
    b:SetScript("OnMouseDown", function(self) self.label:SetPoint("CENTER", 1, 0) end)
    b:SetScript("OnMouseUp", function(self) self.label:SetPoint("CENTER", 0, 1) end)
    return b
end
Screens.Pill = pill

local function buildOverlay(screen)
    local ov = CreateFrame("Frame", nil, screen)
    ov:SetAllPoints(screen)
    ov:SetFrameLevel(screen:GetFrameLevel() + 20)
    ov:EnableMouse(true)
    ov:EnableMouseWheel(true)
    local dim = ov:CreateTexture(nil, "BACKGROUND")
    dim:SetColorTexture(0.02, 0.04, 0.08, 0.55)
    dim:SetAllPoints(ov)
    local panel = ov:CreateTexture(nil, "BORDER")
    panel:SetTexture(ns.MEDIA .. "panel")
    panel:SetPoint("TOPLEFT", 5, -5)
    panel:SetPoint("BOTTOMRIGHT", -5, 5)
    ov.title = text(ov, 14, "OVERLAY", 1, 0.84, 0.35)
    ov.title:SetPoint("TOP", ov, "TOP", 0, -13)

    ov.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, ov)
        r:SetSize(W - 28, ROW_H - 2)
        r:SetPoint("TOP", ov, "TOP", 0, -34 - (i - 1) * ROW_H)
        r.hl = r:CreateTexture(nil, "BACKGROUND")
        r.hl:SetColorTexture(1, 0.8, 0.3, 0.16)
        r.hl:SetAllPoints(r)
        r.hl:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(30, 30)
        r.icon:SetPoint("LEFT", 4, 0)
        r.label = text(r, 12, "OVERLAY")
        r.label:SetPoint("TOPLEFT", r, "TOPLEFT", 40, -3)
        r.label:SetJustifyH("LEFT")
        r.sub = text(r, 10, "OVERLAY", 0.75, 0.85, 0.9)
        r.sub:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 40, 3)
        r.sub:SetJustifyH("LEFT")
        r.right = text(r, 12, "OVERLAY", 1, 0.86, 0.45)
        r.right:SetPoint("RIGHT", r, "RIGHT", -6, 0)
        r.right:SetJustifyH("RIGHT")
        r:SetScript("OnEnter", function(self) self.hover = true; Screens.PaintRows() end)
        r:SetScript("OnLeave", function(self) self.hover = false; Screens.PaintRows() end)
        r:SetScript("OnClick", function(self) Screens.PickRow(self.index) end)
        ov.rows[i] = r
    end
    ov.more = text(ov, 10, "OVERLAY", 0.8, 0.8, 0.8)
    ov.more:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", -18, 16)
    ov:SetScript("OnMouseWheel", function(_, d) Screens.Scroll(-d) end)

    ov.icon = ov:CreateTexture(nil, "ARTWORK")
    ov.icon:SetSize(64, 64)
    ov.body = text(ov, 12, "OVERLAY", 0.95, 0.95, 0.95)
    ov.body:SetWidth(W - 44)
    ov.body:SetWordWrap(true)
    ov.body:SetJustifyH("CENTER")

    ov.btns = {}
    for i = 1, 3 do
        local b = pill(ov, 96)
        b:SetScript("OnClick", function(self) sound("tap"); if self.fn then self.fn() end end)
        ov.btns[i] = b
    end

    -- Page header for the status book: < Title >
    local pager = CreateFrame("Frame", nil, ov)
    pager:SetSize(W - 28, 24)
    pager:SetPoint("TOP", ov, "TOP", 0, -8)
    pager.label = text(pager, 14, "OVERLAY", 1, 0.84, 0.35)
    pager.label:SetPoint("CENTER")
    pager.count = text(pager, 10, "OVERLAY", 0.7, 0.75, 0.8)
    pager.count:SetPoint("RIGHT", pager, "RIGHT", -34, 0)
    for i, dir in ipairs({-1, 1}) do
        local b = CreateFrame("Button", nil, pager)
        b:SetSize(26, 22)
        b:SetPoint(dir < 0 and "LEFT" or "RIGHT", pager, dir < 0 and "LEFT" or "RIGHT", 0, 0)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        Art.Fx(b.tex, dir < 0 and "left" or "right")
        b.tex:SetAllPoints(b)
        b:SetScript("OnClick", function() sound("tap"); Screens.Status(((S.ov.page or 1) - 1 + dir) % #Screens.PAGES + 1) end)
        b:SetScript("OnEnter", function(self) self.tex:SetVertexColor(1.3, 1.2, 1) end)
        b:SetScript("OnLeave", function(self) self.tex:SetVertexColor(1, 1, 1) end)
        pager[i] = b
    end
    pager:Hide()
    ov.pager = pager

    -- Care page widgets
    ov.care = {}
    local labels = {"Hunger", "Happy", "Discipline", "Weight"}
    for i, l in ipairs(labels) do
        local fs = text(ov, 13, "OVERLAY", 0.9, 0.95, 1)
        fs:SetPoint("TOPLEFT", ov, "TOPLEFT", 24, -48 - (i - 1) * 42)
        fs:SetText(l)
        ov.care[i] = fs
    end
    ov.hearts = {}
    for row = 1, 2 do
        ov.hearts[row] = {}
        for i = 1, 4 do
            local h = ov:CreateTexture(nil, "ARTWORK")
            h:SetSize(30, 30)
            h:SetPoint("TOPLEFT", ov, "TOPLEFT", 130 + (i - 1) * 40, -40 - (row - 1) * 42)
            ov.hearts[row][i] = h
        end
    end
    ov.disc = {}
    for i = 1, 4 do
        local seg = ov:CreateTexture(nil, "ARTWORK")
        seg:SetSize(34, 14)
        seg:SetPoint("TOPLEFT", ov, "TOPLEFT", 130 + (i - 1) * 40, -134)
        ov.disc[i] = seg
    end
    ov.weight = text(ov, 13, "OVERLAY", 1, 0.86, 0.45)
    ov.weight:SetPoint("TOPLEFT", ov, "TOPLEFT", 132, -174)
    ov.weight:SetJustifyH("LEFT")

    -- Info page: two columns of text
    ov.info = {}
    for i = 1, 11 do
        local l = text(ov, 11, "OVERLAY", 0.75, 0.85, 0.95)
        l:SetPoint("TOPLEFT", ov, "TOPLEFT", 22, -37 - (i - 1) * 16)
        l:SetJustifyH("LEFT")
        local v = text(ov, 11, "OVERLAY", 1, 1, 1)
        v:SetPoint("TOPRIGHT", ov, "TOPRIGHT", -22, -37 - (i - 1) * 16)
        v:SetPoint("LEFT", l, "RIGHT", 8, 0)
        v:SetWordWrap(false)
        v:SetJustifyH("RIGHT")
        ov.info[i] = {l, v}
    end

    -- Naming
    ov.edit = CreateFrame("EditBox", nil, ov, "InputBoxTemplate")
    ov.edit:SetSize(170, 24)
    ov.edit:SetAutoFocus(false)
    ov.edit:SetMaxLetters(16)
    ov.edit:SetScript("OnEnterPressed", function() Screens.ConfirmName() end)
    ov.edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    ov:Hide()
    return ov
end

local function resetOverlay()
    local ov = S.ov
    ov.mode, ov.list, ov.cursor, ov.offset, ov.onBack = nil, nil, nil, 0, nil
    ov.page, ov.settings = nil, nil
    ov.title:SetText("")
    ov.title:Show()
    for _, r in ipairs(ov.rows) do r:Hide() end
    for _, b in ipairs(ov.btns) do b:Hide(); b.fn = nil end
    ov.pager:Hide()
    for _, fs in ipairs(ov.care) do fs:Hide() end
    for _, row in ipairs(ov.hearts) do for _, h in ipairs(row) do h:Hide() end end
    for _, s in ipairs(ov.disc) do s:Hide() end
    ov.weight:Hide()
    for _, pair in ipairs(ov.info) do pair[1]:Hide(); pair[2]:Hide() end
    ov.icon:Hide(); ov.body:Hide(); ov.more:Hide()
    if ov.tree then ov.tree:Hide() end
    for _, f in pairs(ov.custom or {}) do f:Hide() end
    ov.edit:Hide(); ov.edit:ClearFocus()
end

-- Closes the menu without going back to where it came from (games starting).
function Screens.HideOverlay()
    if not S.ov:IsShown() then return end
    resetOverlay()
    S.ov:Hide()
end

function Screens.CloseOverlay()
    if not S.ov:IsShown() then return end
    local back = S.ov.onBack
    resetOverlay()
    S.ov:Hide()
    if back then back() end
end

local function openOverlay()
    S.toast.left, S.toast.a = 0, 0
    S.toast:Hide()
    resetOverlay()
    -- a gentle fade when a menu opens (not when paging inside the book)
    if not S.ov:IsShown() then S.ov.fade = 0; S.ov:SetAlpha(0) end
    S.ov:Show()
    return S.ov
end

-- rows: {label, sub, right, icon = function(tex), disabled, pick}
function Screens.List(title, rows, onBack)
    local ov = openOverlay()
    ov.mode, ov.list, ov.cursor, ov.offset, ov.onBack = "list", rows, nil, 0, onBack
    ov.title:SetText(title)
    Screens.PaintRows()
    return ov
end

-- Bigger text option: menu rows, card text and the info page grow a size.
function Screens.ApplyTextSize()
    local ov = S.ov
    if not ov then return end
    local d = ns.db.settings.bigText and 1 or 0
    local function set(fs, size) fs:SetFont(STANDARD_TEXT_FONT, size + d, "OUTLINE") end
    for _, r in ipairs(ov.rows) do set(r.label, 12); set(r.sub, 10); set(r.right, 12) end
    set(ov.body, 12)
    for _, pair in ipairs(ov.info) do set(pair[1], 11); set(pair[2], 11) end
end

function Screens.PaintRows()
    local ov = S.ov
    if ov.mode ~= "list" then return end
    local rows = ov.list
    for i = 1, ROWS do
        local r = ov.rows[i]
        local idx = i + ov.offset
        local d = rows[idx]
        if d then
            r.index = idx
            r.label:SetText(d.label or "")
            r.sub:SetText(d.sub or "")
            r.right:SetText(d.right or "")
            -- keep the small line clear of the right-hand label (cut with "...")
            local room = r:GetWidth() - 46 - ((d.right and d.right ~= "") and (r.right:GetStringWidth() + 10) or 0)
            r.sub:SetWidth(math.max(40, room))
            r.sub:SetWordWrap(false)
            r.icon:SetVertexColor(1, 1, 1, 1)
            if d.icon then d.icon(r.icon); r.icon:Show() else r.icon:Hide() end
            local dim = d.disabled and 0.45 or 1
            r.label:SetAlpha(dim); r.sub:SetAlpha(dim); r.icon:SetAlpha(dim); r.right:SetAlpha(dim)
            r.hl:SetShown(r.hover or ov.cursor == idx)
            r:Show()
        else
            r:Hide()
        end
    end
    local hidden = #rows - ROWS
    ov.more:SetShown(hidden > 0)
    if hidden > 0 then
        ov.more:SetText(string.format("%d-%d of %d  (scroll)", ov.offset + 1, math.min(#rows, ov.offset + ROWS), #rows))
    end
end

function Screens.Scroll(d)
    local ov = S.ov
    if ov.mode ~= "list" then return end
    ov.offset = ns.Clamp(ov.offset + d, 0, math.max(0, #ov.list - ROWS))
    Screens.PaintRows()
end

function Screens.PickRow(idx)
    local d = S.ov.list and S.ov.list[idx]
    if not d then return end
    if d.disabled then sound("nope"); if d.why then toast(d.why) end return end
    sound("tap")
    d.pick()
end

-- A card: title, optional icon, body text, up to three buttons {label, fn}.
function Screens.Card(title, body, buttons, icon, onBack)
    local ov = openOverlay()
    ov.mode, ov.onBack = "card", onBack
    ov.title:SetText(title)
    ov.icon:SetSize(64, 64)
    local top = -36
    if icon then
        icon(ov.icon)
        ov.icon:ClearAllPoints()
        ov.icon:SetPoint("TOP", ov, "TOP", 0, top)
        ov.icon:Show()
        top = top - ov.icon:GetHeight() - 2
    end
    ov.body:ClearAllPoints()
    ov.body:SetPoint("TOP", ov, "TOP", 0, top - 4)
    ov.body:SetText(body or "")
    ov.body:Show()
    buttons = buttons or {{"OK", function() Screens.CloseOverlay() end}}
    local n = #buttons
    for i, b in ipairs(buttons) do
        local btn = ov.btns[i]
        btn.label:SetText(b[1])
        btn.fn = b[2]
        btn:SetWidth(n == 3 and 88 or 104)
        btn:ClearAllPoints()
        btn:SetPoint("BOTTOM", ov, "BOTTOM", (i - (n + 1) / 2) * (n == 3 and 94 or 112), 14)
        btn:Show()
    end
    ov.cursor = 1
    return ov
end

---------------------------------------------------------------- the world
local function hudText()
    local p = pet()
    if p.stage == "egg" then return "Generation " .. p.gen end
    local t = nameOf(p) .. "  |cffbbccdd" .. Sim.Title(p) .. "|r"
    if p.elder then t = t .. " |cffaaaaaa(elder)|r" end
    return t
end

local function buildWorld(screen)
    S.bg = screen:CreateTexture(nil, "BACKGROUND")
    S.bg:SetAllPoints(screen)
    S.night = screen:CreateTexture(nil, "BORDER")
    S.night:SetColorTexture(0.03, 0.05, 0.16, 1)
    S.night:SetAllPoints(screen)
    S.night:SetAlpha(0)
    S.nightA = 0
    -- evening by your own clock and dark zones (World.lua)
    S.dusk = screen:CreateTexture(nil, "BORDER", nil, 1)
    S.dusk:SetColorTexture(0.05, 0.08, 0.22, 1)
    S.dusk:SetAllPoints(screen)
    S.dusk:SetAlpha(0)

    -- Props: egg, grave, food, potion, ghost
    S.egg = screen:CreateTexture(nil, "ARTWORK", nil, 1)
    S.eggSkin = screen:CreateTexture(nil, "ARTWORK", nil, 2)
    S.eggSkin:SetAllPoints(S.egg)
    S.eggSkin:Hide()
    S.grave = screen:CreateTexture(nil, "ARTWORK")
    Art.Item(S.grave, "grave")
    S.grave:Hide()
    S.food = screen:CreateTexture(nil, "OVERLAY")
    S.food:Hide()
    S.ghost = screen:CreateTexture(nil, "OVERLAY")
    Art.Item(S.ghost, "ghost")
    S.ghost:Hide()

    -- Poops are buttons: click one to scoop it.
    S.poops = {}
    for i = 1, 4 do
        local b = CreateFrame("Button", nil, screen)
        b:SetSize(30, 30)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        Art.Icon(b.tex, "poop")
        b.tex:SetAllPoints(b)
        b:SetScript("OnClick", function(self) Screens.ScoopOne(self.index) end)
        b:SetScript("OnEnter", function(self) Device.Tooltip(self, "Poop", "Click to scoop it, or use Clean for all of them.") end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:Hide()
        S.poops[i] = b
    end

    S.visitor = Anim.Actor(screen, PET_SIZE * 0.8)
    S.visitor.ground = GROUND + 34
    S.visitor:SetShown(false)
    S.flag = screen:CreateTexture(nil, "ARTWORK")
    Art.Icon(S.flag, "race")
    S.flag:SetSize(40, 40)
    S.flag:Hide()
    S.actor = Anim.Actor(screen, PET_SIZE)
    S.actor.ground = GROUND
    -- Click the pet to give it a pat.
    S.patBtn = CreateFrame("Button", nil, screen)
    S.patBtn:SetSize(PET_SIZE * 0.55, PET_SIZE * 0.6)
    S.patBtn:SetScript("OnClick", function()
        if GetCursorInfo and GetCursorInfo() then ns.Bags.FromCursor() return end
        Screens.Pat()
    end)
    S.patBtn:SetScript("OnReceiveDrag", function() ns.Bags.FromCursor() end)
    S.patBtn:SetScript("OnEnter", function(self)
        local p = pet()
        if p.stage == "egg" then Device.Tooltip(self, "Egg", "Click to keep it warm. It hatches sooner.")
        elseif Sim.Awake(p) then Device.Tooltip(self, nameOf(p), "Click to give it a pat.") end
    end)
    S.patBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    S.fx = Anim.Particles(screen, 90)
    S.tw = Anim.Tweens()

    -- Speech bubble above the head: what it needs.
    local bub = CreateFrame("Frame", nil, screen)
    bub:SetSize(44, 40)
    bub:SetFrameLevel(screen:GetFrameLevel() + 5)
    bub.bg = bub:CreateTexture(nil, "ARTWORK")
    bub.bg:SetTexture(ns.MEDIA .. "bubble")
    bub.bg:SetAllPoints(bub)
    bub.icon = bub:CreateTexture(nil, "OVERLAY")
    bub.icon:SetSize(26, 26)
    bub.icon:SetPoint("CENTER", 0, 3)
    bub:Hide()
    S.bubble = bub

    -- Wave for cleaning
    S.wave = CreateFrame("Frame", nil, screen)
    S.wave:SetFrameLevel(screen:GetFrameLevel() + 8)
    S.wave:SetSize(W * 0.9, H * 0.62)
    S.wave.tex = S.wave:CreateTexture(nil, "OVERLAY")
    S.wave.tex:SetTexture(ns.MEDIA .. "wave")
    S.wave.tex:SetAllPoints(S.wave)
    S.wave:Hide()

    -- Flash for hatching and growing up
    S.flash = screen:CreateTexture(nil, "OVERLAY", nil, 7)
    S.flash:SetColorTexture(1, 1, 0.92, 1)
    S.flash:SetAllPoints(screen)
    S.flash:SetAlpha(0)

    -- HUD
    local hud = CreateFrame("Frame", nil, screen)
    hud:SetAllPoints(screen)
    hud:SetFrameLevel(screen:GetFrameLevel() + 10)
    S.hud = hud
    local plaque = hud:CreateTexture(nil, "BACKGROUND")
    plaque:SetColorTexture(0, 0, 0, 0.35)
    plaque:SetPoint("TOPLEFT", 0, 0)
    plaque:SetPoint("TOPRIGHT", 0, 0)
    plaque:SetHeight(20)
    S.name = text(hud, 12, "OVERLAY")
    S.name:SetPoint("TOPLEFT", 7, -4)
    S.name:SetJustifyH("LEFT")
    S.shellIcon = hud:CreateTexture(nil, "ARTWORK")
    Art.Icon(S.shellIcon, "shell")
    S.shellIcon:SetSize(18, 18)
    S.shellIcon:SetPoint("TOPRIGHT", -26, -1)
    -- Settings gear in the corner of the name strip.
    local gear = CreateFrame("Button", nil, hud)
    gear:SetSize(18, 18)
    gear:SetPoint("TOPRIGHT", -4, -1)
    gear.tex = gear:CreateTexture(nil, "ARTWORK")
    Art.Icon(gear.tex, "settings")
    gear.tex:SetAllPoints(gear)
    gear:SetScript("OnClick", function() sound("tap"); Screens.OpenSettings() end)
    gear:SetScript("OnEnter", function(self) self.tex:SetVertexColor(1.3, 1.2, 1); Device.Tooltip(self, "Settings", "Pace while away, sounds, alerts and more.") end)
    gear:SetScript("OnLeave", function(self) self.tex:SetVertexColor(1, 1, 1); GameTooltip:Hide() end)
    S.gear = gear
    S.shells = text(hud, 12, "OVERLAY", 1, 0.86, 0.5)
    S.shells:SetPoint("RIGHT", S.shellIcon, "LEFT", -2, 0)
    S.shells:SetJustifyH("RIGHT")

    local t = CreateFrame("Frame", nil, hud)
    t:SetSize(200, 22)
    t:SetPoint("TOP", hud, "TOP", 0, -24)
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetTexture(ns.MEDIA .. "pill")
    t.bg:SetAllPoints(t)
    t.text = text(t, 12, "OVERLAY")
    t.text:SetPoint("CENTER", 0, 1)
    t.text:SetWordWrap(true)
    t:Hide()
    S.toast = t
end

local function layoutPoops()
    local p = pet()
    for i, b in ipairs(S.poops) do
        local d = p.poops[i]
        if d and not b.washing then
            b.index = i
            b:ClearAllPoints()
            b:SetPoint("BOTTOM", S.screen, "BOTTOMLEFT", d.x * W, GROUND - 4)
            b:Show()
        elseif not d then
            b:Hide()
        end
    end
end

local bubbleIcon = {
    hungry = function(t) Art.Icon(t, "feed") end,
    unhappy = function(t) Art.Icon(t, "heartEmpty") end,
    sick = function(t) Art.Icon(t, "sick") end,
    lights = function(t) Art.Icon(t, "lights") end,
    fake = function(t) Art.Icon(t, "attention") end,
}

---------------------------------------------------------------- behaviour
local brain = {wander = 2, look = 4, zzz = 0, stink = 0, sickfx = 0, wobble = 3}

local function basePose(p)
    if p.asleep then return "sleep", "sleep" end
    if p.sick > 0 then return "sick", "sad" end
    if p.refused then return "angry", "idle" end
    if p.hunger < 1 or p.happy < 1 then return "sad", "sad" end
    return "idle", "idle"
end

-- Plays a little scene; the idle brain waits until it ends.
local function busyFor(secs)
    S.busyUntil = math.max(S.busyUntil or 0, (S.clock or 0) + secs)
end
local function busy() return (S.busyUntil or 0) > (S.clock or 0) end
Screens.Busy = busy
Screens.BusyFor = function(s) busyFor(s) end

-- Draws an egg of a colour at a hatching step (1 whole ... 4 hatching) into
-- tex, with skin for colours that have no painted egg of their own.
function Screens.DrawEgg(tex, skin, variant, step)
    local v = Sim.VARIANTS[variant or "reef"] or Sim.VARIANTS.reef
    if Art.Egg(tex, v.egg, step) then
        tex:SetVertexColor(1, 1, 1, 1)
        skin:Hide()
        return
    end
    local item = step <= 2 and "egg" or step == 3 and "egg2" or "egg3"
    Art.Item(tex, item)
    if v.tint then
        Art.EggSkin(skin, item)
        skin:SetVertexColor(v.tint[1], v.tint[2], v.tint[3], 1)
        skin:Show()
    else
        skin:Hide()
    end
end

local function updateEgg(p, dt)
    local a = S.actor
    a:SetShown(false)
    S.grave:Hide()
    if p.picking then
        S.egg:Hide(); S.eggSkin:Hide()
        Screens.UpdatePicker(p, dt)
        return
    end
    if S.picker then S.picker:Hide() end
    S.egg:Show()
    local left = math.max(0, p.eggT) / Sim.EGG_TIME
    Screens.DrawEgg(S.egg, S.eggSkin, p.variant, left > 0.55 and (brain.wobT and 2 or 1) or left > 0.2 and 3 or 4)
    -- Wobble bursts get more frequent as hatching nears.
    brain.wobble = brain.wobble - dt
    if brain.wobble <= 0 then
        brain.wobble = 0.8 + left * 3.5 + rand()
        brain.wobT = 0
    end
    local x, sx, sy = 0, 1, 1
    if brain.wobT then
        brain.wobT = brain.wobT + dt
        local k = brain.wobT / 0.7
        if k >= 1 then brain.wobT = nil
        else
            local s = math.sin(k * math.pi * 6) * (1 - k)
            x = s * 5
            sx, sy = 1 + math.abs(s) * 0.05, 1 - math.abs(s) * 0.05
        end
    end
    local size = 96 * (1 + math.sin((S.clock or 0) * 2) * 0.012)
    S.egg:ClearAllPoints()
    S.egg:SetSize(size * sx, size * sy)
    S.egg:SetPoint("BOTTOM", S.screen, "BOTTOMLEFT", W / 2 + x, GROUND - size * 0.12)
    S.patBtn:ClearAllPoints()
    S.patBtn:SetPoint("BOTTOM", S.screen, "BOTTOMLEFT", W / 2, GROUND)
end

-- Egg picker: at the start (and for a new egg without a partner) a row of
-- coloured eggs to choose from.
function Screens.PickList(p)
    local list, seen = {}, {}
    for _, k in ipairs(p.pickFrom or Sim.STARTERS) do list[#list + 1] = k; seen[k] = true end
    p.pickBasket = {}
    for _, k in ipairs(ns.db.eggs or {}) do
        if not seen[k] and #list < 8 then list[#list + 1] = k; seen[k] = true; p.pickBasket[k] = true end
    end
    return list
end

function Screens.UpdatePicker(p, dt)
    local list = Screens.PickList(p)
    if not S.picker then
        local f = CreateFrame("Frame", nil, S.screen)
        f:SetAllPoints(S.screen)
        f:SetFrameLevel(S.screen:GetFrameLevel() + 6)
        f.title = f:CreateFontString(nil, "OVERLAY")
        f.title:SetFont(STANDARD_TEXT_FONT, 15, "OUTLINE")
        f.title:SetTextColor(1, 0.86, 0.4)
        f.title:SetPoint("TOP", f, "TOP", 0, -30)
        f.title:SetText("Choose your egg!")
        f.sub = f:CreateFontString(nil, "OVERLAY")
        f.sub:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        f.sub:SetPoint("TOP", f.title, "BOTTOM", 0, -4)
        f.sub:SetText("Each colour hatches a murloc of that colour.")
        f.eggs = {}
        for i = 1, 8 do
            local b = CreateFrame("Button", nil, f)
            b:SetSize(52, 64)
            b.glow = b:CreateTexture(nil, "BACKGROUND")
            Art.Fx(b.glow, "glow")
            b.glow:SetSize(84, 84)
            b.glow:SetPoint("CENTER", b, "CENTER", 0, -2)
            b.glow:SetBlendMode("ADD")
            b.glow:SetAlpha(0)
            b.tex = b:CreateTexture(nil, "ARTWORK", nil, 1)
            b.tex:SetSize(64, 64)
            b.tex:SetPoint("BOTTOM", b, "BOTTOM", 0, 0)
            b.skin = b:CreateTexture(nil, "ARTWORK", nil, 2)
            b.skin:SetAllPoints(b.tex)
            b.label = b:CreateFontString(nil, "OVERLAY")
            b.label:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
            b.label:SetPoint("TOP", b, "BOTTOM", 0, -2)
            b:SetScript("OnEnter", function(self) self.hover = true end)
            b:SetScript("OnLeave", function(self) self.hover = false end)
            b:SetScript("OnClick", function(self) Screens.ChooseEgg(self.key) end)
            f.eggs[i] = b
        end
        S.picker = f
    end
    local f = S.picker
    f:Show()
    f.t = (f.t or 0) + dt
    -- a toast at the top would cover the title: let it fade out meanwhile
    local ta = S.toast:IsShown() and (S.toast.a or 0) or 0
    f.title:SetAlpha(1 - ta); f.sub:SetAlpha(1 - ta)
    local n = #list
    for i, b in ipairs(f.eggs) do
        local key = list[i]
        b:SetShown(key ~= nil)
        if key then
            if b.key ~= key then
                b.key = key
                Screens.DrawEgg(b.tex, b.skin, key, 1)
                b.label:SetText(Sim.VARIANTS[key].name)
            end
            -- one row of up to five; more eggs (from the basket) go in two rows
            local rows = n > 5 and 2 or 1
            local perRow = math.ceil(n / rows)
            local row = math.ceil(i / perRow)
            local col, inRow = i - (row - 1) * perRow, (row == rows) and (n - (rows - 1) * perRow) or perRow
            local x = W * (col - 0.5) / inRow
            local size = rows == 2 and 46 or 64
            b.tex:SetSize(size, size)
            b:SetSize(size * 0.8, size)
            local y = rows == 2 and (row == 1 and GROUND + 88 or GROUND + 16) or GROUND + 26
            local bob = math.sin(f.t * 2.2 + i) * 2 + (b.hover and 4 or 0)
            b:ClearAllPoints()
            b:SetPoint("BOTTOM", S.screen, "BOTTOMLEFT", x, y + bob)
            if p.pickBasket[key] then b.label:SetTextColor(1, 0.82, 0.35) else b.label:SetTextColor(1, 1, 1) end
            b.gl = ns.Approach(b.gl or 0, b.hover and 0.8 or 0.15, 10, dt)
            b.glow:SetAlpha(b.gl)
            local c = Sim.VARIANTS[key].tint or {0.5, 1, 0.7}
            b.glow:SetVertexColor(c[1], c[2], c[3])
        end
    end
end

function Screens.ChooseEgg(key)
    local p = pet()
    if p.stage ~= "egg" or not p.picking or not Sim.VARIANTS[key] then return end
    if p.pickBasket and p.pickBasket[key] then
        for i, k in ipairs(ns.db.eggs or {}) do if k == key then table.remove(ns.db.eggs, i) break end end
    end
    p.variant, p.picking, p.pickFrom, p.pickBasket = key, nil, nil, nil
    if S.picker then S.picker:Hide() end
    sound("good")
    S.fx:Burst("sparkle", W / 2, GROUND + 50, 12, {speed = 90, size = 14, life = 0.9, gravity = 30, add = true,
        color = Sim.VARIANTS[key].tint or {0.6, 1, 0.7}})
    toast("A " .. Sim.VARIANTS[key].name .. " egg! Click it to keep it warm.", 3.5)
end

local function updatePet(p, dt)
    local a = S.actor
    S.egg:Hide(); S.eggSkin:Hide()
    if S.picker then S.picker:Hide() end
    a:SetSheet(Art.SheetFor(p))
    -- colour variant (Pearlfin keeps its own pearl colours)
    local tint = a.sheet ~= "secret" and Sim.Tint(p.variant) or nil
    if tint ~= a.tint then a:SetTint(tint, tint and Sim.Mark(p.variant)) end
    if p.shiny and not a.hidden then
        brain.shine = (brain.shine or 0) - dt
        if brain.shine <= 0 then
            brain.shine = 0.5 + rand() * 0.9
            S.fx:Emit({kind = "2:shiny", x = a.x + (rand() - 0.5) * 50, y = GROUND + a.y + 20 + rand() * PET_SIZE * 0.6,
                       vy = 8, life = 0.9, size = 12 + rand() * 6, grow = -0.4})
        end
    end
    a.scale = p.elder and 0.96 or 1
    if p.stage == "dead" then
        a:SetShown(false)
        S.bubble:Hide()
        return
    end
    a:SetShown(true)
    if a.hatKey ~= p.hat then a:SetHat(p.hat) end
    if not busy() and not S.game then
        local pose, mode = basePose(p)
        a:SetPose(pose)
        if mode ~= "idle" and a.mode ~= mode and a.mode ~= "walk" then a:Do(mode) end
        if mode == "idle" and (a.mode == "sleep" or a.mode == "sad") then a:Do("idle") end
        if mode == "sleep" and a.mode == "walk" then a:Do("sleep") end
        if mode == "idle" then
            brain.wander = brain.wander - dt
            if brain.wander <= 0 and a.mode == "idle" and not S.visit then
                brain.wander = 2.5 + rand() * 4
                local r = rand()
                local learned = {}
                for _, tr in ipairs(Sim.TRICKS) do if (p.tricks[tr.key] or 0) >= 100 then learned[#learned + 1] = tr.key end end
                if #learned > 0 and p.happy >= 3 and rand() < 0.18 then
                    -- Shows off a trick it knows, now and then.
                    Screens.Perform(learned[rand(#learned)], function()
                        if (S.clock or 0) - (S.lastShow or -1e9) > 600 then
                            S.lastShow = S.clock
                            ns.AddShells(1)
                            toast(nameOf(p) .. " shows off! +1 shell")
                        end
                    end)
                elseif r < 0.55 then
                    a:WalkTo(W * (0.2 + rand() * 0.6))
                elseif r < 0.75 and p.happy >= 3 then
                    a:SetPose("happy")
                    a:Do("hop", {hops = 2, done = function() a:SetPose("idle") end})
                    busyFor(1.1)
                else
                    a.facing = -a.facing
                end
            end
        elseif mode == "sad" and a.mode == "sad" then
            brain.wander = brain.wander - dt
            if brain.wander <= 0 then
                brain.wander = 6 + rand() * 4
                a:WalkTo(W * (0.3 + rand() * 0.4))
            end
        end
    end
    -- Ambient particles
    if p.asleep then
        brain.zzz = brain.zzz - dt
        if brain.zzz <= 0 then
            brain.zzz = 1.1
            S.fx:Emit({kind = "z", x = a.x + 22 * a.facing, y = GROUND + PET_SIZE * 0.55, vx = 10, vy = 18,
                       life = 2.2, size = 16, grow = 0.6, wobble = 6, color = {0.85, 0.9, 1}})
        end
    end
    if p.sick > 0 and not p.asleep then
        brain.sickfx = brain.sickfx - dt
        if brain.sickfx <= 0 then
            brain.sickfx = 0.9
            S.fx:Emit({kind = "bubble", x = a.x + (rand() - 0.5) * 30, y = GROUND + PET_SIZE * 0.6, vy = 16,
                       life = 1.6, size = 10, wobble = 4, color = {0.55, 1, 0.45}})
        end
    end
    -- Speech bubble with the first need.
    local calls = Sim.Calling(p)
    local need = calls[1]
    local wish = not need and p.wish and not p.asleep
    if (need or wish) and not S.game then
        S.bubble.icon:SetTexCoord(0, 1, 0, 1)
        if need then bubbleIcon[need](S.bubble.icon)
        elseif p.wish.kind == "food" then Art.Item(S.bubble.icon, Sim.FOOD[p.wish.key].item)
        else
            for _, g in ipairs(ns.Games.LIST) do if g.key == p.wish.key then g.icon(S.bubble.icon) end end
        end
        local bob = math.sin((S.clock or 0) * 3.2) * 2
        S.bubble:ClearAllPoints()
        local side = p.asleep and -1 or 1
        local bx = ns.Clamp(a.x + 34 * a.facing * side, 26, W - 26)
        S.bubble:SetPoint("BOTTOM", S.screen, "BOTTOMLEFT", bx, GROUND + a.y + PET_SIZE * a.scale * 0.68 + bob)
        S.bubble:Show()
    else
        S.bubble:Hide()
    end
    S.patBtn:ClearAllPoints()
    S.patBtn:SetPoint("BOTTOM", S.screen, "BOTTOMLEFT", a.x, GROUND + a.y)
end

local function updateStink(p, dt)
    if #p.poops == 0 then return end
    brain.stink = brain.stink - dt
    if brain.stink <= 0 then
        brain.stink = 0.7
        local d = p.poops[rand(1, #p.poops)]
        if d then
            S.fx:Emit({kind = "stink", x = d.x * W, y = GROUND + 30, vy = 14, life = 1.5, size = 14,
                       wobble = 3, color = {0.7, 0.85, 0.4}})
        end
    end
end

---------------------------------------------------------------- home
-- A shell-hut button on the panel's corner whenever a menu or a game is up:
-- one click goes straight back to the murloc, however deep you are.
function Screens.CanGoHome()
    local p = pet()
    if S.game then return S.game.key ~= "race" end
    if not S.ov or not S.ov:IsShown() then return false end
    if p.stage == "dead" or S.ov.edit:IsShown() then return false end
    return true
end

function Screens.GoHome()
    if not Screens.CanGoHome() then return end
    if S.game then ns.Games.Stop() end
    Screens.HideOverlay()
    sound("tap")
end

function Screens.BuildHome(screen)
    local b = CreateFrame("Button", nil, screen)
    b:SetSize(30, 30)
    b:SetPoint("CENTER", screen, "BOTTOMLEFT", 17, 17)
    b:SetFrameLevel(screen:GetFrameLevel() + 40)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetTexture(ns.MEDIA .. "home")
    b.tex:SetAllPoints(b)
    b:SetScript("OnClick", Screens.GoHome)
    b:SetScript("OnEnter", function(self)
        self.tex:SetVertexColor(1.3, 1.2, 1)
        ns.Device.Tooltip(self, "Home", "Close everything and go back to your murloc.")
    end)
    b:SetScript("OnLeave", function(self) self.tex:SetVertexColor(1, 1, 1); GameTooltip:Hide() end)
    b:Hide()
    S.home = b
end

function Screens.Update(dt)
    if not S.screen then return end
    if S.home then S.home:SetShown(Screens.CanGoHome()) end
    S.clock = (S.clock or 0) + dt
    if S.ov.fade then
        S.ov.fade = S.ov.fade + dt / 0.16
        if S.ov.fade >= 1 then S.ov.fade = nil; S.ov:SetAlpha(1) else S.ov:SetAlpha(1 - (1 - S.ov.fade) ^ 2) end
    end
    local p = pet()
    S.tw:Update(dt)
    if S.queued and not busy() then
        local key = S.queued
        S.queued = nil
        Screens.Icon(key)
    end
    if p.stage == "egg" then updateEgg(p, dt) else updatePet(p, dt) end
    S.actor:Update(dt)
    S.hud:SetShown(not S.ov:IsShown())
    if not S.visitor.hidden then S.visitor:Update(dt) end
    if S.visit then Screens.UpdateVisit(dt) end
    if ns.World then ns.World.Update(dt) end
    if ns.Life then ns.Life.Update(dt) end
    if p.stage ~= "egg" then
        updateStink(p, dt)
    end
    S.fx:Update(dt)
    layoutPoops()
    -- Lights
    local dark = (not p.lights and p.stage ~= "egg") and 0.62 or 0
    S.nightA = ns.Approach(S.nightA, dark, 6, dt)
    S.night:SetAlpha(S.nightA)
    S.name:SetText(hudText())
    S.shells:SetText(ns.db.shells)
    updateToast(dt)
    if S.ov:IsShown() and S.ov.mode == "status" then Screens.PaintStatus() end
    if ns.Games and S.game then ns.Games.Update(dt) end
end

function Screens.SetBackground(key)
    ns.db.settings.bg = key
    Art.Background(S.bg, key)
end

---------------------------------------------------------------- actions
local function feedAnim(food, done)
    local a = S.actor
    local fx = ns.Clamp(a.x + a.facing * PET_SIZE * 0.36, 20, W - 20)
    if food.icon then S.food:SetTexture(food.icon); S.food:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    elseif food.item2 then Art.Item2(S.food, food.item2)
    else Art.Item(S.food, food.item) end
    S.food:Show()
    local size = 40
    S.tw:Add(0.3, function(k)
        local s = size * ns.EaseOutBack(k)
        S.food:ClearAllPoints()
        S.food:SetSize(s, s)
        S.food:SetPoint("BOTTOM", S.screen, "BOTTOMLEFT", fx, GROUND + PET_SIZE * 0.32 + (1 - k) * 30)
        S.food:SetAlpha(k)
    end)
    a:SetPose("eat")
    a:Do("eat", {dur = 1.7, done = function() a:SetPose("idle") end})
    for i = 1, 3 do
        S.tw:Add(0.12, function(k)
            local s = size * (1 - (i - 1 + k) / 3)
            S.food:SetSize(math.max(1, s), math.max(1, s))
            if i == 3 and k >= 1 then S.food:Hide() end
        end, function()
            S.fx:Burst("dot", fx, GROUND + PET_SIZE * 0.35, 4, {speed = 40, size = 5, life = 0.5, gravity = 160, color = {0.95, 0.8, 0.5}})
            sound("chomp")
        end, 0.35 + (i - 1) * 0.45)
    end
    busyFor(1.9)
    S.tw:Add(0.01, function() end, done, 1.85)
end

local function refuse(msg)
    local a = S.actor
    a:SetPose("angry")
    a:Do("shake", {done = function() end})
    S.fx:Emit({kind = "bang", x = a.x + 26 * a.facing, y = GROUND + PET_SIZE * 0.75, vy = 10, life = 1.2, size = 22, color = {1, 0.4, 0.3}})
    sound("nope")
    busyFor(1.4)
    toast(msg, 3)
end
Screens.Refuse = refuse

local function cheer(n)
    local a = S.actor
    a:SetPose("happy")
    a:Do("hop", {hops = n or 2, done = function() a:SetPose("idle") end})
    S.fx:Burst("heart", a.x, GROUND + PET_SIZE * 0.6, 5, {speed = 50, size = 14, life = 1.1, gravity = -10, lift = 30})
    busyFor((n or 2) * 0.5 + 0.1)
end
Screens.Cheer = cheer

local function reasonText(p, reason)
    local n = nameOf(p)
    if reason == "asleep" then return n .. " is asleep. Shh!" end
    if reason == "refuse" then return n .. " refuses! Discipline it." end
    if reason == "full" then return n .. " is full." end
    if reason == "sick" then return n .. " is too sick to play." end
    if reason == "healthy" then return n .. " isn't sick." end
    return "Not now."
end

function Screens.Feed(key)
    local p = pet()
    local food = Sim.FOOD[key]
    local pantry = ns.db.pantry
    if (food.cost or food.fished) and (pantry[key] or 0) <= 0 then return end
    Screens.CloseOverlay()
    local ok, why = Sim.Feed(p, key)
    if not ok then
        if why == "full" then
            S.actor:Do("shake"); busyFor(0.7); toast(reasonText(p, why)); sound("nope")
        elseif why == "refuse" then refuse(reasonText(p, why))
        else toast(reasonText(p, why)) end
        return
    end
    if food.cost or food.fished then pantry[key] = pantry[key] - 1 end
    ns.Log("food", key)
    feedAnim(food, function()
        if why == "wish" then
            ns.AddShells(10)
            toast("Wish granted! +1 happy, +10 shells", 3)
            cheer(3)
            sound("win")
        elseif why == "tummy" then
            toast("Too many snacks! " .. nameOf(p) .. " has a tummy ache.", 3.5)
            S.actor:SetPose("sick")
        elseif food.kind == "snack" or p.hunger >= Sim.MAX - 0.05 then
            cheer(1)
        end
    end)
end

-- A real item from your bags (e = {id, kind, name, icon}). One is eaten.
function Screens.FeedReal(e)
    local p = pet()
    if not Sim.Awake(p) then toast(reasonText(p, p.asleep and "asleep" or "none")) return end
    if p.fake then refuse(reasonText(p, "refuse")); p.refused = true; return end
    local food = Sim.FOOD[e.kind]
    if p.hunger >= Sim.MAX - 0.05 then
        S.actor:Do("shake"); busyFor(0.7); toast(reasonText(p, "full")); sound("nope")
        return
    end
    if not ns.Bags.TakeOne(e.id) then toast("Couldn't take that from your bags right now.", 3) return end
    Screens.CloseOverlay()
    Sim.Feed(p, e.kind)
    ns.Awards.Bump("realFood")
    ns.Log("food", e.kind)
    ns.Fire("REALFOOD", p, e)
    feedAnim({item = 1, icon = e.icon}, function()
        if e.kind == "rarefish" then
            ns.AddShells(5)
            toast("A rare " .. e.name .. "! " .. nameOf(p) .. " is thrilled. +5 shells", 3.5)
            S.fx:Burst("2:shiny", S.actor.x, GROUND + PET_SIZE * 0.6, 8, {speed = 70, size = 16, life = 1.2, gravity = 10})
            cheer(3)
        elseif e.kind == "realfish" then
            toast("Mrglglgl! Fresh " .. e.name .. "!", 2.5)
            cheer(1)
        end
    end)
end

function Screens.OpenFeed()
    local p = pet()
    if not Sim.Awake(p) then toast(reasonText(p, p.asleep and "asleep" or "none")) return end
    local rows = {}
    local pantry = ns.db.pantry
    for _, f in ipairs(Sim.FOODS) do
        local have = pantry[f.key] or 0
        if not (f.cost or f.fished) or have > 0 then
            local fx = {}
            if f.hunger then fx[#fx + 1] = "+" .. f.hunger .. " hunger" end
            if f.happy then fx[#fx + 1] = "+" .. f.happy .. " happy" end
            if f.weight and f.weight ~= 0 then fx[#fx + 1] = (f.weight > 0 and "+" or "") .. f.weight .. " oz" end
            table.insert(rows, {
                label = f.name, sub = (f.kind == "meal" and "Meal" or "Snack") .. "  " .. table.concat(fx, ", "),
                right = (f.cost or f.fished) and ("x" .. have) or nil,
                icon = function(t) Art.Item(t, f.item) end,
                pick = function() Screens.Feed(f.key) end,
            })
        end
    end
    -- holiday treats, free while the holiday lasts
    local h = ns.World and ns.World.Holiday()
    for _, f in ipairs(Sim.HOLIDAY_FOODS) do
        if h and f.holiday == h.key then
            table.insert(rows, {
                label = f.name, sub = h.name .. " treat  " .. (f.happy and ("+" .. f.happy .. " happy") or ""),
                right = "Free", icon = function(t) Art.Item2(t, f.item2) end,
                pick = function() Screens.Feed(f.key) end,
            })
        end
    end
    -- real fish and food from your bags
    for _, e in ipairs(ns.Bags.List()) do
        local food = Sim.FOOD[e.kind]
        table.insert(rows, {
            label = e.name, sub = (e.kind == "rarefish" and "Rare fish! " or e.kind == "realfish" and "Raw fish! " or "")
                .. "+" .. food.hunger .. " hunger" .. (food.happy and (", +" .. food.happy .. " happy") or ""),
            right = "x" .. e.count,
            icon = function(t) t:SetTexture(e.icon); t:SetTexCoord(0.08, 0.92, 0.08, 0.92) end,
            pick = function() Screens.FeedReal(e) end,
        })
    end
    Screens.List("Feed", rows)
end

function Screens.Pat()
    local p = pet()
    if p.stage == "egg" and p.picking then return end
    if p.stage == "egg" then
        p.eggT = math.max(0.5, p.eggT - 4)
        brain.wobT = 0
        S.fx:Burst("sparkle", W / 2, GROUND + 50, 5, {speed = 45, size = 12, life = 0.8, gravity = 20, add = true, color = {1, 0.85, 0.5}})
        sound("tap")
        return
    end
    if busy() or not Sim.Awake(p) then return end
    if Sim.Pat(p) then
        S.actor.facing = 1
        cheer(1)
        sound("happy")
    else
        S.fx:Emit({kind = "heart", x = S.actor.x, y = GROUND + PET_SIZE * 0.7, vy = 24, life = 1, size = 12})
    end
end

function Screens.Medicine()
    local p = pet()
    local ok, why = Sim.Medicine(p)
    if not ok then
        if why == "healthy" then refuse(reasonText(p, why)) end
        return
    end
    local a = S.actor
    Art.Item(S.food, "potion")
    S.food:Show()
    local x0, y0 = W - 30, H - 30
    local x1, y1 = a.x, GROUND + PET_SIZE * 0.45
    S.tw:Add(0.65, function(k)
        local e = ns.Smooth(k)
        S.food:ClearAllPoints()
        S.food:SetSize(34, 34)
        S.food:SetPoint("CENTER", S.screen, "BOTTOMLEFT", ns.Lerp(x0, x1, e), ns.Lerp(y0, y1, e) + math.sin(k * math.pi) * 40)
        S.food:SetAlpha(1 - math.max(0, k - 0.85) / 0.15)
    end, function()
        S.food:Hide()
        S.fx:Burst("sparkle", x1, y1, 10, {speed = 70, size = 14, life = 0.9, gravity = 10, add = true, color = {0.5, 1, 0.6}})
        sound("heal")
        if why == "cured" then
            toast(nameOf(p) .. " feels better!")
            cheer(2)
        else
            toast("One more dose needed.")
        end
    end)
    busyFor(0.8)
end

function Screens.Clean()
    local p = pet()
    if p.stage == "egg" or #p.poops == 0 then toast("Nothing to clean.") return end
    S.wave:Show()
    sound("wave")
    local list = {}
    for i, d in ipairs(p.poops) do list[i] = d.x end
    for i, b in ipairs(S.poops) do b.washing = list[i] and true or nil end
    S.tw:Add(1.5, function(k)
        local x = ns.Lerp(-W * 0.5, W * 1.5, k)
        S.wave:ClearAllPoints()
        S.wave:SetPoint("BOTTOM", S.screen, "BOTTOMLEFT", x, -6 + math.sin(k * math.pi * 3) * 4)
        for i, b in ipairs(S.poops) do
            if b.washing == true and list[i] and x + W * 0.4 >= list[i] * W then
                b:Hide(); b.washing = "gone"
                S.fx:Burst("drop", list[i] * W, GROUND + 10, 4, {speed = 60, size = 9, life = 0.6, gravity = 200, color = {0.7, 0.9, 1}})
            end
        end
    end, function()
        S.wave:Hide()
        for _, b in ipairs(S.poops) do b.washing = nil end
        local n = Sim.Clean(p)
        ns.Awards.Bump("cleaned", n)
        S.fx:Burst("sparkle", W / 2, GROUND + 20, 8, {speed = 90, size = 12, life = 0.8, gravity = 0, add = true})
        if Sim.Awake(p) then cheer(1) end
    end)
    busyFor(1.6)
end

function Screens.ScoopOne(i)
    local p = pet()
    if not p.poops[i] then return end
    local x = p.poops[i].x * W
    Sim.CleanOne(p, i)
    S.fx:Burst("sparkle", x, GROUND + 12, 5, {speed = 40, size = 10, life = 0.6, gravity = 0, add = true})
    sound("tap")
end

function Screens.Lights()
    local p = pet()
    if p.stage == "egg" or p.stage == "dead" then return end
    local on = Sim.Lights(p)
    sound("click")
    if not on and p.asleep then toast("Sweet dreams, " .. nameOf(p) .. ".") end
    if not on and not p.asleep then toast("Lights off. It's dark in here!") end
end

function Screens.Scold()
    local p = pet()
    if not Sim.Awake(p) then return end
    local ok = Sim.Scold(p)
    local a = S.actor
    a:SetPose("angry")
    a:Do("shake")
    S.fx:Emit({kind = "bang", x = a.x, y = GROUND + PET_SIZE * 0.85, vy = 8, life = 1.1, size = 24, color = {1, 0.85, 0.3}})
    busyFor(1.3)
    if ok then
        sound("scold")
        toast("Discipline up! (" .. p.discipline .. "%)")
    else
        sound("nope")
        toast("That was unfair. " .. nameOf(p) .. " is upset.")
        S.tw:Add(0.01, function() end, function() a:SetPose("sad") end, 0.7)
    end
end

function Screens.Attention()
    local p = pet()
    local calls = Sim.Calling(p)
    if #calls == 0 then toast("All good! " .. nameOf(p) .. " doesn't need anything.") return end
    local parts = {}
    for _, k in ipairs(calls) do parts[#parts + 1] = Sim.CALLS[k].text end
    toast(nameOf(p) .. " " .. table.concat(parts, ", "), 4)
end

---------------------------------------------------------------- status pages
local function hearts(row, value, active)
    for i, h in ipairs(S.ov.hearts[row]) do
        Art.Icon(h, value >= i - 0.99 and value > 0.01 and "heart" or "heartEmpty")
        h:Show()
    end
end

function Screens.PaintStatus()
    local ov, p = S.ov, pet()
    ov.pager.label:SetText(Screens.PAGES[ov.page] or "")
    ov.pager.count:SetText(ov.page .. "/" .. #Screens.PAGES)
    if ov.page == 1 then
        hearts(1, p.hunger); hearts(2, p.happy)
        local seg = math.floor(p.discipline / 25 + 0.001)
        for i, s in ipairs(ov.disc) do
            if i <= seg then s:SetColorTexture(1, 0.78, 0.25, 1) else s:SetColorTexture(0.25, 0.3, 0.4, 0.9) end
            s:Show()
        end
        ov.weight:SetText(p.weight .. " oz")
    elseif ov.page == 2 then
        local st = Sim.STAGES[p.stage]
        local grow
        if p.stage == "egg" then grow = "Hatching in " .. ns.FormatTime(p.eggT)
        elseif st and st.until_ then grow = ns.FormatTime(st.until_ - p.age)
        elseif p.lifespan then grow = p.elder and "Elder" or "Adult" end
        local nap = p.asleep and ("waking in " .. ns.FormatTime(p.sleepLeft))
            or (st and ("sleepy in " .. ns.FormatTime(math.max(0, st.awake - p.awakeFor)))) or "-"
        local lines = {
            {"Name", p.name or "-"},
            {"Stage", Sim.Title(p) .. "  (generation " .. p.gen .. ")"},
            {"Age", ns.FormatAge(p.age)},
            {p.stage == "adult" and "Life stage" or "Grows up in", grow or "-"},
            {"Nap", nap},
            {"Care mistakes", tostring(p.total)},
            {"Family traits", Screens.TraitText(p)},
            {"Partner", p.mate and (p.mate.name .. " (" .. p.mate.owner .. ")") or "-"},
            {"Colour", Sim.Variant(p).name .. (p.shiny and " (shiny)" or "")},
            {"Bond", p.stage == "egg" and "-" or select(2, Sim.BondLevel(p)).name},
            {"Tastes", p.stage == "egg" and "-" or ("Loves " .. (p.knowLikes and Sim.FOOD[p.likes].name or "???")
                .. ", hates " .. (p.knowHates and Sim.FOOD[p.hates].name or "???"))},
        }
        for i, pair in ipairs(ov.info) do
            local l = lines[i]
            pair[1]:SetText(l and l[1] or ""); pair[2]:SetText(l and l[2] or "")
            pair[1]:SetShown(l ~= nil); pair[2]:SetShown(l ~= nil)
        end
    elseif Screens.PAGES[ov.page] == "Tree" then
        Screens.PaintTree()
    elseif Screens.PAINTERS[Screens.PAGES[ov.page] or ""] then
        Screens.PAINTERS[Screens.PAGES[ov.page]](ov, p)
    end
end

local shopRows, hallRows, albumRows, awardRows, friendRows, wardrobeRows, colourRows, leaderRows
Screens.PAGES = {"Care", "Info", "Diary", "Tree", "Album", "Colours", "Collection", "Quests", "Treasure", "Awards",
                 "Friends", "Leaders", "Wardrobe", "Decorate", "Shop", "Hall", "Help"}
-- Pages added by other files: BUILDERS give list rows, PAINTERS draw a custom page.
Screens.BUILDERS, Screens.PAINTERS = {}, {}

function Screens.TraitText(p)
    local t = {}
    for _, k in ipairs(p.traits or {}) do t[#t + 1] = Sim.TRAITS[k].name end
    return #t > 0 and table.concat(t, ", ") or "-"
end

function Screens.Status(page)
    page = page or 1
    local name = Screens.PAGES[page]
    local builders = {Album = albumRows, Awards = awardRows, Friends = friendRows, Wardrobe = wardrobeRows,
                      Shop = shopRows, Hall = hallRows, Colours = colourRows, Leaders = leaderRows}
    for k, fn in pairs(Screens.BUILDERS) do builders[k] = fn end
    local keep = S.ov:IsShown() and S.ov.page == page and S.ov.offset or 0
    if builders[name] then
        Screens.List("", builders[name]())
        S.ov.offset = math.min(keep, math.max(0, #S.ov.list - ROWS))
        Screens.PaintRows()
    else
        local ov = openOverlay()
        ov.mode = "status"
        ov.page = page
        if page == 1 then
            for _, fs in ipairs(ov.care) do fs:Show() end
            ov.weight:Show()
        end
    end
    local ov = S.ov
    ov.page = page
    ov.title:Hide()
    ov.pager:Show()
    Screens.PaintStatus()
end

function Screens.PageIndex(name)
    for i, n in ipairs(Screens.PAGES) do if n == name then return i end end
end

local function pageOf(name) return function() Screens.Status(Screens.PageIndex(name)) end end

-- Evolution tree: baby, child, teen along the top, the six adults below.
-- Your murloc's path is lit; forms you've raised show in colour, the rest
-- are silhouettes.
local STAGE_ORDER = {baby = 1, child = 2, teen = 3, adult = 4, dead = 4}
function Screens.PaintTree()
    local ov, p, db = S.ov, pet(), ns.db
    local tw = ov:GetWidth()
    if not ov.tree then
        local f = CreateFrame("Frame", nil, ov)
        f:SetAllPoints(ov)
        f.nodes, f.lines, f.names = {}, {}, {}
        local function line() local t = f:CreateTexture(nil, "ARTWORK"); f.lines[#f.lines + 1] = t; return t end
        local function node(key, x, y, size)
            local t = f:CreateTexture(nil, "OVERLAY")
            t:SetSize(size, size)
            t:SetPoint("CENTER", f, "TOPLEFT", x, y)
            f.nodes[key] = t
            local n = f:CreateFontString(nil, "OVERLAY")
            n:SetFont(STANDARD_TEXT_FONT, 8, "OUTLINE")
            n:SetPoint("TOP", t, "BOTTOM", 0, 3)
            f.names[key] = n
            return t
        end
        local top, bot = -66, -158
        f.juv = {"baby", "child", "teen"}
        for i, k in ipairs(f.juv) do node(k, tw * (0.2 + 0.3 * (i - 1)), top, 50) end
        local xs = {}
        for i, k in ipairs(Sim.FORM_ORDER) do
            xs[i] = tw * (0.1 + 0.16 * (i - 1))
            node(k, xs[i], bot, 46)
        end
        -- connectors: baby-child-teen, then teen down to a bus over the adults
        f.l1 = line(); f.l1:SetPoint("TOPLEFT", f, "TOPLEFT", tw * 0.2 + 18, top - 1); f.l1:SetSize(tw * 0.3 - 36, 2)
        f.l2 = line(); f.l2:SetPoint("TOPLEFT", f, "TOPLEFT", tw * 0.5 + 18, top - 1); f.l2:SetSize(tw * 0.3 - 36, 2)
        f.l3 = line(); f.l3:SetPoint("TOP", f, "TOPLEFT", tw * 0.8, top - 30); f.l3:SetSize(2, 18)
        f.bus = line(); f.bus:SetPoint("TOPLEFT", f, "TOPLEFT", xs[1], top - 48); f.bus:SetSize(xs[6] - xs[1], 2)
        f.busR = line(); f.busR:SetPoint("TOPLEFT", f, "TOPLEFT", xs[6], top - 48); f.busR:SetSize(tw * 0.8 - xs[6] + 1, 2)
        f.stubs = {}
        for i, k in ipairs(Sim.FORM_ORDER) do
            local st = line(); st:SetPoint("TOP", f, "TOPLEFT", xs[i], top - 48); st:SetSize(2, 14)
            f.stubs[k] = st
        end
        f.note = f:CreateFontString(nil, "OVERLAY")
        f.note:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
        f.note:SetPoint("BOTTOM", f, "BOTTOM", 0, 12)
        f.note:SetTextColor(0.8, 0.85, 0.95)
        ov.tree = f
    end
    local f = ov.tree
    f:Show()
    local reached = STAGE_ORDER[p.stage] or 0
    local GOLD, DIM = {1, 0.8, 0.3}, {0.3, 0.36, 0.46}
    local function paintLine(t, lit) local c = lit and GOLD or DIM; t:SetColorTexture(c[1], c[2], c[3], 1) end
    for i, k in ipairs(f.juv) do
        local t = f.nodes[k]
        Art.Pet(t, k, "idle")
        if reached >= i then t:SetVertexColor(1, 1, 1, 1) else t:SetVertexColor(0.55, 0.6, 0.7, 0.8) end
        f.names[k]:SetText(Sim.STAGES[k].title)
        f.names[k]:SetTextColor(reached >= i and 1 or 0.6, reached >= i and 0.85 or 0.65, reached >= i and 0.4 or 0.7)
    end
    paintLine(f.l1, reached >= 2); paintLine(f.l2, reached >= 3); paintLine(f.l3, reached >= 4)
    paintLine(f.bus, false); paintLine(f.busR, reached >= 4)
    local mine = (p.stage == "adult" or (p.stage == "dead" and p.form)) and p.form
    for _, k in ipairs(Sim.FORM_ORDER) do
        local t, seen = f.nodes[k], (db.album[k] or 0) > 0 or k == mine
        Art.Pet(t, k, k == mine and "happy" or "idle")
        if k == mine then t:SetVertexColor(1, 1, 1, 1)
        elseif seen then t:SetVertexColor(0.8, 0.8, 0.85, 0.9)
        else t:SetVertexColor(0.04, 0.06, 0.1, 0.9) end
        f.names[k]:SetText(seen and Sim.FORMS[k].name or "???")
        f.names[k]:SetTextColor(k == mine and 1 or 0.75, k == mine and 0.85 or 0.8, k == mine and 0.4 or 0.9)
        paintLine(f.stubs[k], k == mine)
    end
    if mine then f.note:SetText("Grew up into a " .. Sim.FORMS[mine].name .. ".")
    elseif p.stage == "egg" then f.note:SetText("Still an egg. Every murloc starts here.")
    else f.note:SetText("The adult form depends on your care.") end
end

-- Colours: every variant, found ones in colour, missing ones as dark eggs
-- with a hint of how to get them.
function colourRows()
    local db, rows = ns.db, {}
    db.colours = db.colours or {}
    for _, key in ipairs(Sim.VARIANT_ORDER) do
        local v = Sim.VARIANTS[key]
        local n = db.colours[key] or 0
        local how
        if v.starter then how = "A starter egg"
        elseif v.from then
            local a, b = Sim.VARIANTS[v.from[1]].name, Sim.VARIANTS[v.from[2]].name
            how = n > 0 and ("Pair " .. a .. " with " .. b) or ("Hint: pair " .. a .. " with ...")
        else how = "Very rare: pair two special colours" end
        table.insert(rows, {
            label = n > 0 and v.name or "???",
            sub = n > 0 and ("Hatched " .. n .. (n == 1 and " time. " or " times. ") .. how) or how,
            icon = function(t)
                Art.EggSkin(t, "egg")
                local c = v.tint or {0.45, 0.85, 0.6}
                if n > 0 then t:SetVertexColor(c[1], c[2], c[3], 1) else t:SetVertexColor(0.12, 0.14, 0.2, 0.9) end
            end,
            pick = function() end,
        })
    end
    return rows
end

-- Leaders: the best keeper nearby (guild and group) in three categories.
function leaderRows()
    local db, me = ns.db, UnitName and UnitName("player") or "You"
    local people = {{owner = me, petName = pet().name or "your murloc", oldest = ns.Net.OldestHours(),
                     wins = db.stats.racesWon or 0, forms = ns.Awards.FormsRaised(db), you = true}}
    for _, f in ipairs(ns.Net.List()) do people[#people + 1] = f end
    local cats = {
        {key = "oldest", title = "Oldest murloc", icon = "inn", fmt = function(v) return ns.FormatAge(v * 3600) end},
        {key = "wins", title = "Most races won", icon = "race", fmt = function(v) return v == 0 and "no races yet" or v .. (v == 1 and " win" or " wins") end},
        {key = "forms", title = "Most forms raised", icon = "album", fmt = function(v) return v .. " of 6" end},
    }
    local rows = {}
    for _, c in ipairs(cats) do
        table.sort(people, function(a, b) return (a[c.key] or 0) > (b[c.key] or 0) end)
        local top, rank = people[1], 1
        for i, x in ipairs(people) do if x.you then rank = i end end
        local yours = people[rank]
        table.insert(rows, {
            label = c.title .. ": " .. (top.you and "You!" or top.owner),
            sub = c.fmt(top[c.key] or 0) .. (top.you and "" or ("  |cffaabbccyou: #" .. rank .. "|r")),
            icon = function(t) Art.Icon(t, c.icon) end,
            pick = function() end,
        })
    end
    table.insert(rows, {label = "Keepers counted: " .. #people,
        sub = "Guild and group keepers seen lately",
        icon = function(t) Art.Icon(t, "friends") end, pick = function() end})
    return rows
end

function albumRows()
    local db, rows = ns.db, {}
    for _, key in ipairs(Sim.FORM_ORDER) do
        local f = Sim.FORMS[key]
        local n = db.album[key] or 0
        table.insert(rows, {
            label = n > 0 and f.name or "???",
            sub = n > 0 and ("Raised " .. n .. (n == 1 and " time" or " times")) or ("Hint: " .. Sim.FORM_HINTS[key]),
            icon = function(t)
                Art.Pet(t, key, "idle")
                if n > 0 then t:SetVertexColor(1, 1, 1, 1) else t:SetVertexColor(0.05, 0.08, 0.12, 0.9) end
            end,
            pick = function() end,
        })
    end
    for _, bg in ipairs(Art.BACKGROUNDS) do
        if bg.zone or bg.how then
            local own = db.owned[bg.key]
            table.insert(rows, {
                label = own and ("Souvenir: " .. bg.name) or "Souvenir: ???",
                sub = own and "Unlocked as a home in the Shop" or (bg.how or ("Visit " .. bg.zoneName .. " with your murloc")),
                icon = function(t)
                    if own then Art.Background(t, bg.key); t:SetVertexColor(1, 1, 1, 1)
                    else Art.Icon(t, "souvenir"); t:SetVertexColor(0.5, 0.5, 0.55, 1) end
                end,
                pick = function() end,
            })
        end
    end
    return rows
end

function awardRows()
    local db, rows = ns.db, {}
    for _, a in ipairs(ns.Awards.LIST) do
        local done = db.awards[a.key]
        local cur, goal = a.test(db)
        table.insert(rows, {
            label = a.name, sub = a.text,
            right = done and "Done" or (goal > 1 and (math.min(cur, goal) .. "/" .. goal) or (a.reward .. " shells")),
            icon = function(t)
                Art.Icon(t, "awards")
                if done then t:SetVertexColor(1, 1, 1, 1) else t:SetVertexColor(0.35, 0.35, 0.4, 0.9) end
            end,
            pick = function() end,
        })
    end
    return rows
end

function friendRows()
    local rows = {}
    for _, f in ipairs(ns.Net.List()) do
        table.insert(rows, {
            label = f.petName .. "  |cffaabbcc" .. f.title .. "|r",
            sub = f.owner .. "'s " .. Sim.VARIANTS[f.variant or "reef"].name .. " murloc" .. (f.shiny and " (shiny)" or "") .. ", gen " .. f.gen,
            icon = function(t)
                if f.sheet ~= "" and f.sheet ~= "egg" and f.sheet ~= "dead" then Art.Pet(t, f.sheet, "idle")
                else Art.Item(t, f.sheet == "dead" and "grave" or "egg") end
                t:SetVertexColor(1, 1, 1, 1)
            end,
            pick = function() Screens.Friend(f) end,
        })
    end
    if #rows == 0 then
        rows[1] = {label = "No murloc friends nearby.", sub = "Guild and group mates with Pocket Murloc show up here.",
                   icon = function(t) Art.Icon(t, "friends") end, pick = function() end}
    end
    return rows
end

function wardrobeRows()
    local db, p, rows = ns.db, pet(), {}
    local month = tonumber(date("%m"))
    table.insert(rows, {label = "No hat", sub = p.hat and "Take the hat off" or "Wearing nothing",
        icon = function(t) Art.Icon(t, "lock"); t:SetVertexColor(0.6, 0.6, 0.6, 1) end,
        pick = function() p.hat = nil; Screens.Status(Screens.PageIndex("Wardrobe")) end})
    for _, h in ipairs(Art.HATS) do
        local own = db.hats[h.key]
        local wearing = p.hat == h.key
        local offSeason = h.season and h.season ~= month and not own
        table.insert(rows, {
            label = h.name,
            sub = wearing and "Wearing it" or own and "Click to wear" or offSeason and "Seasonal, comes back later" or "New hat",
            right = own and (wearing and "" or "Wear") or (h.cost .. " shells"),
            disabled = offSeason, why = "Only sold in its season.",
            icon = function(t) Art.Hat(t, h.key); t:SetVertexColor(1, 1, 1, 1) end,
            pick = function()
                if not own then
                    if db.shells < h.cost then sound("nope"); toast("Not enough shells.") return end
                    ns.AddShells(-h.cost)
                    db.hats[h.key] = true
                    sound("buy")
                    ns.Awards.Check()
                end
                p.hat = h.key
                cheer(1)
                Screens.Status(Screens.PageIndex("Wardrobe"))
            end,
        })
    end
    return rows
end

function shopRows()
    local db, rows = ns.db, {}
    local function buy(cost, fn)
        if db.shells < cost then sound("nope"); toast("Not enough shells.") return end
        db.shells = db.shells - cost
        fn()
        sound("buy")
        Screens.Status(Screens.PageIndex("Shop"))
    end
    for _, f in ipairs(Sim.FOODS) do
        if f.cost then
            table.insert(rows, {
                label = f.name, sub = (f.kind == "meal" and "Meal" or "Snack") .. ", you have " .. (db.pantry[f.key] or 0),
                right = f.cost .. " shells", icon = function(t) Art.Item(t, f.item) end,
                pick = function() buy(f.cost, function() db.pantry[f.key] = (db.pantry[f.key] or 0) + 1 end) end,
            })
        end
    end
    table.insert(rows, {
        label = "Rubber Duck", sub = db.owned.duck and "Owned: boredom drains slower" or "Boredom drains 20% slower",
        right = db.owned.duck and "Owned" or "80 shells", disabled = db.owned.duck,
        icon = function(t) Art.Item(t, "duck") end,
        pick = function() buy(80, function() db.owned.duck = true; Sim.mods.happyRate = 0.8 end) end,
    })
    for _, bg in ipairs(Art.BACKGROUNDS) do
        local own = db.owned[bg.key]
        local using = db.settings.bg == bg.key
        table.insert(rows, {
            label = bg.name, sub = using and "In use" or (own and "Click to use" or bg.zone and ("Souvenir: visit " .. bg.zoneName) or bg.how or "New home"),
            right = own and (using and "" or "Use") or ((bg.zone or bg.how) and "" or (bg.cost .. " shells")),
            disabled = not own and (bg.zone or bg.how) ~= nil,
            why = bg.zone and ("Take your murloc to " .. bg.zoneName .. " to unlock it.") or (bg.how and bg.how .. " to unlock it."),
            icon = function(t) Art.Background(t, bg.key) end,
            pick = function()
                if own then Screens.SetBackground(bg.key); Screens.Status(Screens.PageIndex("Shop"))
                else buy(bg.cost, function() db.owned[bg.key] = true; Screens.SetBackground(bg.key) end) end
            end,
        })
    end
    return rows
end

function hallRows()
    local rows = {}
    local list = ns.db.memorial
    for i = #list, 1, -1 do
        local m = list[i]
        table.insert(rows, {
            label = m.name .. "  |cffaabbcc" .. m.form .. "|r",
            sub = "Gen " .. m.gen .. ", lived " .. ns.FormatAge(m.age) .. (m.cause and (", " .. m.cause) or ""),
            icon = function(t)
                if m.sheet and m.sheet ~= "egg" then Art.Pet(t, m.sheet, "happy") else Art.Item(t, "grave") end
            end,
            pick = function() end,
        })
    end
    if #rows == 0 then
        rows[1] = {label = "No one here yet.", sub = "Murlocs you raise are remembered here.", pick = function() end}
    end
    return rows
end

---------------------------------------------------------------- settings
function Screens.OpenSettings()
    local s = ns.db.settings
    if not Device.frame:IsShown() then Device.Show() end
    local paceName = s.awayPace == 0 and "Paused" or s.awayPace >= 1 and "Real time" or "Slow (1/4)"
    local rows = {
        {label = "Time while away", sub = "Growth while logged out", right = paceName,
         icon = function(t) Art.Icon(t, "lights") end,
         pick = function()
             s.awayPace = s.awayPace == 0.25 and 0 or s.awayPace == 0 and 1 or 0.25
             Screens.OpenSettings()
         end},
        {label = "Neglect can end a life", sub = "Off: hunger and illness never kill", right = s.canDie and "On" or "Off",
         icon = function(t) Art.Item(t, "grave") end,
         pick = function() s.canDie = not s.canDie; Screens.OpenSettings() end},
        {label = "Sounds", sub = "Beeps, chomps and splashes", right = s.sound and "On" or "Off",
         icon = function(t) Art.Icon(t, "attention") end,
         pick = function() s.sound = not s.sound; Screens.OpenSettings() end},
        {label = "Chat alerts", sub = "Tell me in chat when it needs me", right = s.chatAlerts and "On" or "Off",
         icon = function(t) Art.Icon(t, "status") end,
         pick = function() s.chatAlerts = not s.chatAlerts; Screens.OpenSettings() end},
        {label = "Reminders", sub = "All calls, only sick and hungry, or none",
         right = s.alerts == "important" and "Important" or s.alerts == "off" and "Off" or "All",
         icon = function(t) Art.Icon(t, "attention") end,
         pick = function()
             s.alerts = s.alerts == "all" and "important" or s.alerts == "important" and "off" or "all"
             Screens.OpenSettings()
         end},
        {label = "Remind again", sub = "Repeat an unanswered call while closed",
         right = (s.repeatMin or 0) == 0 and "Never" or s.repeatMin .. " min",
         icon = function(t) Art.Icon(t, "lights") end,
         pick = function()
             local r = s.repeatMin or 0
             s.repeatMin = r == 0 and 5 or r == 5 and 10 or r == 10 and 20 or 0
             Screens.OpenSettings()
         end},
        {label = "Murloc voice", sub = "Mrglgl! when it is happy, scared or calls", right = s.voice and "On" or "Off",
         icon = function(t) Art.Icon(t, "play") end,
         pick = function() s.voice = not s.voice; Screens.OpenSettings() end},
        {label = "Night and weather", sub = "Your clock's evening, zone snow and rain", right = s.weather and "On" or "Off",
         icon = function(t) Art.Icon(t, "lights") end,
         pick = function() s.weather = not s.weather; Screens.OpenSettings() end},
        {label = "Minimap button", sub = "Drag it around the minimap", right = s.minimap.hide and "Off" or "On",
         icon = function(t) Art.Icon(t, "shell") end,
         pick = function()
             s.minimap.hide = not s.minimap.hide
             if ns.Minimap then ns.Minimap.Refresh() end
             Screens.OpenSettings()
         end},
        {label = "Murloc chatter", sub = "Speech bubbles now and then", right = not s.chatter and "Off" or s.translate and "Translated" or "Mrgl only",
         icon = function(t) Art.Icon(t, "chatter") end,
         pick = function()
             if not s.chatter then s.chatter, s.translate = true, true
             elseif s.translate then s.translate = false
             else s.chatter = false end
             Screens.OpenSettings()
         end},
        {label = "Bigger text", sub = "Larger letters in menus", right = s.bigText and "On" or "Off",
         icon = function(t) Art.Icon(t, "textSize") end,
         pick = function() s.bigText = not s.bigText; Screens.ApplyTextSize(); Screens.OpenSettings() end},
        {label = "Real murloc sounds", sub = "Use the game's murloc voice when it can", right = s.realVoice and "On" or "Off",
         icon = function(t) Art.Icon(t, "play") end,
         pick = function() s.realVoice = not s.realVoice; if s.realVoice and ns.World then ns.World.lastVoice = nil; ns.World.Voice("happy") end; Screens.OpenSettings() end},
        {label = "Murloc for this character", sub = ns.charOwn and "This character has its own murloc" or "Shared by all your characters",
         right = ns.charOwn and "Own" or "Shared",
         icon = function(t) Art.Icon(t, "character") end,
         pick = function()
             PocketMurlocCharDB = PocketMurlocCharDB or {}
             PocketMurlocCharDB.own = not ns.charOwn
             ns.Print("Type /reload to switch to " .. (PocketMurlocCharDB.own and "this character's own murloc." or "the shared murloc.")
                 .. " Nothing is lost: both are kept.")
             toast("Type /reload to switch.", 3)
         end},
        {label = "Mini pet", sub = "Little bubble while the device is closed", right = s.mini and "On" or "Off",
         icon = function(t) Art.Icon(t, "feed") end,
         pick = function() s.mini = not s.mini; ns.Mini.Refresh(); Screens.OpenSettings() end},
        {label = "Device size", sub = "Click to cycle", right = math.floor(s.scale * 100 + 0.5) .. "%",
         icon = function(t) Art.Icon(t, "settings") end,
         pick = function()
             s.scale = s.scale >= 1.29 and 0.8 or s.scale + 0.1
             Device.frame:SetScale(s.scale)
             Screens.OpenSettings()
         end},
    }
    local ov = S.ov
    local offset = ov:IsShown() and ov.mode == "list" and ov.settings and ov.offset or 0
    local cursor = ov:IsShown() and ov.settings and ov.cursor or nil
    Screens.List("Settings", rows)
    ov.settings = true
    ov.offset, ov.cursor = offset, cursor
    Screens.PaintRows()
end

---------------------------------------------------------------- games menu
function Screens.OpenPlay()
    local p = pet()
    local ok, why = Sim.CanPlay(p)
    if not ok then
        if why == "refuse" then refuse(reasonText(p, why)) else toast(reasonText(p, why)) end
        return
    end
    local rows = {}
    for _, g in ipairs(ns.Games.LIST) do
        local wished = p.wish and p.wish.kind == "game" and p.wish.key == g.key
        table.insert(rows, {label = g.name, sub = g.blurb, right = wished and "Wish!" or nil,
                            icon = function(t) g.icon(t) end,
                            pick = function() Screens.CloseOverlay(); ns.Games.Start(g.key) end})
    end
    for _, tr in ipairs(Sim.TRICKS) do
        local v = (p.tricks or {})[tr.key] or 0
        table.insert(rows, {
            label = (v >= 100 and "Show off: " or "Teach: ") .. tr.name,
            sub = v >= 100 and "Learned! It shows this off when happy." or (p.stage == "baby" and "Too young to learn tricks" or "A short lesson. Practice makes perfect."),
            right = v >= 100 and "" or (math.floor(v) .. "%"),
            disabled = p.stage == "baby", why = "Wait until it's a little older.",
            icon = function(t) Art.Icon(t, "tricks") end,
            pick = function() Screens.Trick(tr) end,
        })
    end
    Screens.List("Play", rows)
end

-- A lesson (or a show) on the screen.
function Screens.Trick(tr)
    Screens.CloseOverlay()
    local p = pet()
    local ok, why = Sim.Train(p, tr.key)
    if not ok then
        if why == "refuse" then refuse(reasonText(p, why)) else toast(reasonText(p, why)) end
        return
    end
    Screens.Perform(tr.key, function()
        if why == "learned" then
            toast(nameOf(p) .. " learned " .. tr.name .. "!", 3)
            sound("win")
            cheer(2)
            ns.Awards.Check()
        elseif why == "progress" then
            toast(tr.name .. ": " .. math.floor(p.tricks[tr.key]) .. "% learned", 2.5)
            sound("good")
        else
            toast("Ta-da!", 2)
            S.fx:Burst("star", S.actor.x, GROUND + PET_SIZE * 0.6, 6, {speed = 60, size = 12, life = 0.9, gravity = 20, add = true})
        end
    end)
end

function Screens.Perform(key, done)
    local a = S.actor
    local mode = key == "dance" and "dance" or key == "wave" and "wave" or "bow"
    a.facing = 1
    a:Do(mode, {done = done})
    S.fx:Burst("note", a.x, GROUND + PET_SIZE * 0.7, 3, {speed = 30, size = 12, life = 1.2, gravity = -10, lift = 20})
    busyFor(mode == "dance" and 2.9 or 1.7)
end

---------------------------------------------------------------- hatch, name, grow, die
local NAMES = {"Mrrgl", "Blub", "Gurgle", "Finn", "Murky", "Splish", "Grubby", "Glib", "Puddle", "Nibbles",
               "Squelch", "Bloop", "Mudge", "Kelpie", "Wobble", "Gilly", "Plonk", "Snorkel"}

function Screens.AskName()
    local ov = Screens.Card("Name your murloc", "It hatched! What will you call it?", {
        {"Random", function() S.ov.edit:SetText(NAMES[rand(#NAMES)]) end},
        {"Name it", function() Screens.ConfirmName() end},
    })
    ov.mode = "name"
    ov.edit:ClearAllPoints()
    ov.edit:SetPoint("CENTER", ov, "CENTER", 0, 6)
    ov.edit:SetText(NAMES[rand(#NAMES)])
    ov.edit:Show()
    ov.edit:SetFocus()
    ov.edit:HighlightText()
    ov.cursor = 2
end

function Screens.ConfirmName()
    local name = strtrim(S.ov.edit:GetText() or "")
    name = name:gsub("[|\n]", "")
    if name == "" then name = NAMES[rand(#NAMES)] end
    local p = pet()
    p.name = name:sub(1, 16)
    S.ov.edit:ClearFocus()
    resetOverlay()
    S.ov:Hide()
    toast("Welcome to the world, " .. p.name .. "!", 3)
    ns.Fire("NAMED", p)
    cheer(3)
    sound("fanfare")
    if not ns.db.toured then S.tw:Add(0.01, function() end, function() Screens.Tour(1) end, 2.2) end
end

local function flash(peak, after)
    S.tw:Add(0.35, function(k) S.flash:SetAlpha(k * peak) end, function()
        if after then after() end
        S.tw:Add(0.6, function(k) S.flash:SetAlpha((1 - k) * peak) end)
    end)
end

local function onHatch(p)
    if not S.screen then return end
    busyFor(1.6)
    sound("hatch")
    S.fx:Burst("sparkle", W / 2, GROUND + 50, 14, {speed = 110, size = 16, life = 1, gravity = 40, add = true, color = {1, 0.9, 0.6}})
    flash(0.9, function()
        S.egg:Hide()
        local a = S.actor
        a.x, a.facing = W / 2, 1
        a:SetSheet("baby")
        a:SetPose("happy", true)
        a:Do("pop")
        a:SetShown(true)
        S.tw:Add(0.01, function() end, function() a:SetPose("idle") end, 0.9)
        local v = Sim.VARIANTS[p.variant or "reef"]
        if p.shiny then
            toast("A SHINY " .. v.name .. " murloc! It sparkles!", 4.5)
            S.fx:Burst("2:shiny", W / 2, GROUND + 60, 12, {speed = 100, size = 18, life = 1.4, gravity = 20})
            sound("fanfare")
        elseif v.from or v.rare then
            toast("A special " .. v.name .. " murloc!", 4)
        end
    end)
    S.tw:Add(0.01, function() end, function()
        if not p.name then Screens.AskName() end
    end, 1.5)
end

local function onEvolve(p, from, to)
    if not S.screen then return end
    local a = S.actor
    busyFor(2)
    sound("evolve")
    a:SetPose("happy")
    a:Do("hop", {hops = 2})
    S.tw:Add(0.01, function() end, function()
        S.fx:Burst("sparkle", a.x, GROUND + 50, 16, {speed = 120, size = 16, life = 1.1, gravity = 30, add = true, color = {0.6, 1, 1}})
        flash(1, function()
            a:SetSheet(Art.SheetFor(p))
            a:SetPose("happy", true)
            a:Do("pop")
        end)
    end, 0.9)
    S.tw:Add(0.01, function() end, function()
        a:SetPose("idle")
        if to == "adult" then
            local f = Sim.FORMS[p.form]
            Screens.Card(nameOf(p) .. " grew up!", "It became a " .. f.name .. ".\n" .. f.blurb, nil,
                function(t) Art.Pet(t, p.form, "happy"); t:SetSize(96, 96) end)
        else
            toast(nameOf(p) .. " grew into a " .. Sim.Title(p) .. "!", 3.5)
        end
    end, 2.2)
end

local CAUSE = {illness = "It was sick for too long.", hunger = "It went hungry for too long.", ["old age"] = "It lived a full, happy life."}

function Screens.ShowGrave(p, animate)
    local a = S.actor
    S.grave:ClearAllPoints()
    S.grave:SetSize(90, 90)
    S.grave:SetPoint("BOTTOM", S.screen, "BOTTOMLEFT", W / 2, GROUND - 10)
    S.grave:Show()
    if animate then
        S.ghost:Show()
        local x0 = a.x
        S.tw:Add(3.6, function(k)
            S.ghost:ClearAllPoints()
            S.ghost:SetSize(80, 80)
            S.ghost:SetPoint("BOTTOM", S.screen, "BOTTOMLEFT", x0 + math.sin(k * 9) * 10, GROUND + 10 + k * (H * 0.55))
            S.ghost:SetAlpha(0.9 * (k < 0.15 and k / 0.15 or k > 0.7 and (1 - k) / 0.3 or 1))
        end, function() S.ghost:Hide() end)
        S.grave:SetAlpha(0)
        S.tw:Add(0.8, function(k) S.grave:SetAlpha(k) end, nil, 0.6)
    end
    local body = (p.name or "It") .. " returned to the sea after " .. ns.FormatAge(p.age) .. " as a " .. Sim.Title(p) .. ".\n" .. (CAUSE[p.cause] or "")
    S.tw:Add(0.01, function() end, function()
        Screens.Card("Farewell, " .. (p.name or "little one"), body, {{"New egg", function() Screens.NewEgg() end}},
            nil, nil)
        S.ov.onBack = nil
    end, animate and 3.8 or 0)
end

local function onDie(p)
    if not S.screen then return end
    sound("farewell")
    busyFor(4)
    Screens.ShowGrave(p, true)
end

function Screens.NewEgg()
    local db = ns.db
    local old = db.pet
    if old and old.stage == "dead" and not old.remembered then
        old.remembered = true
        table.insert(db.memorial, Sim.Memorial(old))
        while #db.memorial > 50 do table.remove(db.memorial, 1) end
        db.stats.raised = db.stats.raised + 1
    end
    db.gen = (db.gen or 0) + 1
    local parents = {}
    if old and old.traits then parents[#parents + 1] = old.traits end
    if old and old.mate and old.mate.traits then parents[#parents + 1] = old.mate.traits end
    -- Colour: a pair makes the egg's colour together; otherwise you choose
    -- again from the starter eggs (plus the old murloc's own colour).
    local variant
    if old and old.mate then variant = Sim.EggVariant(old.variant, old.mate.variant) end
    db.pet = Sim.New(db.gen, old and (old.form == "oracle" or old.form == "secret"), parents, variant)
    local p = db.pet
    if not variant then
        p.picking = true
        local list = {}
        for _, k in ipairs(Sim.STARTERS) do list[#list + 1] = k end
        if old and old.variant and not Sim.VARIANTS[old.variant].starter then list[#list + 1] = old.variant end
        p.pickFrom = list
    end
    resetOverlay()
    S.ov:Hide()
    S.grave:Hide()
    S.actor:SetShown(false)
    if variant then
        local v = Sim.VARIANTS[variant]
        local special = v.from or v.rare
        -- the pair lays a spare too: hatch it later or gift it to a friend
        db.eggs = db.eggs or {}
        if #db.eggs < 6 then db.eggs[#db.eggs + 1] = variant end
        toast((special and "A special " or "A ") .. v.name .. " egg washed ashore! A spare is in your egg basket.", 4.5, true)
        if special then sound("fanfare") end
    else
        toast("New eggs washed ashore! Choose one.", 3, true)
    end
end

---------------------------------------------------------------- friends
local function petIcon(f)
    return function(t)
        if f.sheet and f.sheet ~= "" and f.sheet ~= "egg" and f.sheet ~= "dead" then Art.Pet(t, f.sheet, "happy")
        else Art.Item(t, "egg") end
        t:SetSize(84, 84)
    end
end

function Screens.Friend(f)
    local tr = {}
    for _, k in ipairs(f.traits or {}) do tr[#tr + 1] = Sim.TRAITS[k].name end
    local body = f.title .. ", generation " .. f.gen .. (#tr > 0 and ("\n" .. table.concat(tr, ", ")) or "")
        .. (f.mated and "\nHas a partner" or "")
    local back = function() Screens.Status(Screens.PageIndex("Friends")) end
    Screens.Card(f.petName .. " (" .. f.owner .. ")", body, {
        {"Wave", function()
            ns.Net.Wave(f)
            Screens.CloseOverlay()
            S.actor.facing = 1
            Screens.Perform("wave", function() end)
            toast("You waved at " .. f.owner .. "'s " .. f.petName .. ".")
        end},
        {"Gift (5)", function()
            local ok, why = ns.Net.Gift(f)
            Screens.CloseOverlay()
            toast(ok and ("You sent " .. f.petName .. " a Coral Candy!") or why)
        end},
        {"More", function()
            Screens.Card(f.petName .. " (" .. f.owner .. ")", "Race your murlocs, or pair two adults so future eggs inherit from both.", {
                {"Race", function()
                    local ok, why = ns.Net.Race(f)
                    Screens.CloseOverlay()
                    toast(ok and ("Challenge sent to " .. f.owner .. "...") or why, 3)
                end},
                {"Pair up", function()
                    local ok, why = ns.Net.Pair(f)
                    Screens.CloseOverlay()
                    toast(ok and ("Asked " .. f.owner .. "...") or why, 3)
                end},
                {"More", function() Screens.FriendMore(f) end},
            }, petIcon(f), back)
        end},
    }, petIcon(f), back)
end

-- Third page of a friend's card: fish together, or gift a spare egg.
function Screens.FriendMore(f)
    local back = function() Screens.Status(Screens.PageIndex("Friends")) end
    Screens.Card(f.petName .. " (" .. f.owner .. ")", "Haul a fishing net together, or send a spare egg from your basket ("
        .. #ns.db.eggs .. " in it).", {
        {"Net haul", function()
            local ok, why = ns.Net.Haul(f)
            Screens.CloseOverlay()
            toast(ok and ("Asked " .. f.owner .. " to fish with you...") or why, 3)
        end},
        {"Gift egg", function()
            if #ns.db.eggs == 0 then toast("Your egg basket is empty.", 2.5) return end
            local rows, seen = {}, {}
            for _, key in ipairs(ns.db.eggs) do
                if not seen[key] then
                    seen[key] = true
                    local v = Sim.VARIANTS[key]
                    rows[#rows + 1] = {label = v.name .. " egg", sub = "Send it to " .. f.owner,
                        icon = function(t)
                            Art.EggSkin(t, "egg")
                            local c = v.tint or {0.45, 0.85, 0.6}
                            t:SetVertexColor(c[1], c[2], c[3], 1)
                        end,
                        pick = function()
                            local ok, why = ns.Net.GiftEgg(f, key)
                            Screens.CloseOverlay()
                            toast(ok and ("You sent " .. f.owner .. " a " .. v.name .. " egg!") or why, 3)
                        end}
                end
            end
            Screens.List("Gift an egg", rows, back)
        end},
        {"Back", function() Screens.Friend(f) end},
    }, petIcon(f), back)
end

function Screens.ShowInvite()
    local inv = ns.Net.pending
    if not inv or S.game then return end
    if S.ov:IsShown() and (S.ov.mode == "name" or pet().stage == "dead") then return end
    local f = ns.Net.friends[inv.from] or {owner = inv.from, petName = "?", sheet = "warrior"}
    local text = inv.kind == "race" and (inv.from .. "'s " .. f.petName .. " challenges you to a race!")
        or inv.kind == "haul" and (inv.from .. "'s " .. f.petName .. " wants to haul a fishing net with you. Catch 30 fish together!")
        or (inv.from .. " wants to pair their " .. f.petName .. " with your murloc. Future eggs inherit from both.")
    Screens.Card(inv.kind == "race" and "A race!" or inv.kind == "haul" and "Net haul!" or "Pair up?", text, {
        {inv.kind == "race" and "Race!" or inv.kind == "haul" and "Let's go!" or "Yes", function() Screens.CloseOverlay(); ns.Net.Answer(true) end},
        {"No thanks", function() Screens.CloseOverlay(); ns.Net.Answer(false) end},
    }, petIcon(f))
end

-- A friend's murloc pops in from the right, waves and leaves.
function Screens.Visit(f, kind)
    if not S.screen or not Device.frame:IsShown() or S.game or S.visit then return end
    local v = S.visitor
    if not f.sheet or f.sheet == "" or f.sheet == "egg" or f.sheet == "dead" then return end
    v:SetSheet(f.sheet)
    v:SetHat(f.hat)
    v:SetTint(f.sheet ~= "secret" and Sim.Tint(f.variant) or nil, f.sheet ~= "secret" and Sim.Mark(f.variant) or nil)
    v.speed = nil
    v.x, v.facing = W + 40, -1
    v:SetPose("idle", true)
    v:SetShown(true)
    v:WalkTo(W * 0.76, true)
    S.visit = {state = "in", f = f, t = 0}
    -- make room: our murloc steps to the left half to meet the guest
    local a = S.actor
    if Sim.Awake(pet()) and not busy() and a.x > W * 0.4 then a:WalkTo(W * 0.32) end
end

function Screens.UpdateVisit(dt)
    local v, st = S.visitor, S.visit
    st.t = st.t + dt
    if st.state == "in" and v.mode == "idle" then
        st.state, st.t = "wave", 0
        v.facing = -1
        v:Do("wave", {dur = 2})
        toast(st.f.owner .. "'s " .. st.f.petName .. " says hi!", 3)
        if Sim.Awake(pet()) and not busy() then S.actor.facing = 1; Screens.Perform("wave", function() end) end
    elseif st.state == "wave" and v.mode == "idle" then
        st.state = "out"
        v.facing = 1
        v:WalkTo(W + 60, true)
    elseif st.state == "out" and v.mode == "idle" then
        v:SetShown(false)
        S.visit = nil
    end
end

-- Race: both murlocs run to the flag in the middle; the times come from Net.RaceTimes.
function Screens.Race(f, mine, theirs)
    if not S.screen then return end
    if not Device.frame:IsShown() then Device.Show() end
    if S.game then ns.Games.Stop() end
    Screens.CloseOverlay()
    local a, v = S.actor, S.visitor
    S.visit = nil
    S.game = {key = "race"}
    v:SetSheet(f.sheet ~= "" and f.sheet or "warrior")
    v:SetHat(f.hat)
    v:SetTint(v.sheet ~= "secret" and Sim.Tint(f.variant) or nil, v.sheet ~= "secret" and Sim.Mark(f.variant) or nil)
    -- They start at opposite edges and race to the flag in the middle, so
    -- the two runners never hide each other.
    local mid = W * 0.5
    local start, finish = W * 0.08, mid - 30
    local vstart, vfinish = W * 0.92, mid + 30
    a.x, v.x, a.facing, v.facing = start, vstart, 1, -1
    a:Do("idle"); v:Do("idle")
    a:SetPose("idle"); v:SetPose("idle", true)
    v:SetShown(true)
    S.flag:ClearAllPoints()
    S.flag:SetPoint("BOTTOM", S.screen, "BOTTOMLEFT", mid, GROUND + 22)
    S.flag:Show()
    toast("Ready...", 1)
    sound("start")
    S.tw:Add(0.01, function() end, function() toast("Go!", 1) end, 1.2)
    S.tw:Add(0.01, function() end, function()
        a.speed, v.speed = (finish - start) / mine, (vstart - vfinish) / theirs
        a:WalkTo(finish, true); v:WalkTo(vfinish, true)
    end, 1.4)
    S.tw:Add(0.01, function() end, function()
        a.speed, v.speed = nil, nil
        S.flag:Hide()
        local won = mine < theirs
        local p = pet()
        S.game = nil
        if won then
            ns.AddShells(10)
            ns.Awards.Bump("racesWon")
            cheer(3)
            sound("win")
        else
            a:SetPose("sad")
            sound("lose")
        end
        Screens.Card(won and "You win the race!" or (f.petName .. " wins!"),
            string.format("%s: %.1fs\n%s: %.1fs%s", nameOf(p), mine, f.petName, theirs, won and "\n+10 shells" or ""),
            {{"OK", function() Screens.CloseOverlay() end}}, function(t) Art.Icon(t, "race") end, function()
                a:SetPose("idle")
                v:WalkTo(W + 60, true)
                S.visit = {state = "out", f = f, t = 0}
            end)
    end, 1.4 + math.max(mine, theirs) + 0.4)
end

---------------------------------------------------------------- first-run tour
local TOUR = {
    {"feed", "Feed", "Meals fill the hunger hearts. Snacks fill the happy hearts but add weight. Food you buy shows up here too."},
    {"lights", "Lights", "When your murloc falls asleep, turn the lights off or it can't rest."},
    {"play", "Play", "Mini-games make it happy and earn shells. Older murlocs can learn tricks here too."},
    {"medicine", "Medicine", "A skull bubble means it's sick. One or two doses fix it."},
    {"clean", "Clean", "Wash the poop away before it makes your murloc sick. You can also click a poop."},
    {"status", "Status", "Hearts, age, traits, the album, achievements, friends, hats, the shop and the hall of memories."},
    {"scold", "Discipline", "Sometimes it calls for nothing or refuses food. Scold it then, never when it really needs you."},
    {"attention", "Attention", "This conch glows when it needs you. Ignored for 10 minutes, a call becomes a care mistake. In combat, dungeons or AFK it waits."},
}

function Screens.Tour(i)
    local step = TOUR[i]
    if not step then
        ns.db.toured = true
        Device.Select(nil)
        Screens.CloseOverlay()
        toast("Have fun! The gear in the corner opens settings.", 3.5)
        return
    end
    Device.Select(step[1])
    Screens.Card(step[2] .. "  (" .. i .. "/" .. #TOUR .. ")", step[3], {
        {"Skip", function() Screens.Tour(#TOUR + 1) end},
        {i < #TOUR and "Next" or "Done", function() Screens.Tour(i + 1) end},
    }, function(t) Art.Icon(t, step[1]) end)
    S.ov.cursor = 2
end

---------------------------------------------------------------- input routing
function Screens.Icon(key)
    local p = pet()
    ns.Log("icon", key)
    if S.game then ns.Games.Stop() end
    if S.ov:IsShown() and (S.ov.mode == "name" or (p.stage == "dead" and S.ov.mode == "card")) then return end
    Screens.CloseOverlay()
    if busy() and (key == "medicine" or key == "clean" or key == "scold") then
        S.queued = key -- runs as soon as the current little scene ends
        return
    end
    if p.stage == "dead" then return end
    if p.stage == "egg" and key ~= "status" then toast("Wait for the egg to hatch. Click it to keep it warm!") return end
    if key == "feed" then Screens.OpenFeed()
    elseif key == "lights" then Screens.Lights()
    elseif key == "play" then Screens.OpenPlay()
    elseif key == "medicine" then Screens.Medicine()
    elseif key == "clean" then Screens.Clean()
    elseif key == "status" then Screens.Status(1)
    elseif key == "scold" then Screens.Scold()
    elseif key == "attention" then Screens.Attention() end
end

-- Escape: back out of a menu or quit a game first; only when nothing is
-- open does it fall through and close the device. Returns true if used.
function Screens.Escape()
    if not S.screen then return false end
    if S.game then
        if S.game.key ~= "race" then ns.Games.Stop() end
        return true
    end
    local ov = S.ov
    if ov:IsShown() then
        -- naming and the farewell card need an answer; keep them open
        if ov.mode == "name" or (ov.mode == "card" and pet().stage == "dead") then return true end
        sound("tap")
        Screens.CloseOverlay()
        return true
    end
    return false
end

function Screens.Button(letter)
    if S.game then ns.Games.Button(letter) return end
    local ov = S.ov
    if ov:IsShown() then
        if letter == "C" then
            if ov.mode == "name" or ov.mode == "card" and pet().stage == "dead" then return end
            Screens.CloseOverlay()
        elseif ov.mode == "list" then
            local n = #ov.list
            if letter == "A" then
                ov.cursor = (ov.cursor or 0) % n + 1
                if ov.cursor > ov.offset + ROWS then ov.offset = ov.cursor - ROWS end
                if ov.cursor <= ov.offset then ov.offset = ov.cursor - 1 end
                Screens.PaintRows()
            elseif letter == "B" then
                Screens.PickRow(ov.cursor or 1)
            end
        elseif ov.mode == "status" then
            if letter == "A" or letter == "B" then Screens.Status((ov.page or 1) % #Screens.PAGES + 1) end
        elseif ov.mode == "card" or ov.mode == "name" then
            local visible = {}
            for _, b in ipairs(ov.btns) do if b:IsShown() then visible[#visible + 1] = b end end
            if letter == "A" then ov.cursor = (ov.cursor or 0) % math.max(1, #visible) + 1
            elseif letter == "B" then
                local b = visible[ov.cursor or 1]
                if b and b.fn then b.fn() end
            end
        end
        return
    end
    if letter == "A" then Device.SelectNext()
    elseif letter == "B" then if Device.sel then Device.Activate(Device.sel) else Device.SelectNext() end
    elseif letter == "C" then Device.Select(nil) end
end

---------------------------------------------------------------- setup
function Screens.Create()
    local screen = Device.screen
    S.screen = screen
    W, H = screen:GetWidth(), screen:GetHeight()
    Screens.W, Screens.H, Screens.GROUND, Screens.PET_SIZE = W, H, GROUND, PET_SIZE
    buildWorld(screen)
    S.ov = buildOverlay(screen)
    Screens.BuildHome(screen)
    Screens.ApplyTextSize()
    Screens.SetBackground(ns.db.settings.bg or "shore")
    S.actor.x = W / 2
    local p = pet()
    if p.stage == "dead" then Screens.ShowGrave(p, false)
    elseif p.stage ~= "egg" and not p.name then Screens.AskName() end

    ns.On("HATCH", onHatch)
    ns.On("EVOLVE", onEvolve)
    ns.On("DIE", onDie)
    ns.On("POOP", function(p2, n)
        local d = p2.poops[n]
        if d and S.screen then
            S.fx:Burst("puff", d.x * W, GROUND + 6, 5, {speed = 30, size = 14, life = 0.6, gravity = 0, color = {0.85, 0.8, 0.7}})
            sound("plop")
        end
    end)
    ns.On("SLEEP", function(p2)
        toast(nameOf(p2) .. " fell asleep. Turn off the lights!", 3.5)
        S.actor:SetPose("sleep"); S.actor:Do("sleep")
    end)
    ns.On("WAKE", function(p2)
        toast(nameOf(p2) .. " woke up!")
        S.actor:SetPose("happy")
        S.actor:Do("hop", {hops = 1, done = function() S.actor:SetPose("idle") end})
    end)
    ns.On("SICK", function(p2, why)
        if why == "dirty" then toast(nameOf(p2) .. " got sick from the mess! Give medicine.", 3.5) end
    end)
    ns.On("FAKE", function(p2) toast(nameOf(p2) .. " is calling... but does it need anything?", 3) end)
    ns.On("MISTAKE", function(p2, k) toast("Care mistake: " .. nameOf(p2) .. " " .. Sim.CALLS[k].text .. " for too long.", 4) end)
    ns.On("ELDER", function(p2) toast(nameOf(p2) .. " is getting old. Cherish it.", 4) end)
    ns.On("WISH", function(p2)
        local w = p2.wish
        local what = w.kind == "food" and Sim.FOOD[w.key].name or ("a game of " .. ns.Games.NAME[w.key])
        toast(nameOf(p2) .. " wishes for " .. what .. "!", 4)
        if ns.db.settings.chatAlerts and not ns.Device.frame:IsShown() then
            ns.Print(nameOf(p2) .. " wishes for " .. what .. "! |cffaaaaaa(30 minutes, /murloc)|r")
        end
        sound("good")
    end)
    ns.On("WISH_END", function(p2, ok) if not ok then toast("The wish passed. Maybe next time.") end end)
    ns.On("SOUVENIR", function(bg)
        toast("Souvenir! New home: " .. bg.name, 4)
        if Sim.Awake(pet()) then S.actor:SetPose("surprised"); S.tw:Add(0.01, function() end, function() cheer(2) end, 0.8) end
    end)
    ns.On("MATED", function(p2)
        toast(nameOf(p2) .. " found a partner!", 4)
        S.fx:Burst("heart", S.actor.x, GROUND + PET_SIZE * 0.6, 10, {speed = 70, size = 14, life = 1.3, gravity = -10, lift = 30})
    end)
    ns.On("AWARD", function(a) toast("Achievement: " .. a.name .. "!", 3.5) end)
    ns.On("VISIT", function(f, kind) Screens.Visit(f, kind) end)
    ns.On("INVITE", function() if Device.frame:IsShown() then Screens.ShowInvite() end end)
    ns.On("DEVICE_SHOWN", function() if ns.Net.pending then Screens.ShowInvite() end end)
end
