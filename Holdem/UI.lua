-- UI: the lobby and the poker table window, with animations.

local ADDON_NAME, ns = ...
local Cards, Engine = ns.Cards, ns.Engine

local UI = {}
ns.UI = UI

local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
local BACKDROP = BackdropTemplateMixin and "BackdropTemplate" or nil
local WHITE = "Interface\\Buttons\\WHITE8X8"
local FONT = STANDARD_TEXT_FONT

-- Table themes. "tavern" is the original look; the others use Codex art in
-- Media\themes\<id>\ (table, control bar and pre-tinted buttons).
-- log = { left, bottom, height, width } of the event log, fitted inside the
-- dark panel of that theme's console art.
UI.THEMES = {
    { id = "tavern",   name = "Tavern",            log = { 20, 16, 108, 270 } },
    { id = "horde",    name = "Orcish war table",  log = { 45, 24, 74, 227 } },
    { id = "alliance", name = "Royal human table", log = { 49, 21, 94, 249 } },
    { id = "nightelf", name = "Moonglade table",   log = { 91, 30, 65, 237 } },
    { id = "dwarf",    name = "Forge-hall table",  log = { 55, 24, 85, 230 } },
    { id = "troll",    name = "Jungle voodoo table", log = { 70, 33, 47, 243 } },
}

local function Comma(n)
    n = tostring(math.floor(tonumber(n) or 0))
    local out = n:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
UI.Comma = Comma

-- A chip amount on the table: plain chips, or in big blinds when the
-- player asked for that ("12.5 BB").
local function Amt(n)
    local bb = UI.bbNow
    if UI.db and UI.db.showBB and bb and bb > 0 then
        local x = (tonumber(n) or 0) / bb
        if x == math.floor(x) then return Comma(x) .. " BB" end
        return ("%.1f BB"):format(x)
    end
    return Comma(n)
end
UI.Amt = Amt

-- The card atlas in use: the classic deck, or the four-colour one.
local function CardsTex()
    return MEDIA .. ((UI.db and UI.db.fourColor) and "cards4.blp" or "cards.blp")
end
UI.CardsTex = CardsTex

local function SetBackdrop(f, bg, edge, edgeSize)
    if not f.SetBackdrop then return end
    f:SetBackdrop({
        bgFile = WHITE,
        edgeFile = edge or "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = edgeSize or 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
end

local function Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 80, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Label(parent, text, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    fs:SetText(text or "")
    return fs
end

local function Text(parent, size, flags, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FONT, size, flags or "")
    fs:SetTextColor(r or 1, g or 1, b or 1)
    return fs
end

local function EditBox(parent, width, numeric)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(width or 60, 20)
    e:SetAutoFocus(false)
    if numeric then e:SetNumeric(true) end
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnEnterPressed", e.ClearFocus)
    return e
end

-- Big action button: Media\btn_<colour>.blp, or the theme's own plates.
local allButtons = {}
local function ActionButton(parent, text, w, h, r, g, b, onClick, colorKey)
    local btn = CreateFrame("Button", nil, parent)
    btn.tint, btn.colorKey = { r, g, b }, colorKey or "gray"
    allButtons[#allButtons + 1] = btn
    btn:SetSize(w, h)
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(MEDIA .. "btn_" .. btn.colorKey .. ".blp")
    btn.bg = bg
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    btn.hl = hl
    hl:SetAllPoints()
    hl:SetTexture(MEDIA .. "btn_" .. btn.colorKey .. ".blp")
    hl:SetBlendMode("ADD")
    hl:SetVertexColor(0.25, 0.25, 0.25)
    btn.label = Text(btn, h >= 36 and 15 or 11, "OUTLINE")
    btn.label:SetShadowOffset(1, -1)
    btn.label:SetShadowColor(0, 0, 0, 1)
    btn.label:SetPoint("CENTER", 0, 1)
    btn.label:SetText(text)
    btn:SetScript("OnMouseDown", function() btn.label:SetPoint("CENTER", 1, 0) end)
    btn:SetScript("OnMouseUp", function() btn.label:SetPoint("CENTER", 0, 1) end)
    -- A click aimed at a button that was there a moment ago (the pre-action
    -- row sits in the same place) must not land on Fold, Call or Raise.
    btn:SetScript("OnClick", function(...)
        if GetTime() - (UI.actShownAt or -10) < 0.5 then return end
        return onClick(...)
    end)
    function btn:SetLabel(t) self.label:SetText(t) end
    -- theme nil = the plain tinted button; otherwise that theme's painted plate.
    function btn:SetTheme(theme)
        local tex = theme and (MEDIA .. "themes\\" .. theme .. "\\btn_" .. self.colorKey .. ".blp") or (MEDIA .. "btn_" .. self.colorKey .. ".blp")
        self.bg:SetTexture(tex)
        self.hl:SetTexture(tex)
    end
    return btn
end

local function CircleMask(parent, tex)
    if not parent.CreateMaskTexture then return end
    local ok = pcall(function()
        local m = parent:CreateMaskTexture()
        m:SetTexture(MEDIA .. "circlemask.blp", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(tex)
        tex:AddMaskTexture(m)
    end)
    return ok
end

---------------------------------------------------------------------------
-- Tweens: tiny animation engine driven by one OnUpdate
---------------------------------------------------------------------------

local tweens = {}
local animator = CreateFrame("Frame")
animator:Hide()
local EASE = {
    out = function(p) return 1 - (1 - p) * (1 - p) end,
    inOut = function(p) return p < 0.5 and 2 * p * p or 1 - (-2 * p + 2) ^ 2 / 2 end,
    -- pulls back a little first, for wind-ups
    back = function(p) local s = 1.4 return (s + 1) * p ^ 3 - s * p * p end,
    linear = function(p) return p end,
}
animator:SetScript("OnUpdate", function(self, elapsed)
    for i = #tweens, 1, -1 do
        local tw = tweens[i]
        if tw.delay > 0 then
            tw.delay = tw.delay - elapsed
            if tw.delay <= 0 and tw.start then tw.start() end
        else
            tw.t = tw.t + elapsed
            local p = math.min(1, tw.t / tw.dur)
            tw.fn(tw.ease(p))
            if p >= 1 then
                table.remove(tweens, i)
                if tw.done then tw.done() end
            end
        end
    end
    if #tweens == 0 then self:Hide() end
end)

local function Tween(dur, fn, done, delay, start, ease)
    local tw = { dur = dur, fn = fn, done = done, t = 0, delay = delay or 0, start = start,
                 ease = EASE[ease or "out"] or EASE.out }
    if tw.delay <= 0 and start then start() end
    tweens[#tweens + 1] = tw
    animator:Show()
end
UI.Tween = Tween

---------------------------------------------------------------------------
-- Sounds (original effects in Sounds\, played on the SFX channel)
---------------------------------------------------------------------------

local SOUNDS = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Sounds\\"
local function Sound(name, delay)
    if not PlaySoundFile or (UI.db and UI.db.sound == false) then return end
    local function play() PlaySoundFile(SOUNDS .. name .. ".ogg", "SFX") end
    if delay and delay > 0 then C_Timer.After(delay, play) else play() end
end
UI.Sound = Sound

---------------------------------------------------------------------------
-- Cards
---------------------------------------------------------------------------

-- Card art lives in Media: cards.blp is a 13 x 4 atlas of 156x220 cells
-- (ranks across, suits s h d c down); the backs are faction themed.
local function BackTexture()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return MEDIA .. (faction == "Horde" and "cardback_horde.blp" or "cardback_alliance.blp")
end

local function CardCoords(card)
    local r = Cards.RANKS:find(card:sub(1, 1), 1, true) - 1
    local s = Cards.SUITS:find(card:sub(2, 2), 1, true) - 1
    return r * 156 / 2048, (r + 1) * 156 / 2048, s * 220 / 1024, (s + 1) * 220 / 1024
end
UI.CardCoords, UI.BackTexture = CardCoords, BackTexture

local FLIP_HALF = 0.24  -- seconds for each half of a card turning over

local function CreateCard(parent, w, h)
    local c = CreateFrame("Frame", nil, parent)
    c:SetSize(w, h)
    c.w, c.h = w, h
    c.tex = c:CreateTexture(nil, "ARTWORK")
    c.tex:SetAllPoints()
    c.shown = nil

    function c:SetFace(card)
        self.shown = card
        if not card then self:Hide() return end
        self:Show()
        if card == "back" then
            self.tex:SetTexture(BackTexture())
            self.tex:SetTexCoord(0, 234 / 256, 0, 330 / 512)
        else
            self.tex:SetTexture(CardsTex())
            self.tex:SetTexCoord(CardCoords(card))
        end
    end

    -- Shows a card, turning it over if it changes. A card that is not on
    -- the table yet stays hidden for delay seconds, then lies face down for
    -- hold seconds before it turns.
    function c:FlipTo(card, delay, hold)
        if self.target == card then return end
        self.target = card
        if not card then self:SetFace(nil) return end
        local w, gen = self.w, self.gen
        if self.shown == nil and card == "back" and (delay or 0) <= 0 then
            self:SetFace("back")
            return
        end
        local function turn()
            if self.gen ~= gen then return end
            if self.target == "back" then self:SetFace("back") return end
            Sound("card_flip")
            Tween(FLIP_HALF, function(p)
                if self.gen == gen then self:SetWidth(math.max(0.5, w * (1 - p))) end
            end, function()
                if self.gen ~= gen then return end
                self:SetFace(self.target)
                Tween(FLIP_HALF, function(p)
                    if self.gen == gen then
                        self:SetWidth(math.max(0.5, w * p))
                    end
                end, nil, 0, nil, "out")
            end, 0, nil, "inOut")
        end
        local function appear()
            if self.gen ~= gen then return end
            if self.shown == nil then self:SetFace("back") end
            if (hold or 0) > 0 then C_Timer.After(hold, turn) else turn() end
        end
        if (delay or 0) > 0 then
            if self.shown == nil then self:Hide() end
            C_Timer.After(delay, appear)
        else
            appear()
        end
    end

    c.gen = 0
    function c:Reset()
        self.gen = self.gen + 1
        self:SetAlpha(1)
        self.target, self.shown = nil, nil
        self:SetWidth(self.w)
        self:Hide()
    end
    c:Hide()
    return c
end

---------------------------------------------------------------------------
-- Flying sprites (chips and dealt cards)
---------------------------------------------------------------------------

-- Fly(parent, kind, x1, y1, x2, y2, opts)
--   opts.dur      flight time
--   opts.delay    wait before it appears
--   opts.windup   seconds spent lifting and drawing back before the throw
--   opts.arc      height of the arc in pixels
--   opts.launch   sound name played as it leaves
--   opts.land     sound name played as it lands
--   opts.done     called after it lands
local spritePool = {}
local SIZES = { chip = { 30, 30 }, card = { 34, 47 } }
local function Fly(parent, kind, x1, y1, x2, y2, opts)
    opts = opts or {}
    local sp
    for _, s in ipairs(spritePool) do
        if not s.busy and s.kind == kind then sp = s break end
    end
    if not sp then
        sp = CreateFrame("Frame", nil, parent)
        sp:SetFrameStrata("DIALOG")
        sp.kind = kind
        sp.tex = sp:CreateTexture(nil, "OVERLAY")
        sp.tex:SetAllPoints()
        if kind == "chip" then
            sp.tex:SetTexture(MEDIA .. "chip_stack.blp")
        else
            sp.tex:SetTexture(BackTexture())
            sp.tex:SetTexCoord(0, 234 / 256, 0, 330 / 512)
        end
        spritePool[#spritePool + 1] = sp
    end
    local bw, bh = SIZES[kind][1], SIZES[kind][2]
    sp.busy = true
    sp:Hide()
    -- Everything thrown belongs to one hand: when the next hand starts
    -- (UI.animGen goes up) anything still waiting or in the air is dropped.
    local gen = UI.animGen or 0
    local function stale()
        if (UI.animGen or 0) == gen then return false end
        sp:Hide()
        sp.busy = false
        return true
    end
    local function place(x, y, scale)
        sp:ClearAllPoints()
        sp:SetSize(bw * scale, bh * scale)
        sp:SetPoint("CENTER", parent, "CENTER", x, y)
    end
    local dur, arc, windup = opts.dur or 0.5, opts.arc or 0, opts.windup or 0
    -- the wind-up draws the chips back away from the target and lifts them
    local dx, dy = x2 - x1, y2 - y1
    local len = math.max(1, math.sqrt(dx * dx + dy * dy))
    local bx, by = x1 - dx / len * 10, y1 - dy / len * 10 + 8
    local function finish()
        if stale() then return end
        if opts.land then Sound(opts.land) end
        -- a small settle on landing
        Tween(0.12, function(p) place(x2, y2, 1 + 0.12 * (1 - p)) end, function()
            sp:Hide()
            sp.busy = false
            if opts.done then opts.done() end
        end)
    end
    local function throw(sx, sy, s0)
        if stale() then return end
        if opts.launch then Sound(opts.launch) end
        Tween(dur, function(p)
            local x = sx + (x2 - sx) * p
            local y = sy + (y2 - sy) * p + arc * math.sin(math.pi * p)
            place(x, y, s0 + (1 - s0) * p + 0.18 * math.sin(math.pi * p))
        end, finish, 0, nil, "inOut")
    end
    local function begin()
        if stale() then return end
        sp:Show()
        if windup > 0 then
            Tween(windup, function(p)
                place(x1 + (bx - x1) * p, y1 + (by - y1) * p, 1 + 0.25 * p)
            end, function() throw(bx, by, 1.25) end, 0, nil, "out")
        else
            throw(x1, y1, 1)
        end
    end
    place(x1, y1, 1)
    if opts.delay and opts.delay > 0 then
        C_Timer.After(opts.delay, begin)
    else
        begin()
    end
    return windup + dur + 0.12
end

---------------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------------

function UI.Create(session, db)
    UI.session, UI.db = session, db

    local f = CreateFrame("Frame", "HoldemFrame", UIParent, BACKDROP)
    UI.frame = f
    f:SetSize(880, 640)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        db.pos = { point, rel, x, y }
    end)
    if db.pos then
        f:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
    else
        f:SetPoint("CENTER")
    end
    SetBackdrop(f, { 0.05, 0.05, 0.07, 1 }, "Interface\\DialogFrame\\UI-DialogBox-Border", 24)
    f:Hide()
    tinsert(UISpecialFrames, "HoldemFrame")    -- Escape closes it

    -- Wood room behind the table.
    local wood = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    wood:SetTexture(MEDIA .. "stone.blp")
    wood:SetPoint("TOPLEFT", 8, -8)
    wood:SetPoint("BOTTOMRIGHT", -8, 134)
    UI.wood = wood
    -- Dark console along the bottom.
    local console = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    console:SetTexture(WHITE)
    console:SetVertexColor(0.07, 0.07, 0.08, 1)
    if CreateColor then
        pcall(console.SetGradient, console, "VERTICAL", CreateColor(0.03, 0.03, 0.04, 1), CreateColor(0.13, 0.13, 0.15, 1))
    end
    console:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 8, 134)
    console:SetPoint("BOTTOMRIGHT", -8, 8)
    UI.consoleFlat = console
    local consoleArt = f:CreateTexture(nil, "BACKGROUND", nil, 3)
    consoleArt:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 8, 134)
    consoleArt:SetPoint("BOTTOMRIGHT", -8, 8)
    consoleArt:Hide()
    UI.consoleArt = consoleArt

    local titleBg = CreateFrame("Frame", nil, f)
    titleBg:SetSize(320, 44)
    titleBg:SetPoint("TOP", 0, -2)
    local tt = titleBg:CreateTexture(nil, "ARTWORK")
    tt:SetAllPoints()
    tt:SetTexture(MEDIA .. "title.blp")
    f.title = Text(titleBg, 16, "", 1, 0.84, 0.4)
    f.title:SetFont("Fonts\\MORPHEUS.TTF", 17, "")
    f.title:SetShadowOffset(1, -1)
    f.title:SetPoint("CENTER", 0, 0)
    f.title:SetText("Hold'em")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    UI.CreateLobby(f)
    UI.CreateTable(f)
    UI.CreateResizeGrip(f)
    UI.CreateHistory(f)

    -- Event log, bottom left of the console.
    local log = CreateFrame("ScrollingMessageFrame", nil, f)
    UI.logFrame = log
    log:SetPoint("BOTTOMLEFT", 20, 16)
    local logBg = log:CreateTexture(nil, "BACKGROUND")
    logBg:SetPoint("TOPLEFT", -6, 4)
    logBg:SetPoint("BOTTOMRIGHT", 6, -4)
    logBg:SetColorTexture(0, 0, 0, 0.55)
    log:SetSize(270, 108)
    log:SetFontObject(GameFontHighlightSmall)
    log:SetJustifyH("LEFT")
    log:SetFading(false)
    log:SetMaxLines(60)
    log:EnableMouseWheel(true)
    log:SetScript("OnMouseWheel", function(self, d) if d > 0 then self:ScrollUp() else self:ScrollDown() end end)
    UI.loggedCount = 0

    UI.CreateChrome(f)
    UI.ApplyTheme(db.theme or "tavern")
    UI.SetScale(db.scale or 1)
    UI.CreateMinimapButton()
    pcall(UI.RegisterOptions)

    f:SetScript("OnUpdate", function(_, elapsed)
        UI.tick = (UI.tick or 0) + elapsed
        if UI.tick > 0.1 then UI.tick = 0 UI.UpdateTimer() end
    end)
    f:SetScript("OnShow", function()
        if not session.host then session:FindTables() end
        UI.Refresh()
    end)
end

-- shared: the style came from the table, so it is not saved as your own
function UI.ApplyTheme(id, shared)
    local theme
    for _, t in ipairs(UI.THEMES) do if t.id == id then theme = t end end
    theme = theme or UI.THEMES[1]
    UI.themeId = theme.id
    if not shared then UI.db.theme = theme.id end
    local art = theme.id ~= "tavern" and theme.id or nil
    if UI.tableTex then
        UI.tableTex:SetTexture(art and (MEDIA .. "themes\\" .. art .. "\\table.blp") or (MEDIA .. "table.blp"))
    end
    if UI.wood then
        UI.wood:SetTexture(art and (MEDIA .. "themes\\" .. art .. "\\room.blp") or (MEDIA .. "stone.blp"))
    end
    if art then
        UI.consoleArt:SetTexture(MEDIA .. "themes\\" .. art .. "\\console.blp")
        UI.consoleArt:Show()
    else
        UI.consoleArt:Hide()
    end
    for _, b in ipairs(allButtons) do b:SetTheme(art) end
    if UI.logFrame then
        UI.logFrame:ClearAllPoints()
        UI.logFrame:SetPoint("BOTTOMLEFT", UI.frame, "BOTTOMLEFT", theme.log[1], theme.log[2])
        UI.logFrame:SetSize(theme.log[4], theme.log[3])
    end
end

function UI.Toggle()
    if UI.frame:IsShown() then UI.frame:Hide() else UI.frame:Show() end
end

---------------------------------------------------------------------------
-- Lobby: the "Royal card room" (Codex art in Media\lobby). It covers the
-- whole window; positions below are pixels on the 880x640 background.
---------------------------------------------------------------------------

local LOBBY = MEDIA .. "lobby\\"
local HEADING_FONT = "Fonts\\MORPHEUS.TTF"
local ICON = { chips = 1, small = 2, big = 3, chair = 4, timer = 5, cards = 6, refresh = 7, close = 8 }

-- UI icons (Media\lobby\uiicons.blp, same 4 x 2 layout as the lobby icons).
local UICON = { sound = 1, mute = 2, swap = 3, leave = 4, pause = 5, rebuy = 6, guild = 7, party = 8 }

local function LobbyIcon(parent, which, size)
    local t = parent:CreateTexture(nil, "ARTWORK")
    local file, i = "icons.blp", ICON[which]
    if not i then file, i = "uiicons.blp", UICON[which] end
    t:SetTexture(LOBBY .. file)
    i = i - 1
    local col, row = i % 4, math.floor(i / 4)
    t:SetTexCoord(col * 0.25, (col + 1) * 0.25, row * 0.5, (row + 1) * 0.5)
    t:SetSize(size, size)
    return t
end

local function LobbyText(parent, size, r, g, b, font)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(font or FONT, size, "")
    fs:SetTextColor(r or 1, g or 1, b or 1)
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
    return fs
end

-- Crimson plaque button with an optional icon on the left.
local function PlaqueButton(parent, text, w, h, size, icon, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    local n = b:CreateTexture(nil, "BACKGROUND")
    n:SetAllPoints()
    n:SetTexture(LOBBY .. "button.blp")
    b.bg = n
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture(LOBBY .. "button.blp")
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.25)
    b.label = LobbyText(b, size, 1, 0.86, 0.45, HEADING_FONT)
    if icon then
        b.icon = LobbyIcon(b, icon, h * 0.62)
        local inset = math.max(h * 0.42, w * 0.1 + 2)
        b.icon:SetPoint("LEFT", inset, 0)
        b.label:SetPoint("CENTER", h * 0.31, 0)
    else
        b.icon = false
        b.label:SetPoint("CENTER")
    end
    b.label:SetText(text)
    function b:SetText(t) self.label:SetText(t) end
    b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then self.bg:SetVertexColor(0.75, 0.75, 0.75) end end)
    b:SetScript("OnMouseUp", function(self) self.bg:SetVertexColor(1, 1, 1) end)
    b:SetScript("OnClick", onClick)
    -- selected: full colour; unselected: dimmed (for toggle pairs)
    function b:SetSelected(on)
        self.bg:SetVertexColor(on and 1 or 0.45, on and 1 or 0.45, on and 1 or 0.45)
        self.label:SetTextColor(on and 1 or 0.7, on and 0.86 or 0.66, on and 0.45 or 0.55)
        if self.icon then self.icon:SetDesaturated(not on) end
    end
    function b:SetActive(on)
        self:SetEnabled(on)
        self.bg:SetDesaturated(not on)
        self.label:SetTextColor(on and 1 or 0.6, on and 0.86 or 0.6, on and 0.45 or 0.6)
    end
    return b
end

local function GoldBox(parent, w, h)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(w, h)
    e:SetAutoFocus(false)
    e:SetNumeric(true)
    e:SetMaxLetters(7)
    e:SetFont(FONT, 16, "")
    e:SetTextColor(1, 0.95, 0.85)
    e:SetJustifyH("CENTER")
    e:SetTextInsets(6, 6, 0, 0)
    local bg = e:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(LOBBY .. "input.blp")
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnEnterPressed", e.ClearFocus)
    e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    return e
end

local PANEL = MEDIA .. "panel\\"

-- A painted checkbox with a label to its right. onClick(self, wanted) gets
-- the state the click asked for; the box has already switched to it.
local function CheckBox(parent, size, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.off = b:CreateTexture(nil, "ARTWORK")
    b.off:SetAllPoints()
    b.off:SetTexture(PANEL .. "checkbox.blp")
    b.off:SetTexCoord(0, 0.5, 0, 1)
    b.on = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.on:SetAllPoints()
    b.on:SetTexture(PANEL .. "checkbox.blp")
    b.on:SetTexCoord(0.5, 1, 0, 1)
    b.on:Hide()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture(PANEL .. "checkbox.blp")
    hl:SetTexCoord(0, 0.5, 0, 1)
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.35)
    b.label = Text(b, 12, "OUTLINE", 1, 0.93, 0.8)
    b.label:SetPoint("LEFT", b, "RIGHT", 5, 0)
    b.label:SetText(text or "")
    local lw = (b.label.GetStringWidth and b.label:GetStringWidth()) or 0
    if b.SetHitRectInsets then b:SetHitRectInsets(0, -(tonumber(lw) or 0) - 6, 0, 0) end
    b.checked = false
    function b:SetChecked(v)
        self.checked = v and true or false
        self.on:SetShown(self.checked)
    end
    function b:GetChecked() return self.checked end
    b:SetScript("OnClick", function(self)
        self:SetChecked(not self.checked)
        if onClick then onClick(self, self.checked) end
    end)
    return b
end

-- A painted slider: gold track, ruby knob. onChange(value, byUser).
local function ArtSlider(parent, w, onChange)
    local s = CreateFrame("Slider", nil, parent)
    s:SetSize(w, 24)
    s:SetOrientation("HORIZONTAL")
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(PANEL .. "slider_track.blp")
    track:SetPoint("LEFT", -6, 0)
    track:SetPoint("RIGHT", 6, 0)
    track:SetHeight(16)
    s:SetThumbTexture(PANEL .. "slider_knob.blp")
    local thumb = s:GetThumbTexture()
    if thumb and thumb.SetSize then thumb:SetSize(26, 26) end
    s:SetMinMaxValues(0, 1)
    s:SetValueStep(1)
    s:SetScript("OnValueChanged", function(self, v)
        if self.quiet then return end
        onChange(v, true)
    end)
    -- Set without calling onChange (for following another control).
    function s:Follow(v)
        self.quiet = true
        self:SetValue(v)
        self.quiet = false
    end
    return s
end

-- emotes2.blp: 8 x 4 cells. 1-16 reactions, 17-24 things to throw, and
-- 25-32 what each of those looks like when it lands.
local function SetEmote(tex, i)
    local col, row = (i - 1) % 8, math.floor((i - 1) / 8)
    tex:SetTexture(PANEL .. "emotes2.blp")
    tex:SetTexCoord(col / 8, (col + 1) / 8, row / 4, (row + 1) / 4)
end

-- emotes_anim.blp: the sixteen reactions as 4-frame loops, one row each.
local function SetEmoteFrame(tex, i, frame)
    tex:SetTexture(PANEL .. "emotes_anim.blp")
    tex:SetTexCoord(frame / 4, (frame + 1) / 4, (i - 1) / 16, i / 16)
end

local function Divider(parent, x1, x2, y)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexture(LOBBY .. "divider.blp")
    t:SetSize(x2 - x1, (x2 - x1) / 16)
    t:SetPoint("CENTER", parent, "TOPLEFT", (x1 + x2) / 2, -y)
    return t
end

---------------------------------------------------------------------------
-- Window chrome: table style and sound buttons, winner banner, scale,
-- minimap button.
---------------------------------------------------------------------------

function UI.CreateChrome(f)
    local session = UI.session
    -- Table style: cycles through the themes. At a table the style is
    -- shared, so the change goes through the host to everybody seated.
    local themeBtn = PlaqueButton(f, "Table style", 136, 32, 13, "swap", function()
        local cur = 1
        for i, t in ipairs(UI.THEMES) do if t.id == UI.themeId then cur = i end end
        local nxt = UI.THEMES[(cur % #UI.THEMES) + 1]
        if session.host then
            session:SetTheme(nxt.id)
        else
            UI.ApplyTheme(nxt.id)
            ns.Print("table style: " .. nxt.name)
        end
    end)
    themeBtn:SetPoint("TOPLEFT", 14, -8)
    themeBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText("Table style")
        GameTooltip:AddLine("Changes the table for everybody seated.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    themeBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.themeBtn = themeBtn

    local snd = CreateFrame("Button", nil, f)
    snd:SetSize(32, 32)
    snd:SetPoint("LEFT", themeBtn, "RIGHT", 6, 0)
    snd.icon = LobbyIcon(snd, "sound", 28)
    snd.icon:SetPoint("CENTER")
    local hl = snd:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture(MEDIA .. "circlemask.blp")
    hl:SetAllPoints()
    hl:SetBlendMode("ADD")
    hl:SetVertexColor(1, 0.85, 0.4, 0.25)
    snd:SetScript("OnClick", function() UI.SetSound(not UI.db.sound) end)
    snd:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText(UI.db.sound and "Sound on" or "Sound off")
        GameTooltip:AddLine("Click to turn the table sounds " .. (UI.db.sound and "off." or "on."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    snd:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.soundBtn = snd
    UI.SetSound(UI.db.sound ~= false)

    -- "?" opens the hand rankings.
    local help = CreateFrame("Button", nil, f)
    help:SetSize(30, 30)
    help:SetPoint("LEFT", snd, "RIGHT", 6, 0)
    local hbg = help:CreateTexture(nil, "BACKGROUND")
    hbg:SetTexture(MEDIA .. "circlemask.blp")
    hbg:SetAllPoints()
    hbg:SetVertexColor(0.12, 0.08, 0.05, 0.95)
    local hring = help:CreateTexture(nil, "BORDER")
    hring:SetTexture(MEDIA .. "circlemask.blp")
    hring:SetPoint("TOPLEFT", -2, 2)
    hring:SetPoint("BOTTOMRIGHT", 2, -2)
    hring:SetVertexColor(0.85, 0.65, 0.25, 1)
    hring:SetDrawLayer("BACKGROUND", -1)
    local q = LobbyText(help, 19, 1, 0.86, 0.45, HEADING_FONT)
    q:SetPoint("CENTER", 0, 0)
    q:SetText("?")
    local hhl = help:CreateTexture(nil, "HIGHLIGHT")
    hhl:SetTexture(MEDIA .. "circlemask.blp")
    hhl:SetAllPoints()
    hhl:SetBlendMode("ADD")
    hhl:SetVertexColor(1, 0.85, 0.4, 0.25)
    help:SetScript("OnClick", function() UI.ToggleCheatSheet() end)
    help:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText("Hand rankings")
        GameTooltip:AddLine("Which hand beats which, best first.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    help:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.helpBtn = help

    -- Gear opens the settings.
    local gear = CreateFrame("Button", nil, f)
    gear:SetSize(30, 30)
    gear:SetPoint("LEFT", help, "RIGHT", 8, 0)
    local gring = gear:CreateTexture(nil, "BACKGROUND", nil, -1)
    gring:SetTexture(MEDIA .. "circlemask.blp")
    gring:SetPoint("TOPLEFT", -2, 2)
    gring:SetPoint("BOTTOMRIGHT", 2, -2)
    gring:SetVertexColor(0.85, 0.65, 0.25, 1)
    local gbg = gear:CreateTexture(nil, "BACKGROUND")
    gbg:SetTexture(MEDIA .. "circlemask.blp")
    gbg:SetAllPoints()
    gbg:SetVertexColor(0.12, 0.08, 0.05, 0.95)
    local gi = gear:CreateTexture(nil, "ARTWORK")
    gi:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    gi:SetSize(18, 18)
    gi:SetPoint("CENTER")
    gi:SetVertexColor(1, 0.86, 0.45)
    local ghl = gear:CreateTexture(nil, "HIGHLIGHT")
    ghl:SetTexture(MEDIA .. "circlemask.blp")
    ghl:SetAllPoints()
    ghl:SetBlendMode("ADD")
    ghl:SetVertexColor(1, 0.85, 0.4, 0.25)
    gear:SetScript("OnClick", function() UI.ToggleSettings() end)
    gear:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText("Settings")
        GameTooltip:AddLine("Sound, window size, minimap button, shortcuts and more.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    gear:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.gearBtn = gear

    -- Trophy opens the player record.
    local rec = CreateFrame("Button", nil, f)
    rec:SetSize(30, 30)
    rec:SetPoint("LEFT", gear, "RIGHT", 8, 0)
    local rring = rec:CreateTexture(nil, "BACKGROUND", nil, -1)
    rring:SetTexture(MEDIA .. "circlemask.blp")
    rring:SetPoint("TOPLEFT", -2, 2)
    rring:SetPoint("BOTTOMRIGHT", 2, -2)
    rring:SetVertexColor(0.85, 0.65, 0.25, 1)
    local rbg = rec:CreateTexture(nil, "BACKGROUND")
    rbg:SetTexture(MEDIA .. "circlemask.blp")
    rbg:SetAllPoints()
    rbg:SetVertexColor(0.12, 0.08, 0.05, 0.95)
    local ri = rec:CreateTexture(nil, "ARTWORK")
    ri:SetTexture(MEDIA .. "champion.blp")
    ri:SetSize(26, 26)
    ri:SetPoint("CENTER")
    local rhl = rec:CreateTexture(nil, "HIGHLIGHT")
    rhl:SetTexture(MEDIA .. "circlemask.blp")
    rhl:SetAllPoints()
    rhl:SetBlendMode("ADD")
    rhl:SetVertexColor(1, 0.85, 0.4, 0.25)
    rec:SetScript("OnClick", function() UI.ToggleProfile() end)
    rec:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText("Player record")
        GameTooltip:AddLine("Your lifetime stats and achievements, and the guild top 10.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    rec:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.recordBtn = rec
    UI.CreateKeys(f)
end

-- Hand rankings, best first, each with an example.
UI.RANKINGS = {
    { "Royal flush", "AsKsQsJsTs", "A to 10, all one suit" },
    { "Straight flush", "9h8h7h6h5h", "Five in a row, one suit" },
    { "Four of a kind", "QsQhQdQc4s", "Four cards of one rank" },
    { "Full house", "JhJdJc8s8h", "Three of a kind and a pair" },
    { "Flush", "KdJd8d6d3d", "Five cards of one suit" },
    { "Straight", "Tc9d8h7s6c", "Five in a row, any suits" },
    { "Three of a kind", "7s7h7dKc2s", "Three cards of one rank" },
    { "Two pair", "AsAh9c9d5h", "Two different pairs" },
    { "Pair", "KhKcJs7d3c", "Two cards of one rank" },
    { "High card", "AdJc8h5s2d", "None of the above" },
}

---------------------------------------------------------------------------
-- Player record: lifetime stats, achievements, and the guild top 10
---------------------------------------------------------------------------

local function SetBadge(tex, i)
    local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
    tex:SetTexture(PANEL .. "achievements.blp")
    tex:SetTexCoord(col * 0.25, (col + 1) * 0.25, row * 0.5, (row + 1) * 0.5)
end

local function SetMedal(tex, i)
    tex:SetTexture(PANEL .. "medals.blp")
    tex:SetTexCoord((i - 1) * 0.25, i * 0.25, 0, 1)
end

UI.BOARD_ROWS = 10

function UI.RefreshProfile()
    local c = UI.profile
    if not c or not c:IsShown() then return end
    local Life, sess, life = ns.Life, UI.session, UI.session.env.life
    local mine = c.page ~= "guild"
    c.tabMine:SetSelected(mine)
    c.tabGuild:SetSelected(not mine)
    c.mine:SetShown(mine)
    c.guild:SetShown(not mine)
    if mine then
        local pct = life.hands > 0 and math.floor(life.won / life.hands * 100 + 0.5) or 0
        local values = {
            Comma(life.hands),
            Comma(life.won) .. (life.hands > 0 and ("  (" .. pct .. "%)") or ""),
            Comma(life.showdownsWon) .. " of " .. Comma(life.showdowns),
            Comma(life.biggest),
            life.bestCat > 0 and Cards.HAND_NAMES[life.bestCat] or "-",
            Comma(life.tourneyWins) .. " of " .. Comma(life.tourneys),
            Comma(life.knockouts),
        }
        for i, row in ipairs(c.stats) do row.value:SetText(values[i]) end
        c.achTitle:SetText(("Achievements  %d / %d"):format(Life.AchCount(life), #Life.ACH))
        for i, b in ipairs(c.badges) do
            local got = life.ach[Life.ACH[i].id]
            b.tex:SetDesaturated(not got)
            b.tex:SetAlpha(got and 1 or 0.35)
        end
    else
        local sort = Life.SORTS[c.sort or 1]
        c.sortBtn:SetText(sort.label)
        local list = sess:Board(sort.key, UI.BOARD_ROWS)
        c.empty:SetShown(#list == 0)
        for i, r in ipairs(c.rows) do
            local e = list[i]
            if e then
                r.medal:SetShown(i <= 3)
                r.rank:SetText(i > 3 and i or "")
                r.name:SetText(e.name)
                local me = sess:IsMe(e.name)
                r.name:SetTextColor(1, me and 0.84 or 0.95, me and 0.3 or 0.85)
                r.wins:SetText(Comma(e.tourneyWins))
                r.won:SetText(Comma(e.won))
                r.big:SetText(Comma(e.biggest))
                r:Show()
            else
                r:Hide()
            end
        end
    end
end

function UI.ToggleProfile(show)
    local c = UI.profile
    if not c then
        local f, Life = UI.frame, ns.Life
        c = CreateFrame("Frame", nil, f, BACKDROP)
        c:SetSize(440, 486)
        c:SetPoint("CENTER", f, "CENTER", 0, 10)
        c:SetFrameLevel(f:GetFrameLevel() + 120)
        c:EnableMouse(true)
        SetBackdrop(c, { 0.04, 0.04, 0.07, 1 }, "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", 16)
        local title = LobbyText(c, 19, 1, 0.82, 0.35, HEADING_FONT)
        title:SetPoint("TOP", 0, -14)
        title:SetText((UnitName and UnitName("player") or "Player") .. "'s record")
        local close = CreateFrame("Button", nil, c, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0)
        c.tabMine = PlaqueButton(c, "My record", 170, 30, 13, nil, function() c.page = "mine" UI.RefreshProfile() end)
        c.tabMine:SetPoint("TOPRIGHT", c, "TOP", -6, -44)
        c.tabGuild = PlaqueButton(c, "Guild top 10", 170, 30, 13, nil, function()
            c.page = "guild"
            UI.session:AskBoard()
            UI.RefreshProfile()
        end)
        c.tabGuild:SetPoint("TOPLEFT", c, "TOP", 6, -44)

        -- my record
        local m = CreateFrame("Frame", nil, c)
        m:SetPoint("TOPLEFT", 0, -84)
        m:SetPoint("BOTTOMRIGHT", 0, 0)
        c.mine = m
        c.stats = {}
        local labels = { "Hands played", "Hands won", "Showdowns won", "Biggest pot won", "Best hand",
            "Tournaments won", "Tournament knock-outs" }
        for i, label in ipairs(labels) do
            local row = {}
            local l = LobbyText(m, 13, 0.92, 0.9, 0.82)
            l:SetPoint("TOPLEFT", 40, -(i - 1) * 24)
            l:SetText(label)
            row.value = LobbyText(m, 13, 1, 0.84, 0.3)
            row.value:SetPoint("TOPRIGHT", -40, -(i - 1) * 24)
            c.stats[i] = row
        end
        c.achTitle = LobbyText(m, 15, 1, 0.82, 0.35, HEADING_FONT)
        c.achTitle:SetPoint("TOP", 0, -184)
        c.badges = {}
        for i, a in ipairs(Life.ACH) do
            local b = CreateFrame("Button", nil, m)
            b:SetSize(76, 76)
            b:SetPoint("TOPLEFT", 50 + ((i - 1) % 4) * 88, -212 - math.floor((i - 1) / 4) * 86)
            b.tex = b:CreateTexture(nil, "ARTWORK")
            b.tex:SetAllPoints()
            SetBadge(b.tex, i)
            b:SetScript("OnEnter", function(self)
                local got = UI.session.env.life.ach[a.id]
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(a.name)
                GameTooltip:AddLine(a.text, 1, 1, 1, true)
                GameTooltip:AddLine(got and "Unlocked" or "Not unlocked yet", got and 0.4 or 0.6, got and 1 or 0.6, got and 0.4 or 0.6)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            c.badges[i] = b
        end

        -- guild top 10
        local g = CreateFrame("Frame", nil, c)
        g:SetPoint("TOPLEFT", 0, -84)
        g:SetPoint("BOTTOMRIGHT", 0, 0)
        c.guild = g
        local sl = LobbyText(g, 12, 0.92, 0.9, 0.82)
        sl:SetPoint("TOPLEFT", 30, -8)
        sl:SetText("Ranked by")
        c.sortBtn = PlaqueButton(g, "", 170, 26, 12, nil, function()
            c.sort = ((c.sort or 1) % #Life.SORTS) + 1
            UI.RefreshProfile()
        end)
        c.sortBtn:SetPoint("TOPLEFT", 100, -1)
        local function head(text, x)
            local h = LobbyText(g, 10, 0.75, 0.72, 0.62)
            h:SetPoint("TOPRIGHT", g, "TOPLEFT", x, -38)
            h:SetText(text)
        end
        head("Tourn. won", 276) head("Hands won", 344) head("Biggest pot", 414)
        c.rows = {}
        for i = 1, UI.BOARD_ROWS do
            local r = CreateFrame("Frame", nil, g)
            r:SetSize(400, 30)
            r:SetPoint("TOPLEFT", 20, -54 - (i - 1) * 30)
            if i % 2 == 1 then
                local stripe = r:CreateTexture(nil, "BACKGROUND")
                stripe:SetAllPoints()
                stripe:SetColorTexture(1, 1, 1, 0.04)
            end
            r.medal = r:CreateTexture(nil, "ARTWORK")
            r.medal:SetSize(28, 28)
            r.medal:SetPoint("LEFT", 2, 0)
            SetMedal(r.medal, math.min(i, 3))
            r.rank = LobbyText(r, 13, 0.8, 0.78, 0.7)
            r.rank:SetPoint("CENTER", r, "LEFT", 16, 0)
            r.name = LobbyText(r, 13, 1, 0.95, 0.85)
            r.name:SetPoint("LEFT", 40, 0)
            r.name:SetWidth(150)
            r.name:SetJustifyH("LEFT")
            if r.name.SetWordWrap then r.name:SetWordWrap(false) end
            r.wins = LobbyText(r, 13, 1, 0.84, 0.3)
            r.wins:SetPoint("RIGHT", r, "LEFT", 256, 0)
            r.won = LobbyText(r, 13, 1, 0.84, 0.3)
            r.won:SetPoint("RIGHT", r, "LEFT", 324, 0)
            r.big = LobbyText(r, 13, 1, 0.84, 0.3)
            r.big:SetPoint("RIGHT", r, "LEFT", 394, 0)
            c.rows[i] = r
        end
        c.empty = LobbyText(g, 12, 0.75, 0.72, 0.62)
        c.empty:SetPoint("TOP", 0, -120)
        c.empty:SetWidth(340)
        c.empty:SetText("Nothing here yet. Records appear once you or your guild mates have played a hand.")
        local note = LobbyText(g, 10, 0.75, 0.72, 0.62)
        note:SetPoint("BOTTOM", 0, 18)
        note:SetWidth(380)
        note:SetText("Each player's own addon reports these, for fun. Guild mates show up after they have been online with the addon at the same time as you.")
        UI.profile = c
        c:Hide()
    end
    if show == nil then show = not c:IsShown() end
    c:SetShown(show)
    if show then
        if UI.cheat then UI.cheat:Hide() end
        if UI.settings then UI.settings:Hide() end
        UI.RefreshProfile()
    end
end

-- Leaving costs something more often than not (a hand, a tournament seat,
-- everyone's table), so one click asks first. Nothing to lose: no question.
function UI.LeaveQuestion()
    local sess = UI.session
    local v = sess and sess.view
    if not sess or not sess.host or not v or sess.spectating then return nil end
    local others, mine = 0, nil
    for _, seat in ipairs(v.seats) do
        if seat.name == sess.me then mine = seat
        elseif not (sess.bots and sess.bots[seat.name]) then others = others + 1 end
    end
    local inHand = false
    if v.street and v.street >= 0 and v.street < Engine.DONE then
        for _, p in ipairs(v.players or {}) do
            if p.name == sess.me and not p.folded then inHand = true end
        end
    end
    local close = sess.isHost and (others == 0 or v.closing)
    local lines = {}
    if v.tourney and (v.handNo or 0) > 0 and mine and (mine.chips or 0) > 0 and others > 0 then
        lines[#lines + 1] = "The tournament is running. If you leave, you are out and can't come back in."
    end
    if inHand and others > 0 then
        lines[#lines + 1] = "You are in this hand. Leaving folds your cards and gives up the chips you have bet."
    end
    if sess.isHost and others > 0 and not v.closing then
        lines[#lines + 1] = "You host this table. It carries on without you: the next player becomes the host."
    elseif close and sess.practice and inHand then
        lines[#lines + 1] = "The practice game ends."
    end
    if #lines == 0 then return nil end
    return (close and "Close the table?" or "Leave the table?"), table.concat(lines, "\n\n"), (close and "Close table" or "Leave"), #lines
end

function UI.AskLeave()
    local title, text, yes, n = UI.LeaveQuestion()
    if not title then
        UI.session:Leave()
        UI.Refresh()
        return
    end
    local c = UI.confirm
    if not c then
        c = CreateFrame("Frame", nil, UI.tablePanel, BACKDROP)
        c:SetPoint("CENTER", UI.felt, "CENTER", 0, 10)
        c:SetFrameStrata("FULLSCREEN_DIALOG")      -- above cards and chips in flight
        c:SetFrameLevel(UI.frame:GetFrameLevel() + 140)
        c:EnableMouse(true)
        SetBackdrop(c, { 0.04, 0.04, 0.07, 0.97 }, "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", 14)
        c.title = LobbyText(c, 19, 1, 0.84, 0.3, HEADING_FONT)
        c.title:SetPoint("TOP", 0, -18)
        c.text = LobbyText(c, 13, 0.92, 0.9, 0.84)
        c.text:SetPoint("TOP", 0, -50)
        c.text:SetWidth(330)
        c.text:SetJustifyH("CENTER")
        c.yes = PlaqueButton(c, "Leave", 150, 34, 14, nil, function()
            c:Hide()
            UI.session:Leave()
            UI.Refresh()
        end)
        c.yes:SetPoint("BOTTOMRIGHT", c, "BOTTOM", -6, 16)
        c.no = PlaqueButton(c, "Stay", 150, 34, 14, nil, function() c:Hide() end)
        c.no:SetPoint("BOTTOMLEFT", c, "BOTTOM", 6, 16)
        UI.confirm = c
    end
    c.title:SetText(title)
    c.text:SetText(text)
    c.yes:SetText(yes)
    c:SetSize(390, 122 + n * 34 + (n - 1) * 14)
    c:Show()
end

-- An achievement was just unlocked: its badge slides in at the top of the
-- window for a few seconds.
function UI.ShowAchievement(id)
    local a = ns.Life.BY_ID[id]
    if not a or not UI.frame then return end
    local t = UI.achToast
    if not t then
        t = CreateFrame("Frame", nil, UI.frame, BACKDROP)
        t:SetSize(300, 72)
        t:SetPoint("TOP", UI.frame, "TOP", 0, -52)
        t:SetFrameLevel(UI.frame:GetFrameLevel() + 130)
        SetBackdrop(t, { 0.04, 0.04, 0.07, 0.97 }, "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", 12)
        t.badge = t:CreateTexture(nil, "ARTWORK")
        t.badge:SetSize(56, 56)
        t.badge:SetPoint("LEFT", 10, 0)
        t.head = LobbyText(t, 11, 0.75, 0.72, 0.62)
        t.head:SetPoint("TOPLEFT", 76, -14)
        t.head:SetText("Achievement unlocked")
        t.name = LobbyText(t, 17, 1, 0.84, 0.3, HEADING_FONT)
        t.name:SetPoint("TOPLEFT", 76, -30)
        t.gen = 0
        UI.achToast = t
    end
    t.gen = t.gen + 1
    local gen = t.gen
    SetBadge(t.badge, a.index)
    t.name:SetText(a.name)
    t:SetAlpha(0)
    t:Show()
    Sound("pot_win")
    UI.Tween(0.4, function(p) if t.gen == gen then t:SetAlpha(p) end end, nil, 0, nil, "out")
    C_Timer.After(5, function()
        if t.gen ~= gen then return end
        UI.Tween(0.6, function(p) if t.gen == gen then t:SetAlpha(1 - p) end end,
            function() if t.gen == gen then t:Hide() end end)
    end)
    UI.RefreshProfile()
end

function UI.ToggleCheatSheet(show)
    local c = UI.cheat
    if not c then
        local f = UI.frame
        local ROW = 40
        c = CreateFrame("Frame", nil, f, BACKDROP)
        c:SetSize(390, 64 + #UI.RANKINGS * ROW)
        c:SetPoint("CENTER", f, "CENTER", 0, 30)
        c:SetFrameLevel(f:GetFrameLevel() + 120)
        c:EnableMouse(true)
        SetBackdrop(c, { 0.04, 0.04, 0.07, 0.97 }, "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", 16)
        local title = LobbyText(c, 19, 1, 0.82, 0.35, HEADING_FONT)
        title:SetPoint("TOP", 0, -14)
        title:SetText("Hand rankings")
        local sub = LobbyText(c, 11, 0.75, 0.72, 0.62)
        sub:SetPoint("TOP", 0, -36)
        c.sub = sub
        local close = CreateFrame("Button", nil, c, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0)
        for i, r in ipairs(UI.RANKINGS) do
            local row = CreateFrame("Frame", nil, c)
            row:SetSize(358, ROW)
            row:SetPoint("TOP", 0, -52 - (i - 1) * ROW)
            local num = LobbyText(row, 12, 0.7, 0.68, 0.6)
            num:SetPoint("LEFT", 0, 0)
            num:SetWidth(18)
            num:SetText(i)
            local name = LobbyText(row, 14, 1, 0.86, 0.45, HEADING_FONT)
            name:SetPoint("TOPLEFT", 22, -5)
            name:SetText(r[1])
            local desc = LobbyText(row, 10, 0.78, 0.76, 0.7)
            desc:SetPoint("TOPLEFT", 22, -22)
            desc:SetText(r[3])
            for k, card in ipairs(Cards.Split(r[2])) do
                local tex = row:CreateTexture(nil, "ARTWORK")
                tex:SetSize(24, 34)
                tex:SetPoint("RIGHT", row, "RIGHT", -(5 - k) * 26, 0)
                tex:SetTexture(CardsTex())
                tex:SetTexCoord(CardCoords(card))
            end
            if i > 1 then
                local d = row:CreateTexture(nil, "BACKGROUND")
                d:SetColorTexture(1, 0.82, 0.35, 0.12)
                d:SetSize(358, 1)
                d:SetPoint("TOP", 0, 1)
            end
        end
        c:Hide()
        UI.cheat = c
    end
    if show == nil then show = not c:IsShown() end
    local omaha = UI.session and UI.session.view and UI.session.view.game == "omaha"
    c.sub:SetText(omaha and "Omaha: exactly two of your four cards, plus three from the table."
        or "Best at the top. Your best five of seven cards count.")
    c:SetShown(show)
    if show and UI.settings then UI.settings:Hide() end
    if show and UI.profile then UI.profile:Hide() end
end

function UI.SetSound(on)
    UI.db.sound = on and true or false
    if UI.soundBtn then
        local i = (on and UICON.sound or UICON.mute) - 1
        local col, row = i % 4, math.floor(i / 4)
        UI.soundBtn.icon:SetTexture(LOBBY .. "uiicons.blp")
        UI.soundBtn.icon:SetTexCoord(col * 0.25, (col + 1) * 0.25, row * 0.5, (row + 1) * 0.5)
    end
end

-- Drag corner, bottom right: resizes the whole window (it keeps its shape,
-- since everything is laid out on the 880 x 640 art). The top-left corner
-- stays where it is. The size is saved like /holdem scale.
function UI.CreateResizeGrip(f)
    local g = CreateFrame("Button", nil, f)
    g:SetSize(20, 20)
    g:SetPoint("BOTTOMRIGHT", -5, 5)
    g:SetFrameLevel(f:GetFrameLevel() + 80)
    g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    g:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Drag to resize")
        GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function() GameTooltip:Hide() end)
    g:SetScript("OnMouseDown", function(self)
        local eff = f:GetEffectiveScale()
        local left, top = f:GetLeft() * eff, f:GetTop() * eff     -- screen pixels
        local parentEff = UIParent:GetEffectiveScale()
        self:SetScript("OnUpdate", function()
            local cx, cy = GetCursorPosition()
            -- fit the window inside the box from its top-left to the cursor
            local newEff = math.min((cx - left) / 880, (top - cy) / 640)
            local scale = math.max(0.5, math.min(1.6, newEff / parentEff))
            local e = scale * parentEff
            f:SetScale(scale)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / e, top / e)
        end)
    end)
    g:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        UI.db.scale = f:GetScale()
        local point, _, rel, x, y = f:GetPoint()
        UI.db.pos = { point, rel, x, y }
    end)
    UI.resizeGrip = g
end

-- Hand history: a panel attached to the right of the window that slides
-- out and back with the tab on its edge. One row per hand: the winner, the
-- pot, and at a showdown the winning hand and the winner's two cards.
local HIST_W, ROW_H, HIST_ROWS = 250, 66, 6
local HIST_TABS_Y, HIST_TOP, STAND_H = 30, 112, 64
function UI.CreateHistory(f)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetPoint("TOPLEFT", f, "TOPRIGHT", -6, -24)
    holder:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", -6, 24)
    holder:SetWidth(1)
    if holder.SetClipsChildren then holder:SetClipsChildren(true) end
    UI.histHolder = holder

    local p = CreateFrame("Frame", nil, holder)
    p:SetPoint("TOPRIGHT")
    p:SetPoint("BOTTOMRIGHT")
    p:SetWidth(HIST_W)
    local art = p:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture(PANEL .. "frame.blp")
    p:EnableMouse(true)
    p:EnableMouseWheel(true)
    UI.histPanel = p

    -- Two pages: the hands that were played, and the standings.
    UI.histTabs = {}
    for i, def in ipairs({ { "hands", "Hands" }, { "standings", "Standings" } }) do
        local b = PlaqueButton(p, def[2], 78, 26, 11, nil, function(self) UI.SetHistoryPage(self.page) end)
        b.page = def[1]
        b:SetPoint("TOPLEFT", 16 + (i - 1) * 80, -HIST_TABS_Y)
        UI.histTabs[i] = b
    end
    UI.histCaption = LobbyText(p, 11, 0.75, 0.72, 0.62)
    UI.histCaption:SetPoint("TOPLEFT", 18, -(HIST_TABS_Y + 32))
    UI.histCaption:SetWidth(150)
    UI.histCaption:SetJustifyH("LEFT")

    local handsPage = CreateFrame("Frame", nil, p)
    handsPage:SetAllPoints()
    UI.histHands = handsPage
    UI.histRows = {}
    for i = 1, HIST_ROWS do
        local r = CreateFrame("Frame", nil, handsPage)
        r:SetSize(HIST_W - 36, ROW_H)
        r:SetPoint("TOP", 0, -HIST_TOP - (i - 1) * ROW_H)
        r.no = LobbyText(r, 11, 0.7, 0.68, 0.6)
        r.no:SetPoint("TOPLEFT", 2, -10)
        r.pot = LobbyText(r, 14, 1, 0.84, 0.3)
        r.pot:SetPoint("TOPRIGHT", -2, -9)
        r.name = LobbyText(r, 13, 1, 1, 1)
        r.name:SetPoint("TOPLEFT", 2, -25)
        r.name:SetWidth(HIST_W - 108)
        r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.hand = LobbyText(r, 12, 1, 0.82, 0.45)
        r.hand:SetPoint("TOPLEFT", 2, -42)
        r.cards = {}
        for c = 1, 4 do
            local card = r:CreateTexture(nil, "ARTWORK", nil, c)
            card:SetSize(22, 31)
            r.cards[c] = card
        end
        local d = r:CreateTexture(nil, "ARTWORK")
        d:SetTexture(LOBBY .. "divider.blp")
        d:SetSize(HIST_W - 40, 12)
        d:SetPoint("CENTER", r, "BOTTOM", 0, 0)
        r:Hide()
        UI.histRows[i] = r
    end
    UI.histEmpty = LobbyText(handsPage, 13, 0.75, 0.72, 0.62)
    UI.histEmpty:SetPoint("TOP", 0, -HIST_TOP - 20)
    UI.histEmpty:SetWidth(HIST_W - 50)
    UI.histEmpty:SetText("No hands played yet.\nWinners show up here after each hand.")
    UI.histScroll = 0
    p:SetScript("OnMouseWheel", function(_, delta)
        if UI.histPage ~= "hands" then return end
        local n = #(UI.session.history or {})
        UI.histScroll = math.max(0, math.min(math.max(0, n - HIST_ROWS), UI.histScroll - delta))
        UI.RefreshHistory()
    end)

    -- Standings: one row per seated player, best first.
    local sp = CreateFrame("Frame", nil, p)
    sp:SetAllPoints()
    UI.histStandings = sp
    UI.standRows = {}
    for i = 1, 6 do
        local r = CreateFrame("Frame", nil, sp)
        r:SetSize(HIST_W - 36, STAND_H)
        r:SetPoint("TOP", 0, -HIST_TOP - (i - 1) * STAND_H)
        r.rank = LobbyText(r, 15, 1, 0.82, 0.35, HEADING_FONT)
        r.rank:SetPoint("TOPLEFT", 2, -9)
        r.name = LobbyText(r, 13, 1, 1, 1)
        r.name:SetPoint("TOPLEFT", 22, -10)
        r.name:SetWidth(HIST_W - 128)
        r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.net = LobbyText(r, 15, 1, 0.84, 0.3)
        r.net:SetPoint("TOPRIGHT", -2, -9)
        r.line = LobbyText(r, 11, 0.78, 0.76, 0.7)
        r.line:SetPoint("TOPLEFT", 22, -28)
        r.best = LobbyText(r, 11, 0.78, 0.76, 0.7)
        r.best:SetPoint("TOPLEFT", 22, -42)
        local d = r:CreateTexture(nil, "ARTWORK")
        d:SetTexture(LOBBY .. "divider.blp")
        d:SetSize(HIST_W - 40, 12)
        d:SetPoint("CENTER", r, "BOTTOM", 0, 0)
        r:Hide()
        UI.standRows[i] = r
    end
    UI.standEmpty = LobbyText(sp, 13, 0.75, 0.72, 0.62)
    UI.standEmpty:SetPoint("TOP", 0, -HIST_TOP - 20)
    UI.standEmpty:SetWidth(HIST_W - 50)
    UI.standEmpty:SetText("Sit at a table to see\nwho is up and who is down.")
    UI.standPost = PlaqueButton(sp, "Post to chat", 128, 26, 12, nil, function()
        UI.session:PostStandings()
        UI.Refresh()
    end)
    UI.standPost:SetPoint("BOTTOMLEFT", 16, 20)

    -- The tab that opens and closes it, riding on the panel's outer edge.
    local tab = CreateFrame("Button", nil, f)
    tab:SetSize(27, 104)
    tab:SetPoint("LEFT", holder, "RIGHT", -3, 0)
    tab:SetFrameLevel(f:GetFrameLevel() + 80)
    local tabArt = tab:CreateTexture(nil, "BACKGROUND")
    tabArt:SetAllPoints()
    tabArt:SetTexture(PANEL .. "tab.blp")
    tab.arrow = tab:CreateTexture(nil, "ARTWORK")
    tab.arrow:SetSize(22, 22)
    tab.arrow:SetPoint("CENTER", -1, 0)
    local thl = tab:CreateTexture(nil, "HIGHLIGHT")
    thl:SetAllPoints()
    thl:SetTexture(PANEL .. "tab.blp")
    thl:SetBlendMode("ADD")
    thl:SetAlpha(0.3)
    tab:SetScript("OnClick", function() UI.SetHistoryOpen(not UI.db.historyOpen) end)
    tab:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(UI.db.historyOpen and "Hide hand history and standings" or "Show hand history and standings")
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.histTab = tab
    UI.SetHistoryPage(UI.db.historyPage == "standings" and "standings" or "hands")
    UI.SetHistoryOpen(UI.db.historyOpen, true)
end

function UI.SetHistoryPage(page)
    UI.histPage = page
    UI.db.historyPage = page
    for _, b in ipairs(UI.histTabs) do b:SetSelected(b.page == page) end
    UI.histHands:SetShown(page == "hands")
    UI.histStandings:SetShown(page == "standings")
    UI.histCaption:SetText(page == "hands" and "Newest first. Scroll for older hands."
        or "Chips won or lost against what each player bought in for.")
    UI.RefreshHistory()
end

function UI.RefreshStandings()
    if not UI.standRows then return end
    if UI.winnerKnown == false then return end      -- not before the table has named the winner
    local sess = UI.session
    local list = sess and sess:Standings() or {}
    UI.standEmpty:SetShown(#list == 0)
    UI.standPost:SetShown(#list > 0 and sess.isHost or false)
    for i, r in ipairs(UI.standRows) do
        local e = list[i]
        if e then
            r.rank:SetText(i)
            r.name:SetText(e.name)
            r.net:SetText((e.net > 0 and "+" or (e.net < 0 and "-" or "")) .. Comma(math.abs(e.net)))
            if e.net > 0 then r.net:SetTextColor(0.45, 0.95, 0.45)
            elseif e.net < 0 then r.net:SetTextColor(1, 0.42, 0.38)
            else r.net:SetTextColor(0.85, 0.85, 0.85) end
            r.line:SetText(("Won %d of %d hands"):format(e.won, e.hands))
            r.best:SetText(e.biggest > 0 and ("Biggest pot " .. Comma(e.biggest)) or ("Stack " .. Comma(e.chips)))
            if e.place == 1 then
                r.best:SetText("|cffffd100Tournament winner|r")
            elseif e.place and e.chips == 0 then
                r.best:SetText("Out in " .. ns.Session.Ordinal(e.place) .. " place")
            end
            r:Show()
        else
            r:Hide()
        end
    end
end

function UI.SetHistoryOpen(open, instant)
    UI.db.historyOpen = open and true or false
    local holder, tab = UI.histHolder, UI.histTab
    tab.arrow:SetTexture(open and "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up"
        or "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
    if open then UI.RefreshHistory() end
    local from, to = holder:GetWidth(), open and HIST_W or 1
    if instant then holder:SetWidth(to) return end
    local t0 = GetTime()
    holder:SetScript("OnUpdate", function(self)
        local k = math.min(1, (GetTime() - t0) / 0.25)
        k = 1 - (1 - k) * (1 - k)
        self:SetWidth(from + (to - from) * k)
        if k >= 1 then self:SetScript("OnUpdate", nil) end
    end)
end

-- A new hand result arrived: keep it out of the panel until the table has
-- shown who won, so the panel doesn't spoil the reveal.
function UI.OnHistory()
    local hist = UI.session.history or {}
    local no = hist[1] and hist[1].no
    UI.histHoldNo = no
    UI.histScroll = 0
    -- Normally let go by the table the moment the winner is named; this
    -- timer only covers a result the table never animated.
    C_Timer.After(20, function()
        if UI.histHoldNo == no then UI.histHoldNo = nil end
        UI.RefreshHistory()
    end)
    UI.RefreshHistory()
end

function UI.RefreshHistory()
    if not UI.histRows then return end
    UI.RefreshStandings()
    local hist = (UI.session and UI.session.history) or {}
    -- hold back the newest hand until its chips have reached the winner
    local first = 1
    if hist[1] and UI.histHoldNo == hist[1].no then first = 2 end
    UI.histEmpty:SetShown(#hist < first)
    for i, r in ipairs(UI.histRows) do
        local e = hist[first - 1 + i + UI.histScroll]
        if e then
            r.no:SetText("Hand #" .. e.no)
            r.pot:SetText(Comma(e.pot))
            local w1 = e.winners[1] or {}
            if #e.winners > 1 then
                local names = {}
                for _, w in ipairs(e.winners) do names[#names + 1] = w.name end
                r.name:SetText("Split: " .. table.concat(names, ", "))
            else
                r.name:SetText(w1.name or "?")
            end
            if e.showdown and w1.hand then
                r.hand:SetText(w1.hand)
                r.hand:SetTextColor(1, 0.82, 0.45)
            else
                r.hand:SetText("Everyone else folded")
                r.hand:SetTextColor(0.6, 0.58, 0.52)
            end
            local cards = (e.showdown and w1.hole) and Cards.Split(w1.hole) or {}
            for c = 1, 4 do
                local tex = r.cards[c]
                tex:ClearAllPoints()
                if #cards == 4 then       -- Omaha: four, overlapping
                    tex:SetPoint("BOTTOMRIGHT", -2 - (4 - c) * 15, 6)
                else
                    tex:SetPoint("BOTTOMRIGHT", -2 - (2 - c) * 24, 6)
                end
                if cards[c] then
                    tex:SetTexture(CardsTex())
                    tex:SetTexCoord(CardCoords(cards[c]))
                    tex:Show()
                else
                    tex:Hide()
                end
            end
            r:Show()
        else
            r:Hide()
        end
    end
end

function UI.SetScale(v)
    v = math.max(0.5, math.min(1.6, tonumber(v) or 1))
    UI.db.scale = v
    if UI.frame then UI.frame:SetScale(v) end
end

-- Winner banner, over the pot while the chips slide to the winner.
function UI.CreateBanner(felt)
    local holder = CreateFrame("Frame", nil, felt)
    holder:SetSize(1, 1)
    holder:SetPoint("CENTER", felt, "CENTER", 0, 70)
    local b = CreateFrame("Frame", nil, holder)
    b:SetSize(360, 72)
    b:SetPoint("CENTER")
    b:SetFrameLevel(felt:GetFrameLevel() + 40)
    local tex = b:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetTexture(MEDIA .. "banner.blp")
    b.title = LobbyText(b, 20, 1, 0.88, 0.5, HEADING_FONT)
    b.title:SetPoint("CENTER", 0, 8)
    b.sub = LobbyText(b, 12, 1, 0.95, 0.85)
    b.sub:SetPoint("CENTER", 0, -14)
    b:Hide()
    b.gen = 0
    UI.banner = b
end

function UI.ShowBanner(title, sub, delay, stay)
    local b = UI.banner
    if not b then return end
    b.gen = b.gen + 1
    local gen = b.gen
    b.stay = nil
    C_Timer.After(delay or 0, function()
        if b.gen ~= gen then return end
        b.title:SetText(title)
        b.sub:SetText(sub or "")
        b:SetAlpha(0)
        b:Show()
        UI.Tween(0.4, function(p)
            if b.gen ~= gen then return end
            b:SetAlpha(p)
            b:SetScale(0.7 + 0.3 * p)
        end, function()
            if stay then b.stay = true return end      -- up until hidden
            C_Timer.After(UI.T.banner, function()
                if b.gen ~= gen then return end
                UI.Tween(0.6, function(p) if b.gen == gen then b:SetAlpha(1 - p) end end,
                    function() if b.gen == gen then b:Hide() end end)
            end)
        end, 0, nil, "out")
    end)
end

function UI.HideBanner()
    if UI.banner then UI.banner.gen = UI.banner.gen + 1 UI.banner.stay = nil UI.banner:Hide() end
end

-- The game is won: the winner's name stays up in the middle with the
-- seconds left before the table closes, and chips rain on their seat.
function UI.ClosingText(c)
    local left = math.max(0, math.ceil(c.at - GetTime()))
    return "Table closes in " .. left .. (left == 1 and " second" or " seconds")
end

function UI.CreateCelebration(felt)
    local f = CreateFrame("Frame", nil, felt)
    f:SetSize(460, 176)
    f:SetPoint("CENTER", felt, "CENTER", 0, 0)
    f:SetFrameLevel(felt:GetFrameLevel() + 50)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(LOBBY .. "input.blp")
    bg:SetVertexColor(1, 1, 1, 0.96)
    -- emblem on the left, the name and the countdown in a column beside it
    local emblem = f:CreateTexture(nil, "ARTWORK")
    emblem:SetTexture(MEDIA .. "champion.blp")
    emblem:SetSize(156, 156)
    emblem:SetPoint("LEFT", f, "LEFT", 14, 0)
    local ribbon = f:CreateTexture(nil, "ARTWORK")
    ribbon:SetTexture(MEDIA .. "banner.blp")
    ribbon:SetSize(280, 50)
    ribbon:SetPoint("TOP", f, "TOPLEFT", 308, -26)
    f.name = LobbyText(f, 18, 1, 0.88, 0.5, HEADING_FONT)
    f.name:SetPoint("CENTER", ribbon, "CENTER", 0, 3)
    f.name:SetWidth(196)
    if f.name.SetWordWrap then f.name:SetWordWrap(false) end
    f.what = LobbyText(f, 16, 1, 0.84, 0.3, HEADING_FONT)
    f.what:SetPoint("TOP", f, "TOPLEFT", 308, -96)
    f.count = LobbyText(f, 12, 0.92, 0.9, 0.82)
    f.count:SetPoint("TOP", f, "TOPLEFT", 308, -128)
    f:Hide()
    UI.champFrame = f
end

function UI.Celebrate(c, tourney)
    local f = UI.champFrame
    if not f then return end
    local key = c.champ .. ":" .. tostring(UI.session and UI.session.host)
    if UI.celebrating == key then return end
    UI.celebrating = key
    if UI.HideShowcase then UI.HideShowcase() end
    if UI.HideBanner then UI.HideBanner() end
    for _, card in ipairs(UI.board or {}) do if type(card.shown) == "string" then card:SetAlpha(1) end end
    f.name:SetText(c.champ)
    f.what:SetText(tourney and "wins the tournament!" or "wins the game!")
    f.count:SetText(UI.ClosingText(c))
    f:SetAlpha(0)
    f:Show()
    UI.Tween(0.5, function(p)
        if UI.celebrating ~= key then return end
        f:SetAlpha(p)
        f:SetScale(0.75 + 0.25 * p)
    end, nil, 0, nil, "out")
    Sound("pot_win")
    local gen = UI.animGen
    for burst = 0, 5 do
        C_Timer.After(0.4 + burst * 1.3, function()
            if UI.celebrating ~= key or UI.animGen ~= gen or not UI.felt:IsVisible() then return end
            local slot = UI.slotOf and UI.slotOf[c.champ]
            if not slot then return end
            local x, y = UI.SeatXY(slot, 0, 22)
            for k = 0, 4 do
                Fly(UI.felt, "chip", (k - 2) * 46, 150, x, y,
                    { dur = 0.9, arc = 40, delay = k * 0.09, land = k == 0 and "chip_throw" or nil })
            end
        end)
    end
end

function UI.StopCelebration()
    if not UI.celebrating then return end
    UI.celebrating = nil
    if UI.champFrame then UI.champFrame:Hide() end
end

-- Showdown showcase: the winner's two cards, big, in the middle of the
-- table, with the hand they made and its five cards.
function UI.CreateShowcase(felt)
    local f = CreateFrame("Frame", nil, felt)
    f:SetSize(440, 168)
    f:SetPoint("CENTER", felt, "CENTER", 0, -18)      -- low enough to clear the top seat's tag
    f:SetFrameLevel(felt:GetFrameLevel() + 45)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(LOBBY .. "input.blp")
    bg:SetVertexColor(1, 1, 1, 0.96)
    local ribbon = f:CreateTexture(nil, "ARTWORK")
    ribbon:SetTexture(MEDIA .. "banner.blp")
    ribbon:SetSize(400, 64)
    ribbon:SetPoint("BOTTOM", f, "TOP", 0, -18)
    f.title = LobbyText(f, 18, 1, 0.88, 0.5, HEADING_FONT)
    f.title:SetPoint("CENTER", ribbon, "CENTER", 0, 4)
    f.hole = { CreateCard(f, 80, 112), CreateCard(f, 80, 112), CreateCard(f, 80, 112), CreateCard(f, 80, 112) }
    for i, c in ipairs(f.hole) do c:SetFrameLevel(f:GetFrameLevel() + 1 + i) end
    -- two big cards side by side, or Omaha's four in a row in the same space
    function f:LayHole(n)
        for i, c in ipairs(self.hole) do
            local w, h = (n == 4) and 45 or 80, (n == 4) and 63 or 112
            c:SetSize(w, h)
            c.w, c.h = w, h
            c:ClearAllPoints()
            c:SetPoint("LEFT", self, "LEFT", 16 + (i - 1) * ((n == 4) and 47 or 86) + ((n == 4) and 0 or 2), -8)
        end
    end
    f:LayHole(2)
    f.hand = LobbyText(f, 22, 1, 0.84, 0.3, HEADING_FONT)
    f.hand:SetPoint("TOPLEFT", f, "TOPLEFT", 208, -40)
    f.five = {}
    for i = 1, 5 do
        local c = CreateCard(f, 40, 56)
        c:SetPoint("TOPLEFT", f, "TOPLEFT", 208 + (i - 1) * 44, -82)
        c:SetFrameLevel(f:GetFrameLevel() + 2)
        f.five[i] = c
    end
    f.note = LobbyText(f, 10, 0.75, 0.72, 0.62)
    f.note:SetPoint("TOPLEFT", f, "TOPLEFT", 208, -142)
    f.note:SetText("The five lit cards make the hand")
    f:Hide()
    f.gen = 0
    UI.showcase = f
end

-- hole: the winner's two cards. best: the five that make the hand.
-- board: the five cards on the table. All seven are shown, with the five
-- that count lit and the other two dimmed.
function UI.ShowShowcase(hole, best, handName, title, delay, board, side)
    local f = UI.showcase
    if not f then return end
    f.gen = f.gen + 1
    local gen = f.gen
    C_Timer.After(math.max(0, delay or 0), function()
        if f.gen ~= gen then return end
        f.title:SetText(title)
        f.hand:SetText(handName or "")
        local inBest = {}
        for _, card in ipairs(best) do inBest[card] = true end
        local row = (board and #board == 5) and board or best
        f:LayHole(#hole == 4 and 4 or 2)
        for i, c in ipairs(f.hole) do
            c:Reset()
            if hole[i] then
                c:SetFace(hole[i])
                c:SetAlpha((row == best or inBest[hole[i]]) and 1 or 0.45)
            end
        end
        for i, c in ipairs(f.five) do
            c:Reset() c:SetFace(row[i])
            c:SetAlpha((row == best or inBest[row[i]]) and 1 or 0.4)
        end
        f.note:SetText(side or (#hole == 4 and "Two from the hand and three from the table"
            or "The five lit cards make the hand"))
        f.note:SetShown(row ~= best or side ~= nil)
        -- dim the board cards that aren't part of the winning hand
        for _, c in ipairs(UI.board or {}) do
            if c.shown and c.shown ~= "back" then c:SetAlpha(inBest[c.shown] and 1 or 0.4) end
        end
        f:SetAlpha(0)
        f:Show()
        Sound("card_flip")
        UI.Tween(0.45, function(p)
            if f.gen ~= gen then return end
            f:SetAlpha(p)
            f:SetScale(0.75 + 0.25 * p)
        end, nil, 0, nil, "out")
        -- It stays up until the next hand is dealt, so everyone has time to
        -- see what won (the host waits longer after a showdown).
    end)
end

-- The deck style changed: every card that is face up is drawn again.
function UI.RedrawCards()
    local function redo(c) if c and type(c.shown) == "string" and c.shown ~= "back" then c:SetFace(c.shown) end end
    for _, c in ipairs(UI.board or {}) do redo(c) end
    for _, seat in ipairs(UI.seats or {}) do for _, c in ipairs(seat.cards or {}) do redo(c) end end
    local f = UI.showcase
    if f then
        for _, c in ipairs(f.hole) do redo(c) end
        for _, c in ipairs(f.five) do redo(c) end
    end
    if UI.RefreshHistory then UI.RefreshHistory() end
end

-- Win chances during an all-in run-out. After `delay` seconds the chances
-- with `nBoard` table cards out are worked out (a little each frame) and
-- shown on the seats' tags.
function UI.StartOdds(handNo, h, nBoard, delay)
    local gen = UI.animGen
    C_Timer.After(math.max(0, delay or 0), function()
        if UI.animGen ~= gen or not h.revealedHoles or not h.fullBoard then return end
        local names, holes = {}, {}
        for _, name in ipairs(h.shown or {}) do
            if h.revealedHoles[name] then names[#names + 1] = name holes[#holes + 1] = h.revealedHoles[name] end
        end
        if #names < 2 then return end
        local board = Cards.Split(h.fullBoard:sub(1, nBoard * 2))
        local job = Cards.EquityJob(holes, board, UI.ODDS_SAMPLES)
        local function work()
            if UI.animGen ~= gen then return end
            if not job:Step(#holes[1] == 8 and UI.ODDS_STEP_OMAHA or UI.ODDS_STEP) then C_Timer.After(0.01, work) return end
            local res = job:Result()
            local odds = { no = handNo, pct = {}, cards = nBoard }
            for i, name in ipairs(names) do odds.pct[name] = math.floor(res[i] * 100 + 0.5) end
            if UI.odds and UI.odds.no == handNo and (UI.odds.cards or 0) > nBoard then return end
            UI.odds = odds
            UI.Refresh()
        end
        work()
    end)
end
UI.ODDS_SAMPLES = 500     -- boards sampled before the flop
UI.ODDS_STEP = 60         -- boards counted per frame
UI.ODDS_STEP_OMAHA = 20   -- Omaha hands take three times the work

function UI.HideShowcase()
    if UI.showcase then UI.showcase.gen = UI.showcase.gen + 1 UI.showcase:Hide() end
end

-- Minimap button: click to open, drag to move around the minimap.
---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

local PACE_LABEL = { fast = "Fast", normal = "Normal", slow = "Slow" }

function UI.RefreshSettings()
    local c = UI.settings
    if not c or not c:IsShown() then return end
    local db, sess = UI.db, UI.session
    c.sound:SetChecked(db.sound)
    c.minimap:SetChecked(not db.minimapHidden)
    c.notify:SetChecked(db.notify)
    c.keys:SetChecked(db.keys)
    c.muck:SetChecked(db.muck)
    c.fourColor:SetChecked(db.fourColor)
    c.highlights:SetChecked(db.highlights)
    c.showBB:SetChecked(db.showBB)
    c.emotes:SetChecked(db.emotes ~= false)
    c.scale:Follow(math.floor((db.scale or 1) * 100 + 0.5))
    c.scaleValue:SetText(math.floor((db.scale or 1) * 100 + 0.5) .. "%")
    local pace = (sess.isHost and sess.pace) or db.pace or "normal"
    c.pace:SetText(PACE_LABEL[pace] or "Normal")
    c.pace:SetActive(sess.isHost or not sess.host)
    c.paceNote:SetText(sess.isHost and "Changes your table now."
        or (sess.host and "Set by the host of this table." or "Used when you host a table."))
end

function UI.ToggleSettings(show)
    local c = UI.settings
    if not c then
        local f, db = UI.frame, UI.db
        c = CreateFrame("Frame", nil, f, BACKDROP)
        c:SetSize(360, 612)
        c:SetPoint("CENTER", f, "CENTER", 0, 0)
        c:SetFrameLevel(f:GetFrameLevel() + 120)
        c:EnableMouse(true)
        SetBackdrop(c, { 0.04, 0.04, 0.07, 0.97 }, "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", 16)
        local title = LobbyText(c, 19, 1, 0.82, 0.35, HEADING_FONT)
        title:SetPoint("TOP", 0, -14)
        title:SetText("Settings")
        local close = CreateFrame("Button", nil, c, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0)

        local y = -50
        local function box(text, note, onClick)
            local b = CheckBox(c, 26, text, onClick)
            b.label:SetFont(FONT, 13, "")
            b:SetPoint("TOPLEFT", 26, y)
            if note then
                local n = LobbyText(c, 11, 0.75, 0.72, 0.62)
                n:SetPoint("TOPLEFT", 58, y - 26)
                n:SetWidth(280)
                n:SetJustifyH("LEFT")
                n:SetText(note)
                y = y - 30
            end
            y = y - 36
            return b
        end
        c.sound = box("Sound effects", nil, function(_, on) UI.SetSound(on) end)
        c.minimap = box("Minimap button", nil, function(_, on)
            db.minimapHidden = not on
            UI.UpdateMinimapButton()
        end)
        c.notify = box("Tell me in chat when a table opens", nil, function(_, on) db.notify = on end)
        c.muck = box("Muck my losing hands", "Beaten at a showdown, your cards stay face down unless you were the one called.",
            function(_, on)
                db.muck = on
                UI.session:SetMuck(on)
            end)
        c.highlights = box("Post big hands to chat when I host", "A royal flush, four of a kind or a huge pot at your table is told in guild or group chat.",
            function(_, on) db.highlights = on end)
        c.emotes = box("Show emotes and things thrown", nil, function(_, on)
            db.emotes = on
            if not on then UI.StopThrow() end
            UI.Refresh()
        end)
        c.fourColor = box("Four-colour deck (blue diamonds, green clubs)", nil, function(_, on)
            db.fourColor = on
            UI.RedrawCards()
        end)
        c.showBB = box("Show chip amounts in big blinds", nil, function(_, on)
            db.showBB = on
            UI.Refresh()
        end)
        c.keys = box("Keyboard shortcuts on my turn", "F folds, C checks or calls, R raises the amount shown. Only while this window is open and it is your turn.",
            function(_, on)
                db.keys = on
                UI.Refresh()
            end)

        y = y - 12
        local sl = LobbyText(c, 13, 1, 0.93, 0.8)
        sl:SetPoint("TOPLEFT", 28, y)
        sl:SetText("Window size")
        c.scaleValue = LobbyText(c, 13, 1, 0.84, 0.3)
        c.scaleValue:SetPoint("TOPRIGHT", -30, y)
        c.scale = ArtSlider(c, 290, function(v)
            c.scaleValue:SetText(math.floor(v + 0.5) .. "%")
        end)
        c.scale:SetMinMaxValues(50, 160)
        c.scale:SetValueStep(5)
        if c.scale.SetObeyStepOnDrag then c.scale:SetObeyStepOnDrag(true) end
        c.scale:SetPoint("TOPLEFT", 34, y - 20)
        -- Resizing while dragging would move the slider under the mouse,
        -- so the new size is applied when the knob is let go.
        c.scale:SetScript("OnMouseUp", function(self)
            local v = tonumber(self:GetValue())
            if v then UI.SetScale(v / 100) end
            UI.RefreshSettings()
        end)

        y = y - 66
        local pl = LobbyText(c, 13, 1, 0.93, 0.8)
        pl:SetPoint("TOPLEFT", 28, y - 6)
        pl:SetText("Pause between hands")
        c.pace = PlaqueButton(c, "Normal", 110, 28, 13, nil, function()
            local sess = UI.session
            local order = ns.Session.PACE_ORDER
            local cur = (sess.isHost and sess.pace) or db.pace or "normal"
            local idx = 1
            for i, id in ipairs(order) do if id == cur then idx = i end end
            local nxt = order[(idx % #order) + 1]
            db.pace = nxt
            if sess.isHost then sess:SetPace(nxt) end
            UI.RefreshSettings()
        end)
        c.pace:SetPoint("TOPRIGHT", -26, y)
        c.paceNote = LobbyText(c, 11, 0.75, 0.72, 0.62)
        c.paceNote:SetPoint("TOPLEFT", 28, y - 26)
        c:Hide()
        UI.settings = c
    end
    if show == nil then show = not c:IsShown() end
    c:SetShown(show)
    if show and UI.cheat then UI.cheat:Hide() end
    if show and UI.profile then UI.profile:Hide() end
    UI.RefreshSettings()
end

---------------------------------------------------------------------------
-- Keyboard shortcuts (off unless turned on in Settings): F fold, C check
-- or call, R raise. Keys are only taken while it is your turn, and never
-- in combat.
---------------------------------------------------------------------------

UI.KEYS = { F = "foldBtn", C = "callBtn", R = "raiseBtn" }

function UI.CreateKeys(f)
    local k = CreateFrame("Frame", nil, f)
    UI.keyFrame = k
    k.safe = pcall(function()
        k:EnableKeyboard(false)
        k:SetPropagateKeyboardInput(true)
    end)
    local function inCombat() return InCombatLockdown and InCombatLockdown() end
    k:SetScript("OnKeyDown", function(self, key)
        if inCombat() then return end
        local name = UI.db.keys and UI.KEYS[key]
        local btn = name and UI[name]
        local take = btn and btn:IsShown() and UI.session:MyOptions() ~= nil
        self:SetPropagateKeyboardInput(not take)
        if take then
            btn:Click()
            -- hand the keyboard straight back
            C_Timer.After(0, function()
                if not inCombat() then pcall(self.SetPropagateKeyboardInput, self, true) end
            end)
        end
    end)
    -- Entering combat: let go of the keyboard while that is still allowed.
    k:RegisterEvent("PLAYER_REGEN_DISABLED")
    k:SetScript("OnEvent", function(self)
        pcall(self.SetPropagateKeyboardInput, self, true)
        pcall(self.EnableKeyboard, self, false)
        self.on = false
    end)
end

-- Called on every refresh: listen for keys only while they could do something.
function UI.UpdateKeys(myTurn)
    local k = UI.keyFrame
    if not k or not k.safe then return end
    local want = (UI.db.keys and myTurn and UI.frame:IsShown()) and true or false
    for key, name in pairs(UI.KEYS) do
        local b = UI[name]
        if b and b.keyHint then b.keyHint:SetShown(UI.db.keys and true or false) end
    end
    if want == (k.on or false) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    k.on = want
    pcall(k.EnableKeyboard, k, want)
    if not want then pcall(k.SetPropagateKeyboardInput, k, true) end
end

---------------------------------------------------------------------------
-- Emotes: a small picture that pops up over your seat for everyone.
---------------------------------------------------------------------------

UI.EMOTES = { "Thumbs up", "Laughing", "Shocked", "Crying", "Angry", "Clapping", "Heart", "Skull",
    "Cool", "Thinking", "Hurry up!", "Bluff?", "Cheers", "Good game", "Lucky", "On fire" }
UI.THROWS = { "Tomato", "Snowball", "Rose", "Mug of ale", "Fish", "Cream pie", "Sack of gold", "Firework" }
local THROW_SOUND = { "splat", "poof", "poof", "clink", "splat", "splat", "clink", "boom" }
local EMOTE_PAGES = { "Reactions", "More reactions", "Throw at a player" }

-- Where a seat's emotes are drawn: on the felt next to the seat, clear of
-- the portrait, the name plate, the tag and the cards. Offsets from the seat.
-- Beside the portrait for the bottom and top seats, above it for the upper
-- side seats, and under their own tag for the lower side seats (above would
-- put it under the next player's tag, where it reads as theirs).
local EMOTE_AT = { { -102, 26 }, { 0, -88 }, { 0, 92 }, { -102, 26 }, { 0, 92 }, { 0, -88 } }
function UI.EmoteXY(slot)
    return UI.SeatXY(slot, EMOTE_AT[slot][1], EMOTE_AT[slot][2])
end

-- Each reaction moves in its own way while it is up. t is seconds since
-- it settled; returns dx, dy, scale, rotation (radians).
local sin, abs, pi = math.sin, math.abs, math.pi
local function beat(t, rate)       -- a quick double thump, like a heart
    local ph = (t * rate) % 1
    return (ph < 0.15 and sin(ph / 0.15 * pi) or 0) + (ph > 0.25 and ph < 0.4 and 0.6 * sin((ph - 0.25) / 0.15 * pi) or 0)
end
local EMOTE_MOVES = {
    function(t) return 0, 6 * abs(sin(t * 7)), 1, 0.1 * sin(t * 7) end,                    -- thumbs up: pumps
    function(t) return 0, 3 * abs(sin(t * 16)), 1, 0.13 * sin(t * 16) end,                 -- laughing: shakes
    function(t) return 1.5 * sin(t * 40), 0, 1 + 0.18 * math.max(0, 1 - t * 2.5), 0 end,   -- shocked: jumps, trembles
    function(t) return 0, -3 * abs(sin(t * 3)), 1, 0.08 * sin(t * 3) end,                  -- crying: sags and sways
    function(t) return 3 * sin(t * 38), 0, 1.04 + 0.04 * sin(t * 9), 0 end,                -- angry: rattles
    function(t) return 0, 0, 1 + 0.12 * abs(sin(t * 12)), 0.06 * sin(t * 12) end,          -- clapping
    function(t) return 0, 0, 1 + 0.16 * beat(t, 1.4), 0 end,                               -- heart: beats
    function(t) return 0, 4 * abs(sin(t * 9)), 1, 0.16 * sin(t * 4.5) end,                 -- skull: chatters
    function(t) return 0, 0, 1, 0.16 * sin(t * 2.5) end,                                   -- cool: slow nod
    function(t) return 2 * sin(t * 2), 2 * sin(t * 4), 1, 0.12 + 0.08 * sin(t * 2) end,    -- thinking: tilts
    function(t) return 0, -2 * abs(sin(t * 1.6)), 1, 0.2 * sin(t * 1.6) end,               -- hurry up: nods off
    function(t) return 6 * sin(t * 3), 0, 1, 0.05 * sin(t * 3) end,                        -- bluff?: slides side to side
    function(t) return 0, 3 * abs(sin(t * 6)), 1 + 0.06 * abs(sin(t * 6)), 0.18 * sin(t * 6) end,  -- cheers: swings
    function(t) return 0, 4 * sin(t * 14), 1, 0 end,                                       -- good game: shakes hands
    function(t) return 0, 2 * sin(t * 4), 1, t < 0.6 and (t / 0.6) * 2 * pi or 0 end,      -- lucky: spins once
    function(t) return sin(t * 31), 1.5 * sin(t * 23), 1 + 0.07 * sin(t * 27) * sin(t * 11), 0.04 * sin(t * 19) end,  -- on fire: flickers
}
UI.EMOTE_MOVES = EMOTE_MOVES
UI.EMOTE_HOLD = 2.6        -- seconds a reaction stays up, moving
UI.EMOTE_FPS = 8           -- painted frames a second

local function Rotate(tex, angle)
    if tex.SetRotation then tex:SetRotation(angle) end
end

function UI.CreateEmotes(t)
    local btn = CreateFrame("Button", nil, t)
    btn:SetSize(30, 30)
    btn:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -138, 136)
    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetAllPoints()
    SetEmote(btn.icon, 2)
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    SetEmote(hl, 2)
    hl:SetBlendMode("ADD")
    hl:SetAlpha(0.35)
    UI.emoteBtn = btn

    local pop = CreateFrame("Frame", nil, t, BACKDROP)
    -- one low row above the button, right of your own cards and below the
    -- seat above, so it covers no player; the arrow turns to the next page
    pop:SetSize(8 * 27 + 8 + 22, 40)
    pop:SetPoint("BOTTOMRIGHT", btn, "TOPRIGHT", 128, 4)
    pop:SetFrameLevel(t:GetFrameLevel() + 60)
    pop:EnableMouse(true)
    SetBackdrop(pop, { 0.04, 0.04, 0.07, 0.96 }, "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", 12)
    pop.page = 1
    pop.cells = {}
    for i = 1, 8 do
        local e = CreateFrame("Button", nil, pop)
        e:SetSize(26, 26)
        e:SetPoint("LEFT", 6 + (i - 1) * 27, 0)
        e.tex = e:CreateTexture(nil, "ARTWORK")
        e.tex:SetAllPoints()
        e.hl = e:CreateTexture(nil, "HIGHLIGHT")
        e.hl:SetAllPoints()
        e.hl:SetBlendMode("ADD")
        e.hl:SetAlpha(0.4)
        e:SetScript("OnClick", function(self)
            local id = self.id
            if id <= #UI.EMOTES then
                UI.session:Emote(id)
                pop:Hide()
            elseif UI.throwAt then
                UI.session:Emote(id, UI.throwAt)        -- the player was picked first
                UI.StopThrow()
            else
                UI.StartThrow(id)                       -- now pick who gets it
            end
        end)
        e:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(UI.EMOTES[self.id] or UI.THROWS[self.id - #UI.EMOTES])
            if self.id > #UI.EMOTES then
                GameTooltip:AddLine(UI.throwAt and ("Throw it at " .. UI.throwAt .. ".") or "Click it, then click a player.", 0.8, 0.8, 0.8, true)
            end
            GameTooltip:Show()
        end)
        e:SetScript("OnLeave", function() GameTooltip:Hide() end)
        pop.cells[i] = e
    end
    local nextBtn = CreateFrame("Button", nil, pop)
    nextBtn:SetSize(20, 30)
    nextBtn:SetPoint("RIGHT", -4, 0)
    nextBtn.text = LobbyText(nextBtn, 20, 1, 0.82, 0.35, HEADING_FONT)
    nextBtn.text:SetPoint("CENTER", 0, 1)
    nextBtn.text:SetText(">")
    nextBtn:SetScript("OnClick", function() UI.EmotePage(pop.page % #EMOTE_PAGES + 1) end)
    nextBtn:SetScript("OnEnter", function(self)
        self.text:SetTextColor(1, 1, 1)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(EMOTE_PAGES[pop.page] .. " (" .. pop.page .. " of " .. #EMOTE_PAGES .. ")")
        GameTooltip:AddLine("Next: " .. EMOTE_PAGES[pop.page % #EMOTE_PAGES + 1], 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    nextBtn:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 0.82, 0.35) GameTooltip:Hide() end)
    pop:Hide()
    pop:SetScript("OnHide", function() if not UI.throwId then UI.throwAt = nil end end)
    UI.emotePop = pop
    UI.EmotePage(1)
    btn:SetScript("OnClick", function()
        if UI.throwId then UI.StopThrow() return end
        UI.throwAt = nil
        if not pop:IsShown() then UI.EmotePage(pop.page == 3 and 1 or pop.page) end
        pop:SetShown(not pop:IsShown())
    end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Emotes")
        GameTooltip:AddLine("React, or throw something at another player. You can also click a player's portrait.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- "Click a player": shown while something is in your hand
    local hint = CreateFrame("Frame", nil, t, BACKDROP)
    hint:SetSize(230, 30)
    hint:SetPoint("BOTTOMRIGHT", btn, "TOPRIGHT", 128, 4)
    hint:SetFrameLevel(t:GetFrameLevel() + 60)
    SetBackdrop(hint, { 0.04, 0.04, 0.07, 0.96 }, "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", 12)
    hint.icon = hint:CreateTexture(nil, "ARTWORK")
    hint.icon:SetSize(24, 24)
    hint.icon:SetPoint("LEFT", 8, 0)
    hint.text = LobbyText(hint, 12, 1, 0.93, 0.8)
    hint.text:SetPoint("LEFT", 38, 0)
    hint:Hide()
    UI.throwHint = hint

    UI.emoteSprites, UI.throwTargets, UI.emoteGen = {}, {}, 0
end

function UI.EmotePage(page)
    local pop = UI.emotePop
    pop.page = page
    for i, e in ipairs(pop.cells) do
        e.id = (page - 1) * 8 + i
        SetEmote(e.tex, e.id)
        SetEmote(e.hl, e.id)
    end
end

-- Something has been picked to throw: the other players' portraits light
-- up until one is clicked (or the emote button is pressed again).
function UI.StartThrow(id)
    UI.throwId, UI.throwAt = id, nil
    UI.emotePop:Hide()
    SetEmote(UI.throwHint.icon, id)
    UI.throwHint.text:SetText("Click a player to throw it at")
    UI.throwHint:Show()
    UI.emoteGen = UI.emoteGen + 1
    local gen = UI.emoteGen
    C_Timer.After(12, function() if UI.emoteGen == gen and UI.throwId == id then UI.StopThrow() end end)
    UI.UpdateThrowTargets()
end

function UI.StopThrow()
    UI.throwId, UI.throwAt = nil, nil
    if UI.throwHint then UI.throwHint:Hide() end
    if UI.emotePop then UI.emotePop:Hide() end
    UI.UpdateThrowTargets()
end

-- A click-through-proof button over each other player's portrait. Clicking
-- it throws what you hold, or opens the picker to choose what to throw.
function UI.UpdateThrowTargets()
    if not UI.felt or not UI.throwTargets then return end
    local sess = UI.session
    local v = sess and sess.view
    local seated = false
    if v then for _, s in ipairs(v.seats) do if s.name == sess.me then seated = true end end end
    local used = {}
    if seated and UI.slotOf and UI.db.emotes ~= false then
        for name, slot in pairs(UI.slotOf) do
            if name ~= sess.me then
                local b = UI.throwTargets[slot]
                if not b then
                    b = CreateFrame("Button", nil, UI.felt)
                    b:SetSize(70, 70)
                    b:SetFrameLevel(UI.felt:GetFrameLevel() + 30)
                    b.ring = b:CreateTexture(nil, "OVERLAY")
                    b.ring:SetTexture(MEDIA .. "glow.blp")
                    b.ring:SetPoint("CENTER")
                    b.ring:SetSize(112, 112)
                    b.ring:SetBlendMode("ADD")
                    b.ring:SetVertexColor(1, 0.85, 0.3)
                    local bh = b:CreateTexture(nil, "HIGHLIGHT")
                    bh:SetTexture(MEDIA .. "glow.blp")
                    bh:SetPoint("CENTER")
                    bh:SetSize(120, 120)
                    bh:SetBlendMode("ADD")
                    bh:SetVertexColor(1, 0.95, 0.6)
                    b:SetScript("OnClick", function(self)
                        if UI.throwId then
                            UI.session:Emote(UI.throwId, self.who)
                            UI.StopThrow()
                        else
                            UI.throwAt = self.who
                            UI.EmotePage(3)
                            UI.emotePop:Show()
                        end
                    end)
                    b:SetScript("OnEnter", function(self)
                        GameTooltip:SetOwner(self, "ANCHOR_TOP")
                        GameTooltip:AddLine(UI.throwId and ("Throw it at " .. self.who) or ("Throw something at " .. self.who))
                        GameTooltip:Show()
                    end)
                    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    UI.throwTargets[slot] = b
                end
                local x, y = UI.SeatXY(slot, 0, 24)
                b:ClearAllPoints()
                b:SetPoint("CENTER", UI.felt, "CENTER", x, y)
                b.who = name
                b.ring:SetShown(UI.throwId ~= nil)
                b:Show()
                used[slot] = true
            end
        end
    end
    for slot, b in pairs(UI.throwTargets) do if not used[slot] then b:Hide() end end
    if not seated and UI.throwId then UI.throwId = nil UI.throwHint:Hide() end
end

local function EmoteSprite(key)
    local sp = UI.emoteSprites[key]
    if not sp then
        sp = CreateFrame("Frame", nil, UI.felt)
        sp:SetFrameLevel(UI.felt:GetFrameLevel() + 40)
        sp.tex = sp:CreateTexture(nil, "OVERLAY")
        sp.tex:SetAllPoints()
        sp.gen = 0
        UI.emoteSprites[key] = sp
    end
    sp.gen = sp.gen + 1
    Rotate(sp.tex, 0)
    sp:SetAlpha(1)
    return sp, sp.gen
end

-- id 1-16: a reaction beside the player's own seat, never over a portrait
-- or a name plate. id 17-24 with a target: thrown across the table, and
-- that one does hit the target's portrait (the name plate stays clear).
function UI.ShowEmote(name, id, target)
    if not UI.felt or not UI.slotOf or not UI.frame:IsShown() or UI.db.emotes == false then return end
    local slot = UI.slotOf[name]
    if not slot then return end
    if id > #UI.EMOTES then
        local to = target and UI.slotOf[target]
        if to and UI.THROWS[id - #UI.EMOTES] then UI.ShowThrow(slot, to, id) end
        return
    end
    if not UI.EMOTES[id] then return end
    local sp, gen = EmoteSprite(slot)
    local x, y = UI.EmoteXY(slot)
    -- the painted frames loop for as long as the emote is up
    local born, shownFrame = GetTime(), 0
    SetEmoteFrame(sp.tex, id, 0)
    local function place(size, dy, alpha, dx)
        if sp.gen ~= gen then return end
        local frame = math.floor((GetTime() - born) * UI.EMOTE_FPS) % 4
        if frame ~= shownFrame then
            shownFrame = frame
            SetEmoteFrame(sp.tex, id, frame)
        end
        sp:SetSize(size, size)
        sp:ClearAllPoints()
        sp:SetPoint("CENTER", UI.felt, "CENTER", x + (dx or 0), y + (dy or 0))
        if alpha then sp:SetAlpha(alpha) end
    end
    place(18, 0, 1)
    sp:Show()
    Sound("emote")
    local move = EMOTE_MOVES[id]
    -- springs out past full size, settles, plays its own little motion, fades
    Tween(0.2, function(p) place(18 + 46 * p) end, function()
        Tween(0.25, function(p) place(64 - 8 * p) end, function()
            Tween(UI.EMOTE_HOLD, function(p)
                if sp.gen ~= gen then return end
                local dx, dy, scale, rot = move(p * UI.EMOTE_HOLD)
                place(56 * (scale or 1), dy, nil, dx)
                Rotate(sp.tex, rot or 0)
            end, function()
                if sp.gen == gen then Rotate(sp.tex, 0) end
                Tween(0.45, function(p) place(56 - 10 * p, 10 * p, 1 - p) end, function()
                    if sp.gen == gen then sp:Hide() end
                end)
            end, 0, nil, "linear")
        end, 0, nil, "out")
    end, 0, nil, "out")
end

function UI.ShowThrow(from, to, id)
    local sp, gen = EmoteSprite("throw" .. from)
    local x1, y1 = UI.SeatXY(from, 0, 24)
    local x2, y2 = UI.SeatXY(to, 0, 24)       -- it hits the target's portrait
    local dist = math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    local arc = 40 + dist * 0.12
    local spin = (x2 >= x1 and -1 or 1) * math.pi * 2 * (dist > 300 and 2 or 1)
    local function place(x, y, size)
        if sp.gen ~= gen then return end
        sp:SetSize(size, size)
        sp:ClearAllPoints()
        sp:SetPoint("CENTER", UI.felt, "CENTER", x, y)
    end
    SetEmote(sp.tex, id)
    place(x1, y1, 30)
    sp:Show()
    Sound("throw")
    local dur = 0.45 + dist / 900
    -- drawn back for a moment, then through the air, turning as it goes
    Tween(0.16, function(p) place(x1 - (x2 - x1) / dist * 10 * p, y1 + 6 * p, 30 + 12 * p) end, function()
        local sx, sy = x1 - (x2 - x1) / dist * 10, y1 + 6
        Tween(dur, function(p)
            place(sx + (x2 - sx) * p, sy + (y2 - sy) * p + arc * math.sin(math.pi * p), 42 + 8 * math.sin(math.pi * p))
            if sp.gen == gen then Rotate(sp.tex, spin * p) end
        end, function()
            if sp.gen ~= gen then return end
            Rotate(sp.tex, 0)
            SetEmote(sp.tex, id + 8)                -- what it looks like once it has landed
            Sound(THROW_SOUND[id - #UI.EMOTES] or "splat")
            Tween(0.14, function(p) place(x2, y2, 34 + 46 * p) end, function()
                Tween(0.35, function(p) place(x2 + math.sin(p * math.pi * 5) * 4 * (1 - p), y2, 80 - 12 * p) end, function()
                    Tween(0.5, function(p)
                        place(x2, y2 - 8 * p, 68)
                        if sp.gen == gen then sp:SetAlpha(1 - p) end
                    end, function() if sp.gen == gen then sp:Hide() end end, 1.1, nil, "in")
                end, 0, nil, "linear")
            end, 0, nil, "out")
        end, 0, nil, "inOut")
    end, 0, nil, "out")
end

-- A Hold'em page in the game's own options (Options > AddOns), where
-- people look for an addon's settings. It leads to the addon's windows.
function UI.RegisterOptions()
    if UI.optionsPanel then return end
    local p = CreateFrame("Frame", "HoldemOptionsPanel")
    p.name = "Hold'em"
    UI.optionsPanel = p
    local title = p:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Hold'em" .. (ns.version and ("  |cff9d9d9d" .. ns.version .. "|r") or ""))
    local sub = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    sub:SetWidth(560)
    sub:SetJustifyH("LEFT")
    sub:SetText("Texas Hold'em and Omaha with friends in your party, raid or guild, or against computer players. Chips are pretend: no gold is ever moved.")
    local function open(what)
        if SettingsPanel and SettingsPanel:IsShown() and not (InCombatLockdown and InCombatLockdown()) then
            pcall(HideUIPanel, SettingsPanel)
        elseif InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() and not (InCombatLockdown and InCombatLockdown()) then
            pcall(HideUIPanel, InterfaceOptionsFrame)
        end
        UI.frame:Show()
        UI.Refresh()
        if what == "settings" then UI.ToggleSettings(true) elseif what == "record" then UI.ToggleProfile(true) end
    end
    local last
    for i, b in ipairs{ { "Open Hold'em", nil }, { "Settings", "settings" }, { "My record", "record" } } do
        local btn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        btn:SetSize(170, 26)
        if last then btn:SetPoint("LEFT", last, "RIGHT", 10, 0) else btn:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -18) end
        btn:SetText(b[1])
        btn:SetScript("OnClick", function() open(b[2]) end)
        last = btn
        if i == 1 then p.first = btn end
    end
    local help = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    help:SetPoint("TOPLEFT", p.first, "BOTTOMLEFT", 0, -22)
    help:SetWidth(560)
    help:SetJustifyH("LEFT")
    help:SetSpacing(4)
    help:SetText("|cffffd100/holdem|r opens the window, and so does the minimap button.\n"
        .. "|cffffd100/holdem help|r lists every command.\n\n"
        .. "Sound, window size, key shortcuts, the four-colour deck, amounts in big blinds, emotes and chat notices are all under Settings.")
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local cat = Settings.RegisterCanvasLayoutCategory(p, "Hold'em")
        Settings.RegisterAddOnCategory(cat)
        UI.optionsCategory = cat
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(p)
    end
end

function UI.CreateMinimapButton()
    if not Minimap or UI.minimapBtn then return end
    local b = CreateFrame("Button", "HoldemMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture(MEDIA .. "minimap.blp")
    icon:SetSize(21, 21)
    icon:SetPoint("CENTER", 0, 0)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local function place()
        local a = math.rad(UI.db.minimapAngle or 215)
        local r = (Minimap:GetWidth() or 140) / 2 + 10
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
    end
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            UI.db.minimapAngle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            UI.SetSound(not UI.db.sound)
            ns.Print("Sound effects " .. (UI.db.sound and "on." or "off."))
        else
            UI.Toggle()
        end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Hold'em")
        local s = UI.session
        if s.host then
            GameTooltip:AddLine("Seated at " .. s.host .. "'s table", 1, 1, 1)
        else
            local n = 0
            for _ in pairs(s.tables) do n = n + 1 end
            GameTooltip:AddLine(n > 0 and (n .. " open table" .. (n > 1 and "s" or "")) or "No open tables found", 1, 1, 1)
        end
        GameTooltip:AddLine("Left-click: open or close", 0.7, 0.7, 0.7)
        GameTooltip:AddLine("Right-click: sound on or off", 0.7, 0.7, 0.7)
        GameTooltip:AddLine("Drag: move this button", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.minimapBtn = b
    place()
    UI.UpdateMinimapButton()
end

function UI.UpdateMinimapButton()
    if UI.minimapBtn then UI.minimapBtn:SetShown(not UI.db.minimapHidden) end
end

UI.REBUY_CHOICES = { -1, 0, 1, 2, 3, 5 }
UI.TOURNEY_CHOICES = { 0, 3, 5, 10 }
function UI.TourneyLabel(n)
    if not n or n <= 0 then return "Off" end
    return n .. " min levels"
end
function UI.RebuyLabel(n)
    n = tonumber(n) or -1
    if n < 0 then return "Unlimited" elseif n == 0 then return "Off" end
    return tostring(n)
end
local function RebuyInfo(n)
    n = tonumber(n) or -1
    if n < 0 then return "Unlimited rebuys" elseif n == 0 then return "No rebuys" end
    return n == 1 and "1 rebuy" or (n .. " rebuys")
end

function UI.CreateLobby(f)
    local l = CreateFrame("Frame", nil, f)
    UI.lobby = l
    l:SetAllPoints()
    l:SetFrameLevel(f:GetFrameLevel() + 30)
    l:EnableMouse(true)
    l:RegisterForDrag("LeftButton")
    l:SetScript("OnDragStart", function() f:StartMoving() end)
    l:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
    local bg = l:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(LOBBY .. "bg.blp")
    local db = UI.db
    local function At(obj, x, y, point)
        obj:SetPoint(point or "CENTER", l, "TOPLEFT", x, -y)
    end

    local close = CreateFrame("Button", nil, l)
    close:SetSize(42, 40)
    At(close, 847, 32)
    local x = LobbyIcon(close, "close", 26)
    x:SetPoint("CENTER")
    local xhl = LobbyIcon(close, "close", 26)
    xhl:SetPoint("CENTER")
    xhl:SetDrawLayer("HIGHLIGHT")
    xhl:SetBlendMode("ADD")
    close:SetScript("OnClick", function() f:Hide() end)

    -- Host a table
    local h1 = LobbyText(l, 22, 1, 0.82, 0.35, HEADING_FONT)
    h1:SetText("Host a table")
    At(h1, 197, 104)
    local fields = {
        { key = "game", label = "Game", icon = "cards" },
        { key = "stack", label = "Starting chips", icon = "chips" },
        { key = "sb", label = "Small blind", icon = "small" },
        { key = "bb", label = "Big blind", icon = "big" },
        { key = "maxSeats", label = "Seats (2-6)", icon = "chair" },
        { key = "turnTime", label = "Turn timer (sec)", icon = "timer" },
        { key = "rebuys", label = "Rebuys per player", icon = "rebuy" },
        { key = "tourney", label = "Tournament", icon = "cards" },
    }
    UI.hostFields = {}
    for i, fd in ipairs(fields) do
        local y = 143 + (i - 1) * 33
        local ic = LobbyIcon(l, fd.icon, 30)
        At(ic, 64, y)
        local lab = LobbyText(l, 15, 1, 0.93, 0.8)
        lab:SetText(fd.label)
        At(lab, 94, y, "LEFT")
        if fd.key == "game" then
            -- Texas Hold'em, or Omaha: four cards each and pot-limit betting.
            local b
            b = PlaqueButton(l, "", 124, 30, 13, nil, function()
                db.game = db.game ~= "omaha" and "omaha" or nil
                UI.RefreshLobby()
            end)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            At(b, 264, y)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine("Game")
                GameTooltip:AddLine("Hold'em: two cards each, bet as much as you like.", 0.8, 0.8, 0.8, true)
                GameTooltip:AddLine("Omaha: four cards each. Your hand is exactly two of them plus three from the table, and no bet can be bigger than the pot.", 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            UI.gameChoice = b
        elseif fd.key == "tourney" then
            -- Off, or a tournament with blinds going up every 3, 5 or 10 minutes.
            local b
            b = PlaqueButton(l, "", 124, 30, 12, nil, function(_, button)
                local i0 = 1
                for k, v in ipairs(UI.TOURNEY_CHOICES) do if v == (db.tourney or 0) then i0 = k end end
                local n = #UI.TOURNEY_CHOICES
                i0 = button == "RightButton" and ((i0 - 2) % n + 1) or (i0 % n + 1)
                db.tourney = UI.TOURNEY_CHOICES[i0]
                UI.RefreshLobby()
            end)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            At(b, 264, y)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine("Tournament")
                GameTooltip:AddLine("Everyone starts with the same chips and plays until one player has them all. The blinds go up on a clock, there are no rebuys, nobody can join once the first hand is dealt, and players are ranked as they go out.", 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            UI.tourneyChoice = b
        elseif fd.key == "rebuys" then
            -- Cycles Unlimited, Off, 1, 2, 3, 5. Right-click goes back.
            local b
            b = PlaqueButton(l, "", 104, 30, 13, nil, function(_, button)
                local i0 = 1
                for k, v in ipairs(UI.REBUY_CHOICES) do if v == db.rebuys then i0 = k end end
                local n = #UI.REBUY_CHOICES
                i0 = button == "RightButton" and ((i0 - 2) % n + 1) or (i0 % n + 1)
                db.rebuys = UI.REBUY_CHOICES[i0]
                b:SetText(UI.RebuyLabel(db.rebuys))
            end)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            At(b, 280, y)
            b:SetText(UI.RebuyLabel(db.rebuys))
            UI.rebuyChoice = b
        else
            local e = GoldBox(l, 88, 28)
            At(e, 282, y)
            e:SetText(tostring(db[fd.key]))
            UI.hostFields[fd.key] = e
        end
        if i < #fields then Divider(l, 48, 324, y + 16.5) end
    end

    -- Where to open it: your party or raid, or the whole guild.
    UI.scopeBtns = {}
    local function scopeBtn(scope, label, icon, x)
        local b = PlaqueButton(l, label, 86, 36, 12, icon, function()
            db.scope = scope
            UI.RefreshLobby()
        end)
        At(b, x, 414)
        b.scope = scope
        UI.scopeBtns[#UI.scopeBtns + 1] = b
    end
    scopeBtn("group", "Party", nil, 98)
    scopeBtn("guild", "Guild", nil, 186)
    scopeBtn("practice", "Practice", nil, 274)
    local open = PlaqueButton(l, "Open table", 262, 66, 21, "cards", function()
        local opts = {}
        for key, e in pairs(UI.hostFields) do opts[key] = tonumber(e:GetText()) or db[key] end
        opts.maxSeats = math.max(2, math.min(6, opts.maxSeats))
        opts.turnTime = math.max(10, math.min(300, opts.turnTime))
        opts.stack = math.max(1, opts.stack)
        opts.sb = math.max(1, opts.sb)
        opts.bb = math.max(opts.sb, opts.bb)
        for k, v in pairs(opts) do db[k] = v end
        opts.rebuys = db.rebuys or -1
        opts.tourney = db.tourney or 0
        opts.game = db.game == "omaha" and "omaha" or nil
        opts.scope = db.scope == "guild" and "guild" or "group"
        if db.scope == "practice" then
            -- alone against computer players, who fill the other seats
            opts.practice, opts.bots = true, opts.maxSeats - 1
        elseif opts.scope == "guild" and not ns.Net.InGuild() then
            UI.session:Log("|cffff8040You're not in a guild. Pick Party / Raid instead.|r")
            UI.Refresh()
            return
        elseif opts.scope == "group" and not ns.Net.GroupChannel() then
            UI.session:Log("|cffff8040Join a party or raid first, or pick Guild to open the table to your guild.|r")
            UI.Refresh()
            return
        end
        opts.theme = db.theme or "tavern"
        opts.pace = db.pace
        UI.session:OpenTable(opts)
        UI.Refresh()
    end)
    At(open, 186, 474)
    UI.openBtn = open

    -- Tables in your group
    local h2 = LobbyText(l, 22, 1, 0.82, 0.35, HEADING_FONT)
    h2:SetText("Open tables")
    At(h2, 538, 107)
    local refresh = PlaqueButton(l, "Refresh", 128, 44, 16, "refresh", function() UI.session:FindTables() end)
    At(refresh, 782, 107)
    UI.tableRows = {}
    for i = 1, 4 do
        local y = 178 + (i - 1) * 84
        local row = CreateFrame("Frame", nil, l)
        row:SetSize(470, 80)
        At(row, 606, y)
        local pt = row:CreateTexture(nil, "ARTWORK", nil, 1)
        pt:SetSize(52, 52)
        pt:SetPoint("CENTER", row, "LEFT", 44, 0)
        CircleMask(row, pt)
        row.portrait = pt
        local ring = row:CreateTexture(nil, "ARTWORK", nil, 2)
        ring:SetTexture(LOBBY .. "ring.blp")
        ring:SetSize(70, 70)
        ring:SetPoint("CENTER", pt)
        row.name = LobbyText(row, 18, 1, 0.9, 0.7, HEADING_FONT)
        row.name:SetPoint("LEFT", 88, 12)
        row.info = LobbyText(row, 13, 0.85, 0.85, 0.8)
        row.info:SetPoint("LEFT", 88, -10)
        row.rebuys = LobbyText(row, 11, 0.75, 0.72, 0.62)
        row.rebuys:SetPoint("LEFT", 88, -28)
        row.join = PlaqueButton(row, "Join", 118, 36, 17, nil, function()
            if row.host then UI.session:Join(row.host) end
        end)
        row.join:SetPoint("RIGHT", -6, 14)
        row.watch = PlaqueButton(row, "Watch", 118, 26, 12, nil, function()
            if row.host then UI.session:Watch(row.host) UI.Refresh() end
        end)
        row.watch:SetPoint("RIGHT", -6, -20)
        local d = row:CreateTexture(nil, "ARTWORK")
        d:SetTexture(LOBBY .. "divider.blp")
        d:SetSize(450, 28)
        d:SetPoint("CENTER", row, "BOTTOM", 0, -2)
        row.divider = d
        row:Hide()
        UI.tableRows[i] = row
    end
    -- More than four tables: the wheel (or the button) moves through the list.
    UI.lobbyFirst = 0
    function UI.ScrollLobby(by)
        local n = 0
        for _ in pairs(UI.session.tables) do n = n + 1 end
        local max = math.max(0, n - #UI.tableRows)
        local to
        if by == "next" then
            to = (UI.lobbyFirst >= max) and 0 or math.min(max, UI.lobbyFirst + #UI.tableRows)
        else
            to = UI.lobbyFirst + by
        end
        UI.lobbyFirst = math.max(0, math.min(max, to))
        UI.RefreshLobby()
    end
    local wheel = CreateFrame("Frame", nil, l)
    wheel:SetSize(480, 340)
    At(wheel, 606, 304)
    wheel:SetFrameLevel(l:GetFrameLevel() + 1)
    wheel:EnableMouseWheel(true)
    wheel:SetScript("OnMouseWheel", function(_, delta) UI.ScrollLobby(delta > 0 and -1 or 1) end)
    UI.moreTables = PlaqueButton(l, "More tables", 210, 22, 11, nil, function() UI.ScrollLobby("next") end)
    At(UI.moreTables, 606, 480)
    UI.moreTables:Hide()
    UI.noTables = LobbyText(l, 15, 0.85, 0.85, 0.8)
    UI.noTables:SetText("No tables found yet.\n\nAsk a friend in your group or guild to open one,\nor open your own.")
    UI.noTables:SetWidth(420)
    UI.noTables:SetJustifyH("CENTER")
    At(UI.noTables, 606, 290)
    UI.lobbyStatus = LobbyText(l, 12, 1, 0.75, 0.45)
    UI.lobbyStatus:SetWidth(470)
    UI.lobbyStatus:SetJustifyH("CENTER")
    At(UI.lobbyStatus, 606, 500)

    local note = LobbyText(l, 13, 0.95, 0.88, 0.7)
    note:SetText("Everyone needs the Hold'em addon and must be in your party, raid or guild.\nChips are pretend: no gold ever changes hands.")
    note:SetWidth(700)
    note:SetJustifyH("CENTER")
    At(note, 440, 578)
end

function UI.RefreshLobby()
    local s = UI.session
    local list = {}
    for _, t in pairs(s.tables) do list[#list + 1] = t end
    table.sort(list, function(a, b) return a.host < b.host end)
    UI.lobbyFirst = math.max(0, math.min(UI.lobbyFirst or 0, #list - #UI.tableRows))
    local first = UI.lobbyFirst
    UI.moreTables:SetShown(#list > #UI.tableRows)
    UI.tableRows[#UI.tableRows].divider:SetShown(#list <= #UI.tableRows)   -- the pager sits there
    if #list > #UI.tableRows then
        UI.moreTables:SetText(("Tables %d to %d of %d  ·  more"):format(first + 1, math.min(#list, first + #UI.tableRows), #list))
    end
    for i, row in ipairs(UI.tableRows) do
        local t = list[i + first]
        if t then
            row.host = t.host
            row.name:SetText(t.host .. "'s table")
            if t.scope == "guild" then
                row.info:SetText(string.format("|cff7fe07fGuild table|r  ·  Blinds %s/%s  ·  %d/%d seats",
                    Comma(t.sb), Comma(t.bb), t.count or 0, t.maxSeats or 6))
            else
                row.info:SetText(string.format("Blinds %s/%s  ·  %d/%d seats  ·  %s chips",
                    Comma(t.sb), Comma(t.bb), t.count or 0, t.maxSeats or 6, Comma(t.stack)))
            end
            row.rebuys:SetText(RebuyInfo(t.rebuys) .. " per player")
            if t.game == "omaha" then row.rebuys:SetText("|cffffd100Omaha|r  ·  " .. row.rebuys:GetText()) end
            if (t.tourney or 0) > 0 then
                row.rebuys:SetText(t.started and "|cffffd100Tournament|r  ·  started, watch only"
                    or ("|cffffd100" .. (t.game == "omaha" and "Omaha tournament" or "Tournament") .. "|r  ·  " .. t.tourney .. " min levels"))
            end
            UI.SetPortrait(row.portrait, t.host)
            local pending = s.pendingHost == t.host
            row.join:SetText(pending and "..." or "Join")
            row.join:SetActive(not pending and t.count < (t.maxSeats or 6) and not t.started)
            row:Show()
        else
            row:Hide()
        end
    end
    UI.noTables:SetShown(#list == 0)
    UI.tourneyChoice:SetText(UI.TourneyLabel(UI.db.tourney))
    UI.gameChoice:SetText(UI.db.game == "omaha" and "Omaha" or "Hold'em")
    local tourney = (UI.db.tourney or 0) > 0
    UI.rebuyChoice:SetText(tourney and "Off" or UI.RebuyLabel(UI.db.rebuys))
    UI.rebuyChoice:SetActive(not tourney)
    for _, b in ipairs(UI.scopeBtns) do b:SetActive(true) b:SetSelected(b.scope == (UI.db.scope or "group")) end
    UI.openBtn:SetText(UI.db.scope == "practice" and "Practice" or "Open table")
    local last = s.log[#s.log]
    UI.lobbyStatus:SetText(last or "")
end

---------------------------------------------------------------------------
-- Table
---------------------------------------------------------------------------

-- Positions are offsets from the centre of the table texture (y up).
-- Slot 1 is you at the bottom, then clockwise.
local SLOTS = { { 0, -165 }, { -330, -95 }, { -330, 85 }, { 0, 165 }, { 330, 85 }, { 330, -95 } }
local BETS = { { -110, -92 }, { -178, -50 }, { -178, 50 }, { 10, 100 }, { 178, 50 }, { 178, -50 } }
local DEALER = { { 70, -110 }, { -250, -40 }, { -250, 40 }, { 80, 118 }, { 250, 40 }, { 250, -40 } }
local LAYOUT = {
    [1] = { 1 }, [2] = { 1, 4 }, [3] = { 1, 3, 5 }, [4] = { 1, 2, 4, 6 },
    [5] = { 1, 2, 3, 5, 6 }, [6] = { 1, 2, 3, 4, 5, 6 },
}
local POT_XY = { -90, 58 }
local DECK_XY = { 0, 30 }

local TAGS = {
    call = { "CALL", 0.24, 0.66, 0.27 }, check = { "CHECK", 0.2, 0.55, 0.5 },
    bet = { "BET", 0.9, 0.5, 0.12 }, raise = { "RAISE", 0.9, 0.5, 0.12 },
    allin = { "ALL-IN", 0.8, 0.12, 0.14 }, fold = { "FOLD", 0.42, 0.42, 0.42 },
    sb = { "SMALL BLIND", 0.36, 0.36, 0.4 }, bb = { "BIG BLIND", 0.36, 0.36, 0.4 },
}

-- Finds a unit token (player, party1, raid3...) for a seated name, for portraits.
local function UnitFor(name)
    local same = ns.Net.SameName
    if same(name, UnitName("player")) then return "player" end
    local units = {}
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do units[#units + 1] = "raid" .. i end
    else
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    for _, u in ipairs(units) do
        if UnitExists(u) and (same(name, UnitName(u)) or (GetUnitName and same(name, GetUnitName(u, true)))) then
            return u
        end
    end
end
UI.UnitFor = UnitFor

-- Portrait for a player: their live character portrait when they're in
-- your group, otherwise their class crest from the guild roster.
function UI.SetPortrait(tex, name)
    -- a computer player wears the face of one of the painted court cards
    local bot = UI.session and UI.session.bots and UI.session.bots[name]
    if bot then
        local col = Cards.RANKS:find(bot.art:sub(1, 1), 1, true) - 1
        local row = Cards.SUITS:find(bot.art:sub(2, 2), 1, true) - 1
        local x, y = col * 156, row * 220
        tex:SetTexture(MEDIA .. "cards.blp")
        tex:SetTexCoord((x + 50) / 2048, (x + 140) / 2048, (y + 26) / 1024, (y + 116) / 1024)
        return
    end
    local unit = UnitFor(name)
    if unit and SetPortraitTexture then
        SetPortraitTexture(tex, unit)
        tex:SetTexCoord(0, 1, 0, 1)
        return
    end
    local m = ns.Net.GuildMember and ns.Net.GuildMember(name)
    local coords = m and m.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[m.class]
    if coords then
        tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        tex:SetTexture("Interface\\CharacterFrame\\TempPortrait")
        tex:SetTexCoord(0, 1, 0, 1)
    end
end

local function CreateSeat(parent, slot)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(150, 120)
    s.slot = slot

    s.glow = s:CreateTexture(nil, "BACKGROUND")
    s.glow:SetTexture(MEDIA .. "glow.blp")
    s.glow:SetSize(104, 104)
    s.glow:SetPoint("CENTER", 0, 24)
    s.glow:SetVertexColor(1, 0.9, 0.5, 1)
    s.glow:SetBlendMode("ADD")
    s.glow:Hide()

    s.portrait = s:CreateTexture(nil, "ARTWORK")
    s.portrait:SetSize(56, 56)
    s.portrait:SetPoint("CENTER", 0, 24)
    CircleMask(s, s.portrait)
    s.ring = s:CreateTexture(nil, "OVERLAY")
    s.ring:SetTexture(MEDIA .. "ring.blp")
    s.ring:SetSize(74, 74)
    s.ring:SetPoint("CENTER", s.portrait, "CENTER")

    s.plate = CreateFrame("Frame", nil, s)
    s.plate:SetSize(134, 34)
    s.plate:SetPoint("CENTER", 0, -20)
    local pt = s.plate:CreateTexture(nil, "BACKGROUND")
    pt:SetAllPoints()
    pt:SetTexture(MEDIA .. "plate.blp")
    s.plate.hl = s.plate:CreateTexture(nil, "OVERLAY")
    s.plate.hl:SetAllPoints()
    s.plate.hl:SetTexture(MEDIA .. "plate.blp")
    s.plate.hl:SetBlendMode("ADD")
    s.plate.hl:SetVertexColor(0.35, 0.28, 0)
    s.plate.hl:Hide()
    s.name = Text(s.plate, 12, "OUTLINE", 1, 1, 1)
    s.name:SetPoint("CENTER", 0, 7)
    s.name:SetWidth(110)
    s.name:SetWordWrap(false)
    s.chips = Text(s.plate, 12, "OUTLINE", 1, 0.84, 0.2)
    s.chips:SetPoint("CENTER", 0, -7)

    s.tag = CreateFrame("Frame", nil, s)
    s.tag:SetSize(128, 17)
    s.tag:SetPoint("CENTER", 0, -46)
    s.tag.tex = s.tag:CreateTexture(nil, "ARTWORK")
    s.tag.tex:SetAllPoints()
    s.tag.tex:SetTexture(MEDIA .. "tag.blp")
    s.tag.text = Text(s.tag, 10, "OUTLINE", 1, 1, 1)
    s.tag.text:SetPoint("CENTER", 0, 0)
    function s:SetTag(text, r, g, b, dark)
        if not text then self.tag:Hide() return end
        self.tag:Show()
        self.tag.tex:SetVertexColor(r, g, b)
        self.tag.text:SetText(text)
        self.tag.text:SetFont(FONT, 10, dark and "" or "OUTLINE")
        if dark then self.tag.text:SetTextColor(0.15, 0.1, 0) else self.tag.text:SetTextColor(1, 1, 1) end
    end

    -- Turn timer: a thin bar under the tag that runs down, gold to red.
    s.timer = CreateFrame("StatusBar", nil, s)
    s.timer:SetSize(118, 4)
    s.timer:SetPoint("CENTER", 0, -57)
    s.timer:SetStatusBarTexture(WHITE)
    s.timer:SetMinMaxValues(0, 1)
    local tbg = s.timer:CreateTexture(nil, "BACKGROUND")
    tbg:SetAllPoints()
    tbg:SetColorTexture(0, 0, 0, 0.6)
    s.timer:Hide()

    -- Cards: small backs beside the portrait for others, big faces for you.
    local mine = slot == 1
    local cw, ch = (mine and 52 or 28), (mine and 73 or 39)
    -- Four cards a seat: Hold'em uses two of them, Omaha all four.
    s.cards = { CreateCard(s, cw, ch), CreateCard(s, cw, ch), CreateCard(s, cw, ch), CreateCard(s, cw, ch) }
    local side = (slot == 5 or slot == 6) and -1 or 1
    for i, c in ipairs(s.cards) do c:SetFrameLevel(s:GetFrameLevel() + i + 2) end
    s.cardX = (mine and 80 or side * 44)
    s.cardY = (mine and 22 or 26)
    s.count, s.big = 2, false
    function s:Arrange()
        local four, on = self.count == 4, self.big
        for i, c in ipairs(self.cards) do
            local w, h = cw, ch
            if on then w, h = 44, 62 end
            c:SetSize(w, h)
            c.w, c.h = w, h
            c:ClearAllPoints()
            local x
            if mine then
                x = four and (58 + (i - 1) * 31) or (60 + (i - 1) * 40)
            elseif on then
                -- face up: the first card on the left, the rest fanned over it
                local step = four and 26 or 36
                local span = step * (self.count - 1)
                x = side > 0 and (64 + (i - 1) * step) or -(64 + span - (i - 1) * step)
            else
                x = four and side * (37 + (i - 1) * 8) or side * (44 + (i - 1.5) * 14)
            end
            c:SetPoint("CENTER", self, "CENTER", x, mine and 22 or (on and 30 or 26))
        end
    end
    s:Arrange()
    function s:SetCount(n)
        if self.count == n then return end
        self.count = n
        for i = n + 1, 4 do self.cards[i]:Reset() end
        self:Arrange()
    end
    -- Another player's cards grow when they are turned face up, so a
    -- showdown or an all-in run-out can be read from across the table.
    function s:SetBig(on)
        on = (on and not mine) and true or false
        if self.big == on then return end
        self.big = on
        self:Arrange()
    end
    return s
end

function UI.CreateTable(f)
    local t = CreateFrame("Frame", nil, f)
    UI.tablePanel = t
    t:SetAllPoints()

    local felt = CreateFrame("Frame", nil, t)
    UI.felt = felt
    C_Timer.After(0, function() UI.CreateBanner(felt) UI.CreateShowcase(felt) UI.CreateCelebration(felt) end)
    felt:SetSize(780, 390)
    felt:SetPoint("TOP", 0, -67)
    local tt = felt:CreateTexture(nil, "BACKGROUND")
    tt:SetAllPoints()
    tt:SetTexture(MEDIA .. "table.blp")
    UI.tableTex = tt

    UI.board = {}
    for i = 1, 5 do
        local c = CreateCard(felt, 56, 78)
        c:SetPoint("CENTER", felt, "CENTER", (i - 3) * 62, -8)
        UI.board[i] = c
    end
    UI.potChips = felt:CreateTexture(nil, "ARTWORK")
    UI.potChips:SetTexture(MEDIA .. "chip_pile.blp")
    UI.potChips:SetSize(46, 46)
    UI.potChips:SetPoint("CENTER", felt, "CENTER", POT_XY[1], POT_XY[2])
    -- a second, smaller pile on the other side of the text for side pots
    UI.sideChips = felt:CreateTexture(nil, "ARTWORK")
    UI.sideChips:SetTexture(MEDIA .. "chip_pile.blp")
    UI.sideChips:SetSize(36, 36)
    UI.sideChips:Hide()
    -- Table text sits on small dark plaques so it reads on every felt colour.
    UI.pot = Text(felt, 15, "OUTLINE", 1, 0.93, 0.75)
    UI.pot:SetPoint("CENTER", felt, "CENTER", 0, POT_XY[2])
    UI.street = Text(felt, 11, "OUTLINE", 1, 0.86, 0.55)
    UI.street:SetPoint("CENTER", felt, "CENTER", 0, -55)
    UI.verify = Text(felt, 11, "OUTLINE", 0.45, 1, 0.5)
    UI.verify:SetPoint("CENTER", felt, "CENTER", 0, -73)
    UI.handName = Text(felt, 13, "OUTLINE", 1, 0.95, 0.8)
    -- Pinned by its right edge just left of your seat, so a long hand name
    -- grows into empty felt instead of over your portrait.
    UI.handName:SetPoint("RIGHT", felt, "CENTER", -84, -190)
    UI.handName:SetJustifyH("RIGHT")
    UI.pills = {}
    for _, fs in ipairs({ UI.pot, UI.street, UI.verify, UI.handName }) do
        local p = felt:CreateTexture(nil, "BORDER")
        p:SetTexture(MEDIA .. "lobby\\input.blp")
        p:SetVertexColor(1, 1, 1, 0.92)
        p:SetPoint("CENTER", fs, "CENTER", 0, 0)
        p.fs = fs
        UI.pills[#UI.pills + 1] = p
    end

    UI.seats, UI.bets = {}, {}
    for i = 1, 6 do
        local seat = CreateSeat(felt, i)
        seat:SetPoint("CENTER", felt, "CENTER", SLOTS[i][1], SLOTS[i][2])
        seat:Hide()
        UI.seats[i] = seat
        local b = CreateFrame("Frame", nil, felt)
        b:SetSize(90, 24)
        b:SetPoint("CENTER", felt, "CENTER", BETS[i][1] + 27, BETS[i][2])
        b.chips = b:CreateTexture(nil, "ARTWORK")
        b.chips:SetTexture(MEDIA .. "chip_stack.blp")
        b.chips:SetSize(28, 28)
        b.chips:SetPoint("LEFT", 0, 0)
        b.text = Text(b, 12, "OUTLINE")
        b.text:SetPoint("LEFT", b.chips, "RIGHT", 3, 0)
        b:Hide()
        UI.bets[i] = b
    end
    UI.dealer = felt:CreateTexture(nil, "OVERLAY")
    UI.dealer:SetTexture(MEDIA .. "dealer.blp")
    UI.dealer:SetSize(28, 28)
    UI.dealer:Hide()

    -- Console: presets, amount, and the big action buttons.
    local bar = CreateFrame("Frame", nil, t)
    UI.bar = bar
    bar:SetPoint("BOTTOMLEFT", 8, 8)
    bar:SetPoint("BOTTOMRIGHT", -8, 8)
    bar:SetHeight(126)
    local s = function() return UI.session end

    local function clampRaise(o, v)
        return math.max(o.minTo, math.min(o.maxTo, math.floor(v)))
    end
    UI.raiseBox = GoldBox(bar, 76, 30)
    -- The box reads and shows what the table shows: chips, or big blinds
    -- when the player picked "amounts in big blinds".
    local function bbMode()
        local bb = UI.bbNow
        return UI.db.showBB and bb and bb > 0 and bb or nil
    end
    function UI.RaiseChips()
        local t = tonumber((UI.raiseBox:GetText() or ""):gsub(",", ".") .. "")
        if not t or t ~= t then return nil end
        local bb = UI.raiseInBB
        if bb then return math.floor(t * bb + 0.5) end
        return math.floor(t)
    end
    function UI.SetRaise(chips)
        local bb = UI.raiseInBB
        if bb then
            local txt = ("%.2f"):format(chips / bb):gsub("0+$", ""):gsub("%.$", "")
            UI.raiseBox:SetText(txt)
        else
            UI.raiseBox:SetText(tostring(chips))
        end
    end
    function UI.RaiseMode()
        local bb = bbMode()
        if bb == UI.raiseInBB then return end
        local chips = UI.RaiseChips()
        UI.raiseInBB = bb
        UI.raiseBox:SetNumeric(not bb)
        UI.raiseBox:SetMaxLetters(bb and 6 or 7)
        if chips then UI.SetRaise(chips) end
    end
    UI.raiseBox:SetPoint("TOPRIGHT", -46, -24)
    UI.raiseBox:SetScript("OnTextChanged", function() UI.UpdateRaiseLabel() end)
    local function preset(label, w, fn)
        return ActionButton(bar, label, w, 24, 0.32, 0.32, 0.36, function()
            local o = s():MyOptions()
            if o then UI.SetRaise(clampRaise(o, fn(o))) end
        end)
    end
    local function potTo(o, frac)
        local toCall = o.currentBet - o.myBet
        return o.currentBet + (o.pot + toCall) * frac
    end
    UI.minBtn = preset("Min", 38, function(o) return o.minTo end)
    UI.halfBtn = preset("1/2", 38, function(o) return potTo(o, 0.5) end)
    UI.potBtn = preset("Pot", 38, function(o) return potTo(o, 1) end)
    UI.allinBtn = preset("All-in", 50, function(o) return o.maxTo end)
    UI.allinBtn:SetPoint("RIGHT", UI.raiseBox, "LEFT", -8, 0)
    UI.potBtn:SetPoint("RIGHT", UI.allinBtn, "LEFT", -4, 0)
    UI.halfBtn:SetPoint("RIGHT", UI.potBtn, "LEFT", -4, 0)
    UI.minBtn:SetPoint("RIGHT", UI.halfBtn, "LEFT", -4, 0)
    -- Bet slider: drag between the smallest raise and all-in. It snaps to
    -- whole small blinds, and to all-in at the far end.
    UI.betSlider = ArtSlider(bar, 178, function(v)
        local o = s():MyOptions()
        if not o then return end
        local step = math.max(1, (s().view and s().view.sb) or 1)
        local amt = math.floor(v / step + 0.5) * step
        if v >= o.maxTo - (o.maxTo - o.minTo) * 0.015 then amt = o.maxTo end
        UI.SetRaise(clampRaise(o, amt))
    end)
    UI.betSlider:SetPoint("RIGHT", UI.minBtn, "LEFT", -16, 0)
    UI.betSlider:EnableMouseWheel(true)
    UI.betSlider:SetScript("OnMouseWheel", function(_, d)
        local o = s():MyOptions()
        if not o then return end
        local cur = UI.RaiseChips() or o.minTo
        UI.SetRaise(clampRaise(o, cur + d * ((s().view and s().view.bb) or 1)))
    end)

    UI.foldBtn = ActionButton(bar, "FOLD", 120, 46, 0.78, 0.2, 0.2, function() s():Act("fold") end, "red")
    UI.foldBtn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 352, 20)
    UI.callBtn = ActionButton(bar, "CHECK", 150, 46, 0.25, 0.62, 0.28, function()
        local o = s():MyOptions()
        if o then s():Act(o.check and "check" or "call") end
    end, "green")
    UI.callBtn:SetPoint("LEFT", UI.foldBtn, "RIGHT", 10, 0)
    UI.raiseBtn = ActionButton(bar, "RAISE", 180, 46, 0.92, 0.52, 0.12, function()
        local o = s():MyOptions()
        if not o then return end
        s():Act("raise", clampRaise(o, UI.RaiseChips() or o.minTo))
    end, "orange")
    UI.raiseBtn:SetPoint("LEFT", UI.callBtn, "RIGHT", 10, 0)
    UI.actionWidgets = { UI.foldBtn, UI.callBtn, UI.raiseBtn, UI.raiseBox, UI.minBtn, UI.halfBtn, UI.potBtn, UI.allinBtn, UI.betSlider }
    UI.raiseWidgets = { UI.raiseBtn, UI.raiseBox, UI.minBtn, UI.halfBtn, UI.potBtn, UI.allinBtn, UI.betSlider }
    for key, name in pairs(UI.KEYS) do
        local b = UI[name]
        b.keyHint = Text(b, 10, "OUTLINE", 1, 1, 1)
        b.keyHint:SetPoint("TOPRIGHT", -7, -5)
        b.keyHint:SetText(key)
        b.keyHint:SetAlpha(0.75)
        b.keyHint:Hide()
    end
    UI.CreateEmotes(t)

    -- Table controls live in the top-right corner, away from the action
    -- buttons, so a mis-click can't fold or leave by accident.
    UI.dealBtn = PlaqueButton(t, "Deal", 100, 30, 13, "pause", function()
        local sess = s()
        local h = sess.engine and sess.engine.hand
        local running = h and h.street < Engine.DONE
        if sess.paused then sess:SetPaused(false)
        elseif running then sess:SetPaused(true)
        else sess:StartHand(true) end
        UI.Refresh()
    end)
    UI.leaveBtn = PlaqueButton(t, "Leave", 118, 30, 13, "leave", function() UI.AskLeave() end)
    UI.leaveBtn:SetPoint("TOPRIGHT", t, "TOPRIGHT", -40, -9)
    UI.dealBtn:SetPoint("RIGHT", UI.leaveBtn, "LEFT", -4, 0)
    -- Rebuy only shows when you're out of chips, so it takes the place of
    -- the action buttons in the middle of the bar.
    UI.rebuyBtn = PlaqueButton(bar, "Rebuy", 200, 46, 18, "rebuy", function() s():Rebuy() end)
    UI.rebuyBtn:SetPoint("BOTTOM", bar, "BOTTOMLEFT", 590, 20)
    -- Top up and Invite sit in the strip between the table and the console.
    UI.topupBtn = PlaqueButton(t, "Top up", 150, 28, 12, nil, function() s():TopUp() end)
    UI.topupBtn:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 178, 137)
    UI.topupBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Top up")
        GameTooltip:AddLine("Brings your stack back up to the starting amount. It uses one of your rebuys and happens between hands: pressed during a hand it waits for the next deal. Press again to cancel.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    UI.topupBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.topupBtn:Hide()
    UI.inviteBtn = PlaqueButton(t, "Invite", 112, 28, 12, "party", function() s():Invite() UI.Refresh() end)
    UI.inviteBtn:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -16, 137)
    UI.inviteBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Invite")
        GameTooltip:AddLine("Posts a line in " .. (s().scope == "guild" and "guild" or "party or raid")
            .. " chat saying your table is open.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    UI.inviteBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.inviteBtn:Hide()
    -- After a hand you may turn your cards over for the table (you never
    -- have to): shown when you won without a showdown, folded, or mucked.
    UI.showBtn = PlaqueButton(t, "Show my cards", 170, 28, 12, "swap", function() s():ShowCards() end)
    UI.showBtn:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 524, 137)
    UI.showBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Show my cards")
        GameTooltip:AddLine("Turns your two cards face up for everyone until the next hand. Nobody has to show a hand that wasn't called.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    UI.showBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.showBtn:Hide()
    -- Watching without a seat: sit down when there's room.
    UI.seatBtn = PlaqueButton(t, "Take a seat", 150, 28, 12, nil, function() s():TakeSeat() end)
    UI.seatBtn:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 16, 137)
    UI.seatBtn:Hide()
    UI.watchText = Text(t, 12, "OUTLINE", 1, 0.93, 0.8)
    UI.watchText:SetPoint("LEFT", UI.seatBtn, "RIGHT", 10, 0)
    UI.watchText:Hide()
    -- Tournament: blind level and the clock, where Top up sits in a cash game.
    UI.tourneyText = Text(t, 11, "OUTLINE", 1, 0.86, 0.45)
    UI.tourneyText:SetPoint("LEFT", t, "BOTTOMLEFT", 182, 151)
    UI.tourneyText:SetJustifyH("LEFT")
    UI.tourneyPill = t:CreateTexture(nil, "ARTWORK")
    UI.tourneyPill:SetTexture(MEDIA .. "lobby\\input.blp")
    UI.tourneyPill:SetPoint("TOPLEFT", UI.tourneyText, "TOPLEFT", -10, 5)
    UI.tourneyPill:SetPoint("BOTTOMRIGHT", UI.tourneyText, "BOTTOMRIGHT", 10, -5)
    UI.tourneyPill:SetDrawLayer("BACKGROUND")
    UI.tourneyText:Hide() UI.tourneyPill:Hide()
    UI.waitText = Text(bar, 13, "OUTLINE", 0.9, 0.9, 0.95)
    UI.waitText:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 470, 36)

    -- Sit out: stays on until unticked. The box shows what the host has
    -- recorded, so it is only ticked once the host has taken it.
    local sit = CheckBox(UI.tablePanel, 26, "Sit out next hand", function(self, want)
        self:SetChecked(not want)            -- wait for the host to confirm
        UI.session:SetAway(want)
    end)
    sit:SetPoint("BOTTOMLEFT", UI.tablePanel, "BOTTOMLEFT", 16, 138)
    sit:SetFrameLevel(bar:GetFrameLevel() + 5)
    sit:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Sit out")
        GameTooltip:AddLine("You keep your seat and chips but aren't dealt in.\nThe hand you're in plays on as normal. Untick to come back.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    sit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.sitBox = sit

    -- Auto actions, picked before your turn (like online poker rooms):
    --   Check/Fold  checks when it's free, folds to a bet; lasts the hand.
    --   Check       checks once; cancelled if someone bets.
    --   Call any    calls whatever the bet is, once.
    UI.autoBtns = {}
    local prev
    for _, a in ipairs({ { "checkfold", "Check / Fold", 168 }, { "check", "Check", 128 }, { "callany", "Call any", 148 } }) do
        local b = PlaqueButton(bar, a[2], a[3], 40, 15, nil, function(self)
            UI.autoAct = UI.autoAct ~= self.mode and self.mode or nil
            UI.autoActHand = UI.session.view and UI.session.view.handNo
            UI.autoBet = UI.session.view and UI.session.view.currentBet
            UI.UpdateAutoButtons()
        end)
        b.mode = a[1]
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 10, 0)
        else b:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 360, 22) end
        prev = b
        b:Hide()
        UI.autoBtns[#UI.autoBtns + 1] = b
    end
end

function UI.UpdateAutoButtons()
    for _, b in ipairs(UI.autoBtns or {}) do b:SetSelected(UI.autoAct == b.mode) end
end

-- Runs the picked auto action when your turn comes. Returns true if it acted.
function UI.RunAutoAction(o, v)
    local mode = UI.autoAct
    if not mode then return false end
    if UI.autoActHand ~= v.handNo then   -- picked during another hand
        UI.autoAct = nil
        UI.UpdateAutoButtons()
        return false
    end
    local act
    if mode == "checkfold" then
        act = o.check and "check" or "fold"
    elseif mode == "check" then
        if o.check then act = "check" end
        UI.autoAct = nil
    elseif mode == "callany" then
        act = o.check and "check" or "call"
        UI.autoAct = nil
    end
    UI.UpdateAutoButtons()
    if not act then return false end
    local no = v.handNo
    C_Timer.After(0.5, function()
        local sess = UI.session
        local now = sess and sess:MyOptions()
        if now and sess.view and sess.view.handNo == no then sess:Act(act) end
    end)
    return true
end

function UI.UpdateRaiseLabel()
    local o = UI.session and UI.session:MyOptions()
    if not o then return end
    local amt = UI.RaiseChips() or o.minTo
    amt = math.max(o.minTo, math.min(o.maxTo, amt))
    if UI.betSlider then UI.betSlider:Follow(amt) end
    if amt >= o.maxTo and not o.potLimit then
        UI.raiseBtn:SetLabel("ALL-IN " .. Amt(amt))
    else
        UI.raiseBtn:SetLabel((o.isBet and "BET " or "RAISE TO ") .. Amt(amt))
    end
end

---------------------------------------------------------------------------
-- Animation bookkeeping: compare each new state with the last one
---------------------------------------------------------------------------

local anim = { handNo = -1, street = -1, bets = {}, board = "", paid = false }

-- Timing, in seconds. Slow enough to follow, with a beat of build-up.
local T = {
    shuffle = 1.0,      -- pause while the deck is riffled before the deal
    dealGap = 0.32,     -- between cards going out
    dealFly = 0.55,
    myFlip = 0.55,      -- your cards lie face down this long before turning
    betWindup = 0.36,   -- chips lifted and drawn back before the throw
    betFly = 0.62,
    sweepWait = 0.55,   -- pause after the last action before the rake
    sweepFly = 0.72,
    sweepGap = 0.15,
    boardFly = 0.42,    -- board cards sliding out from the deck
    boardWait = 0.6,    -- new board cards lie face down before turning
    boardGap = 0.55,    -- between flop cards turning
    showWait = 1.4,     -- before showdown cards turn
    runHoles = 2.2,     -- all-in run-out: hands are up this long before the next table card
    runStreet = 2.4,    -- ... and this long between streets
    showHold = 2.4,     -- the turned cards are left to be read before the winner is named
    payWait = 1.7,      -- before the pot slides to the winner
    payFly = 1.0,
    banner = 3.2,       -- how long the winner banner stays up
}
UI.T = T

local function SeatXY(slot, dx, dy)
    return SLOTS[slot][1] + (dx or 0), SLOTS[slot][2] + (dy or 0)
end
UI.SeatXY = SeatXY

-- Holds a bet label until the thrown chips land on it.
UI.betHold = {}
local function Hold(slot, secs)
    UI.betHold[slot] = GetTime() + secs
    C_Timer.After(secs + 0.02, function() UI.Refresh() end)
end

local function ThrowBet(felt, slot, delay, landSound)
    local x, y = SeatXY(slot, 0, 22)
    local t = Fly(felt, "chip", x, y, BETS[slot][1] + 14, BETS[slot][2], {
        windup = T.betWindup, dur = T.betFly, arc = 26, delay = delay, land = landSound or "chip_throw",
    })
    Hold(slot, (delay or 0) + t - 0.12)
    return (delay or 0) + t
end

local function Animate(v, handInfo, slotOf)
    local felt = UI.felt
    local inHand = v.street and v.street >= 0
    local done = inHand and v.street >= Engine.DONE
    local now = GetTime()

    if inHand and v.handNo ~= anim.handNo then
        -- New hand: clear the table, riffle the deck, then deal one card at
        -- a time around the table, twice.
        anim.handNo, anim.street, anim.bets, anim.board, anim.paid = v.handNo, v.street, {}, "", false
        anim.holesAt, UI.odds = nil, nil
        anim.boardReady = 0
        anim.last = {}
        UI.animGen = (UI.animGen or 0) + 1
        UI.betHold = {}
        if UI.HideBanner then UI.HideBanner() end
        if UI.HideShowcase then UI.HideShowcase() end
        UI.StopCelebration()
        for _, c in ipairs(UI.board) do c:Reset() end
        for _, seat in ipairs(UI.seats) do for _, c in ipairs(seat.cards) do c:Reset() end end
        Sound("shuffle")
        local k = 0
        local rounds = v.game == "omaha" and 4 or 2
        local gapT = T.dealGap * 2 / rounds          -- four cards each go out twice as fast
        for round = 1, rounds do
            for _, p in ipairs(v.players) do
                local slot = slotOf[p.name]
                if slot then
                    local seat = UI.seats[slot]
                    Fly(felt, "card", DECK_XY[1], DECK_XY[2],
                        SLOTS[slot][1] + seat.cardX + (round - 1) * 8, SLOTS[slot][2] + seat.cardY,
                        { dur = T.dealFly, arc = 30, delay = T.shuffle + k * gapT, launch = "card_deal" })
                    k = k + 1
                end
            end
        end
        local dealt = T.shuffle + (k - 1) * gapT + T.dealFly + 0.15
        UI.dealingUntil = now + dealt
        C_Timer.After(dealt + 0.02, UI.Refresh)
        anim.busyUntil = now + dealt
    end
    if not inHand or v.handNo ~= anim.handNo then return end
    -- Anything new waits for the deal or the rake to finish, but never
    -- queues up behind other throws: animation must not lag the game.
    local base = math.min(2.5, math.max(0, (anim.busyUntil or 0) - now))

    -- Bets going in: each new bet is wound up and thrown. The street-over
    -- step (and the hand-over step) runs once, when the street changes.
    local streetOver = v.street ~= anim.street
    local lastLand = base
    for _, p in ipairs(v.players) do
        local slot = slotOf[p.name]
        local bet = done and 0 or p.bet
        local prev = anim.bets[p.name] or 0
        if slot and bet > prev and not streetOver then
            lastLand = math.max(lastLand, ThrowBet(felt, slot, base, p.last == "allin" and "allin" or nil))
        end
    end
    -- Checks knock on the rail; folds toss the cards into the muck.
    anim.last = anim.last or {}
    for _, p in ipairs(v.players) do
        local slot = slotOf[p.name]
        local was = anim.last[p.name]
        if slot and p.last ~= was then
            if p.last == "check" then
                Sound("check", base)
            elseif p.last == "fold" then
                local seat = UI.seats[slot]
                for k = 0, 1 do
                    Fly(felt, "card", SLOTS[slot][1] + seat.cardX, SLOTS[slot][2] + seat.cardY,
                        DECK_XY[1] + (k - 0.5) * 10, DECK_XY[2] + 6, {
                            dur = 0.5, arc = 18, delay = base + k * 0.08, launch = k == 0 and "fold" or nil,
                        })
                end
            end
        end
        anim.last[p.name] = p.last
    end
    -- Street over: the call that closed it is thrown first, then after a
    -- beat every bet is raked into the pot.
    if streetOver then
        local top = 0
        for _, amt in pairs(anim.bets) do top = math.max(top, amt) end
        local closing = 0
        for _, p in ipairs(v.players) do
            local slot = slotOf[p.name]
            if slot and not p.folded and top > 0 and (anim.bets[p.name] or 0) < top then
                closing = math.max(closing, ThrowBet(felt, slot, base))
                anim.bets[p.name] = top
            end
        end
        -- blinds posted in the same update that ended the hand
        if done then
            for _, p in ipairs(v.players) do
                if p.bet > 0 and (anim.bets[p.name] or 0) == 0 then anim.bets[p.name] = p.bet end
            end
        end
        local i, start = 0, math.max(base, closing, (anim.throwsUntil or 0) - now) + T.sweepWait
        for name, amt in pairs(anim.bets) do
            local slot = slotOf[name]
            if slot and amt > 0 then
                Fly(felt, "chip", BETS[slot][1] + 14, BETS[slot][2], POT_XY[1], POT_XY[2], {
                    dur = T.sweepFly, arc = 10, delay = start + i * T.sweepGap,
                    launch = i == 0 and "chip_sweep" or nil,
                })
                i = i + 1
            end
        end
        local swept = i > 0 and (start + (i - 1) * T.sweepGap + T.sweepFly + 0.12) or base
        anim.street = v.street
        anim.bets = {}
        anim.busyUntil = now + swept
        anim.boardAt = now + swept      -- new board cards come out after the rake
    end
    for _, p in ipairs(v.players) do anim.bets[p.name] = (done and 0) or p.bet end
    anim.throwsUntil = math.max(anim.throwsUntil or 0, now + lastLand)

end

-- Pot to the winners, once the reveal arrives and the cards have turned.
local function PayWinners(v, handInfo, slotOf)
    local done = v.street and v.street >= Engine.DONE
    if not (done and handInfo and handInfo.winners) or anim.paid or v.handNo ~= anim.handNo then return end
    anim.paid = true
    local now, felt = GetTime(), UI.felt
    local wait = math.max(T.payWait, (anim.busyUntil or 0) - now + 0.4)
    if handInfo.showdown then
        -- Every hand at the showdown is turned over and left to be read
        -- before anything on screen says who won.
        if anim.runNo == v.handNo then
            -- run-out: the hands were up all along; the last table card gets its moment
            wait = math.max(wait, (anim.revealDone or 0) - now) + T.showHold
        else
            wait = math.max(wait, T.showWait, (anim.revealDone or 0) - now + 0.3)
                + 0.25 + 2 * FLIP_HALF + T.showHold
        end
    end
    -- Nothing names the winner before this moment: no tag, no chips, no
    -- chat line, no panel.
    anim.winAt = now + wait
    local hno = v.handNo
    C_Timer.After(wait + 0.02, function()
        local sess = UI.session
        if sess and sess.FlushWinLog then sess:FlushWinLog(hno) end
        UI.Refresh()
        if UI.histHoldNo then UI.histHoldNo = nil UI.RefreshHistory() end
    end)
    for i, w in ipairs(handInfo.winners) do
        local slot = slotOf[w.name]
        if slot then
            for k = 0, 3 do
                local x, y = SeatXY(slot, 0, 22)
                Fly(felt, "chip", POT_XY[1], POT_XY[2], x, y, {
                    dur = T.payFly, arc = 34, delay = wait + (i - 1) * 0.3 + k * 0.08,
                    launch = (i == 1 and k == 0) and "pot_win" or nil,
                })
            end
        end
    end
    UI.potHoldUntil = now + wait + T.payFly
    -- At a showdown (the hand was called, so the cards were paid to be seen)
    -- the winner's cards go up big in the middle with the hand they made.
    -- A pot won because everyone folded shows only the banner.
    -- Who is named: the winner of the main pot. A pot is "split" only when
    -- one pot is shared; a main and a side pot going to different players
    -- are two wins, named separately.
    local pots = handInfo.pots or {}
    local main = pots[1]
    local w1 = handInfo.winners[1]
    if main then
        for _, w in ipairs(handInfo.winners) do if w.name == main.winners[1] then w1 = w break end end
    end
    local title, side = w1.name .. " wins " .. Amt(w1.amount), nil
    if main and #main.winners > 1 then
        title = "Split pot: " .. table.concat(main.winners, " & ")
    elseif not main and #handInfo.winners > 1 then
        local names = {}
        for _, x in ipairs(handInfo.winners) do names[#names + 1] = x.name end
        title = "Split pot: " .. table.concat(names, " & ")       -- a host on an older version
    end
    if #pots > 1 then
        if #main.winners == 1 then title = w1.name .. " wins " .. Amt(main.amount) end
        local parts = { "Main pot" }
        for i = 2, #pots do
            parts[#parts + 1] = "Side pot " .. Amt(pots[i].amount) .. " to " .. table.concat(pots[i].winners, " & ")
        end
        side = table.concat(parts, "  ·  ")
    end
    local holes = handInfo.revealedHoles and handInfo.revealedHoles[w1.name]
    local showdown = handInfo.showdown and holes and handInfo.fullBoard
    if showdown and UI.ShowShowcase then
        local _, cat, best = Cards.BestOf(holes, handInfo.fullBoard)
        UI.ShowShowcase(Cards.Split(holes), best or {}, w1.hand or Cards.HAND_NAMES[cat], title, wait,
            Cards.Split(handInfo.fullBoard), side)
    elseif UI.ShowBanner then
        UI.ShowBanner(title, side or w1.hand, wait)
    end
end

local function mySeatNow(sess, v)
    for _, seat in ipairs(v.seats) do if seat.name == sess.me then return true end end
    return false
end

function UI.RefreshTable()
    local sess = UI.session
    local v, h = sess.view, sess.hand
    UI.frame.title:SetText(sess.host and (sess.host .. ((sess.view and sess.view.game == "omaha") and "'s Omaha table" or "'s table")) or "Hold'em")
    if sess.spectating and sess.host then UI.frame.title:SetText("Watching " .. sess.host) end
    if not v then
        -- away from a table: back to your own style
        local own = UI.db.theme or "tavern"
        if UI.themeId ~= own then UI.ApplyTheme(own, true) end
        UI.StopCelebration()
        for _, seat in ipairs(UI.seats) do seat:Hide() end
        for _, b in ipairs(UI.bets) do b:Hide() end
        for _, c in ipairs(UI.board) do c:Reset() end
        UI.pot:SetText("Joining...")
        UI.potChips:Hide()
        UI.sideChips:Hide()
        UI.street:SetText("")
        UI.verify:SetText("")
        UI.handName:SetText("")
        UI.UpdatePills()
        UI.dealer:Hide()
        for _, w in ipairs(UI.actionWidgets) do w:Hide() end
        for _, b in ipairs(UI.autoBtns) do b:Hide() end
        return
    end

    if v.theme and v.theme ~= UI.themeId then UI.ApplyTheme(v.theme, true) end
    UI.bbNow = v.bb
    UI.RaiseMode()

    local inHand = v.street and v.street >= 0
    local done = inHand and v.street >= Engine.DONE
    local handInfo = (h and h.no == v.handNo) and h or nil
    local dealing = UI.dealingUntil and GetTime() < UI.dealingUntil

    -- Which slot each seated player sits in (you at the bottom).
    local n = #v.seats
    local myIdx = 1
    for i, seat in ipairs(v.seats) do if seat.name == sess.me then myIdx = i end end
    local layout = LAYOUT[math.max(1, math.min(6, n))]
    local slotOf = {}
    for i, seat in ipairs(v.seats) do slotOf[seat.name] = layout[((i - myIdx) % n) + 1] end
    UI.slotOf = slotOf

    Animate(v, handInfo, slotOf)
    dealing = UI.dealingUntil and GetTime() < UI.dealingUntil

    -- Board
    local boardStr = v.board or ""
    if done and handInfo and handInfo.fullBoard and handInfo.showdown then
        boardStr = handInfo.fullBoard
    end
    local boardCards = Cards.Split(boardStr)
    local newIdx, now = 0, GetTime()
    -- Never ahead of table cards that are still on their way: when a street
    -- is checked through quickly, the next card waits for the last one to turn.
    local boardAt = math.max(0, (anim.boardAt or 0) - now, (anim.boardFree or 0) - now)
    -- The hand is over but the result hasn't arrived yet (it follows within
    -- a moment): leave the table cards as they are until we know whether
    -- this is an all-in run-out.
    local resultPending = done and not (handInfo and handInfo.winners)
    -- All-in run-out: the hands are turned face up first, then the table
    -- cards come street by street, with each player's chance to win.
    local runout = done and handInfo and handInfo.showdown and handInfo.runFrom and handInfo.revealedHoles
        and anim.runNo ~= v.handNo
    if runout then
        anim.runNo = v.handNo
        local steps, at, k, group = {}, T.runHoles, 0, nil
        for i = 1, 5 do
            local c = UI.board[i]
            if boardCards[i] and c.target ~= boardCards[i] then
                local g = (i <= 3) and 1 or (i - 2)          -- flop, turn, river
                if g ~= group then
                    if group then at = at + T.runStreet end
                    group, k = g, 0
                end
                local land = at + k * 0.24 + T.boardFly
                if c.shown == nil or type(c.shown) ~= "string" then
                    Fly(UI.felt, "card", DECK_XY[1], DECK_XY[2], (i - 3) * 62, -8,
                        { dur = T.boardFly, arc = 12, delay = land - T.boardFly, launch = "card_deal" })
                end
                local turn = T.boardWait + k * (T.boardGap - 0.24)
                c:FlipTo(boardCards[i], land, turn)
                steps[g] = { at = land + turn + 2 * FLIP_HALF, cards = i }
                k = k + 1
                newIdx = newIdx + 1
            end
        end
        local last = T.runHoles
        for g = 1, 3 do if steps[g] then last = math.max(last, steps[g].at) end end
        anim.revealDone = now + last
        anim.holesAt = now + 0.3
        UI.StartOdds(v.handNo, handInfo, handInfo.runFrom, 0.3 + 0.25 + 2 * FLIP_HALF)
        for g = 1, 3 do
            if steps[g] then UI.StartOdds(v.handNo, handInfo, steps[g].cards, steps[g].at) end
        end
    elseif not resultPending then
        for i = 1, 5 do
            local c = UI.board[i]
            if boardCards[i] then
                if c.target ~= boardCards[i] then
                    -- slid out face down after the rake, a beat, then turned one by one
                    local land = boardAt + newIdx * 0.24 + T.boardFly
                    if c.shown == nil or type(c.shown) ~= "string" then
                        Fly(UI.felt, "card", DECK_XY[1], DECK_XY[2], (i - 3) * 62, -8,
                            { dur = T.boardFly, arc = 12, delay = land - T.boardFly, launch = "card_deal" })
                    end
                    local hold = T.boardWait + newIdx * (T.boardGap - 0.24)
                    c:FlipTo(boardCards[i], land, hold)
                    anim.boardFree = now + land + hold + 0.3 - T.boardFly
                    newIdx = newIdx + 1
                end
            else
                c:Reset()
            end
        end
        if newIdx > 0 then
            anim.revealDone = now + boardAt + T.boardFly + T.boardWait + newIdx * T.boardGap + 2 * FLIP_HALF
        end
    end
    PayWinners(v, handInfo, slotOf)
    -- Has the table been told who won yet? Not until the cards have turned.
    local known = done and anim.paid and anim.handNo == v.handNo and GetTime() >= (anim.winAt or 0)
    UI.winnerKnown = known or not done

    -- Pot and labels
    if inHand then
        UI.street:SetText("Hand #" .. v.handNo .. "  ·  " .. Engine.STREET_NAMES[v.street])
        local pots = (not done) and v.pots or {}
        if done and not known and handInfo and handInfo.pots and #handInfo.pots > 1 then
            pots = {}       -- the hand is being run out: keep showing what is at stake
            for i, pt in ipairs(handInfo.pots) do pots[i] = pt.amount end
        end
        if #pots > 1 then
            -- someone is all-in for less: the main pot and what the others play for beside it
            local side = {}
            for i = 2, #pots do side[#side + 1] = Amt(pots[i]) end
            UI.pot:SetText("Main pot: " .. Amt(pots[1]) .. "  ·  Side pot" .. (#side > 1 and "s" or "") .. ": " .. table.concat(side, " + "))
        else
            UI.pot:SetText("Total pot: " .. Amt(v.pot))
        end
        local w = (UI.pot.GetStringWidth and UI.pot:GetStringWidth()) or 0
        if type(w) ~= "number" then w = 0 end
        UI.potChips:ClearAllPoints()
        UI.potChips:SetPoint("CENTER", UI.felt, "CENTER", math.min(POT_XY[1], -(w / 2 + 40)), POT_XY[2])
        UI.potChips:Show()
        UI.sideChips:ClearAllPoints()
        UI.sideChips:SetPoint("CENTER", UI.felt, "CENTER", w / 2 + 36, POT_XY[2])
        UI.sideChips:SetShown(#pots > 1)
    else
        UI.street:SetText("")
        local text = n < 2 and "Waiting for players to join..." or "Waiting for the host to deal..."
        if v.tourney and v.handNo == 0 and n >= 2 then
            text = sess.isHost and "Press Start when everyone has joined" or "Waiting for the host to start the tournament..."
        end
        UI.pot:SetText(text)
        UI.potChips:Hide()
        UI.sideChips:Hide()
    end
    if handInfo and handInfo.verified ~= nil then
        UI.verify:SetText(handInfo.verified and "Deck verified" or "|cffff4040Deck check failed!|r")
    else
        UI.verify:SetText(inHand and "|cffd8d8d8Deck sealed|r" or "")
    end

    -- Seats
    local players = {}
    for _, p in ipairs(v.players) do players[p.name] = p end
    local winners = {}
    if handInfo and handInfo.winners then
        for _, w in ipairs(handInfo.winners) do winners[w.name] = w end
    end
    local nCards = v.game == "omaha" and 4 or 2
    local shown = {}
    local chose = {}        -- turned over by choice after the hand
    if done and handInfo and handInfo.revealedHoles then
        if handInfo.showdown and handInfo.shown then
            for _, name in ipairs(handInfo.shown) do shown[name] = handInfo.revealedHoles[name] end
        end
        for name in pairs(handInfo.volShown or {}) do
            if not shown[name] then shown[name], chose[name] = handInfo.revealedHoles[name], true end
        end
    end
    for _, seat in ipairs(UI.seats) do seat:Hide() end
    for _, b in ipairs(UI.bets) do b:Hide() end
    UI.dealer:Hide()
    for _, s in ipairs(v.seats) do
        local slot = slotOf[s.name]
        local seat = UI.seats[slot]
        seat:Show()
        seat.name:SetText(s.name)
        local chips = s.chips
        if done and not known and winners[s.name] then
            chips = math.max(0, chips - (winners[s.name].amount or 0))   -- the pot isn't theirs on screen yet
        end
        seat.chips:SetText(Amt(chips))
        UI.SetPortrait(seat.portrait, s.name)
        local p = inHand and players[s.name]
        local toAct = v.toAct == s.name and not done
        seat.glow:SetShown(toAct)
        seat.plate.hl:SetShown(toAct)
        if v.closing and known and s.name == v.closing.champ then
            seat:SetTag(v.tourney and "CHAMPION" or "WINNER", 0.92, 0.72, 0.15, true)
            seat.ring:SetVertexColor(1, 0.85, 0.3)
        elseif winners[s.name] and known then
            seat:SetTag("WINNER +" .. Amt(winners[s.name].amount), 0.92, 0.72, 0.15, true)
            seat.ring:SetVertexColor(0.5, 1, 0.5)
        else
            seat.ring:SetVertexColor(toAct and 1 or 0.8, toAct and 0.82 or 0.8, toAct and 0 or 0.8)
            if toAct then
                seat:SetTag("...", 1, 0.82, 0, true)       -- countdown filled by UpdateTimer
            elseif s.place and s.place > 1 and s.chips == 0 and (known or not done) then
                seat:SetTag("OUT  ·  " .. ns.Session.Ordinal(s.place):upper(), 0.3, 0.3, 0.32)
            elseif p and chose[s.name] then
                seat:SetTag("SHOWS", 0.2, 0.45, 0.7)
            elseif p and p.folded then
                seat:SetTag("FOLD", 0.42, 0.42, 0.42)
            elseif p and known and handInfo and handInfo.showdown and not shown[s.name] then
                seat:SetTag("MUCK", 0.42, 0.42, 0.42)
            elseif p and not known and UI.odds and UI.odds.no == v.handNo and UI.odds.pct[s.name] and not p.folded then
                seat:SetTag(UI.odds.pct[s.name] .. "% TO WIN", 0.16, 0.36, 0.62)
            elseif p and p.allin then
                seat:SetTag("ALL-IN", 0.8, 0.12, 0.14)
            elseif p and p.last and TAGS[p.last] then
                local tg = TAGS[p.last]
                seat:SetTag(tg[1], tg[2], tg[3], tg[4])
            elseif inHand and not done and not p then
                seat:SetTag("SITTING OUT", 0.3, 0.3, 0.32)
            elseif s.chips == 0 and (known or not done) then
                seat:SetTag("OUT OF CHIPS", 0.3, 0.3, 0.32)
            elseif s.away then
                seat:SetTag("SITTING OUT", 0.3, 0.3, 0.32)
            else
                seat:SetTag(nil)
            end
        end
        seat:SetAlpha((p and p.folded and not chose[s.name]) and 0.6 or 1)

        -- Cards
        seat:SetCount(nCards)
        seat:SetBig(done and shown[s.name] ~= nil and s.name ~= sess.me)
        local sc = seat.cards
        local gap = nCards == 4 and 0.5 or 1        -- four cards turn a little quicker each
        if not p or dealing or (p.folded and not chose[s.name]) then
            for i = 1, 4 do sc[i]:Reset() end
        elseif chose[s.name] and s.name ~= sess.me then
            local cs = Cards.Split(shown[s.name])
            if sc[1].shown == nil then for i = 1, nCards do sc[i]:SetFace("back") end end
            for i = 1, nCards do sc[i]:FlipTo(cs[i], 0, 0.15 + (i - 1) * 0.25 * gap) end
        elseif s.name == sess.me and handInfo and handInfo.hole then
            local cs = Cards.Split(handInfo.hole)
            for i = 1, nCards do sc[i]:FlipTo(cs[i], 0, T.myFlip + (i - 1) * 0.3 * gap) end
        elseif shown[s.name] then
            local cs = Cards.Split(shown[s.name])
            local wait = math.max(T.showWait, (anim.revealDone or 0) - GetTime() + 0.3)
            if anim.runNo == v.handNo and anim.holesAt then      -- all-in run-out: hands first
                wait = math.max(0, anim.holesAt - GetTime())
            end
            for i = 1, nCards do sc[i]:FlipTo(cs[i], 0, wait + (i - 1) * 0.25 * gap) end
        else
            for i = 1, nCards do sc[i]:FlipTo("back") end
        end

        -- Bet in front of the seat
        if p and not done and p.bet > 0 and GetTime() >= (UI.betHold[slot] or 0) then
            local b = UI.bets[slot]
            b.text:SetText(Amt(p.bet))
            b:Show()
        end
        if v.button == s.name and inHand then
            UI.dealer:ClearAllPoints()
            UI.dealer:SetPoint("CENTER", UI.felt, "CENTER", DEALER[slot][1], DEALER[slot][2])
            UI.dealer:Show()
        end
    end

    -- Your hand name
    local status = ""
    if handInfo and handInfo.hole and inHand and not dealing then
        local out = {}
        if done and not known then
            -- only the table cards that have already been turned over
            for _, c in ipairs(UI.board) do
                if type(c.shown) == "string" and c.shown ~= "back" then out[#out + 1] = c.shown end
            end
        else
            out = Cards.Split(boardStr)
        end
        local _, cat = Cards.BestOf(handInfo.hole, out)
        if cat then status = "You have: " .. Cards.HAND_NAMES[cat] end
    end
    UI.handName:SetText(status)
    UI.UpdatePills()

    -- Action controls
    -- A new hand clears any auto action left from the last one, before
    -- it could act on this hand's first decision.
    if UI.autoHand ~= v.handNo then UI.autoHand, UI.autoAct = v.handNo, nil end
    local o = sess:MyOptions()
    if o and not UI.hadOptions then UI.actShownAt = GetTime() end
    UI.hadOptions = o ~= nil
    for _, w in ipairs(UI.actionWidgets) do w:SetShown(o ~= nil) end
    if o then
        UI.callBtn:SetLabel(o.check and "CHECK" or ("CALL " .. Amt(o.call)))
        for _, w in ipairs(UI.raiseWidgets) do w:SetShown(o.canRaise) end
        if o.maxTo <= o.minTo then UI.betSlider:Hide() end
        UI.allinBtn:SetLabel(o.potLimit and "Max" or "All-in")
        local key = v.handNo .. ":" .. v.street .. ":" .. v.currentBet
        if UI.lastPrompt ~= key then
            UI.lastPrompt = key
            UI.betSlider:SetMinMaxValues(o.minTo, math.max(o.minTo, o.maxTo))
            UI.SetRaise(o.minTo)
            if not UI.RunAutoAction(o, v) then Sound("your_turn") end
        end
        UI.UpdateRaiseLabel()
        UI.waitText:SetText("")
    else
        UI.waitText:SetText(v.toAct and not done and (v.toAct .. " is thinking...") or "")
    end
    UI.UpdateKeys(o ~= nil)
    UI.emoteBtn:SetShown(mySeatNow(sess, v))
    if not UI.emoteBtn:IsShown() then UI.emotePop:Hide() end
    UI.UpdateThrowTargets()
    -- Auto action boxes: only while you're still in a running hand and
    -- it isn't your turn.
    local meP
    for _, p in ipairs(v.players or {}) do if p.name == sess.me then meP = p end end
    local showAuto = not o and inHand and not done and meP and not meP.folded and not meP.allin and true or false
    if UI.autoAct == "check" and UI.autoBet and v.currentBet > UI.autoBet then UI.autoAct = nil end
    for _, b in ipairs(UI.autoBtns) do b:SetShown(showAuto) end
    if showAuto then UI.UpdateAutoButtons() end
    if showAuto then UI.waitText:SetText("") end

    -- Host / player controls
    local alone = true      -- a host with company leaves the table to them instead of closing it
    for _, seat in ipairs(v.seats) do
        if seat.name ~= sess.me and not (sess.bots and sess.bots[seat.name]) then alone = false end
    end
    UI.leaveBtn:SetText(sess.isHost and ((alone or v.closing) and "Close table" or "Leave table")
        or (sess.spectating and "Stop watching" or "Leave"))
    if sess.migrating then UI.waitText:SetText("Passing the table to a new host...") end
    UI.dealBtn:SetShown(sess.isHost)
    if sess.isHost then
        local eh = sess.engine.hand
        local running = eh and eh.street < Engine.DONE
        local waiting = v.tourney and v.handNo == 0
        UI.dealBtn:SetText(sess.paused and "Resume" or (running and "Pause" or (waiting and "Start" or "Deal")))
    end
    local mySeat
    for _, seat in ipairs(v.seats) do if seat.name == sess.me then mySeat = seat end end
    UI.sitBox:SetShown(mySeat ~= nil)
    if mySeat then UI.sitBox:SetChecked(mySeat.away and true or false) end
    -- Rebuy: only when you're out of chips, the table allows it, and you
    -- have rebuys left. It works between hands only.
    local limit = v.rebuys or -1
    local left = mySeat and limit >= 0 and math.max(0, limit - (mySeat.rebuys or 0)) or nil
    -- Top up: a short stack back to the starting amount, at the cost of a
    -- rebuy. Queued during a hand, given out before the next deal.
    local canTop = mySeat and mySeat.chips > 0 and mySeat.chips < (v.stack or 0)
        and limit ~= 0 and (left == nil or left > 0) and (known or not done)
    UI.topupBtn:SetShown(canTop and true or false)
    if canTop then
        UI.topupBtn:SetText(mySeat.topup and "Top up queued" or ("Top up to " .. Comma(v.stack)))
        UI.topupBtn:SetSelected(not mySeat.topup)
    end
    local started = v.tourney and v.handNo > 0
    UI.inviteBtn:SetShown(sess.isHost and #v.seats < (v.maxSeats or 6) and not started and not sess.practice)
    -- Show my cards: the hand is over, I was dealt in, and they are still hidden.
    local canShowCards = done and handInfo and handInfo.done and handInfo.hole and handInfo.revealedHoles
        and meP and not shown[sess.me] and known and true or false
    UI.showBtn:SetShown(canShowCards)
    -- Watching
    local watching = sess.spectating and true or false
    UI.seatBtn:SetShown(watching and not started)
    UI.watchText:SetShown(watching and not v.tourney)
    if watching then
        local room = #v.seats < (v.maxSeats or 6) and not started
        UI.seatBtn:SetActive(room)
        UI.watchText:SetText(room and "Watching" or "Watching  ·  table full")
    end
    UI.UpdateTourney()
    local myInHand = meP and inHand and not done
    local canShow = mySeat and mySeat.chips == 0 and limit ~= 0 and (left == nil or left > 0) and not myInHand
        and (known or not done)
    -- The game is won: celebrate, once the last hand has been shown.
    if v.closing and (known or not done) then UI.Celebrate(v.closing, v.tourney) elseif not v.closing then UI.StopCelebration() end
    UI.rebuyBtn:SetShown(canShow and true or false)
    if canShow then
        local between = not inHand or done
        UI.rebuyBtn:SetActive(between and true or false)
        if not between then
            UI.rebuyBtn:SetText("Rebuy after this hand")
        else
            UI.rebuyBtn:SetText(left and string.format("Rebuy (%d left)", left) or "Rebuy")
        end
    end
end

-- Sizes the dark plaques behind the table text, hiding empty ones.
function UI.UpdatePills()
    for _, p in ipairs(UI.pills or {}) do
        local t = p.fs:GetText()
        local w = (p.fs.GetStringWidth and p.fs:GetStringWidth()) or 0
        if t and t ~= "" and w > 0 then
            p:SetSize(w + 28, (p.fs == UI.pot and 26) or 21)
            p:Show()
        else
            p:Hide()
        end
    end
end

-- Tournament line: level, blinds, and time to the next level.
function UI.UpdateTourney()
    local sess = UI.session
    local v = sess and sess.view
    local tm = v and v.tourney
    if not UI.tourneyText then return end
    if not tm or not sess.host then
        UI.tourneyText:Hide() UI.tourneyPill:Hide()
        return
    end
    local champ
    for _, s in ipairs(v.seats) do if s.place == 1 then champ = s.name end end
    local text
    if champ and UI.winnerKnown ~= false then
        text = "Tournament over"
    else
        text = ("Level %d  ·  %s/%s"):format(tm.level, Comma(v.sb or 0), Comma(v.bb or 0))
        if v.handNo == 0 then
            text = text .. ("  ·  %d min levels"):format(tm.minutes)
        elseif tm.level < #Engine.LEVELS then
            local left = math.max(0, tm.left - (GetTime() - (v.receivedAt or GetTime())))
            if left <= 0 then
                text = text .. "  ·  up next hand"
            else
                text = text .. ("  ·  next %d:%02d"):format(math.floor(left / 60), math.floor(left % 60))
            end
        end
    end
    -- A watcher has no Sit out box there, so the line starts at the edge.
    local lone = sess.spectating and v.handNo > 0
    if lone then text = "Watching  ·  " .. text end
    UI.tourneyText:ClearAllPoints()
    UI.tourneyText:SetPoint("LEFT", UI.tablePanel, "BOTTOMLEFT", lone and 26 or 182, 151)
    UI.tourneyText:SetText(text)
    UI.tourneyText:Show() UI.tourneyPill:Show()
    -- The winner gets the banner, once.
    -- (the winner's banner and the closing countdown are UI.Celebrate)
end

function UI.UpdateTimer()
    local sess = UI.session
    local v = sess and sess.view
    UI.UpdateTourney()
    -- Between hands: count down to the next deal.
    local h = sess and sess.hand
    if v and h and h.done and h.doneAt and h.no == v.handNo and UI.waitText and not sess.paused then
        local left = math.ceil(h.nextIn - (GetTime() - h.doneAt))
        UI.waitText:SetText(left > 0 and ("Next hand in " .. left .. "s") or "")
    end
    if v and v.closing and UI.waitText then
        local text = UI.ClosingText(v.closing)
        UI.waitText:SetText(text)
        if UI.celebrating and UI.champFrame then UI.champFrame.count:SetText(text) end
    end
    if UI.seats then for _, seat in ipairs(UI.seats) do seat.timer:Hide() end end
    if not v or not v.toAct or not v.timeLeft or not UI.slotOf then return end
    if v.street and v.street >= Engine.DONE then return end
    local slot = UI.slotOf[v.toAct]
    if not slot then return end
    local key = v.handNo .. ":" .. v.toAct .. ":" .. (v.street or "") .. ":" .. (v.currentBet or "")
    if UI.timerKey ~= key then UI.timerKey, UI.timerTotal = key, math.max(1, v.timeLeft) end
    local leftF = math.max(0, v.timeLeft - (GetTime() - v.receivedAt))
    local left = math.floor(leftF + 0.5)
    local seat = UI.seats[slot]
    if v.toAct == sess.me then
        seat:SetTag("YOUR TURN  " .. left .. "s", 1, 0.82, 0, true)
        if left <= 5 and left > 0 and UI.lastTick ~= key .. left then
            UI.lastTick = key .. left
            Sound("tick")
        end
    else
        seat:SetTag(left .. "s", 1, 0.82, 0, true)
    end
    local frac = math.min(1, leftF / UI.timerTotal)
    seat.timer:SetValue(frac)
    seat.timer:SetStatusBarColor(1, 0.25 + 0.6 * frac, 0.1 * frac)
    seat.timer:Show()
end

-- A different table (or none): nothing of the last table's hand may carry
-- over, or the new table's first hand would look already played.
function UI.ForgetTable()
    anim.handNo, anim.street, anim.bets, anim.board, anim.paid = -1, -1, {}, "", false
    anim.winAt, anim.boardAt, anim.boardFree, anim.holesAt, anim.boardReady, anim.last = nil, nil, nil, nil, 0, {}
    UI.animGen = (UI.animGen or 0) + 1
    UI.betHold, UI.odds, UI.dealingUntil = {}, nil, nil
    UI.autoHand, UI.autoAct, UI.autoBet, UI.lastPrompt = nil, nil, nil, nil
    if UI.HideBanner then UI.HideBanner() end
    if UI.HideShowcase then UI.HideShowcase() end
    if UI.StopCelebration then UI.StopCelebration() end
    if UI.confirm then UI.confirm:Hide() end
end

function UI.Refresh()
    local key = UI.session and (UI.session.host or UI.session.pendingHost) or false
    if key ~= UI.tableKey then
        UI.tableKey = key
        UI.ForgetTable()
    end
    if not UI.frame or not UI.frame:IsShown() then return end
    local sess = UI.session
    local atTable = sess.host ~= nil
    UI.lobby:SetShown(not atTable)
    UI.tablePanel:SetShown(atTable)
    if not atTable then UI.UpdateKeys(false) end
    UI.RefreshSettings()
    if atTable then UI.RefreshTable() else
        UI.frame.title:SetText("Hold'em")
        UI.winnerKnown = nil
        UI.RefreshLobby()
    end
    UI.RefreshStandings()       -- after the table, which decides whether the result may show yet
    local log = sess.log
    if UI.lastLogged ~= log[#log] or UI.loggedCount ~= #log then
        UI.logFrame:Clear()
        for _, line in ipairs(log) do UI.logFrame:AddMessage(line) end
        UI.lastLogged, UI.loggedCount = log[#log], #log
    end
    UI.UpdateTimer()
end
