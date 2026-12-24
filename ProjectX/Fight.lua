-- Project X: the fight screen. The Engine decides everything at once and
-- leaves a list of events; this file plays them back one after another.
local ADDON, ns = ...
local W, E, D = ns.W, ns.Engine, ns.Data
local F = {}
ns.Fight = F

local GROUND = 742
local HERO_X = {brakka = 590, zefti = 135, ilvane = 325}
local LAYOUT = { -- monster centres by how many places are in use
    [1] = {1130}, [2] = {1010, 1330}, [3] = {960, 1180, 1390},
    boss = {1190, 905, 1430},
}
local RAIL_X, BEAT, BEATS, LANE_Y = 250, 112, 10, 128
local function beatX(b) return RAIL_X + ns.Clamp(b, 0, BEATS + 0.3) * BEAT end

local S = {} -- widgets
F.S = S
local view   -- the snapshot now on screen
local queue, wait = {}, 0
local viewNow = 0

local function speed() return ns.db.settings.speed end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
local function heroPlate(parent, x, y)
    local p = W.Frame(parent, x - 95, y, 190, 60, 40)
    p.x, p.y = x, y
    p.name = W.Text(p, 19, W.CREAM, -30, 0, 250, 24)
    p.hp = W.Bar(p, 15, 27, 160, 18, {0.46, 0.7, 0.28})
    p.threat = W.Tex(p, "threat", -10, 22, 28, 28, "OVERLAY")
    p.ward = W.Tex(p, "ward", 170, 17, 38, 38, "OVERLAY")
    p.wardN = W.Text(p, 17, {1, 1, 1}, 169, 17, 40, 38)
    p.note = W.Text(p, 15, W.GOLD, -40, 50, 270, 20)
    return p
end

local function foePlate(parent)
    local p = W.Frame(parent, 0, 0, 220, 76, 40, "Button")
    p.name = W.Text(p, 19, W.CREAM, -30, 0, 280, 24)
    p.hp = W.Bar(p, 20, 27, 180, 18, {0.8, 0.27, 0.26})
    p.ward = W.Tex(p, "ward", 196, 17, 38, 38, "OVERLAY")
    p.wardN = W.Text(p, 17, {1, 1, 1}, 195, 17, 40, 38)
    p.brk = W.Bar(p, 20, 52, 180, 14, {1, 0.76, 0.3}, 14)
    return p
end

function F.Create(stage)
    local f = W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 5)
    F.frame = f
    S.bg = W.Tex(f, "stage", 0, 0, W.WIDTH, W.HEIGHT, "BACKGROUND")
    local air = W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 6)
    S.glows = {}
    for i, c in ipairs({{172, 112}, {395, 180}, {242, 300}, {525, 280}, {139, 403}, {1250, 250}, {1345, 320}, {1492, 430}}) do
        local g = W.Tex(air, "glow", c[1] - 60, c[2] - 60, 120, 120, "ARTWORK", true)
        g:SetVertexColor(1, 0.72, 0.32)
        S.glows[i] = g
    end
    S.fogs = {}
    for i = 1, 4 do
        local g = W.Tex(air, "fog", 0, 0, 1000, 420, "BORDER")
        g:SetVertexColor(0.6, 0.4, 0.82)
        S.fogs[i] = g
    end

    -- figures, back to front
    local actors = W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 8)
    S.target = W.Tex(actors, "ring", 0, 0, 240, 60, "BACKGROUND", true)
    S.target:SetVertexColor(1, 0.7, 0.3)
    S.light = W.Tex(actors, "glow", 0, 0, 420, 420, "BORDER", true)
    S.light:SetVertexColor(1, 0.72, 0.3)
    S.fig, S.foe, S.plate, S.fplate = {}, {}, {}, {}
    for i, id in ipairs({"zefti", "ilvane", "brakka"}) do
        local layer = W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 9 + i)
        local k
        for n, h in ipairs(D.PARTY) do if h == id then k = n end end
        S.fig[k] = W.Figure(layer)
        S.fig[k]:Set(id, HERO_X[id], GROUND - (id == "zefti" and 16 or id == "ilvane" and 6 or 0), 1)
        S.fig[k]:Show(true)
        S.plate[k] = heroPlate(f, HERO_X[id] + (id == "ilvane" and 20 or 0), GROUND - W.TALL[id] - 74)
        S.plate[k].name:SetText(D.HEROES[id].name)
    end
    for i = 1, E.MAX_FOES do
        local hit = W.Frame(f, 0, 0, 200, 300, 14, "Button")
        S.foe[i] = W.Figure(W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 12 + (i == 1 and 0 or 1)))
        S.foe[i].hit = hit
        S.fplate[i] = foePlate(f)
        local function pick() F.Target(i) end
        hit:SetScript("OnClick", pick); S.fplate[i]:SetScript("OnClick", pick)
        local function over() F.overFoe = i; F.Hover() end
        local function out() if F.overFoe == i then F.overFoe = nil; F.Hover() end end
        hit:SetScript("OnEnter", over); hit:SetScript("OnLeave", out)
        S.fplate[i]:SetScript("OnEnter", over); S.fplate[i]:SetScript("OnLeave", out)
    end
    S.pips = {} -- bombs lying at a monster's feet
    local pipLayer = W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 16)
    for i = 1, 10 do
        local p = {tex = W.Tex(pipLayer, "bomb", 0, 0, 50, 50), num = W.Text(pipLayer, 20, {0.25, 0.1, 0.05}, 0, 0, 50, 24, "CENTER", "")}
        p.num:SetShadowColor(0, 0, 0, 0)
        S.pips[i] = p
    end

    -- the timeline
    local top = W.Frame(f, 0, 0, W.WIDTH, 240, 20)
    local shade = W.Tex(top, "fade", 0, 0, W.WIDTH, 240, "BACKGROUND")
    shade:SetVertexColor(0.05, 0.03, 0.08)
    W.Tex(top, "rail", RAIL_X - 40, 86, BEAT * BEATS + 80, 14, "ARTWORK")
    for i = 0, BEATS do
        W.Solid(top, beatX(i) - 2, 82, 4, 22, 0.17, 0.1, 0.07, 1, "OVERLAY")
        local t = W.Text(top, 16, {0.86, 0.74, 0.55}, beatX(i) - 30, 104, 60, 20)
        t:SetText(i == 0 and "now" or "+" .. i)
    end
    S.where = W.Text(top, 19, W.GOLD, 16, 74, 190, 40, "LEFT")
    S.marks, S.lanes = {}, {}
    for i = 1, 13 do
        local m = W.Frame(top, 0, 20, 58, 68, 22 + i)
        m.stem = W.Solid(m, 28, 54, 3, 14, 0.91, 0.72, 0.36, 1, "BACKGROUND")
        m.face = W.Tex(m, nil, 0, 0, 58, 58, "ARTWORK")
        S.marks[i] = m
    end
    S.ghost = W.Frame(top, 0, 20, 58, 68, 21)
    S.ghost.face = W.Tex(S.ghost, nil, 0, 0, 58, 58, "ARTWORK")
    S.ghost:SetAlpha(0.5)
    for i = 1, E.MAX_FOES do
        local l = W.Frame(top, RAIL_X, LANE_Y + (i - 1) * 32, BEAT * BEATS, 27, 22)
        l.back = W.Solid(l, 0, 0, 100, 27, 0.35, 0.06, 0.12, 0.95, "BACKGROUND")
        l.fill = W.Tex(l, "bar", 0, 2, 100, 23, "BORDER")
        l.fill:SetVertexColor(0.78, 0.24, 0.26)
        l.stop = W.Solid(l, 0, -3, 5, 33, 1, 0.62, 0.45, 1, "ARTWORK")
        l.name = W.Text(l, 17, {1, 0.95, 0.88}, 8, 0, 260, 27, "LEFT")
        l.who = {}
        for k = 1, 3 do l.who[k] = W.Tex(l, nil, 0, 0, 30, 30, "ARTWORK") end
        l.dmg = W.Text(l, 17, W.RED, 0, 0, 200, 27, "LEFT")
        S.lanes[i] = l
    end

    -- the hand
    local low = W.Frame(f, 0, 744, W.WIDTH, 280, 30)
    local dark = W.Tex(low, "fade", 0, 0, W.WIDTH, 280, "BACKGROUND")
    dark:SetTexCoord(0, 1, 1, 0)
    dark:SetVertexColor(0.05, 0.03, 0.08)
    S.low = low
    S.cards = {}
    for i = 1, 3 do
        local c = W.Card(low)
        c.x, c.y, c.slot = 394 + (i - 1) * 256, 18, i
        c.cy = c.y
        c:SetPoint("TOPLEFT", low, "TOPLEFT", c.x, -c.y)
        c:SetFrameLevel(32 + i)
        c:SetHitRectInsets(0, 0, 0, -18) -- so it doesn't slip off the mouse as it rises
        c:SetScript("OnEnter", function() F.over = i; F.Hover() end)
        c:SetScript("OnLeave", function() if F.over == i then F.over = nil; F.Hover() end end)
        c:SetScript("OnClick", function() F.PlaySlot(i) end)
        S.cards[i] = c
    end
    local L = W.Frame(low, 36, 60, 312, 204, 31)
    W.Tex(L, "panel", 0, 0, 312, 204, "BACKGROUND")
    S.left = L
    L.title = W.Text(L, 23, W.GOLD, 18, 10, 276, 30, "LEFT")
    L.body = W.Text(L, 16, W.CREAM, 18, 42, 276, 62, "LEFT", "")
    L.body:SetJustifyV("TOP")
    L.info = W.Text(L, 16, W.BLUE, 18, 108, 276, 22, "LEFT", "")
    S.brace = W.Button(L, "Brace (1)", 56, 138, 200, 50, function() F.PlaySlot(0) end)
    S.brace.enter = function() F.over = 0; F.Hover() end
    S.brace.leave = function() if F.over == 0 then F.over = nil; F.Hover() end end
    local R = W.Frame(low, 1188, 60, 312, 204, 31)
    W.Tex(R, "panel", 0, 0, 312, 204, "BACKGROUND")
    S.right = R
    R.title = W.Text(R, 23, W.GOLD, 18, 10, 276, 30, "LEFT")
    R.lines = {}
    for i = 1, 6 do R.lines[i] = W.Text(R, 16, W.CREAM, 18, 40 + (i - 1) * 25, 280, 24, "LEFT", "") end

    -- effects
    local fx = W.Frame(f, 0, 0, W.WIDTH, W.HEIGHT, 60)
    S.fx, S.floats, S.bursts = fx, {}, {}
    for i = 1, 14 do S.floats[i] = {text = W.Text(fx, 40, W.GOLD)} S.floats[i].text:Hide() end
    for i = 1, 14 do S.bursts[i] = {tex = fx:CreateTexture(nil, "ARTWORK")} S.bursts[i].tex:Hide() end
    S.banner = W.Text(fx, 54, W.GOLD, 268, 330, 1000, 80)
    S.banner:Hide()
    f:Hide()
end

---------------------------------------------------------------------------
-- Effects
---------------------------------------------------------------------------
local function float(x, y, text, color, size)
    local pick = S.floats[1]
    for _, o in ipairs(S.floats) do
        if not o.t then pick = o; break end
        if o.t > (pick.t or 0) then pick = o end
    end
    -- keep numbers that appear together apart
    for _, o in ipairs(S.floats) do
        if o.t and o ~= pick and o.t < 0.35 and math.abs(o.x - x) < 90 and math.abs(o.y - y) < 40 then y = y - 42 end
    end
    pick.t, pick.x, pick.y, pick.life = 0, x, y, 1.15
    pick.text:SetFont(STANDARD_TEXT_FONT, size or 40, "THICKOUTLINE")
    pick.text:SetText(text)
    pick.text:SetTextColor(color[1], color[2], color[3])
    pick.text:Show()
end

local function burst(name, x, y, size, color, life, grow, spin)
    local pick = S.bursts[1]
    for _, o in ipairs(S.bursts) do if not o.t then pick = o; break end end
    pick.t, pick.x, pick.y, pick.size, pick.life, pick.grow, pick.spin, pick.c = 0, x, y, size, life or 0.4, grow or 0.6, spin or 0, color
    pick.to = nil
    pick.tex:SetTexture(ns.PATH .. name)
    pick.tex:SetBlendMode(name == "bomb" and "BLEND" or "ADD")
    pick.tex:SetVertexColor(color[1], color[2], color[3])
    pick.tex:Show()
    return pick
end

local function tickFx(dt)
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
            else
                local x, y = o.x, o.y
                if o.to then x = x + (o.to[1] - x) * k; y = y + (o.to[2] - y) * k - math.sin(k * math.pi) * 170 end
                W.Center(o.tex, S.fx, x, y)
                local s = o.size * (1 + o.grow * (1 - (1 - k) ^ 2))
                o.tex:SetSize(s, s)
                o.tex:SetRotation(o.spin * o.t)
                o.tex:SetAlpha(o.to and 1 or 1 - k * k)
            end
        end
    end
    if F.bannerT then
        F.bannerT = F.bannerT - dt
        S.banner:SetAlpha(ns.Clamp(F.bannerT * 2, 0, 1))
        if F.bannerT <= 0 then F.bannerT = nil; S.banner:Hide() end
    end
end
local function banner(text, color, secs)
    S.banner:SetText(text)
    S.banner:SetTextColor(color[1], color[2], color[3])
    S.banner:SetAlpha(1); S.banner:Show()
    F.bannerT = secs or 1.4
end

---------------------------------------------------------------------------
-- Drawing a snapshot
---------------------------------------------------------------------------
local function spots()
    local n = #view.e
    for _, e in ipairs(view.e) do if D.FOES[e.id].boss then return LAYOUT.boss end end
    return LAYOUT[n] or LAYOUT[3]
end
local function foeX(i) return S.foe[i].x end
local function foeMid(i) return S.foe[i].x, S.foe[i].y - W.TALL[S.foe[i].id] * 0.5 end
local function heroMid(i) return S.fig[i].x, S.fig[i].y - W.TALL[S.fig[i].id] * 0.55 end

local function topThreat()
    local best
    for i, h in ipairs(view.h) do if h.hp > 0 and (not best or h.threat > view.h[best].threat) then best = i end end
    return best
end

local function placeFoe(i, e)
    local g = S.foe[i]
    if g.uid ~= e.uid then
        g.uid = e.uid
        g:Set(e.id, spots()[i], GROUND - (i == 2 and 6 or 0), -1)
        g.alpha, g.want = 0, 1
        local h, w = W.TALL[e.id], W.TALL[e.id] * (e.id == "regent" and 0.6 or 0.55)
        g.hit:SetSize(w, h)
        g.hit:ClearAllPoints()
        g.hit:SetPoint("TOPLEFT", F.frame, "TOPLEFT", g.x - w / 2, -(g.y - h))
        S.fplate[i]:ClearAllPoints()
        S.fplate[i]:SetPoint("TOPLEFT", F.frame, "TOPLEFT", g.x - 110, -(g.y - h - 82))
        S.fplate[i].name:SetText(D.FOES[e.id].name)
        S.fplate[i].fresh = true
    end
end

local function draw(s, instant)
    view = s
    local top = topThreat()
    for i, h in ipairs(s.h) do
        local p = S.plate[i]
        local r = F.b.h[i]
        p.hp:Set(h.hp / r.max, h.hp .. " / " .. r.max, instant)
        p.threat:SetShown(i == top)
        p.ward:SetShown(h.ward > 0); p.wardN:SetText(h.ward > 0 and h.ward or "")
        local note = {}
        if h.hp <= 0 then note[1] = "|cffff7060down|r" end
        if h.light > 0 then note[#note + 1] = h.light .. " Light" end
        if h.dodge > 0 then note[#note + 1] = "Dodge" .. (h.dodge > 1 and " x" .. h.dodge or "") end
        if h.edge then note[#note + 1] = "Double damage" end
        if h.power then note[#note + 1] = "Bombs +" .. h.power end
        p.note:SetText(table.concat(note, "   "))
        S.fig[i].want = h.hp > 0 and 1 or 0.25
        if instant then S.fig[i].alpha = S.fig[i].want end
    end
    for i = 1, E.MAX_FOES do
        local e, g, p = s.e[i], S.foe[i], S.fplate[i]
        g:Show(e ~= nil)
        local up = e ~= nil and e.hp > 0
        g.hit:SetShown(up); p:SetShown(up)
        if e then
            placeFoe(i, e)
            if instant then g.alpha = 1 end
            g.want = up and 1 or 0
            if instant and not up then g.alpha = 0 end
            p.hp:Set(e.hp / e.max, e.hp .. " / " .. e.max, instant or p.fresh)
            p.fresh = nil
            p.ward:SetShown(e.ward > 0); p.wardN:SetText(e.ward > 0 and e.ward or "")
            p.brk:SetShown(e.cast ~= nil)
            if e.cast then p.brk:Set(e.cast.brk / e.cast.full, "Break " .. math.ceil(e.cast.brk), instant) end
        end
    end
    F.Aim()
    F.Rail()
end

-- Keeps a living monster targeted, by default the one whose spell is next.
function F.Aim()
    local e = F.target and view.e[F.target]
    if not e or e.hp <= 0 then
        local best, at
        for i, x in ipairs(view.e) do
            if x.hp > 0 then
                local l = x.cast and x.cast.land or 1e9
                if not best or l < at then best, at = i, l end
            end
        end
        F.target = best
    end
    S.target:SetShown(F.target ~= nil)
    if F.target then
        local g = S.foe[F.target]
        local w = W.TALL[g.id] * 0.8
        S.target:SetSize(w, w * 0.24)
        W.Center(S.target, S.target:GetParent(), g.x, g.y - 4)
    end
end

-- Portraits, bombs and spells along the timeline, relative to viewNow.
function F.Rail()
    local used, seen = 0, {}
    local function mark(face, at, small)
        used = used + 1
        local m = S.marks[used]
        if not m then return end
        -- things on the same beat are fanned out
        local key = math.floor(at * 4 + 0.5)
        local n = seen[key] or 0
        seen[key] = n + 1
        m.face:SetTexture(ns.PATH .. face)
        m:ClearAllPoints()
        m:SetPoint("TOPLEFT", S.marks[1]:GetParent(), "TOPLEFT", beatX(at - viewNow) - 29 + n * 34, -20)
        m:SetFrameLevel(40 - used)
        m.stem:SetShown(n == 0)
        m:SetAlpha(at - viewNow > BEATS and 0.4 or 1)
        m:Show()
    end
    for i, h in ipairs(view.h) do if i == view.active and h.hp > 0 then mark("face_" .. D.PARTY[i], h.ready) end end
    for i, h in ipairs(view.h) do if i ~= view.active and h.hp > 0 then mark("face_" .. D.PARTY[i], h.ready) end end
    for _, x in ipairs(view.bombs) do mark("face_bomb", x.at) end
    for i = used + 1, #S.marks do S.marks[i]:Hide() end

    for i = 1, E.MAX_FOES do
        local l, e = S.lanes[i], view.e[i]
        local c = e and e.hp > 0 and e.cast
        l:SetShown(c and true or false)
        if c then
            local x1 = beatX(c.land - viewNow) - RAIL_X
            l.back:SetWidth(math.max(4, x1))
            l.fill:SetWidth(math.max(2, x1 * (1 - c.brk / c.full)))
            l.fill:SetShown(c.brk < c.full)
            l.stop:ClearAllPoints(); l.stop:SetPoint("TOPLEFT", l, "TOPLEFT", x1 - 2, 3)
            l.name:SetText(D.FOES[e.id].name:gsub("^The ", "") .. ": " .. c.name)
            local nw = l.name:GetStringWidth() + 16
            local x = math.max(x1, nw) + 8
            for k = 1, 3 do
                local w = l.who[k]
                w:SetShown(c.who[k] ~= nil)
                if c.who[k] then
                    w:SetTexture(ns.PATH .. "face_" .. D.PARTY[c.who[k]])
                    w:ClearAllPoints(); w:SetPoint("TOPLEFT", l, "TOPLEFT", x, 1)
                    x = x + 26
                end
            end
            l.dmg:ClearAllPoints(); l.dmg:SetPoint("TOPLEFT", l, "TOPLEFT", x + (c.dmg and 10 or 0), 0)
            l.dmg:SetText(c.dmg or (c.text or ""):gsub("%.$", ""))
        end
    end
    for i, p in ipairs(S.pips) do
        local x = view.bombs[i]
        p.tex:SetShown(x ~= nil); p.num:SetShown(x ~= nil)
        if x then
            local n = 0
            for j = 1, i - 1 do if view.bombs[j].t == x.t then n = n + 1 end end
            local gx = x.t > 0 and foeX(x.t) or 830
            local px, py = gx - 62 + n * 44, GROUND - 14
            W.Center(p.tex, p.tex:GetParent(), px, py)
            p.num:ClearAllPoints(); p.num:SetPoint("CENTER", p.tex, "CENTER", 0, -4)
            p.num:SetText(math.max(0, math.ceil(x.at - viewNow - 0.05)))
        end
    end
end

---------------------------------------------------------------------------
-- Playing events
---------------------------------------------------------------------------
local ANIM = {cast = 0.45, attack = 0.32}
local HANDLERS = {
    play = function(ev)
        local c = D.CARDS[ev.card]
        local g = S.fig[ev.h]
        if c.anim == "attack" then g:Attack(speed()) else g:Cast(speed()) end
        local x, y = heroMid(ev.h)
        if c.anim == "cast" then burst("glow", x, y, 240, {1, 0.75, 0.35}, 0.6, 0.8) end
        float(S.plate[ev.h].x, S.plate[ev.h].y - 22, c.name, W.CREAM, 26)
        ns.Sound(c.anim == "attack" and "swing" or "cast")
        return ANIM[c.anim]
    end,
    brace = function(ev) S.fig[ev.h]:Cast(speed()); ns.Sound("cast"); return 0.2 end,
    hit = function(ev)
        local x, y = foeMid(ev.e)
        S.foe[ev.e]:Hurt(speed())
        burst("star", x - 20, y, 170, {1, 0.8, 0.35}, 0.35, 0.8, 1.5)
        burst("slash", x, y, 260, {1, 0.95, 0.85}, 0.22, 0.4)
        if ev.n > 0 then float(x, y - 60, ev.n, W.GOLD, 48) end
        if ev.stop > 0 then float(x + 60, y - 30, ev.stop .. " blocked", W.BLUE, 24) end
        ns.Sound("hit")
        return 0.26
    end,
    plant = function(ev)
        local hx, hy = heroMid(ev.h)
        local x = ev.e > 0 and foeX(ev.e) or 830
        local o = burst("bomb", hx + 40, hy - 40, 52, {1, 1, 1}, 0.36 / speed(), 0, 9)
        o.to = {x - 60, GROUND - 14}
        ns.Sound("tick")
        return 0.34
    end,
    boom = function(ev)
        local x = ev.e > 0 and foeX(ev.e) or 1150
        burst("star", x, GROUND - 90, 300, {1, 0.6, 0.2}, 0.5, 1, 1)
        burst("glow", x, GROUND - 90, 420, {1, 0.55, 0.2}, 0.5, 0.7)
        burst("ring", x, GROUND - 90, 160, {1, 0.8, 0.5}, 0.45, 1.8)
        ns.Sound("boom")
        return 0.12
    end,
    ["break"] = function(ev)
        local x, y = foeMid(ev.e)
        burst("ring", x, y, 240, {1, 0.8, 0.4}, 0.7, 1.6)
        burst("star", x, y, 360, {1, 0.85, 0.5}, 0.6, 0.8, -1)
        float(x, y - 120, "Broken!", W.GOLD, 46)
        local l = S.lanes[ev.e]
        burst("star", RAIL_X + 120, LANE_Y + (ev.e - 1) * 32 + 14, 200, {1, 0.7, 0.4}, 0.5, 0.8, 2)
        ns.Sound("break")
        return 0.6
    end,
    slain = function(ev)
        local x, y = foeMid(ev.e)
        burst("glow", x, y, 360, {0.75, 0.5, 1}, 0.9, 0.7)
        ns.Sound("slain")
        return 0.45
    end,
    cast = function(ev) return 0.22 end,
    rage = function(ev)
        local x, y = foeMid(ev.e)
        burst("ring", x, y, 300, {0.8, 0.4, 1}, 1, 2)
        burst("glow", x, y, 600, {0.6, 0.3, 0.9}, 1.2, 0.5)
        banner("The lanterns go out", {0.85, 0.65, 1}, 1.8)
        ns.Sound("rage")
        return 1.2
    end,
    land = function(ev)
        S.foe[ev.e]:Attack(speed())
        local x, y = foeMid(ev.e)
        float(x, y - 150, ev.name, W.RED, 30)
        ns.Sound("spell")
        return 0.42
    end,
    hurt = function(ev)
        local x, y = heroMid(ev.h)
        if ev.n > 0 then
            S.fig[ev.h]:Hurt(speed())
            burst("star", x + 20, y, 200, {1, 0.4, 0.3}, 0.35, 0.7, 1)
            float(x, y - 80, "-" .. ev.n, W.RED, 48)
            ns.Sound("hurt")
        end
        if ev.stop > 0 then
            burst("ring", x, y, 220, {0.5, 0.75, 1}, 0.45, 0.6)
            float(x + 50, y - 40, ev.stop .. " blocked", W.BLUE, 24)
            ns.Sound("block")
        end
        return 0.24
    end,
    dodge = function(ev)
        local x, y = heroMid(ev.h)
        S.fig[ev.h]:Play({{4, 0.3 / speed(), -60}})
        float(x, y - 80, "Dodged!", W.GREEN, 36)
        ns.Sound("swing")
        return 0.3
    end,
    down = function(ev)
        local x, y = heroMid(ev.h)
        float(x, y - 130, D.HEROES[D.PARTY[ev.h]].name .. " falls", W.RED, 34)
        ns.Sound("down")
        return 0.8
    end,
    ward = function(ev)
        local x, y = heroMid(ev.h)
        burst("ring", x, y, 260, {0.5, 0.75, 1}, 0.5, 0.4)
        float(x, y - 60, "+" .. ev.n, W.BLUE, 34)
        ns.Sound("ward")
        return 0.1
    end,
    foeward = function(ev)
        local x, y = foeMid(ev.e)
        burst("ring", x, y, 300, {0.5, 0.75, 1}, 0.5, 0.4)
        ns.Sound("ward")
        return 0.25
    end,
    light = function(ev)
        local x, y = heroMid(ev.h)
        burst("glow", x - 80, y + 20, 260, {1, 0.8, 0.4}, 0.6, 0.6)
        float(x - 90, y + 10, "+" .. ev.n .. " Light", W.GOLD, 24)
        return 0.08
    end,
    buff = function(ev)
        local x, y = heroMid(ev.h)
        burst("glow", x, y, 260, {1, 0.8, 0.5}, 0.5, 0.6)
        float(x, y - 110, ev.text, W.GREEN, 26)
        ns.Sound("cast")
        return 0.25
    end,
    delay = function(ev)
        local x, y = foeMid(ev.e)
        float(x, y - 110, "+" .. ev.n .. (ev.n == 1 and " beat" or " beats"), W.BLUE, 32)
        burst("ring", x, y, 200, {0.7, 0.85, 1}, 0.5, 0.8)
        ns.Sound("delay")
        return 0.3
    end,
    nodelay = function(ev)
        local x, y = foeMid(ev.e)
        float(x, y - 110, "Can't be pushed further", W.DIM, 24)
        return 0.2
    end,
    summon = function(ev)
        burst("glow", foeX(ev.e), GROUND - 100, 300, {1, 0.6, 0.3}, 0.7, 0.8)
        ns.Sound("spell")
        return 0.45
    end,
    turn = function() return 0 end,
    over = function(ev)
        banner(ev.won and "The way is clear" or "The lantern goes dark", ev.won and W.GOLD or W.RED, 2.2)
        ns.Sound(ev.won and "win" or "lose")
        return 2
    end,
}

local function flush()
    for _, ev in ipairs(F.b.ev) do queue[#queue + 1] = ev end
    F.b.ev = {}
end

local function busy() return #queue > 0 or wait > 0 end
F.Busy = busy

local function ready()
    local b = F.b
    draw(E.Snap(b))
    if b.over then
        ns.Screens.FightDone()
        return
    end
    F.Hand()
    F.Hover()
end

function F.Update(dt)
    if not F.b then return end
    local fast = dt * speed()
    F.clock = (F.clock or 0) + dt
    for i, g in ipairs(S.glows) do g:SetAlpha(0.55 + 0.25 * math.sin(F.clock * 3 + i * 1.7) + 0.1 * math.sin(F.clock * 11 + i * 3)) end
    for i, g in ipairs(S.fogs) do
        W.Center(g, g:GetParent(), 800 + i * 170 + math.sin(F.clock * 0.13 * i + i) * 160, 440 + i * 55)
        g:SetAlpha(0.2 + 0.08 * math.sin(F.clock * 0.4 + i * 2))
    end
    W.Center(S.light, S.light:GetParent(), S.fig[1].x + S.fig[1].dx - 60, 580)
    S.light:SetAlpha((view and view.h[1].hp > 0 and 0.5 or 0.1) + 0.08 * math.sin(F.clock * 5))
    S.target:SetAlpha(0.65 + 0.25 * math.sin(F.clock * 4))
    for _, g in ipairs(S.fig) do g:Tick(dt) end
    for _, g in ipairs(S.foe) do if g.on then g:Tick(dt) end end
    for _, p in ipairs(S.plate) do p.hp:Tick(dt) end
    for _, p in ipairs(S.fplate) do p.hp:Tick(dt); p.brk:Tick(dt) end
    tickFx(fast)
    if view and math.abs(viewNow - view.now) > 0.001 then -- time slides past
        viewNow = viewNow + (view.now - viewNow) * math.min(1, fast * 9)
        if math.abs(viewNow - view.now) < 0.01 then viewNow = view.now end
        F.Rail()
    end
    for i, c in ipairs(S.cards) do -- the card under the mouse rises
        local want = c.y - (F.over == i and not busy() and 16 or 0)
        if math.abs(c.cy - want) > 0.2 then
            c.cy = c.cy + (want - c.cy) * math.min(1, dt * 14)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", S.low, "TOPLEFT", c.x, -c.cy)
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
        if ev.s then draw(ev.s) end
        local h = HANDLERS[ev.k]
        local t = h and h(ev) or 0
        if t > 0 then wait = t; return end
        if #queue == 0 then ready() end
    end
end

---------------------------------------------------------------------------
-- The player's side
---------------------------------------------------------------------------
function F.Hand()
    local b = F.b
    local i = b.active
    local on = i ~= nil and not busy()
    for k, c in ipairs(S.cards) do
        c:SetAlpha(on and 1 or 0.55)
        if i then c:Set(b.h[i].hand[k]) end
    end
    S.brace:Enable2(on)
    if i then
        local h, d = b.h[i], D.HEROES[b.h[i].id]
        S.left.title:SetText(d.name .. "'s turn")
        S.left.body:SetText(d.help)
        local other = {}
        for k, x in ipairs(b.h) do if k ~= i and x.hp > 0 and x.ready <= b.now then other[#other + 1] = D.HEROES[x.id].name end end
        S.left.info:SetText(#other > 0 and ("Click " .. table.concat(other, " or ") .. " to go first")
            or (h.id == "brakka" and "Light: " .. h.light) or (#h.draw .. (#h.draw == 1 and " card" or " cards") .. " left to draw"))
    end
end

function F.Target(i)
    if busy() or not view.e[i] or view.e[i].hp <= 0 then return end
    F.target = i
    ns.Sound("click")
    F.Aim(); F.Hover()
end

function F.ChooseHero(i)
    if busy() or F.b.active == i then return end
    if E.Choose(F.b, i) then
        ns.Sound("click")
        draw(E.Snap(F.b)); F.Hand(); F.Hover()
    end
end

function F.PlaySlot(slot)
    local b = F.b
    if busy() or not b or not b.active then return end
    local id = slot > 0 and b.h[b.active].hand[slot] or "brace"
    if slot == 0 then E.Brace(b)
    elseif not E.Play(b, slot, F.target) then return end
    local used = ns.db.run.used
    used[id] = (used[id] or 0) + 1
    flush()
    F.over = nil
    F.Hover()
    F.Hand()
end

local function names(who)
    if #who >= 3 then return "everyone" end
    local t = {}
    for i, k in ipairs(who) do t[i] = D.HEROES[D.PARTY[k]].name end
    return table.concat(t, " and ")
end
F.Names = names

-- What will happen before the next choice, in plain words.
function F.Lines(c, me)
    local dmg, order, out, uid = {}, {}, {}, {}
    for i, e in ipairs(F.b.e) do uid[i] = D.FOES[e.id].name:gsub("^The ", "") end
    local function add(text, color) out[#out + 1] = {text, color} end
    for _, ev in ipairs(c.ev) do
        if ev.k == "hit" then
            if not dmg[ev.e] then dmg[ev.e] = 0; order[#order + 1] = ev.e end
            dmg[ev.e] = dmg[ev.e] + ev.n
        end
    end
    for _, i in ipairs(order) do add((uid[i] or "A foe") .. " takes " .. dmg[i], W.CREAM) end
    for _, ev in ipairs(c.ev) do
        local who = ev.e and uid[ev.e] or "A foe"
        if ev.k == "break" then add("Breaks " .. ev.name .. "!", W.GOLD)
        elseif ev.k == "slain" then add(who .. " falls!", W.GOLD)
        elseif ev.k == "delay" then add(who .. "'s spell: " .. ev.n .. (ev.n == 1 and " beat later" or " beats later"), W.BLUE)
        elseif ev.k == "hurt" then
            add(D.HEROES[D.PARTY[ev.h]].name .. " takes " .. ev.n .. (ev.stop > 0 and " (" .. ev.stop .. " blocked)" or ""), ev.n > 0 and W.RED or W.BLUE)
        elseif ev.k == "dodge" then add(D.HEROES[D.PARTY[ev.h]].name .. " dodges", W.GREEN)
        elseif ev.k == "down" then add(D.HEROES[D.PARTY[ev.h]].name .. " falls!", W.RED)
        elseif ev.k == "land" and #ev.who == 0 then add(who .. " casts " .. ev.name, W.RED) end
    end
    while #out > 5 do table.remove(out, #out - 1) end
    if c.over == "won" then add("You win the fight", W.GOLD)
    elseif c.active then
        local n = c.now - F.b.now
        add("Next: " .. D.HEROES[D.PARTY[c.active]].name .. (n > 0 and ", " .. n .. (n == 1 and " beat" or " beats") .. " later" or ", right away"), W.DIM)
    end
    return out
end

function F.Hover()
    local b = F.b
    local R = S.right
    for _, l in ipairs(R.lines) do l:SetText("") end
    S.ghost:Hide()
    for i, c in ipairs(S.cards) do c.glow:SetShown(F.over == i and not busy()) end
    if busy() or not b or not b.active then
        R.title:SetText("")
        return
    end
    if F.over then
        local id = F.over > 0 and b.h[b.active].hand[F.over]
        local cost = id and D.CARDS[id].cost or 1
        R.title:SetText("If you " .. (id and "play this" or "brace"))
        local c = E.Forecast(b, F.over, F.target)
        if c then
            for i, l in ipairs(F.Lines(c)) do
                if R.lines[i] then R.lines[i]:SetText(l[1]); R.lines[i]:SetTextColor(l[2][1], l[2][2], l[2][3]) end
            end
        end
        S.ghost.face:SetTexture(ns.PATH .. "face_" .. D.PARTY[b.active])
        S.ghost:ClearAllPoints()
        S.ghost:SetPoint("TOPLEFT", S.ghost:GetParent(), "TOPLEFT", beatX(cost) - 29, -20)
        S.ghost:Show()
        return
    end
    local i = F.overFoe or F.target
    local e = i and view.e[i]
    if not e or e.hp <= 0 then return end
    R.title:SetText(D.FOES[e.id].name)
    local lines = {}
    if e.cast then
        local c = e.cast
        local n = c.land - b.now
        lines[1] = {c.name .. (n <= 0 and " lands this beat" or " lands in " .. n .. (n == 1 and " beat" or " beats")), W.CREAM}
        if c.dmg then lines[#lines + 1] = {"Hits " .. names(c.who) .. " for " .. c.dmg, W.RED} end
        if c.text then lines[#lines + 1] = {c.text, W.RED} end
        lines[#lines + 1] = {"Deal " .. math.ceil(c.brk) .. " damage first to break it", W.GOLD}
        if c.aim == "threat" then lines[#lines + 1] = {"Aims at the most threat", W.DIM}
        elseif c.aim == "weak" then lines[#lines + 1] = {"Aims at the lowest health", W.DIM} end
        if c.late > 0 then lines[#lines + 1] = {"Pushed back " .. c.late .. " of " .. E.DELAY_MAX, W.BLUE} end
    else lines[1] = {"Choosing its next spell", W.DIM} end
    for k, l in ipairs(lines) do
        if R.lines[k] then R.lines[k]:SetText(l[1]); R.lines[k]:SetTextColor(l[2][1], l[2][2], l[2][3]) end
    end
end

-- Puts a fight on screen: a new one with its opening events, or a saved one.
function F.Open(b, name, boss)
    F.b = b
    b.snap = true
    queue, wait, F.over, F.overFoe, F.target, F.bannerT = {}, 0, nil, nil, nil, nil
    S.banner:Hide()
    S.bg:SetTexture(ns.PATH .. (boss and "stage_boss" or "stage"))
    for _, g in ipairs(S.glows) do g:SetShown(not boss) end
    S.where:SetText(name)
    for _, g in ipairs(S.foe) do g.uid = nil end
    for _, o in ipairs(S.floats) do o.t = nil; o.text:Hide() end
    for _, o in ipairs(S.bursts) do o.t = nil; o.tex:Hide() end
    b.ev = {}
    viewNow = b.now
    F.frame:Show()
    draw(E.Snap(b), true)
    if b.over then ready() else
        wait = 0.6
        banner(name, W.GOLD, 1.5)
        F.Hand(); F.Hover()
    end
end
function F.Close() F.b = nil; F.frame:Hide() end

-- Heroes on the stage can be clicked to let them act first on a shared beat.
function F.AddHeroClicks()
    for i, id in ipairs(D.PARTY) do
        local h = W.TALL[id]
        local b = W.Frame(F.frame, HERO_X[id] - 75, GROUND - h, 150, h, 15, "Button")
        b:SetScript("OnClick", function() F.ChooseHero(i) end)
    end
end
