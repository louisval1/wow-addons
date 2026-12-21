-- UI: the lobby and the blackjack table window, with animations.

local ADDON_NAME, ns = ...
local Cards, Engine = ns.Cards, ns.Engine

local UI = {}
ns.UI = UI

local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
local BACKDROP = BackdropTemplateMixin and "BackdropTemplate" or nil
local WHITE = "Interface\\Buttons\\WHITE8X8"
local FONT = STANDARD_TEXT_FONT

-- Table styles: the room behind the table, the button plates and the 3D
-- dealer (Media\themes\<id>\). The blackjack table and console are the
-- same in every style.
-- The event log { left, bottom, height, width }, fitted inside the dark
-- panel of the console art.
local LOG_RECT = { 43, 42, 65, 256 }
UI.THEMES = {
    { id = "tavern",   name = "Booty Bay tavern" },
    { id = "horde",    name = "Orgrimmar" },
    { id = "alliance", name = "Stormwind" },
    { id = "nightelf", name = "Darnassus" },
    { id = "dwarf",    name = "Ironforge" },
    { id = "troll",    name = "Revantusk Village" },
}

local function Comma(n)
    n = tostring(math.floor(tonumber(n) or 0))
    local out = n:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
UI.Comma = Comma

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
    btn:SetScript("OnMouseDown", function() btn.label:SetPoint("CENTER", (btn.labelX or 0) + 1, 0) end)
    btn:SetScript("OnMouseUp", function() btn.label:SetPoint("CENTER", btn.labelX or 0, 1) end)
    btn:SetScript("OnClick", onClick)
    function btn:SetLabel(t) self.label:SetText(t) end
    function btn:SetActive(on)
        self:SetEnabled(on)
        self.bg:SetDesaturated(not on)
        self.label:SetAlpha(on and 1 or 0.45)
    end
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
            self.tex:SetTexture(MEDIA .. "cards.blp")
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
local SIZES = { chip = { 30, 30 }, card = { 46, 64 } }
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

    local f = CreateFrame("Frame", "BlackjackFrame", UIParent, BACKDROP)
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
    tinsert(UISpecialFrames, "BlackjackFrame")    -- Escape closes it

    -- The room behind the table.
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
    f.title:SetText("Blackjack")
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
    logBg:SetColorTexture(0, 0, 0, 0)
    log:SetSize(270, 108)
    log:SetFontObject(GameFontHighlightSmall)
    -- 11 px text on 13 px lines: 5 whole lines fill the 65 px log
    if log.SetFont then log:SetFont(FONT, 11, "") end
    if log.SetSpacing then log:SetSpacing(2) end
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
    if UI.wood then
        UI.wood:SetTexture(art and (MEDIA .. "themes\\" .. art .. "\\room.blp") or (MEDIA .. "stone.blp"))
    end
    UI.consoleArt:SetTexture(MEDIA .. "bj_console.blp")
    UI.consoleArt:Show()
    if UI.SetDealerModel then UI.SetDealerModel(theme.id) end
    for _, b in ipairs(allButtons) do b:SetTheme(art) end
    if UI.logFrame then
        UI.logFrame:ClearAllPoints()
        UI.logFrame:SetPoint("BOTTOMLEFT", UI.frame, "BOTTOMLEFT", LOG_RECT[1], LOG_RECT[2])
        UI.logFrame:SetSize(LOG_RECT[4], LOG_RECT[3])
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
        b.iconInset = inset
    else
        b.icon = false
        b.label:SetPoint("CENTER")
    end
    -- The label sits in the middle of the button, or in the middle of the
    -- space beside the icon when the middle would run into it.
    function b:SetText(t)
        self.label:SetText(t)
        if not self.icon then return end
        local sw = (self.label.GetStringWidth and self.label:GetStringWidth()) or 0
        local iconRight = self.iconInset + h * 0.62 + 4
        local x = 0
        if (w - sw) / 2 < iconRight then x = (iconRight + (w - self.iconInset)) / 2 - w / 2 end
        self.label:ClearAllPoints()
        self.label:SetPoint("CENTER", x, 0)
    end
    b:SetText(text)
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
-- stays where it is. The size is saved like /blackjack scale.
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
            local newEff = math.min((cx - left) / 880, (top - cy) / (UI.windowH or 640))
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

-- Round history: a panel attached to the right of the window that slides
-- out and back with the tab on its edge. One row per round: the dealer's
-- hand, your result, and everyone else's.
local HIST_W, ROW_H, HIST_ROWS = 250, 80, 5
function UI.CreateHistory(f)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetPoint("TOPLEFT", f, "TOPRIGHT", -6, -24)
    holder:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", -6, 24)
    holder:SetWidth(1)
    if holder.SetClipsChildren then holder:SetClipsChildren(true) end
    UI.histHolder = holder

    local p = CreateFrame("Frame", nil, holder, BACKDROP)
    p:SetPoint("TOPRIGHT")
    p:SetPoint("BOTTOMRIGHT")
    p:SetWidth(HIST_W)
    SetBackdrop(p, { 0.04, 0.04, 0.07, 0.96 }, "Interface\\DialogFrame\\UI-DialogBox-Border", 16)
    p:EnableMouseWheel(true)
    UI.histPanel = p

    local title = LobbyText(p, 18, 1, 0.82, 0.35, HEADING_FONT)
    title:SetPoint("TOP", 0, -14)
    title:SetText("Tonight's table")

    UI.histRows = {}
    for i = 1, HIST_ROWS do
        local r = CreateFrame("Frame", nil, p)
        r:SetSize(HIST_W - 28, ROW_H)
        r:SetPoint("TOP", 0, -206 - (i - 1) * ROW_H)
        r.no = LobbyText(r, 11, 0.7, 0.68, 0.6)
        r.no:SetPoint("TOPLEFT", 2, -10)
        r.pot = LobbyText(r, 14, 1, 0.84, 0.3)
        r.pot:SetPoint("TOPRIGHT", -2, -9)
        r.name = LobbyText(r, 13, 1, 1, 1)
        r.name:SetPoint("TOPLEFT", 2, -25)
        r.name:SetWidth(HIST_W - 120)
        r.name:SetJustifyH("LEFT")
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.hand = LobbyText(r, 12, 1, 0.82, 0.45)
        r.hand:SetPoint("TOPLEFT", 2, -42)
        r.others = LobbyText(r, 11, 0.8, 0.78, 0.7)
        r.others:SetPoint("TOPLEFT", 2, -60)
        r.others:SetWidth(HIST_W - 34)
        r.others:SetJustifyH("LEFT")
        if r.others.SetWordWrap then r.others:SetWordWrap(false) end
        -- the dealer's cards, fanned
        r.cards = {}
        for c = 1, 5 do
            local card = r:CreateTexture(nil, "ARTWORK", nil, c)
            card:SetSize(20, 28)
            card:SetPoint("TOPRIGHT", -2 - (5 - c) * 14, -27)
            r.cards[c] = card
        end
        local d = r:CreateTexture(nil, "ARTWORK")
        d:SetTexture(LOBBY .. "divider.blp")
        d:SetSize(HIST_W - 30, 12)
        d:SetPoint("CENTER", r, "BOTTOM", 0, 0)
        r:Hide()
        UI.histRows[i] = r
    end
    UI.histEmpty = LobbyText(p, 13, 0.75, 0.72, 0.62)
    UI.histEmpty:SetPoint("TOP", 0, -226)
    UI.CreateStats(p)
    UI.histEmpty:SetWidth(HIST_W - 40)
    UI.histEmpty:SetText("No rounds played yet.\nResults show up here after each round.")
    UI.histScroll = 0
    p:SetScript("OnMouseWheel", function(_, delta)
        local n = #(UI.session.history or {})
        UI.histScroll = math.max(0, math.min(math.max(0, n - HIST_ROWS), UI.histScroll - delta))
        UI.RefreshHistory()
    end)

    -- The tab that opens and closes it, riding on the panel's outer edge.
    local tab = CreateFrame("Button", nil, f, BACKDROP)
    tab:SetSize(26, 92)
    tab:SetPoint("LEFT", holder, "RIGHT", -3, 0)
    tab:SetFrameLevel(f:GetFrameLevel() + 80)
    SetBackdrop(tab, { 0.1, 0.06, 0.04, 0.95 }, "Interface\\DialogFrame\\UI-DialogBox-Border", 12)
    tab.arrow = tab:CreateTexture(nil, "ARTWORK")
    tab.arrow:SetSize(24, 24)
    tab.arrow:SetPoint("CENTER")
    tab:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    tab:SetScript("OnClick", function() UI.SetHistoryOpen(not UI.db.historyOpen) end)
    tab:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(UI.db.historyOpen and "Hide round history" or "Show round history")
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.histTab = tab
    UI.SetHistoryOpen(UI.db.historyOpen, true)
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

-- A new round result arrived: keep it out of the panel until the table has
-- shown how it ended, so the panel doesn't spoil the dealer's draw.
function UI.OnHistory()
    local hist = UI.session.history or {}
    local no = hist[1] and hist[1].no
    UI.histHoldNo = no
    UI.histScroll = 0
    local wait = math.max(2, (UI.resultsAt or 0) - GetTime() + 1)
    C_Timer.After(wait, function()
        if UI.histHoldNo == no then UI.histHoldNo = nil end
        UI.RefreshHistory()
    end)
    UI.RefreshHistory()
end

local RESULT_TEXT = { B = "Blackjack", W = "Win", P = "Push", L = "Lose", X = "Bust", S = "Surrender" }

local function NetText(n)
    n = n or 0
    if n > 0 then return "|cff60e060+" .. Comma(n) .. "|r" end
    if n < 0 then return "|cffff6050-" .. Comma(-n) .. "|r" end
    return "|cffd0d0d0even|r"
end
UI.NetText = NetText

function UI.RefreshHistory()
    if not UI.histRows then return end
    UI.RefreshStats()
    local hist = (UI.session and UI.session.history) or {}
    -- hold back the newest round until the table has finished showing it
    local first = 1
    if hist[1] and UI.histHoldNo == hist[1].no then first = 2 end
    UI.histEmpty:SetShown(#hist < first)
    for i, r in ipairs(UI.histRows) do
        local e = hist[first - 1 + i + UI.histScroll]
        if e then
            local dealer = Cards.Split(e.dealer)
            r.no:SetText("Round #" .. e.no)
            r.pot:SetText("Dealer " .. Cards.Describe(dealer))
            if e.mine then
                local names = {}
                for _, code in ipairs(e.mine.results) do names[#names + 1] = RESULT_TEXT[code] or code end
                r.name:SetText("You: " .. NetText(e.mine.net))
                r.hand:SetText(table.concat(names, ", "))
                r.hand:SetTextColor(1, 0.82, 0.45)
            else
                r.name:SetText("You sat this one out")
                r.hand:SetText("")
            end
            local others = {}
            for _, p in ipairs(e.players) do
                if p ~= e.mine then others[#others + 1] = p.name:match("^%S+") .. " " .. NetText(p.net) end
            end
            r.others:SetText(table.concat(others, "  "))
            for c = 1, 5 do
                local tex = r.cards[c]
                if dealer[c] then
                    tex:SetTexture(MEDIA .. "cards.blp")
                    tex:SetTexCoord(CardCoords(dealer[c]))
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
    holder:SetPoint("CENTER", felt, "CENTER", 0, -4)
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

function UI.ShowBanner(title, sub, delay)
    local b = UI.banner
    if not b then return end
    b.gen = b.gen + 1
    local gen = b.gen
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
            C_Timer.After(UI.T.banner, function()
                if b.gen ~= gen then return end
                UI.Tween(0.6, function(p) if b.gen == gen then b:SetAlpha(1 - p) end end,
                    function() if b.gen == gen then b:Hide() end end)
            end)
        end, 0, nil, "out")
    end)
end

function UI.HideBanner()
    if UI.banner then UI.banner.gen = UI.banner.gen + 1 UI.banner:Hide() end
end

-- Minimap button: click to open, drag to move around the minimap.
function UI.CreateMinimapButton()
    if not Minimap or UI.minimapBtn then return end
    local b = CreateFrame("Button", "BlackjackMinimapButton", Minimap)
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
        GameTooltip:SetText("Blackjack")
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
    -- The name on the title plaque (the plaque art itself is blank).
    local name = LobbyText(l, 36, 1, 0.8, 0.32, HEADING_FONT)
    name:SetText("Blackjack")
    name:SetShadowOffset(2, -2)
    name:SetPoint("CENTER", l, "TOPLEFT", 444, -33)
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
        { key = "stack", label = "Starting chips", icon = "chips" },
        { key = "minBet", label = "Minimum bet", icon = "small" },
        { key = "maxBet", label = "Maximum bet", icon = "big" },
        { key = "maxSeats", label = "Seats (1-6)", icon = "chair" },
        { key = "turnTime", label = "Turn timer (sec)", icon = "timer" },
        { key = "rebuys", label = "Rebuys per player", icon = "rebuy" },
        { key = "h17", label = "Dealer on soft 17", icon = "cards" },
        { key = "surrender", label = "Surrender", icon = "leave" },
        { key = "sideBets", label = "Side bets", icon = "chips" },
    }
    UI.hostFields = {}
    for i, fd in ipairs(fields) do
        local y = 138 + (i - 1) * 31
        local ic = LobbyIcon(l, fd.icon, 28)
        At(ic, 64, y)
        local lab = LobbyText(l, 15, 1, 0.93, 0.8)
        lab:SetText(fd.label)
        At(lab, 94, y, "LEFT")
        if fd.key == "rebuys" then
            -- Cycles Unlimited, Off, 1, 2, 3, 5. Right-click goes back.
            local b
            b = PlaqueButton(l, "", 104, 28, 13, nil, function(_, button)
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
        elseif fd.key == "h17" or fd.key == "surrender" or fd.key == "sideBets" then
            -- On/off house rules: click to flip.
            local names = fd.key == "h17" and { [true] = "Hits", [false] = "Stands" }
                or fd.key == "sideBets" and { [true] = "Offered", [false] = "Off" } or { [true] = "Allowed", [false] = "Off" }
            local b
            b = PlaqueButton(l, names[db[fd.key] and true or false], 104, 28, 13, nil, function()
                db[fd.key] = not db[fd.key]
                b:SetText(names[db[fd.key]])
            end)
            At(b, 280, y)
        else
            local e = GoldBox(l, 88, 26)
            At(e, 282, y)
            e:SetText(tostring(db[fd.key]))
            UI.hostFields[fd.key] = e
        end
        if i < #fields then Divider(l, 48, 324, y + 15) end
    end

    -- Where to open it: your party or raid, or the whole guild.
    UI.scopeBtns = {}
    local function scopeBtn(scope, label, icon, x)
        local b = PlaqueButton(l, label, 132, 38, 14, nil, function()
            db.scope = scope
            UI.RefreshLobby()
        end)
        At(b, x, 420)
        b.scope = scope
        UI.scopeBtns[#UI.scopeBtns + 1] = b
    end
    scopeBtn("group", "Party / Raid", "party", 118)
    scopeBtn("guild", "Guild", "guild", 256)
    local open = PlaqueButton(l, "Open table", 262, 66, 21, "cards", function()
        local opts = {}
        for key, e in pairs(UI.hostFields) do opts[key] = tonumber(e:GetText()) or db[key] end
        opts.maxSeats = math.max(1, math.min(6, opts.maxSeats))
        opts.turnTime = math.max(10, math.min(300, opts.turnTime))
        opts.stack = math.max(1, opts.stack)
        opts.minBet = math.max(1, math.min(opts.stack, opts.minBet))
        opts.maxBet = math.max(opts.minBet, opts.maxBet)
        for k, v in pairs(opts) do db[k] = v end
        for key, e in pairs(UI.hostFields) do e:SetText(tostring(db[key])) end
        opts.rebuys = db.rebuys or -1
        opts.h17, opts.surrender = db.h17 and true or false, db.surrender and true or false
        opts.sideBets = db.sideBets and true or false
        opts.scope = db.scope == "guild" and "guild" or "group"
        if opts.scope == "guild" and not ns.Net.InGuild() then
            UI.session:Log("|cffff8040You're not in a guild. Pick Party / Raid instead.|r")
            UI.Refresh()
            return
        elseif opts.scope == "group" and not ns.Net.GroupChannel() then
            UI.session:Log("|cffff8040You're not in a party or raid, so you play alone until friends group with you.|r")
        end
        opts.theme = db.theme or "tavern"
        UI.session:OpenTable(opts)
        UI.Refresh()
    end)
    At(open, 186, 482)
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
        row.join = PlaqueButton(row, "Join", 118, 46, 18, nil, function()
            if row.host then UI.session:Join(row.host) end
        end)
        row.join:SetPoint("RIGHT", -6, 0)
        local d = row:CreateTexture(nil, "ARTWORK")
        d:SetTexture(LOBBY .. "divider.blp")
        d:SetSize(450, 28)
        d:SetPoint("CENTER", row, "BOTTOM", 0, -2)
        row:Hide()
        UI.tableRows[i] = row
    end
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
    note:SetText("Everyone needs the Blackjack addon and must be in your party, raid or guild.\nYou all play against the house. Chips are pretend: no gold ever changes hands.")
    note:SetWidth(700)
    note:SetJustifyH("CENTER")
    At(note, 440, 578)
end

function UI.RefreshLobby()
    local s = UI.session
    local list = {}
    for _, t in pairs(s.tables) do list[#list + 1] = t end
    table.sort(list, function(a, b) return a.host < b.host end)
    for i, row in ipairs(UI.tableRows) do
        local t = list[i]
        if t then
            row.host = t.host
            row.name:SetText(t.host .. "'s table")
            row.info:SetText(string.format("%sBets %s-%s  ·  %d/%d seats  ·  %s chips",
                t.scope == "guild" and "|cff7fe07fGuild|r  ·  " or "",
                Comma(t.minBet), Comma(t.maxBet), t.count or 0, t.maxSeats or 6, Comma(t.stack)))
            row.rebuys:SetText(RebuyInfo(t.rebuys) .. " per player  ·  dealer " .. (t.h17 and "hits" or "stands on")
                .. " soft 17" .. (t.surrender and "  ·  surrender" or "") .. (t.sideBets and "  ·  side bets" or ""))
            UI.SetPortrait(row.portrait, t.host)
            local pending = s.pendingHost == t.host
            row.join:SetText(pending and "..." or "Join")
            row.join:SetActive(not pending and t.count < (t.maxSeats or 6))
            row:Show()
        else
            row:Hide()
        end
    end
    UI.noTables:SetShown(#list == 0)
    for _, b in ipairs(UI.scopeBtns) do b:SetActive(true) b:SetSelected(b.scope == (UI.db.scope or "group")) end
    local last = s.log[#s.log]
    UI.lobbyStatus:SetText(last or "")
end

---------------------------------------------------------------------------
-- Table
---------------------------------------------------------------------------

local E = Engine

-- Positions are offsets from the centre of UI.felt (y up), a 780x390 box
-- whose centre is 322 px below the top of the window. The table art
-- (620x310) sits 5 px below that centre, with the dealer's rail and chip
-- tray along its top. The 3D dealer stands behind the rail. Players sit
-- around the outside of the table, on an arc; seat 1 ("first base", who
-- plays first) is on the right, as at a real table.
local TABLE_W, TABLE_H, TABLE_Y = 620, 310, -5
local CW, CH = 42, 59            -- card size in a single hand
local SPLIT_SCALE = 0.76         -- cards shrink when a seat has split hands
local SPLIT_GAP = 48             -- distance between split hands
local FAN_X, FAN_Y = 16, 6       -- each card sits this far right of / above the last
local DEALER_XY = { 0, 68 }
local DEALER_SPOT = { 0, 120 }   -- hands lean toward this point
local SHOE_XY = { 98, 76 }
local TRAY_XY = { 0, 120 }       -- the house's chips, in the painted tray
local WINDOW_H = 700             -- the window is this tall at a table (640 in the lobby)

local RESULT_TAGS = {
    B = { "BLACKJACK", 0.92, 0.72, 0.15, true }, W = { "WIN", 0.92, 0.72, 0.15, true },
    P = { "PUSH", 0.2, 0.55, 0.5 }, L = { "LOSE", 0.42, 0.42, 0.42 },
    X = { "BUST", 0.62, 0.16, 0.14 }, S = { "SURRENDER", 0.42, 0.42, 0.42 },
}

-- Six fixed places around the outside of the table, slot 1 on the right
-- ("first base") round to slot 6 on the left. Each has a point on the
-- table's rim; the betting spot and the cards sit on the line from there
-- to the dealer (hand = where the cards go, placed so neighbouring hands
-- and the shoe stay clear of each other), and the seat itself sits just
-- outside the rim, with its name plate away from the table's middle.
local SLOTS = {
    { rim = { 279, -3 },    hand = { 192, 66 }, seat = { 362, -13 },   side = "right" },
    { rim = { 191, -101 },  hand = { 132, -6 }, seat = { 288, -135 },  side = "right" },
    { rim = { 78, -151 },   hand = { 53, -33 }, seat = { 80, -193 },   side = "right" },
    { rim = { -78, -151 },  hand = { -53, -33 }, seat = { -80, -193 },  side = "left" },
    { rim = { -191, -101 }, hand = { -132, -6 }, seat = { -288, -135 }, side = "left" },
    { rim = { -279, -3 },   hand = { -192, 66 }, seat = { -362, -13 },  side = "left" },
}
for _, sl in ipairs(SLOTS) do
    local dx, dy = DEALER_SPOT[1] - sl.rim[1], DEALER_SPOT[2] - sl.rim[2]
    local l = math.sqrt(dx * dx + dy * dy)
    sl.ux, sl.uy = dx / l, dy / l
    sl.x, sl.y = sl.seat[1], sl.seat[2]
    sl.sx, sl.sy = sl.rim[1] + sl.ux * 57, sl.rim[2] + sl.uy * 57       -- betting spot
    sl.hx, sl.hy = sl.hand[1], sl.hand[2]                               -- cards
    sl.px = sl.x + (sl.side == "left" and 46 or -46)                    -- portrait
end
UI.SLOTS = SLOTS
-- Perfect Pairs to one side of the spot, 21+3 to the other
local function SideXY(sl, kind)
    local k = kind == "pp" and 1 or -1
    return sl.sx - sl.uy * 37 * k, sl.sy + sl.ux * 37 * k
end
-- Seats fill from the middle outwards, so a small game sits in front of
-- the dealer.
local SLOT_ORDER = { 3, 4, 2, 5, 1, 6 }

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

-- A seat outside the table: portrait on the left, name and chips on a
-- plate to its right, a status tag under the plate.
local function CreateSeat(parent)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(140, 64)

    s.glow = s:CreateTexture(nil, "BACKGROUND")
    s.glow:SetTexture(MEDIA .. "glow.blp")
    s.glow:SetSize(86, 86)
    s.glow:SetPoint("CENTER", -46, 0)
    s.glow:SetVertexColor(1, 0.9, 0.5, 1)
    s.glow:SetBlendMode("ADD")
    s.glow:Hide()

    s.portrait = s:CreateTexture(nil, "ARTWORK")
    s.portrait:SetSize(48, 48)
    s.portrait:SetPoint("CENTER", -46, 0)
    CircleMask(s, s.portrait)

    s.plate = CreateFrame("Frame", nil, s)
    s.plate:SetSize(100, 32)
    s.plate:SetPoint("CENTER", 20, 8)
    local pt = s.plate:CreateTexture(nil, "BACKGROUND")
    pt:SetAllPoints()
    pt:SetTexture(MEDIA .. "plate.blp")
    s.plate.hl = s.plate:CreateTexture(nil, "OVERLAY")
    s.plate.hl:SetAllPoints()
    s.plate.hl:SetTexture(MEDIA .. "plate.blp")
    s.plate.hl:SetBlendMode("ADD")
    s.plate.hl:SetVertexColor(0.35, 0.28, 0)
    s.plate.hl:Hide()
    s.name = Text(s.plate, 11, "OUTLINE", 1, 1, 1)
    s.name:SetPoint("CENTER", 0, 7)
    s.name:SetWidth(84)
    s.name:SetWordWrap(false)
    s.chips = Text(s.plate, 11, "OUTLINE", 1, 0.84, 0.2)
    s.chips:SetPoint("CENTER", 0, -7)

    -- the ring sits above the plate, so the plate tucks in behind it
    local ringHolder = CreateFrame("Frame", nil, s)
    ringHolder:SetAllPoints()
    ringHolder:SetFrameLevel(s.plate:GetFrameLevel() + 2)
    s.ring = ringHolder:CreateTexture(nil, "OVERLAY")
    s.ring:SetTexture(MEDIA .. "ring.blp")
    s.ring:SetSize(64, 64)
    s.ring:SetPoint("CENTER", s.portrait, "CENTER")

    s.tag = CreateFrame("Frame", nil, s)
    s.tag:SetSize(98, 15)
    s.tag:SetPoint("CENTER", 20, -17)
    s.tag.tex = s.tag:CreateTexture(nil, "ARTWORK")
    s.tag.tex:SetAllPoints()
    s.tag.tex:SetTexture(MEDIA .. "tag.blp")
    s.tag.text = Text(s.tag, 9, "OUTLINE", 1, 1, 1)
    s.tag.text:SetPoint("CENTER", 0, 0)
    function s:SetTag(text, r, g, b, dark)
        if not text then self.tag:Hide() return end
        self.tag:Show()
        self.tag.tex:SetVertexColor(r, g, b)
        self.tag.text:SetText(text)
        self.tag.text:SetFont(FONT, 9, dark and "" or "OUTLINE")
        if dark then self.tag.text:SetTextColor(0.15, 0.1, 0) else self.tag.text:SetTextColor(1, 1, 1) end
    end

    -- Turn timer: a thin bar under the tag that runs down, gold to red.
    s.timer = CreateFrame("StatusBar", nil, s)
    s.timer:SetSize(90, 4)
    s.timer:SetPoint("CENTER", 20, -28)
    s.timer:SetStatusBarTexture(WHITE)
    s.timer:SetMinMaxValues(0, 1)
    local tbg = s.timer:CreateTexture(nil, "BACKGROUND")
    tbg:SetAllPoints()
    tbg:SetColorTexture(0, 0, 0, 0.6)
    s.timer:Hide()

    -- "right": portrait on the left, plate to its right. "left": mirrored,
    -- so the plate is always on the side away from the middle of the table.
    function s:SetSide(side)
        if self.side == side then return end
        self.side = side
        local k = side == "left" and -1 or 1
        for obj, at in pairs({ [self.glow] = { -46, 0 }, [self.portrait] = { -46, 0 }, [self.plate] = { 20, 8 },
            [self.tag] = { 20, -17 }, [self.timer] = { 20, -28 } }) do
            obj:ClearAllPoints()
            obj:SetPoint("CENTER", self, "CENTER", at[1] * k, at[2])
        end
    end
    return s
end

-- Text on a small dark plaque, so it reads on every felt colour.
local function Pill(parent, size, r, g, b)
    local fs = Text(parent, size, "OUTLINE", r, g, b)
    local p = parent:CreateTexture(nil, "BORDER")
    p:SetTexture(MEDIA .. "lobby\\input.blp")
    p:SetVertexColor(1, 1, 1, 0.92)
    p:SetPoint("CENTER", fs, "CENTER", 0, 0)
    p.fs = fs
    fs.pill = p
    UI.pills[#UI.pills + 1] = p
    return fs
end

-- Card frames are handed out per position ("Bob:2:3" = Bob's second hand,
-- third card; "D:1" = the dealer's first) and handed back each round.
local cardPool, freeCards = {}, {}
UI.cardPool = cardPool       -- for the offline tests
local function CardFor(key)
    local c = cardPool[key]
    if c then return c, false end
    c = table.remove(freeCards)
    if not c then
        c = CreateCard(UI.felt, CW, CH)
    end
    c:Reset()
    c.landAt, c.card = nil, nil
    cardPool[key] = c
    return c, true
end

local function SizeCard(c, s)
    local w, h = CW * s, CH * s
    if c.w ~= w then
        c.w, c.h = w, h
        c:SetSize(w, h)
    end
end

local function ReleaseCards()
    for key, c in pairs(cardPool) do
        c:Reset()
        freeCards[#freeCards + 1] = c
        cardPool[key] = nil
    end
end

local labelPool = {}
local function HandLabel(i)
    local l = labelPool[i]
    if not l then
        l = Pill(UI.felt, 11, 1, 0.95, 0.8)
        labelPool[i] = l
    end
    return l
end

-- An icon from the Codex action atlas (4x2): 1 Hit, 2 Stand, 3 Double,
-- 4 Split, 5 Surrender, 6 Insurance, 7 Rebet, 8 Clear.
local function AddIcon(btn, idx, size)
    local col, row = (idx - 1) % 4, math.floor((idx - 1) / 4)
    local ic = btn:CreateTexture(nil, "ARTWORK")
    ic:SetTexture(MEDIA .. "bj_icons.blp")
    ic:SetTexCoord(col / 4, (col + 1) / 4, row / 2, (row + 1) / 2)
    ic:SetSize(size, size)
    ic:SetPoint("LEFT", 8, 0)
    btn.icon = ic
    btn.labelX = (size + 8) / 2
    btn.label:SetPoint("CENTER", btn.labelX, 1)
    return btn
end

-- A round chip from the Codex chip strip (1 white, 2 red, 3 green,
-- 4 black, 5 purple) with its value printed on it.
local function ChipButton(parent, idx, size, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    local tex = b:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetTexture(MEDIA .. "bj_chips.blp")
    tex:SetTexCoord((idx - 1) * 256 / 2048, idx * 256 / 2048, 0, 1)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture(MEDIA .. "bj_chips.blp")
    hl:SetTexCoord((idx - 1) * 256 / 2048, idx * 256 / 2048, 0, 1)
    hl:SetBlendMode("ADD")
    hl:SetVertexColor(0.3, 0.3, 0.3)
    b.label = Text(b, 12, "OUTLINE", 1, 1, 1)
    b.label:SetPoint("CENTER", 0, 0)
    b:SetScript("OnMouseDown", function() b.label:SetPoint("CENTER", 1, -1) end)
    b:SetScript("OnMouseUp", function() b.label:SetPoint("CENTER", 0, 0) end)
    b:SetScript("OnClick", onClick)
    function b:SetLabel(t) self.label:SetText(t) end
    return b
end

---------------------------------------------------------------------------
-- The 3D dealer: a character model standing behind the table's rail. It
-- changes with the table style and reacts to the deal and the results.
---------------------------------------------------------------------------

-- Creature display ids (unchanged since 1.12) and the NPC each comes from,
-- as a fallback for SetCreature.
UI.DEALERS = {
    tavern   = { 7105, 6807 },     -- Innkeeper Skindle, Booty Bay (goblin)
    alliance = { 5444, 6740 },     -- Innkeeper Allison, Stormwind (human)
    horde    = { 5706, 6929 },     -- Innkeeper Gryshka, Orgrimmar (orc)
    nightelf = { 5439, 6735 },     -- Innkeeper Saelienne, Darnassus (night elf)
    dwarf    = { 3047, 5111 },     -- Innkeeper Firebrew, Ironforge (dwarf)
    troll    = { 10714, 14731 },   -- Lard, Revantusk Village (troll)
}
-- Animation ids: stand, talk, wave, bow, cheer, laugh, applaud.
local ANIM = { stand = 0, talk = 60, wave = 67, bow = 66, cheer = 68, laugh = 70, applaud = 80, nod = 185 }

function UI.CreateDealer(t)
    if not UI.db.dealer3d then return end
    local ok, m = pcall(CreateFrame, "PlayerModel", nil, t)
    if not ok or not m then return end
    UI.dealer = m
    -- The frame is tall enough for the whole body, framed head to feet by
    -- the full-body camera. Its lower half runs down behind the table
    -- (the felt is drawn above it), so only the head, shoulders and
    -- chest show above the rail.
    m:SetSize(300, 320)
    UI.PlaceDealer()
    m:SetFrameLevel(t:GetFrameLevel() + 1)
    UI.dealerModelId = nil
    -- the camera and pose only stick once the model has loaded
    pcall(m.SetScript, m, "OnModelLoaded", function()
        UI.DealerCamera()
        pcall(m.SetFacing, m, 0)
        pcall(m.SetAnimation, m, ANIM.stand)
    end)
    -- a model frame can drop its model while hidden: load it again on show
    m:SetScript("OnShow", function()
        UI.dealerModelId = nil
        UI.SetDealerModel(UI.themeId)
    end)
end

-- Position and size, adjustable with /blackjack dealer up|down|bigger|smaller.
function UI.PlaceDealer()
    local m = UI.dealer
    if not m then return end
    m:ClearAllPoints()
    m:SetPoint("TOP", UI.tablePanel, "TOP", 0, -44 + (UI.db.dealerY or 0))
end

function UI.DealerCamera()
    local m = UI.dealer
    if not m then return end
    pcall(m.SetPortraitZoom, m, 0)
    pcall(m.SetCamDistanceScale, m, 1 / (UI.db.dealerSize or 1))
    pcall(m.SetPosition, m, 0, 0, 0)
end

-- Shows the dealer for a table style.
function UI.SetDealerModel(themeId)
    local m = UI.dealer
    if not m then return end
    local d = UI.DEALERS[themeId] or UI.DEALERS.tavern
    if UI.dealerModelId == d[1] then return end
    UI.dealerModelId = d[1]
    if not pcall(m.SetDisplayInfo, m, d[1]) then pcall(m.SetCreature, m, d[2]) end
    UI.DealerCamera()
    pcall(m.SetFacing, m, 0)
    pcall(m.SetAnimation, m, ANIM.stand)
end

-- Turns the dealer toward a point on the felt (nil: back to the front).
-- Facing 0 looks out of the screen; turning positive swings the dealer to
-- the viewer's right.
function UI.DealerFace(x)
    local m = UI.dealer
    if not m then return end
    local want = x and math.atan(x / 300) * 0.9 or 0
    local from = UI.dealerFacing or 0
    if math.abs(want - from) < 0.01 then return end
    UI.dealerFacing = want
    UI.Tween(0.45, function(p) pcall(m.SetFacing, m, from + (want - from) * p) end, nil, 0, nil, "out")
end

-- The dealer's speech bubble, to the right of the head.
function UI.CreateBubble(t)
    local b = CreateFrame("Frame", nil, t)
    b:SetSize(190, 84)
    b:SetPoint("TOPLEFT", t, "TOP", 84, -44)
    b:SetFrameLevel(t:GetFrameLevel() + 40)
    local tex = b:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetTexture(MEDIA .. "bj_bubble.blp")
    b.text = Text(b, 13, "", 0.2, 0.12, 0.04)
    b.text:SetPoint("TOPLEFT", 12, -10)
    b.text:SetPoint("BOTTOMRIGHT", -12, 22)
    b.text:SetJustifyH("CENTER")
    b.text:SetJustifyV("MIDDLE")
    b.text:SetShadowOffset(0, 0)
    b:Hide()
    b.gen = 0
    UI.bubble = b
end

-- The dealer says something (and gestures with it, if a kind is given).
function UI.Say(text, dur, gesture)
    local b = UI.bubble
    if not b or not text then return end
    b.gen = b.gen + 1
    local gen = b.gen
    b.text:SetText(text)
    b:SetAlpha(0)
    b:Show()
    UI.Tween(0.2, function(p) if b.gen == gen then b:SetAlpha(p) end end)
    C_Timer.After(dur or 2.6, function()
        if b.gen ~= gen then return end
        UI.Tween(0.4, function(p) if b.gen == gen then b:SetAlpha(1 - p) end end,
            function() if b.gen == gen then b:Hide() end end)
    end)
    if gesture then UI.DealerGesture(gesture) end
end

-- Plays one of the ANIM gestures, then goes back to standing.
function UI.DealerGesture(kind, hold)
    local m = UI.dealer
    if not m or not m:IsShown() or not ANIM[kind] then return end
    pcall(m.SetAnimation, m, ANIM[kind])
    UI.dealerGen = (UI.dealerGen or 0) + 1
    local gen = UI.dealerGen
    C_Timer.After(hold or 2.2, function()
        if UI.dealerGen == gen then pcall(m.SetAnimation, m, ANIM.stand) end
    end)
end

function UI.CreateTable(f)
    local t = CreateFrame("Frame", nil, f)
    UI.tablePanel = t
    t:SetAllPoints()
    UI.CreateDealer(t)
    UI.CreateBubble(t)

    local felt = CreateFrame("Frame", nil, t)
    UI.felt = felt
    felt:SetSize(780, 390)
    felt:SetPoint("TOP", 0, -127)
    felt:SetFrameLevel(t:GetFrameLevel() + 3)
    local tt = felt:CreateTexture(nil, "BACKGROUND")
    tt:SetSize(TABLE_W, TABLE_H)
    tt:SetPoint("CENTER", felt, "CENTER", 0, TABLE_Y)
    tt:SetTexture(MEDIA .. "bj_table.blp")
    UI.tableTex = tt
    UI.pills = {}
    UI.CreateBanner(felt)

    -- The shoe (a stack of backs) on the right of the felt.
    UI.shoe = {}
    for i = 1, 4 do
        local b = felt:CreateTexture(nil, "ARTWORK", nil, i)
        b:SetTexture(BackTexture())
        b:SetTexCoord(0, 234 / 256, 0, 330 / 512)
        b:SetSize(32, 45)
        b:SetPoint("CENTER", felt, "CENTER", SHOE_XY[1] + (i - 1) * 2, SHOE_XY[2] + (i - 1) * 2)
        UI.shoe[i] = b
    end

    UI.dealerLabel = Pill(felt, 12, 1, 0.93, 0.75)
    UI.phase = Pill(felt, 12, 1, 0.86, 0.55)
    UI.phase:SetPoint("CENTER", felt, "CENTER", -250, 236)
    UI.verify = Pill(felt, 10, 0.45, 1, 0.5)
    UI.verify:SetPoint("CENTER", felt, "CENTER", -250, 210)
    UI.rulesText = Pill(felt, 10, 1, 0.9, 0.6)
    UI.rulesText:SetPoint("CENTER", felt, "CENTER", -250, 184)
    -- the three plaques on the left share one width, so they stack neatly
    UI.leftPills = { UI.phase.pill, UI.verify.pill, UI.rulesText.pill }

    UI.activeGlow = felt:CreateTexture(nil, "BORDER")
    UI.activeGlow:SetTexture(MEDIA .. "glow.blp")
    UI.activeGlow:SetBlendMode("ADD")
    UI.activeGlow:SetVertexColor(1, 0.85, 0.35, 0.9)
    UI.activeGlow:Hide()

    -- Betting spots: a gold ring on the felt in front of every seat, taken
    -- or open, with the two side-bet spots beside it when the table offers
    -- side bets. Click your own side spots to switch those bets on or off.
    UI.spots, UI.sideSpots = {}, {}
    for i = 1, 6 do
        local r = felt:CreateTexture(nil, "BORDER")
        r:SetTexture(MEDIA .. "bj_spot.blp")
        r:SetSize(54, 54)
        r:Hide()
        UI.spots[i] = r
        UI.sideSpots[i] = {}
        for k, kind in ipairs({ "pp", "t3" }) do
            local b = CreateFrame("Button", nil, felt)
            b:SetSize(28, 28)
            b:SetFrameLevel(felt:GetFrameLevel() + 2)
            b.tex = b:CreateTexture(nil, "ARTWORK")
            b.tex:SetAllPoints()
            b.tex:SetTexture(MEDIA .. "bj_sidebets.blp")
            b.tex:SetTexCoord((k - 1) / 2, k / 2, 0, 1)
            b.glow = b:CreateTexture(nil, "BACKGROUND")
            b.glow:SetTexture(MEDIA .. "glow.blp")
            b.glow:SetBlendMode("ADD")
            b.glow:SetVertexColor(1, 0.85, 0.3, 0.9)
            b.glow:SetPoint("CENTER")
            b.glow:SetSize(46, 46)
            b.glow:Hide()
            -- the side bet's chip and what it paid
            b.chip = b:CreateTexture(nil, "OVERLAY")
            b.chip:SetTexture(MEDIA .. "chip_stack.blp")
            b.chip:SetSize(16, 16)
            b.chip:SetPoint("CENTER", 8, -8)
            b.chip:Hide()
            b.text = Text(b, 10, "OUTLINE", 1, 1, 1)
            b.text:SetPoint("TOP", b, "BOTTOM", 0, -1)
            b.kind = kind
            b:SetScript("OnClick", function(self)
                local sess = UI.session
                if not self.mine then return end
                sess.sides[self.kind] = not sess.sides[self.kind]
                local seat = sess:MySeat()
                if seat and (seat.bet or 0) > 0 then sess:Bet(seat.bet) end
                Sound("chip_throw")
                UI.Refresh()
            end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                if self.kind == "pp" then
                    GameTooltip:AddLine("Perfect Pairs")
                    GameTooltip:AddLine("Your first two cards are a pair.\nSame suit pays 25 to 1, same colour 12 to 1, mixed 6 to 1.", 0.85, 0.85, 0.85, true)
                else
                    GameTooltip:AddLine("21+3")
                    GameTooltip:AddLine("Your first two cards and the dealer's up card as a poker hand.\nSuited trips 100 to 1, straight flush 40, three of a kind 30, straight 10, flush 5.", 0.85, 0.85, 0.85, true)
                end
                if self.mine then
                    GameTooltip:AddLine("Click to bet the table minimum on it, or to take it off.", 0.5, 1, 0.5, true)
                end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            b:Hide()
            UI.sideSpots[i][kind] = b
        end
    end

    UI.seats, UI.bets = {}, {}
    for i = 1, 6 do
        local seat = CreateSeat(felt)
        seat:Hide()
        UI.seats[i] = seat
        local b = CreateFrame("Frame", nil, felt)
        b:SetSize(34, 34)
        b:SetFrameLevel(felt:GetFrameLevel() + 4)
        b.chips = b:CreateTexture(nil, "ARTWORK")
        b.chips:SetTexture(MEDIA .. "chip_stack.blp")
        b.chips:SetSize(34, 34)
        b.chips:SetPoint("CENTER", 0, 0)
        -- the amount is printed on the chips, so it can't run into a neighbour
        b.text = Text(b, 12, "OUTLINE")
        b.text:SetPoint("CENTER", 0, 0)
        b:Hide()
        UI.bets[i] = b
    end
    -- Your bet as you build it with the chip buttons, before it is placed.
    local pend = CreateFrame("Frame", nil, felt)
    pend:SetSize(34, 34)
    pend:SetFrameLevel(felt:GetFrameLevel() + 5)
    pend.chips = pend:CreateTexture(nil, "ARTWORK")
    pend.chips:SetTexture(MEDIA .. "chip_stack.blp")
    pend.chips:SetSize(34, 34)
    pend.chips:SetPoint("CENTER", 0, 0)
    pend.chips:SetAlpha(0.6)
    pend.text = Text(pend, 12, "OUTLINE", 0.85, 0.85, 0.85)
    pend.text:SetPoint("CENTER", 0, 0)
    pend:Hide()
    UI.pending = pend

    -- Console along the bottom (the Codex console art is drawn by the
    -- window; the event log fills its dark panel on the left). The action
    -- area runs from x 336 to 740; the host's column is to its right.
    local bar = CreateFrame("Frame", nil, t)
    UI.bar = bar
    bar:SetPoint("BOTTOMLEFT", 8, 8)
    bar:SetPoint("BOTTOMRIGHT", -8, 8)
    bar:SetHeight(126)
    bar:SetFrameLevel(t:GetFrameLevel() + 5)
    local s = function() return UI.session end
    local function small(b) b.label:SetFont(FONT, 13, "OUTLINE") return b end

    -- Betting: chips add to the amount (right-click takes one off), then
    -- Place bet sends it.
    UI.chipBtns = {}
    for i = 1, 4 do
        local b = ChipButton(bar, i, 48, function(self, button)
            local v = s().view
            if not v then return end
            local cur = tonumber(UI.betBox:GetText()) or 0
            if button == "RightButton" then
                cur = math.max(0, cur - self.amount)
                UI.betBox:SetText(cur > 0 and tostring(cur) or "")
            else
                UI.betBox:SetText(tostring(cur + self.amount))
                UI.ChipToSpot()
            end
            Sound("chip_throw")
        end)
        if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        b:SetPoint("CENTER", bar, "TOPLEFT", 360 + (i - 1) * 62, -38)
        if i == 1 then b.label:SetTextColor(0.1, 0.12, 0.3) b.label:SetFont(FONT, 12, "") end
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Add " .. Comma(self.amount or 0))
            GameTooltip:AddLine("Right-click to take one off.", 0.8, 0.8, 0.8)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        UI.chipBtns[i] = b
    end
    UI.betBox = GoldBox(bar, 116, 32)
    UI.betBox:SetPoint("CENTER", bar, "TOPLEFT", 638, -38)
    UI.betBox:SetScript("OnTextChanged", function() UI.UpdateBetLabel() UI.UpdatePending() end)
    UI.clearBtn = AddIcon(ActionButton(bar, "", 36, 34, 0.32, 0.32, 0.36, function() UI.betBox:SetText("") end, "gray"), 8, 26)
    UI.clearBtn.icon:ClearAllPoints()
    UI.clearBtn.icon:SetPoint("CENTER")
    UI.clearBtn:SetPoint("CENTER", bar, "TOPLEFT", 722, -38)

    UI.rebetBtn = AddIcon(ActionButton(bar, "REBET", 140, 50, 0.25, 0.62, 0.28, function()
        local sess = s()
        if sess.lastBet then
            local amt = UI.ClampBet(sess.lastBet)
            UI.betBox:SetText(tostring(amt))
            sess:Bet(amt)
        end
    end, "green"), 7, 36)
    UI.rebetBtn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 336, 16)
    UI.unbetBtn = ActionButton(bar, "TAKE BACK", 140, 50, 0.78, 0.2, 0.2, function() s():Bet(0) end, "red")
    UI.unbetBtn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 336, 16)
    UI.betBtn = ActionButton(bar, "PLACE BET", 256, 50, 0.92, 0.52, 0.12, function()
        local v = s().view
        if not v then return end
        local amt = UI.ClampBet(tonumber(UI.betBox:GetText()) or v.minBet)
        UI.betBox:SetText(tostring(amt))
        s():Bet(amt)
    end, "orange")
    UI.betBtn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 484, 16)
    UI.betWidgets = { UI.betBox, UI.clearBtn, UI.betBtn, UI.rebetBtn, UI.unbetBtn }
    for _, b in ipairs(UI.chipBtns) do UI.betWidgets[#UI.betWidgets + 1] = b end

    -- Playing: one row of big buttons with icons, Surrender small above.
    local function act(kind) return function() s():Act(kind) end end
    UI.hitBtn = small(AddIcon(ActionButton(bar, "HIT", 92, 50, 0.25, 0.62, 0.28, act("hit"), "green"), 1, 30))
    UI.standBtn = small(AddIcon(ActionButton(bar, "STAND", 92, 50, 0.78, 0.2, 0.2, act("stand"), "red"), 2, 30))
    UI.doubleBtn = small(AddIcon(ActionButton(bar, "DOUBLE", 110, 50, 0.92, 0.52, 0.12, act("double"), "orange"), 3, 30))
    UI.splitBtn = small(AddIcon(ActionButton(bar, "SPLIT", 92, 50, 0.32, 0.32, 0.36, act("split"), "gray"), 4, 30))
    UI.surrenderBtn = AddIcon(ActionButton(bar, "Surrender", 118, 30, 0.32, 0.32, 0.36, act("surrender"), "gray"), 5, 24)
    UI.hitBtn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 336, 16)
    UI.standBtn:SetPoint("LEFT", UI.hitBtn, "RIGHT", 6, 0)
    UI.doubleBtn:SetPoint("LEFT", UI.standBtn, "RIGHT", 6, 0)
    UI.splitBtn:SetPoint("LEFT", UI.doubleBtn, "RIGHT", 6, 0)
    UI.surrenderBtn:SetPoint("BOTTOMRIGHT", UI.splitBtn, "TOPRIGHT", 0, 10)
    UI.playWidgets = { UI.hitBtn, UI.standBtn, UI.doubleBtn, UI.splitBtn, UI.surrenderBtn }
    UI.actionBtns = { hit = UI.hitBtn, stand = UI.standBtn, double = UI.doubleBtn, split = UI.splitBtn, surrender = UI.surrenderBtn }

    -- Strategy hint: a pulsing glow behind the textbook move.
    UI.hintGlow = bar:CreateTexture(nil, "BACKGROUND")
    UI.hintGlow:SetTexture(MEDIA .. "glow.blp")
    UI.hintGlow:SetBlendMode("ADD")
    UI.hintGlow:SetVertexColor(0.4, 1, 0.5, 1)
    UI.hintGlow:Hide()

    -- Insurance question.
    UI.insureBtn = small(AddIcon(ActionButton(bar, "INSURANCE", 200, 50, 0.25, 0.62, 0.28, function() s():Insure(true) end, "green"), 6, 34))
    UI.noInsureBtn = small(ActionButton(bar, "NO INSURANCE", 198, 50, 0.78, 0.2, 0.2, function() s():Insure(false) end, "red"))
    UI.insureBtn:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 336, 16)
    UI.noInsureBtn:SetPoint("LEFT", UI.insureBtn, "RIGHT", 6, 0)
    UI.insureWidgets = { UI.insureBtn, UI.noInsureBtn }

    -- The host's column, right of the actions: Deal now and Pause. Close
    -- (or Leave) stays in the title bar, away from everything else.
    UI.dealBtn = PlaqueButton(bar, "Deal now", 96, 34, 12, "cards", function()
        local sess = s()
        local r = sess.engine and sess.engine.round
        if r and r.phase == E.BETTING and sess.engine:HasBets() and not sess.paused then sess:DealNow() end
        UI.Refresh()
    end)
    UI.pauseBtn = PlaqueButton(bar, "Pause", 96, 34, 12, "pause", function()
        local sess = s()
        sess:SetPaused(not sess.paused)
        UI.Refresh()
    end)
    UI.dealBtn:SetPoint("CENTER", bar, "TOPLEFT", 798, -38)
    UI.pauseBtn:SetPoint("CENTER", bar, "BOTTOMLEFT", 798, 41)
    UI.leaveBtn = PlaqueButton(t, "Leave", 118, 30, 13, "leave", function() s():Leave() UI.Refresh() end)
    UI.leaveBtn:SetPoint("TOPRIGHT", t, "TOPRIGHT", -40, -9)
    UI.leaveBtn:SetFrameLevel(t:GetFrameLevel() + 6)
    -- Rebuy only shows when you can't cover the minimum bet.
    UI.rebuyBtn = PlaqueButton(bar, "Rebuy", 220, 46, 18, "rebuy", function() s():Rebuy() end)
    UI.rebuyBtn:SetPoint("BOTTOM", bar, "BOTTOMLEFT", 538, 18)
    UI.waitText = Text(bar, 13, "OUTLINE", 0.9, 0.9, 0.95)
    UI.waitText:SetPoint("CENTER", bar, "BOTTOMLEFT", 538, 82)

    -- Your options, along the bottom of the log panel.
    local function Option(label, tip, onClick, anchor)
        local c = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
        c:SetSize(22, 22)
        if anchor then c:SetPoint("LEFT", anchor.label, "RIGHT", 8, -1) else c:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 30, 8) end
        c:SetFrameLevel(bar:GetFrameLevel() + 5)
        c.label = Text(c, 11, "OUTLINE", 1, 0.93, 0.8)
        c.label:SetPoint("LEFT", c, "RIGHT", 1, 1)
        c.label:SetText(label)
        c:SetScript("OnClick", onClick)
        c:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(label)
            GameTooltip:AddLine(tip, 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return c
    end
    -- Sit out: stays on until unticked. The box shows what the host has
    -- recorded, so it is only ticked once the host has taken it.
    UI.sitBox = Option("Sit out", "You keep your seat and chips but the round won't wait for your bet.\nA round you're already in plays on as normal. Untick to come back.",
        function(self)
            local want = self:GetChecked() and true or false
            self:SetChecked(not want)            -- wait for the host to confirm
            UI.session:SetAway(want)
        end)
    UI.autoBox = Option("Auto rebet", "Bets the same as last round (and the same side bets) as soon as bets open.",
        function(self)
            UI.db.autoRebet = self:GetChecked() and true or false
            UI.Refresh()
        end, UI.sitBox)
    UI.hintBox = Option("Hints", "Lights up the textbook move (basic strategy) on your turn.",
        function(self)
            UI.db.hints = self:GetChecked() and true or false
            UI.Refresh()
        end, UI.autoBox)
end

-- A chip flies from your seat to your betting spot.
function UI.ChipToSpot()
    local sess = UI.session
    local sp = UI.pos and UI.pos[sess.me]
    if not sp then return end
    Fly(UI.felt, "chip", sp.px, sp.y, sp.sx, sp.sy, { dur = 0.35, arc = 18 })
    C_Timer.After(0.36, UI.UpdatePending)
end

-- Shows the bet you are building, when it isn't the one you placed.
function UI.UpdatePending()
    local p = UI.pending
    if not p then return end
    local sess = UI.session
    local v = sess and sess.view
    local seat = sess and sess:MySeat()
    local sp = UI.pos and sess and UI.pos[sess.me]
    local amt = UI.betBox and tonumber(UI.betBox:GetText())
    if not (v and seat and sp and amt and amt > 0 and v.phase == E.BETTING and UI.betBox:IsShown())
        or amt == (seat.bet or 0) then
        p:Hide()
        return
    end
    -- on your spot until it is placed; beside a placed bet when changing it
    p:ClearAllPoints()
    p:SetPoint("CENTER", UI.felt, "CENTER", sp.sx, sp.sy)
    p.chips:SetShown((seat.bet or 0) == 0)
    p.text:ClearAllPoints()
    if (seat.bet or 0) > 0 then
        p.text:SetPoint("TOP", p, "BOTTOM", 0, -2)
        p.text:SetText("|cffb0b0b0change to|r " .. Comma(UI.ClampBet(amt)) .. "?")
    else
        p.text:SetPoint("CENTER", 0, 0)
        p.text:SetText(Comma(UI.ClampBet(amt)) .. "?")
    end
    p:Show()
end

function UI.ClampBet(amt)
    local v = UI.session.view
    local seat = UI.session:MySeat()
    if not v or not seat then return amt end
    local most = math.min(v.maxBet, seat.chips + (seat.bet or 0))
    return math.max(v.minBet, math.min(most, math.floor(amt or 0)))
end

function UI.UpdateBetLabel()
    local seat = UI.session and UI.session:MySeat()
    if not seat or not UI.betBtn then return end
    local amt = tonumber(UI.betBox:GetText())
    local label = (seat.bet or 0) > 0 and "CHANGE BET" or "PLACE BET"
    if amt and amt > 0 then label = label .. " " .. Comma(UI.ClampBet(amt)) end
    UI.betBtn:SetLabel(label)
end

---------------------------------------------------------------------------
-- Animation: compare each new state with what is on the table
---------------------------------------------------------------------------

-- Timing, in seconds. Slow enough to follow, with a beat of build-up.
local T = {
    shuffle = 0.9,      -- pause while the shoe is cut before the deal
    dealGap = 0.42,     -- between cards going out
    dealFly = 0.5,
    hitGap = 0.3,
    dealerGap = 1.0,    -- the dealer draws slowly, for suspense
    holeWait = 0.8,     -- before the hole card turns
    resultWait = 0.8,   -- after the last card before chips move
    chipFly = 0.65,
    betWindup = 0.3,
    betFly = 0.55,
    banner = 3.0,       -- how long the result banner stays up
}
UI.T = T

local anim = { round = -1 }

-- Holds a bet label until the thrown chips land on it.
UI.betHold = {}

-- Where everyone sits. pos[name] is that player's slot; pos._open lists
-- the slots still free at this table.
local function Layout(v)
    local n = math.max(#v.seats, math.min(6, v.maxSeats or #v.seats))
    local pos = { _open = {}, _used = {} }
    for i = 1, n do
        local slot = SLOT_ORDER[i]
        local seat = v.seats[i]
        if seat then
            pos[seat.name] = setmetatable({ slot = slot }, { __index = SLOTS[slot] })
            pos._used[slot] = seat
        else
            pos._open[slot] = true
        end
    end
    return pos
end

-- Centre of hand hi (of nh) for a seat, and the card scale.
local function HandXY(p, hi, nh)
    local ax, ay = p.hx, p.hy
    local s = nh > 1 and SPLIT_SCALE or 1
    return ax + (hi - (nh + 1) / 2) * SPLIT_GAP, ay, s
end

local function CardXY(hx, hy, s, ci, n)
    local x = hx + ((ci - 1) - (n - 1) / 2) * FAN_X * s
    local y = hy + (ci - 1) * FAN_Y * s
    return x, y
end

local function DealerXY(ci, n)
    return DEALER_XY[1] + ((ci - 1) - (n - 1) / 2) * 26, DEALER_XY[2]
end

-- Sends a card from the shoe to (x, y) and turns it over on landing.
local function DealCard(c, card, x, y, at, flip)
    local now = GetTime()
    local delay = math.max(0, at - now)
    Fly(UI.felt, "card", SHOE_XY[1], SHOE_XY[2], x, y, { dur = T.dealFly, arc = 16, delay = delay, launch = "card_deal" })
    c:FlipTo(card, delay + T.dealFly, flip and 0.05 or 0)
    c.landAt = now + delay + T.dealFly + (card == "??" and 0 or 2 * FLIP_HALF)
    C_Timer.After(c.landAt - now + 0.03, UI.Refresh)
    return now + delay + T.dealFly
end

local function NewRound(v)
    anim = { round = v.round, cursor = 0, dealt = false, bets = {}, resultsAt = nil, paid = false }
    UI.animGen = (UI.animGen or 0) + 1
    UI.betHold = {}
    UI.resultsAt = nil
    if UI.HideBanner then UI.HideBanner() end
    ReleaseCards()
    UI.DealerFace(nil)
    if v.phase == E.BETTING then
        UI.Say(v.round <= 1 and "Welcome to the table!\nPlace your bets." or "Place your bets!", 2.6,
            v.round <= 1 and "wave" or "talk")
    end
end

-- Once the first two cards are out: side bets and blackjacks get a word.
local function AnnounceDeal(v)
    local wins, bjs = {}, {}
    for _, p in ipairs(v.players) do
        local first = p.name:match("^%S+") or p.name
        if (p.ppPay or 0) > 0 then wins[#wins + 1] = Cards.PP_NAMES[p.ppCode] .. " for " .. first .. "!" end
        if (p.t3Pay or 0) > 0 then wins[#wins + 1] = Cards.T3_NAMES[p.t3Code] .. " for " .. first .. "!" end
        if p.hands[1] and p.hands[1].bj then bjs[#bjs + 1] = first end
    end
    if #wins > 0 then
        UI.Say(table.concat(wins, "\n"), 3, "applaud")
    elseif #bjs > 0 and not Cards.IsBlackjack(v.dealer) then
        UI.Say("Blackjack for " .. table.concat(bjs, " and ") .. "!\nPays 3 to 2.", 2.6, "applaud")
    end
end

-- Places and animates every card on the table.
local function AnimateCards(v, pos)
    local now = GetTime()
    if anim.cursor < now then anim.cursor = now end
    local face = function(card) return card == "??" and "back" or card end

    -- What each player had on the table before this update, so a split
    -- moves a card to the new hand instead of dealing it again.
    local before = {}
    for key, c in pairs(cardPool) do
        local owner = key:match("^(.*):%d+:%d+$")
        if owner and c.card then
            before[owner] = before[owner] or {}
            before[owner][c.card] = (before[owner][c.card] or 0) + 1
        end
    end
    local queue = {}
    local function want(key, card, x, y, s, kind, owner)
        local c, fresh = CardFor(key)
        SizeCard(c, s)
        c:ClearAllPoints()
        c:SetPoint("CENTER", UI.felt, "CENTER", x, y)
        if not fresh and c.card == card then
            if owner and before[owner] and (before[owner][card] or 0) > 0 then
                before[owner][card] = before[owner][card] - 1
            end
        else
            queue[#queue + 1] = { c = c, key = key, card = card, x = x, y = y, kind = kind, owner = owner, was = c.card }
        end
        return c
    end

    local players = {}
    for _, p in ipairs(v.players) do
        local sp = pos[p.name]
        if sp then
            local nh = #p.hands
            for hi, hand in ipairs(p.hands) do
                local hx, hy, s = HandXY(sp, hi, nh)
                for ci, card in ipairs(hand.cards) do
                    local x, y = CardXY(hx, hy, s, ci, #hand.cards)
                    local c = want(p.name .. ":" .. hi .. ":" .. ci, card, x, y, s, "player", p.name)
                    c:SetFrameLevel(UI.felt:GetFrameLevel() + 10 + ci)
                end
            end
            players[#players + 1] = p
        end
    end
    for ci, card in ipairs(v.dealer) do
        local x, y = DealerXY(ci, #v.dealer)
        local c = want("D:" .. ci, card, x, y, 1, "dealer")
        c:SetFrameLevel(UI.felt:GetFrameLevel() + 10 + ci)
    end
    -- Positions no longer used (a split reshuffles keys): hand them back.
    local used = {}
    for _, p in ipairs(players) do
        for hi, hand in ipairs(p.hands) do
            for ci in ipairs(hand.cards) do used[p.name .. ":" .. hi .. ":" .. ci] = true end
        end
    end
    for ci in ipairs(v.dealer) do used["D:" .. ci] = true end
    for key, c in pairs(cardPool) do
        if not used[key] then
            c:Reset()
            freeCards[#freeCards + 1] = c
            cardPool[key] = nil
        end
    end
    if #queue == 0 then return end

    -- First deal: one card each and the dealer, then again, like a real table.
    if not anim.dealt and #v.dealer >= 2 then
        anim.dealt = true
        anim.cursor = now + T.shuffle
        Sound("shuffle")
        UI.DealerGesture("talk", T.shuffle + 1.5)
        local byKey = {}
        for _, q in ipairs(queue) do byKey[q.key] = q end
        local order = {}
        for pass = 1, 2 do
            for _, p in ipairs(players) do
                local q = byKey[p.name .. ":1:" .. pass]
                if q then order[#order + 1] = q byKey[q.key] = nil end
            end
            local q = byKey["D:" .. pass]
            if q then order[#order + 1] = q byKey[q.key] = nil end
        end
        for _, q in ipairs(queue) do if byKey[q.key] then order[#order + 1] = q end end
        queue = order
        for _, q in ipairs(queue) do
            q.c.card = q.card
            DealCard(q.c, face(q.card), q.x, q.y, anim.cursor, true)
            anim.cursor = anim.cursor + T.dealGap
        end
        anim.cursor = anim.cursor + T.dealFly
        anim.sidesAt = anim.cursor
        local round = anim.round
        C_Timer.After(anim.cursor - now + 0.05, function()
            if anim.round ~= round then return end
            local sv = UI.session.view
            if sv and sv.round == round then AnnounceDeal(sv) end
            UI.Refresh()
        end)
        return
    end

    -- Later: players' new cards first, then the dealer turns the hole card
    -- and draws, one card at a time.
    for _, q in ipairs(queue) do
        local c = q.c
        if q.kind == "dealer" and q.was == "??" then
            -- the hole card turns over
            anim.cursor = anim.cursor + T.holeWait
            c.card = q.card
            c:FlipTo(q.card, 0, anim.cursor - now)
            c.landAt = anim.cursor + 2 * FLIP_HALF
            C_Timer.After(c.landAt - now + 0.03, UI.Refresh)
            anim.cursor = c.landAt
        elseif q.kind == "player" and before[q.owner] and (before[q.owner][q.card] or 0) > 0 then
            -- the card moved to a new split hand: it stays face up
            before[q.owner][q.card] = before[q.owner][q.card] - 1
            c.card = q.card
            c:Reset()
            c:SetFace(q.card)
            c.target, c.landAt = q.card, now
        else
            c.card = q.card
            local gap = q.kind == "dealer" and T.dealerGap or T.hitGap
            if q.kind == "dealer" then anim.cursor = anim.cursor + 0.2 end
            -- the dealer nods as a player's card goes out, talks on its own draws
            local at = math.max(0, anim.cursor - now)
            C_Timer.After(at, function() UI.DealerGesture(q.kind == "dealer" and "talk" or "nod", 1.2) end)
            DealCard(c, face(q.card), q.x, q.y, anim.cursor, true)
            anim.cursor = anim.cursor + gap
        end
    end
end

-- Chips: bets thrown in, then paid or taken once the round is over.
local function ThrowChips(sp, slot, at)
    local x, y = sp.px, sp.y
    local bx, by = sp.sx - 14, sp.sy
    local delay = math.max(0, at - GetTime())
    local t = Fly(UI.felt, "chip", x, y, bx + 14, by, {
        windup = T.betWindup, dur = T.betFly, arc = 24, delay = delay, land = "chip_throw",
    })
    UI.betHold[slot] = GetTime() + delay + t - 0.1
    C_Timer.After(delay + t, UI.Refresh)
end

-- The dealer reacts to how the round went for the house.
local function DealerReaction(v)
    UI.DealerFace(nil)
    local total = Cards.Total(v.dealer)
    if Cards.IsBlackjack(v.dealer) then return UI.Say("Blackjack for the house.", 2.6, "cheer") end
    if total > 21 then return UI.Say("Dealer busts!", 2.6, "bow") end
    local net = 0
    for _, p in ipairs(v.players) do net = net + (p.net or 0) end
    UI.Say("Dealer has " .. total .. ".", 2.4, net < 0 and "laugh" or net > 0 and "applaud" or "talk")
end

local function SettleChips(v, pos)
    local now = GetTime()
    DealerReaction(v)
    local me = UI.session.me
    local k = 0
    for _, p in ipairs(v.players) do
        local sp = pos[p.name]
        if sp then
            local bx, by = sp.sx - 14, sp.sy
            local wonAny, lostAll = false, true
            for _, h in ipairs(p.hands) do
                if h.result == "W" or h.result == "B" then wonAny = true end
                if h.result ~= "L" and h.result ~= "X" then lostAll = false end
            end
            local d = k * 0.25
            if lostAll then
                Fly(UI.felt, "chip", bx + 14, by, TRAY_XY[1], TRAY_XY[2], { dur = T.chipFly, arc = 20, delay = d,
                    launch = k == 0 and "chip_sweep" or nil })
            else
                local start = d
                if wonAny then
                    -- the house pays out onto the bet, then it all comes home
                    Fly(UI.felt, "chip", TRAY_XY[1], TRAY_XY[2], bx + 14, by, { dur = T.chipFly, arc = 30, delay = d,
                        launch = p.name == me and "pot_win" or "chip_throw" })
                    start = d + T.chipFly + 0.3
                end
                for j = 0, 2 do
                    Fly(UI.felt, "chip", bx + 14, by, sp.px, sp.y, { dur = T.chipFly, arc = 26, delay = start + j * 0.07 })
                end
            end
            k = k + 1
        end
    end
    anim.betsGone = now + k * 0.25 + 2 * T.chipFly + 0.3

    -- Your result, in the banner.
    local mine = UI.session:MyPlayer()
    if mine then
        local dealerTotal = Cards.Total(v.dealer)
        local title, sub
        local codes = {}
        for _, h in ipairs(mine.hands) do codes[h.result or "?"] = true end
        if codes.B then title = "Blackjack!"
        elseif (mine.net or 0) > 0 then title = "You win!"
        elseif (mine.net or 0) == 0 then title = "Push"
        elseif codes.X and #mine.hands == 1 then title = "Bust"
        else title = "Dealer wins" end
        local dealerText = Cards.IsBlackjack(v.dealer) and "Dealer has blackjack"
            or (dealerTotal > 21 and ("Dealer busts with " .. dealerTotal) or ("Dealer has " .. dealerTotal))
        local net = mine.net or 0
        sub = dealerText .. "  ·  " .. (net > 0 and ("+" .. Comma(net)) or net < 0 and ("-" .. Comma(-net)) or "your bet back")
        UI.ShowBanner(title, sub, 0)
        if codes.B then Sound("allin") end
    end
end

local function Animate(v, pos)
    local now = GetTime()
    if v.round ~= anim.round then NewRound(v) end

    -- Bets going down (and doubles and splits adding to them).
    for _, seat in ipairs(v.seats) do
        local sp = pos[seat.name]
        local amount = seat.bet or 0
        for _, p in ipairs(v.players) do
            if p.name == seat.name then
                amount = 0
                for _, h in ipairs(p.hands) do amount = amount + h.bet end
            end
        end
        local prev = anim.bets[seat.name] or 0
        if sp and amount > prev and v.phase ~= E.DONE then ThrowChips(sp, sp.slot, now) end
        anim.bets[seat.name] = amount
    end

    AnimateCards(v, pos)

    -- The dealer looks at whoever is playing, and asks about insurance.
    local turn = v.phase == E.PLAY and v.toAct and (v.toAct .. ":" .. (v.handIdx or 1)) or nil
    if turn ~= anim.turn then
        anim.turn = turn
        local sp = v.toAct and pos[v.toAct]
        local x = sp and sp.hx
        C_Timer.After(math.max(0, anim.cursor - now), function()
            if anim.turn == turn then UI.DealerFace(turn and x or nil) end
        end)
    end
    if v.phase == E.INSURANCE and anim.insAsked ~= v.round then
        anim.insAsked = v.round
        C_Timer.After(math.max(0, anim.cursor - now), function() UI.Say("Insurance, anyone?", 2.6, "talk") end)
    end

    -- Round over: once the last card has turned, chips move and the
    -- result tags go up.
    if v.phase == E.DONE and not anim.resultsAt then
        anim.resultsAt = math.max(now, anim.cursor) + T.resultWait
        UI.resultsAt = anim.resultsAt
        local round = anim.round
        C_Timer.After(anim.resultsAt - now, function()
            if anim.round ~= round or anim.paid then return end
            anim.paid = true
            local sess = UI.session
            if sess.view and sess.view.round == round then SettleChips(sess.view, UI.pos or pos) end
            UI.Refresh()
        end)
    end
end

-- Totals from the cards that have landed and turned over.
local function LandedCards(prefix, n)
    local out, now = {}, GetTime()
    for ci = 1, n do
        local c = cardPool[prefix .. ci]
        if c and c.card and c.card ~= "??" and c.landAt and c.landAt <= now then out[#out + 1] = c.card end
    end
    return out
end

function UI.RefreshTable()
    local sess = UI.session
    local v = sess.view
    UI.frame.title:SetText(sess.host and (sess.host .. "'s table") or "Blackjack")
    if not v then
        -- away from a table: back to your own style
        local own = UI.db.theme or "tavern"
        if UI.themeId ~= own then UI.ApplyTheme(own, true) end
        for _, seat in ipairs(UI.seats) do seat:Hide() end
        for _, b in ipairs(UI.bets) do b:Hide() end
        ReleaseCards()
        anim = { round = -1 }
        UI.phase:SetText("Joining...")
        UI.verify:SetText("")
        UI.dealerLabel:SetText("")
        UI.rulesText:SetText("")
        for _, l in pairs(labelPool) do l:SetText("") end
        UI.activeGlow:Hide()
        UI.UpdatePills()
        for _, list in ipairs({ UI.betWidgets, UI.playWidgets, UI.insureWidgets }) do
            for _, w in ipairs(list) do w:Hide() end
        end
        UI.rebuyBtn:Hide()
        UI.dealBtn:Hide()
        UI.pauseBtn:Hide()
        UI.waitText:SetText("")
        return
    end

    if v.theme and v.theme ~= UI.themeId then UI.ApplyTheme(v.theme, true) end
    local now = GetTime()
    local pos = Layout(v)
    UI.pos = pos
    Animate(v, pos)
    local done = v.phase == E.DONE
    local showResults = done and anim.resultsAt and now >= anim.resultsAt

    -- While bets are open the house rules sit under the phase line; once
    -- the cards are out that spot shows whether the shoe checked out.
    local betting = v.phase == E.BETTING
    UI.rulesText:SetText(betting and ("Dealer " .. (v.h17 and "hits" or "stands on") .. " soft 17") or "")

    -- Dealer
    local dealerShown = LandedCards("D:", #v.dealer)
    if #dealerShown > 0 then
        local dealerDone = done and showResults
        local text = "Dealer: " .. Cards.Describe(dealerShown)
        if dealerDone and Cards.Total(dealerShown) > 21 then text = "Dealer busts!" end
        UI.dealerLabel:SetText(text)
    else
        UI.dealerLabel:SetText("")
    end
    -- the dealer's total sits just left of the dealer's cards (the shoe is on the right)
    UI.dealerLabel:ClearAllPoints()
    UI.dealerLabel:SetPoint("RIGHT", UI.felt, "CENTER", DEALER_XY[1] - (math.max(1, #v.dealer) - 1) * 13 - CW / 2 - 22, DEALER_XY[2])

    -- Phase line
    local phase = E.PHASE_NAMES[v.phase] or ""
    if v.phase == E.BETTING then
        local n = 0
        for _, s in ipairs(v.seats) do if (s.bet or 0) > 0 then n = n + 1 end end
        phase = v.paused and "Paused by the host" or (n == 0 and "Place your bets" or "Bets are open")
    elseif v.phase == E.PLAY and v.toAct then
        phase = v.toAct == sess.me and "Your turn" or (v.toAct .. "'s turn")
    elseif done then
        phase = "Round #" .. v.round .. " over" .. (v.paused and "  ·  paused" or "")
    end
    UI.phaseBase = phase
    UI.phase:SetText(phase)
    local rd = sess.round
    if rd and rd.no == v.round and rd.verified ~= nil then
        UI.verify:SetText(rd.verified and "Shoe verified" or "|cffff4040Shoe check failed!|r")
    else
        UI.verify:SetText(v.phase > E.BETTING and "|cffd8d8d8Shoe sealed|r"
            or ("|cffffe699Bets " .. Comma(v.minBet) .. " to " .. Comma(v.maxBet) .. "|r"))
    end

    -- Hands: totals over each hand, and a glow behind the one being played.
    local li = 0
    UI.activeGlow:Hide()
    for _, p in ipairs(v.players) do
        local sp = pos[p.name]
        if sp then
            local nh = #p.hands
            for hi, hand in ipairs(p.hands) do
                local hx, hy, s = HandXY(sp, hi, nh)
                local cards = LandedCards(p.name .. ":" .. hi .. ":", #hand.cards)
                li = li + 1
                local l = HandLabel(li)
                l:ClearAllPoints()
                local top = hy + CH * s / 2 + (#hand.cards - 1) * FAN_Y * s + 10
                l:SetPoint("CENTER", UI.felt, "CENTER", hx, top)
                local text = ""
                if #cards > 0 then
                    text = Cards.Describe(cards, hand.split)
                    if hand.doubled then text = text .. " x2" end
                    if hand.surrendered then text = "Surrendered" end
                    if showResults and hand.result then
                        local tg = RESULT_TAGS[hand.result]
                        text = (hand.result == "W" or hand.result == "B") and ("|cff60e060" .. text .. "|r")
                            or (hand.result == "P" and text or ("|cffb0b0b0" .. text .. "|r"))
                        if tg and nh > 1 then text = text .. "  " .. tg[1] end
                    end
                end
                l:SetText(text)
                if v.phase == E.PLAY and v.toAct == p.name and v.handIdx == hi then
                    UI.activeGlow:ClearAllPoints()
                    UI.activeGlow:SetPoint("CENTER", UI.felt, "CENTER", hx, hy + 6)
                    UI.activeGlow:SetSize(130 * s, 150 * s)
                    UI.activeGlow:Show()
                end
            end
        end
    end
    for i = li + 1, #labelPool do labelPool[i]:SetText("") end

    -- Seats
    local players = {}
    for _, p in ipairs(v.players) do players[p.name] = p end
    for _, seat in ipairs(UI.seats) do seat:Hide() end
    for _, b in ipairs(UI.bets) do b:Hide() end
    for _, s in ipairs(v.seats) do
        local sp = pos[s.name]
        local seat = UI.seats[sp.slot]
        seat:ClearAllPoints()
        seat:SetPoint("CENTER", UI.felt, "CENTER", sp.x, sp.y)
        seat:SetSide(sp.side)
        seat:Show()
        seat.name:SetText(s.name)
        seat.chips:SetText(Comma(s.chips))
        seat.portrait:Show()
        UI.SetPortrait(seat.portrait, s.name)
        local p = players[s.name]
        local toAct = v.phase == E.PLAY and v.toAct == s.name
        seat.glow:SetShown(toAct)
        seat.plate.hl:SetShown(toAct)
        seat.ring:SetVertexColor(toAct and 1 or 0.8, toAct and 0.82 or 0.8, toAct and 0 or 0.8)
        seat:SetAlpha(1)
        if showResults and p then
            local net = p.net or 0
            local best = "L"
            for _, h in ipairs(p.hands) do
                if h.result == "B" then best = "B" elseif h.result == "W" and best ~= "B" then best = "W"
                elseif h.result == "P" and best == "L" then best = "P" end
            end
            local tg = RESULT_TAGS[best]
            if #p.hands == 1 then tg = RESULT_TAGS[p.hands[1].result] or tg end
            local label = tg[1]
            if net > 0 then label = label .. " +" .. Comma(net) elseif net < 0 then label = label .. " -" .. Comma(-net) end
            seat:SetTag(label, tg[2], tg[3], tg[4], tg[5])
            if net > 0 then seat.ring:SetVertexColor(0.5, 1, 0.5) end
        elseif toAct then
            seat:SetTag("...", 1, 0.82, 0, true)       -- countdown filled by UpdateTimer
        elseif p and v.phase == E.INSURANCE then
            if p.insurance == nil then seat:SetTag("INSURANCE?", 0.9, 0.5, 0.12)
            elseif p.insurance > 0 then seat:SetTag("INSURED", 0.24, 0.66, 0.27)
            else seat:SetTag("NO INSURANCE", 0.36, 0.36, 0.4) end
        elseif p and p.hands[1] and p.hands[1].bj and #p.hands == 1 then
            seat:SetTag("BLACKJACK!", 0.92, 0.72, 0.15, true)
        elseif p and #p.hands == 1 and p.hands[1].bust then
            seat:SetTag("BUST", 0.62, 0.16, 0.14)
        elseif p and v.phase == E.PLAY then
            local allDone = true
            for _, h in ipairs(p.hands) do if not h.done then allDone = false end end
            if allDone then seat:SetTag("STANDS", 0.2, 0.55, 0.5) else seat:SetTag("WAITING", 0.3, 0.3, 0.32) end
        elseif v.phase == E.BETTING and (s.bet or 0) > 0 then
            seat:SetTag("BET IN", 0.24, 0.66, 0.27)
        elseif s.away then
            seat:SetTag("SITTING OUT", 0.3, 0.3, 0.32)
        elseif (s.chips + (s.bet or 0)) < v.minBet then
            seat:SetTag("OUT OF CHIPS", 0.3, 0.3, 0.32)
        elseif v.phase == E.BETTING then
            seat:SetTag(v.paused and "WAITING" or "BETTING...", 0.36, 0.36, 0.4)
        elseif not p then
            seat:SetTag("NEXT ROUND", 0.3, 0.3, 0.32)
            seat:SetAlpha(0.75)
        else
            seat:SetTag(nil)
        end

        -- Bet in front of the seat (until the chips are paid out or taken).
        local amount = s.bet or 0
        if p then
            amount = 0
            for _, h in ipairs(p.hands) do amount = amount + h.bet end
        end
        local gone = showResults and anim.betsGone
        if amount > 0 and now >= (UI.betHold[sp.slot] or 0) and not gone then
            local b = UI.bets[sp.slot]
            b:ClearAllPoints()
            b:SetPoint("CENTER", UI.felt, "CENTER", sp.sx, sp.sy)
            b.text:SetText(Comma(amount))
            b:Show()
        end
    end

    -- Open seats: faint, so you can see where friends will sit.
    for slot in pairs(pos._open) do
        local seat, sl = UI.seats[slot], SLOTS[slot]
        seat:ClearAllPoints()
        seat:SetPoint("CENTER", UI.felt, "CENTER", sl.x, sl.y)
        seat:SetSide(sl.side)
        seat.portrait:Hide()
        seat.glow:Hide()
        seat.plate.hl:Hide()
        seat.ring:SetVertexColor(0.7, 0.7, 0.7)
        seat.name:SetText("|cffd8d8d8Open seat|r")
        seat.chips:SetText("")
        seat:SetTag(nil)
        seat:SetAlpha(0.55)
        seat:Show()
    end

    -- Betting spots. Side-bet spots only show where they matter: at your
    -- own seat while bets are open, and wherever a side bet is down.
    local mySlot = pos[sess.me] and pos[sess.me].slot
    local dealtAt = anim.sidesAt or math.huge
    for slot = 1, 6 do
        local ring, side, sl = UI.spots[slot], UI.sideSpots[slot], SLOTS[slot]
        local seatInfo = pos._used[slot]
        if seatInfo or pos._open[slot] then
            ring:ClearAllPoints()
            ring:SetPoint("CENTER", UI.felt, "CENTER", sl.sx, sl.sy)
            ring:SetAlpha(seatInfo and 0.95 or 0.4)
            ring:Show()
        else
            ring:Hide()
        end
        local player = seatInfo and players[seatInfo.name]
        for _, kind in ipairs({ "pp", "t3" }) do
            local b = side[kind]
            local amt, pay = seatInfo and seatInfo[kind] or 0, nil
            if player then amt, pay = player[kind] or 0, player[kind .. "Pay"] end
            local mine = slot == mySlot and v.phase == E.BETTING and not v.paused
            if v.sideBets and seatInfo and (mine or amt > 0) then
                local bx, by = SideXY(sl, kind)
                b:ClearAllPoints()
                b:SetPoint("CENTER", UI.felt, "CENTER", bx, by)
                b.mine = mine
                -- the side bet's chip while it is live, then what it paid
                local landed = now >= dealtAt
                local over = showResults and anim.betsGone
                b.chip:SetShown(amt > 0 and not (landed and pay == 0) and not over)
                if amt > 0 and landed and pay and pay > 0 and not over then
                    b.text:SetText("|cff60e060+" .. Comma(pay) .. "|r")
                else
                    b.text:SetText("")
                end
                b:SetAlpha((amt > 0 and landed and pay == 0) and 0.35 or 1)
                b.glow:SetShown(mine and sess.sides[kind] or false)
                b:Show()
            else
                b:Hide()
            end
        end
    end
    UI.UpdatePending()
    UI.UpdatePills()
    UI.RefreshControls(v)
    if UI.db.historyOpen then UI.RefreshStats() end
end

-- The console: what you can do right now.
function UI.RefreshControls(v)
    local sess = UI.session
    local seat = sess:MySeat()
    local mine = sess:MyPlayer()
    local o = sess:MyOptions()
    local insCost, canIns = sess:MyInsurance()
    local betting = v.phase == E.BETTING and seat and not v.paused
        and (seat.chips + (seat.bet or 0) + (seat.pp or 0) + (seat.t3 or 0)) >= v.minBet
    for _, w in ipairs(UI.betWidgets) do w:SetShown(betting and true or false) end
    for _, w in ipairs(UI.playWidgets) do w:SetShown(o ~= nil) end
    for _, w in ipairs(UI.insureWidgets) do w:SetShown(insCost ~= nil) end
    UI.waitText:SetText("")

    if betting then
        -- chip buttons: the minimum bet and bigger steps, up to the maximum
        local steps = { 1, 5, 25, 100 }
        for i, b in ipairs(UI.chipBtns) do
            b.amount = math.min(v.maxBet, v.minBet * steps[i])
            b:SetLabel(Comma(b.amount))
        end
        local key = v.round
        if UI.betRound ~= key then
            -- (Rebet automatically is handled in Blackjack.lua, so it works
            -- with the window closed too.)
            UI.betRound = key
            UI.betBox:SetText(tostring(UI.ClampBet(sess.lastBet or v.minBet)))
            if (seat.bet or 0) == 0 and not (UI.db.autoRebet and sess.lastBet) then Sound("your_turn") end
        end
        UI.unbetBtn:SetShown((seat.bet or 0) > 0)
        UI.rebetBtn:SetShown((seat.bet or 0) == 0 and sess.lastBet ~= nil)
        UI.UpdateBetLabel()
    end
    if o then
        UI.doubleBtn:SetActive(o.double)
        UI.splitBtn:SetActive(o.split)
        UI.surrenderBtn:SetShown(o.surrender)
        UI.doubleBtn.tip = o.double and ("Double your bet to " .. Comma(o.bet * 2) .. " and take one card.") or nil
        local key = v.round .. ":" .. (v.handIdx or 0)
        if UI.lastPrompt ~= key then
            UI.lastPrompt = key
            Sound("your_turn")
        end
    end
    -- Strategy hint: glow behind the textbook move.
    UI.hintGlow:Hide()
    if o and UI.db.hints and v.dealer[1] and v.dealer[1] ~= "??" then
        local hand = mine and mine.hands[v.handIdx or 0]
        if hand then
            local move = Cards.Hint(hand.cards, v.dealer[1],
                { double = o.double, split = o.split, surrender = o.surrender }, v.h17)
            local btn = UI.actionBtns[move]
            if btn and btn:IsShown() then
                UI.hintGlow:ClearAllPoints()
                UI.hintGlow:SetPoint("CENTER", btn, "CENTER")
                UI.hintGlow:SetSize((btn:GetWidth() or 100) + 46, (btn:GetHeight() or 50) + 40)
                UI.hintGlow:Show()
            end
        end
    end
    if insCost then
        UI.insureBtn:SetLabel("INSURANCE " .. Comma(insCost))
        UI.insureBtn:SetActive(canIns and true or false)
        if UI.lastInsPrompt ~= v.round then UI.lastInsPrompt = v.round Sound("your_turn") end
    end
    if not betting and not o and not insCost then
        if v.phase == E.PLAY and v.toAct then
            UI.waitText:SetText(v.toAct .. " is playing...")
        elseif v.phase == E.INSURANCE then
            UI.waitText:SetText("Waiting for insurance decisions...")
        elseif v.phase == E.SEALING then
            UI.waitText:SetText("Shuffling the shoe...")
        elseif v.phase == E.BETTING and seat and v.paused then
            UI.waitText:SetText("The host paused the game.")
        elseif v.phase == E.PLAY and mine then
            UI.waitText:SetText("Your hand is done. Waiting for the others...")
        end
    end

    -- Host / player controls
    UI.leaveBtn:SetText(sess.isHost and "Close table" or "Leave")
    UI.pauseBtn:SetShown(sess.isHost)
    UI.dealBtn:SetShown(sess.isHost and v.phase == E.BETTING and not v.paused)
    if sess.isHost then
        UI.pauseBtn:SetText(sess.paused and "Resume" or "Pause")
        local any = false
        for _, s in ipairs(v.seats) do if (s.bet or 0) > 0 then any = true end end
        UI.dealBtn:SetActive(any)
    end
    UI.sitBox:SetShown(seat ~= nil)
    UI.autoBox:SetShown(seat ~= nil)
    UI.hintBox:SetShown(seat ~= nil)
    UI.hintBox:SetChecked(UI.db.hints and true or false)
    UI.autoBox:SetChecked(UI.db.autoRebet and true or false)
    if seat then UI.sitBox:SetChecked(seat.away and true or false) end
    -- Rebuy: only when you can't cover the minimum bet, the table allows
    -- it, and you have rebuys left. Not while you're in a round.
    local limit = v.rebuys or -1
    local left = seat and limit >= 0 and math.max(0, limit - (seat.rebuys or 0)) or nil
    local inRound = mine and v.phase > E.BETTING and v.phase < E.DONE
    local broke = seat and (seat.chips + (seat.bet or 0) + (seat.pp or 0) + (seat.t3 or 0)) < v.minBet
    local canShow = broke and limit ~= 0 and (left == nil or left > 0)
    UI.rebuyBtn:SetShown(canShow and true or false)
    if canShow then
        UI.rebuyBtn:SetActive(not inRound)
        if inRound then
            UI.rebuyBtn:SetText("Rebuy after this round")
        else
            UI.rebuyBtn:SetText(left and string.format("Rebuy (%d left)", left) or "Rebuy")
        end
    elseif broke and seat and not inRound then
        UI.waitText:SetText(limit == 0 and "You're out of chips. Rebuys are off at this table." or "You're out of chips and rebuys.")
    end
end

-- Sizes the dark plaques behind the table text, hiding empty ones.
function UI.UpdatePills()
    local group = {}
    for _, p in ipairs(UI.leftPills or {}) do group[p] = true end
    local gw = 0
    for p in pairs(group) do
        local t = p.fs:GetText()
        if t and t ~= "" then gw = math.max(gw, (p.fs.GetStringWidth and p.fs:GetStringWidth()) or 0) end
    end
    for _, p in ipairs(UI.pills or {}) do
        local t = p.fs:GetText()
        local w = (p.fs.GetStringWidth and p.fs:GetStringWidth()) or 0
        if t and t ~= "" and w > 0 then
            p:SetSize((group[p] and gw or w) + 22, 20)
            p:Show()
        else
            p:Hide()
        end
    end
end

function UI.UpdateTimer()
    if UI.hintGlow and UI.hintGlow:IsShown() then
        UI.hintGlow:SetAlpha(0.55 + 0.45 * math.sin(GetTime() * 4))
    end
    local sess = UI.session
    local v = sess and sess.view
    if UI.seats then for _, seat in ipairs(UI.seats) do seat.timer:Hide() end end
    if not v or not UI.pos then return end
    local rd = sess.round
    -- Between rounds: count down to the next bets.
    if v.phase == E.DONE and rd and rd.done and rd.doneAt and rd.no == v.round and not v.paused then
        local left = math.ceil(rd.nextIn - (GetTime() - rd.doneAt))
        if UI.waitText and not UI.rebuyBtn:IsShown() then
            UI.waitText:SetText(left > 0 and ("Next round in " .. left .. "s") or "")
        end
        return
    end
    if not v.timeLeft then
        if UI.phaseBase then UI.phase:SetText(UI.phaseBase) end
        return
    end
    local leftF = math.max(0, v.timeLeft - (GetTime() - v.receivedAt))
    local left = math.floor(leftF + 0.5)
    if v.phase == E.BETTING or v.phase == E.INSURANCE then
        UI.phase:SetText((UI.phaseBase or "") .. "  ·  " .. left .. "s")
        UI.UpdatePills()
        return
    end
    if v.phase ~= E.PLAY or not v.toAct then return end
    local sp = UI.pos[v.toAct]
    if not sp then return end
    local key = v.round .. ":" .. v.toAct .. ":" .. (v.handIdx or "") .. ":" .. (v.event or "")
    if UI.timerKey ~= key then UI.timerKey, UI.timerTotal = key, math.max(1, v.timeLeft) end
    local seat = UI.seats[sp.slot]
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

-- The log as shown: the same line twice in a row becomes one line with a
-- count, and new rounds and deals stand out.
function UI.TidyLog(log)
    local out, last, count = {}, nil, 0
    local function flush()
        if not last then return end
        local line = last
        if line:find("^Place your bets") then line = "|cffffd27f" .. line .. "|r"
        elseif line:find("^Round #%d+ dealt") then line = "|cff9fc8ff" .. line .. "|r" end
        out[#out + 1] = count > 1 and (line .. " |cff909090(x" .. count .. ")|r") or line
    end
    for _, line in ipairs(log) do
        if line == last then count = count + 1 else flush() last, count = line, 1 end
    end
    flush()
    return out
end

function UI.Refresh()
    if not UI.frame or not UI.frame:IsShown() then return end
    local sess = UI.session
    local atTable = sess.host ~= nil
    -- taller at a table, to make room for the dealer behind the rail
    local h = atTable and WINDOW_H or 640
    if UI.windowH ~= h then UI.windowH = h UI.frame:SetHeight(h) end
    UI.lobby:SetShown(not atTable)
    UI.tablePanel:SetShown(atTable)
    if atTable then UI.RefreshTable() else
        UI.frame.title:SetText("Blackjack")
        UI.RefreshLobby()
    end
    local log = sess.log
    if UI.lastLogged ~= log[#log] or UI.loggedCount ~= #log then
        UI.logFrame:Clear()
        for _, line in ipairs(UI.TidyLog(log)) do UI.logFrame:AddMessage(line) end
        UI.lastLogged, UI.loggedCount = log[#log], #log
    end
    UI.UpdateTimer()
end

---------------------------------------------------------------------------
-- Tonight: your results and the chip standings, at the top of the side
-- panel above the round history.
---------------------------------------------------------------------------

function UI.CreateStats(p)
    local st = {}
    st.title = LobbyText(p, 16, 1, 0.82, 0.35, HEADING_FONT)
    st.title:SetPoint("TOPLEFT", 16, -42)
    st.title:SetText("Tonight")
    st.you = LobbyText(p, 13, 1, 1, 1)
    st.you:SetPoint("TOPLEFT", 16, -64)
    st.detail = LobbyText(p, 11, 0.85, 0.82, 0.72)
    st.detail:SetPoint("TOPLEFT", 16, -82)
    st.detail:SetWidth(218)
    st.detail:SetJustifyH("LEFT")
    st.board = {}
    for i = 1, 6 do
        local name = LobbyText(p, 11, 0.95, 0.93, 0.88)
        name:SetPoint("TOPLEFT", 16, -110 - (i - 1) * 14)
        name:SetWidth(130)
        name:SetJustifyH("LEFT")
        if name.SetWordWrap then name:SetWordWrap(false) end
        local net = LobbyText(p, 11, 1, 1, 1)
        net:SetPoint("TOPRIGHT", p, "TOPRIGHT", -16, -110 - (i - 1) * 14)
        net:SetJustifyH("RIGHT")
        st.board[i] = { name = name, net = net }
    end
    UI.statsUI = st
end

function UI.RefreshStats()
    local st = UI.statsUI
    if not st then return end
    local sess = UI.session
    local s = sess.stats or ns.Session.NewStats()
    if s.rounds == 0 then
        st.you:SetText("You: no rounds yet")
        st.detail:SetText("")
    else
        st.you:SetText("You: " .. UI.NetText(s.net) .. "  |cffa0a0a0in " .. s.rounds .. (s.rounds == 1 and " round|r" or " rounds|r"))
        st.detail:SetText(("Won %d  ·  lost %d  ·  push %d\nBlackjacks %d  ·  best %s"):format(
            s.W, s.L, s.P, s.bj, s.best > 0 and ("+" .. Comma(s.best)) or "-"))
    end
    local board = sess:Leaderboard()
    for i, row in ipairs(st.board) do
        local e = board[i]
        if e then
            local me = e.name == sess.me
            row.name:SetText(i .. ". " .. (me and "|cffffd27f" or "") .. e.name .. (me and "|r" or ""))
            row.net:SetText(UI.NetText(e.net))
        else
            row.name:SetText("")
            row.net:SetText("")
        end
    end
end
