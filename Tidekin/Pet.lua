-- Tidekin pet simulation: needs, sleep, health, rewards and the care pages.
-- Pure game rules, no frames, so tests can drive it directly.
local _, ns = ...
local Pet = {}
ns.Pet = Pet

local floor, min, max = math.floor, math.min, math.max
local FOOD, JOY, CLEAN, ENERGY = 1, 2, 3, 4
Pet.STAT_NAMES = {"Food", "Joy", "Clean", "Energy"}
Pet.COATS = {"Mint", "Lagoon", "Rose", "Honey"}
Pet.PAINTS = {{1, 1, 1}, {.75, .82, 1}, {1, .73, .78}, {1, .93, .56}}
Pet.FINDS = {"Sun coin", "Moon pearl", "Sea glass", "Star coral", "Fossil tooth", "Siren scale"}

-- Loss per hour while awake, and how fast a nap restores energy.
local DECAY = {5, 3, 4, 4}
local NAP_ENERGY = 120
local NAP_SECONDS = 1800
local MAX_OFFLINE_HOURS = 12

function Pet.Level(db) return 1 + floor(db.xp / 50) end
function Pet.Stage(db)
    local lv = Pet.Level(db)
    return lv >= 8 and "Guardian" or lv >= 4 and "Explorer" or "Hatchling"
end

function Pet.Change(db, i, n)
    db.stats[i] = ns.Clamp(db.stats[i] + n, 0, 100)
end

function Pet.Tint(db)
    local c = Pet.PAINTS[db.skin] or Pet.PAINTS[1]
    return c[1], c[2], c[3]
end

function Pet.Lowest(db)
    local low = 1
    for i = 2, 4 do if db.stats[i] < db.stats[low] then low = i end end
    return low, db.stats[low]
end

function Pet.Asleep(db) return db.sleep ~= nil end

-- Mood shown under the name and used to pick the idle pose.
function Pet.Mood(db)
    if db.sleep then return "Sleeping" end
    if db.home and db.home.away then return "Resting" end
    if db.health < 50 then return "Unwell", "sick" end
    local low, value = Pet.Lowest(db)
    if value < 30 then
        return ({"Hungry", "Lonely", "Muddy", "Sleepy"})[low], ({"hungry", "sad", "sad", "tired"})[low]
    end
    if db.stats[JOY] >= 90 then return "Thrilled" end
    if db.stats[JOY] >= 60 then return "Happy" end
    return "Calm"
end

-- What Pip says when nothing else is going on.
function Pet.Wish(db)
    if db.sleep or not db.hatched then return nil end
    local low, value = Pet.Lowest(db)
    if db.health < 50 then return "I feel poorly. The Clinic can help." end
    if value < 30 then
        return ({"My tummy is rumbling!", "Play with me?", "Can I have a bath?", "Time for a nap?"})[low]
    end
end

-- Advances the clock. Safe to call often; offline time counts up to 12 hours.
function Pet.Tick(db, now)
    now = now or time()
    local last = db.last or now
    local hours = min(MAX_OFFLINE_HOURS, max(0, now - last) / 3600)
    db.last = now
    local away = db.home and db.home.away
    local slept = 0
    if db.sleep then
        slept = min(hours, max(0, (db.sleep - last) / 3600))
    end
    if db.hatched then
        if not away then
            Pet.Change(db, FOOD, -DECAY[FOOD] * hours)
            Pet.Change(db, JOY, -DECAY[JOY] * hours)
            Pet.Change(db, CLEAN, -DECAY[CLEAN] * hours)
            Pet.Change(db, ENERGY, NAP_ENERGY * slept - DECAY[ENERGY] * (hours - slept))
            if db.stats[FOOD] < 20 or db.stats[CLEAN] < 20 then
                db.health = max(10, db.health - 6 * hours)
            elseif db.stats[FOOD] >= 60 and db.stats[CLEAN] >= 60 then
                db.health = min(100, db.health + 3 * hours)
            end
        else
            Pet.Change(db, ENERGY, NAP_ENERGY * slept)
        end
    end
    local woke = false
    if db.sleep and now >= db.sleep then
        db.sleep = nil
        woke = true
    end
    local today = ns.Today(now)
    if db.day ~= today then
        db.day, db.tasks, db.gift = today, {}, false
        if ns.Home then ns.Home.Day(db) end
    end
    return woke
end

-- Marks a daily task and pays out. Returns true when it was new today.
function Pet.Reward(db, task, xp, shells)
    local new = not db.tasks[task]
    db.tasks[task] = true
    db.xp = db.xp + (xp or 0)
    db.shells = max(0, db.shells + (shells or 0))
    db.bond = min(100, db.bond + 2)
    if ns.Home then ns.Home.Earn(db, task) end
    return new
end

local function action(label, icon, tip, run)
    return {label = label, icon = icon, tip = tip, run = run}
end
Pet.Action = action

local function awake(db, run)
    return function()
        if db.sleep then return "Shh... wake me from the Care page first.", nil end
        return run()
    end
end

-- Care page ---------------------------------------------------------------
local function care(db)
    local napping = db.sleep ~= nil
    return {title = "Care", info = nil, actions = {
        action("Feed", 0, "A fresh silverfin: +35 food. Pays XP and shells when Pip is hungry.", awake(db, function()
            if db.stats[FOOD] >= 98 then return "I'm stuffed!", "sad" end
            local useful = db.stats[FOOD] <= 90
            Pet.Change(db, FOOD, 35)
            if useful then Pet.Reward(db, "Feed", 5, 2) end
            return "Yum! Fresh silverfin.", "feed"
        end)),
        action("Wash", 1, "A bubble bath: +35 clean. Pays XP and shells when Pip is muddy.", awake(db, function()
            if db.stats[CLEAN] >= 98 then return "Already squeaky clean!", "sad" end
            local useful = db.stats[CLEAN] <= 90
            Pet.Change(db, CLEAN, 35)
            if useful then Pet.Reward(db, "Wash", 5, 2) end
            return "Squeaky clean!", "wash"
        end)),
        action(napping and "Wake" or "Nap", 2, "A 30 minute nap restores energy fast. Click again to wake early.", function()
            if db.sleep then
                db.sleep = nil
                return "Good morning!", "wake"
            end
            if db.stats[ENERGY] >= 95 then return "I'm not sleepy!", "sad" end
            db.sleep = time() + NAP_SECONDS
            return "Sweet dreams...", "yawn"
        end),
        action("Treat", 3, "A shrimp biscuit for 3 shells: +15 food, +20 joy.", awake(db, function()
            if db.shells < 3 then return "Treats cost 3 shells.", "sad" end
            db.shells = db.shells - 3
            Pet.Change(db, FOOD, 15)
            Pet.Change(db, JOY, 20)
            Pet.Reward(db, "Treat", 2, 0)
            return "A crunchy shrimp biscuit!", "treat"
        end)),
    }}
end

local function pantryText(db)
    local p = db.pantry
    return "Fish " .. p.fish .. "    Kelp " .. p.kelp .. "    Berries " .. p.berry
end

local function cook(db, fish, kelp, berry, stat, amount)
    local p = db.pantry
    if p.fish < fish or p.kelp < kelp or p.berry < berry then
        return "Not enough ingredients. Fishing and exploring find more.", "sad"
    end
    if db.stats[stat] >= 98 then return "Already full. Ingredients saved.", nil end
    p.fish, p.kelp, p.berry = p.fish - fish, p.kelp - kelp, p.berry - berry
    Pet.Change(db, stat, amount)
    Pet.Reward(db, "Cook", 4, 0)
    db.bond = min(100, db.bond + 1)
    return "Delicious! +4 XP", "treat"
end

local function kitchen(db)
    return {title = "Kitchen", info = pantryText(db), actions = {
        action("Chowder", 26, "2 fish and 1 kelp: +50 food.", awake(db, function() return cook(db, 2, 1, 0, FOOD, 50) end)),
        action("Tart", 3, "2 berries: +35 joy.", awake(db, function() return cook(db, 0, 0, 2, JOY, 35) end)),
        action("Tea", 9, "1 kelp and 1 berry: +25 energy.", awake(db, function() return cook(db, 0, 1, 1, ENERGY, 25) end)),
        action("Forage", 8, "Buy 2 of each ingredient for 5 shells.", function()
            if db.shells < 5 then return "Forage bundles cost 5 shells.", "sad" end
            db.shells = db.shells - 5
            db.pantry.fish, db.pantry.kelp, db.pantry.berry = db.pantry.fish + 2, db.pantry.kelp + 2, db.pantry.berry + 2
            return "+2 fish, +2 kelp and +2 berries.", nil
        end),
    }}
end

local function clinic(db)
    local condition = db.health < 50 and "Unwell" or db.health < 80 and "Recovering" or "Healthy"
    return {title = "Clinic", info = condition .. "    Health " .. floor(db.health) .. "/100", actions = {
        action("Checkup", 15, "Low food or clean drains health. Pip never dies.", function()
            local worst = min(db.stats[FOOD], db.stats[CLEAN])
            if worst < 20 then return "Feed and wash soon. Health is dropping.", "sad" end
            if worst >= 60 then return "Good care! Health recovers 3 per hour.", "cuddle" end
            return "Keep food and clean above 60 to recover.", nil
        end),
        action("Remedy", 25, "2 kelp and 1 berry: +45 health.", awake(db, function()
            local p = db.pantry
            if db.health >= 100 then return "Already in perfect health.", nil end
            if p.kelp < 2 or p.berry < 1 then return "A remedy needs 2 kelp and 1 berry.", "sad" end
            p.kelp, p.berry = p.kelp - 2, p.berry - 1
            db.health = min(100, db.health + 45)
            return "Soothing remedy. Health " .. floor(db.health) .. "/100.", "treat"
        end)),
        action("Doctor", 14, "8 shells restore all health.", function()
            if db.health >= 100 then return "Already in perfect health.", nil end
            if db.shells < 8 then return "Doctor visits cost 8 shells.", "sad" end
            db.shells = db.shells - 8
            db.health = 100
            return "All better!", "cuddle"
        end),
        action("Pantry", 12, "Check your ingredients.", function() return pantryText(db), nil end),
    }}
end

-- Explore -------------------------------------------------------------------
local function shore(db)
    local places = {"Beach", "Lagoon", "Reef"}
    local list = {}
    for i, place in ipairs(places) do
        local energy = 5 * i
        list[i] = action(place, 7 + i, "Costs 5 food and " .. energy .. " energy. Finds shells, ingredients and treasures.",
            awake(db, function()
                if db.stats[ENERGY] < energy then return "Too tired for the " .. place:lower() .. ". Nap first.", "sad" end
                if db.stats[FOOD] < 5 then return "Too hungry to explore.", "sad" end
                Pet.Change(db, ENERGY, -energy)
                Pet.Change(db, FOOD, -5)
                Pet.Change(db, CLEAN, -6)
                Pet.Change(db, JOY, 8)
                local k = i * 2 - math.random(0, 1)
                local fresh = not db.found[k]
                db.found[k] = true
                db.pantry.kelp = db.pantry.kelp + 1
                db.pantry.berry = db.pantry.berry + 1
                Pet.Reward(db, "Explore", fresh and 12 or 4, i * 3)
                return (fresh and "New treasure! " or "Found a ") .. Pet.FINDS[k] .. ". +" .. (i * 3) .. " shells", "dance"
            end))
    end
    list[4] = action("Finds", 11, "Your treasure collection.", function()
        local got = {}
        for j, name in ipairs(Pet.FINDS) do if db.found[j] then got[#got + 1] = name end end
        if #got == 0 then return "Nothing yet. Explore to find treasures.", nil end
        return #got .. "/6: " .. table.concat(got, ", "), nil
    end)
    return {title = "Shore", info = ns.Count(db.found) .. "/6 treasures found", actions = list}
end

-- Coats ---------------------------------------------------------------------
local function coats(db)
    local list = {}
    for i, coat in ipairs(Pet.COATS) do
        local cost = i * 10
        local label = coat .. (db.skin == i and " *" or db.owned[i] and "" or " " .. cost)
        list[i] = action(label, {sheet = "PipCare", cell = 0, tint = Pet.PAINTS[i]},
            db.owned[i] and "Click to wear." or "Buy for " .. cost .. " shells.", function()
                if not db.owned[i] then
                    if db.shells < cost then return "This coat costs " .. cost .. " shells.", "sad" end
                    db.shells = db.shells - cost
                    db.owned[i] = true
                end
                db.skin = i
                return coat .. " coat. How do I look?", "dance"
            end)
    end
    return {title = "Coats", info = "Coats change Pip's colors. Owned coats are free to swap.", actions = list}
end

function Pet.CarePages(db) return {care(db), kitchen(db), clinic(db)} end
function Pet.ShorePage(db) return shore(db) end
function Pet.CoatsPage(db) return coats(db) end
