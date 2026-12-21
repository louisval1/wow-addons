-- Tidekin animation: easing helpers and the Pip actor.
--
-- Pip is drawn from two 4x4 sprite sheets (PipCare cells 0-15, PipMotion
-- 16-31). Smooth motion comes from three layers that run every frame:
--   * pose changes cross-fade (the old pose fades out on top of the new one)
--   * position eases in and out, with a step bob while walking
--   * a squash-and-stretch spring for breathing, hops, landings and pops
local _, ns = ...
local Anim = {}
ns.Anim = Anim

local floor, min, max, abs, sin, pi = math.floor, math.min, math.max, math.abs, math.sin, math.pi

function Anim.Smooth(t) t = min(1, max(0, t)); return t * t * (3 - 2 * t) end
function Anim.OutBack(t)
    t = min(1, max(0, t)) - 1
    return 1 + t * t * (2.7 * t + 1.7)
end
-- Moves `current` toward `target` at a rate that does not depend on frame rate.
function Anim.Approach(current, target, rate, dt)
    return target + (current - target) * math.exp(-rate * dt)
end

-- Sets texture coordinates for cell i (0-15) of a 4x4 sheet.
function Anim.Cell(texture, i, flip)
    local u, v = (i % 4) / 4, floor(i / 4) / 4
    local a, b = u + .002, u + .248
    if flip then a, b = b, a end
    texture:SetTexCoord(a, b, v + .002, v + .248)
end

-- Reactions. frames play evenly across `time`; hop lists airborne frames.
local CLIPS = {
    dance  = {frames = {20, 21, 22, 21, 20, 22}, time = 2.0, hop = {[21] = true}},
    level  = {frames = {20, 21, 22, 21, 23, 23, 23}, time = 2.6, hop = {[21] = true}},
    feed   = {frames = {4, 5, 6, 5, 6, 7}, time = 2.4},
    wash   = {frames = {8, 9, 10, 9, 10, 11}, time = 2.6, sway = 4},
    cuddle = {frames = {28, 29, 29, 28}, time = 2.2, sway = 5},
    treat  = {frames = {30, 31, 6, 7}, time = 2.2},
    sad    = {frames = {24, 25, 25}, time = 1.8},
    wake   = {frames = {15, 15, 3}, time = 1.4},
    yawn   = {frames = {12, 12}, time = 1.4},
    hatch  = {frames = {2, 3, 0, 1}, time = 2.2},
}
Anim.CLIPS = CLIPS

-- Distance from the top of each PipMotion cell to the planted foot,
-- out of 252, so walking frames do not float or sink.
local SOLES = {242, 236, 244, 239, 239, 239, 237, 240, 234, 232, 233, 234, 234, 234, 234, 234}
local function sole(pose)
    if pose >= 16 then return SOLES[pose - 15] end
    return pose >= 13 and 238 or 242
end

local Actor = {}
Actor.__index = Actor

-- parent: the stage frame. size: sprite cell size in pixels.
function Anim.NewPet(parent, size)
    local self = setmetatable({}, Actor)
    self.size = size
    self.range = 45
    self.anchor = 0
    self.floorY = 0
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(size, size)
    self.frame = f
    self.base = f:CreateTexture(nil, "ARTWORK")
    self.base:SetAllPoints(f)
    self.fade = f:CreateTexture(nil, "ARTWORK")
    self.fade:SetAllPoints(f)
    self.fade:Hide()
    self.belt = f:CreateTexture(nil, "OVERLAY")
    self.belt:SetTexture(ns.ART .. "Treasures")
    self.hat = f:CreateTexture(nil, "OVERLAY")
    self.hat:SetTexture(ns.ART .. "Goods")
    self:Reset()
    return self
end

function Actor:Reset()
    self.x, self.walkFrom, self.walkTo, self.walkStart, self.walkTime = 0, 0, 0, nil, 0
    self.nextWalk = GetTime() + 4
    self.clip, self.clipStart = nil, 0
    self.sq, self.sqv = 0, 0
    self.pose, self.flip, self.sheet = nil, false, nil
    self.fadeStart = nil
    self.fade:Hide()
    self.base:SetAlpha(1)
end

function Actor:Play(name)
    local clip = CLIPS[name]
    if not clip then return end
    self.clip, self.clipStart = clip, GetTime()
    self.walkStart = nil
    self.nextWalk = GetTime() + clip.time + 3
    self:Kick(-0.09)
end

function Actor:Busy() return self.clip ~= nil end

-- Where Pip hangs around. Moving the anchor sends Pip there soon.
function Actor:SetAnchor(x, range)
    if x ~= self.anchor then
        self.anchor = x
        if abs(self.x - x) > 10 then
            self.homeX = x
            self.nextWalk = min(self.nextWalk, GetTime() + 0.3)
        end
    end
    self.range = range
end

-- Pushes the squash spring: negative squashes, positive stretches.
function Actor:Kick(v) self.sqv = self.sqv + v * 14 end

local function setPose(self, pose, flip, fadeTime, now)
    if pose == self.pose and flip == self.flip then return end
    local sheet = pose < 16 and "PipCare" or "PipMotion"
    if self.pose and fadeTime > 0 then
        self.fade:SetTexture(ns.ART .. self.sheet)
        Anim.Cell(self.fade, self.pose % 16, self.flip)
        self.fade:SetAlpha(1)
        self.fade:Show()
        self.fadeStart, self.fadeTime = now, fadeTime
    end
    if sheet ~= self.sheet then self.base:SetTexture(ns.ART .. sheet) end
    Anim.Cell(self.base, pose % 16, flip)
    self.pose, self.flip, self.sheet = pose, flip, sheet
end

-- mood: nil, "hungry", "sad", "tired" or "sick" (from Pet.Mood).
function Actor:Update(db, now, dt, mood)
    local reduced = db.settings.reduced
    local pose, flip, hop, sway, fadeTime = 0, self.flip, 0, 0, 0.18
    local asleep = db.sleep ~= nil
    if self.clip and now - self.clipStart >= self.clip.time then self.clip = nil end

    if self.clip then
        local c = self.clip
        local phase = (now - self.clipStart) / c.time * #c.frames
        local i = min(#c.frames, 1 + floor(phase))
        pose = c.frames[i]
        local beat = phase % 1
        if c.hop and c.hop[pose] and not reduced then
            hop = 4 * beat * (1 - beat) * 18
            self.airborne = true
        elseif self.airborne then
            self.airborne = false
            self:Kick(-0.12)
        end
        if c.sway and not reduced then sway = c.sway * sin(phase * pi / 2) end
        fadeTime = 0.14
    elseif asleep then
        pose = 13 + floor(now / 2.4) % 2
        fadeTime = 0.9
    elseif mood then
        if mood == "hungry" then pose = 26 + floor(now / 1.4) % 2
        elseif mood == "tired" then pose = (now % 6 < 2) and 12 or 24
        else pose = 24 + floor(now / 1.6) % 2 end
        fadeTime = 0.35
    elseif self.walkStart then
        local t = (now - self.walkStart) / self.walkTime
        if t >= 1 then
            self.x, self.walkStart = self.walkTo, nil
            self.nextWalk = now + 4 + math.random() * 4
            self:Kick(-0.05)
        else
            self.x = self.walkFrom + (self.walkTo - self.walkFrom) * Anim.Smooth(t)
            local steps = (now - self.walkStart) * (self.stepRate or 7)
            pose = 16 + floor(steps) % 4
            flip = self.walkTo < self.walkFrom
            hop = 3 * abs(sin(steps * pi))
            fadeTime = 0.08
        end
    end
    if not self.clip and not asleep and not mood and not self.walkStart then
        if not reduced and now >= self.nextWalk then
            -- Wander to a new spot, always staying inside the stage.
            local to = self.homeX
            local hurry = to ~= nil
            self.homeX = nil
            if not to then
                local tries = 0
                repeat
                    to = self.anchor + (math.random() * 2 - 1) * self.range
                    tries = tries + 1
                until abs(to - self.x) > 20 or tries > 8
            end
            self.walkFrom, self.walkTo, self.walkStart = self.x, to, now
            self.walkTime = max(0.7, abs(to - self.x) / (hurry and 150 or 55))
            self.stepRate = hurry and 11 or 7
            flip = to < self.x
        else
            -- Idle loop: smile, a blink, a lick now and then.
            local c = now % 5.2
            pose = c < .18 and 2 or c > 4.2 and c < 4.9 and 3 or 0
            fadeTime = c < .18 and 0.06 or 0.2
            flip = false
        end
    end
    if reduced then
        hop, sway, fadeTime = 0, 0, 0
        self.x = self.anchor
        self.walkStart = nil
    end
    setPose(self, pose, flip, fadeTime, now)

    if self.fadeStart then
        local t = (now - self.fadeStart) / self.fadeTime
        if t >= 1 then
            self.fadeStart = nil
            self.fade:Hide()
        else
            self.fade:SetAlpha(1 - Anim.Smooth(t))
        end
    end

    -- Squash spring plus gentle breathing.
    dt = min(dt, 0.05)
    self.sqv = self.sqv + (-120 * self.sq - 11 * self.sqv) * dt
    self.sq = self.sq + self.sqv * dt
    local breath = reduced and 0 or sin(now * (asleep and 1.6 or 2.3)) * (asleep and 0.022 or 0.012)
    if reduced then self.sq, self.sqv = 0, 0 end
    local sy = 1 + self.sq + breath
    local sx = 1 - (self.sq + breath) * 0.6
    local size = self.size
    local w, h = size * sx, size * sy
    self.frame:SetSize(w, h)
    self.frame:ClearAllPoints()
    self.frame:SetPoint("BOTTOM", self.frame:GetParent(), "BOTTOM", self.x + sway, self.floorY + hop + (sole(pose) - 242) * h / 252)

    local r, g, b = ns.Pet.Tint(db)
    self.base:SetVertexColor(r, g, b)
    self.fade:SetVertexColor(r, g, b)
    self:Dress(db, pose, flip, w, h, asleep)
end

-- Hats and belts follow the pose. Offsets were measured on a 243 px sprite.
function Actor:Dress(db, pose, flip, w, h, asleep)
    local kx, ky = w / 243, h / 243
    local beltId = db.home and db.home.belt
    local belt = beltId and not asleep and not (pose >= 8 and pose <= 10)
    self.belt:SetShown(belt and true or false)
    if belt then
        Anim.Cell(self.belt, beltId - 1)
        local moving = pose >= 16 and pose <= 23
        local bx = moving and (flip and 7 or -7) or 0
        local by = moving and (pose == 21 and 119 or 133) or 150
        local bw = moving and 74 or 96
        self.belt:ClearAllPoints()
        self.belt:SetSize(bw * kx, 67 * ky)
        self.belt:SetPoint("TOPLEFT", self.frame, "TOPLEFT", w / 2 + (bx - bw / 2) * kx, -by * ky)
    end
    local hat = db.hat and not asleep and pose ~= 10 and pose ~= 12 and pose ~= 15
    self.hat:SetShown(hat and true or false)
    if hat then
        Anim.Cell(self.hat, db.hat - 1)
        local hx = pose >= 16 and pose <= 19 and (flip and -12 or 12) or 7
        local hy = pose >= 24 and 6 or 1
        self.hat:ClearAllPoints()
        self.hat:SetSize(80 * kx, 80 * ky)
        self.hat:SetPoint("TOPLEFT", self.frame, "TOPLEFT", w / 2 + (hx - 40) * kx, hy * ky)
    end
end
