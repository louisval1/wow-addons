-- Project X: the fight screen. The Engine settles a whole move at once and
-- leaves a list of events; this file plays them back one after another.
local ADDON, ns = ...
local W, E, D = ns.W, ns.Engine, ns.Data
local F = {}
ns.Fight = F

local GROUND = 694
local HERO_X = 330
local LAYOUT = {[1] = {1130}, [2] = {960, 1290}, [3] = {860, 1110, 1360}}
local HAND_X, HAND_W = 262, 1016

local S = {} -- widgets
F.S = S
local view   -- the snapshot now on screen
local queue, wait = {}, 0
local function speed() return ns.db.settings.speed end
local function busy() return #queue > 0 or wait > 0 end
local function calm() return ns.db.settings.calm end -- less motion, no flashes
F.Busy = busy
local function short(id) return D.FOES[id].short or D.FOES[id].name end
F.Short = short
function F.Named(id, trait) return trait and D.TRAITS[trait].name .. " " .. short(id) or D.FOES[id].name end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
local MARKS = {{"poison", "nature"}, {"burn", "fire"}, {"bleed", "phys"}, {"chill", "frost"}, {"sunder", "forge"}, {"weak", "shadow"}, {"power", "power"}, {"tough", "armor"}, {"light", "fire"}}

local function plate(parent, wide, kind)
    local p = W.Frame(parent, 0, 0, wide, 130, 40, kind)
    p.name = W.Text(p, 20, W.CREAM, -40, 44, wide + 80, 26)
    p.aimed = W.Solid(p, 15, 69, wide - 30, 30, 1, 0.82, 0.2, 1, "BACKGROUND"); p.aimed:Hide() -- a gold border: the hero aims at this one
    p.hp = W.Bar(p, 20, 74, wide - 40, 20, {0.75, 0.16, 0.14}, 16)
    p.shield = W.Icon(p, "guard", -14, 64, 40, "OVERLAY")
    p.guard = W.Text(p, 18, {1, 1, 1}, -14, 65, 40, 40)
    p.loss = W.Text(W.Frame(p, 0, 0, wide, 130, 46), 20, W.GOLD, wide - 92, 70, 72, 28, "RIGHT", "THICKOUTLINE") -- inside the bar, clear of the next monster
    p.marks = {}
    for i = 1, 9 do
        local m = {}
        m.i = W.Tex(p, "icons", 0, 0, 34, 34)
        m.n = W.Text(p, 17, {1, 1, 1}, 0, 0, 34, 34, "LEFT")
        p.marks[i] = m
    end
    -- who = a hero or monster from a snapshot
    function p:Marks(who, base)
        local list = {}
        for _, k in ipairs(MARKS) do
            local v = (who[k[1]] or 0) - (k[1] == "power" and base or 0)
            if v ~= 0 then list[#list + 1] = {k[2], v, W.TINT[k[1]]} end
        end
        if (who.wild or 0) > 0 then list[#list + 1] = {"train", "Wild"} end
        if (who.dodge or 0) > 0 then list[#list + 1] = {"wait", "Dodge " .. who.dodge} end
        if (who.spikes or 0) > 0 then list[#list + 1] = {"phys", "Spikes " .. who.spikes} end
        if who.stun then list[#list + 1] = {"wait", who.stun} end
        local w = 0
        for _, l in ipairs(list) do w = w + (type(l[2]) == "string" and 126 or 66) end
        local rows = w > wide + 40 and 2 or 1 -- many effects stand in two rows
        local half = rows == 2 and math.ceil(#list / 2) or #list
        local function start(a, b)
            local n = 0
            for i = a, math.min(b, #list) do n = n + (type(list[i][2]) == "string" and 126 or 66) end
            return (wide - n) / 2
        end
        local x, y = start(1, half), -102
        for i, m in ipairs(self.marks) do
            local l = list[i]
            if i == half + 1 then x, y = start(half + 1, #list), -138 end
            m.i:SetShown(l ~= nil); m.n:SetShown(l ~= nil)
            if l then
                W.SetIcon(m.i, l[1]); m.i:SetVertexColor(unpack(l[3] or {1, 1, 1}))
                m.i:ClearAllPoints(); m.i:SetPoint("TOPLEFT", self, "TOPLEFT", x, y)
                m.n:SetWidth(type(l[2]) == "string" and 96 or 34)
                m.n:SetText(l[2])
                m.n:ClearAllPoints(); m.n:SetPoint("TOPLEFT", self, "TOPLEFT", x + 37, y)
                x = x + (type(l[2]) == "string" and 126 or 66)
            end
        end
    end
    function p:At(x, y) self:ClearAllPoints(); self:SetPoint("TOPLEFT", F.frame, "TOPLEFT", x - wide / 2, -y) end
    return p
end

function F.Create(stage)
    local f = W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 5)
    F.frame = f
    f:EnableMouse(true)
    f:SetScript("OnMouseDown", function() F.Rush() end) -- a click on the scene finishes what is playing
    S.bg = ns.Scenery.New(f, 4)
    local air = W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 6)
    S.fogs = {}
    for i = 1, 3 do
        S.fogs[i] = W.Tex(air, "fog", 0, 0, 1100, 360, "BORDER")
        S.fogs[i]:SetVertexColor(1, 0.97, 0.9)
    end
    S.flash = W.Solid(air, 0, 0, W.WIDTH, W.HEIGHT, 0.8, 0.88, 1, 1, "ARTWORK") -- lightning at the summit
    S.flash:SetAlpha(0)
    S.white = W.Solid(air, 0, 0, W.WIDTH, W.HEIGHT, 1, 0.97, 0.9, 1, "ARTWORK") -- the last blow of a fight
    S.white:SetAlpha(0)

    local ground = W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 8)
    S.target = W.Tex(ground, "aim", 0, 0, 240, 60, "BACKGROUND")
    S.arrow = W.Tex(W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 41), "arrow", 0, 0, 44, 44)
    S.hero = W.Figure(W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 12))
    S.plate = plate(f, 260)
    S.plate.hp.fill:SetVertexColor(0.3, 0.68, 0.24)
    local me = W.Frame(f, HERO_X - 90, GROUND - 370, 180, 360, 20)
    for _, x in ipairs({me, S.plate}) do
        x:EnableMouse(true)
        x:SetScript("OnEnter", function() F.LookHero() end)
        x:SetScript("OnLeave", function() F.Look(nil) end)
        x:SetScript("OnMouseDown", function() F.Rush() end)
    end
    S.foe, S.fplate = {}, {}
    for i = 1, 3 do
        S.foe[i] = W.Figure(W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 13 + i))
        local hit = W.Frame(f, 0, 0, 200, 300, 20, "Button")
        S.foe[i].hit = hit
        local p = plate(f, 236, "Button")
        S.fplate[i] = p
        p.strip = W.Solid(p, -2, -32, 240, 76, 0.03, 0.03, 0.05, 0.72, "BACKGROUND") -- so the next move reads on any sky
        p.icon = W.Tex(p, "icons", 58, -4, 44, 44)
        p.num = W.Text(p, 32, {1, 1, 1}, 110, -4, 126, 44, "LEFT")
        p.move = W.Text(p, 18, W.CREAM, -2, -30, 240, 26, "CENTER", "OUTLINE")
        p.also = W.Text(p, 14, W.CREAM, 0, -4, 170, 44, "LEFT", "OUTLINE") -- whatever else the move does, in words
        for _, b in ipairs({hit, p}) do
            b:SetScript("OnClick", function() F.Target(i) end)
            b:SetScript("OnEnter", function() F.Look(i) end)
            b:SetScript("OnLeave", function() F.Look(nil) end)
        end
    end

    local top = W.Frame(f, 0, 0, W.WIDTH, 120, 30)
    W.Tex(top, "fade", 0, 0, W.WIDTH, 120, "BACKGROUND"):SetVertexColor(0.05, 0.08, 0.2)
    S.where = W.Title(top, 32, W.GOLD, 22, 8, 700, 44, "LEFT")
    S.turn = W.Text(top, 19, W.CREAM, 24, 50, 500, 26, "LEFT")

    local low = W.Frame(f, 0, 700, W.WIDTH, 324, 30)
    local dark = W.Tex(low, "fade", 0, 0, W.WIDTH, 324, "BACKGROUND")
    dark:SetTexCoord(0, 1, 1, 0)
    dark:SetVertexColor(0.05, 0.08, 0.2)
    S.low = low
    -- energy and the hero's numbers
    local L = W.Frame(low, 20, 62, 230, 250, 31)
    W.Panel(L)
    S.orb = W.Tex(L, "cost", 14, 14, 78, 78)
    S.energy = W.Text(L, 27, {1, 1, 1}, 10, 14, 86, 76)
    W.Text(L, 20, W.GOLD, 100, 38, 112, 30, "LEFT"):SetText("Energy")
    S.stats = {}
    for i, k in ipairs({"power", "armor", "fire", "frost", "nature", "shadow"}) do
        local x, y = 22 + (i - 1) % 2 * 98, 96 + math.floor((i - 1) / 2) * 46
        W.Icon(L, k, x, y, 42)
        S.stats[k] = W.Text(L, 23, W.CREAM, x + 48, y + 1, 44, 38, "LEFT")
    end
    local tip = W.Frame(L, 14, 94, 204, 148, 34)
    tip:EnableMouse(true)
    tip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:AddLine("Your stats")
        W.StatLines()
        GameTooltip:Show()
    end)
    tip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- end of turn and the piles
    local R = W.Frame(low, 1290, 62, 226, 250, 31)
    W.Panel(R)
    S.finish = W.Button(R, "End turn", 15, 17, 196, 64, function() F.EndTurn() end)
    S.finish.label:SetHeight(50)
    S.finish.key = W.Text(S.finish, 14, W.CREAM, 0, 44, 196, 16)
    S.nudge = W.Tex(S.finish, "glow", -30, -36, 260, 138, "BORDER", true) -- nothing left to play
    S.nudge:SetVertexColor(1, 0.8, 0.3); S.nudge:Hide()
    S.inc = W.Text(R, 19, W.RED, 12, 88, 202, 78)
    S.piles = W.Text(R, 17, W.DIM, 14, 170, 198, 62, "CENTER", "")

    local piles = W.Frame(R, 14, 170, 198, 62, 34)
    piles:EnableMouse(true)
    piles:SetScript("OnEnter", function(self) F.Piles(self) end)
    piles:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- the hero's two special moves and the meter that pays for them
    local A = W.Frame(f, 14, 428, 176, 326, 31)
    W.Panel(A)
    W.Text(A, 18, W.GOLD, 14, 11, 148, 24):SetText("Special")
    S.charge = W.Bar(A, 18, 38, 140, 22, {1, 0.7, 0.15}, 17)
    S.moves = {}
    for k = 1, 2 do
        local b = W.Frame(A, 16, 68 + (k - 1) * 122, 144, 116, 33, "Button")
        b.glow = W.Tex(b, "glow", -30, -26, 208, 160, "BACKGROUND", true)
        b.glow:SetVertexColor(1, 0.8, 0.3)
        b.pic = W.Tex(b, "actions", 0, 0, 144, 84)
        b.name = W.Text(b, 15, W.CREAM, -4, 86, 152, 26)
        b.key = W.Text(b, 15, W.CREAM, 5, 2, 24, 20, "LEFT")
        b:SetScript("OnClick", function() F.Act(k) end)
        b:SetScript("OnEnter", function(self)
            F.act = k; F.Preview()
            local id = D.HEROES[F.b.hero].actions[k]
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(D.CARDS[id].name)
            GameTooltip:AddLine(E.Text(id, F.b.ranks[id], F.b, nil, D.CARDS[id].aim and F.target or nil), 1, 1, 1, true)
            GameTooltip:AddLine("Costs a full meter, no Energy. Each different ability you use in a turn fills the meter by 1. Up to " .. E.CARRY .. " points are kept for the next fight.", 0.6, 0.9, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() F.act = nil; F.Preview(); GameTooltip:Hide() end)
        S.moves[k] = b
    end
    F.moves = S.moves
    -- abilities that last all fight
    S.last = {}
    for i = 1, 8 do
        local b = W.Frame(f, 26 + (i - 1) * 84, 84, 76, 50, 31)
        b:EnableMouse(true)
        W.Solid(b, -2, -2, 80, 54, 1, 0.82, 0.2, 1, "BACKGROUND")
        b.pic = W.Tex(b, "cards2", 0, 0, 76, 50)
        b:SetScript("OnEnter", function(self)
            local x = view and view.last[i]
            if not x then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
            GameTooltip:AddLine(D.CARDS[x.id].name)
            GameTooltip:AddLine(E.Text(x.id, x.rank), 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:Hide()
        S.last[i] = b
    end

    S.cards = {}
    for i = 1, E.MAX_HAND do
        local c = W.Card(low)
        c.x, c.y = 0, 28
        c:SetFrameLevel(32 + i * 2)
        c:SetHitRectInsets(0, 0, 0, -30) -- so it doesn't slip off the mouse as it rises
        c:SetScript("OnEnter", function(self) F.over = i; F.Unsure(); F.Hover(); if not busy() then W.Explain(self) end end)
        c:SetScript("OnLeave", function() GameTooltip:Hide(); if F.over == i then F.over = nil; F.Hover() end end)
        c:SetScript("OnClick", function() F.PlaySlot(i) end)
        c.key = W.Text(c, 18, W.CREAM, 44, -23, 60, 22, "LEFT")
        c:Hide()
        S.cards[i] = c
    end

    S.flown = W.Card(low) -- the card just played, on its way out
    S.flown:SetFrameLevel(57); S.flown:EnableMouse(false); S.flown:Hide()

    -- what a monster is weak to, under the mouse
    local k = W.Frame(f, 0, 0, 460, 150, 61)
    W.Panel(k)
    k.name = W.Text(k, 20, W.GOLD, 22, 14, 416, 28, "LEFT")
    k.body = W.Text(k, 17, W.CREAM, 22, 46, 416, 0, "LEFT", "")
    if k.body.SetSpacing then k.body:SetSpacing(4) end
    k.body:SetJustifyV("TOP")
    k:Hide()
    S.look = k

    local fx = W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 60)
    S.fx, S.floats, S.bursts = fx, {}, {}
    for i = 1, 16 do S.floats[i] = {text = W.Text(fx, 40, W.GOLD)}; S.floats[i].text:Hide() end
    for i = 1, 20 do S.bursts[i] = {tex = fx:CreateTexture(nil, "ARTWORK")}; S.bursts[i].tex:Hide() end
    for i, name in ipairs({"fx_slash", "fx_impact", "fx_fire", "fx_frost", "fx_nature", "fx_shadow", "fx_guard", "fx_power", "fx_whirl", "fx_claw", "fx_stun", "fx_drain", "ring", "lines", "shaft"}) do
        W.Tex(fx, name, i, 0, 1, 1, "BACKGROUND"):SetAlpha(0.01) -- kept in memory, so the first blow of a fight shows too
    end
    -- the strip that slides past when a big ability is used
    local cut = W.Frame(f, 0, 236, W.WIDTH, 230, 59)
    cut:SetClipsChildren(true)
    W.Solid(cut, 0, 0, W.WIDTH, 230, 1, 0.98, 0.92, 1, "BACKGROUND")
    cut.band = W.Solid(cut, 0, 7, W.WIDTH, 216, 0.1, 0.14, 0.3, 1, "BORDER")
    W.Tex(cut, "lines", 380, -485, 1300, 1200, "ARTWORK", true):SetVertexColor(0.55, 0.55, 0.55)
    cut.art = W.Tex(cut, "cards", 0, 7, 620, 216, "OVERLAY")
    cut.name = W.Title(cut, 66, {1, 1, 1}, 700, 60, 760, 110, "LEFT")
    cut:Hide()
    S.cut = cut
    S.banner = W.Title(fx, 64, W.GOLD, 168, 40, 1200, 90)
    S.banner:Hide()
    F.CreateTip(f)
    f:Hide()
end

---------------------------------------------------------------------------
-- Effects
---------------------------------------------------------------------------
local function float(x, y, text, color, size, life)
    local pick = S.floats[1]
    for _, o in ipairs(S.floats) do
        if not o.t then pick = o; break end
        if o.t > (pick.t or 0) then pick = o end
    end
    for _ = 1, 5 do -- what appears together is kept apart: numbers side by side, words stacked
        for _, o in ipairs(S.floats) do
            if o.t and o ~= pick and o.t < 0.8 then
                local up = o.y - 60 * (1 - (1 - o.t / o.life) ^ 3)
                if math.abs(o.x - x) < 60 and math.abs(up - y) < 56 then
                    if #tostring(text) <= 4 then x = x + 64 else y = up - 42 end
                end
            end
        end
    end
    pick.t, pick.x, pick.y, pick.life = 0, x, y, life or 1.2
    pick.text:SetFont(STANDARD_TEXT_FONT, size or 40, "THICKOUTLINE")
    pick.text:SetText(text)
    pick.text:SetTextColor(color[1], color[2], color[3])
    pick.text:SetAlpha(0); pick.text:Show() -- the next tick puts it in place
end

local function burst(name, x, y, size, color, life, grow, spin)
    if name == "lines" and calm() then size = 1 end -- no rays, and plain glows are drawn fainter
    local pick = S.bursts[1]
    for _, o in ipairs(S.bursts) do if not o.t then pick = o; break end end
    pick.t, pick.x, pick.y, pick.size, pick.life, pick.grow, pick.spin, pick.to = 0, x, y, size, life or 0.4, grow or 0.6, spin or 0, nil
    pick.film, pick.flip, pick.frames, pick.strength, pick.lean, pick.arc = nil, nil, nil, nil, nil, nil
    W.Pic(pick.tex, name)
    pick.tex:SetTexCoord(0, 1, 0, 1)
    pick.tex:SetBlendMode("ADD")
    pick.tex:SetVertexColor(color[1], color[2], color[3])
    pick.tex:SetAlpha(0); pick.tex:Show()
    return pick
end

-- Plays one of the painted effects: eight frames, four across.
local FILM = {phys = "fx_impact", fire = "fx_fire", frost = "fx_frost", nature = "fx_nature", shadow = "fx_shadow"}
local function film(name, x, y, size, life, flip, color, spin)
    local o = burst(name, x, y, size, color or {1, 1, 1}, life or 0.42, 0.08, 0)
    o.film, o.flip, o.tilt = true, flip, spin
    o.t = o.life * 0.2 -- the first frames are only a spark
    return o
end

-- Shows the ability's picture across the screen for a moment.
local function cutIn(id, color)
    local c = S.cut
    c.t = 0
    W.CardArt(c.art, id, 0.05, 0.57)
    if D.CARDS[id].school == "phys" then color = {1, 0.25, 0.2} end
    c.band:SetColorTexture(color[1] * 0.7, color[2] * 0.7, color[3] * 0.7, 1)
    c.name:SetText(D.CARDS[id].name)
    c:SetAlpha(1); c:Show()
end
local function shake(n) if calm() then return end F.shake = math.max(F.shake or 0, n) end
local function stop(t) if calm() then return end F.stop = math.max(F.stop or 0, t) end -- everything holds still as a blow lands
-- Dust kicked up from the floor.
local function dust(x, size, strength)
    local o = burst("puff", x, GROUND - size * 0.2, size, {1, 1, 1}, 0.5, 0.25)
    o.film, o.frames, o.strength = true, 4, strength or 0.75
    o.tex:SetBlendMode("BLEND")
    return o
end
F.Dust = dust

local function tickFx(dt)
    local c = S.cut
    if c.t then
        c.t = c.t + dt
        local k = c.t / 0.62
        if k >= 1 then c.t = nil; c:Hide()
        else
            local slide = (1 - math.min(1, k * 4)) ^ 2 * 700
            c.art:ClearAllPoints(); c.art:SetPoint("TOPLEFT", c, "TOPLEFT", 60 - slide + k * 30, -7)
            c.name:ClearAllPoints(); c.name:SetPoint("TOPLEFT", c, "TOPLEFT", 730 + slide - k * 30, -60)
            c:SetAlpha(k < 0.8 and 1 or (1 - k) / 0.2)
        end
    end
    if F.shake and F.shake > 0 then
        F.shake = math.max(0, F.shake - dt * 40)
        F.frame:ClearAllPoints()
        F.frame:SetPoint("TOPLEFT", F.frame:GetParent(), "TOPLEFT", math.sin(F.clock * 90) * F.shake, math.cos(F.clock * 70) * F.shake * 0.6)
    end
    for _, o in ipairs(S.floats) do
        if o.t then
            o.t = o.t + dt
            local k = o.t / o.life
            if k >= 1 then o.t = nil; o.text:Hide()
            else
                W.Center(o.text, S.fx, o.x, o.y - 60 * (1 - (1 - k) ^ 3))
                o.text:SetAlpha(k < 0.6 and 1 or (1 - k) / 0.4)
            end
        end
    end
    for _, o in ipairs(S.bursts) do
        if o.t then
            o.t = o.t + dt
            local k = o.t / o.life
            if k >= 1 then o.t = nil; o.tex:Hide()
            elseif k >= 0 then -- below 0 it has not left yet
                local x, y = o.x, o.y
                if o.to then x = x + (o.to[1] - x) * k; y = y + (o.to[2] - y) * k - math.sin(k * math.pi) * (o.arc or 60) end
                W.Center(o.tex, S.fx, x, y)
                local s = o.size * (1 + o.grow * (1 - (1 - k) ^ 2))
                o.tex:SetSize(s, s)
                if o.film then
                    local count = o.frames or 8
                    local n = math.min(count - 1, math.floor(k * count))
                    local l, u = n % 4 / 4, math.floor(n / 4) / 2
                    o.tex:SetTexCoord(o.flip and l + 0.25 or l, o.flip and l or l + 0.25, u, u + 0.5)
                    o.tex:SetRotation(o.tilt or 0)
                    o.tex:SetAlpha(o.frames and o.strength * (k < 0.4 and 1 or (1 - k) / 0.6) or k < 0.75 and 1 or (1 - k) * 4)
                else
                    o.tex:SetRotation(o.spin * o.t)
                    if o.lean then o.tex:SetRotation(o.lean) end
                    o.tex:SetAlpha(o.lean and 1 or (o.to and 1 or 1 - k * k) * (calm() and 0.4 or 1))
                end
            end
        end
    end
    if F.bannerT then
        F.bannerT = F.bannerT - dt
        S.banner:SetAlpha(ns.Clamp(F.bannerT * 2, 0, 1))
        if F.bannerT <= 0 then F.bannerT = nil; S.banner:Hide() end
    end
end
local function banner(text, color, secs, size)
    S.banner:SetFont(STANDARD_TEXT_FONT, size or 64, "THICKOUTLINE")
    S.banner:SetText(text)
    S.banner:SetTextColor(color[1], color[2], color[3])
    S.banner:SetAlpha(1); S.banner:Show()
    F.bannerT = secs or 1.4
end

---------------------------------------------------------------------------
-- Drawing a snapshot
---------------------------------------------------------------------------
local function foeMid(i) return S.foe[i].x, S.foe[i].y - W.TALL[S.foe[i].id] * 0.5 end
local function heroMid() return HERO_X, GROUND - W.TALL[S.hero.id] * 0.55 end

local function turns(n) return n == 1 and "1 turn" or n .. " turns" end
-- Everything a move does beside its number, in one or two short lines.
local function also(m, k, first)
    local t = {}
    if m.weaken then t[#t + 1] = "weakens you\nfor " .. turns(m.weaken) end
    if m.poison then t[#t + 1] = "Poison " .. m.poison end
    if m.guard and first ~= "guard" then t[#t + 1] = "gains " .. math.floor(m.guard * k + 0.5) .. " Guard" end
    if m.buff and first ~= "power" then t[#t + 1] = "gains " .. m.buff .. " Power" end
    return #t > 0 and "+ " .. table.concat(t, "\n+ ") or ""
end
function F.Intents()
    local b = F.b
    for i, e in ipairs(view.e) do
        local p, real = S.fplate[i], b.e[i]
        local m, n, times
        if e.hp > 0 and view.mine and not b.over then m, n, times = E.Intent(b, i) end
        p.icon:SetShown(m ~= nil); p.strip:SetShown(m ~= nil)
        p.num:SetText(""); p.move:SetText(""); p.also:SetText("")
        if m then
            p.num:SetTextColor(1, 1, 1)
            p.move:SetText(m.name)
            if real.stun then
                W.SetIcon(p.icon, "wait"); p.also:SetText(real.stun .. ":\nloses its turn")
            elseif m.n then
                W.SetIcon(p.icon, m.school)
                p.num:SetText(n .. (times > 1 and " x" .. times or ""))
                p.num:SetTextColor(unpack(D.SCHOOLS[m.school].color))
                p.also:SetText(also(m, real.k))
            elseif m.wait then -- the blow it is getting ready for
                W.SetIcon(p.icon, "wait")
                local now = real.move
                real.move = E.After(real)
                local m2, n2, t2 = E.Intent(b, i)
                real.move = now
                p.also:SetText("Nothing this turn," .. (m2 and m2.n and "\nthen " .. n2 .. (t2 > 1 and " x" .. t2 or "") .. " " .. D.SCHOOLS[m2.school].name .. " damage" or "\nthen " .. m2.name))
            elseif m.guard then
                W.SetIcon(p.icon, "guard")
                p.num:SetText(math.floor(m.guard * real.k + 0.5))
                local rest = also(m, real.k, "guard")
                p.also:SetText("Guard" .. (rest ~= "" and "\n" .. rest or ""))
            else
                W.SetIcon(p.icon, "power")
                p.num:SetText("+" .. (m.buff or m.buffall))
                p.also:SetText(m.buffall and "Power for\nall monsters" or "Power")
            end
            -- icon, number and words side by side, in the middle of the panel
            local wn, wa = W.Wide(p.num), 0
            if p.also:GetText() ~= "" then W.Fit(p.also, 166); wa = math.min(170, W.Wide(p.also)) + 8 end
            W.Fit(p.move, 232)
            local all = 44 + (wn > 0 and wn + 8 or 0) + wa
            local x = 118 - all / 2
            p.icon:ClearAllPoints(); p.icon:SetPoint("TOPLEFT", p, "TOPLEFT", x, 4)
            p.num:ClearAllPoints(); p.num:SetPoint("TOPLEFT", p, "TOPLEFT", x + 52, 4)
            p.also:ClearAllPoints(); p.also:SetPoint("TOPLEFT", p, "TOPLEFT", x + 52 + (wn > 0 and wn + 8 or 0), 4)
            local wide = math.max(240, all + 20)
            p.strip:ClearAllPoints(); p.strip:SetPoint("TOPLEFT", p, "TOPLEFT", 118 - wide / 2, 32); p.strip:SetSize(wide, 76)
        end
    end
    F.Danger(b)
end
-- What the next monster turn will cost, Poison and all: under End turn, and on the
-- hero's own health bar, where the part about to be lost blinks.
function F.Danger(b)
    S.plate.hp:Forecast(nil); S.plate.loss:SetText("")
    F.deadly = false
    if not view.mine or b.over then
        S.inc:SetText(b.over == "won" and "Wins the fight" or ""); S.inc:SetTextColor(unpack(W.GREEN))
        return
    end
    local lost, poison, dead = E.Foresee(b)
    local whole, all = E.Incoming(b)
    F.deadly = dead
    local coming = dead and math.max(lost, whole) or lost -- E.Foresee stops counting at 0 health
    S.inc:SetText((lost > 0 and coming .. " damage coming" .. (poison > 0 and (poison == lost and ", all from Poison" or ", " .. poison .. " from Poison") or "") or all == 0 and "No attacks coming" or "All attacks blocked")
        .. (dead and "\nYou have " .. b.h.hp .. " health!" or ""))
    S.inc:SetTextColor(unpack(lost > 0 and W.RED or W.GREEN))
    if lost > 0 then
        S.plate.hp:Forecast(math.max(0, b.h.hp - lost) / b.h.max)
        S.plate.loss:SetText(dead and "KO" or "-" .. lost); S.plate.loss:SetTextColor(unpack(dead and W.RED or {1, 1, 1}))
    end
end

local function draw(s, instant)
    view = s
    local b, h = F.b, s.h
    S.plate.hp:Set(h.hp / h.max, h.hp .. " / " .. h.max, instant)
    F.low = h.hp > 0 and h.hp < h.max * 0.3
    if F.low then S.plate.hp.fill:SetVertexColor(0.95, 0.35, 0.15) else S.plate.hp.fill:SetVertexColor(0.3, 0.68, 0.24) end
    S.plate.shield:SetShown(h.guard > 0); S.plate.guard:SetText(h.guard > 0 and h.guard or "")
    S.plate:Marks(h, b.st.power)
    S.hero.want = h.hp > 0 and 1 or 0.3
    if instant then S.hero.alpha = S.hero.want end
    for i = 1, 3 do
        local e, g, p = s.e[i], S.foe[i], S.fplate[i]
        g:Show(e ~= nil)
        local up = e ~= nil and e.hp > 0
        g.hit:SetShown(up); p:SetShown(up)
        if e then
            g.want = up and 1 or 0
            if instant then g.alpha = g.want end
            p.hp:Set(e.hp / e.max, e.hp .. " / " .. e.max, instant)
            p.shield:SetShown(e.guard > 0); p.guard:SetText(e.guard > 0 and e.guard or "")
            p:Marks(e, 0)
        end
    end
    S.turn:SetText("Turn " .. math.max(1, s.turn))
    S.energy:SetText(h.energy .. " / " .. E.ENERGY)
    S.stats.power:SetText(h.power)
    for _, k in ipairs({"armor", "fire", "frost", "nature", "shadow"}) do S.stats[k]:SetText(b.st[k] + h.tough) end
    S.charge:Set(h.charge / E.CHARGE, h.charge >= E.CHARGE and "Ready!" or h.charge .. " / " .. E.CHARGE, instant)
    for k, m in ipairs(S.moves) do
        local id = D.HEROES[b.hero].actions[k]
        local on = h.charge >= E.CHARGE and s.mine
        if m.id ~= id then m.id = id; W.CardArt(m.pic, id); W.Font(m.name, #D.CARDS[id].name > 14 and 12 or 15); m.name:SetText(D.CARDS[id].name); W.Fit(m.name, 152) end
        local c = on and 1 or 0.45
        m.pic:SetVertexColor(c, c, c); m.name:SetAlpha(on and 1 or 0.6); m.glow:SetShown(on)
    end
    for i, m in ipairs(S.last) do
        local x = s.last[i]
        m:SetShown(x ~= nil)
        if x then W.CardArt(m.pic, x.id) end
    end
    S.piles:SetText("Draw pile: " .. s.draw .. "\nDiscard pile: " .. s.discard)
    F.Aim()
    F.Intents()
    F.Hand()
end

function F.Aim()
    local e = F.target and view.e[F.target]
    if not e or e.hp <= 0 then
        F.target = nil
        for i, x in ipairs(view.e) do if x.hp > 0 then F.target = i; break end end
    end
    S.target:SetShown(F.target ~= nil); S.arrow:SetShown(F.target ~= nil and view.mine)
    for i, p in ipairs(S.fplate) do p.aimed:SetShown(i == F.target) end
    if F.target then
        local g = S.foe[F.target]
        local w = W.TALL[g.id] * 0.95
        S.target:SetSize(w, w * 0.24)
        W.Center(S.target, S.target:GetParent(), g.x, g.y - 4)
        S.arrowY = math.max(24, S.fplate[F.target].top - 58)
        W.Center(S.arrow, S.arrow:GetParent(), g.x, S.arrowY)
    end
end

-- Lays the hand out side by side, overlapping when it is large.
function F.Hand()
    local b = F.b
    local n = #view.hand
    local step = math.min(W.CARD_W + 5, (HAND_W - W.CARD_W) / math.max(1, n - 1))
    local any = false
    local x0 = HAND_X + (HAND_W - (step * (n - 1) + W.CARD_W)) / 2
    for i, c in ipairs(S.cards) do
        local id = view.hand[i]
        local fresh = not c:IsShown() or not c.cx
        c:SetShown(id ~= nil)
        if id then
            c.x = x0 + (i - 1) * step
            local d = D.CARDS[id]
            local cost = E.Cost(b, id)
            local can = view.mine and cost <= view.h.energy
            any = any or can
            c:Set(id, b.ranks[id], E.Text(id, b.ranks[id], b, nil, d.aim and F.target or nil))
            c:SetAlpha(can and (F.lock or 0) <= (F.clock or 0) and 1 or 0.5)
            local free = b.free and (d.x or E.Price(id, b.ranks[id]) > 0)
            if free and not d.x then c.cost:SetText(0) end
            c.cost:SetTextColor(unpack(free and W.GREEN or cost <= view.h.energy and {1, 1, 1} or W.RED))
            if fresh then c.cx, c.cy, c.late = 1080, c.y + 50, i * 0.05; F.Place(c) end -- dealt from the pile, one by one
        end
    end
    F.step, F.count = step, n
    F.Narrow()
    F.Number()
    S.finish.label:SetAlpha(view.mine and not busy() and 1 or 0.45) -- a click still hurries things along
    if not F.sure then S.finish:Label("End turn") end
    S.nudge:SetShown(view.mine and not any and not b.over and not busy())
end
-- The number key of every card in view, counted from the left. While the player is
-- quickly choosing one card after the other every card keeps its number, so that 1 and
-- then 2 are the two cards that were there; a card drawn on the way gets the next free one.
function F.Number()
    local keys, used = ns.db.settings.keys ~= false, {}
    F.dealt = F.dealt or {}
    local function find(id) for n = 1, #F.dealt do local x = F.dealt[n]; if x.id == id and not x.gone and not used[n] then return n end end end
    local fresh = {}
    for _, c in ipairs(S.cards) do
        c.num = c:IsShown() and find(c.id) or nil
        if c.num then used[c.num] = true elseif c:IsShown() then fresh[#fresh + 1] = c end
    end
    if not busy() then for n, x in ipairs(F.dealt) do if not used[n] then x.gone = true end end end -- thrown away
    for _, c in ipairs(fresh) do
        local n = #F.dealt + 1
        if n > E.MAX_HAND then for k, x in ipairs(F.dealt) do if x.gone and not used[k] then n = k; break end end end
        F.dealt[n], c.num, used[n] = {id = c.id}, n, true
    end
    for _, c in ipairs(S.cards) do
        if c.num then
            local x = F.dealt[c.num]
            c.key:SetText(x.next and not x.played and "|cffffd133Next|r" or "")
        end
    end
    for k, b in ipairs(S.moves) do b.key:SetText(keys and (k == 1 and "9" or "0") or "") end
    S.finish.key:SetText(keys and "Space" or "")
end
-- In a full hand the cards overlap: what lies under the next one moves into the strip
-- that shows, and the card under the mouse is whole again.
function F.Narrow()
    for i, c in ipairs(S.cards) do
        c:Narrow((F.step or 999) < W.CARD_W - 6 and i < (F.count or 0) and i ~= F.over and F.step or nil)
    end
end
function F.Place(c)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", S.low, "TOPLEFT", c.cx, -c.cy)
end
-- The played card rises and fades, and the others close up from where they are.
function F.Fly(slot, id)
    local x = F.dealt and F.dealt[S.cards[slot].num or 0]
    if x then x.gone = true end
    local c, o = S.cards[slot], S.flown
    if not c or not c:IsShown() then return end
    o:Set(id, F.b.ranks[id], E.Text(id, F.b.ranks[id], F.b, nil, D.CARDS[id].aim and F.target or nil))
    o.cx, o.cy, o.t = c.cx, c.cy, 0
    o:SetAlpha(1); o:Show(); F.Place(o)
    for i = slot, E.MAX_HAND - 1 do
        local a, b = S.cards[i], S.cards[i + 1]
        if b:IsShown() then a.cx, a.cy, a.late = b.cx, b.cy, b.late end
    end
end

---------------------------------------------------------------------------
-- Playing events
---------------------------------------------------------------------------
local function reach(i) return S.foe[i].x - HERO_X - 165 - W.TALL[S.foe[i].id] * 0.3 end -- how far the hero charges
local CLAWS = {gnoll = true, spinner = true, bell = true, kiln = true, hydra = true}
-- Archers stay where they are, and every hit of their attacks is an arrow of its own.
local ARCHER = {maelis = true}
local FLIGHT = 0.18
-- Sends the arrow for a hit on its way. Returns the time until it lands.
local function loose(ev)
    local late = F.blows > 0 and 0.05 or 0 -- the string has to come back first
    if late > 0 then S.hero:Shoot(speed(), true) end
    local x, y = HERO_X + 110, GROUND - W.TALL[S.hero.id] * 0.67
    local tx, ty = foeMid(ev.e)
    local function fly(name, size, color)
        local o = burst(name, x, y, size, color, FLIGHT, 0)
        o.to, o.arc, o.t = {tx - 30, ty}, 14, -late
        return o
    end
    if ev.school ~= "phys" then fly("glow", 150, D.SCHOOLS[ev.school].color) end
    local o = fly("shaft", 190, {1, 1, 1})
    o.tex:SetBlendMode("BLEND")
    o.lean = math.atan2(y - ty, tx - 30 - x)
    ev.flown = true
    ns.Sound("bow")
    return late + FLIGHT
end
local HANDLERS = {
    play = function(ev)
        local c = D.CARDS[ev.card]
        local x, y = heroMid()
        local col = c.school and D.SCHOOLS[c.school].color or {0.6, 0.75, 1}
        if (E.Price(ev.card, F.b.ranks[ev.card]) >= 2 or c.x or c.action) and not calm() and not F.cutDone and not F.shown[ev.card] then -- once a fight: the picture first, then the move itself
            F.cutDone = true; F.shown[ev.card] = true
            cutIn(ev.card, col)
            ns.Sound("boom")
            table.insert(queue, 1, ev)
            return 0.6
        end
        F.cutDone = nil
        local foe = ev.e or c.anim == "attack" and F.target
        F.blows = 0
        F.bow = c.anim == "attack" and ARCHER[S.hero.id]
        if F.bow then S.hero:Shoot(speed()); return 0.32 end
        if c.anim == "attack" then
            S.hero:Attack(speed(), foe and reach(foe) or 260)
            dust(HERO_X - 30, 150, 0.6)
        else S.hero:Cast(speed(), not ev.e and c.text:find("Guard")) end
        if c.anim == "cast" and not ev.e then film("fx_power", x, y - 20, 460, 0.6, false, col) end
        if c.anim == "cast" and ev.e then -- a bolt flies over
            local o = burst("glow", x + 90, y - 40, 170, col, 0.3, 0.3)
            o.to = {foeMid(ev.e)}
            local p = film(FILM[c.school] or "fx_impact", x + 90, y - 40, 210, 0.42)
            p.to, p.life, p.t = {foeMid(ev.e)}, 0.36, 0.06
            ns.Sound("cast")
            return 0.32
        end
        ns.Sound(c.anim == "attack" and "swing" or "cast")
        return c.anim == "attack" and 0.3 or 0.16
    end,
    hit = function(ev)
        local x, y = foeMid(ev.e)
        local col = D.SCHOOLS[ev.school].color
        local hard = ev.n >= 14 or ev.mark == 1
        S.foe[ev.e]:Hurt(speed(), hard and not ev.dot)
        if ev.dot then burst("glow", x, y, 260, col, 0.4, 0.6)
        else
            F.blows = (F.blows or 0) + 1
            if F.blows > 1 and S.hero.pose and S.hero.pose.kind == "attack" then S.hero.reach = reach(ev.e); S.hero:Again() end
            if F.bow then -- an arrow leaves no sword cut
            elseif ev.school == "phys" and ev.wide then film("fx_whirl", x, y, hard and 520 or 430, 0.36)
            elseif ev.school == "phys" then film("fx_slash", x - 20, y, hard and 470 or 380, 0.3, false, nil, F.blows % 2 == 0 and 0.9 or -0.15) end
            film(FILM[ev.school], x, y, hard and 430 or 330, 0.42)
            stop(hard and 0.11 or 0.05)
        end
        if ev.n > 0 then float(x, y - 60, ev.n .. (ev.mark == 1 and "!" or ""), col, ev.mark == 1 and 58 or ev.dot and 36 or 48) end
        if ev.mark == 1 and not ev.dot then float(x + 10, y - 110, "Weak spot", W.GOLD, 24)
        elseif ev.mark == -1 and not ev.dot then float(x + 10, y - 110, "Resisted", W.DIM, 24) end
        if ev.stop > 0 then float(x + 70, y - 20, ev.stop .. " blocked", W.BLUE, 24) end
        if not ev.dot then
            shake(ev.n >= 14 and 16 or 6)
            if ev.n >= 14 or ev.mark == 1 then burst("lines", x, y, 640, {1, 1, 1}, 0.3, 0.3) end
        end
        ns.Sound(ev.dot and "tick" or "hit")
        local nxt = queue[1]
        if F.bow and not ev.dot and nxt and nxt.k == "hit" and not nxt.dot then return loose(nxt) end -- the next arrow is off as this one lands
        return 0.24
    end,
    mark = function(ev)
        local x, y = foeMid(ev.e)
        float(x, y - 130, ev.text, D.SCHOOLS[ev.school].color, 27)
        burst("ring", x, y, 220, D.SCHOOLS[ev.school].color, 0.45, 0.7)
        if ev.text == "Frozen!" or ev.text == "Stunned!" then ns.Sound("break"); film("fx_stun", x, y - 40, 340, 0.55) end
        return 0.14
    end,
    slain = function(ev)
        local x, y = foeMid(ev.e)
        S.foe[ev.e]:Die(speed())
        film("fx_impact", x, y, 560, 0.5)
        burst("ring", x, y, 300, {1, 0.95, 0.8}, 0.5, 1.4)
        local left = 0
        for _, e in ipairs(ev.s.e) do if e.hp > 0 then left = left + 1 end end
        if left == 0 then stop(0.3); shake(18); F.white = calm() and 0 or 0.45; burst("lines", x, y, 820, {1, 1, 1}, 0.45, 0.3)
        else stop(0.12); shake(12) end
        dust(S.foe[ev.e].x, W.TALL[S.foe[ev.e].id] * 0.6)
        ns.Sound("slain")
        return left == 0 and 0.75 or 0.55
    end,
    foes = function() F.foesMoved, F.bow = true, nil; S.look:Hide(); return 0.15 end,
    skip = function(ev)
        local x, y = foeMid(ev.e)
        float(x, y - 60, ev.text, W.BLUE, 34)
        ns.Sound("delay")
        return 0.45
    end,
    act = function(ev)
        local x, y = foeMid(ev.e)
        F.actor, F.blows = ev.e, 0
        if ev.hits then S.foe[ev.e]:Attack(speed(), x - HERO_X - 130 - W.TALL[S.foe[ev.e].id] * 0.34); ns.Sound("spell"); dust(x + 30, W.TALL[S.foe[ev.e].id] * 0.45, 0.6)
        else S.foe[ev.e]:Cast(speed()); film("fx_power", x, y - 10, W.TALL[S.foe[ev.e].id] * 1.3, 0.6, false, {1, 0.6, 0.5}); ns.Sound("cast") end
        float(x, S.fplate[ev.e].top + 34, ev.name, W.CREAM, 30, 0.75)
        return ev.hits and 0.3 or 0.4
    end,
    hurt = function(ev)
        local x, y = heroMid()
        local foe = F.actor and S.foe[F.actor]
        if foe and not ev.dot and not ev.own then
            F.blows = (F.blows or 0) + 1
            if F.blows > 1 and foe.pose and foe.pose.kind == "attack" then foe:Again() end
        end
        if ev.n > 0 then
            S.hero:Hurt(speed(), ev.n >= 12)
            if ev.dot or ev.own then burst("glow", x, y, 260, D.SCHOOLS[ev.school].color, 0.4, 0.6)
            else
                if ev.school == "phys" then film(CLAWS[foe and foe.id] and "fx_claw" or "fx_slash", x + 20, y, 400, 0.3, true) end
                film(FILM[ev.school], x + 10, y, ev.n >= 12 and 470 or 350, 0.42, true)
                stop(ev.n >= 12 and 0.1 or 0.05)
            end
            float(x, y - 70, "-" .. ev.n, ev.dot and D.SCHOOLS[ev.school].color or W.RED, 50)
            if not ev.own then ns.Sound("hurt"); shake(ev.n >= 12 and 16 or 7) end
            if ev.n >= 12 then burst("lines", x, y, 640, {1, 0.9, 0.85}, 0.3, 0.3) end
        end
        if ev.stop > 0 then
            film("fx_guard", x + 40, y, 420, 0.4)
            if ev.n == 0 then S.hero:Cast(speed(), true) end
            float(x + 80, y - 20, ev.stop .. " blocked", W.BLUE, 25)
            ns.Sound("block")
        end
        return 0.26
    end,
    curse = function(ev)
        local x, y = heroMid()
        float(x, y - 120, ev.text, D.SCHOOLS[ev.school].color, 28)
        return 0.25
    end,
    dodge = function(ev)
        local x, y = heroMid()
        film("fx_shadow", x, y, 380, 0.4, true)
        float(x, y - 70, "Dodged", W.BLUE, 36)
        ns.Sound("swing")
        return 0.28
    end,
    guard = function(ev)
        local x, y = heroMid()
        film("fx_guard", x, y, 440, 0.5)
        float(x, y - 60, "+" .. ev.n .. " Guard", W.BLUE, 32)
        ns.Sound("ward")
        return 0.14
    end,
    foeguard = function(ev)
        local x, y = foeMid(ev.e)
        film("fx_guard", x, y, W.TALL[S.foe[ev.e].id] * 1.3, 0.5, true)
        float(x, y - 40, "+" .. ev.n .. " Guard", W.BLUE, 30)
        ns.Sound("ward")
        return 0.25
    end,
    buff = function(ev)
        local x, y = heroMid()
        film("fx_power", x, y - 20, 460, 0.6)
        float(x, y - 110, ev.text, W.GOLD, 28)
        ns.Sound("pick")
        return 0.22
    end,
    heal = function(ev)
        local x, y = heroMid()
        film("fx_drain", x, y, 420, 0.5)
        float(x, y - 90, "+" .. ev.n .. " health", W.GREEN, 30)
        return 0.15
    end,
    warn = function(ev)
        banner(ev.text, W.RED, 3.2, 34)
        ns.Sound("rage")
        return 0.6
    end,
    over = function(ev)
        if ev.won then S.hero:Cheer() end
        banner(ev.won and "Victory" or "You have fallen", ev.won and W.GOLD or W.RED, 1.8)
        ns.Sound(ev.won and "win" or "lose")
        return 1.6
    end,
}

local function flush()
    for _, ev in ipairs(F.b.ev) do queue[#queue + 1] = ev end
    F.b.ev = {}
end

-- What is under the mouse now that things stand still again.
local function under()
    for i, c in ipairs(S.cards) do if c:IsShown() and c:IsMouseOver() then F.over = i end end
end
local function ready()
    draw(E.Snap(F.b))
    if F.b.over then ns.Screens.FightDone(); return end
    if F.foesMoved then F.lock, F.dealt = F.clock + 0.45, nil; F.Hand() end -- clicks meant to hurry the monsters must not play the next turn
    F.foesMoved = nil
    while F.queue[1] and not busy() do -- what was asked for while the last card still played, in that order
        local x = table.remove(F.queue, 1)
        F.rush = nil
        if x == "end" then F.queue = {}; F.EndTurn()
        elseif x.act then F.Act(x.act, x.target)
        else for i, c in ipairs(S.cards) do if c:IsShown() and c.num == x.num then F.PlaySlot(i, nil, x.target); break end end end
    end
    if busy() then return end
    F.queue = {}
    F.Number()
    under()
    F.Hover()
    F.TipMeter()
    if F.over and S.cards[F.over]:IsShown() then W.Explain(S.cards[F.over]) end
    if F.looking then F.Look(F.looking) elseif F.lookingHero then F.LookHero() end
end
-- True while a click or key still counts as hurrying. Hammering on keeps it so.
local function early()
    if busy() then F.Rush(); return true end
    if (F.lock or 0) > F.clock then F.lock = math.max(F.lock, F.clock + 0.3); return true end
end

function F.Update(dt)
    if not F.b then return end
    F.clock = (F.clock or 0) + dt
    if F.dealt and not busy() and F.clock - (F.used or -9) > 1.2 then -- at rest: count anew
        for _, x in ipairs(F.dealt) do if x.gone then F.dealt = nil; F.Number(); break end end
    end
    if F.lock and F.lock <= F.clock then F.lock = nil; if view and not busy() then F.Hand() end end
    if F.sure and F.clock - F.sure > 3 then F.Unsure() end
    if F.rush then dt = dt * 8; if not busy() then F.rush = nil end end
    local fast = dt * speed()
    local real = dt
    if (F.stop or 0) > 0 then F.stop = F.stop - dt * speed(); fast, real = fast * 0.12, dt * 0.12 end
    local still = calm()
    if not still then for i, g in ipairs(S.fogs) do
        W.Center(g, g:GetParent(), 500 + i * 230 + math.sin(F.clock * 0.13 * i + i) * 220, 560 + i * 40)
        g:SetAlpha(0.1 + 0.05 * math.sin(F.clock * 0.4 + i * 2))
    end end
    for _, m in ipairs(S.moves) do m.glow:SetAlpha(still and 0.7 or 0.6 + 0.35 * math.sin(F.clock * 5)) end
    S.nudge:SetAlpha(still and 0.7 or 0.65 + 0.35 * math.sin(F.clock * 5))
    local blink = calm() and 0.6 or 0.5 + 0.3 * math.sin(F.clock * 8)
    for _, p in ipairs(S.fplate) do p.hp.cut:SetAlpha(blink) end
    S.plate.hp.cut:SetAlpha(blink)
    if S.arrowY and S.arrow:IsShown() and F.target then W.Center(S.arrow, S.arrow:GetParent(), S.foe[F.target].x, S.arrowY + (calm() and 0 or 5 * math.sin(F.clock * 5))) end
    for i = #(F.lands or {}), 1, -1 do -- feet coming down
        local l = F.lands[i]
        l[1] = l[1] - fast
        if l[1] <= 0 then
            dust(l[2], l[3]); if l[4] then shake(l[4]); ns.Sound("boom") end
            table.remove(F.lands, i)
        end
    end
    if (F.white or 0) > 0 then F.white = math.max(0, F.white - dt * 1.6); S.white:SetAlpha(F.white) end
    F.ambient = (F.ambient or 0.4) - fast
    if F.ambient <= 0 and view then -- what clings to the fighters keeps showing
        F.ambient = 0.42
        F.beat = (F.beat or 0) + 1
        local function cling(who, x, y, tall)
            local r = ((F.beat * 37 + x) % 17) / 17 - 0.5
            if (who.burn or 0) > 0 then film("fx_fire", x + r * tall * 0.4, y + tall * 0.22, 150, 0.5) end
            if (who.poison or 0) > 0 and F.beat % 2 == 0 then
                local o = burst("glow", x + r * tall * 0.5, y + tall * 0.1, 46, {0.45, 1, 0.3}, 0.9, 0.2)
                o.to = {x + r * tall * 0.5, y - tall * 0.35}
            end
            if (who.bleed or 0) > 0 and F.beat % 2 == 1 then
                local o = burst("glow", x + r * tall * 0.3, y, 30, {1, 0.12, 0.1}, 0.7, 0.1)
                o.to = {x + r * tall * 0.3, y + tall * 0.45}
            end
            if who.stun and F.beat % 3 == 0 then film("fx_stun", x, y - tall * 0.42, 210, 0.6) end
        end
        for i, e in ipairs(view.e) do
            local g = S.foe[i]
            if e.hp > 0 and g.on and not g.pose then
                local x, y = foeMid(i)
                cling(e, x, y, W.TALL[e.id])
                local cold = (e.chill or 0) > 0
                if cold ~= (g.cold or false) and g.base then
                    g.cold = cold
                    if cold then g:Tint(g.base[1] * 0.62, g.base[2] * 0.82, g.base[3]) else g:Tint(unpack(g.base)) end
                end
            end
        end
        if view.h.hp > 0 and not S.hero.pose then
            local x, y = heroMid()
            cling(view.h, x, y, W.TALL[S.hero.id])
        end
    end
    S.hero:Tick(real)
    local lean = S.hero.dx
    for _, g in ipairs(S.foe) do if g.on then g:Tick(real); lean = lean + g.dx end end
    F.pan = (F.pan or 0) + (ns.Clamp(-lean * 0.035, -20, 20) - (F.pan or 0)) * math.min(1, dt * 7) -- the view follows a charge
    if calm() then F.pan = 0 end
    S.bg:Tick(still and 0 or dt, F.pan)
    S.flash:SetAlpha(calm() and 0 or (S.bg.strike or 0) * 0.2) -- lightning lights the fighters too
    S.plate.hp:Tick(dt)
    for _, p in ipairs(S.fplate) do p.hp:Tick(dt) end
    tickFx(fast)
    for i, c in ipairs(S.cards) do -- the card under the mouse rises
        if c:IsShown() then
            local over = not busy() and F.over
            local want = c.y - (over == i and 34 or 0)
            local wx = c.x + (over and #F.b.hand > 6 and (i > over and 26 or i < over and -26) or 0) -- a full hand makes room for it
            if (c.late or 0) > 0 then c.late = c.late - dt * speed()
            elseif math.abs(c.cy - want) > 0.2 or math.abs(c.cx - wx) > 0.2 then
                local k = math.min(1, dt * 14)
                c.cx, c.cy = c.cx + (wx - c.cx) * k, c.cy + (want - c.cy) * k
                F.Place(c)
            end
        end
    end
    local o = S.flown
    if o.t then
        o.t = o.t + dt * speed() / 0.34
        if o.t >= 1 then o.t = nil; o:Hide()
        else
            o.cx, o.cy = o.cx + (HAND_X + HAND_W / 2 - W.CARD_W / 2 - o.cx) * math.min(1, dt * 5), o.cy - dt * 420 * (1 - o.t)
            o:SetAlpha(1 - o.t * o.t); F.Place(o)
        end
    end
    if wait > 0 then
        wait = wait - fast
        if wait > 0 then return end
        wait = 0
        if #queue == 0 then ready() end
    end
    while #queue > 0 do
        local ev = table.remove(queue, 1)
        if ev.k == "play" and ev.slot and not F.cutDone then F.Fly(ev.slot, ev.card) end
        if ev.k == "hit" and F.bow and not ev.dot and not ev.flown then -- it only hurts once the arrow is there
            table.insert(queue, 1, ev)
            wait = loose(ev)
            return
        end
        draw(ev.s)
        local h = HANDLERS[ev.k]
        local t = h and h(ev) or 0
        if t > 0 then wait = t; return end
        if #queue == 0 then ready() end
    end
end

---------------------------------------------------------------------------
-- The player's side
---------------------------------------------------------------------------
-- Plays what is still moving to its end, quickly.
function F.Rush() if busy() then F.rush = true end end
function F.NextTarget()
    if not view then return end
    for k = 1, 3 do
        local i = ((F.target or 0) + k - 1) % 3 + 1
        if view.e[i] and view.e[i].hp > 0 then return F.Target(i) end
    end
end
function F.Target(i)
    if F.foesMoved or F.lock then early(); return end -- a click to hurry the monsters is not an aim
    F.Rush()
    if not view or not view.e[i] or view.e[i].hp <= 0 then return end
    F.target = i; F.Unsure()
    F.Tip("aim")
    ns.Sound("click")
    F.Aim(); F.Hand(); F.Hover()
end

-- A choice made while the hero's own card still plays waits for it.
local function mayWait() return busy() and F.b and F.b.mine and not F.foesMoved and not F.b.over and F.queue[#F.queue] ~= "end" end
local function line(x)
    if x ~= "end" then x.target = F.target end -- it goes where the player aimed when choosing it
    F.queue[#F.queue + 1] = x
    F.Number()
end
-- Two clicks on one spot in quick succession are one: the next card has slid under the mouse.
local function again(key)
    local x, y = GetCursorPosition()
    local near = math.abs(x - (F.usedX or -99)) < 12 and math.abs(y - (F.usedY or -99)) < 12
    return key == F.usedKey and F.clock - (F.used or -1) < (key and 0.3 or 0.5) and (key or near)
end
local function gone(t)
    if not t or view.e[t] and F.b.e[t].hp > 0 then return end
    local x, y = heroMid()
    float(x, y - 60, "That monster is gone", W.RED, 28)
    F.queue = {}
    return true
end
-- key: the number key that was pressed, or nil for a click; queued: its turn has come,
-- against the monster aimed at when it was chosen
function F.PlaySlot(slot, key, queued)
    local b = F.b
    if not queued then
        if again(key) then return F.Rush() end
        F.used, F.usedKey = F.clock, key
        F.usedX, F.usedY = GetCursorPosition()
        if mayWait() then -- it goes after what is playing now; the numbers stay as they were until the hand is at rest
            local num = key and slot or S.cards[slot].num
            local x = F.dealt and F.dealt[num or 0]
            if x and not x.gone and not x.played and not x.next then x.next = true; line({num = num}) end
        end
        if key then
            local num = slot
            slot = nil
            for i, c in ipairs(S.cards) do if c:IsShown() and c.num == num then slot = i end end
        end
    end
    if early() then return end
    if not b or not b.mine or not slot or not b.hand[slot] then return end
    local id = b.hand[slot]
    if not E.CanPlay(b, slot) then
        local x, y = heroMid()
        float(x, y - 60, "Not enough Energy", W.RED, 28)
        F.queue = {} -- the rest was planned with this one in mind
        return
    end
    if D.CARDS[id].aim and gone(queued) then return end
    local x = F.dealt and F.dealt[S.cards[slot].num or 0]
    if not E.Play(b, slot, queued or F.target) then return end
    if x then x.played = true end
    GameTooltip:Hide()
    local used = ns.db.run.used
    used[id] = (used[id] or 0) + 1
    F.over = nil; F.Unsure()
    F.Tip("play")
    flush()
    F.Hover()
end

function F.Act(k, queued)
    local b = F.b
    if mayWait() and not E.CanAct(b) then float(HERO_X, select(2, heroMid()) - 60, "The meter is not full", W.RED, 28) elseif mayWait() then line({act = k}) end
    if early() then return end
    if not b or not b.mine then return end
    local id = D.HEROES[b.hero].actions[k]
    if not E.CanAct(b) then
        local x, y = heroMid()
        float(x, y - 60, "The meter is not full", W.RED, 28)
        return
    end
    if D.CARDS[id].aim and gone(queued) then return end
    local t = queued or F.target
    if D.CARDS[id].stuns and E.Steady(b, t) then -- the meter would be half wasted: asks first, like End turn
        local q = F.askAct
        local yes = q and q.k == k and q.target == t and F.clock - q.at > 0.6
        F.Unsure()
        F.askAct = {k = k, target = t, at = F.clock}
        if not yes then
            F.queue = {}
            S.moves[k].name:SetText("|cffff5040Use anyway?|r")
            local x, y = foeMid(t)
            float(x, y - 60, "Can't be stunned yet", W.RED, 28, 2)
            return
        end
    end
    if not E.Act(b, k, t) then return end
    b.acted = b.turn
    local used = ns.db.run.used
    used[id] = (used[id] or 0) + 1
    F.over = nil; F.Unsure()
    flush()
    F.Hover()
end

-- The question on the End turn button is off the table.
function F.Unsure()
    F.sure = nil; S.finish:Label("End turn")
    if F.askAct then S.moves[F.askAct.k].name:SetText(D.CARDS[S.moves[F.askAct.k].id].name); F.askAct = nil end
end
function F.EndTurn()
    if mayWait() then line("end") end
    if early() then return end
    local b = F.b
    if not b or not b.mine then return end
    local _, _, ask = E.Foresee(b)
    if b.played == 0 and b.acted ~= b.turn then for i in ipairs(b.hand) do ask = ask or E.CanPlay(b, i) end end
    if ask then -- a turn that would kill, or in which nothing was done, asks once more
        local yes = F.sure and F.clock - F.sure > 0.6 -- every press that comes sooner starts the wait again
        F.sure = F.clock
        if not yes then
            S.finish:Label("|cffff5040End anyway?|r")
            ns.Sound("rage")
            return
        end
    end
    E.EndTurn(F.b)
    F.over, F.queue, F.dealt = nil, {}, nil; F.Unsure()
    F.Tip("end")
    flush()
    F.Hover()
end

function F.Hover()
    for i, c in ipairs(S.cards) do
        c:SetFrameLevel(F.over == i and 56 or 32 + i * 2)
    end
    F.Narrow()
    F.Preview()
end

-- Shows on the bars what the card under the mouse would do.
function F.Preview()
    local b = F.b
    if not b or not view then return end
    local after = not busy() and b.mine and (F.act and E.Try(b, nil, F.target, F.act) or F.over and b.hand[F.over] and E.Try(b, F.over, F.target))
    for i, p in ipairs(S.fplate) do
        local e, x = b.e[i], after and after.e[i]
        local n = x and e.hp - x.hp or 0
        p.hp:Forecast(n > 0 and x.hp / x.max or nil)
        p.loss:SetText(n > 0 and (x.hp <= 0 and "KO" or "-" .. n) or "")
    end
    if not busy() and view.mine then F.Danger(after or b) end
end

function F.Piles(anchor)
    local b = F.b
    if not b then return end
    GameTooltip:SetOwner(anchor, "ANCHOR_TOPLEFT")
    for _, x in ipairs({{"Draw pile", b.draw}, {"Discard pile", b.discard}}) do -- by name, so the order stays a secret
        local n, t = {}, {}
        for _, id in ipairs(x[2]) do n[id] = (n[id] or 0) + 1 end
        for id, k in pairs(n) do t[#t + 1] = D.CARDS[id].name .. (k > 1 and " x" .. k or "") end
        table.sort(t)
        GameTooltip:AddLine(x[1])
        GameTooltip:AddLine(#t > 0 and table.concat(t, ", ") or "Empty", 1, 1, 1, true)
    end
    GameTooltip:Show()
end

local EXPLAIN = {sunder = "Every hit on it does %d more.", weak = "Weakened: its hits do a quarter less. Turns: %d.", power = "Its hits do %d more.", guard = "Guard stops the next %d damage."}
local TICKS = {bleed = ", half as much again when it attacks", burn = "", poison = ", and does not fall while it is weakened"}
local function gold(t) return "|cffffd133" .. t .. "|r" end
-- A monster's move in a few words.
local function says(e, m, n, times)
    local t = {}
    if m.n then t[1] = n .. (times > 1 and " x" .. times or "") .. " " .. D.SCHOOLS[m.school].name .. " damage" end
    if m.poison then t[#t + 1] = "Poison " .. m.poison end
    if m.weaken then t[#t + 1] = "weakens you for " .. turns(m.weaken) end
    if m.guard then t[#t + 1] = "gains " .. math.floor(m.guard * e.k + 0.5) .. " Guard" end
    if m.buff then t[#t + 1] = "gains " .. m.buff .. " Power" end
    if m.buffall then t[#t + 1] = "all monsters gain " .. m.buffall .. " Power" end
    if #t == 0 then t[1] = "does nothing" end
    return m.name .. ", " .. table.concat(t, ", ")
end
local function showLook(x, name, t, tall)
    local k = S.look
    k.name:SetText(name)
    k.body:SetText(table.concat(t, "\n"))
    k:SetHeight(66 + k.body:GetStringHeight())
    k:ClearAllPoints()
    if tall and k:GetHeight() > 330 then x = x - 250 - tall * 0.42 end -- a long one stands beside the monster, not on it
    k:SetPoint("TOPLEFT", F.frame, "TOPLEFT", ns.Clamp(x - 230, 204, 1066), -math.max(90, math.min(GROUND - 106, 708 - 66 - k.body:GetStringHeight()))) -- never over the hand
    k:Show()
end
function F.Look(i)
    F.looking, F.lookingHero = i, nil
    local e = i and view and view.e[i]
    if not e or e.hp <= 0 then S.look:Hide(); return end
    local d = D.FOES[e.id]
    local t = {}
    if view.mine and not F.b.over and F.b.e[i].hp > 0 then
        local real = F.b.e[i]
        local m, n, times = E.Intent(F.b, i)
        t[1] = gold("Next: ") .. (real.stun and real.stun .. ", so it loses its move" or says(e, m, n, times)) .. "."
        local now = real.move
        real.move = E.After(real) -- a look at the move after this one
        local m2, n2, t2 = E.Intent(F.b, i)
        real.move = now
        t[2] = gold("Then: ") .. says(e, m2, n2, t2) .. "."
    end
    if e.half and not e.woken then t[#t + 1] = "At " .. (F.b.early and "two thirds" or "half") .. " health it changes its plan." end
    if e.trait then t[#t + 1] = gold(D.TRAITS[e.trait].name .. ": ") .. D.TRAITS[e.trait].text end
    local kinds = {}
    if d.weak then kinds[1] = "Weak to |cff60ff50" .. D.SCHOOLS[d.weak].name .. "|r (half again as much)" end
    if d.tough then kinds[#kinds + 1] = "resists |cffff7060" .. D.SCHOOLS[d.tough].name .. "|r (a third less)" end
    if #kinds > 0 then t[#t + 1] = table.concat(kinds, ", ") end
    for _, s in ipairs(E.DOTS) do if (e[s] or 0) > 0 then t[#t + 1] = W.Glyph(E.DOT_SCHOOL[s], W.TINT[s]) .. s:gsub("^%l", string.upper) .. " " .. e[s] .. ": damage each turn, falling by 1" .. TICKS[s] .. "." end end
    for _, s in ipairs({"guard", "sunder", "weak", "power"}) do
        if (e[s] or 0) > 0 then t[#t + 1] = W.Glyph(s == "sunder" and "forge" or s == "weak" and "shadow" or s, W.TINT[s]) .. EXPLAIN[s]:format(e[s]) end
    end
    if (e.fed or 0) > 0 then t[#t + 1] = "Its Burn does not fall. Turns: " .. e.fed .. "." end
    if (e.chill or 0) > 0 then t[#t + 1] = W.Glyph("frost") .. "Chill " .. e.chill .. ": freezes at " .. E.Freezes(e) .. " and loses a turn." end
    if (e.steady or 0) > 0 then t[#t + 1] = "Can't be stunned or chilled for now. Turns: " .. e.steady .. "." end
    showLook(S.foe[i].x, F.Named(e.id, e.trait), t, W.TALL[e.id])
end
-- The same for the hero.
function F.LookHero()
    F.lookingHero = true
    if not view then return end
    local h, st, t = view.h, F.b.st, {}
    t[1] = "Power " .. h.power .. ": added to your hits, twice for an ability that costs 2 and hits one monster. Armor " .. st.armor + h.tough .. ": taken off Physical hits, up to half."
    if h.guard > 0 then t[#t + 1] = W.Glyph("guard") .. "Guard stops the next " .. h.guard .. " damage, until your next turn." end
    if h.light > 0 then t[#t + 1] = W.Glyph("fire", W.TINT.light) .. "Light: kept until an ability spends it, " .. E.LIGHT .. " at most." end
    if h.wild > 0 then t[#t + 1] = W.Glyph("train") .. "Wild: your abilities' hits do " .. E.WILD + h.moon .. " more, until something turns you Calm." end
    if h.dodge > 0 then t[#t + 1] = W.Glyph("wait") .. "Dodge: until your next turn, hits on you miss. Hits: " .. h.dodge .. "." end
    if h.spikes > 0 then t[#t + 1] = W.Glyph("phys") .. "Spikes: a hit your Guard stops in full deals " .. h.spikes .. " back." end
    if h.poison > 0 then t[#t + 1] = W.Glyph("nature") .. "Poison: " .. E.Soak(F.b, h.poison, "nature") .. " damage as your turn starts. Guard does not stop it." end
    if h.weak > 0 then t[#t + 1] = W.Glyph("shadow", W.TINT.weak) .. "Weakened: your hits do a quarter less. Turns: " .. h.weak .. "." end
    if h.tough > 0 then t[#t + 1] = W.Glyph("armor") .. "This fight: +" .. h.tough .. " Armor and resistances." end
    if F.b.oil then t[#t + 1] = "Weapon oil: a quarter more damage to monsters weak to " .. D.SCHOOLS[F.b.oil].name .. "." end
    if (F.b.owe or 0) > 0 then t[#t + 1] = "Next turn you have " .. F.b.owe .. " Energy less." end
    showLook(HERO_X, D.HEROES[F.b.hero].name, t)
end

---------------------------------------------------------------------------
-- Four short tips in the first fight
---------------------------------------------------------------------------
local TIPS = {
    {484, 130, "Next moves", "Above each monster is what it does next. The number is what every hit will do to you."},
    {484, 464, "Your cards", "Point at a card and the health bars show what it will do. Click to use it. The gem is its Energy cost.", "play"},
    {484, 130, "Aiming", "Click a monster to aim at it. Point at it to see its weak spot.", "aim"},
    {484, 464, "End turn", "When you are done, end your turn. Your Guard stops the hits that follow. Keys: 1 to 8 and Space, see ? above.", "end"},
}
function F.CreateTip(f)
    local t = W.Frame(f, 0, 0, 350, 232, 62)
    t:EnableMouse(true)
    W.Panel(t)
    t.head = W.Text(t, 21, W.GOLD, 22, 16, 220, 30, "LEFT")
    t.count = W.Text(t, 16, W.DIM, 242, 18, 86, 26, "RIGHT", "")
    t.body = W.Text(t, 18, W.CREAM, 22, 48, 308, 104, "LEFT", "")
    t.body:SetJustifyV("TOP")
    t.next = W.Button(t, "Next", 22, 174, 146, 42, function() F.Tip("next") end)
    t.skip = W.Button(t, "Skip tips", 182, 174, 146, 42, function() ns.db.tip = #TIPS + 1; t:Hide() end)
    W.Font(t.next.label, 18); W.Font(t.skip.label, 18)
    t:Hide()
    S.tip = t
end
-- Once, when the Special meter is full for the first time.
function F.TipMeter()
    local db, t = ns.db, S.tip
    if db.metered or t:IsShown() or not E.CanAct(F.b) then return end
    db.metered, F.meterTip = true, true
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", F.frame, "TOPLEFT", 200, -440)
    t.head:SetText("Special"); t.count:SetText(""); t.body:SetText("The meter is full. Click one of the two special moves: it costs no Energy and empties the meter.")
    t.next:Label("Got it"); t.skip:Hide(); t:Show()
end
-- why: "next", or what the player just did, which can answer the tip by itself.
function F.Tip(why)
    local db, t = ns.db, S.tip
    local now = TIPS[db.tip]
    if F.meterTip then F.meterTip = nil; t:Hide() end
    if now and why and db.tip == 1 and why ~= "next" then db.tip = 2; now = TIPS[2] end -- whoever acts has seen the first one
    if now and why and (why == "next" or now[5] == why) then db.tip = db.tip + 1; now = TIPS[db.tip] end
    t:SetShown(now ~= nil)
    if not now then return end
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", F.frame, "TOPLEFT", now[1], -now[2])
    t.head:SetText(now[3]); t.body:SetText(now[4]); t.count:SetText(db.tip .. " of " .. #TIPS)
    t.next:Label(db.tip == #TIPS and "Got it" or "Next"); t.skip:SetShown(db.tip < #TIPS)
end

---------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------
function F.Open(b, step)
    F.b, F.target, F.over, F.act = b, nil, nil, nil
    queue, wait = {}, 0
    F.cutDone, F.shake, S.cut.t, F.stop, F.actor = nil, 0.01, nil, 0, nil
    F.shown, F.sure, F.rush, F.lock, F.foesMoved, F.queue, F.dealt, F.used = {}, nil, nil, nil, nil, {}, nil, nil
    S.cut:Hide(); S.flown:Hide(); S.flown.t = nil
    for _, c in ipairs(S.cards) do c:Hide() end
    b.ev = b.ev or {}
    F.summit = step == D.STEPS
    S.flash:SetAlpha(0)
    S.bg:Set(D.Back(step))
    S.where:SetText(D.PLACES[step])
    local hero = ns.db.run.hero
    S.hero:Set(hero, HERO_X, GROUND, 1)
    S.hero:Wear(ns.db.run.gear)
    S.hero:Show(true)
    S.plate:At(HERO_X, GROUND - W.TALL[hero] - 142)
    S.plate.name:SetText(D.HEROES[hero].name)
    for i, e in ipairs(b.e) do
        local g = S.foe[i]
        g:Set(e.id, LAYOUT[#b.e][i], GROUND - (i == 2 and 4 or 0), -1)
        local h, w = W.TALL[e.id], W.TALL[e.id] * 0.8
        g.hit:SetSize(w, h)
        g.hit:ClearAllPoints()
        g.hit:SetPoint("TOPLEFT", F.frame, "TOPLEFT", g.x - w / 2, -(g.y - h))
        S.fplate[i].top = math.max(84, g.y - h - 142)
        S.fplate[i]:At(g.x, S.fplate[i].top)
        S.fplate[i].name:SetText(F.Named(e.id, e.trait))
        g.base = e.trait and D.TRAITS[e.trait].tint or {1, 1, 1}
        g.cold = nil
        g:Tint(unpack(g.base))
    end
    F.Look(nil)
    for _, o in ipairs(S.floats) do o.t = nil; o.text:Hide() end
    for _, o in ipairs(S.bursts) do o.t = nil; o.tex:Hide() end
    F.bannerT = nil; S.banner:Hide()
    F.frame:Show()
    local fresh = b.turn == 1 and b.played == 0 and #b.ev > 0
    draw(E.Snap(b), true)
    F.ambient, F.white, F.lands = 0.4, 0, {}
    if fresh then -- everyone walks on
        S.hero.dx = -330
        S.hero:Play({{15, 0.3, -70, 0, 7}, {0, 0.16, 0, 0, 12}})
        F.lands[#F.lands + 1] = {0.4, HERO_X, 190}
        for i, e in ipairs(b.e) do
            local g, boss = S.foe[i], D.FOES[e.id].boss
            g.alpha = 0
            if boss then -- a boss drops in from above
                g.dy = 640
                g:Play({{0, 0.22, 0, 640, 40}, {0, 0.3, 0, 0, 11}})
                F.lands[#F.lands + 1] = {0.5, g.x, 420, 20}
            else
                g.dx = 300 + i * 50
                g:Play({{0, 0.08 + 0.12 * i, -(300 + i * 50), 0, 40}, {0, 0.34, 0, 0, 8}})
                F.lands[#F.lands + 1] = {0.36 + 0.12 * i, g.x, 170}
            end
        end
        if D.FOES[b.e[1].id].boss then ns.Sound("rage") end
        banner(D.FOES[b.e[1].id].boss and short(b.e[1].id) or D.PLACES[step], D.FOES[b.e[1].id].boss and W.RED or W.GOLD, 1.4)
    end
    b.ev = {}
    wait = 0.05
    F.Tip()
end
function F.Close()
    F.b, view = nil, nil
    S.tip:Hide()
    queue, wait = {}, 0
    F.frame:Hide()
end
