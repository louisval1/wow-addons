-- Pocket Murloc: playing WoW is good for your murloc. Fair play while you are
-- busy (combat, instances, AFK), shells for adventures, travel souvenirs
-- and cosy inn rests.
local ADDON, ns = ...
local Adv = {}
ns.Adventure = Adv
local Sim = ns.Sim

Adv.CAP = 40          -- adventure shells per day
Adv.pending = {}      -- calls that came in while you were busy

-- Why the pet should leave you alone right now, or nil.
function Adv.Busy()
    if (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then return "combat" end
    if IsInInstance then
        local inside, kind = IsInInstance()
        if inside and kind ~= "none" then return "instance" end
    end
    if UnitIsAFK and UnitIsAFK("player") then return "afk" end
    return nil
end

-- In a dungeon or raid: the pet's needs wait until you come out.
function Adv.InInstance()
    if not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return inside and (kind == "party" or kind == "raid" or kind == "scenario"
        or kind == "pvp" or kind == "arena") or false
end

function Adv.Earn(n, why)
    local d = ns.db.daily
    local day = date("%Y-%m-%d")
    if d.day ~= day then d.day, d.earned = day, 0 end
    n = math.min(n, Adv.CAP - (d.earned or 0))
    if n <= 0 then return 0 end
    d.earned = d.earned + n
    ns.AddShells(n)
    if ns.db.settings.chatAlerts then ns.Print("+" .. n .. " shells: " .. why) end
    return n
end

-- Calls while busy wait here and come back as one line when you're free.
function Adv.Hold(key)
    Adv.pending[key] = true
end

local wasBusy
function Adv.Update(dt)
    local busy = Adv.Busy()
    if wasBusy and not busy and next(Adv.pending) then
        local p = ns.db.pet
        local parts = {}
        for _, k in ipairs(Sim.CALL_ORDER) do
            if Adv.pending[k] and p.calls[k] then parts[#parts + 1] = Sim.CALLS[k].text end
        end
        Adv.pending = {}
        if #parts > 0 and ns.db.settings.chatAlerts then
            ns.Print("You're free! " .. (p.name or "Your murloc") .. " " .. table.concat(parts, ", ") .. ". |cffaaaaaa(/murloc)|r")
            ns.Sound("call")
        end
    end
    wasBusy = busy
    -- A cosy inn: boredom drains at half speed, and every half hour of
    -- rest is worth a little happiness.
    Sim.mods.rest = IsResting and IsResting() or false
    if Sim.mods.rest then
        local db = ns.db
        if not db.owned.inn and Sim.Awake(db.pet) then
            db.owned.inn = true
            ns.Print((db.pet.name or "Your murloc") .. " loves the inn! New home unlocked: Cosy Inn (Shop).")
        end
        Adv.restT = (Adv.restT or 0) + dt
        if Adv.restT >= 1800 then
            Adv.restT = 0
            local p = ns.db.pet
            if Sim.Awake(p) then
                p.happy = math.min(Sim.MAX, p.happy + 0.5)
                if ns.db.settings.chatAlerts then ns.Print((p.name or "Your murloc") .. " is cosy at the inn. +happy") end
            end
        end
    end
end

-- The zone you're in, walking up from sub-zones and buildings.
local function zoneId()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local id = C_Map.GetBestMapForUnit("player")
    local guard = 0
    while id and C_Map.GetMapInfo and guard < 6 do
        local info = C_Map.GetMapInfo(id)
        if not info or info.mapType == nil or info.mapType <= 3 then break end
        id = info.parentMapID
        guard = guard + 1
    end
    return id
end

function Adv.CheckZone()
    local d = ns.db
    local id = zoneId()
    local name = GetRealZoneText and GetRealZoneText() or ""
    if id and not d.zones[id] then
        local first = next(d.zones) == nil
        d.zones[id] = true
        if not first then Adv.Earn(2, "new place explored (" .. name .. ")"); ns.Awards.Bump("newZones") end
    end
    for _, bg in ipairs(ns.Art.BACKGROUNDS) do
        if bg.zone and not d.owned[bg.key] and (bg.zone == id or bg.zoneName == name) then
            d.owned[bg.key] = true
            local p = d.pet
            ns.Print("Souvenir! " .. (p.name or "Your murloc") .. " loves " .. bg.zoneName .. ". New home unlocked: " .. bg.name .. ".")
            ns.Sound("good")
            ns.Fire("SOUVENIR", bg)
            ns.Awards.Check()
        end
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("QUEST_TURNED_IN")
f:RegisterEvent("ENCOUNTER_END")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(_, event, ...)
    if not ns.db then return end
    if event == "QUEST_TURNED_IN" then
        Adv.Earn(3, "quest complete")
    elseif event == "ENCOUNTER_END" then
        local _, _, _, _, success = ...
        if ns.Usable(success) and success == 1 then Adv.Earn(6, "boss defeated") end
    else
        Adv.CheckZone()
    end
end)
