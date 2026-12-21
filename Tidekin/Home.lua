-- Tidekin collections, daily wishes, the diary and settings.
local _, ns = ...
local Home = {}
ns.Home = Home

local min, max = math.min, math.max
local action = ns.Pet.Action

local WISHES = {"Fish", "Cuddle", "Explore", "Treat", "Play"}
local WISH_TEXT = {"Catch three fish", "Give a cuddle", "Explore the shore", "Serve a treat", "Win an arcade game"}

function Home.Init(db)
    db.home = db.home or {}
    local h = db.home
    h.log = h.log or {}
    h.cursor = h.cursor or 1
    h.days = h.days or 0
    h.best = h.best or 0
    h.owned = h.owned or {}
    h.placed = h.placed or {}
end

function Home.Record(db, text)
    local h = db.home
    table.insert(h.log, 1, date("%d %b  %H:%M") .. "   " .. text)
    while #h.log > 40 do table.remove(h.log) end
    h.cursor = 1
end

-- Called once per new local day.
function Home.Day(db)
    local h = db.home
    if not h or h.day == db.day then return end
    local yesterday = date("%Y-%m-%d", time() - 86400)
    h.days = (h.day == yesterday or h.away) and h.days + 1 or 1
    h.best = max(h.best, h.days)
    h.day = db.day
    h.wish = 1 + (tonumber(date("%j")) or 1) % #WISHES
    h.met, h.claimed = false, false
    if db.hatched then Home.Record(db, "Day " .. h.days .. " with " .. db.name) end
end

function Home.Earn(db, task)
    local h = db.home
    if h.wish and task == WISHES[h.wish] then h.met = true end
end

-- Shop ----------------------------------------------------------------------
-- Item ids 1-4 are hats (Goods cells 0-3), 5-8 habitat props (Goods 4-7)
-- and 9-12 belts (Treasures cells 8-11).
Home.GOODS = {"Crown", "Pirate", "Santa", "Wizard", "Lantern", "Coral", "Coins", "Palm", "Pirate", "Sailor", "Bloom", "Mystic"}
local COSTS = {12, 18, 25, 40, 10, 15, 20, 30, 25, 30, 35, 40}

local function store(db, kind)
    local h = db.home
    local list = {}
    local first = kind == "hat" and 0 or kind == "decor" and 4 or 8
    for i = 1, 4 do
        local id = first + i
        local wearing = (kind == "decor" and h.placed[id]) or (kind == "hat" and db.hat == id) or (kind == "belt" and h.belt == id)
        local cost = COSTS[id]
        local label = Home.GOODS[id] .. (not h.owned[id] and " " .. cost or wearing and " *" or "")
        local icon = kind == "belt" and 31 + id or 15 + id
        list[i] = action(label, icon, h.owned[id] and "Click to put on or take off." or "Buy for " .. cost .. " shells.", function()
            if not h.owned[id] then
                if db.shells < cost then return "That costs " .. cost .. " shells. Try fishing.", "sad" end
                db.shells = db.shells - cost
                h.owned[id] = true
                Home.Record(db, "Bought " .. Home.GOODS[id])
            end
            if kind == "belt" then
                h.belt = h.belt ~= id and id or nil
            elseif kind == "decor" then
                h.placed[id] = not h.placed[id] or nil
            else
                db.hat = db.hat ~= id and id or nil
            end
            return Home.GOODS[id] .. (wearing and " put away." or "! Do you like it?"), wearing and nil or "dance"
        end)
    end
    local titles = {hat = "Hats", decor = "Habitat", belt = "Belts"}
    return {title = titles[kind], info = "Prices in shells. Click an owned item to toggle it.", actions = list}
end

function Home.ShopPages(db)
    return {ns.Pet.CoatsPage(db), store(db, "hat"), store(db, "decor"), store(db, "belt")}
end

-- Journal -------------------------------------------------------------------
local function wishes(db)
    local h = db.home
    local wish = h.claimed and "Wish granted!" or h.met and "Wish done! Collect it." or WISH_TEXT[h.wish or 1]
    local tasks = min(3, ns.Count(db.tasks))
    return {title = "Daily", info = "Wish: " .. wish .. "    Gift " .. (db.gift and "claimed" or tasks .. "/3"), actions = {
        action("Wish", 27, "Today's wish. Grant it for shells; streaks pay more.", function()
            return "Today's wish: " .. WISH_TEXT[h.wish or 1] .. ".", nil
        end),
        action("Collect", 13, "Claim the wish reward once a day. Streaks add up to 7 shells.", function()
            if h.claimed then return "A new wish arrives tomorrow.", nil end
            if not h.met then return "Not yet! " .. WISH_TEXT[h.wish or 1] .. ".", "sad" end
            h.claimed = true
            local n = 5 + min(7, h.days)
            db.shells = db.shells + n
            Home.Record(db, "Wish granted, +" .. n .. " shells")
            return "Wish granted! +" .. n .. " shells", "level"
        end),
        action("Gift", 13, "Do 3 different things today (feed, wash, play, explore...) for 20 shells and 20 XP.", function()
            if db.gift then return "Come back tomorrow for another gift.", nil end
            if ns.Count(db.tasks) < 3 then
                return "Do " .. (3 - ns.Count(db.tasks)) .. " more different things today first.", "sad"
            end
            db.gift = true
            db.shells, db.xp = db.shells + 20, db.xp + 20
            Home.Record(db, "Opened the daily gift")
            return "Daily gift! +20 shells, +20 XP", "level"
        end),
        action("Streak", 45, "Days in a row you visited.", function()
            return "Streak " .. h.days .. " days. Best " .. h.best .. ".", nil
        end),
    }}
end

local function diary(db)
    local h = db.home
    local function read(step)
        h.cursor = max(1, min(#h.log, h.cursor + step))
        return h.log[h.cursor] or "Your story begins today.", nil
    end
    return {title = "Diary", info = (h.log[h.cursor] or "Your story begins today."), actions = {
        action("Older", 44, "Previous entry.", function() return read(1) end),
        action("Newer", 15, "Next entry.", function() return read(-1) end),
        action("Latest", 13, "Back to the newest entry.", function() return read(-99) end),
        action("Bond", 15, "How close you and Pip are.", function()
            return db.name .. ": bond " .. db.bond .. "/100, " .. math.floor((time() - db.born) / 86400) .. " days old.", "cuddle"
        end),
    }}
end

local function settings(db)
    local s = db.settings
    local h = db.home
    return {title = "Settings", info = "Drag the corner // to resize. /tide help lists commands.", actions = {
        action(h.away and "Resume" or "Vacation", 47, "Pause hunger, mood, clean and health loss while you are away.", function()
            h.away = not h.away or nil
            return h.away and "Vacation on. I'll be fine!" or "Welcome back! The clock is running.", nil
        end),
        action(s.mini and "Hide mini" or "Mini pet", 24, "A small Pip on your screen while this window is closed.", function()
            ns.Mini.Toggle()
            return s.mini and "Close the window to see the mini pet." or "Mini pet hidden.", nil
        end),
        action(s.reduced and "Animate" or "Still", 28, "Reduce movement. Action poses still show.", function()
            s.reduced = not s.reduced
            return s.reduced and "Reduced motion on." or "Movement restored.", nil
        end),
        action("Portrait", 46, "Hide the controls for a screenshot. Click Pip to return.", function()
            ns.UI.Portrait(true)
            return nil
        end),
    }}
end

function Home.JournalPages(db)
    local w = ns.World.Pages(db)
    return {wishes(db), w.honors, diary(db), w.friends, settings(db)}
end
