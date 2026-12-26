--[[ A small model of the game for the tests: frames with real layout, spells with global cooldowns,
  cast times and cooldowns, and the rules of /cast and /castsequence. Unknown frame methods are
  errors, so a misspelt call fails here instead of in the game. ]]

local M = { now = 0, combat = false, frames = {}, named = {}, printed = {}, timers = {}, mods = {}, class = "HUNTER" }
local metrics = dofile("tests/metrics.lua")
unpack = unpack or table.unpack

------------------------------------------------------------------------
-- Frames
------------------------------------------------------------------------
local methods = {}
local NOTHING = [[SetFrameStrata SetToplevel SetMovable SetClampedToScreen RegisterForDrag StartMoving
    StopMovingOrSizing EnableMouse SetAutoFocus SetMaxLetters SetTextInsets HighlightText
    RegisterForClicks AddMaskTexture SetOwner SetSpellByID SetSpacing EnableMouseWheel EnableKeyboard SetScrollChild_]]
for name in NOTHING:gmatch("%S+") do methods[name] = function() end end

local function New(kind, name, parent, layer)
    local f = setmetatable({ ftype = kind, name = name, parent = parent, layer = layer, attr = {}, scripts = {},
        shown = true, events = {}, points = {}, children = {}, regions = {}, serial = #M.frames + 1, alpha = 1,
        color = { 1, 1, 1, 1 }, level = parent and parent.level + 1 or 0, enabled = true, scale = 1 },
        { __index = function(_, k)
            if methods[k] then return methods[k] end
            if type(k) == "string" and k:match("^%u%l") and not M.ours[k] then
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
M.ours = { Update = true, Paint = true, Set = true, SetValue = true, SetOn = true, SetLabel = true, Enable2 = true }

function methods:SetAttribute(k, v)
    assert(not M.combat or self.secure, "blocked: attribute changed in combat")
    self.attr[k] = v
end
function methods:GetAttribute(k) return self.attr[k] end

-- Only what the game's restricted environment offers, and no closures
local SAFE = { "GetShapeshiftForm", "IsAltKeyDown", "IsControlKeyDown", "IsShiftKeyDown", "tostring" }
function methods:WrapScript(_, _, body)
    assert(not body:find("function"), "secure snippets can't define functions")
    local env = { random = math.random }
    for _, name in ipairs(SAFE) do env[name] = function(...) return _G[name](...) end end
    self.pre = setfenv(assert(loadstring("local self = ... " .. body)), env)
end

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
    self.text = t
    if self.ftype == "EditBox" and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self) end
end
function methods:GetText() return self.text or "" end
function methods:AddLine() end
function methods:SetTextColor(...) self.color = { ... } end
function methods:SetVertexColor(...) self.color = { ... } end
function methods:SetColorTexture(...) self.solid, self.color = true, { ... } end
function methods:SetTexture(t) self.texture = t end
function methods:SetTexCoord(...) self.coord = { ... } end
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

function M.Fire(event, unit, ...)
    for i = 1, #M.frames do
        local f = M.frames[i]
        local want = f.events[event]
        if want and (want == true or want == unit) and f.scripts.OnEvent then f.scripts.OnEvent(f, event, unit, ...) end
    end
end

------------------------------------------------------------------------
-- Spells and globals
------------------------------------------------------------------------
M.spells = dofile("tests/spells.lua")
M.byName = {}
for id, s in pairs(M.spells) do s.id = id; M.byName[s.name] = s end
M.known = function() return true end
M.auras, M.target = {}, "mob1"

function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function InCombatLockdown() return M.combat end
function GetTime() return M.now end
function CreateFrame(kind, name, parent) return New(kind, name, parent) end
bindings = {}
function ClearOverrideBindings() assert(not M.combat); wipe(bindings) end
function SetOverrideBindingClick(_, _, key, button) assert(not M.combat); bindings[key] = button end
function IsAltKeyDown() return M.mods.ALT or false end
function IsControlKeyDown() return M.mods.CTRL or false end
function IsShiftKeyDown() return M.mods.SHIFT or false end
function GetShapeshiftForm() return M.form or 0 end
function GetNumShapeshiftForms() return M.forms and #M.forms or 0 end
function GetShapeshiftFormInfo(i) return 1, false, true, M.byName[M.forms[i]].id end
function UnitClass() return M.class, M.class end
function UnitExists() return M.target ~= nil end
function UnitGUID() return M.target end
function GetCursorPosition() return 100, 100 end
function GetCursorInfo() return unpack(M.cursor or {}) end
function ClearCursor() M.cursor = nil end
function PlaySound() M.sounds = (M.sounds or 0) + 1 end
function GetInventoryItemTexture(_, slot) return slot == 13 and 13 or nil end
C_Item = { GetItemNameByID = function(id) return "Item " .. id end, GetItemIconByID = function(id) return id end }
C_Timer = { After = function(s, f) M.timers[#M.timers + 1] = { at = M.now + s, f = f } end }
SPELL_CAST_CHANNELED = "Channeled"
C_TooltipInfo = { GetSpellByID = function(id)
    return { lines = { { leftText = M.spells[id].channel and "Channeled" or "Instant" } } }
end }
C_Spell = {
    GetSpellInfo = function(x)
        local s = M.spells[x] or M.byName[x]
        if s then return { name = s.name, iconID = s.id, spellID = s.id, castTime = (s.cast or 0) * 1000 } end
    end,
    GetSpellBaseCooldown = function(id) return (M.spells[id].base or 0) * 1000, (M.spells[id].gcd or 1.5) * 1000 end,
    GetSpellDescription = function(id) return M.spells[id].text or "" end,
    IsSpellHarmful = function(id) return not M.spells[id].helpful end,
    IsSpellPassive = function(id) return M.spells[id].passive or false end,
}
function IsPlayerSpell(id) return M.spells[id] ~= nil and M.known(M.spells[id]) end
Enum = { SpellBookSpellBank = { Player = 0 } }
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #M.book } end,
    GetSpellBookItemInfo = function(slot) return { spellID = M.book[slot] } end,
}
C_UnitAuras = { GetAuraDataByIndex = function(_, i)
    local mine = M.auras[M.target] or {}
    local n = 0
    for _, untilTime in pairs(mine) do if untilTime > M.now then n = n + 1 end end
    if M.hideAuras then error("secret") end
    return i <= n and {} or nil
end }
UIParent = New("Frame"); UIParent.width, UIParent.height = 1366, 768
GameTooltip = New("Frame", nil, UIParent); GameTooltip.points = { { "CENTER", UIParent, "CENTER", 0, 0 } }; GameTooltip.shown = false
Minimap = New("Frame", nil, UIParent); Minimap:SetSize(140, 140); Minimap:SetPoint("TOPRIGHT", -20, -20)
UISpecialFrames, SlashCmdList, STANDARD_TEXT_FONT = {}, {}, "font"
math.atan2 = math.atan2 or math.atan
M.print = print
function print(t) M.printed[#M.printed + 1] = t end

function M.Load(class, forms)
    M.class, M.forms = class or M.class, forms
    local DK = {}
    for file in io.lines("Dotkeeper.toc") do
        if file:match("%.lua$") then assert(loadfile(file))("Dotkeeper", DK) end
    end
    M.Fire("ADDON_LOADED", "Dotkeeper")
    M.Fire("PLAYER_LOGIN")
    return DK
end

------------------------------------------------------------------------
-- Fighting
------------------------------------------------------------------------
function M.ResetGame()
    M.game = { free = 0, cds = {}, seq = {}, log = {} }
    M.auras, M.target, M.form, M.resist, M.cannot, M.mods = {}, "mob1", 0, {}, {}, {}
end
M.ResetGame()

local function StartCast(name, sequence)
    local s, g = M.byName[name], M.game
    if not s or g.casting or M.now < g.free - 1e-9 or M.now < (g.cds[name] or 0) - 1e-9 or M.cannot[name] then return end
    if s.finisher and (g.points or 0) < 1 then return end
    local gcd = s.gcd or 1.5
    if gcd > 0 then g.free = M.now + math.max(gcd, s.channel or 0) end
    g.casting = { spell = s, done = M.now + (s.cast or 0), sequence = sequence }
    if not s.cast then M.Finish(M.now) end
    return true
end

function M.Finish(to)
    local g = M.game
    local c = g.casting
    if not c or c.done > to then return end
    M.now = math.max(M.now, c.done)
    g.casting = nil
    local s = c.spell
    g.cds[s.name] = M.now + (s.base or 0)
    g.points = s.finisher and 0 or (g.points or 0) + 1
    g.log[#g.log + 1] = { name = s.name, at = M.now, target = M.target, form = M.form }
    if c.sequence then c.sequence.index = c.sequence.index % #c.sequence + 1 end
    if s.dot then
        if M.resist[s.name] then
            M.resist[s.name] = nil
            M.Fire("UNIT_COMBAT", "target", "RESIST")
        else
            M.auras[M.target or 0] = M.auras[M.target or 0] or {}
            M.auras[M.target or 0][s.name] = M.now + s.dot
        end
    end
    M.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", s.id)
end

function M.Advance(to)
    M.Finish(to)
    M.now = to
    for i = #M.timers, 1, -1 do
        local t = M.timers[i]
        if t.at <= to then table.remove(M.timers, i); t.f() end
    end
end

local function Items(e, text)
    for name in text:gmatch("[^,]+") do e[#e + 1] = name:match("^%s*(.-)%s*$") end
end
function M.Run(text)
    assert(#text <= 1023, "macro too long: " .. #text)
    for line in text:gmatch("[^\n]+") do
        local cmd, rest = line:match("^(/%a+)%s*(.*)$")
        rest = rest:gsub("^%[.-%]%s*", "")
        if cmd == "/castsequence" then
            local e = M.game.seq[rest]
            if not e then
                e = { index = 1, reset = rest:match("^reset=(%S+)") }
                Items(e, (rest:gsub("^reset=%S+%s*", "")))
                M.game.seq[rest] = e
            end
            for mod, down in pairs(M.mods) do if down and e.reset:find(mod:lower()) then e.index = 1 end end
            if not (M.game.casting and M.game.casting.sequence == e) then StartCast(e[e.index], e) end
        elseif cmd == "/cast" then
            StartCast(rest)
        elseif cmd == "/use" then
            M.used = (M.used or 0) + 1
        end
    end
end
function M.Press(key)
    key = key or "1"
    for _, mod in ipairs({ "SHIFT", "CTRL", "ALT" }) do if M.mods[mod] then key = mod .. "-" .. key end end
    local b = assert(M.named[bindings[key] or 0], "no binding for " .. key)
    b.secure = true
    b.pre(b)
    b.secure = false
    M.Run(b.attr.macrotext)
    if b.scripts.OnClick then b.scripts.OnClick(b) end
end
function M.Target(name)
    M.target = name
    for _, e in pairs(M.game.seq) do if e.reset:find("target") then e.index = 1 end end
    M.Fire("PLAYER_TARGET_CHANGED")
end
function M.Fight(seconds, gap)
    M.combat = true
    local stop = M.now + seconds
    while M.now < stop do M.Press(); M.Advance(M.now + (type(gap) == "function" and gap() or gap or 0.1)) end
    M.combat = false
    M.Fire("PLAYER_REGEN_ENABLED")
end
-- shortest gap, longest gap, number of casts
function M.Gaps(name)
    local last, short, long, n = nil, math.huge, 0, 0
    for _, c in ipairs(M.game.log) do
        if c.name == name then
            n = n + 1
            if last then short, long = math.min(short, c.at - last), math.max(long, c.at - last) end
            last = c.at
        end
    end
    return short, long, n
end
return M
