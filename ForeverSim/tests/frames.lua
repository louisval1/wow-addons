-- A stand-in for the game's frames with real layout, for the offline tests and for rendering
-- pictures of the window (tests/shot.lua). Frames made without a template are strict: an unknown
-- method is an error, so a misspelt call fails here instead of in the game. Frames made from a
-- game template (tooltips, the character sheet's buttons) accept anything.
-- The layout part is shared with the Dotkeeper addon's tests in this repository.
local root = (arg and arg[0] or ""):match("^(.*)/tests/[^/]*$") or "."
local M = { frames = {}, named = {} }
local metrics = dofile(root .. "/tests/metrics.lua")
unpack = unpack or table.unpack

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------
local methods = {}
local NOTHING = [[SetFrameStrata SetToplevel SetMovable SetClampedToScreen RegisterForDrag StartMoving
    StopMovingOrSizing EnableMouse SetAutoFocus SetMaxLetters SetTextInsets HighlightText
    RegisterForClicks AddMaskTexture SetOwner SetSpellByID SetSpacing EnableMouseWheel EnableKeyboard
    SetJustifyV SetHyperlink UnregisterEvent SetNonSpaceWrap SetNumeric]]
for name in NOTHING:gmatch("%S+") do methods[name] = function() end end

local function New(kind, name, parent, layer)
    local f = setmetatable({ ftype = kind, name = name, parent = parent, layer = layer, attr = {}, scripts = {},
        shown = true, events = {}, points = {}, children = {}, regions = {}, serial = #M.frames + 1, alpha = 1,
        color = { 1, 1, 1, 1 }, level = parent and parent.level + 1 or 0, enabled = true, scale = 1 },
        { __index = function(t, k)
            if methods[k] then return methods[k] end
            if type(k) == "string" and k:match("^%u%l") and not M.ours[k] then
                if rawget(t, "loose") then return function() end end
                error("no such frame method: " .. k, 2)
            end
        end })
    if name then M.named[name] = f; _G[name] = f end
    M.frames[#M.frames + 1] = f
    if parent then
        local list = (kind == "Texture" or kind == "FontString" or kind == "Mask") and parent.regions or parent.children
        list[#list + 1] = f
    end
    return f
end
M.ours = { Update = true, Paint = true, Set = true, SetValue = true, SetOn = true, SetLabel = true, Enable2 = true,
    Slide = true }

function methods:SetScript(k, v) self.scripts[k] = v end
function methods:GetScript(k) return self.scripts[k] end
function methods:HookScript(k, v)
    local old = self.scripts[k]
    self.scripts[k] = old and function(...) old(...); v(...) end or v
end
function methods:RegisterEvent(e) self.events[e] = true end
function methods:RegisterUnitEvent(e, unit) self.events[e] = unit end
function methods:CreateTexture(_, layer) return New("Texture", nil, self, layer) end
function methods:CreateMaskTexture() return New("Mask", nil, self) end
function methods:CreateFontString(_, layer) return New("FontString", nil, self, layer) end
function methods:GetName() return self.name end
function methods:GetFrameLevel() return self.level end
function methods:SetFrameLevel(n)
    local function Up(f, by) f.level = f.level + by; for _, c in ipairs(f.children) do Up(c, by) end end
    Up(self, n - self.level)
end
function methods:IsShown() return self.shown end
function methods:SetShown(v)
    assert(type(v) == "boolean", "SetShown needs true or false")
    if self.shown == v then return end
    self.shown = v
    local script = self.scripts[v and "OnShow" or "OnHide"]
    if script then script(self) end
end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end
function methods:SetEnabled(v) assert(type(v) == "boolean"); self.enabled = v end
function methods:IsEnabled() return self.enabled end
function methods:SetAlpha(a) self.alpha = a end
function methods:SetScale(s) self.scale = s end
function methods:GetEffectiveScale() return self.scale end
function methods:SetFont(file, size) self.font, self.size = file, size return true end
function methods:SetText(t)
    self.text = t ~= nil and tostring(t) or nil
    if self.ftype == "EditBox" and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text or "" end
function methods:AddLine() end
function methods:SetTextColor(...) self.color = { ... } end
function methods:SetVertexColor(...) self.color = { ... } end
function methods:SetColorTexture(...) self.solid, self.color = true, { ... } end
function methods:SetTexture(t) self.texture = t end
function methods:SetTexCoord(...) self.coord = { ... } end
function methods:SetGradient() end
function methods:AddMaskTexture() end
function methods:SetDesaturated(v) self.grey = v end
function methods:SetJustifyH(v) self.justify = v end
function methods:SetWordWrap(v) self.nowrap = not v end
function methods:HasFocus() return M.focus == self end
function methods:SetFocus() M.focus = self; if self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end end
function methods:ClearFocus()
    if M.focus ~= self then return end
    M.focus = nil
    if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
end
function methods:SetScrollChild(f) self.child = f; f.points = { { "TOPLEFT", self, "TOPLEFT", 0, 0 } } end
function methods:SetVerticalScroll(v) self.child.points = { { "TOPLEFT", self, "TOPLEFT", 0, v } } end

------------------------------------------------------------------------
-- Layout
------------------------------------------------------------------------
function methods:SetSize(w, h) assert(w and h); self.width, self.height = w, h end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:ClearAllPoints() self.points = {} end
function methods:SetAllPoints(rel)
    rel = rel or self.parent
    self.points = { { "TOPLEFT", rel, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0 } }
end
function methods:SetPoint(point, a, b, c, d)
    local rel, to, x, y
    if type(a) == "table" then
        rel = a
        if type(b) == "string" then to, x, y = b, c, d else to, x, y = point, b, c end
    else
        rel, to, x, y = self.parent, point, a, b
    end
    for i, p in ipairs(self.points) do if p[1] == point then table.remove(self.points, i) break end end
    self.points[#self.points + 1] = { point, rel, to, x or 0, y or 0 }
end
function methods:GetPoint() local p = self.points[1]; return p[1], p[2], p[3], p[4], p[5] end

local function Measure(text, font, size)
    local set, w = metrics[(font or ""):find("SemiBold") and "SemiBold" or "Regular"], 0
    for i = 1, #text do w = w + (set[text:byte(i) - 31] or 600) end
    return w * (size or 12) / 1000
end
function M.Wrap(f)
    local text, limit = f.text or "", f.width
    if not limit or f.nowrap then return { text } end
    local lines, line = {}, ""
    for word in text:gmatch("%S+") do
        local try = line == "" and word or line .. " " .. word
        if line ~= "" and Measure(try, f.font, f.size) > limit then lines[#lines + 1] = line; line = word else line = try end
    end
    lines[#lines + 1] = line
    return lines
end
function methods:GetStringWidth() return Measure(self.text or "", self.font, self.size) end
function methods:GetStringHeight() return #M.Wrap(self) * ((self.size or 12) * 1.2 + (#M.Wrap(self) > 1 and 4 or 0)) end

local function Size(f)
    if f.ftype == "FontString" then return f.width or f:GetStringWidth(), f.height or f:GetStringHeight() end
    return f.width or 0, f.height or 0
end
-- left, bottom, right, top
function M.Rect(f)
    if f == UIParent then return 0, 0, 1366, 768 end
    local l, r, t, b, cx, cy
    for _, p in ipairs(f.points) do
        local rl, rb, rr, rt = M.Rect(p[2])
        local x = p[3]:find("LEFT") and rl or p[3]:find("RIGHT") and rr or (rl + rr) / 2
        local y = p[3]:find("TOP") and rt or p[3]:find("BOTTOM") and rb or (rt + rb) / 2
        x, y = x + p[4], y + p[5]
        if p[1]:find("LEFT") then l = x elseif p[1]:find("RIGHT") then r = x else cx = x end
        if p[1]:find("TOP") then t = y elseif p[1]:find("BOTTOM") then b = y else cy = y end
    end
    assert(#f.points > 0 or f.ftype == "Mask", "frame has no position")
    local w, h = Size(f)
    if l and r then else
        if not l and not r then l = (cx or 0) - w / 2 end
        l = l or r - w; r = r or l + w
    end
    if t and b then else
        if not t and not b then b = (cy or 0) - h / 2 end
        b = b or t - h; t = t or b + h
    end
    return l, b, r, t
end
function methods:GetBottom() return (select(2, M.Rect(self))) end
function methods:GetWidth() local l, _, r = M.Rect(self) return r - l end
function methods:GetHeight() local _, b, _, t = M.Rect(self) return t - b end
function methods:GetCenter() local l, b, r, t = M.Rect(self) return (l + r) / 2, (b + t) / 2 end

function M.Visible(f)
    while f and f ~= UIParent do if not f.shown then return false end f = f.parent end
    return true
end


function methods:IsVisible() return M.Visible(self) end
function methods:GetLeft() return (M.Rect(self)) end
function methods:GetRight() return (select(3, M.Rect(self))) end
function methods:GetTop() return (select(4, M.Rect(self))) end
function methods:SetChecked(v) self.checked = v end
function methods:GetChecked() return self.checked end
function methods:HasScript() return true end
function methods:Enable() self.enabled = true end
function methods:Disable() self.enabled = false end

function M.Fire(event, ...)
    for i = 1, #M.frames do
        local f = M.frames[i]
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

-- One frame of the game: every frame's OnUpdate, hidden ones left out as the game does.
function M.Tick(elapsed)
    for i = 1, #M.frames do
        local f = M.frames[i]
        if f.scripts.OnUpdate and M.Visible(f) then f.scripts.OnUpdate(f, elapsed or 0.016) end
    end
end

UIParent = New("Frame", "UIParent")
UIParent.width, UIParent.height = 1366, 768
function CreateFrame(kind, name, parent, template)
    local f = New(kind, name, parent or UIParent)
    if template or kind == "GameTooltip" or not parent then f.loose = true end
    return f
end
GameTooltip = New("GameTooltip", "GameTooltip", UIParent)
GameTooltip.loose = true
GameTooltip.shown = false
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) print("CHAT " .. msg) end }
UISpecialFrames, SlashCmdList = {}, {}
tinsert = table.insert
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
function GetLocale() return "enUS" end
function GetCursorPosition() return 0, 0 end

-- Writes what is on screen as a list of shapes and texts, back to front, for tools/paint.py.
function M.Dump(out, rootName)
    local file = assert(io.open(out, "w"))
    local function Base(f)
        while f.parent and f.parent ~= UIParent do f = f.parent end
        return f.name == rootName and 1000 or 0
    end
    local ORDER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }
    local list = {}
    local l0, b0, r0, t0
    for _, f in ipairs(M.frames) do
        if f.name == rootName then l0, b0, r0, t0 = M.Rect(f) end
        if (f.ftype == "Texture" or f.ftype == "FontString" or f.ftype == "EditBox") and f ~= GameTooltip and M.Visible(f) then
            local owner = f.ftype == "EditBox" and f or f.parent
            list[#list + 1] = { f = f, lv = owner.level + Base(owner), fo = owner.serial,
                l = f.ftype == "EditBox" and 5 or ORDER[f.layer or "ARTWORK"], o = f.serial }
        end
    end
    table.sort(list, function(a, b)
        if a.lv ~= b.lv then return a.lv < b.lv end
        if a.l ~= b.l and a.fo == b.fo then return a.l < b.l end
        if a.fo ~= b.fo then return a.fo < b.fo end
        return a.o < b.o
    end)
    for _, f in ipairs(M.frames) do
        if f.ftype ~= "Texture" and f.ftype ~= "FontString" and M.Visible(f) and Base(f) == 1000 then
            local l, b, r, t = M.Rect(f)
            if l and l < l0 then l0 = l end
            if r and r > r0 then r0 = r end
        end
    end
    file:write(table.concat({ "#box", l0 or 0, b0 or 0, r0 or 0, t0 or 0 }, "\t"), "\n")
    for _, e in ipairs(list) do
        local f = e.f
        local l, b, r, t = M.Rect(f)
        local a, p, clip = 1, f, ""
        while p and p ~= UIParent do
            a = a * (p.alpha or 1)
            if p.ftype == "ScrollFrame" then local x, y, z, w = M.Rect(p) clip = table.concat({ x, y, z, w }, ",") end
            p = p.parent
        end
        local c = f.color
        local kind = f.ftype == "Texture" and (f.solid and "solid" or "tex") or "text"
        local data = kind == "tex" and tostring(f.texture) or kind == "text"
            and table.concat(f.ftype == "EditBox" and { f.text or "" } or M.Wrap(f), "\\n") or ""
        local coord = f.coord and table.concat(f.coord, ",") or "0,1,0,1"
        if data ~= "" or kind == "solid" then
            file:write(table.concat({ kind, l, b, r, t, c[1], c[2], c[3], (c[4] or 1) * a, f.size or 0,
                (f.font or ""):find("Fredoka") and 2 or (f.font or ""):find("SemiBold") and 1 or 0, f.justify or "LEFT", coord, clip, f.grey and 1 or 0,
                (f.nowrap and f.width) or 0, f.ftype == "EditBox" and 1 or 0, data }, "\t"), "\n")
        end
    end
    file:close()
end

return M
