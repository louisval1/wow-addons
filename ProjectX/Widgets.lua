-- Project X: small drawing helpers. Everything is placed in canvas pixels
-- from the top left of a 1536 x 1024 stage; the window scales the stage.
local ADDON, ns = ...
local W = {}
ns.W = W
W.WIDTH, W.HEIGHT = 1536, 1024

W.GOLD = {1, 0.82, 0.2}
W.CREAM = {0.93, 0.93, 0.9}
W.DIM = {0.72, 0.79, 0.93}
W.RED = {1, 0.45, 0.36}
W.GREEN = {0.55, 0.85, 0.4}
W.BLUE = {0.6, 0.8, 1}
W.RANK2, W.RANK3 = {0.5, 0.82, 1}, {0.9, 0.66, 1}

function W.Frame(parent, x, y, w, h, level, kind)
    local f = CreateFrame(kind or "Frame", nil, parent)
    f:SetSize(w, h)
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    if level then f:SetFrameLevel(level) end
    return f
end

function W.Tex(parent, name, x, y, w, h, layer, blend)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    if name then t:SetTexture(ns.PATH .. name) end
    if w then
        t:SetSize(w, h)
        t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    end
    if blend then t:SetBlendMode("ADD") end
    return t
end

function W.Solid(parent, x, y, w, h, r, g, b, a, layer)
    local t = W.Tex(parent, nil, x, y, w, h, layer or "BACKGROUND")
    t:SetColorTexture(r, g, b, a)
    return t
end

-- Moves something by its centre.
function W.Center(r, parent, x, y)
    r:ClearAllPoints()
    r:SetPoint("CENTER", parent, "TOPLEFT", x, -y)
end

function W.Text(parent, size, color, x, y, w, h, justify, flags)
    local t = parent:CreateFontString(nil, "OVERLAY")
    t:SetFont(STANDARD_TEXT_FONT, size, flags or "OUTLINE")
    local c = color or W.CREAM
    t:SetTextColor(c[1], c[2], c[3])
    t:SetShadowOffset(1, -1)
    t:SetShadowColor(0, 0, 0, 0.8)
    if w then
        t:SetSize(w, h or 0)
        t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        t:SetJustifyH(justify or "CENTER")
        t:SetJustifyV("MIDDLE")
        t:SetWordWrap(true)
    end
    return t
end

-- Big headings: the plain font, large, with a heavy outline.
function W.Title(parent, size, color, x, y, w, h, justify)
    return W.Text(parent, size, color, x, y, w, h, justify, "THICKOUTLINE")
end

function W.Button(parent, label, x, y, w, h, onClick, small)
    local b = W.Frame(parent, x, y, w, h, nil, "Button")
    b.bg = W.Tex(b, small and "button_small" or "button", 0, 0, w, h, "BACKGROUND")
    b.hot = W.Tex(b, "glow", -w * 0.1, -h * 0.4, w * 1.2, h * 1.8, "BORDER", true)
    b.hot:SetVertexColor(1, 0.8, 0.35, 0.6)
    b.hot:Hide()
    b.label = W.Text(b, small and 20 or 24, W.CREAM, 4, 0, w - 8, h)
    b.label:SetText(label)
    b.on = true
    b:SetScript("OnEnter", function(self)
        if self.on then self.hot:Show() end
        if self.enter then self.enter(self) end
    end)
    b:SetScript("OnLeave", function(self)
        self.hot:Hide()
        if self.leave then self.leave(self) end
    end)
    b:SetScript("OnClick", function(self)
        if not self.on then return end
        ns.Sound("click")
        onClick(self)
    end)
    function b:Label(t) self.label:SetText(t) end
    function b:Enable2(v)
        self.on = v
        if not small then self.bg:SetTexture(ns.PATH .. (v and "button" or "button_dim")) end
        self.label:SetAlpha(v and 1 or 0.45)
        if not v then self.hot:Hide() end
    end
    return b
end

-- A health or Break bar with an optional number on it.
function W.Bar(parent, x, y, w, h, color, size)
    local f = W.Frame(parent, x, y, w, h)
    W.Solid(f, -2, -2, w + 4, h + 4, 0.93, 0.91, 0.86, 1, "BACKGROUND")
    W.Solid(f, 0, 0, w, h, 0.08, 0.1, 0.22, 1, "BORDER")
    f.lag = W.Tex(f, "bar", 0, 0, w, h, "BORDER")
    f.lag:SetVertexColor(1, 0.9, 0.7, 0.8)
    f.fill = W.Tex(f, "bar", 0, 0, w, h, "ARTWORK")
    f.fill:SetVertexColor(color[1], color[2], color[3])
    f.num = W.Text(f, size or 15, {1, 1, 1}, 0, -2, w, h + 4)
    f.v, f.shownV = 1, 1
    local function put(t, v)
        if v <= 0.003 then t:Hide() else t:Show(); t:SetWidth(w * v) end
    end
    function f:Set(v, text, now)
        self.v = ns.Clamp(v, 0, 1)
        put(self.fill, self.v)
        if now or self.shownV < self.v then self.shownV = self.v; put(self.lag, self.v) end
        self.num:SetText(text or "")
    end
    function f:Tick(dt) -- the pale part drains after the hit
        if self.shownV > self.v then
            self.shownV = math.max(self.v, self.shownV - dt * 0.7)
            put(self.lag, self.shownV)
        end
    end
    return f
end

---------------------------------------------------------------------------
-- Cards, gear and small symbols, all cut from shared sheets
---------------------------------------------------------------------------
W.CARD_ORDER = {}
for _, id in ipairs(ns.Data.HERO_ORDER) do -- the order of tools/art.py
    local h, seen = ns.Data.HEROES[id], {}
    for _, l in ipairs({h.deck, h.pool}) do
        for _, c in ipairs(l) do if not seen[c] then seen[c] = true; W.CARD_ORDER[#W.CARD_ORDER + 1] = c end end
    end
end
local AT, ITEM_AT, ICON_AT = {}, {}, {}
for i, id in ipairs(W.CARD_ORDER) do AT[id] = i - 1 end
for i, id in ipairs(ns.Data.ITEM_ORDER) do ITEM_AT[id] = i - 1 end
for i, id in ipairs({"phys", "fire", "frost", "nature", "shadow", "guard", "power", "wait", "health", "gold", "forge", "train"}) do ICON_AT[id] = i - 1 end

-- top and low cut a strip out of the picture (0 to 1 down its height)
function W.CardArt(t, id, top, low)
    local i = AT[id]
    local l, y = i % 5 * 400, math.floor(i / 5) * 256
    t:SetTexCoord((l + 2) / 2048, (l + 382) / 2048, (y + (top and top * 256 or 9)) / 2048, (y + (low and low * 256 or 247)) / 2048)
end
function W.SetIcon(t, id)
    local i = ICON_AT[id]
    t:SetTexCoord(i % 4 / 4, (i % 4 + 1) / 4, math.floor(i / 4) / 4, (math.floor(i / 4) + 1) / 4)
end
function W.Icon(parent, id, x, y, size, layer)
    local t = W.Tex(parent, "icons", x, y, size, size, layer)
    W.SetIcon(t, id)
    return t
end

-- A gear picture with a rim in the colour of its quality.
function W.Item(parent, x, y, size, kind)
    local f = W.Frame(parent, x, y, size, size, nil, kind or "Frame")
    f.rim = W.Solid(f, -3, -3, size + 6, size + 6, 1, 1, 1, 1, "BACKGROUND")
    W.Solid(f, 0, 0, size, size, 0.06, 0.07, 0.09, 1, "BORDER")
    f.pic = W.Tex(f, "gear", 0, 0, size, size, "ARTWORK")
    f.up = W.Text(f, 18, {1, 1, 1}, 0, size - 24, size - 4, 22, "RIGHT")
    function f:Set(it)
        self.it = it
        self.pic:SetShown(it ~= nil and it ~= false)
        self.up:SetText(it and it.up > 0 and "+" .. it.up or "")
        if not it then self.rim:SetColorTexture(0.25, 0.28, 0.32, 1); return end
        local c = ns.Data.QUALITY[it.q].color
        self.rim:SetColorTexture(c[1], c[2], c[3], 1)
        local i = ITEM_AT[it.id]
        self.pic:SetTexCoord(i % 8 / 8, (i % 8 + 1) / 8, math.floor(i / 8) / 4, (math.floor(i / 8) + 1) / 4)
    end
    return f
end

W.CARD_W, W.CARD_H = 206, 286
function W.Card(parent)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(W.CARD_W, W.CARD_H)
    c.glow = W.Tex(c, "glow", -60, -60, W.CARD_W + 120, W.CARD_H + 120, "BACKGROUND", true)
    c.glow:SetVertexColor(1, 0.85, 0.35, 0.95)
    c.glow:Hide()
    c.bg = W.Tex(c, "card", 0, 0, W.CARD_W, W.CARD_H, "BORDER")
    c.art = W.Tex(c, "cards", 11, 11, 184, 118, "ARTWORK")
    c.edge = W.Solid(c, 11, 129, 184, 4, 0.4, 0.44, 0.5, 1, "ARTWORK")
    c.name = W.Text(c, 19, W.CREAM, 6, 136, W.CARD_W - 12, 28)
    c.body = W.Text(c, 17, W.CREAM, 12, 168, W.CARD_W - 24, 84, "CENTER", "")
    c.body:SetJustifyV("TOP")
    c.rank = W.Text(c, 14, W.DIM, 12, 256, W.CARD_W - 24, 18, "CENTER", "")
    c.coin = W.Tex(c, "cost", -12, -12, 50, 50, "OVERLAY")
    c.cost = W.Text(c, 27, {1, 1, 1}, -12, -13, 50, 50)
    -- text: the finished description; note: replaces the rank line
    function c:Set(id, rank, text, note)
        local d = ns.Data.CARDS[id]
        self.id = id
        W.CardArt(self.art, id)
        self.name:SetText(d.name)
        self.body:SetText(text)
        self.cost:SetText(d.cost)
        self.rank:SetText(note or "Rank " .. rank .. (d.once and "  -  once per fight" or ""))
        local e = d.school and ns.Data.SCHOOLS[d.school].color or {0.5, 0.58, 0.7}
        self.edge:SetColorTexture(e[1], e[2], e[3], 1)
        self.name:SetTextColor(unpack((rank or 1) == 3 and W.RANK3 or rank == 2 and W.RANK2 or W.CREAM))
    end
    return c
end

---------------------------------------------------------------------------
-- Painted figures: eight frames (idle 1-3, hurt, wind-up, swing, hit, recover)
---------------------------------------------------------------------------
W.TALL = {krugga = 370, selwyn = 385, tazji = 360, gnoll = 300, spinner = 225, goblin = 230, wight = 345, hexer = 345, golem = 385, ogre = 400, skarn = 440, wyrm = 450}
-- how tall each first frame is in its 512 cell, as tools/art.py prints it
local FILL = {spinner = 270, golem = 328, goblin = 389, skarn = 370, wyrm = 325}
local FOOT = 490 / 512
local IDLE = {0, 1, 2, 1}

function W.Figure(parent)
    local f = {x = 0, y = 0, dx = 0, dy = 0, t = 0, alpha = 1, want = 1, flash = 0, shake = 0}
    f.shadow = W.Tex(parent, "shadow", 0, 0, 200, 40, "BACKGROUND")
    f.shadow:SetVertexColor(0, 0, 0, 0.6)
    f.tex = W.Tex(parent, nil, 0, 0, 100, 100, "ARTWORK")
    f.lit = W.Tex(parent, nil, 0, 0, 100, 100, "OVERLAY", true) -- the same frame again, added, as a flash
    f.lit:Hide()

    function f:Set(id, x, y, side, k)
        self.id, self.x, self.y, self.side = id, x, y, side
        self.size = W.TALL[id] / (FILL[id] or 400) * 512 * (k or 1)
        self.t = (x * 0.013) % 3
        self.pose, self.dx, self.dy, self.shake, self.flash = nil, 0, 0, 0, 0
        for _, t in ipairs({self.tex, self.lit}) do t:SetTexture(ns.PATH .. "fig_" .. id) end
        self.shadow:SetSize(self.size * 0.55, self.size * 0.09)
        self:Tick(0)
    end
    function f:Show(v)
        self.on = v
        self.tex:SetShown(v); self.shadow:SetShown(v)
        if not v then self.lit:Hide() end
    end
    -- list of {frame, seconds, forward offset}
    function f:Play(list) self.pose = {list = list, i = 1, t = 0} end
    function f:Attack(speed)
        local k = 1 / (speed or 1)
        self:Play({{4, 0.22 * k, -14}, {5, 0.09 * k, 70}, {6, 0.24 * k, 95}, {7, 0.2 * k, 30}})
    end
    function f:Cast(speed)
        local k = 1 / (speed or 1)
        self:Play({{4, 0.3 * k, 0, 10}, {7, 0.25 * k, 0, 4}})
    end
    function f:Hurt(speed)
        self.flash, self.shake = 1, 1
        self:Play({{3, 0.32 / (speed or 1), -26}})
    end
    function f:Frame(n)
        if n == self.frame and self.shownId == self.id then return end
        self.frame, self.shownId = n, self.id
        local c, r = n % 4, math.floor(n / 4)
        self.tex:SetTexCoord(c / 4, (c + 1) / 4, r / 2, (r + 1) / 2)
        self.lit:SetTexCoord(c / 4, (c + 1) / 4, r / 2, (r + 1) / 2)
    end
    function f:Tick(dt)
        if not self.id then return end
        self.t = self.t + dt
        local gx, gy, n = 0, 0
        local p = self.pose
        if p then
            p.t = p.t + dt
            while p.list[p.i] and p.t > p.list[p.i][2] do p.t = p.t - p.list[p.i][2]; p.i = p.i + 1 end
            local s = p.list[p.i]
            if s then n, gx, gy = s[1], s[3] * self.side, s[4] or 0 else self.pose = nil end
        end
        if not n then n = IDLE[math.floor(self.t * 3.2) % 4 + 1] end
        local e = math.min(1, dt * 18)
        self.dx, self.dy = self.dx + (gx - self.dx) * e, self.dy + (gy - self.dy) * e
        self:Frame(n)
        local breath = 1 + math.sin(self.t * 2.1) * 0.006
        self.shake = math.max(0, self.shake - dt * 3)
        self.flash = math.max(0, self.flash - dt * 4)
        self.alpha = self.alpha + (self.want - self.alpha) * math.min(1, dt * 5)
        local s = self.size
        local x = self.x + self.dx + math.sin(self.t * 70) * 7 * self.shake
        for _, t in ipairs({self.tex, self.lit}) do
            t:ClearAllPoints()
            t:SetSize(s, s * breath)
            t:SetPoint("BOTTOM", parent, "TOPLEFT", x, -(self.y - self.dy) - s * (1 - FOOT))
        end
        self.tex:SetAlpha(self.alpha)
        self.shadow:SetAlpha(self.alpha * 0.8)
        W.Center(self.shadow, parent, self.x + self.dx, self.y - 4)
        self.lit:SetShown(self.on and self.flash > 0.02)
        self.lit:SetAlpha(self.flash * 0.8 * self.alpha)
    end
    return f
end
