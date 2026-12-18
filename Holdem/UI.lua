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
-- log = { left, bottom, height } of the event log inside that theme's bar.
UI.THEMES = {
    { id = "tavern",   name = "Tavern",            log = { 20, 16, 108 } },
    { id = "horde",    name = "Orcish war table",  log = { 50, 22, 84 } },
    { id = "alliance", name = "Royal human table", log = { 54, 20, 86 } },
    { id = "nightelf", name = "Moonglade table",   log = { 64, 24, 80 } },
    { id = "dwarf",    name = "Forge-hall table",  log = { 58, 22, 84 } },
    { id = "troll",    name = "Jungle voodoo table", log = { 70, 18, 64 } },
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

-- Big tinted action button drawn from Media\button.tga.
local allButtons = {}
local function ActionButton(parent, text, w, h, r, g, b, onClick, colorKey)
    local btn = CreateFrame("Button", nil, parent)
    btn.tint, btn.colorKey = { r, g, b }, colorKey or "gray"
    allButtons[#allButtons + 1] = btn
    btn:SetSize(w, h)
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(MEDIA .. "button.tga")
    bg:SetVertexColor(r, g, b)
    btn.bg = bg
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    btn.hl = hl
    hl:SetAllPoints()
    hl:SetTexture(MEDIA .. "button.tga")
    hl:SetBlendMode("ADD")
    hl:SetVertexColor(0.25, 0.25, 0.25)
    btn.label = Text(btn, h >= 36 and 15 or 11, "OUTLINE")
    btn.label:SetPoint("CENTER", 0, 1)
    btn.label:SetText(text)
    btn:SetScript("OnMouseDown", function() btn.label:SetPoint("CENTER", 1, 0) end)
    btn:SetScript("OnMouseUp", function() btn.label:SetPoint("CENTER", 0, 1) end)
    btn:SetScript("OnClick", onClick)
    function btn:SetLabel(t) self.label:SetText(t) end
    -- theme nil = the plain tinted button; otherwise that theme's painted plate.
    function btn:SetTheme(theme)
        local tex = theme and (MEDIA .. "themes\\" .. theme .. "\\btn_" .. self.colorKey .. ".tga") or (MEDIA .. "button.tga")
        self.bg:SetTexture(tex)
        self.hl:SetTexture(tex)
        if theme then self.bg:SetVertexColor(1, 1, 1) else self.bg:SetVertexColor(self.tint[1], self.tint[2], self.tint[3]) end
    end
    return btn
end

local function CircleMask(parent, tex)
    if not parent.CreateMaskTexture then return end
    local ok = pcall(function()
        local m = parent:CreateMaskTexture()
        m:SetTexture(MEDIA .. "circlemask.tga", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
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
local function easeOut(p) return 1 - (1 - p) * (1 - p) end
animator:SetScript("OnUpdate", function(self, elapsed)
    for i = #tweens, 1, -1 do
        local tw = tweens[i]
        if tw.delay > 0 then
            tw.delay = tw.delay - elapsed
            if tw.delay <= 0 and tw.start then tw.start() end
        else
            tw.t = tw.t + elapsed
            local p = math.min(1, tw.t / tw.dur)
            tw.fn(easeOut(p))
            if p >= 1 then
                table.remove(tweens, i)
                if tw.done then tw.done() end
            end
        end
    end
    if #tweens == 0 then self:Hide() end
end)

local function Tween(dur, fn, done, delay, start)
    local tw = { dur = dur, fn = fn, done = done, t = 0, delay = delay or 0, start = start }
    if tw.delay <= 0 and start then start() end
    tweens[#tweens + 1] = tw
    animator:Show()
end
UI.Tween = Tween

---------------------------------------------------------------------------
-- Cards
---------------------------------------------------------------------------

-- Card art lives in Media: cards.tga is a 13 x 4 atlas of 156x220 cells
-- (ranks across, suits s h d c down); the backs are faction themed.
local function BackTexture()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return MEDIA .. (faction == "Horde" and "cardback_horde.tga" or "cardback_alliance.tga")
end

local function CardCoords(card)
    local r = Cards.RANKS:find(card:sub(1, 1), 1, true) - 1
    local s = Cards.SUITS:find(card:sub(2, 2), 1, true) - 1
    return r * 156 / 2048, (r + 1) * 156 / 2048, s * 220 / 1024, (s + 1) * 220 / 1024
end
UI.CardCoords, UI.BackTexture = CardCoords, BackTexture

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
            self.tex:SetTexture(MEDIA .. "cards.tga")
            self.tex:SetTexCoord(CardCoords(card))
        end
    end

    -- Shows a card, flipping it over if it changes. delay in seconds.
    function c:FlipTo(card, delay)
        if self.target == card then return end
        self.target = card
        if not card then self:SetFace(nil) return end
        if not self.shown and card ~= "back" then self:SetFace("back") end
        if self.shown == nil or (self.shown == "back" and card == "back") then
            self:SetFace(card)
            return
        end
        local w, gen = self.w, self.gen
        Tween(0.12, function(p)
            if self.gen == gen then self:SetWidth(math.max(0.5, w * (1 - p))) end
        end, function()
            if self.gen ~= gen then return end
            self:SetFace(self.target)
            Tween(0.14, function(p)
                if self.gen == gen then self:SetWidth(math.max(0.5, w * p)) end
            end)
        end, delay)
    end

    c.gen = 0
    function c:Reset()
        self.gen = self.gen + 1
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

local spritePool = {}
local function Fly(parent, kind, x1, y1, x2, y2, dur, delay, done)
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
            sp:SetSize(26, 26)
            sp.tex:SetTexture(MEDIA .. "chips.tga")
        else
            sp:SetSize(30, 42)
            sp.tex:SetTexture(BackTexture())
            sp.tex:SetTexCoord(0, 234 / 256, 0, 330 / 512)
        end
        spritePool[#spritePool + 1] = sp
    end
    sp.busy = true
    sp:Hide()
    local function place(p)
        sp:ClearAllPoints()
        sp:SetPoint("CENTER", parent, "CENTER", x1 + (x2 - x1) * p, y1 + (y2 - y1) * p)
    end
    place(0)
    Tween(dur, place, function()
        sp:Hide()
        sp.busy = false
        if done then done() end
    end, delay, function() sp:Show() end)
    if not delay or delay <= 0 then sp:Show() end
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
    wood:SetTexture(MEDIA .. "stone.tga")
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

    local titleBg = CreateFrame("Frame", nil, f, BACKDROP)
    titleBg:SetSize(240, 28)
    titleBg:SetPoint("TOP", 0, -6)
    SetBackdrop(titleBg, { 0.05, 0.05, 0.07, 0.85 })
    f.title = Text(titleBg, 14, "", 1, 0.82, 0)
    f.title:SetPoint("CENTER")
    f.title:SetText("Hold'em")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    UI.CreateLobby(f)
    UI.CreateTable(f)

    -- Event log, bottom left of the console.
    local log = CreateFrame("ScrollingMessageFrame", nil, f)
    UI.logFrame = log
    log:SetPoint("BOTTOMLEFT", 20, 16)
    log:SetSize(270, 108)
    log:SetFontObject(GameFontHighlightSmall)
    log:SetJustifyH("LEFT")
    log:SetFading(false)
    log:SetMaxLines(60)
    log:EnableMouseWheel(true)
    log:SetScript("OnMouseWheel", function(self, d) if d > 0 then self:ScrollUp() else self:ScrollDown() end end)
    UI.loggedCount = 0

    -- Change table: cycles through the themes (your own choice, saved).
    local themeBtn = Button(f, "Change table", 110, function()
        local cur = 1
        for i, t in ipairs(UI.THEMES) do if t.id == db.theme then cur = i end end
        local nxt = UI.THEMES[(cur % #UI.THEMES) + 1]
        UI.ApplyTheme(nxt.id)
        print("|cff33cc66Hold'em:|r table: " .. nxt.name)
    end)
    themeBtn:SetPoint("TOPLEFT", 14, -10)
    UI.themeBtn = themeBtn
    UI.ApplyTheme(db.theme or "tavern")

    f:SetScript("OnUpdate", function(_, elapsed)
        UI.tick = (UI.tick or 0) + elapsed
        if UI.tick > 0.25 then UI.tick = 0 UI.UpdateTimer() end
    end)
    f:SetScript("OnShow", function()
        if not session.host then session:FindTables() end
        UI.Refresh()
    end)
end

function UI.ApplyTheme(id)
    local theme
    for _, t in ipairs(UI.THEMES) do if t.id == id then theme = t end end
    theme = theme or UI.THEMES[1]
    UI.db.theme = theme.id
    local art = theme.id ~= "tavern" and theme.id or nil
    if UI.tableTex then
        UI.tableTex:SetTexture(art and (MEDIA .. "themes\\" .. art .. "\\table.tga") or (MEDIA .. "table.tga"))
    end
    if art then
        UI.consoleArt:SetTexture(MEDIA .. "themes\\" .. art .. "\\console.tga")
        UI.consoleArt:Show()
    else
        UI.consoleArt:Hide()
    end
    for _, b in ipairs(allButtons) do b:SetTheme(art) end
    if UI.logFrame then
        UI.logFrame:ClearAllPoints()
        UI.logFrame:SetPoint("BOTTOMLEFT", UI.frame, "BOTTOMLEFT", theme.log[1], theme.log[2])
        UI.logFrame:SetHeight(theme.log[3])
    end
end

function UI.Toggle()
    if UI.frame:IsShown() then UI.frame:Hide() else UI.frame:Show() end
end

---------------------------------------------------------------------------
-- Lobby
---------------------------------------------------------------------------

function UI.CreateLobby(f)
    local l = CreateFrame("Frame", nil, f)
    UI.lobby = l
    local lbg = CreateFrame("Frame", nil, l, BACKDROP)
    lbg:SetPoint("TOPLEFT", -10, 10)
    lbg:SetPoint("BOTTOMRIGHT", 10, -10)
    lbg:SetFrameLevel(math.max(0, (l:GetFrameLevel() or 1) - 1))
    SetBackdrop(lbg, { 0.04, 0.04, 0.05, 0.88 })
    l:SetPoint("TOPLEFT", 20, -44)
    l:SetPoint("BOTTOMRIGHT", -20, 86)
    local db = UI.db

    local h1 = Label(l, "Host a table", "GameFontNormal")
    h1:SetPoint("TOPLEFT", 0, 0)
    local fields = {
        { key = "stack", label = "Starting chips" },
        { key = "sb", label = "Small blind" },
        { key = "bb", label = "Big blind" },
        { key = "maxSeats", label = "Seats (2-6)" },
        { key = "turnTime", label = "Turn timer (sec)" },
    }
    UI.hostFields = {}
    for i, fd in ipairs(fields) do
        local lab = Label(l, fd.label)
        lab:SetPoint("TOPLEFT", 10, -10 - i * 26)
        local e = EditBox(l, 70, true)
        e:SetPoint("TOPLEFT", 150, -6 - i * 26)
        e:SetText(tostring(db[fd.key]))
        UI.hostFields[fd.key] = e
    end
    local open = Button(l, "Open table", 120, function()
        local opts = {}
        for key, e in pairs(UI.hostFields) do opts[key] = tonumber(e:GetText()) or db[key] end
        opts.maxSeats = math.max(2, math.min(6, opts.maxSeats))
        opts.turnTime = math.max(10, math.min(300, opts.turnTime))
        opts.stack = math.max(1, opts.stack)
        opts.sb = math.max(1, opts.sb)
        opts.bb = math.max(opts.sb, opts.bb)
        for k, v in pairs(opts) do db[k] = v end
        if not ns.Net.GroupChannel() then
            UI.session:Log("|cffff8040Join a party or raid first: only group members can sit at your table.|r")
            UI.Refresh()
            return
        end
        UI.session:OpenTable(opts)
        UI.Refresh()
    end)
    open:SetPoint("TOPLEFT", 10, -10 - (#fields + 1) * 26)

    local h2 = Label(l, "Tables in your group", "GameFontNormal")
    h2:SetPoint("TOPLEFT", 330, 0)
    local refresh = Button(l, "Refresh", 80, function() UI.session:FindTables() end)
    refresh:SetPoint("TOPRIGHT", 0, 4)
    UI.tableRows = {}
    for i = 1, 6 do
        local row = CreateFrame("Frame", nil, l)
        row:SetSize(340, 26)
        row:SetPoint("TOPLEFT", 330, -6 - i * 30)
        row.text = Label(row, "", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 0, 0)
        row.text:SetWidth(260)
        row.text:SetJustifyH("LEFT")
        row.join = Button(row, "Join", 60, function()
            if row.host then UI.session:Join(row.host) end
        end)
        row.join:SetPoint("RIGHT", 0, 0)
        UI.tableRows[i] = row
    end
    UI.noTables = Label(l, "No tables found yet. Ask a friend in your group to open one, or open your own.", "GameFontDisableSmall")
    UI.noTables:SetPoint("TOPLEFT", 330, -40)
    UI.noTables:SetWidth(340)
    UI.noTables:SetJustifyH("LEFT")

    local note = Label(l, "Everyone needs the Hold'em addon and must be in your party or raid. Chips are pretend: no gold ever changes hands.", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 0, 0)
    note:SetWidth(660)
    note:SetJustifyH("LEFT")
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
            row.text:SetText(string.format("%s's table: %d/%d seated, blinds %s/%s, %s chips",
                t.host, t.count, t.maxSeats or 6, Comma(t.sb), Comma(t.bb), Comma(t.stack)))
            local pending = s.pendingHost == t.host
            row.join:SetText(pending and "..." or "Join")
            row.join:SetEnabled(not pending and t.count < (t.maxSeats or 6))
            row:Show()
        else
            row:Hide()
        end
    end
    UI.noTables:SetShown(#list == 0)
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

local function CreateSeat(parent, slot)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(150, 120)
    s.slot = slot

    s.glow = s:CreateTexture(nil, "BACKGROUND")
    s.glow:SetTexture(MEDIA .. "circlemask.tga")
    s.glow:SetSize(76, 76)
    s.glow:SetPoint("CENTER", 0, 24)
    s.glow:SetVertexColor(1, 0.8, 0.1, 0.55)
    s.glow:SetBlendMode("ADD")
    s.glow:Hide()

    s.portrait = s:CreateTexture(nil, "ARTWORK")
    s.portrait:SetSize(54, 54)
    s.portrait:SetPoint("CENTER", 0, 24)
    CircleMask(s, s.portrait)
    s.ring = s:CreateTexture(nil, "OVERLAY")
    s.ring:SetTexture(MEDIA .. "ring.tga")
    s.ring:SetSize(58, 58)
    s.ring:SetPoint("CENTER", s.portrait, "CENTER")

    s.plate = CreateFrame("Frame", nil, s)
    s.plate:SetSize(134, 34)
    s.plate:SetPoint("CENTER", 0, -20)
    local pt = s.plate:CreateTexture(nil, "BACKGROUND")
    pt:SetAllPoints()
    pt:SetTexture(MEDIA .. "plate.tga")
    s.plate.hl = s.plate:CreateTexture(nil, "OVERLAY")
    s.plate.hl:SetAllPoints()
    s.plate.hl:SetTexture(MEDIA .. "button.tga")
    s.plate.hl:SetBlendMode("ADD")
    s.plate.hl:SetVertexColor(0.35, 0.28, 0)
    s.plate.hl:Hide()
    s.name = Text(s.plate, 11, "", 1, 1, 1)
    s.name:SetPoint("CENTER", 0, 7)
    s.name:SetWidth(126)
    s.name:SetWordWrap(false)
    s.chips = Text(s.plate, 11, "", 1, 0.82, 0)
    s.chips:SetPoint("CENTER", 0, -7)

    s.tag = CreateFrame("Frame", nil, s)
    s.tag:SetSize(124, 15)
    s.tag:SetPoint("CENTER", 0, -45)
    s.tag.tex = s.tag:CreateTexture(nil, "ARTWORK")
    s.tag.tex:SetAllPoints()
    s.tag.tex:SetTexture(MEDIA .. "tag.tga")
    s.tag.text = Text(s.tag, 9, "", 1, 1, 1)
    s.tag.text:SetPoint("CENTER", 0, 0)
    function s:SetTag(text, r, g, b, dark)
        if not text then self.tag:Hide() return end
        self.tag:Show()
        self.tag.tex:SetVertexColor(r, g, b)
        self.tag.text:SetText(text)
        if dark then self.tag.text:SetTextColor(0.15, 0.1, 0) else self.tag.text:SetTextColor(1, 1, 1) end
    end

    -- Cards: small backs beside the portrait for others, big faces for you.
    local mine = slot == 1
    local cw, ch = (mine and 52 or 28), (mine and 73 or 39)
    s.cards = { CreateCard(s, cw, ch), CreateCard(s, cw, ch) }
    local side = (slot == 5 or slot == 6) and -1 or 1
    for i, c in ipairs(s.cards) do
        c:ClearAllPoints()
        local x = mine and (60 + (i - 1) * 40) or side * (44 + (i - 1.5) * 14)
        c:SetPoint("CENTER", s, "CENTER", x, mine and 22 or 26)
        c:SetFrameLevel(s:GetFrameLevel() + i + 2)
    end
    s.cardX = (mine and 80 or side * 44)
    s.cardY = (mine and 22 or 26)
    return s
end

function UI.CreateTable(f)
    local t = CreateFrame("Frame", nil, f)
    UI.tablePanel = t
    t:SetAllPoints()

    local felt = CreateFrame("Frame", nil, t)
    UI.felt = felt
    felt:SetSize(780, 390)
    felt:SetPoint("TOP", 0, -67)
    local tt = felt:CreateTexture(nil, "BACKGROUND")
    tt:SetAllPoints()
    tt:SetTexture(MEDIA .. "table.tga")
    UI.tableTex = tt

    UI.board = {}
    for i = 1, 5 do
        local c = CreateCard(felt, 56, 78)
        c:SetPoint("CENTER", felt, "CENTER", (i - 3) * 62, -8)
        UI.board[i] = c
    end
    UI.potChips = felt:CreateTexture(nil, "ARTWORK")
    UI.potChips:SetTexture(MEDIA .. "chips.tga")
    UI.potChips:SetSize(26, 26)
    UI.potChips:SetPoint("CENTER", felt, "CENTER", POT_XY[1], POT_XY[2])
    UI.pot = Text(felt, 15, "OUTLINE")
    UI.pot:SetPoint("CENTER", felt, "CENTER", 0, POT_XY[2])
    UI.street = Text(felt, 10, "", 0.85, 0.9, 1)
    UI.street:SetPoint("CENTER", felt, "CENTER", 62, 82)
    UI.verify = Text(felt, 10, "", 0.35, 1, 0.45)
    UI.verify:SetPoint("CENTER", felt, "CENTER", 0, -56)
    UI.handName = Text(felt, 12, "OUTLINE")
    UI.handName:SetPoint("LEFT", felt, "CENTER", -205, -190)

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
        b.chips:SetTexture(MEDIA .. "chips.tga")
        b.chips:SetSize(24, 24)
        b.chips:SetPoint("LEFT", 0, 0)
        b.text = Text(b, 12, "OUTLINE")
        b.text:SetPoint("LEFT", b.chips, "RIGHT", 3, 0)
        b:Hide()
        UI.bets[i] = b
    end
    UI.dealer = felt:CreateTexture(nil, "OVERLAY")
    UI.dealer:SetTexture(MEDIA .. "dealer.tga")
    UI.dealer:SetSize(24, 24)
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
    UI.raiseBox = EditBox(bar, 86, true)
    UI.raiseBox:SetPoint("TOPRIGHT", -16, -12)
    UI.raiseBox:SetScript("OnTextChanged", function() UI.UpdateRaiseLabel() end)
    local function preset(label, w, fn)
        return ActionButton(bar, label, w, 24, 0.32, 0.32, 0.36, function()
            local o = s():MyOptions()
            if o then UI.raiseBox:SetText(tostring(clampRaise(o, fn(o)))) end
        end)
    end
    local function potTo(o, frac)
        local toCall = o.currentBet - o.myBet
        return o.currentBet + (o.pot + toCall) * frac
    end
    UI.minBtn = preset("Min", 52, function(o) return o.minTo end)
    UI.halfBtn = preset("1/2 Pot", 70, function(o) return potTo(o, 0.5) end)
    UI.potBtn = preset("Pot", 52, function(o) return potTo(o, 1) end)
    UI.allinBtn = preset("All-in", 62, function(o) return o.maxTo end)
    UI.allinBtn:SetPoint("RIGHT", UI.raiseBox, "LEFT", -14, 0)
    UI.potBtn:SetPoint("RIGHT", UI.allinBtn, "LEFT", -6, 0)
    UI.halfBtn:SetPoint("RIGHT", UI.potBtn, "LEFT", -6, 0)
    UI.minBtn:SetPoint("RIGHT", UI.halfBtn, "LEFT", -6, 0)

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
        s():Act("raise", clampRaise(o, tonumber(UI.raiseBox:GetText()) or o.minTo))
    end, "orange")
    UI.raiseBtn:SetPoint("LEFT", UI.callBtn, "RIGHT", 10, 0)
    UI.actionWidgets = { UI.foldBtn, UI.callBtn, UI.raiseBtn, UI.raiseBox, UI.minBtn, UI.halfBtn, UI.potBtn, UI.allinBtn }
    UI.raiseWidgets = { UI.raiseBtn, UI.raiseBox, UI.minBtn, UI.halfBtn, UI.potBtn, UI.allinBtn }

    -- Table controls, small, beside the log.
    UI.dealBtn = Button(bar, "Deal", 80, function()
        local sess = s()
        local h = sess.engine and sess.engine.hand
        local running = h and h.street < Engine.DONE
        if sess.paused then sess:SetPaused(false)
        elseif running then sess:SetPaused(true)
        else sess:StartHand() end
        UI.Refresh()
    end)
    UI.dealBtn:SetPoint("TOPLEFT", bar, "TOPLEFT", 326, -10)
    UI.leaveBtn = Button(bar, "Leave", 80, function() s():Leave() UI.Refresh() end)
    UI.leaveBtn:SetPoint("TOPLEFT", UI.dealBtn, "BOTTOMLEFT", 0, -4)
    UI.rebuyBtn = Button(bar, "Rebuy", 80, function() s():Rebuy() end)
    UI.rebuyBtn:SetPoint("TOPLEFT", UI.dealBtn, "TOPRIGHT", 6, 0)
    UI.waitText = Text(bar, 13, "", 0.75, 0.75, 0.8)
    UI.waitText:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 470, 36)
end

function UI.UpdateRaiseLabel()
    local o = UI.session and UI.session:MyOptions()
    if not o then return end
    local amt = tonumber(UI.raiseBox:GetText()) or o.minTo
    amt = math.max(o.minTo, math.min(o.maxTo, amt))
    if amt >= o.maxTo then
        UI.raiseBtn:SetLabel("ALL-IN " .. Comma(amt))
    else
        UI.raiseBtn:SetLabel((o.isBet and "BET " or "RAISE TO ") .. Comma(amt))
    end
end

---------------------------------------------------------------------------
-- Animation bookkeeping: compare each new state with the last one
---------------------------------------------------------------------------

local anim = { handNo = -1, street = -1, bets = {}, board = "", paid = false }

local function SeatXY(slot, dx, dy)
    return SLOTS[slot][1] + (dx or 0), SLOTS[slot][2] + (dy or 0)
end

local function Animate(v, handInfo, slotOf)
    local felt = UI.felt
    local inHand = v.street and v.street >= 0
    local done = inHand and v.street >= Engine.DONE

    if inHand and v.handNo ~= anim.handNo then
        -- New hand: clear the table and deal cards out to each seat.
        anim.handNo, anim.street, anim.bets, anim.board, anim.paid = v.handNo, v.street, {}, "", false
        for _, c in ipairs(UI.board) do c:Reset() end
        for _, seat in ipairs(UI.seats) do for _, c in ipairs(seat.cards) do c:Reset() end end
        local n, k = #v.players, 0
        for round = 1, 2 do
            for _, p in ipairs(v.players) do
                local slot = slotOf[p.name]
                if slot then
                    k = k + 1
                    local seat = UI.seats[slot]
                    Fly(felt, "card", DECK_XY[1], DECK_XY[2], SLOTS[slot][1] + seat.cardX, SLOTS[slot][2] + seat.cardY, 0.22, k * 0.07)
                end
            end
        end
        UI.dealingUntil = GetTime() + k * 0.07 + 0.25
        C_Timer.After(k * 0.07 + 0.3, UI.Refresh)
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_BACKPACK_OPEN then PlaySound(SOUNDKIT.IG_BACKPACK_OPEN, "SFX") end
    end
    if not inHand or v.handNo ~= anim.handNo then return end

    -- Bets going in.
    local streetOver = v.street ~= anim.street or done
    for _, p in ipairs(v.players) do
        local slot = slotOf[p.name]
        local bet = done and 0 or p.bet
        local prev = anim.bets[p.name] or 0
        if slot and bet > prev and not streetOver then
            local x, y = SeatXY(slot, 0, 20)
            Fly(felt, "chip", x, y, BETS[slot][1] + 12, BETS[slot][2], 0.3)
        end
    end
    -- Street over: sweep every bet into the pot.
    if streetOver then
        local i = 0
        for name, amt in pairs(anim.bets) do
            local slot = slotOf[name]
            if slot and amt > 0 then
                i = i + 1
                Fly(felt, "chip", BETS[slot][1] + 12, BETS[slot][2], POT_XY[1], POT_XY[2], 0.35, i * 0.05)
            end
        end
        -- Blinds or calls made in the same update that ended the street.
        for _, p in ipairs(v.players) do
            local slot = slotOf[p.name]
            if slot and (anim.bets[p.name] or 0) == 0 and p.bet > 0 and done then
                Fly(felt, "chip", BETS[slot][1] + 12, BETS[slot][2], POT_XY[1], POT_XY[2], 0.35)
            end
        end
        anim.street = v.street
        anim.bets = {}
    end
    for _, p in ipairs(v.players) do anim.bets[p.name] = (done and 0) or p.bet end

    -- Pot to the winners, once the reveal arrives.
    if done and handInfo and handInfo.winners and not anim.paid then
        anim.paid = true
        for i, w in ipairs(handInfo.winners) do
            local slot = slotOf[w.name]
            if slot then
                for k = 0, 2 do
                    local x, y = SeatXY(slot, 0, 20)
                    Fly(felt, "chip", POT_XY[1], POT_XY[2], x, y, 0.45, 0.6 + i * 0.1 + k * 0.06)
                end
            end
        end
    end
end

function UI.RefreshTable()
    local sess = UI.session
    local v, h = sess.view, sess.hand
    UI.frame.title:SetText(sess.host and (sess.host .. "'s table") or "Hold'em")
    if not v then
        for _, seat in ipairs(UI.seats) do seat:Hide() end
        for _, b in ipairs(UI.bets) do b:Hide() end
        for _, c in ipairs(UI.board) do c:Reset() end
        UI.pot:SetText("Joining...")
        UI.potChips:Hide()
        UI.street:SetText("")
        UI.verify:SetText("")
        UI.handName:SetText("")
        UI.dealer:Hide()
        for _, w in ipairs(UI.actionWidgets) do w:Hide() end
        return
    end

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
    if done and handInfo and handInfo.fullBoard and handInfo.shown and #handInfo.shown > 1 then
        boardStr = handInfo.fullBoard
    end
    local boardCards = Cards.Split(boardStr)
    local newIdx = 0
    for i = 1, 5 do
        local c = UI.board[i]
        if boardCards[i] then
            if c.target ~= boardCards[i] then newIdx = newIdx + 1 end
            c:FlipTo(boardCards[i], (newIdx - 1) * 0.18)
        else
            c:Reset()
        end
    end

    -- Pot and labels
    if inHand then
        UI.street:SetText("Hand #" .. v.handNo .. "  ·  " .. Engine.STREET_NAMES[v.street])
        UI.pot:SetText("Total pot: " .. Comma(v.pot))
        UI.potChips:Show()
    else
        UI.street:SetText("")
        UI.pot:SetText(n < 2 and "Waiting for players to join..." or "Waiting for the host to deal...")
        UI.potChips:Hide()
    end
    if handInfo and handInfo.verified ~= nil then
        UI.verify:SetText(handInfo.verified and "Deck verified" or "|cffff4040Deck check failed!|r")
    else
        UI.verify:SetText(inHand and "|cffaaaaaaDeck sealed|r" or "")
    end

    -- Seats
    local players = {}
    for _, p in ipairs(v.players) do players[p.name] = p end
    local winners = {}
    if handInfo and handInfo.winners then
        for _, w in ipairs(handInfo.winners) do winners[w.name] = w end
    end
    local shown = {}
    if done and handInfo and handInfo.shown and #handInfo.shown > 1 and handInfo.revealedHoles then
        for _, name in ipairs(handInfo.shown) do shown[name] = handInfo.revealedHoles[name] end
    end
    for _, seat in ipairs(UI.seats) do seat:Hide() end
    for _, b in ipairs(UI.bets) do b:Hide() end
    UI.dealer:Hide()
    for _, s in ipairs(v.seats) do
        local slot = slotOf[s.name]
        local seat = UI.seats[slot]
        seat:Show()
        seat.name:SetText(s.name)
        seat.chips:SetText(Comma(s.chips))
        local unit = UnitFor(s.name)
        if unit and SetPortraitTexture then
            SetPortraitTexture(seat.portrait, unit)
            seat.portrait:SetTexCoord(0, 1, 0, 1)
        else
            seat.portrait:SetTexture("Interface\\CharacterFrame\\TempPortrait")
        end
        local p = inHand and players[s.name]
        local toAct = v.toAct == s.name and not done
        seat.glow:SetShown(toAct)
        seat.plate.hl:SetShown(toAct)
        if winners[s.name] and done then
            seat:SetTag("WINNER +" .. Comma(winners[s.name].amount), 0.92, 0.72, 0.15, true)
            seat.ring:SetVertexColor(0.5, 1, 0.5)
        else
            seat.ring:SetVertexColor(toAct and 1 or 0.8, toAct and 0.82 or 0.8, toAct and 0 or 0.8)
            if toAct then
                seat:SetTag("...", 1, 0.82, 0, true)       -- countdown filled by UpdateTimer
            elseif p and p.folded then
                seat:SetTag("FOLD", 0.42, 0.42, 0.42)
            elseif p and p.allin then
                seat:SetTag("ALL-IN", 0.8, 0.12, 0.14)
            elseif p and p.last and TAGS[p.last] then
                local tg = TAGS[p.last]
                seat:SetTag(tg[1], tg[2], tg[3], tg[4])
            elseif inHand and not done and not p then
                seat:SetTag("SITTING OUT", 0.3, 0.3, 0.32)
            elseif s.chips == 0 and not s.rebuy then
                seat:SetTag("OUT OF CHIPS", 0.3, 0.3, 0.32)
            elseif s.rebuy then
                seat:SetTag("REBUY NEXT HAND", 0.3, 0.3, 0.32)
            else
                seat:SetTag(nil)
            end
        end
        seat:SetAlpha((p and p.folded) and 0.6 or 1)

        -- Cards
        local c1, c2 = seat.cards[1], seat.cards[2]
        if not p or p.folded or dealing then
            c1:Reset(); c2:Reset()
        elseif s.name == sess.me and handInfo and handInfo.hole then
            local cs = Cards.Split(handInfo.hole)
            c1:FlipTo(cs[1]); c2:FlipTo(cs[2], 0.08)
        elseif shown[s.name] then
            local cs = Cards.Split(shown[s.name])
            c1:FlipTo(cs[1], 0.2); c2:FlipTo(cs[2], 0.28)
        else
            c1:FlipTo("back"); c2:FlipTo("back")
        end

        -- Bet in front of the seat
        if p and not done and p.bet > 0 then
            local b = UI.bets[slot]
            b.text:SetText(Comma(p.bet))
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
        local mine = Cards.Split(handInfo.hole)
        for _, c in ipairs(Cards.Split(boardStr)) do mine[#mine + 1] = c end
        if #mine >= 5 then status = "You have: " .. Cards.HandName(mine) end
    end
    UI.handName:SetText(status)

    -- Action controls
    local o = sess:MyOptions()
    for _, w in ipairs(UI.actionWidgets) do w:SetShown(o ~= nil) end
    if o then
        UI.callBtn:SetLabel(o.check and "CHECK" or ("CALL " .. Comma(o.call)))
        for _, w in ipairs(UI.raiseWidgets) do w:SetShown(o.canRaise) end
        local key = v.handNo .. ":" .. v.street .. ":" .. v.currentBet
        if UI.lastPrompt ~= key then
            UI.lastPrompt = key
            UI.raiseBox:SetText(tostring(o.minTo))
            if PlaySound and SOUNDKIT and SOUNDKIT.IG_PLAYER_INVITE then
                PlaySound(SOUNDKIT.IG_PLAYER_INVITE, "Master")
            end
        end
        UI.UpdateRaiseLabel()
        UI.waitText:SetText("")
    else
        UI.waitText:SetText(v.toAct and not done and (v.toAct .. " is thinking...") or "")
    end

    -- Host / player controls
    UI.leaveBtn:SetText(sess.isHost and "Close table" or "Leave")
    UI.dealBtn:SetShown(sess.isHost)
    if sess.isHost then
        local eh = sess.engine.hand
        local running = eh and eh.street < Engine.DONE
        UI.dealBtn:SetText(sess.paused and "Resume" or (running and "Pause" or "Deal"))
    end
    local mySeat
    for _, seat in ipairs(v.seats) do if seat.name == sess.me then mySeat = seat end end
    UI.rebuyBtn:SetShown(mySeat and mySeat.chips == 0 and not mySeat.rebuy and true or false)
end

function UI.UpdateTimer()
    local sess = UI.session
    local v = sess and sess.view
    if not v or not v.toAct or not v.timeLeft or not UI.slotOf then return end
    if v.street and v.street >= Engine.DONE then return end
    local slot = UI.slotOf[v.toAct]
    if not slot then return end
    local left = math.max(0, math.floor(v.timeLeft - (GetTime() - v.receivedAt)))
    local seat = UI.seats[slot]
    if v.toAct == sess.me then
        seat:SetTag("YOUR TURN  " .. left .. "s", 1, 0.82, 0, true)
    else
        seat:SetTag(left .. "s", 1, 0.82, 0, true)
    end
end

function UI.Refresh()
    if not UI.frame or not UI.frame:IsShown() then return end
    local sess = UI.session
    local atTable = sess.host ~= nil
    UI.lobby:SetShown(not atTable)
    UI.tablePanel:SetShown(atTable)
    if atTable then UI.RefreshTable() else
        UI.frame.title:SetText("Hold'em")
        UI.RefreshLobby()
    end
    local log = sess.log
    if UI.lastLogged ~= log[#log] or UI.loggedCount ~= #log then
        UI.logFrame:Clear()
        for _, line in ipairs(log) do UI.logFrame:AddMessage(line) end
        UI.lastLogged, UI.loggedCount = log[#log], #log
    end
    UI.UpdateTimer()
end
