-- SpecSim: the building blocks of the window: colours, type, rounded shapes, controls.
-- The same kit as the Dotkeeper addon in this repository, so the two look alike.

local _, NS = ...
NS = NS or _G.SpecSimNS

local W = {}
NS.W = W

local MEDIA = "Interface\\AddOns\\ForeverSim\\Media\\"
W.MEDIA = MEDIA

-- The moon violet set of the chosen design.
W.COLORS = {
    window = { 0.153, 0.129, 0.286 }, side = { 0.133, 0.106, 0.259 }, card = { 0.075, 0.059, 0.161 },
    hover = { 0.227, 0.192, 0.408 }, field = { 0.075, 0.059, 0.161 }, line = { 0.290, 0.251, 0.502 },
    text = { 0.937, 0.902, 0.824 }, sub = { 0.741, 0.714, 0.855 }, dark = { 0.133, 0.106, 0.259 },
    warn = { 0.949, 0.824, 0.478 }, bad = { 0.937, 0.545, 0.471 },
    accent = { 0.949, 0.824, 0.478 },
    class = { 0.667, 0.827, 0.447 },
}
local C = W.COLORS

-- Arcs of the ring and the bars beside it, by rank. The first is your class colour.
W.RANKS = {
    { 0.667, 0.827, 0.447 }, { 0.584, 0.514, 0.961 }, { 0.310, 0.839, 0.816 },
    { 0.949, 0.824, 0.478 }, { 0.878, 0.545, 0.878 }, { 0.941, 0.498, 0.353 },
}
W.REST = { 0.42, 0.39, 0.60 }
-- A class whose colour sits close to one of the arcs gets that arc in another colour.
local CLOSE = { WARLOCK = 2, MAGE = 3, ROGUE = 4, PALADIN = 5, DRUID = 6 }
local APART = { 0.667, 0.827, 0.447 }

-- Your class colour: the name of your spec, and the first arc
function W.UseClassColor()
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[NS.player_class or ""]
    if color then
        C.class = { color.r, color.g, color.b }
        W.RANKS[1] = C.class
        local swap = CLOSE[NS.player_class or ""]
        if swap then W.RANKS[swap] = APART end
    end
end

W.GOOD, W.BAD = { 0.667, 0.827, 0.447 }, { 0.937, 0.545, 0.471 }

local made = setmetatable({}, { __mode = "k" })   -- every text: its size and weight
local LOCALE_FONT = { zhCN = true, zhTW = true, koKR = true } -- the addon's fonts have no letters for these
local FONTS = "Interface\\AddOns\\ForeverSim\\Fonts\\"
-- bold: false for plain text, true for strong text, "head" for the rounded heading face
function W.SetFont(text, size, bold, flags)
    local file = FONTS .. (bold == "head" and "Fredoka-SemiBold" or bold and "HankenGrotesk-SemiBold" or "HankenGrotesk-Regular") .. ".ttf"
    if LOCALE_FONT[GetLocale and GetLocale() or ""] or not text:SetFont(file, size, flags or "") then
        text:SetFont(STANDARD_TEXT_FONT, size, flags or "")
    end
    made[text] = { size, bold }
end

-- Every text made here is remembered. The first time the game uses a font file in a session it
-- can leave text that was set at that moment undrawn, so W.Retouch sets font and text once more.
function W.Retouch()
    for t, f in pairs(made) do
        local ok, s = pcall(t.GetText, t)
        if ok and type(s) == "string" and s ~= "" then
            W.SetFont(t, f[1], f[2])
            t:SetText("")
            t:SetText(s)
            -- still nothing to draw: the game's own font instead
            local w = t.GetStringWidth and t:GetStringWidth() or 1
            if type(w) == "number" and w <= 0 and STANDARD_TEXT_FONT then
                t:SetFont(STANDARD_TEXT_FONT, f[1], "")
                t:SetText(s)
            end
        end
    end
end

-- Called when a window opens: now, and again a few times while the font files come in.
local retouched = 0
function W.RetouchSoon()
    W.Retouch()
    if retouched >= 8 or not (C_Timer and C_Timer.After) then return end
    retouched = retouched + 1
    for _, delay in ipairs({ 0.1, 0.5, 2 }) do C_Timer.After(delay, W.Retouch) end
end

-- Both font files are asked for as the addon loads, long before the window is first built.
do
    local holder = CreateFrame and CreateFrame("Frame")
    if holder and holder.CreateFontString then
        for _, bold in ipairs({ false, true, "head" }) do
            for _, size in ipairs({ 11, 12, 13, 17 }) do
                local t = holder:CreateFontString(nil, "OVERLAY")
                W.SetFont(t, size, bold)
                t:SetText("Forever-Sim 0123456789")
            end
        end
        holder:Hide()
    end
end

function W.Text(parent, size, color, bold, layer)
    local t = parent:CreateFontString(nil, layer or "OVERLAY")
    W.SetFont(t, size or 12, bold)
    t:SetTextColor(unpack(color or C.text))
    t:SetJustifyH("LEFT")
    return t
end

function W.Icon(parent, name, size, color, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(MEDIA .. name)
    t:SetSize(size, size)
    t:SetVertexColor(unpack(color or C.text))
    return t
end

------------------------------------------------------------------------
-- Rounded shapes: nine pieces of one texture, so corners never stretch
------------------------------------------------------------------------
local EDGES = { 0, 0.25, 0.75, 1 }
local Shape = {}
Shape.__index = Shape

function Shape:SetColor(color, alpha)
    for _, t in ipairs(self) do t:SetVertexColor(color[1], color[2], color[3], alpha or 1) end
end
function Shape:SetShown(shown)
    for _, t in ipairs(self) do t:SetShown(shown) end
end

-- file: Round, Ring or Shadow. corner: size of a corner. outset: how far it sticks out.
function W.Shape(frame, file, color, alpha, corner, layer, outset)
    local s, c, o = setmetatable({}, Shape), corner or 8, outset or 0
    for row = 1, 3 do
        for col = 1, 3 do
            local t = frame:CreateTexture(nil, layer or "BACKGROUND")
            t:SetTexture(MEDIA .. file)
            t:SetTexCoord(EDGES[col], EDGES[col + 1], EDGES[row], EDGES[row + 1])
            local left = col == 1 and { "LEFT", -o } or col == 2 and { "LEFT", c - o } or { "RIGHT", o - c }
            local right = col == 1 and { "LEFT", c - o } or col == 2 and { "RIGHT", o - c } or { "RIGHT", o }
            local top = row == 1 and { "TOP", o } or row == 2 and { "TOP", o - c } or { "BOTTOM", c - o }
            local bottom = row == 1 and { "TOP", o - c } or row == 2 and { "BOTTOM", c - o } or { "BOTTOM", -o }
            t:SetPoint("TOPLEFT", frame, top[1] .. left[1], left[2], top[2])
            t:SetPoint("BOTTOMRIGHT", frame, bottom[1] .. right[1], right[2], bottom[2])
            s[#s + 1] = t
        end
    end
    s:SetColor(color or C.card, alpha)
    return s
end

-- A game icon with rounded corners
function W.GameIcon(parent, size, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetSize(size, size)
    t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    if parent.CreateMaskTexture then
        local mask = parent:CreateMaskTexture()
        mask:SetTexture(MEDIA .. "Mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(t)
        t:AddMaskTexture(mask)
    end
    return t
end

------------------------------------------------------------------------
-- Tooltip
------------------------------------------------------------------------
local function Value(x) if type(x) == "function" then return x() end return x end

function W.Tip(frame, title, body)
    frame:HookScript("OnEnter", function(self)
        local head, text = Value(title), Value(body)
        if not head then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(head, 1, 1, 1)
        if text then GameTooltip:AddLine(text, 0.75, 0.8, 0.86, true) end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

------------------------------------------------------------------------
-- Controls
------------------------------------------------------------------------
-- kind: "main" (accent), "plain" (card), "field" (dark) or "quiet" (no background until hovered)
function W.Button(parent, label, width, kind, onClick, iconName)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 30)
    b.kind = kind or "plain"
    b.shape = W.Shape(b, "Round", C.card)
    b.label = W.Text(b, 13, C.text, "head")
    if iconName then
        b.icon = W.Icon(b, iconName, 14)
        if label == "" then
            b.icon:SetPoint("CENTER")
        else
            b.icon:SetPoint("RIGHT", b.label, "LEFT", -6, 0)
        end
    end
    b.label:SetPoint("CENTER", iconName and label ~= "" and 10 or 0, 0)
    b.label:SetText(label)
    function b:Paint()
        local on, main = self.hovered and self:IsEnabled(), self.kind == "main"
        local ink = main and C.dark or (self.kind == "quiet" and not on and C.sub) or C.text
        if main then self.shape:SetColor(C.accent, on and 1 or 0.9)
        elseif self.kind == "quiet" then self.shape:SetColor(C.hover, on and 1 or 0)
        elseif self.kind == "field" then self.shape:SetColor(on and C.line or C.field)
        else self.shape:SetColor(on and C.hover or C.card) end
        self.label:SetTextColor(unpack(ink))
        if self.icon then self.icon:SetVertexColor(unpack(ink)) end
        self:SetAlpha(self:IsEnabled() and 1 or 0.35)
    end
    function b:SetLabel(text) self.label:SetText(text) end
    function b:Enable2(on) self:SetEnabled(on); self:Paint() end
    b:SetScript("OnEnter", function(self) self.hovered = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hovered = false; self:Paint() end)
    b:SetScript("OnHide", function(self) self.hovered = false; self:Paint() end)
    b:SetScript("OnClick", onClick)
    b:Paint()
    return b
end

function W.IconButton(parent, iconName, size, tip, onClick)
    local b = W.Button(parent, "", size, "quiet", onClick, iconName)
    b:SetHeight(size)
    b.icon:SetSize(size * 0.55, size * 0.55)
    if tip then W.Tip(b, tip) end
    return b
end

-- A row of choices of which one is on. choices = { { value, label }, ... }
function W.Segment(parent, choices, width, onPick)
    local f = CreateFrame("Frame", nil, parent)
    local each = width / #choices
    f:SetSize(width, 30)
    W.Shape(f, "Round", C.field)
    f.parts = {}
    for i, choice in ipairs(choices) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(each - 4, 24)
        b:SetPoint("LEFT", (i - 1) * each + 2, 0)
        b.shape = W.Shape(b, "Round", C.accent, 0, 6)
        b.label = W.Text(b, 12, C.sub, true)
        b.label:SetPoint("CENTER")
        b.label:SetText(choice[2])
        b.value = choice[1]
        b:SetScript("OnClick", function(self) onPick(self.value) end)
        f.parts[i] = b
    end
    function f:SetValue(value)
        for _, b in ipairs(self.parts) do
            local on = b.value == value
            b.shape:SetColor(C.accent, on and 1 or 0)
            b.label:SetTextColor(unpack(on and C.dark or C.sub))
        end
    end
    function f:Enable2(on)
        for _, b in ipairs(self.parts) do b:SetEnabled(on) end
        self:SetAlpha(on and 1 or 0.35)
    end
    return f
end

function W.Switch(parent, onChange)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(38, 22)
    b.track = W.Shape(b, "Round", C.field, 1, 11)
    b.knob = W.Icon(b, "Dot", 16)
    function b:SetOn(on)
        self.on = on and true or false
        self.track:SetColor(self.on and C.accent or C.line)
        self.knob:SetVertexColor(unpack(self.on and C.dark or C.text))
        self.knob:ClearAllPoints()
        self.knob:SetPoint(self.on and "RIGHT" or "LEFT", self.on and -3 or 3, 0)
    end
    b:SetScript("OnClick", function(self) self:SetOn(not self.on); onChange(self.on) end)
    b:SetOn(false)
    return b
end

function W.Field(parent, width, size)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(width, 28)
    e.shape = W.Shape(e, "Round", C.field, 1, 6)
    e.ring = W.Shape(e, "Ring", C.accent, 0, 6, "BORDER")
    W.SetFont(e, size or 12)
    e:SetTextColor(unpack(C.text))
    e:SetTextInsets(8, 8, 0, 0)
    e:SetAutoFocus(false)
    e:SetScript("OnEditFocusGained", function(self) self.ring:SetColor(C.accent, 0.9); self:HighlightText() end)
    e:HookScript("OnEditFocusLost", function(self) self.ring:SetColor(C.accent, 0); self:HighlightText(0, 0) end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return e
end

-- A thin bar that shows where you are in a longer list. Scrolling is by mouse wheel or dragging it.
function W.ScrollBar(parent, height, onScroll)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(6, height)
    W.Shape(s, "Round", C.field, 1, 3)
    s.thumb = CreateFrame("Button", nil, s)
    s.thumb:SetWidth(6)
    W.Shape(s.thumb, "Round", C.line, 1, 3)
    s.at, s.max = 0, 0
    function s:Set(at, visible, total)
        self.max = math.max(0, total - visible)
        self.at = math.max(0, math.min(at, self.max))
        self:SetShown(self.max > 0)
        if self.max == 0 then return end
        local size = math.max(24, height * visible / total)
        self.room = height - size
        self.thumb:SetHeight(size)
        self.thumb:ClearAllPoints()
        self.thumb:SetPoint("TOP", 0, -self.room * self.at / self.max)
    end
    s.thumb:SetScript("OnMouseDown", function(self)
        local _, y = GetCursorPosition()
        local scale, start = self:GetEffectiveScale(), s.at
        self:SetScript("OnUpdate", function()
            local _, now = GetCursorPosition()
            local to = math.floor(start + (y - now) / scale / s.room * s.max + 0.5)
            to = math.max(0, math.min(to, s.max))
            if to ~= s.at then onScroll(to) end
        end)
    end)
    local function Stop(self) self:SetScript("OnUpdate", nil) end
    s.thumb:SetScript("OnMouseUp", Stop)
    s.thumb:SetScript("OnHide", Stop)
    return s
end

-- A tick box with its label: a small rounded square that fills with the accent when on.
function W.Check(parent, label, width, onChange)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 24)
    b.box = CreateFrame("Frame", nil, b)
    b.box:SetSize(16, 16)
    b.box:SetPoint("LEFT", 2, 0)
    b.fill = W.Shape(b.box, "Round", C.field, 1, 5)
    b.ring = W.Shape(b.box, "Ring", C.line, 1, 5, "BORDER")
    b.mark = W.Icon(b.box, "Check", 12, C.dark, "OVERLAY")
    b.mark:SetPoint("CENTER")
    b.label = W.Text(b, 12, C.text)
    b.label:SetPoint("LEFT", 26, 0)
    b.label:SetWidth(width - 28)
    b.label:SetWordWrap(false)
    b.label:SetText(label or "")
    function b:SetOn(on)
        self.on = on and true or false
        self.fill:SetColor(self.on and C.accent or C.field)
        self.ring:SetColor(self.on and C.accent or C.line)
        self.mark:SetShown(self.on)
        self.label:SetTextColor(unpack(self.on and C.text or C.sub))
    end
    function b:SetLabel(text) self.label:SetText(text) end
    b:SetScript("OnClick", function(self) self:SetOn(not self.on); if onChange then onChange(self.on, self) end end)
    b:SetOn(false)
    return b
end

-- A flat panel with rounded corners.
function W.Card(parent, color, corner)
    local f = CreateFrame("Frame", nil, parent)
    f.shape = W.Shape(f, "Round", color or C.card, 1, corner or 10)
    return f
end

-- A heading in the rounded face.
function W.Head(parent, size, color)
    return W.Text(parent, size or 17, color or C.accent, "head")
end
