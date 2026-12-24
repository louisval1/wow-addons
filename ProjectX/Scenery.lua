-- The living backgrounds: sky, land, flags, water and whatever is in the air, each on its own layer.
local _, ns = ...
local W = ns.W
local M = {}
ns.Scenery = M

local EDGE = 20 -- a margin on every side, so the view can shift
local K = (W.WIDTH + EDGE * 2) / W.WIDTH -- so the picture is drawn a little larger
local WIDE, HIGH = W.WIDTH * K, W.HEIGHT * K
local sin = math.sin

-- the order in which the six painted waves of a flag follow each other
local WAVES = {canyon = {5, 1, 6, 2, 6, 1}, keep = {1, 2, 3, 2, 1, 5, 6, 5}}
WAVES.keep2 = WAVES.keep

-- sky: how fast the clouds go, in pixels a second. flags: x, y, size, picture, mirrored.
-- water: the box that glints. glows: x, y, width, height, colour, strength, how fast they breathe.
-- air: picture, how many, size, speed across and down, how far they sway, strength.
local SCENES = {
    bg_canyon = {sky = 20, flags = {{20, 160, 300, "canyon"}, {1223, 157, 300, "canyon", true}},
        air = {{"leaf_dry", 6, 38, 70, 26, 40, 1}, {"fog", 5, 420, 70, 0, 14, 0.4}, {"bird", 4, 52, 34, 0, 12, 0.9}}},
    bg_keep = {sky = 16, flags = {{-77, -40, 466, "keep"}, {386, 237, 266, "keep2"}, {884, 237, 266, "keep2", true}, {1148, -40, 466, "keep", true}}, glows = {{300, 470, 420, 300, {1, 0.45, 0.12}, 0.3, 2.3}},
        air = {{"ember", 14, 30, 10, -46, 26, 1}, {"bird", 2, 34, 26, 0, 10, 0.8}}},
    bg_wilds = {sky = 13, water = {400, 466, 720, 136}, glows = {{768, 180, 1100, 700, {1, 0.95, 0.6}, 0.16, 0.5}},
        air = {{"leaf", 9, 42, 26, 38, 46, 1}, {"firefly", 16, 44, 9, -5, 50, 1}}},
    bg_boss = {sky = 36, glows = {{768, 420, 1300, 620, {1, 0.7, 0.3}, 0.2, 0.8}},
        air = {{"ember", 24, 36, 44, -60, 34, 1}, {"fog", 5, 460, 130, 0, 12, 0.35}}},
    bg_camp = {air = {{"ember", 9, 26, 12, -40, 24, 0.9}, {"firefly", 8, 40, 8, -4, 44, 0.9}, {"leaf", 3, 24, 30, 30, 40, 0.9}}},
}
M.SCENES = SCENES

-- An even spread of numbers from 0 to 1, always the same for the same i and k.
local function spread(i, k) return (i * 0.6180339 + k * 0.4142135 + i * k * 0.137) % 1 end

-- dim: how bright the scene is, for screens that put panels over it.
function M.New(parent, level, dim)
    local s = {clock = 0, bits = {}, flags = {}, strips = {}, glows = {}}
    dim = dim or 1
    local f = W.Frame(parent, -EDGE, -EDGE * HIGH / WIDE, WIDE, HIGH, level)
    s.frame = f
    s.sky = W.Tex(f, nil, 0, 0, WIDE, HIGH, "BACKGROUND")
    s.front = W.Tex(f, nil, 0, 0, WIDE, HIGH, "BORDER")
    s.sky:SetVertexColor(dim, dim, dim); s.front:SetVertexColor(dim, dim, dim)

    local function piece(list, i, order, add)
        list[i] = list[i] or W.Tex(f, nil, 0, 0, 10, 10, "ARTWORK", add)
        list[i]:SetDrawLayer("ARTWORK", order)
        list[i]:Show()
        return list[i]
    end
    function s:Set(name)
        if self.name == name then return end
        self.name = name
        local d = SCENES[name]
        self.def = d
        for _, list in ipairs({self.bits, self.flags, self.strips, self.glows}) do
            for _, t in ipairs(list) do t:Hide() end
        end
        W.Pic(self.front, name)
        self.sky:SetShown(d.sky ~= nil)
        if d.sky then self.sky:SetTexture(ns.PATH .. "sky_" .. name:sub(4), "REPEAT", "CLAMP", "TRILINEAR") end
        for i, g in ipairs(d.flags or {}) do
            local t = piece(self.flags, i, 2)
            W.Pic(t, "flags_" .. g[4])
            t:SetVertexColor(dim, dim, dim); t:SetSize(g[3] * K, g[3] * K)
            t:ClearAllPoints(); t:SetPoint("TOPLEFT", f, "TOPLEFT", g[1] * K, -g[2] * K)
        end
        for i, g in ipairs(d.glows or {}) do
            local t = piece(self.glows, i, 1, true)
            W.Pic(t, "glow"); t:SetSize(g[3], g[4]); t:SetVertexColor(unpack(g[5]))
            W.Center(t, f, g[1] * K, g[2] * K)
        end
        if d.water then
            for i = 1, 9 do
                local t = piece(self.strips, i, 0, true)
                W.Pic(t, name); t:SetSize(d.water[3] * K, d.water[4] / 9 * K)
            end
        end
        self.sprites = {}
        for k, a in ipairs(d.air or {}) do
            for i = 1, a[2] do
                local t = piece(self.bits, #self.sprites + 1, 3)
                local size = a[3] * (0.65 + 0.7 * spread(i, k + 3))
                W.Pic(t, a[1]); t:SetSize(size, a[1] == "fog" and size * 0.3 or size); t:SetVertexColor(dim, dim, a[1] == "fog" and dim * 0.88 or dim); t:SetRotation(0)
                self.sprites[#self.sprites + 1] = {t = t, a = a, i = i, k = k, pace = 0.7 + 0.6 * spread(i, k + 5)}
            end
        end
        self:Tick(0)
    end
    -- pan: how far the view has shifted; the far sky follows only a little.
    function s:Tick(dt, pan)
        local d = self.def
        if not d then return end
        self.clock = self.clock + dt
        local c = self.clock
        pan = pan or 0
        f:ClearAllPoints(); f:SetPoint("TOPLEFT", parent, "TOPLEFT", -EDGE + pan, EDGE)
        if d.sky then
            local u = (c * d.sky + pan * 0.6) / WIDE % 1
            self.sky:SetTexCoord(u, u + 1, 0, 1)
        end
        for i, g in ipairs(d.flags or {}) do
            local wave = WAVES[g[4]]
            local n = wave[math.floor(c * 6 + i * 2.5) % #wave + 1] - 1
            local x, y = n % 3, math.floor(n / 3)
            local l, r = x / 3, (x + 1) / 3
            if g[5] then l, r = r, l end
            self.flags[i]:SetTexCoord(l, r, y / 2, (y + 1) / 2)
        end
        for i, g in ipairs(d.glows or {}) do
            self.glows[i]:SetAlpha(g[6] * dim * (0.7 + 0.3 * sin(c * g[7]) * sin(c * g[7] * 0.37 + 1)))
        end
        if d.water then
            local x, y, w, h = unpack(d.water)
            for i = 1, 9 do
                local t, top = self.strips[i], y + (i - 1) * h / 9
                local by = sin(c * 1.5 + i * 1.1) * (2 + i * 0.9) -- nearer water moves more
                t:SetTexCoord((x + by) / W.WIDTH, (x + w + by) / W.WIDTH, top / W.HEIGHT, (top + h / 9) / W.HEIGHT)
                t:ClearAllPoints(); t:SetPoint("TOPLEFT", f, "TOPLEFT", x * K, -top * K)
                t:SetAlpha(dim * (0.17 + 0.13 * sin(c * 1.9 + i * 1.7)))
            end
        end
        for _, b in ipairs(self.sprites) do
            local a, i, k = b.a, b.i, b.k
            local t = c * b.pace
            local high = a[1] == "bird" and 210 or a[5] == 0 and 130 or HIGH + 80 -- birds stay up in the sky, dust runs along the floor
            local from = a[1] == "bird" and 150 or a[5] == 0 and 620 or -40
            local x = (spread(i, k) * (WIDE + 240) + a[4] * t) % (WIDE + 240) - 120 + sin(t * 0.9 + i * 2) * a[6]
            local y = from + (spread(i, k + 1) * high + a[5] * t) % high + sin(t * 1.3 + i) * a[6] * 0.35
            local alpha = a[7]
            if a[5] == 0 then alpha = alpha * ns.Clamp(math.min(x + 60, WIDE + 60 - x) / 260, 0, 1) end
            if a[1] == "firefly" then alpha = alpha * (0.5 + 0.5 * sin(t * 2.2 + i * 1.9))
            elseif a[1] == "ember" then alpha = alpha * (0.65 + 0.35 * sin(t * 9 + i))
            elseif a[1] == "leaf" or a[1] == "leaf_dry" then b.t:SetRotation(sin(t * 1.4 + i) * 1.3 + i)
            elseif a[1] == "bird" then
                local down = math.floor(t * 4 + i) % 7 % 2 == 1 -- a few beats, then a glide
                if down ~= b.down then b.down = down; W.Pic(b.t, down and "bird_down" or "bird") end
            end
            b.t:SetAlpha(alpha)
            W.Center(b.t, f, x, y)
        end
    end
    return s
end
