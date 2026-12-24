-- Project X: small drawing helpers. Everything is placed in canvas pixels
-- from the top left of a 1536 x 1024 stage; the window scales the stage.
local ADDON, ns = ...
local W = {}
ns.W = W
W.WIDTH, W.HEIGHT = 1536, 1024

W.GOLD = {1, 0.82, 0.2}
W.EPIC = {0.78, 0.5, 1}
W.CREAM = {0.93, 0.93, 0.9}
W.DIM = {0.8, 0.77, 0.68}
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

-- TRILINEAR makes the client use the smaller copies stored in each picture.
-- Without it, big pictures drawn small come out jagged.
function W.Pic(t, name)
    t:SetTexture(ns.PATH .. name, "CLAMP", "CLAMP", "TRILINEAR")
end

function W.Tex(parent, name, x, y, w, h, layer, blend)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    if name then W.Pic(t, name) end
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false); t:SetTexelSnappingBias(0) end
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

-- Small writing is drawn a step larger than asked, so it stays easy to read.
function W.Font(t, size, flags)
    t.asked, t.flags = size, flags or "OUTLINE"
    t:SetFont(STANDARD_TEXT_FONT, size <= 19 and size + 4 or math.max(size, 23), t.flags)
end
-- How wide the longest line of a text is when nothing cuts it.
function W.Wide(t)
    local text, most = t:GetText() or "", 0
    local lines = text:find("\n") and text or nil
    for line in (text .. "\n"):gmatch("(.-)\n") do
        if lines then t:SetText(line) end
        most = math.max(most, t.GetUnboundedStringWidth and t:GetUnboundedStringWidth() or t:GetStringWidth())
    end
    if lines then t:SetText(text) end
    return most
end
-- Steps the writing down until its longest line fits, instead of ending in dots.
function W.Fit(t, width)
    local size = t.asked <= 19 and t.asked + 4 or math.max(t.asked, 23)
    t:SetFont(STANDARD_TEXT_FONT, size, t.flags)
    while size > 12 and W.Wide(t) > width do
        size = size - 1
        t:SetFont(STANDARD_TEXT_FONT, size, t.flags)
    end
end
function W.Text(parent, size, color, x, y, w, h, justify, flags)
    local t = parent:CreateFontString(nil, "OVERLAY")
    local c = color or W.CREAM
    -- an outline fills in small letters; the white numbers lie on pictures and need it
    W.Font(t, size, flags or size < 20 and c[3] < 1 and "" or nil)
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

-- A framed panel that fills its frame, put together from nine pieces so that the
-- painted corners keep their shape at every size.
function W.Panel(f, corner, layer)
    local c = corner or 26
    local cut = {0, 90 / 512, 422 / 512, 1}
    local under = W.Solid(f, 0, 0, 1, 1, 0.008, 0.075, 0.09, 1, layer) -- so no hairline can show between two pieces
    under:ClearAllPoints(); under:SetPoint("TOPLEFT", f, "TOPLEFT", 5, -5); under:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -5, 5)
    under:SetDrawLayer(layer or "BACKGROUND", -8)
    local at = {{"TOPLEFT", "TOP", "TOPRIGHT"}, {"LEFT", "CENTER", "RIGHT"}, {"BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT"}}
    for row = 1, 3 do
        for col = 1, 3 do
            local t = W.Tex(f, "panel9", nil, nil, nil, nil, layer or "BACKGROUND")
            t:SetTexCoord(cut[col], cut[col + 1], cut[row], cut[row + 1])
            if row ~= 2 and col ~= 2 then
                t:SetSize(c, c); t:SetPoint(at[row][col], f, at[row][col], 0, 0)
            else
                t:SetPoint("TOPLEFT", f, "TOPLEFT", col == 1 and 0 or c, row == 1 and 0 or -c)
                if col == 3 then t:ClearAllPoints(); t:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -c); t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, c); t:SetWidth(c)
                elseif col == 1 then t:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, c); t:SetWidth(c)
                elseif row == 3 then t:ClearAllPoints(); t:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", c, 0); t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -c, 0); t:SetHeight(c)
                elseif row == 1 then t:SetPoint("TOPRIGHT", f, "TOPRIGHT", -c, 0); t:SetHeight(c)
                else t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -c, c) end
            end
        end
    end
end
-- Four thin lines around a frame; :SetShown and a colour of their own.
function W.Edge(f, out, thick, c, layer)
    local e = {}
    for i, p in ipairs({{"TOPLEFT", "TOPRIGHT"}, {"BOTTOMLEFT", "BOTTOMRIGHT"}, {"TOPLEFT", "BOTTOMLEFT"}, {"TOPRIGHT", "BOTTOMRIGHT"}}) do
        local t = f:CreateTexture(nil, layer or "OVERLAY")
        t:SetColorTexture(c[1], c[2], c[3], 1)
        for _, q in ipairs(p) do t:SetPoint(q, f, q, q:find("LEFT") and -out or out, q:find("TOP") and out or -out) end
        if i <= 2 then t:SetHeight(thick) else t:SetWidth(thick) end
        e[i] = t
    end
    function e:SetShown(v) for _, t in ipairs(self) do t:SetShown(v) end end
    return e
end

function W.Button(parent, label, x, y, w, h, onClick, small)
    local b = W.Frame(parent, x, y, w, h, nil, "Button")
    b.bg = W.Tex(b, small and "button_small" or "button", 0, 0, w, h, "BACKGROUND")
    b.hot = W.Tex(b, "glow", -w * 0.1, -h * 0.4, w * 1.2, h * 1.8, "BORDER", true)
    b.hot:SetVertexColor(1, 0.8, 0.35, 0.6)
    b.hot:Hide()
    b.label = W.Text(b, small and 20 or 24, W.CREAM, 2, 0, w - 4, h)
    b.label:SetText(label); W.Fit(b.label, w - 6)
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
    function b:Label(t) self.label:SetText(t); W.Fit(self.label, w - 6) end
    function b:Enable2(v)
        self.on = v
        if not small then W.Pic(self.bg, v and "button" or "button_dim") end
        self.label:SetAlpha(v and 1 or 0.78)
        if not v then self.hot:Hide() end
    end
    return b
end

-- A health or Break bar with an optional number on it.
function W.Bar(parent, x, y, w, h, color, size)
    local f = W.Frame(parent, x, y, w, h)
    W.Solid(f, -2, -2, w + 4, h + 4, 0.36, 0.3, 0.2, 1, "BACKGROUND")
    W.Solid(f, 0, 0, w, h, 0.07, 0.06, 0.06, 1, "BORDER")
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
    f.cut = W.Solid(f, 0, 0, w, h, 1, 1, 1, 1, "ARTWORK"); f.cut:SetDrawLayer("ARTWORK", 2)
    f.cut:Hide()
    function f:Forecast(v) -- the part about to be lost blinks; nil clears it
        self.fore = v
        self.cut:SetShown(v ~= nil and self.v - v > 0.003)
        if v and self.v > v then
            self.cut:ClearAllPoints(); self.cut:SetPoint("TOPLEFT", self, "TOPLEFT", w * v, 0)
            self.cut:SetWidth(w * (self.v - v))
        end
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
W.CARD_ORDER, W.MORE_ORDER = {}, {}
local AT, SHEET, ITEM_AT, ICON_AT = {}, {}, {}, {}
for n, id in ipairs(ns.Data.HERO_ORDER) do -- the order of tools/art.py
    local h, seen, own = ns.Data.HEROES[id], {}, {}
    local first = n <= ns.Data.FIRST_HEROES
    for _, l in ipairs({h.deck, h.pool}) do
        for _, c in ipairs(l) do if not seen[c] then seen[c] = true; table.insert(first and W.CARD_ORDER or own, c) end end
    end
    for _, c in ipairs(h.more) do table.insert(first and W.MORE_ORDER or own, c) end
    for i, c in ipairs(own) do AT[c], SHEET[c] = i - 1, "cards_" .. id end -- a later hero: all 24 on one sheet
    for k, a in ipairs(h.actions) do
        if first then AT[a], SHEET[a] = (n - 1) * 2 + k - 1, "actions"
        else AT[a], SHEET[a] = (n - ns.Data.FIRST_HEROES - 1) * 2 + k - 1, "actions2" end
    end
end
for i, id in ipairs(W.CARD_ORDER) do AT[id], SHEET[id] = i - 1, "cards" end
for i, id in ipairs(W.MORE_ORDER) do AT[id], SHEET[id] = i - 1, "cards2" end
for i, id in ipairs(ns.Data.ITEM_ORDER) do ITEM_AT[id] = i - 1 end
for i, id in ipairs({"phys", "fire", "frost", "nature", "shadow", "guard", "power", "wait", "health", "gold", "forge", "train", "armor", "oil", "book", "page"}) do ICON_AT[id] = i - 1 end

-- top and low cut a strip out of the picture (0 to 1 down its height)
function W.CardArt(t, id, top, low)
    local i, wide, tall = AT[id], 5, 2048
    if SHEET[id] == "actions" or SHEET[id] == "actions2" then tall = 1024 end -- the same cells on a sheet half as high
    W.Pic(t, SHEET[id])
    local l, y = i % wide * 400, math.floor(i / wide) * 256
    t:SetTexCoord((l + 2) / 2048, (l + 382) / 2048, (y + (top and top * 256 or 9)) / tall, (y + (low and low * 256 or 247)) / tall)
end
function W.SetIcon(t, id)
    local i = ICON_AT[id]
    local l, y = i % 4 / 4, math.floor(i / 4) / 4
    t:SetTexCoord(l + 0.004, l + 0.246, y + 0.004, y + 0.246)
end
-- The symbols on the small buttons at the top right.
W.SIGNS = {speed1 = 0, speed2 = 1, speed3 = 2, sound = 3, mute = 4, motion = 5, still = 6, help = 7, close = 8, menu = 9}
function W.SetSign(t, id)
    local i = W.SIGNS[id]
    local l, y = i % 4 / 4, math.floor(i / 4) / 4
    t:SetTexCoord(l, l + 0.25, y, y + 0.25)
end
W.TINT = {bleed = {1, 0.45, 0.4}, weak = {0.6, 0.8, 1}, light = {1, 0.95, 0.6}} -- two that share a picture with something else
-- The same picture inside a line of text.
function W.Glyph(id, tint)
    local i, c = ICON_AT[id], tint or {1, 1, 1}
    local l, y = i % 4 * 64, math.floor(i / 4) * 64
    return string.format("|TInterface\\AddOns\\ProjectX\\Media\\icons:20:20:0:0:256:256:%d:%d:%d:%d:%d:%d:%d|t ", l + 1, l + 63, y + 1, y + 63, c[1] * 255, c[2] * 255, c[3] * 255)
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
    W.Solid(f, 0, 0, size, size, 0.07, 0.06, 0.05, 1, "BORDER")
    f.pic = W.Tex(f, "gear", 0, 0, size, size, "ARTWORK")
    f.up = W.Text(f, 18, {1, 1, 1}, 0, size - 24, size - 4, 22, "RIGHT")
    function f:Set(it)
        self.it = it
        self.pic:SetShown(it ~= nil and it ~= false)
        self.up:SetText(it and it.up > 0 and "+" .. it.up or "")
        if not it then self.rim:SetColorTexture(0.32, 0.26, 0.18, 1); return end
        local c = ns.Data.QUALITY[it.q].color
        self.rim:SetColorTexture(c[1], c[2], c[3], 1)
        local i = ITEM_AT[it.id]
        -- a hair inside the cell, so the neighbours don't show at the edge
        local l, y = i % 8 / 8, math.floor(i / 8) / 4
        self.pic:SetTexCoord(l + 0.003, l + 0.122, y + 0.006, y + 0.244)
    end
    return f
end

-- How long an ability is around, for its rank line.
function W.Kept(d) return d.once and ", one use" or d.last and ", lasting" or "" end
-- The words an ability uses, explained beside it: {what to look for, name, meaning}.
local WORDS = {
    {"once", "One use", "Gone for the rest of the fight once used. It is back for the next fight."},
    {"last", "Lasting", "Stays in play and works until the fight is over."},
    {"hold", "Stays in hand", "It is not discarded when your turn ends."},
    {"x", "Cost X", "Uses all the Energy you have left, at least 1."},
    {"Guard", "Guard", "Stops that much damage until your next turn. It does not stop Poison."},
    {"Bleed", "Bleed", "Damage each turn, half as much again when the monster attacks. Falls by 1 each turn."},
    {"Burn", "Burn", "Fire damage each turn. Falls by 1 each turn."},
    {"Poison", "Poison", "Nature damage each turn. Falls by 1 each turn, but not while the monster is weakened."},
    {"Chill", "Chill", "At 2 the monster freezes and loses its move. Champions and bosses need 3."},
    {"[Ss]tun", "Stun", "The monster loses its next move, then can't be stunned or chilled for 2 turns."},
    {"[Ww]eaken", "Weakened", "Its hits do a quarter less."},
    {"[Mm]ark", "Marked", "Every hit on it does that much more, for the whole fight."},
    {"[Ii]dol", "Idol", "Stands beside you for the whole fight and acts each turn. Woken, it acts at once: Storm and Thorn Idols then strike a random monster."},
    {"Light", "Light", "Gathered by some abilities and spent by others. You keep it for the whole fight, 10 at most."},
    {"Wild", "Wild", "Your abilities' hits do 2 more, half that for many small hits, until something turns you Calm. You start each fight Calm."},
    {"Power", "Power", "Added to every hit. Twice for an ability that costs 2 and is aimed at one monster, half for many small hits."},
}
-- What the symbols of the hero's numbers stand for.
function W.StatLines()
    GameTooltip:AddLine(W.Glyph("power") .. "Power: added to every hit you deal", 1, 1, 1)
    GameTooltip:AddLine(W.Glyph("armor") .. "Armor: taken off each Physical hit on you", 1, 1, 1)
    for _, k in ipairs(ns.Data.RESISTS) do GameTooltip:AddLine(W.Glyph(k) .. ns.Data.STAT_NAMES[k] .. ": taken off each " .. ns.Data.SCHOOLS[k].name .. " hit on you", 1, 1, 1) end
    GameTooltip:AddLine("Never more than half of a hit.", 0.6, 0.9, 1)
end
local FLAG = {once = true, last = true, hold = true, x = true} -- the rest is looked for in the text
function W.Explain(card)
    local d, any = ns.Data.CARDS[card.id], false
    if not d then return end
    GameTooltip:SetOwner(card, "ANCHOR_TOP", 0, 40)
    for _, x in ipairs(WORDS) do
        if d[x[1]] or x[1] == "Power" and ns.Data.Share(card.id) == 2 or not FLAG[x[1]] and d.text:find(x[1]) then
            any = true
            GameTooltip:AddLine(x[2])
            GameTooltip:AddLine(x[3], 1, 1, 1, true)
        end
    end
    if d.share == 1 and d.aim and d.cost >= 2 then any = true; GameTooltip:AddLine("Power"); GameTooltip:AddLine("Added once, not twice, although it costs 2.", 1, 1, 1, true) end
    if any then GameTooltip:Show() else GameTooltip:Hide() end
end

W.CARD_W, W.CARD_H = 198, 286
function W.Card(parent)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(W.CARD_W, W.CARD_H)
    c.glow = W.Tex(c, "glow", -60, -60, W.CARD_W + 120, W.CARD_H + 120, "BACKGROUND", true)
    c.glow:SetVertexColor(1, 0.85, 0.35, 0.95)
    c.glow:Hide()
    c.bg = W.Tex(c, "card", 0, 0, W.CARD_W, W.CARD_H, "BORDER")
    c.art = W.Tex(c, "cards", 11, 11, 176, 100, "ARTWORK")
    c.edge = W.Solid(c, 11, 111, 176, 4, 0.4, 0.44, 0.5, 1, "ARTWORK")
    c.name = W.Text(c, 19, W.CREAM, 6, 116, W.CARD_W - 12, 28)
    c.body = W.Text(c, 17, W.CREAM, 13, 145, W.CARD_W - 26, 106, "CENTER", "")
    c.body:SetJustifyV("TOP")
    c.rank = W.Text(c, 14, W.DIM, 12, 252, W.CARD_W - 24, 20, "CENTER", "")
    c.kind = W.Tex(c, "icons", W.CARD_W - 47, 74, 40, 40, "OVERLAY") -- the kind of damage
    c.rim = W.Edge(c, 3, 3, W.GOLD); c.rim:SetShown(false)
    function c:Hot(v) self.glow:SetShown(v); self.rim:SetShown(v) end
    c.coin = W.Tex(c, "cost", -12, -12, 50, 50, "OVERLAY")
    c.cost = W.Text(c, 27, {1, 1, 1}, -12, -13, 50, 50)
    -- strip: the width that is not covered by the next card, or nil
    function c:Narrow(strip)
        if not self.id or self.strip == strip and self.laid == self.body:GetText() then return end
        self.strip, self.laid = strip, self.body:GetText()
        local d = ns.Data.CARDS[self.id]
        local function lay(t, x, y, wide, h) t:ClearAllPoints(); t:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y); t:SetSize(wide, h) end
        lay(self.name, strip and 9 or 6, 116, strip and strip - 14 or W.CARD_W - 12, 28)
        lay(self.body, strip and 10 or 13, 145, strip and strip - 14 or W.CARD_W - 26, 106)
        lay(self.rank, strip and 10 or 12, 252, strip and strip - 14 or W.CARD_W - 24, 20)
        lay(self.kind, strip and strip - 41 or W.CARD_W - 47, 74, 40, 40)
        self:Fonts()
    end
    function c:Fonts()
        local d, n = ns.Data.CARDS[self.id], #(self.body:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        if self.strip then
            W.Font(self.name, #d.name > 13 and 11 or #d.name > 10 and 12 or 15); W.Font(self.body, n > 75 and 11 or n > 40 and 12 or 14, ""); W.Font(self.rank, 11, "")
            self.rank:SetText(d.once and "One use" or d.last and "Lasting" or n > 55 and "" or self.line) -- a long text needs the room
            if n > 55 then W.Font(self.body, 10, "") end
            if not d.name:find(" ") then W.Fit(self.name, self.strip - 14) end
        else
            W.Font(self.name, #d.name > 17 and 12 or #d.name > 14 and 15 or 19); W.Font(self.body, n > 50 and 14 or 17, "")
            W.Fit(self.name, W.CARD_W - 14)
            self.rank:SetText(self.line)
            local last = #(self.rank:GetText() or "")
            W.Font(self.rank, last > 22 and 11 or last > 20 and 12 or 14, "")
        end
    end
    -- text: the finished description; note: replaces the rank line
    function c:Set(id, rank, text, note)
        local d = ns.Data.CARDS[id]
        self.id = id
        W.CardArt(self.art, id, 0.07, 0.86)
        self.name:SetText(d.name)
        self.body:SetText(text)
        self.cost:SetText(d.x and "X" or ns.Engine.Price(id, rank))
        self.kind:SetShown(d.school ~= nil)
        if d.school then W.SetIcon(self.kind, d.school) end
        local last = (note or "Rank " .. rank) .. W.Kept(d)
        self.line = last
        self:Fonts()
        local e = d.school and ns.Data.SCHOOLS[d.school].color or {0.5, 0.58, 0.7}
        self.edge:SetColorTexture(e[1], e[2], e[3], 1)
        self.name:SetTextColor(unpack((rank or 1) == 3 and W.RANK3 or rank == 2 and W.RANK2 or W.CREAM))
    end
    return c
end

---------------------------------------------------------------------------
-- Painted figures: sixteen frames, trimmed and packed by tools/art.py, that
-- were drawn in cells of 512.
--   first eight: 0-2 idle, 3 hurt, 4 guard, 5 gather, 6 release, 7 victory (enemies: 4 wind-up, 5 swing, 6 hit, 7 recover)
--   the attack: 8 ready, 9 wind-up, 10 full wind-up, 11 swing, 12 through, 13 impact, 14 follow-through, 15 recover
-- Worn gear lies over them, piece by piece, as cut by tools/art.py.
---------------------------------------------------------------------------
W.TALL = {krugga = 370, selwyn = 385, tazji = 360, gnoll = 300, spinner = 225, goblin = 230, wight = 345, hexer = 345, golem = 385, ogre = 400, gate = 440, kiln = 420, heron = 450, bell = 390,
    stalker = 345, shaman = 330, treant = 400, hydra = 440, orrun = 385, maelis = 365, dorrin = 300, fenna = 375}
local FOOT = 490 / 512
local IDLE = {0, 1, 2, 1}
local WORN = {"body", "boots", "chest", "trinket", "helm", "weapon"} -- drawn in this order

-- Shows one frame, {width, height, place in its cell (2), place in its picture (2), picture}.
local function cut(t, q)
    local s = ns.SHEETS[q[7]]
    if t.sheet ~= q[7] then t.sheet = q[7]; W.Pic(t, q[7]) end
    t:SetTexCoord(q[5] / s[1], (q[5] + q[1]) / s[1], q[6] / s[2], (q[6] + q[2]) / s[2])
end
function W.Figure(parent)
    local f = {x = 0, y = 0, dx = 0, dy = 0, t = 0, alpha = 1, want = 1, flash = 0, shake = 0, squash = 0, trail = 0, gear = {}}
    f.level = parent:GetFrameLevel()
    f.shadow = W.Tex(parent, "shadow", 0, 0, 200, 40, "BACKGROUND")
    f.shadow:SetVertexColor(0.04, 0.02, 0.08, 1)
    f.contact = W.Tex(parent, "shadow", 0, 0, 200, 40, "BACKGROUND") -- the dark spot right under the feet
    f.contact:SetVertexColor(0.04, 0.02, 0.08, 1)
    f.ghosts = {}
    for i = 1, 3 do -- what a fast move leaves behind
        f.ghosts[i] = W.Tex(parent, nil, 0, 0, 100, 100, "BORDER", true)
        f.ghosts[i]:SetVertexColor(0.45, 0.65, 1)
        f.ghosts[i]:Hide()
    end
    local function pair(k) -- a texture, and the same again added to it as a flash
        local p = {W.Tex(parent, nil, 0, 0, 100, 100, "ARTWORK"), W.Tex(parent, nil, 0, 0, 100, 100, "OVERLAY", true)}
        for _, t in ipairs(p) do t:SetDrawLayer(t == p[1] and "ARTWORK" or "OVERLAY", k); t:Hide() end
        return p
    end
    f.pieces, f.ready = {}, {}
    for i, slot in ipairs(WORN) do f.pieces[slot] = pair(i - 1) end

    function f:Set(id, x, y, side, k)
        self.id, self.x, self.y, self.side = id, x, y, side
        self.size = W.TALL[id] / ns.FILL[id] * 512 * (k or 1)
        self.t = (x * 0.013) % 3
        self.pose, self.dx, self.dy, self.shake, self.flash, self.squash, self.trail = nil, 0, 0, 0, 0, 0, 0
        self.gear, self.look = {}, id
        self:Tint(1, 1, 1)
        self:Sheets()
        self.shadow:SetSize(self.size * 0.78, self.size * 0.17)
        self.contact:SetSize(self.size * 0.5, self.size * 0.085)
        for _, g in ipairs(self.ghosts) do g:Hide() end
        self:Tick(0)
    end
    function f:Tint(r, g, b) for _, p in pairs(self.pieces) do p[1]:SetVertexColor(r, g, b) end end
    function f:Sheets()
        self.gear.body = ns.LOOKS[self.look]
        self.frame = nil
        -- all the pictures this figure needs are loaded now, unseen, so that no frame waits for its own later
        local need, n = {}, 0
        for _, c in pairs(self.gear) do for i = 1, 16 do if c[i] then need[c[i][7]] = true end end end
        for name in pairs(need) do
            n = n + 1
            self.ready[n] = self.ready[n] or W.Tex(parent, nil, 0, 0, 1, 1, "BACKGROUND")
            W.Pic(self.ready[n], name); self.ready[n]:SetAlpha(0.01); self.ready[n]:Show()
        end
        for i = n + 1, #self.ready do self.ready[i]:Hide() end
    end
    -- Puts the hero's gear on the figure. gear = {slot = item}, as the run keeps it.
    function f:Wear(gear)
        local cut = ns.WORN[self.id]
        if not cut then return end
        local second = gear.weapon and cut.weapon and cut.weapon.id == gear.weapon.id
        self.look = second and self.id .. "_" .. gear.weapon.id or self.id
        if cut.bare and gear.chest then self.look = self.look .. "_bare" end
        self.gear = {}
        for _, slot in ipairs(WORN) do
            local it = gear[slot]
            local c = it and (slot == "weapon" and second and cut.weapon or second and cut[it.id .. "_" .. gear.weapon.id] or cut[it.id])
            if slot == "weapon" and second and gear.chest and cut[gear.chest.id .. "_" .. gear.weapon.id] then c = nil end -- painted into the chest piece
            self.gear[slot] = c
        end
        self:Sheets()
        self:Tick(0)
    end
    function f:Show(v)
        self.on = v
        self.shadow:SetShown(v); self.contact:SetShown(v)
        self.frame = nil
        if v then self:Tick(0); return end
        for _, p in pairs(self.pieces) do p[1]:Hide(); p[2]:Hide() end
        for _, g in ipairs(self.ghosts) do g:Hide() end
    end
    -- list of {frame, seconds, forward offset, height, how fast it gets there}
    function f:Play(list, kind) self.pose = {list = list, i = 1, t = 0, kind = kind} end
    -- Runs up to the target, strikes 0.3 seconds in, and leaps back.
    function f:Attack(speed, reach)
        local k, r = 1 / (speed or 1), reach or 90
        self:Play({{8, 0.06 * k, -14}, {9, 0.07 * k, -30}, {10, 0.08 * k, -38, 0, 14}, {11, 0.05 * k, r * 0.75, 12, 40}, {12, 0.04 * k, r, 4, 60},
            {13, 0.24 * k, r + 14, 0, 30}, {14, 0.1 * k, r, 0, 12}, {15, 0.16 * k, r * 0.35, 46, 13}, {0, 0.1 * k, 0, 0, 16}}, "attack")
        self.reach, self.pace = r, k
    end
    -- One more blow while still at the target.
    function f:Again()
        local p, r, k = self.pose, self.reach, self.pace
        if not p or p.kind ~= "attack" then return self:Attack(k and 1 / k, r) end
        if p.i < 6 or p.i == 6 and p.t < 0.1 * k then return end -- the first blow is still landing
        self:Play({{11, 0.05 * k, r - 40, 10, 40}, {12, 0.04 * k, r, 0, 60}, {13, 0.24 * k, r + 14, 0, 30}, {14, 0.1 * k, r, 0, 12},
            {15, 0.16 * k, r * 0.35, 46, 13}, {0, 0.1 * k, 0, 0, 16}}, "attack")
        p = self.pose
    end
    -- Draws a bow without leaving the spot; the arrow goes 0.32 seconds in, or 0.05 when more is the next arrow of the same move.
    function f:Shoot(speed, more)
        local k = 1 / (speed or 1)
        local list = {{12, 0.05 * k, -16, 0, 30}, {13, 0.12 * k, -28, 0, 34}, {14, 0.16 * k, -14, 0, 12}, {15, 0.12 * k, 0, 0, 14}}
        if not more then
            list[1][2] = 0.09 * k
            for i, s in ipairs({{8, 0.05 * k, -4}, {9, 0.06 * k, -8}, {10, 0.06 * k, -12}, {11, 0.06 * k, -14}}) do table.insert(list, i, s) end
        end
        self:Play(list, "shoot")
    end
    function f:Cast(speed, guard)
        local k = 1 / (speed or 1)
        if not ns.WORN[self.id] then self:Play({{9, 0.12 * k, -10, 4}, {10, 0.18 * k, -16, 14}, {13, 0.3 * k, 34, 0, 26}, {15, 0.14 * k, 0}})
        elseif guard then self:Play({{4, 0.6 * k, -10, 0, 24}}); self.squash = 0.6
        else self:Play({{5, 0.2 * k, -12, 10}, {6, 0.36 * k, 26, 0, 26}}) end
    end
    function f:Hurt(speed, hard)
        local calm = ns.db.settings.calm
        self.flash, self.shake, self.squash = calm and 0 or 1, calm and 0 or 1, 0.7
        if self.pose and self.pose.kind == "attack" then return end
        self:Play({{3, (hard and 0.42 or 0.3) / (speed or 1), hard and -64 or -34, hard and 14 or 0, 30}})
    end
    function f:Die(speed)
        self.flash = ns.db.settings.calm and 0 or 1
        self:Play({{3, 0.16 / (speed or 1), -70, 60, 14}, {3, 0.6 / (speed or 1), -150, -6, 9}}, "die")
    end
    function f:Cheer() if ns.WORN[self.id] then self:Play({{7, 0.2, 0, 46, 13}, {7, 0.2, 0, 0, 15}, {7, 0.18, 0, 26, 13}, {7, 60, 0, 0, 15}}) end end

    function f:Frame(n)
        if n == self.frame then return end
        self.frame = n
        for slot, p in pairs(self.pieces) do
            local g = self.gear[slot]
            local q = g and g[n + 1]
            p.q, p.cell = q, g and 512 * (n < 8 and g.a or g.b)
            p[1]:SetShown(self.on and q ~= nil)
            if q then for _, t in ipairs(p) do cut(t, q) end end
        end
    end
    function f:Ghost(x)
        local g = self.ghosts[self.nextGhost or 1]
        self.nextGhost = (self.nextGhost or 1) % 3 + 1
        local q, cell = self.pieces.body.q, self.pieces.body.cell
        cut(g, q)
        local s = self.size * (self.frame > 7 and ns.BIG[self.id] or 1)
        g:ClearAllPoints(); g:SetSize(q[1] / cell * s, q[2] / cell * s)
        g:SetPoint("TOPLEFT", parent, "TOPLEFT", x - s / 2 + q[3] / cell * s, -(self.y - self.dy + s * (1 - FOOT) - s + q[4] / cell * s))
        g.life = 0.5
        g:Show()
    end
    function f:Tick(dt)
        if not self.id then return end
        self.t = self.t + dt
        local gx, gy, n, rate = 0, 0, nil, nil
        local p = self.pose
        if p then
            p.t = p.t + dt
            while p.list[p.i] and p.t > p.list[p.i][2] do p.t = p.t - p.list[p.i][2]; p.i = p.i + 1 end
            local s = p.list[p.i]
            if s then n, gx, gy, rate = s[1], s[3] * self.side, s[4] or 0, s[5]
            elseif p.kind == "die" then n, gx = 3, self.dx
            else self.pose = nil; self.squash = math.max(self.squash, 0.3) end
        end
        if not n then n = IDLE[math.floor(self.t * 3.2) % 4 + 1] end
        local e = math.min(1, dt * (rate or 18))
        local was = self.x + self.dx
        self.dx, self.dy = self.dx + (gx - self.dx) * e, self.dy + (gy - self.dy) * e
        self:Frame(n)
        local gone = math.abs(self.x + self.dx - was)
        self.trail = dt > 0 and gone / dt > 900 and self.trail + gone or 0
        if self.trail > 60 and not ns.db.settings.calm then self.trail = 0; self:Ghost(was) end
        for _, g in ipairs(self.ghosts) do
            if g.life then
                g.life = g.life - dt * 2.4
                if g.life <= 0 then g.life = nil; g:Hide() else g:SetAlpha(g.life * self.alpha) end
            end
        end
        local lv = self.pose and self.pose.kind == "attack" and 19 or self.level -- whoever strikes stands in front
        if lv ~= parent:GetFrameLevel() then parent:SetFrameLevel(lv) end
        self.shake = math.max(0, self.shake - dt * 3)
        self.flash = math.max(0, self.flash - dt * 4)
        self.squash = math.max(0, self.squash - dt * 4)
        self.alpha = self.alpha + (self.want - self.alpha) * math.min(1, dt * (self.pose and self.pose.kind == "die" and 2.6 or 5))
        local tall = 1 + math.sin(self.t * 2.1) * 0.008 - math.sin(self.squash * 7) * self.squash * 0.07
        local s = self.size * (n > 7 and ns.BIG[self.id] or 1) -- the attack sheet is painted smaller
        local sx, sy = s * (2 - tall), s * tall
        local left = self.x + self.dx + math.sin(self.t * 70) * 7 * self.shake - sx / 2
        local top = self.y - self.dy + s * (1 - FOOT) - sy
        for _, pr in pairs(self.pieces) do
            local q = pr.q
            pr[2]:SetShown(self.on and q ~= nil and self.flash > 0.02)
            if q then
                local kx, ky = sx / pr.cell, sy / pr.cell
                for _, t in ipairs(pr) do
                    t:ClearAllPoints(); t:SetSize(q[1] * kx, q[2] * ky)
                    t:SetPoint("TOPLEFT", parent, "TOPLEFT", left + q[3] * kx, -(top + q[4] * ky))
                end
                pr[1]:SetAlpha(self.alpha); pr[2]:SetAlpha(self.flash * 0.8 * self.alpha)
            end
        end
        local up = math.max(0, self.dy)
        self.shadow:SetAlpha(self.alpha * 0.6 / (1 + up / 60)); self.contact:SetAlpha(self.alpha * 0.75 / (1 + up / 14))
        W.Center(self.shadow, parent, self.x + self.dx, self.y - self.size * 0.022)
        W.Center(self.contact, parent, self.x + self.dx, self.y - self.size * 0.018)
    end
    return f
end
