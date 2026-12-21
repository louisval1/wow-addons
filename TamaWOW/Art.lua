-- TamaWOW: where every picture lives inside the packed textures.
local ADDON, ns = ...
local Art = {}
ns.Art = Art
local M = ns.MEDIA

Art.POSE = {idle = 1, blink = 2, happy = 3, eat = 4, sad = 5, sick = 6, sleep = 7, angry = 8}
-- Pet sheets are 1024 x 512: 4 x 2 cells of 256. The feet stand on a line
-- FOOT of the cell height above the bottom of each cell.
Art.FOOT = 20 / 256

function Art.SheetFor(p)
    if p.stage == "adult" then return p.form end
    return p.stage
end

function Art.Pet(tex, sheet, pose, flip)
    tex:SetTexture(M .. "pet_" .. sheet)
    local i = (Art.POSE[pose] or 1) - 1
    local col, row = i % 4, math.floor(i / 4)
    local l, r = col / 4, (col + 1) / 4
    if flip then l, r = r, l end
    tex:SetTexCoord(l, r, row / 2, (row + 1) / 2)
end

local function grid(tex, file, i, n)
    tex:SetTexture(M .. file)
    i = i - 1
    local col, row = i % n, math.floor(i / n)
    tex:SetTexCoord(col / n, (col + 1) / n, row / n, (row + 1) / n)
end

-- icons: 1 Feed 2 Play 3 Lights 4 Medicine 5 Clean 6 Status 7 Scold
-- 8 Attention 9 Shop 10 Memorial 11 Settings 12 Shell 13 Heart 14 Empty heart
-- 15 Poop 16 Sickness
Art.ICON = {feed = 1, play = 2, lights = 3, medicine = 4, clean = 5, status = 6, scold = 7,
            attention = 8, shop = 9, memorial = 10, settings = 11, shell = 12, heart = 13,
            heartEmpty = 14, poop = 15, sick = 16}
function Art.Icon(tex, key) grid(tex, "icons", Art.ICON[key] or key, 4) end

-- items: 1-8 foods, 9-12 egg states, 13 ghost, 14 grave, 15 potion, 16 duck
Art.ITEM = {egg = 9, egg2 = 10, egg3 = 11, shells = 12, ghost = 13, grave = 14, potion = 15, duck = 16}
function Art.Item(tex, key) grid(tex, "items", Art.ITEM[key] or key, 4) end

-- fx: 64 px cells in a 256 sheet, drawn by tools/fx.py
Art.FX = {bubble = 1, sparkle = 2, heart = 3, note = 4, puff = 5, stink = 6, z = 7, drop = 8,
          glow = 9, star = 10, left = 11, right = 12, ring = 13, bang = 14, dot = 15, question = 16}
function Art.Fx(tex, key) grid(tex, "fx", Art.FX[key] or key, 4) end

function Art.Background(tex, key)
    tex:SetTexture(M .. "bg_" .. key)
    tex:SetTexCoord(0, 1, 0, 0.75)
end

Art.BACKGROUNDS = {
    {key = "shore",  name = "Sunny Shore"},
    {key = "reef",   name = "Coral Cove",     cost = 40},
    {key = "lagoon", name = "Moonlit Lagoon", cost = 60},
    {key = "hut",    name = "Cosy Hut",       cost = 50},
}

-- The device picture is 1024 x 1536, packed at the top of a 1024 x 2048 file.
Art.DEVICE_W, Art.DEVICE_H = 1024, 1536
Art.SCREEN = {138, 436, 886, 994}   -- left, top, right, bottom in device pixels
Art.TOP_BAND = {152, 290, 872, 410}
Art.BOTTOM_BAND = {152, 1020, 872, 1140}
Art.BUTTONS = {{352, 1257}, {510, 1299}, {670, 1257}}
Art.BUTTON_SIZE = 129
Art.BUTTON_ART = 159 -- the pressed-button picture has a margin around the ring
Art.PLATE = {300, 120, 724, 270}
