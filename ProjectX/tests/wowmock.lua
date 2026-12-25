-- Minimal WoW API stand-in for offline tests. It loads the addon files the
-- way the client does, records every texture and font string with its
-- resolved position, and can dump that layout for tools/render.py.
--
--   local mock = dofile("tests/wowmock.lua")
--   mock.load()                 -- runs the .toc files and fires PLAYER_LOGIN
--   mock.advance(seconds)       -- moves both clocks and runs OnUpdate
--   mock.click(region)          -- runs OnClick
local M = {}
local clock, wall = 1000, 1767000000 -- GetTime() and time()
M.printed = {}
M.sent = {}

local layerOrder = {BACKGROUND=1, BORDER=2, ARTWORK=3, OVERLAY=4, HIGHLIGHT=5}
local all, frames, serial = {}, {}, 0

local Region = {}
Region.__index = Region
local function new(kind, parent, layer)
    serial = serial + 1
    local r = setmetatable({_kind=kind, parent=parent, layer=layer or "ARTWORK",
        points={}, w=0, h=0, shown=true, alpha=1, scale=1, serial=serial,
        color={1,1,1,1}, coord={0,1,0,1}, scripts={}, events={}}, Region)
    if kind == "Frame" or kind == "Button" then
        r._lvl = parent and (parent._lvl or 0) + 1 or 0
        frames[#frames+1] = r
    end
    all[#all+1] = r
    return r
end
M.new = new
M.all = all

-- Finds a visible button by the text of one of its font strings.
function M.button(text, last)
    local found
    for _, r in ipairs(all) do
        if r._kind == "FontString" and r.text == text and r:IsVisible() then
            local p = r.parent
            while p and p._kind ~= "Button" do p = p.parent end
            if p and not last then return p end
            found = p or found
        end
    end
    if found then return found end
    error("no visible button labelled " .. tostring(text))
end
function M.press(text, last) M.click(M.button(text, last)) end

function Region:SetSize(w, h) self.w, self.h = w, h end
function Region:SetWidth(w) self.w = w end
function Region:SetHeight(h) self.h = h end
function Region:GetWidth() if #self.points > 1 or (self.points[1] and self.points[1][1] == "ALL") then local l, t, r = M.rect(self); return r - l end return self.w end
function Region:GetHeight() if #self.points > 1 or (self.points[1] and self.points[1][1] == "ALL") then local _, t, _, b = M.rect(self); return t - b end return self.h end
function Region:GetSize() return self.w, self.h end
function Region:ClearAllPoints() self.points = {} end
function Region:SetPoint(point, a, b, c, d)
    local rel, relPoint, x, y
    if type(a) == "table" then rel, relPoint, x, y = a, b, c, d
        if type(relPoint) == "number" then relPoint, x, y = point, b, c end
    elseif type(a) == "string" then rel, relPoint, x, y = _G[a], b, c, d
    else rel, relPoint, x, y = self.parent, point, a, b end
    self.points[#self.points+1] = {point, rel or self.parent, relPoint or point, x or 0, y or 0}
end
function Region:SetAllPoints(rel) self.points = {{"ALL", rel or self.parent}} end
function Region:Show() self.shown = true; if self.scripts.OnShow and self:IsVisible() then self.scripts.OnShow(self) end end
function Region:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Region:SetShown(v) if v then if not self.shown then self:Show() end else self:Hide() end end
function Region:IsShown() return self.shown end
function Region:IsVisible()
    local r = self
    while r do if not r.shown then return false end r = r.parent end
    return true
end
function Region:SetAlpha(a) self.alpha = a end
function Region:GetAlpha() return self.alpha end
function Region:SetScale(s) self.scale = s end
function Region:GetScale() return self.scale end
function Region:GetEffectiveScale() return self.scale end
function Region:GetParent() return self.parent end
function Region:SetParent(p) self.parent = p end
function Region:GetName() return self.name end

-- Textures
function Region:SetTexture(path) self.texture = path; self.solid = nil end
function Region:SetColorTexture(r, g, b, a) self.solid = {r, g, b, a or 1}; self.texture = nil end
function Region:SetTexCoord(a, b, c, d) self.coord = {a, b, c, d} end
function Region:SetVertexColor(r, g, b, a) self.color = {r, g, b, a or 1} end
function Region:SetBlendMode(m) self.blend = m end
function Region:SetMultiLine() end
function Region:SetDrawLayer(l) self.layer = l end
function Region:SetDesaturated() end
function Region:SetRotation(r) self.rotation = r end
function Region:SetClipsChildren(v) self.clips = v end
function Region:SetAutoFocus() end
function Region:SetMaxLetters() end
function Region:ClearFocus() end
function Region:SetFocus() end
function Region:HighlightText() end

-- Font strings
function Region:SetFont(font, size, flags) self.font, self.size, self.flags = font, size, flags; return true end
function Region:SetFontObject() end
function Region:SetText(t) self.text = t ~= nil and tostring(t) or "" end
function Region:GetText() return self.text end
function Region:SetTextColor(r, g, b, a) self.color = {r, g, b, a or 1} end
function Region:SetShadowOffset() end
function Region:SetShadowColor() end
function Region:SetWordWrap(v) self.wrap = v end
function Region:SetJustifyH(v) self.justifyH = v end
function Region:SetJustifyV(v) self.justifyV = v end
function Region:GetStringWidth() local t = (self.text or ""):gsub("|T.-|t", "* "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""); return #t * (self.size or 12) * 0.55 end
function Region:GetStringHeight() -- as many lines as the width needs
    local n, most = 0, self.w > 0 and self.w / ((self.size or 12) * 0.52) or 1e9
    for line in ((self.text or ""):gsub("|T.-|t", "* "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "\n"):gmatch("(.-)\n") do n = n + math.max(1, math.ceil(#line / most)) end
    return n * (self.size or 12) * 1.2
end
function Region:SetSpacing() end
function Region:SetMaxLines() end
function Region:SetNonSpaceWrap() end

-- Frames
function Region:CreateTexture(_, layer) return new("Texture", self, layer) end
function Region:CreateFontString(_, layer) local r = new("FontString", self, layer); r.size = 12; return r end
function Region:SetScript(name, fn) self.scripts[name] = fn end
function Region:GetScript(name) return self.scripts[name] end
function Region:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end fn(...) end
end
function Region:RegisterEvent(e) self.events[e] = true; return true end
function Region:UnregisterEvent(e) self.events[e] = nil end
function Region:UnregisterAllEvents() self.events = {} end
function Region:IsEventRegistered(e) return self.events[e] end
function Region:SetFrameStrata(s) self.strata = s end
function Region:SetFrameLevel(l) self._lvl = l end
function Region:GetFrameLevel() return self._lvl end
function Region:SetMovable() end
function Region:SetResizable() end
function Region:SetClampedToScreen() end
function Region:EnableMouse() end
function Region:EnableMouseWheel() end
function Region:EnableKeyboard() end
function Region:SetPropagateKeyboardInput(v) self.propagate = v end
function Region:RegisterForDrag() end
function Region:RegisterForClicks() end
function Region:StartMoving() end
function Region:StopMovingOrSizing() end
function Region:SetHighlightTexture() end
function Region:SetPushedTexture() end
function Region:SetNormalTexture() end
function Region:SetHitRectInsets() end
function Region:IsMouseOver() return false end
function Region:SetOwner(o) self.owner = o end
function Region:IsOwned(o) return self.owner == o end
function Region:AddLine() end
function Region:AddDoubleLine() end
function Region:GetPoint(i) local p = self.points[i or 1]; if p then return p[1], p[2], p[3], p[4], p[5] end end
function Region:GetCenter()
    local l, t, r, b = M.rect(self)
    return (l + r) / 2, (t + b) / 2
end

-- Layout in UIParent coordinates, origin bottom left, y up.
local function anchor(point, l, t, r, b)
    local x = point:find("LEFT") and l or point:find("RIGHT") and r or (l + r) / 2
    local y = point:find("TOP") and t or point:find("BOTTOM") and b or (t + b) / 2
    return x, y
end
-- Scale of everything inside the addon's window; the window's own is left out.
local function zoom(r)
    local k = 1
    while r and r.name ~= "ProjectXFrame" do k = k * (r.scale or 1); r = r.parent end
    return k
end
function M.rect(r)
    if r == M.UIParent then return 0, M.UIParent.h, M.UIParent.w, 0 end
    local p = r.points[1]
    if not p then return 0, 0, 0, 0 end
    if p[1] == "ALL" then return M.rect(p[2]) end
    -- Every anchor pins the edges its point names; the size fills the rest.
    local L, T, R, B
    local cx, cy
    local k = zoom(r)
    for _, q in ipairs(r.points) do
        local l, t, rr, b = M.rect(q[2])
        local ax, ay = anchor(q[3], l, t, rr, b)
        ax, ay = ax + q[4] * k, ay + q[5] * k
        local pt = q[1]
        if pt:find("LEFT") then L = ax elseif pt:find("RIGHT") then R = ax else cx = ax end
        if pt:find("TOP") then T = ay elseif pt:find("BOTTOM") then B = ay else cy = ay end
    end
    local w, h = r.w * k, r.h * k
    if r._kind == "FontString" then
        -- Unsized text is as big as its string, like in the client.
        if w == 0 then w = math.min(r:GetStringWidth(), 1e4) end
        if h == 0 then h = (r.size or 12) * 1.2 end
    end
    if not L and not R then L = cx - w / 2; R = cx + w / 2 end
    if not T and not B then T = cy + h / 2; B = cy - h / 2 end
    L = L or R - w; R = R or L + w
    T = T or B + h; B = B or T - h
    return L, T, R, B
end

local function level(r)
    if r._kind == "Frame" or r._kind == "Button" then return r._lvl or 0 end
    return r.parent and level(r.parent) or 0
end

-- The clip rectangle from the nearest ancestor that clips its children.
local function clipOf(r, rl, rt)
    local p = r.parent
    while p do
        if p.clips then
            local l, t, rr, b = M.rect(p)
            return l - rl, rt - t, rr - rl, rt - b
        end
        p = p.parent
    end
    return -1e4, -1e4, 1e4, 1e4
end

-- Writes one line per visible texture or font string, in drawing order,
-- relative to the top left of `root`, for tools/render.py.
function M.dump(root, file)
    local rl, rt = M.rect(root)
    local list = {}
    for _, r in ipairs(all) do
        if (r._kind == "Texture" or r._kind == "FontString") and r:IsVisible() then
            local under = r.parent
            while under and under ~= root do under = under.parent end
            if under == root then list[#list+1] = r end
        end
    end
    table.sort(list, function(a, b)
        local la, lb = level(a), level(b)
        if la ~= lb then return la < lb end
        local ya, yb = layerOrder[a.layer] or 3, layerOrder[b.layer] or 3
        if a._kind == "FontString" then ya = ya + .5 end
        if b._kind == "FontString" then yb = yb + .5 end
        if ya ~= yb then return ya < yb end
        return a.serial < b.serial
    end)
    local out = assert(io.open(file, "w"))
    for _, r in ipairs(list) do
        local l, t, rr, b = M.rect(r)
        local c = r.color
        local alpha = r.alpha
        local p = r.parent
        while p do alpha = alpha * p.alpha; p = p.parent end
        if r._kind == "Texture" and (r.texture or r.solid) then
            local tex = r.texture and tostring(r.texture):gsub("^.*\\", "") or "SOLID"
            if r.solid then c = {c[1]*r.solid[1], c[2]*r.solid[2], c[3]*r.solid[3], r.solid[4]} end
            local cl, ct, cr, cb = clipOf(r, rl, rt)
            out:write(string.format("T\t%s\t%.2f\t%.2f\t%.2f\t%.2f\t%.4f\t%.4f\t%.4f\t%.4f\t%.3f\t%.3f\t%.3f\t%.3f\t%.4f\t%.1f\t%.1f\t%.1f\t%.1f\t%s\n",
                tex, l - rl, rt - t, rr - l, t - b, r.coord[1], r.coord[2], r.coord[3], r.coord[4],
                c[1], c[2], c[3], (c[4] or 1) * alpha, r.rotation or 0, cl, ct, cr, cb, r.blend or "BLEND"))
        elseif r._kind == "FontString" and r.text and r.text ~= "" then
            out:write(string.format("F\t%s\t%.2f\t%.2f\t%.2f\t%.2f\t%.1f\t%.3f\t%.3f\t%.3f\t%.3f\t%s\t%s\t%s\t%s\n",
                r.text:gsub("\t", " "):gsub("\n", "\\n"), l - rl, rt - t, rr - l, t - b, (r.size or 12) * zoom(r),
                c[1], c[2], c[3], (c[4] or 1) * alpha, r.justifyH or "CENTER", r.justifyV or "MIDDLE", r.wrap and "wrap" or "",
                (r.flags or "OUTLINE") ~= "" and "outline" or "plain"))
        end
    end
    out:close()
end

-- Globals
_G.UIParent = new("Frame", nil)
UIParent.w, UIParent.h, UIParent.name = 1920, 1080, "UIParent"
M.UIParent = UIParent
_G.WorldFrame = UIParent
function _G.CreateFrame(kind, name, parent)
    local f = new(kind == "Button" and "Button" or "Frame", parent)
    if name then _G[name] = f; f.name = name end
    if kind == "GameTooltip" then f.tooltip = true end
    return f
end
_G.GameTooltip = CreateFrame("Frame", "GameTooltip", UIParent)
GameTooltip.lines = {}
function GameTooltip:GetUnit() return M.tipUnitName, M.tipUnit end
function GameTooltip:AddLine(text) self.lines[#self.lines + 1] = text end
_G.UISpecialFrames = {}
_G.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
_G.SlashCmdList = {}
_G.unpack = unpack
_G.GetTime = function() return clock end
_G.time = function() return math.floor(wall) end
_G.date = function(fmt, t) return os.date(fmt, math.floor(t or wall)) end
_G.GetCursorPosition = function() return M.cursorX or 0, M.cursorY or 0 end
_G.IsMouseButtonDown = function() return M.mouseDown end
_G.IsShiftKeyDown = function() return M.shift or false end
_G.IsModifierKeyDown = _G.IsShiftKeyDown
_G.InCombatLockdown = function() return M.combat or false end
_G.UnitAffectingCombat = function() return M.combat or false end
_G.IsInInstance = function() if M.instance then return true, (M.instance == true and "party" or M.instance) end return false, "none" end
_G.UnitIsAFK = function() return M.afk or false end
_G.IsResting = function() return M.resting or false end
_G.GetRealZoneText = function() return M.zoneName or "Elwynn Forest" end
_G.Ambiguate = function(n) return (n:gsub("%-.*$", "")) end
_G.IsInGroup = function(category) return (category == nil and M.group) or false end
_G.IsInRaid = function() return false end
_G.IsInGuild = function() return M.guild or false end
_G.LE_PARTY_CATEGORY_INSTANCE = 2
_G.UnitFullName = function() return "Tester", "Realm" end
_G.UnitName = function() return "Tester" end
_G.GetNormalizedRealmName = function() return "Realm" end
_G.print = function(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = tostring(select(i, ...)) end
    M.printed[#M.printed+1] = table.concat(t, " ")
end
_G.C_ChatInfo = {
    RegisterAddonMessagePrefix = function() return true end,
    IsAddonMessagePrefixRegistered = function() return true end,
    SendAddonMessage = function(prefix, text, channel) M.sent[#M.sent+1] = {prefix, text, channel}; return true end,
}
_G.C_Map = {GetBestMapForUnit = function() return M.map or 1429 end,
    GetMapInfo = function(id) return {mapID = id, mapType = 3, parentMapID = 1415} end}
_G.PlaySound = function() end
M.sounds = {}
_G.PlaySoundFile = function(p) local n = p:match("([^\\]+)%.ogg$"); M.sounds[n] = (M.sounds[n] or 0) + 1 end
_G.SOUNDKIT = setmetatable({}, {__index=function() return 0 end})
M.hooks = {}
_G.hooksecurefunc = function(name, fn) M.hooks[name] = fn end
_G.DoEmote = function(token) if M.hooks.DoEmote then M.hooks.DoEmote(token) end end
_G.UnitIsPlayer = function(u) return u == "mouseover" or u == "player" end
_G.Minimap = CreateFrame("Frame", "Minimap", UIParent)
Minimap:SetSize(140, 140); Minimap:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -20, -20)
-- Bags: M.bags[bag][slot] = {id, count}; one cursor item.
M.bags = {[0] = {}}
M.items = {[6291] = "Raw Brilliant Smallfish", [6522] = "Deviate Fish", [4536] = "Shiny Red Apple", [2589] = "Linen Cloth"}
M.deleted = 0
local cursor
_G.GetItemInfo = function(id)
    id = tonumber(tostring(id):match("item:(%d+)") or id)
    local n = M.items[id]
    if n then return n, "item:" .. id, M.quality or 1 end
end
_G.GetItemIcon = function() return 134002 end
_G.GetSpellInfo = function(id) if id == 433 then return "Food" end end
_G.GetItemSpell = function(id) if id == 4536 then return "Food", 433 end end
_G.C_Container = {
    GetContainerNumSlots = function(bag) return M.bags[bag] and 16 or 0 end,
    GetContainerItemInfo = function(bag, slot)
        local s = M.bags[bag] and M.bags[bag][slot]
        if s then return {itemID = s[1], stackCount = s[2], isLocked = s.locked or false, iconFileID = 134002} end
    end,
    SplitContainerItem = function(bag, slot, n)
        local s = M.bags[bag][slot]
        s[2] = s[2] - n
        cursor = {id = s[1], n = n}
    end,
    PickupContainerItem = function(bag, slot)
        local s = M.bags[bag][slot]
        cursor = {id = s[1], n = s[2], bag = bag, slot = slot}
        M.bags[bag][slot] = nil
    end,
}
function M.holdItem(id) cursor = {id = id, n = 1, fake = true} end
_G.GetCursorInfo = function() if cursor then return "item", cursor.id end end
_G.ClearCursor = function()
    if cursor and cursor.bag then M.bags[cursor.bag][cursor.slot] = {cursor.id, cursor.n}
    elseif cursor and not cursor.fake then
        for _, s in pairs(M.bags[0]) do if s[1] == cursor.id then s[2] = s[2] + cursor.n end end
    end
    cursor = nil
end
_G.DeleteCursorItem = function() if cursor then M.deleted = M.deleted + cursor.n end cursor = nil end
function M.bagCount(id)
    local n = 0
    for _, b in pairs(M.bags) do for _, s in pairs(b) do if s[1] == id then n = n + s[2] end end end
    return n
end
_G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
_G.tinsert, _G.tremove = table.insert, table.remove
_G.format = string.format

function M.fire(event, ...)
    for _, f in ipairs(frames) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

-- Runs OnUpdate on every visible frame in small steps.
function M.advance(seconds, step)
    step = step or 0.05
    local left = seconds
    while left > 1e-9 do
        local dt = math.min(step, left)
        clock, wall = clock + dt, wall + dt
        left = left - dt
        for _, f in ipairs(frames) do
            if f.scripts.OnUpdate and f:IsVisible() then f.scripts.OnUpdate(f, dt) end
        end
    end
    wall = math.floor(wall + 0.5)
end
-- Moves the wall clock only, as if the game had been closed.
function M.skip(seconds) wall = wall + seconds; clock = clock + 1 end
function M.setWall(t) wall = t end

function M.click(r, button)
    assert(r.scripts.OnClick, "no OnClick")
    r.scripts.OnClick(r, button or "LeftButton")
end
function M.slash(text) SlashCmdList.PROJECTX(text) end

function M.load(dir, saved, charSaved)
    dir = dir or "."
    _G.ProjectXDB = saved
    _G.ProjectXCharDB = charSaved
    local toc = assert(io.open(dir .. "/ProjectX.toc"))
    local ns = {}
    for line in toc:lines() do
        line = line:gsub("\r", "")
        if line:match("%.lua$") then
            local chunk = assert(loadfile(dir .. "/" .. line))
            chunk("ProjectX", ns)
        end
    end
    toc:close()
    M.ns = ns
    M.fire("ADDON_LOADED", "ProjectX")
    M.fire("PLAYER_LOGIN")
    M.fire("PLAYER_ENTERING_WORLD")
    return ns
end

return M
