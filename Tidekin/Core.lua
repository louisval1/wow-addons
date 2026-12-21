-- Tidekin core: saved data, defaults, migration from 1.0.x and small helpers
-- shared by every other file. Nothing here touches the UI.
local _, ns = ...

ns.VERSION = "2.0.0-dev1"
ns.ART = "Interface\\AddOns\\Tidekin\\"

local floor, min, max = math.floor, math.min, math.max

function ns.Clamp(v, lo, hi)
    return max(lo, min(hi, v))
end

-- 125 -> "2:05"
function ns.Clock(seconds)
    seconds = max(0, floor(seconds + 0.5))
    return string.format("%d:%02d", floor(seconds / 60), seconds % 60)
end

function ns.Count(t)
    local n = 0
    for _, v in pairs(t or {}) do if v then n = n + 1 end end
    return n
end

function ns.Today(t)
    return date("%Y-%m-%d", t or time())
end

local NAMES = {"Pip", "Coral", "Pebble", "Wisp", "Kelp", "Bubbles", "Finn", "Ripple",
    "Taffy", "Splash", "Nori", "Glimmer", "Mossy", "Puddle", "Sprat", "Dewdrop"}
function ns.RandomName(except)
    local name
    repeat name = NAMES[math.random(#NAMES)] until name ~= except
    return name
end

-- Names are shown on the window and in chat, so keep them short and plain.
function ns.CleanName(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
    if text == "" then return nil, "Type a name first." end
    if #text > 14 then return nil, "Use 14 letters or fewer." end
    if text:find("[|%c\\]") then return nil, "Use letters, numbers and spaces." end
    return text
end

-- Seconds an egg needs before it hatches without help.
ns.HATCH_TIME = 180

local function fill(t, defaults)
    for k, v in pairs(defaults) do
        if t[k] == nil then
            if type(v) == "table" then
                local copy = {}
                for a, b in pairs(v) do copy[a] = b end
                t[k] = copy
            else
                t[k] = v
            end
        elseif type(v) == "table" and type(t[k]) == "table" and next(v) and #v == 0 then
            fill(t[k], v)
        end
    end
end

-- Builds or repairs TidekinDB. Saves from 1.0.x keep their companion and
-- skip the hatching sequence.
function ns.LoadDB(saved, now)
    local db = type(saved) == "table" and saved or {}
    local fresh = next(db) == nil
    local old = db.life
    if fresh then
        db.egg = {laid = now, ready = now + ns.HATCH_TIME}
    elseif db.hatched == nil then
        db.hatched = true
    end
    fill(db, {
        version = 2, hatched = false, name = "Pip", born = now, last = now,
        stats = {65, 75, 65, 85}, health = 100, bond = 0, xp = 0, shells = 10,
        skin = 1, owned = {true}, found = {}, wins = 0, tasks = {},
        pantry = {fish = 3, kelp = 4, berry = 3}, gift = false,
        settings = {zoom = 1, reduced = false, mini = false, bubbles = true},
    })
    -- 1.0.x kept health, bond and ingredients in its nursery table.
    if old and type(old.pets) == "table" then
        local pet = old.pets[old.active or 1]
        if type(pet) == "table" then
            db.health = tonumber(pet.health) or db.health
            db.bond = tonumber(pet.bond) or db.bond
        end
        db.pantry.fish = tonumber(old.fish) or db.pantry.fish
        db.pantry.kelp = tonumber(old.kelp) or db.pantry.kelp
        db.pantry.berry = tonumber(old.berry) or db.pantry.berry
        db.life = nil
    end
    if db.reduced ~= nil then db.settings.reduced, db.reduced = db.reduced, nil end
    if db.miniEnabled ~= nil then db.settings.mini, db.miniEnabled = db.miniEnabled, nil end
    if db.home and db.home.zoom then db.settings.zoom = db.home.zoom end
    for i = 1, 4 do
        db.stats[i] = ns.Clamp(tonumber(db.stats[i]) or 50, 0, 100)
    end
    db.health = ns.Clamp(tonumber(db.health) or 100, 0, 100)
    if type(db.skin) ~= "number" or db.skin < 1 or db.skin > 4 then db.skin = 1 end
    db.owned[1] = true
    db.version = 2
    return db
end
