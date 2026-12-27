-- Pocket Murloc: motion. Everything is driven from one OnUpdate with real
-- elapsed time, so movement stays smooth at any frame rate.
local ADDON, ns = ...
local Anim = {}
ns.Anim = Anim
local Art = ns.Art
local sin, cos, pi, abs = math.sin, math.cos, math.pi, math.abs

---------------------------------------------------------------- tweens
local Tweens = {}
Tweens.__index = Tweens
function Anim.Tweens() return setmetatable({list = {}}, Tweens) end
-- fn(progress 0..1) every frame for `dur` seconds, after `delay`.
function Tweens:Add(dur, fn, done, delay)
    local t = {t = -(delay or 0), dur = dur, fn = fn, done = done}
    table.insert(self.list, t)
    return t
end
function Tweens:Update(dt)
    local i = 1
    while i <= #self.list do
        local t = self.list[i]
        t.t = t.t + dt
        if t.t >= 0 then t.fn(math.min(1, t.t / t.dur)) end
        if t.t >= t.dur then
            table.remove(self.list, i)
            if t.done then t.done() end
        else
            i = i + 1
        end
    end
end
function Tweens:Clear() self.list = {} end
function Tweens:Busy() return #self.list > 0 end

---------------------------------------------------------------- particles
local Particles = {}
Particles.__index = Particles
function Anim.Particles(parent, size)
    size = size or 40
    local self = setmetatable({parent = parent, pool = {}, live = {}}, Particles)
    for i = 1, (size or 40) do
        local t = parent:CreateTexture(nil, "OVERLAY")
        t:Hide()
        self.pool[i] = t
    end
    return self
end
-- o: kind, x, y, vx, vy, life, size, grow, gravity, wobble, color {r,g,b}, fadeIn
function Particles:Emit(o)
    local tex = table.remove(self.pool)
    if not tex then return end
    -- kinds starting with "2:" come from the Codex effects sheet (fx2)
    if o.kind:sub(1, 2) == "2:" then Art.Fx2(tex, o.kind:sub(3)) else Art.Fx(tex, o.kind) end
    local c = o.color or {1, 1, 1}
    tex:SetVertexColor(c[1], c[2], c[3], 1)
    tex:SetBlendMode(o.add and "ADD" or "BLEND")
    o.tex, o.t = tex, 0
    o.vx, o.vy = o.vx or 0, o.vy or 0
    o.life, o.size = o.life or 1.2, o.size or 20
    o.phase = math.random() * 6.28
    tex:Show()
    table.insert(self.live, o)
    self:Place(o)
end
function Particles:Place(o)
    local k = o.t / o.life
    local a = k < (o.fadeIn or 0.15) and k / (o.fadeIn or 0.15) or (k > 0.6 and (1 - k) / 0.4 or 1)
    local s = o.size * (1 + (o.grow or 0) * k)
    local x = o.x + (o.wobble and sin(o.t * 4 + o.phase) * o.wobble or 0)
    o.tex:ClearAllPoints()
    o.tex:SetSize(s, s)
    o.tex:SetPoint("CENTER", self.parent, "BOTTOMLEFT", x, o.y)
    o.tex:SetAlpha(math.max(0, math.min(1, a)) * (o.alpha or 1))
end
function Particles:Update(dt)
    local i = 1
    while i <= #self.live do
        local o = self.live[i]
        o.t = o.t + dt
        if o.t >= o.life then
            o.tex:Hide()
            table.insert(self.pool, o.tex)
            table.remove(self.live, i)
        else
            o.vy = o.vy - (o.gravity or 0) * dt
            o.x, o.y = o.x + o.vx * dt, o.y + o.vy * dt
            self:Place(o)
            i = i + 1
        end
    end
end
function Particles:Clear()
    for _, o in ipairs(self.live) do o.tex:Hide(); table.insert(self.pool, o.tex) end
    self.live = {}
end
function Particles:Burst(kind, x, y, n, o)
    o = o or {}
    for i = 1, n do
        local ang = (i / n) * pi * 2 + math.random() * 0.6
        local sp = (o.speed or 60) * (0.6 + math.random() * 0.6)
        self:Emit({kind = kind, x = x, y = y, vx = cos(ang) * sp, vy = sin(ang) * sp + (o.lift or 20),
                   life = o.life or 0.9, size = o.size or 16, gravity = o.gravity or 60,
                   color = o.color, add = o.add, grow = o.grow})
    end
end

---------------------------------------------------------------- the pet
-- An actor is a sprite standing on the ground line of the screen. It walks
-- with little hops, squashes and stretches, blinks, and cross-fades poses.
local Actor = {}
Actor.__index = Actor
function Anim.Actor(screen, size)
    local self = setmetatable({}, Actor)
    self.screen, self.size = screen, size
    self.a = screen:CreateTexture(nil, "ARTWORK", nil, 1)
    self.as = screen:CreateTexture(nil, "ARTWORK", nil, 2)   -- tinted skin over a
    self.b = screen:CreateTexture(nil, "ARTWORK", nil, 3)
    self.bs = screen:CreateTexture(nil, "ARTWORK", nil, 4)   -- tinted skin over b
    self.shadow = screen:CreateTexture(nil, "ARTWORK", nil, 0)
    self.bm = screen:CreateTexture(nil, "ARTWORK", nil, 5)   -- markings of special colours
    self.hat = screen:CreateTexture(nil, "ARTWORK", nil, 6)
    self.as:Hide(); self.bs:Hide(); self.bm:Hide()
    self.hat:Hide()
    Art.Fx(self.shadow, "dot")
    self.shadow:SetVertexColor(0, 0, 0, 0.35)
    self.x, self.y, self.vy = screen:GetWidth() / 2, 0, 0
    self.ground = 16
    self.facing, self.sx, self.sy = 1, 1, 1
    self.pose, self.sheet = "idle", "baby"
    self.fade, self.blinkIn, self.blinkT = 1, 2.5, 0
    self.t, self.mode, self.modeT = 0, "idle", 0
    self.tx = self.x
    self.scale = 1
    return self
end

function Actor:SetSheet(sheet)
    if sheet ~= self.sheet then self.sheet = sheet; self:Draw(true) end
end

-- Pose changes cross-fade over a short time so nothing pops.
function Actor:SetPose(pose, instant)
    if pose == self.pose then return end
    self.prev, self.pose = self.pose, pose
    self.fade = instant and 1 or 0
    self:Draw(true)
end

-- Colour variant: a tint for the greyscale skin layer (nil = natural green)
-- and optional markings {r, g, b, a, add, layer} for the special colours.
function Actor:SetTint(tint, mark)
    self.tint, self.mark = tint, mark
    if mark then
        self.bm:SetVertexColor(mark[1], mark[2], mark[3], 1)
        self.bm:SetBlendMode(mark[5] and "ADD" or "BLEND")
    end
    if tint then
        self.as:SetVertexColor(tint[1], tint[2], tint[3])
        self.bs:SetVertexColor(tint[1], tint[2], tint[3])
    end
    self:Draw(true)
end

function Actor:SetHat(key)
    self.hatKey = key
    self.hatDrawn = nil
end

-- The picture actually shown: blinks, walk steps, chewing and tricks swap
-- frames inside a pose without cross-fading.
function Actor:Frame()
    local shown, m, k = self.pose, self.mode, self.modeT
    if m == "walk" and (shown == "idle" or shown == "sad") then
        shown = math.floor(k / 0.45) % 2 == 0 and "walkA" or "walkB"
    elseif m == "eat" and shown == "eat" then
        if math.floor(k / 0.21) % 2 == 1 then shown = "chew" end
    elseif m == "dance" then
        shown = math.floor(k / 0.35) % 2 == 0 and "danceA" or "danceB"
    elseif m == "wave" then shown = "wave"
    elseif m == "bow" then shown = "bow"
    end
    if self.blinkT > 0 and shown == "idle" then shown = "blink" end
    return shown
end

function Actor:Draw(textures)
    if self.hidden then return end
    local flip = self.facing < 0
    local shown = self:Frame()
    if textures or shown ~= self.shownPose or flip ~= self.shownFlip then
        Art.Pet(self.b, self.sheet, shown, flip)
        if self.prev then Art.Pet(self.a, self.sheet, self.prev, flip) end
        if self.tint then
            Art.PetSkin(self.bs, self.sheet, shown, flip)
            if self.prev then Art.PetSkin(self.as, self.sheet, self.prev, flip) end
        end
        if self.mark then Art.Pet(self.bm, self.sheet, shown, flip, self.mark[6] or "_marks") end
        self.shownPose, self.shownFlip = shown, flip
    end
    local s = self.size * self.scale
    local w, h = s * self.sx, s * self.sy
    local foot = Art.FOOT * h
    local bx, by = self.x, self.ground + self.y - foot
    for _, t in ipairs({self.a, self.b, self.as, self.bs, self.bm}) do
        t:ClearAllPoints()
        t:SetSize(w, h)
        t:SetPoint("BOTTOM", self.screen, "BOTTOMLEFT", bx, by)
    end
    self.b:SetAlpha(self.fade)
    self.a:SetAlpha(self.prev and (1 - self.fade) or 0)
    -- the sick pose keeps its own queasy green face
    self.bs:SetShown(self.tint ~= nil and shown ~= "sick")
    self.as:SetShown(self.tint ~= nil and self.prev ~= nil and self.prev ~= "sick")
    self.bs:SetAlpha(self.fade)
    self.bm:SetShown(self.mark ~= nil and shown ~= "sick")
    if self.mark then
        -- a slow shimmer
        self.bm:SetAlpha(self.fade * self.mark[4] * (0.75 + 0.25 * math.sin(self.t * 1.7)))
    end
    self.as:SetAlpha(self.prev and (1 - self.fade) or 0)
    self.a:SetShown(self.prev ~= nil and self.fade < 1)
    -- Shadow shrinks as the pet leaves the ground.
    local lift = math.min(1, self.y / 40)
    local sw = s * 0.5 * (1 - lift * 0.4) * self.sx
    self.shadow:ClearAllPoints()
    self.shadow:SetSize(sw, sw * 0.22)
    self.shadow:SetPoint("CENTER", self.screen, "BOTTOMLEFT", bx, self.ground + 1)
    self.shadow:SetAlpha(0.35 * (1 - lift * 0.6) * (self.hidden and 0 or 1))
    -- Hat follows the head of whatever frame is showing.
    if self.hatKey and not self.hidden then
        local hx, hy, hw = Art.Head(self.sheet, shown)
        if flip then hx = 1 - hx end
        local tag = self.hatKey .. (flip and "<" or ">")
        if self.hatDrawn ~= tag then Art.Hat(self.hat, self.hatKey, flip); self.hatDrawn = tag end
        -- one size for every pose (sizing by the measured head made the hat
        -- pulse between frames and sit too big on idle heads)
        local size = w * Art.HAT_SIZE
        local hatX = bx - w / 2 + hx * w
        local headY = by + h - hy * h
        self.hat:ClearAllPoints()
        self.hat:SetSize(size, size)
        self.hat:SetPoint("BOTTOM", self.screen, "BOTTOMLEFT", hatX, headY - size * Art.HatBrim(self.hatKey) - h * 0.02)
        self.hat:Show()
        self.hat:SetAlpha(math.max(self.b:GetAlpha(), self.prev and self.a:GetAlpha() or 0))
    else
        self.hat:Hide()
    end
end

function Actor:SetShown(v)
    self.hidden = not v
    self.a:SetShown(v); self.b:SetShown(v); self.shadow:SetShown(v)
    if not v then self.hat:Hide(); self.as:Hide(); self.bs:Hide(); self.bm:Hide() end
end

-- Modes: idle, walk, hop (happy jumps), eat, sleep, shake, sad, float
function Actor:Do(mode, opts)
    opts = opts or {}
    if mode == "hop" and self.mode == "hop" then
        -- Already hopping: keep going instead of restarting mid-air.
        self.opts.hops = math.floor(self.modeT / 0.5) + 1 + (opts.hops or 2)
        self.opts.done = opts.done
        return
    end
    self.mode, self.modeT, self.opts = mode, 0, opts
end

function Actor:WalkTo(x, free)
    local w = self.screen:GetWidth()
    local margin = self.size * 0.35
    self.tx = free and x or math.max(margin, math.min(w - margin, x))
    if abs(self.tx - self.x) > 2 then
        self.facing = self.tx > self.x and 1 or -1
        self:Do("walk")
    end
end

function Actor:Update(dt)
    self.t = self.t + dt
    self.modeT = self.modeT + dt
    if self.fade < 1 then
        self.fade = math.min(1, self.fade + dt / 0.14)
        if self.fade >= 1 then self.prev = nil end
    end
    -- Blink every few seconds while idle.
    self.blinkIn = self.blinkIn - dt
    if self.blinkT > 0 then self.blinkT = self.blinkT - dt end
    if self.blinkIn <= 0 then
        self.blinkIn = 2.2 + math.random() * 3
        if self.pose == "idle" and self.mode ~= "walk" then self.blinkT = 0.13 end
    end

    local m, k = self.mode, self.modeT
    local tsx, tsy, ty = 1, 1, 0
    local breathe = sin(self.t * 2.4)
    if m == "idle" or m == "sad" then
        local amp = m == "sad" and 0.012 or 0.022
        tsy = 1 + breathe * amp
        tsx = 1 - breathe * amp * 0.6
    elseif m == "sleep" then
        local b = sin(self.t * 1.3)
        tsy, tsx = 1 + b * 0.03, 1 - b * 0.018
    elseif m == "walk" then
        -- One hop per 0.45 s: stretch while airborne, squash on landing.
        local hop = (k % 0.45) / 0.45
        local speed = self.speed or self.size * 0.42
        local d = self.tx - self.x
        local step = math.min(abs(d), speed * dt)
        self.x = self.x + (d > 0 and step or -step)
        ty = sin(hop * pi) * self.size * 0.07
        local land = hop < 0.18 and (1 - hop / 0.18) or 0
        tsy = 1 + sin(hop * pi) * 0.05 - land * 0.08
        tsx = 1 - sin(hop * pi) * 0.03 + land * 0.07
        if abs(d) <= 0.5 then
            -- finish the hop that is in the air before standing still
            if hop > 0.85 or hop < 0.05 then self:Do("idle") end
        end
    elseif m == "hop" then
        local n = self.opts.hops or 2
        local dur = 0.5
        local i = math.floor(k / dur)
        local hop = (k % dur) / dur
        if i >= n then self:Do("idle"); if self.opts.done then self.opts.done() end
        else
            local crouch = hop < 0.18
            if crouch then
                local c = hop / 0.18
                tsy, tsx = 1 - sin(c * pi) * 0.12, 1 + sin(c * pi) * 0.09
            else
                local a = (hop - 0.18) / 0.82
                ty = sin(a * pi) * self.size * 0.28
                tsy, tsx = 1 + sin(a * pi) * 0.08, 1 - sin(a * pi) * 0.05
            end
        end
    elseif m == "eat" then
        local chomp = sin(k * pi * 2 / 0.42)
        tsy, tsx = 1 - abs(chomp) * 0.07, 1 + abs(chomp) * 0.05
        if k >= (self.opts.dur or 1.6) then self:Do("idle"); if self.opts.done then self.opts.done() end end
    elseif m == "shake" then
        local s = sin(k * pi * 2 * 5) * (1 - k / 0.6)
        self.x = self.x + s * 40 * dt
        tsx = 1 + abs(s) * 0.04
        if k >= 0.6 then self:Do("idle"); if self.opts.done then self.opts.done() end end
    elseif m == "dance" then
        local beat = (k % 0.35) / 0.35
        ty = math.abs(sin(beat * pi)) * self.size * 0.06
        tsy, tsx = 1 + sin(beat * pi) * 0.04, 1 - sin(beat * pi) * 0.03
        if k >= (self.opts.dur or 2.8) then self:Do("idle"); if self.opts.done then self.opts.done() end end
    elseif m == "wave" or m == "bow" then
        local dur = self.opts.dur or (m == "wave" and 1.6 or 1.3)
        if m == "bow" then tsy = 1 - sin(math.min(1, k / dur) * pi) * 0.05 end
        if m == "wave" then tsx = 1 + sin(k * 9) * 0.015 end
        if k >= dur then self:Do("idle"); if self.opts.done then self.opts.done() end end
    elseif m == "float" then
        ty = k * self.size * 0.5
        tsy = 1 + sin(self.t * 3) * 0.03
    elseif m == "pop" then
        -- springy grow from nothing (hatching, evolving)
        local e = ns.EaseOutBack(k / 0.55)
        tsx, tsy = e, e
        if k >= 0.55 then self:Do("idle") end
    end
    -- Springs make every change soft.
    self.sx = ns.Approach(self.sx, tsx, 26, dt)
    self.sy = ns.Approach(self.sy, tsy, 26, dt)
    -- Arcs follow closely; any switch between motions eases instead of snapping.
    self.y = ns.Approach(self.y, ty, (m == "walk" or m == "hop" or m == "float") and 30 or 18, dt)
    if m == "pop" then self.sx, self.sy = tsx, tsy end
    self:Draw()
end
