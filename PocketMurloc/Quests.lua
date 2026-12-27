-- Pocket Murloc: reasons to come back. Three weekly quests, a weekly treasure
-- hunt with clue cards, and the egg basket (spare eggs to hatch or gift).
local ADDON, ns = ...
local Quests = {}
ns.Quests = Quests
local Sim, Art = ns.Sim, ns.Art

---------------------------------------------------------------- weeks
-- Weeks start on Monday (UTC). The epoch began on a Thursday.
function Quests.WeekId(now) return math.floor(((now or time()) - 4 * 86400) / 604800) end

-- A tiny seeded generator so every player gets the same picks in a week.
local function picker(seed)
    local x = seed % 2147483647
    return function(n)
        x = (x * 16807) % 2147483647
        return x % n + 1
    end
end

Quests.POOL = {
    {key = "feed",   stat = "feeds",     n = 15, text = "Feed your murloc 15 times"},
    {key = "real",   stat = "realFood",  n = 3,  text = "Feed it 3 fish or foods from your bags"},
    {key = "win",    stat = "gamesWon",  n = 4,  text = "Win 4 mini-games"},
    {key = "clean",  stat = "cleaned",   n = 6,  text = "Clean up 6 messes"},
    {key = "pat",    stat = "pats",      n = 10, text = "Pat your murloc 10 times"},
    {key = "lesson", stat = "lessons",   n = 5,  text = "Give 5 trick lessons"},
    {key = "zone",   stat = "newZones",  n = 2,  text = "Explore 2 new zones"},
    {key = "mail",   stat = "mailGifts", n = 1,  text = "Find a gift by a mailbox"},
    {key = "emote",  stat = "emotes",    n = 3,  text = "Dance, wave or cheer with emotes 3 times"},
    {key = "fish",   stat = "fished",    n = 5,  text = "Fish up 5 catches in the world"},
    {key = "days",   stat = "days",      n = 4,  text = "Visit on 4 different days"},
    {key = "wave",   stat = "waves",     n = 2,  text = "Wave to a friend twice", social = true},
    {key = "race",   stat = "racesWon",  n = 1,  text = "Win a race against a friend", social = true},
    {key = "haul",   stat = "coop",      n = 1,  text = "Haul a net with a friend", social = true},
}
Quests.BY = {}
for _, q in ipairs(Quests.POOL) do Quests.BY[q.key] = q end
Quests.REWARD, Quests.BONUS = 15, 25

-- Treasure hunt clues: each one is a small task; the picture cards come
-- from Codex's treasure sheet (map scrap, footprints, compass, red X).
Quests.CLUES = {
    {key = "fish",  stat = "fished",     n = 1, hint = "A fishing line is drawn on it. Go fishing once."},
    {key = "win",   stat = "gamesWon",   n = 1, hint = "Little footprints lead to the games. Win one."},
    {key = "pat",   stat = "pats",       n = 3, hint = "A webbed hand print. Pat your murloc 3 times."},
    {key = "real",  stat = "realFood",   n = 1, hint = "A fish bone. Share a real fish or food from your bags."},
    {key = "mail",  stat = "mailVisits", n = 1, hint = "A bottle by a mailbox. Visit a mailbox."},
    {key = "inn",   test = function() return IsResting and IsResting() end, hint = "A warm bed. Rest at an inn or a city."},
    {key = "night", test = function() return ns.World and ns.World.Night() >= 0.5 end, hint = "Stars on the paper. Open the device at night."},
    {key = "lesson", stat = "lessons",   n = 2, hint = "A bow and a wave. Give 2 trick lessons."},
}
Quests.CARDS = {"map", "clue1", "clue2", "clue3"}

local function stat(k) return ns.db.stats[k] or 0 end

-- Starts the week's quests and hunt when a new week begins.
function Quests.Ensure()
    local db = ns.db
    local id = Quests.WeekId()
    local w = db.week
    if w.id == id and w.quests then return w end
    local rnd = picker(id * 7919 + 17)
    local social = ns.Net and #ns.Net.List() > 0
    local list, used, socials = {}, {}, 0
    local guard = 0
    while #list < 3 and guard < 100 do
        guard = guard + 1
        local q = Quests.POOL[rnd(#Quests.POOL)]
        if not used[q.key] and (not q.social or (social and socials == 0)) then
            used[q.key] = true
            if q.social then socials = socials + 1 end
            list[#list + 1] = {key = q.key, base = stat(q.stat)}
        end
    end
    local clues, cu = {}, {}
    guard = 0
    while #clues < 4 and guard < 100 do
        guard = guard + 1
        local c = Quests.CLUES[rnd(#Quests.CLUES)]
        if not cu[c.key] then cu[c.key] = true; clues[#clues + 1] = c.key end
    end
    db.week = {id = id, quests = list, done = {}, bonus = false,
               hunt = {clues = clues, step = 1, base = Quests.ClueBase(clues[1]), found = false}}
    return db.week
end

function Quests.ClueBase(key)
    for _, c in ipairs(Quests.CLUES) do if c.key == key then return c.stat and stat(c.stat) or 0 end end
    return 0
end
function Quests.Clue(key) for _, c in ipairs(Quests.CLUES) do if c.key == key then return c end end end

function Quests.Progress(entry)
    local q = Quests.BY[entry.key]
    return math.min(q.n, stat(q.stat) - (entry.base or 0)), q.n
end

-- Pays finished quests and moves the treasure hunt along. Cheap; called on
-- every stat bump and every few seconds.
function Quests.Check()
    local db = ns.db
    if not db or not db.week then return end
    local w = Quests.Ensure()
    local all = true
    for i, e in ipairs(w.quests) do
        local cur, goal = Quests.Progress(e)
        if cur >= goal and not w.done[i] then
            w.done[i] = true
            ns.AddShells(Quests.REWARD)
            local q = Quests.BY[e.key]
            ns.Print("|cffffd060Weekly quest done:|r " .. q.text .. " (+" .. Quests.REWARD .. " shells)")
            if ns.Screens.S.screen then ns.Screens.Toast("Weekly quest done! +" .. Quests.REWARD .. " shells", 3) end
            ns.Sound("good")
        end
        if not w.done[i] then all = false end
    end
    if all and not w.bonus and #w.quests > 0 then
        w.bonus = true
        ns.AddShells(Quests.BONUS)
        local egg = Quests.AddEgg(Quests.RandomEgg())
        ns.Print("|cffffd060All weekly quests done!|r +" .. Quests.BONUS .. " shells"
            .. (egg and (" and a spare " .. Sim.VARIANTS[egg].name .. " egg in your egg basket") or "") .. ".")
        if ns.Life then ns.Life.Write(db.pet, "We finished every weekly quest!", "weekly") end
    end
    Quests.CheckHunt()
end

function Quests.CheckHunt()
    local h = ns.db.week.hunt
    if not h or h.found or h.step > 4 then return end
    local c = Quests.Clue(h.clues[h.step])
    if not c then return end
    local ok
    if c.test then ok = c.test() and ns.Device.frame and ns.Device.frame:IsShown()
    else ok = stat(c.stat) - (h.base or 0) >= c.n end
    if ok then
        h.step = h.step + 1
        if h.step <= 4 then h.base = Quests.ClueBase(h.clues[h.step]) end
        ns.Print(h.step > 4 and "|cffffd060Treasure hunt:|r all four clues found! Open the Treasure page and dig."
            or ("|cffffd060Treasure hunt:|r clue " .. (h.step - 1) .. " solved! A new clue card is in the Treasure page."))
        if ns.Screens.S.screen then ns.Screens.Toast(h.step > 4 and "All clues found! Time to dig!" or "A new treasure clue!", 3) end
        ns.Sound("good")
    end
end

---------------------------------------------------------------- egg basket
Quests.BASKET_MAX = 6
-- The weekly bonus egg is always a special colour (starters are free anyway).
function Quests.RandomEgg()
    local specials = {}
    for _, k in ipairs(Sim.VARIANT_ORDER) do if Sim.VARIANTS[k].from then specials[#specials + 1] = k end end
    return specials[math.random(#specials)]
end
function Quests.AddEgg(key)
    local db = ns.db
    if not Sim.VARIANTS[key or ""] or #db.eggs >= Quests.BASKET_MAX then return nil end
    db.eggs[#db.eggs + 1] = key
    return key
end
function Quests.TakeEgg(key)
    for i, k in ipairs(ns.db.eggs) do if k == key then table.remove(ns.db.eggs, i) return true end end
end

---------------------------------------------------------------- the dig
-- All four clues found: the murloc digs up the chest on the screen.
Quests.TREASURE_SHELLS = 30
function Quests.Dig()
    local db = ns.db
    local h = db.week.hunt
    if not h or h.found or h.step <= 4 then return false end
    h.found = true
    -- a hat you don't have (not a seasonal one), else extra shells
    local hat
    for _, x in ipairs(Art.HATS) do if not db.hats[x.key] and not x.season then hat = x break end end
    if hat then db.hats[hat.key] = true end
    local shells = Quests.TREASURE_SHELLS + (hat and 0 or 50)
    ns.AddShells(shells)
    local chest = not db.furniture.loot
    db.furniture.loot = true
    ns.Awards.Bump("treasures")
    if ns.Life then ns.Life.Write(db.pet, "Dug up a treasure chest!", "treasure") end
    ns.Print("|cffffd060Treasure!|r +" .. shells .. " shells" .. (hat and (", " .. hat.name .. " (Wardrobe)") or "")
        .. (chest and ", and an Open Chest to decorate your home" or "") .. ".")
    if ns.Screens.DigScene then ns.Screens.DigScene(hat) end
    return true, hat
end

---------------------------------------------------------------- pages
local function questRows()
    local db, rows = ns.db, {}
    local w = Quests.Ensure()
    for i, e in ipairs(w.quests) do
        local q = Quests.BY[e.key]
        local cur, goal = Quests.Progress(e)
        table.insert(rows, {
            label = q.text, sub = w.done[i] and "Done!" or (cur .. " of " .. goal),
            right = w.done[i] and "" or ("+" .. Quests.REWARD),
            icon = function(t) Art.Icon(t, w.done[i] and "heart" or "quests") end,
            pick = function() end,
        })
    end
    local left = (w.id + 1) * 604800 + 4 * 86400 - time()
    table.insert(rows, {
        label = w.bonus and "All done this week!" or "All three: +" .. Quests.BONUS .. " and a special egg",
        sub = "New quests in " .. (left > 86400 and (math.floor(left / 86400) .. " days") or ns.FormatTime(left)),
        icon = function(t) Art.Item(t, "egg") end, pick = function() end,
    })
    -- egg basket
    local names = {}
    for _, k in ipairs(db.eggs) do names[#names + 1] = Sim.VARIANTS[k].name end
    table.insert(rows, {
        label = "Egg basket: " .. #db.eggs .. " of " .. Quests.BASKET_MAX,
        sub = #names > 0 and table.concat(names, ", ") or "Spare eggs from pairing and quests go here",
        icon = function(t) Art.Item(t, "egg2") end,
        pick = function()
            ns.Screens.Toast(#db.eggs > 0 and "Special eggs join the choice for your next egg. Gift any egg from a friend's card." or "No spare eggs yet.", 4)
        end,
    })
    return rows
end
ns.Screens.BUILDERS.Quests = questRows

-- Treasure page: four clue cards in a row, the current clue's hint and a
-- Dig button once all four are found.
local function paintTreasure(ov)
    local Sc = ns.Screens
    local w = Quests.Ensure()
    local h = w.hunt
    ov.custom = ov.custom or {}
    local f = ov.custom.treasure
    if not f then
        f = CreateFrame("Frame", nil, ov)
        f:SetAllPoints(ov)
        f.cards, f.checks = {}, {}
        local tw = ov:GetWidth()
        for i = 1, 4 do
            local t = f:CreateTexture(nil, "ARTWORK")
            t:SetSize(62, 62)
            t:SetPoint("TOP", f, "TOPLEFT", tw * (0.125 + 0.25 * (i - 1)), -40)
            f.cards[i] = t
            local c = f:CreateTexture(nil, "OVERLAY")
            c:SetSize(20, 20)
            c:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 2, -2)
            Art.Icon(c, "heart")
            f.checks[i] = c
        end
        f.chest = f:CreateTexture(nil, "ARTWORK")
        f.chest:SetSize(58, 58)
        f.chest:SetPoint("TOP", f, "TOP", 0, -108)
        f.hint = Sc.Text(f, 11, "OVERLAY", 0.9, 0.95, 1)
        f.hint:SetPoint("TOP", f.chest, "BOTTOM", 0, -2)
        f.hint:SetWidth(tw - 40)
        f.hint:SetWordWrap(true)
        f.dig = Sc.Pill(f, 96)
        f.dig:SetPoint("BOTTOM", f, "BOTTOM", 0, 10)
        f.dig.label:SetText("Dig!")
        f.dig:SetScript("OnClick", function() Quests.Dig() end)
        ov.custom.treasure = f
    end
    f:Show()
    for i = 1, 4 do
        local t = f.cards[i]
        Art.Treasure(t, i)
        if i < h.step or h.found then t:SetVertexColor(1, 1, 1, 1)
        elseif i == h.step then t:SetVertexColor(0.85, 0.85, 0.85, 1)
        else t:SetVertexColor(0.08, 0.1, 0.15, 0.9) end
        f.checks[i]:SetShown(i < h.step or h.found)
    end
    if h.step > 4 and not h.found then Art.Item3(f.chest, "dig") else Art.Treasure(f.chest, h.found and 6 or 5) end
    f.chest:SetVertexColor(h.step > 4 and 1 or 0.35, h.step > 4 and 1 or 0.4, h.step > 4 and 1 or 0.5, 1)
    if h.found then f.hint:SetText("You found this week's treasure! A new map washes up on Monday.")
    elseif h.step > 4 then f.hint:SetText("All four clues found. The X marks the spot!")
    else f.hint:SetText("Clue " .. h.step .. " of 4: " .. Quests.Clue(h.clues[h.step]).hint) end
    f.dig:SetShown(h.step > 4 and not h.found)
end
ns.Screens.PAINTERS.Treasure = paintTreasure

local t = 0
local tick = CreateFrame("Frame")
tick:SetScript("OnUpdate", function(_, dt)
    t = t + dt
    if t < 5 then return end
    t = 0
    if ns.db and ns.db.week then Quests.Check() end
end)
