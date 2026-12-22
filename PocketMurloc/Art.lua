-- Pocket Murloc: where every picture lives inside the packed textures.
local ADDON, ns = ...
local Art = {}
ns.Art = Art
local M = ns.MEDIA

Art.POSE = {idle = 1, blink = 2, happy = 3, eat = 4, sad = 5, sick = 6, sleep = 7, angry = 8}
-- Second sheet (pet_<name>_b): in-between frames and tricks.
Art.POSE_B = {walkA = 1, walkB = 2, chew = 3, wave = 4, danceA = 5, danceB = 6, bow = 7, surprised = 8}
-- Pet sheets are 1024 x 512: 4 x 2 cells of 256. The feet stand on a line
-- FOOT of the cell height above the bottom of each cell.
Art.FOOT = 20 / 256

function Art.SheetFor(p)
    if p.stage == "adult" then return p.form end
    return p.stage
end

function Art.Pet(tex, sheet, pose, flip, suffix)
    local b = Art.POSE_B[pose]
    tex:SetTexture(M .. "pet_" .. sheet .. (b and "_b" or "") .. (suffix or ""))
    local i = (b or Art.POSE[pose] or 1) - 1
    local col, row = i % 4, math.floor(i / 4)
    local l, r = col / 4, (col + 1) / 4
    if flip then l, r = r, l end
    tex:SetTexCoord(l, r, row / 2, (row + 1) / 2)
end

-- The greyscale skin layer for colour variants (pet_<sheet>[_b]_skin).
function Art.PetSkin(tex, sheet, pose, flip) Art.Pet(tex, sheet, pose, flip, "_skin") end

-- Where the top of the head is in a pose, for hats: x, y (from the cell
-- top) and head width, all as fractions of the cell. Filled by Anchors.lua.
function Art.Head(sheet, pose)
    local list = ns.HEAD and ns.HEAD[sheet]
    local b = Art.POSE_B[pose]
    local i = b and (8 + b) or (Art.POSE[pose] or 1)
    local h = list and list[i]
    if h then return h[1], h[2], h[3] end
    return 0.5, 0.3, 0.3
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
Art.ICON2 = {scold = 1, friends = 2, album = 3, awards = 4, tricks = 5, wish = 6, souvenir = 7, inn = 8,
             race = 9, gift = 10, wave = 11, song = 12, net = 13, love = 14, lock = 15, boot = 16}
-- icons3 (Codex): menu icons
Art.ICON3 = {diary = 1, quests = 2, treasure = 3, decorate = 4, bond = 5, tastes = 6, help = 7, giftEgg = 8,
             collection = 9, coop = 10, mailbox = 11, skin = 12, textSize = 13, character = 14, star = 15, chatter = 16}
function Art.Icon(tex, key)
    if Art.ICON3[key] then grid(tex, "icons3", Art.ICON3[key], 4) return end
    if Art.ICON2[key] then grid(tex, "icons2", Art.ICON2[key], 4) return end
    grid(tex, "icons", Art.ICON[key] or key, 4)
end

-- season: month the hat is sold in (nil = always).
Art.HATS = {
    {key = "pirate", name = "Pirate Tricorn", cost = 40, i = 1},
    {key = "crown", name = "Pearl Crown", cost = 120, i = 2},
    {key = "fishing", name = "Fishing Hat", cost = 30, i = 3},
    {key = "wizard", name = "Wizard Hat", cost = 60, i = 4},
    {key = "party", name = "Party Hat", cost = 20, i = 5},
    {key = "santa", name = "Winter Veil Hat", cost = 25, i = 6, season = 12},
    {key = "pumpkin", name = "Pumpkin Hat", cost = 25, i = 7, season = 10},
    {key = "flowers", name = "Flower Crown", cost = 30, i = 8},
    {key = "tophat", name = "Top Hat", cost = 50, i = 9},
    {key = "viking", name = "Viking Helm", cost = 70, i = 10},
    {key = "straw", name = "Straw Hat", cost = 20, i = 11},
    {key = "bandana", name = "Bandana", cost = 15, i = 12, brim = 75},
    {key = "chef", name = "Chef Toque", cost = 35, i = 13},
    {key = "sailor", name = "Sailor Cap", cost = 30, i = 14},
    {key = "beanie", name = "Bobble Beanie", cost = 20, i = 15},
    {key = "kelp", name = "Kelp Wreath", cost = 15, i = 16, brim = 70},
}
Art.HAT = {}
for _, h in ipairs(Art.HATS) do Art.HAT[h.key] = h end
function Art.Hat(tex, key, flip)
    grid(tex, "hats", Art.HAT[key].i, 4)
    if flip then
        local i = Art.HAT[key].i - 1
        local col, row = i % 4, math.floor(i / 4)
        tex:SetTexCoord((col + 1) / 4, col / 4, row / 4, (row + 1) / 4)
    end
end
-- Hat pictures sit with their brim 60 px above the bottom of a 256 cell
-- (a few that hang lower say so with brim).
Art.HAT_BRIM = 60 / 256
Art.HAT_SIZE = 0.52   -- hat picture size as a share of the pet cell
function Art.HatBrim(key)
    local h = Art.HAT[key]
    return h and h.brim and h.brim / 256 or Art.HAT_BRIM
end

-- items: 1-8 foods, 9-12 egg states, 13 ghost, 14 grave, 15 potion, 16 duck
Art.ITEM = {egg = 9, egg2 = 10, egg3 = 11, shells = 12, ghost = 13, grave = 14, potion = 15, duck = 16}
function Art.Item(tex, key) grid(tex, "items", Art.ITEM[key] or key, 4) end
-- Codex sheets for dev6. eggs: rows coral, deepsea, sandy, dusk; columns
-- whole, wobble, cracked, hatching.
Art.FX2 = {heart = 1, sweat = 2, note = 3, levelup = 4, anger = 5, zzz = 6, tear = 7, question = 8,
           exclaim = 9, burst = 10, rain = 11, snow = 12, speech = 13, shiny = 14, confetti = 15, ghost = 16}
function Art.Fx2(tex, key) grid(tex, "fx2", Art.FX2[key] or key, 4) end
Art.ITEM2 = {pie = 1, apple = 2, gingerbread = 3, cocoa = 4, fish = 13, goldfish = 14, boot = 15, net = 16}
function Art.Item2(tex, key) grid(tex, "items2", Art.ITEM2[key] or key, 4) end
-- An egg picture for a colour and a hatching step (1 whole, 2 wobble,
-- 3 cracked, 4 hatching). Colours without their own egg return false: draw
-- the green egg and tint its skin layer instead.
function Art.Egg(tex, row, step)
    if not row then return false end
    grid(tex, "eggs", (row - 1) * 4 + (step or 1), 4)
    return true
end

-- Greyscale skin of the egg pictures (same cells as items), tinted per colour.
function Art.EggSkin(tex, key) grid(tex, "egg_skin", Art.ITEM[key] or key, 4) end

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
    {key = "reef",   name = "Coral Cove",     cost = 40, underwater = true},
    {key = "lagoon", name = "Moonlit Lagoon", cost = 60},
    {key = "hut",    name = "Cosy Hut",       cost = 50},
    -- Souvenirs: unlocked by visiting the zone (classic map ids).
    {key = "westfall",     name = "Westfall Fields",     zone = 1436, zoneName = "Westfall"},
    {key = "stranglethorn", name = "Jungle Ruins",       zone = 1434, zoneName = "Stranglethorn Vale"},
    {key = "darkshore",    name = "Misty Shore",         zone = 1439, zoneName = "Darkshore"},
    {key = "tanaris",      name = "Desert Dunes",        zone = 1446, zoneName = "Tanaris"},
    {key = "dunmorogh",    name = "Snowy Peaks",         zone = 1426, zoneName = "Dun Morogh"},
    {key = "barrens",      name = "Dry Savanna",         zone = 1413, zoneName = "The Barrens"},
    -- Keepsakes: unlocked by resting at an inn or by a holiday.
    {key = "elwynn",       name = "Meadow Bridge",       zone = 1429, zoneName = "Elwynn Forest"},
    {key = "duskwood",     name = "Misty Woods",         zone = 1431, zoneName = "Duskwood"},
    {key = "ashenvale",    name = "Enchanted Grove",     zone = 1440, zoneName = "Ashenvale"},
    {key = "durotar",      name = "Red Canyon",          zone = 1411, zoneName = "Durotar"},
    {key = "ungoro",       name = "Volcano Jungle",      zone = 1449, zoneName = "Un'Goro Crater"},
    {key = "wetlands",     name = "Rainy Marsh",         zone = 1437, zoneName = "Wetlands"},
    {key = "inn",        name = "Cosy Inn",        how = "Rest at an inn with your murloc"},
    {key = "winterveil", name = "Winter Veil Hall", how = "Visit during Winter Veil (Dec 15 - Jan 2)"},
    {key = "hallowsend", name = "Hallow's End Night", how = "Visit during Hallow's End (Oct 18 - Nov 1)"},
}

Art.BG = {}
for _, bg in ipairs(Art.BACKGROUNDS) do Art.BG[bg.key] = bg end

-- The device picture is 1024 x 1536, packed at the top of a 1024 x 2048 file.
Art.DEVICE_W, Art.DEVICE_H = 1024, 1536
Art.SCREEN = {138, 436, 886, 994}   -- left, top, right, bottom in device pixels
Art.TOP_BAND = {152, 290, 872, 410}
Art.BOTTOM_BAND = {152, 1020, 872, 1140}
Art.STATUS = {285, 1204, 737, 1324}   -- inner rect of the status window in the shell art
Art.PLATE = {300, 120, 724, 270}

-- dev7 sheet: treasure hunt and mailbox gifts.
Art.ITEM3 = {map = 1, clue1 = 2, clue2 = 3, clue3 = 4, chest = 5, chestOpen = 6, key = 7, shovel = 8,
             spyglass = 9, bottle = 10, treasureMap = 11, pearl = 12, spiral = 13, parcel = 14, sand = 15, dig = 16}
function Art.Item3(tex, key) grid(tex, "items3", Art.ITEM3[key] or key, 4) end
-- Treasure hunt (Codex treasure.png, 3 x 2 at the top of a square file):
-- 1-4 the picture clue cards, 5 the chest, 6 the chest open.
local TREASURE_H = 683 / 1024
function Art.Treasure(tex, i)
    tex:SetTexture(M .. "treasure")
    i = i - 1
    local col, row = i % 3, math.floor(i / 3)
    tex:SetTexCoord(col / 3, (col + 1) / 3, row * TREASURE_H / 2, (row + 1) * TREASURE_H / 2)
end
-- Mailbox gifts (Codex gifts.png, 4 x 2 in the top half of a square file).
function Art.Gift(tex, i) grid(tex, "gifts", i, 4) end
-- The diary scrapbook (1024 x 768 in a 1024 x 1024 file).
function Art.Diary(tex) tex:SetTexture(M .. "diary"); tex:SetTexCoord(0, 1, 0, 0.75) end

-- Device skins: Codex shells with the same layout as the main device.
Art.SKINS = {
    {key = "teal",  name = "Reef Teal",   file = "device"},
    {key = "coral", name = "Coral Pink",  file = "device_coral", cost = 120},
    {key = "deep",  name = "Deep Blue",   file = "device_deep",  cost = 120},
    {key = "gold",  name = "Royal Gold",  file = "device_gold",  cost = 250},
}
function Art.DeviceFile(key)
    for _, s in ipairs(Art.SKINS) do if s.key == key then return s.file end end
    return "device"
end

-- Furniture for decorating the home (Codex furniture.png, 4 x 4; every prop
-- stands on the same line near the cell bottom). The Open Chest is the
-- treasure-hunt prize from treasure.png. "old" ones were dev7 stand-ins: kept
-- for murlocs that already own them, no longer sold.
Art.FURNITURE = {
    {key = "rug",      name = "Kelp Rug",          cost = 15, cell = 1},
    {key = "campfire", name = "Little Campfire",   cost = 30, cell = 2, glow = true},
    {key = "chest",    name = "Treasure Chest",    cost = 40, cell = 3},
    {key = "lantern",  name = "Driftwood Lantern", cost = 35, cell = 4, glow = true},
    {key = "shelllamp", name = "Shell Lamp",       cost = 45, cell = 5, glow = true},
    {key = "kelp",     name = "Potted Kelp",       cost = 20, cell = 6},
    {key = "throne",   name = "Coral Throne",      cost = 90, cell = 7},
    {key = "fishbowl", name = "Fishbowl",          cost = 40, cell = 8},
    {key = "castle",   name = "Sandcastle",        cost = 25, cell = 9},
    {key = "barrel",   name = "Barrel",            cost = 20, cell = 10},
    {key = "totem",    name = "Murloc Totem",      cost = 70, cell = 11},
    {key = "coral",    name = "Coral Sculpture",   cost = 50, cell = 12},
    {key = "banner",   name = "Fish Banner",       cost = 35, cell = 13},
    {key = "bench",    name = "Driftwood Bench",   cost = 30, cell = 14},
    {key = "chime",    name = "Starfish Chime",    cost = 25, cell = 15},
    {key = "hammock",  name = "Hammock",           cost = 60, cell = 16},
    {key = "loot",     name = "Open Chest",        cost = 90, treasure = 6},
    {key = "duck",    name = "Big Rubber Duck", old = true, sheet = "items", cell = 16, size = 40},
    {key = "basket",  name = "Fishing Basket", old = true, sheet = "items2", cell = 16, size = 40},
    {key = "shell",   name = "Spiral Shell",   old = true, sheet = "items3", cell = 13, size = 38},
    {key = "orb",     name = "Glowing Pearl",  old = true, sheet = "items3", cell = 12, size = 30},
    {key = "bottle",  name = "Bottle Message", old = true, sheet = "items3", cell = 10, size = 34},
    {key = "spade",   name = "Little Spade",   old = true, sheet = "items3", cell = 8,  size = 36},
    {key = "sand",    name = "Sand Pile",      old = true, sheet = "items3", cell = 15, size = 44},
    {key = "boot",    name = "Lucky Boot",     old = true, sheet = "items2", cell = 15, size = 34},
}
for _, f in ipairs(Art.FURNITURE) do f.size = f.size or 70; f.cost = f.cost or 0 end
Art.FURN = {}
for _, f in ipairs(Art.FURNITURE) do Art.FURN[f.key] = f end
function Art.Furniture(tex, key)
    local f = Art.FURN[key]
    if f and f.treasure then Art.Treasure(tex, f.treasure)
    elseif f then grid(tex, f.sheet or "furniture", f.cell, 4) end
end
