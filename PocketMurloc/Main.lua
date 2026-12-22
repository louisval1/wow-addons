-- Pocket Murloc: start-up, the clock, slash commands and WoW events.
local ADDON, ns = ...
local Sim = ns.Sim

local driver = CreateFrame("Frame")
local acc = 0
local remindT = 5

local function busy()
    local S = ns.Screens.S
    return S.game ~= nil or (S.ov and S.ov:IsShown())
end

local function tick(dt)
    local db = ns.db
    acc = acc + dt
    while acc >= 1 do
        acc = acc - 1
        Sim.Tick(db.pet, 1, true, db.settings.canDie, busy(), ns.Adventure.Busy() ~= nil, ns.Adventure.InInstance())
        db.lastSeen = time()
    end
end

local function onUpdate(_, dt)
    dt = math.min(dt, 0.1) -- after a loading screen, don't jump
    tick(dt)
    ns.Adventure.Update(dt)
    local shown = ns.Device.frame:IsShown()
    if shown then
        ns.Screens.Update(dt)
        local p = ns.db.pet
        ns.Device.Update(dt, p.stage ~= "egg" and p.stage ~= "dead" and #Sim.Calling(p) > 0)
    end
    ns.Mini.Update(dt)
    remindT = remindT - dt
    if remindT <= 0 then
        remindT = 5
        ns.Mini.Remind()
        if ns.Minimap then ns.Minimap.Refresh() end
    end
end

-- Time spent logged out, at the chosen pace. Returns a short summary.
local function catchUp()
    local db = ns.db
    local away = db.lastSeen and (time() - db.lastSeen) or 0
    if away < 5 then return end
    local secs = away * (db.settings.awayPace or 0.25)
    local p = db.pet
    local before = {stage = p.stage, poops = #p.poops}
    local news = {}
    ns.catchingUp = true
    local function grew(_, from, to) news[#news + 1] = "grew into a " .. Sim.Title(p) end
    ns.On("EVOLVE", function(...) if ns.catchingUp then grew(...) end end)
    Sim.CatchUp(p, secs, db.settings.canDie)
    ns.catchingUp = false
    if p.stage == "dead" then return end
    if #p.poops > before.poops then news[#news + 1] = "made a mess" end
    if p.hunger < 1 then news[#news + 1] = "is hungry" end
    if p.happy < 1 then news[#news + 1] = "is bored" end
    if before.stage == "egg" and p.stage ~= "egg" then news = {"hatched!"} end
    if #news > 0 and p.stage ~= "egg" then
        ns.Print("While you were away, " .. (p.name or "your murloc") .. " " .. table.concat(news, ", ") .. ". |cffaaaaaa(/murloc)|r")
    end
end

local function init()
    local db = ns.InitDB()
    if not db.pet then
        db.gen = 1
        db.pet = Sim.New(1)
        db.pet.picking = true -- choose a starter egg first
        db.lastSeen = time()
    end
    -- murlocs hatched before tastes and the collection existed
    local p0 = db.pet
    if p0.stage ~= "egg" and p0.stage ~= "dead" and not p0.likes then
        p0.likes = Sim.TASTE_FOODS[math.random(#Sim.TASTE_FOODS)]
        repeat p0.hates = Sim.TASTE_FOODS[math.random(3, #Sim.TASTE_FOODS)] until p0.hates ~= p0.likes
    end
    if p0.stage == "adult" and p0.form then db.collection[p0.form .. ":" .. (p0.variant or "reef")] = true end
    Sim.mods.happyRate = db.owned.duck and 0.8 or 1
    catchUp()
    db.lastSeen = time()
    ns.Device.Create()
    ns.Screens.Create()
    if ns.Decor then ns.Decor.Paint() end
    if ns.Quests then ns.Quests.Ensure() end
    ns.Mini.Create()
    if ns.Minimap then ns.Minimap.Create() end
    ns.Log("login")
    ns.On("CALL", ns.Mini.OnCall)
    ns.On("DEVICE_SHOWN", ns.Mini.Refresh)
    ns.On("DEVICE_HIDDEN", function()
        ns.Mini.Refresh()
        if ns.Games then ns.Games.Stop() end
    end)
    driver:SetScript("OnUpdate", onUpdate)
    if db.firstRun == nil then
        db.firstRun = false
        ns.Print("A murloc egg washed ashore! Type |cffffd060/murloc|r to look after it.")
    end
end

local function help()
    ns.Print("/murloc - open or close the device")
    ns.Print("/murloc mini - show or hide the little pet bubble")
    ns.Print("/murloc scale 0.8-1.4 - device size")
    ns.Print("/murloc status - how your murloc is doing")
    ns.Print("/murloc minimap - show or hide the minimap button")
    ns.Print("/murloc log - playtest log summary (/murloc log stats for balance numbers, /murloc log clear to empty it)")
    ns.Print("/murloc reset - start over with a new egg (asks first)")
end

SLASH_POCKETMURLOC1 = "/murloc"
SLASH_POCKETMURLOC2 = "/pocketmurloc"
SLASH_POCKETMURLOC3 = "/tama"
SlashCmdList.POCKETMURLOC = function(msg)
    msg = strtrim((msg or ""):lower())
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    local db = ns.db
    if cmd == "" then ns.Device.Toggle()
    elseif cmd == "mini" then db.settings.mini = not db.settings.mini; ns.Mini.Refresh()
    elseif cmd == "minimap" then
        db.settings.minimap.hide = not db.settings.minimap.hide
        if ns.Minimap then ns.Minimap.Refresh() end
    elseif cmd == "log" then
        local log = db.log or {}
        if arg == "clear" then
            wipe(log)
            ns.Print("Playtest log cleared.")
        elseif arg == "stats" then
            for _, line in ipairs(ns.LogStats(log)) do ns.Print(line) end
        else
            local kinds = {}
            for _, line in ipairs(log) do
                local k = line:match("^[^|]*|([^|]*)")
                if k then kinds[k] = (kinds[k] or 0) + 1 end
            end
            local parts = {}
            for k, n in pairs(kinds) do parts[#parts + 1] = k .. " " .. n end
            table.sort(parts)
            ns.Print("Playtest log: " .. #log .. " lines. " .. table.concat(parts, ", "))
            ns.Print("To share it, /reload and send the file WTF\\Account\\<account>\\SavedVariables\\PocketMurloc.lua")
        end
    elseif cmd == "scale" then
        local v = tonumber(arg)
        if v then
            db.settings.scale = ns.Clamp(v, 0.6, 1.6)
            ns.Device.frame:SetScale(db.settings.scale)
        end
    elseif cmd == "status" then
        local p = db.pet
        if p.stage == "egg" then ns.Print("Your egg hatches in " .. ns.FormatTime(p.eggT) .. ".")
        else
            ns.Print(string.format("%s the %s, %s old. Hunger %d/4, happy %d/4, discipline %d%%, %d oz, %d care mistakes.",
                p.name or "?", Sim.Title(p), ns.FormatAge(p.age), math.ceil(p.hunger - 0.01), math.ceil(p.happy - 0.01),
                p.discipline, p.weight, p.total))
        end
    elseif cmd == "reset" then
        if arg == "confirm" then
            local p = db.pet
            if p.stage ~= "egg" and p.stage ~= "dead" then p.cause = "given away"; p.stage = "dead" end
            ns.Screens.NewEgg()
            ns.Print("A new egg washed ashore.")
        else
            ns.Print("This gives your murloc away and starts a new egg. Type |cffffd060/murloc reset confirm|r to do it.")
        end
    else help() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("LOOT_OPENED")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        init()
    elseif not ns.db then
        return
    elseif event == "PLAYER_LOGOUT" then
        ns.db.lastSeen = time()
        ns.Log("logout")
    elseif event == "PLAYER_LEVEL_UP" then
        local p = ns.db.pet
        ns.db.shells = ns.db.shells + 10
        if Sim.Awake(p) then
            p.happy = math.min(Sim.MAX, p.happy + 1)
            if ns.Device.frame:IsShown() then ns.Screens.Cheer(3) end
            ns.Print((p.name or "Your murloc") .. " cheers for your level up! +1 happy, +10 shells.")
        end
    elseif event == "LOOT_OPENED" then
        if IsFishingLoot and IsFishingLoot() then
            local pantry = ns.db.pantry
            ns.Awards.Bump("fished")
            if (pantry.catch or 0) < 10 then
                pantry.catch = (pantry.catch or 0) + 1
                local p = ns.db.pet
                if Sim.Awake(p) then ns.Print((p.name or "Your murloc") .. " saw you fish! +1 Fresh Catch in the Feed menu.") end
            end
        end
    end
end)
