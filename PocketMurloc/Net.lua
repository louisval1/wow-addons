-- Pocket Murloc: friends. Murlocs of guild and group mates say hello over addon
-- messages; you can wave, send gifts, race, and pair your adults up so the
-- next eggs inherit from both.
local ADDON, ns = ...
local Net = {}
ns.Net = Net
local Sim = ns.Sim

Net.PREFIX = "PocketMurloc1"
Net.friends = {}     -- player name -> info
Net.pending = nil    -- incoming invite {kind, from, ...}
local SEP = "^"

local function me() return UnitName("player") end
local function clean(s) return (tostring(s or ""):gsub("[%^|\n]", ""):sub(1, 24)) end

local function channels()
    local list = {}
    if IsInGuild and IsInGuild() then list[#list + 1] = "GUILD" end
    if IsInRaid and IsInRaid() then list[#list + 1] = "RAID"
    elseif IsInGroup and IsInGroup() then list[#list + 1] = "PARTY" end
    return list
end

local function send(msg, channel, target)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    C_ChatInfo.SendAddonMessage(Net.PREFIX, msg, channel, target)
end

local function packInfo()
    local p = ns.db.pet
    local sheet = p.stage == "adult" and p.form or p.stage
    return table.concat({"H", ns.VERSION, clean(p.name or ""), clean(sheet), clean(Sim.Title(p)), p.gen or 1,
        clean(p.hat or ""), math.floor((p.age or 0) / 3600), p.weight or 0, math.floor((p.happy or 0) + 0.5),
        table.concat(p.traits or {}, ","), p.mate and 1 or 0,
        -- 13 colour, 14 shiny, 15 races won, 16 forms raised, 17 hours of the oldest murloc
        p.variant or "reef", p.shiny and 1 or 0, ns.db.stats.racesWon or 0, ns.Awards.FormsRaised(ns.db),
        math.floor(Net.OldestHours())}, SEP)
end

-- Hours lived by the oldest murloc you've raised (alive or in the Hall).
function Net.OldestHours()
    local db = ns.db
    local best = (db.pet and db.pet.age or 0) / 3600
    for _, m in ipairs(db.memorial or {}) do best = math.max(best, (m.age or 0) / 3600) end
    return best
end

function Net.Hello(target)
    local msg = packInfo()
    if target then send(msg, "WHISPER", target) return end
    for _, ch in ipairs(channels()) do send(msg, ch) end
end

local last = 0
function Net.HelloSoon()
    if GetTime() - last < 10 then return end
    last = GetTime()
    Net.Hello()
end

function Net.List()
    local list = {}
    for name, f in pairs(Net.friends) do
        if GetTime() - f.seen < 20 * 60 and f.petName ~= "" then list[#list + 1] = f end
    end
    table.sort(list, function(a, b) return a.owner < b.owner end)
    return list
end

local VALID = {baby = true, child = true, teen = true, egg = true, dead = true}
for k in pairs(Sim.FORMS) do VALID[k] = true end

-- Deterministic race: both sides compute the same result from the seed.
function Net.RaceTimes(seed, a, b)
    -- a, b: {name, weight, happy}; sorted by owner name so both agree
    local x = seed
    local function rnd()
        x = (x * 1103515245 + 12345) % 2147483648
        return x / 2147483648
    end
    local function time(r)
        local heavy = math.max(0, (r.weight or 20) - 25) * 0.04
        return 5 + rnd() * 2.4 + heavy - (r.happy or 2) * 0.12
    end
    local first, second = a, b
    if a.name > b.name then first, second = b, a end
    local t1, t2 = time(first), time(second)
    if math.abs(t1 - t2) < 0.05 then t2 = t2 + 0.1 end
    local res = {}
    res[first.name], res[second.name] = t1, t2
    return res
end

local function myRacer()
    local p = ns.db.pet
    return {name = me(), weight = p.weight, happy = p.happy}
end

local function canPlay()
    local p = ns.db.pet
    return Sim.Awake(p) and p.sick == 0
end

function Net.Wave(f)
    send("W" .. SEP .. clean(ns.db.pet.name), "WHISPER", f.owner)
    ns.Awards.Bump("waves")
end

function Net.Gift(f)
    if ns.db.shells < 5 then return false, "Not enough shells." end
    ns.AddShells(-5)
    send("G" .. SEP .. "candy", "WHISPER", f.owner)
    ns.Awards.Bump("gifts")
    return true
end

-- A spare egg from your basket, sent to a friend's basket.
function Net.GiftEgg(f, key)
    if not ns.Quests.TakeEgg(key) then return false, "That egg isn't in your basket." end
    send("E" .. SEP .. key, "WHISPER", f.owner)
    ns.Awards.Bump("eggGifts")
    return true
end

-- Co-op net haul: both murlocs fish together; scores go back and forth.
function Net.Haul(f)
    if not canPlay() then return false, "Your murloc can't play right now." end
    local id = math.random(1, 999999)
    Net.outgoing = {kind = "haul", to = f.owner, seed = id, at = GetTime()}
    send("C" .. SEP .. id, "WHISPER", f.owner)
    return true
end
function Net.HaulScore(to, id, score) send(table.concat({"Q", id, score}, SEP), "WHISPER", to) end

function Net.Race(f)
    if not canPlay() then return false, "Your murloc can't race right now." end
    local seed = math.random(1, 2147483646)
    Net.outgoing = {kind = "race", to = f.owner, seed = seed, at = GetTime()}
    local p = ns.db.pet
    send(table.concat({"R", seed, p.weight, math.floor(p.happy + 0.5)}, SEP), "WHISPER", f.owner)
    return true
end

function Net.Pair(f)
    local p = ns.db.pet
    if p.stage ~= "adult" or p.mate then return false, "Only an unpaired adult can pair up." end
    if f.sheet == "" or not Sim.FORMS[f.sheet] or f.mated then return false, "Their murloc must be an unpaired adult." end
    Net.outgoing = {kind = "pair", to = f.owner, at = GetTime()}
    send("M" .. SEP .. table.concat(p.traits or {}, ",") .. SEP .. (p.variant or "reef"), "WHISPER", f.owner)
    return true
end

local function traitsOf(s)
    local t = {}
    for k in tostring(s or ""):gmatch("[^,]+") do if Sim.TRAITS[k] then t[#t + 1] = k end end
    return t
end

local function colourOf(s) return Sim.VARIANTS[s or ""] and s or "reef" end

local function setMate(owner, petName, traits, variant)
    local p = ns.db.pet
    p.mate = {owner = owner, name = petName, traits = traits, variant = colourOf(variant)}
    ns.Awards.Bump("mates")
    ns.Fire("MATED", p)
end

-- Answers to an invite shown on the device.
function Net.Answer(yes)
    local inv = Net.pending
    Net.pending = nil
    if not inv then return end
    if not yes then send("N" .. SEP .. inv.kind, "WHISPER", inv.from) return end
    local p = ns.db.pet
    if inv.kind == "race" then
        send(table.concat({"A", inv.seed, p.weight, math.floor(p.happy + 0.5)}, SEP), "WHISPER", inv.from)
        Net.StartRace(inv.from, inv.seed, {name = inv.from, weight = inv.weight, happy = inv.happy})
    elseif inv.kind == "haul" then
        if not canPlay() then send("N" .. SEP .. "haul", "WHISPER", inv.from) return end
        send("D" .. SEP .. inv.seed, "WHISPER", inv.from)
        ns.Games.Start("haul", {partner = inv.from, id = inv.seed})
    elseif inv.kind == "pair" then
        if p.stage ~= "adult" or p.mate then return end
        send("K" .. SEP .. table.concat(p.traits or {}, ",") .. SEP .. clean(p.name) .. SEP .. (p.variant or "reef"),
            "WHISPER", inv.from)
        local f = Net.friends[inv.from]
        setMate(inv.from, f and f.petName or "?", inv.traits, inv.variant)
    end
end

function Net.StartRace(owner, seed, them)
    local times = Net.RaceTimes(seed, myRacer(), them)
    local f = Net.friends[owner] or {owner = owner, petName = "?", sheet = "warrior"}
    ns.Screens.Race(f, times[me()], times[them.name])
end

function Net.OnMessage(prefix, msg, channel, sender)
    if prefix ~= Net.PREFIX or not ns.db then return end
    local from = Ambiguate and Ambiguate(sender, "none") or sender
    if from == me() then return end
    local f = {}
    for part in (msg .. SEP):gmatch("(.-)%" .. SEP) do f[#f + 1] = part end
    local kind = f[1]
    if kind == "H" then
        local sheet = VALID[f[4]] and f[4] or ""
        local isNew = not Net.friends[from]
        Net.friends[from] = {owner = from, version = clean(f[2]), petName = clean(f[3]) ~= "" and clean(f[3]) or "a murloc", sheet = sheet, title = clean(f[5]),
            gen = tonumber(f[6]) or 1, hat = ns.Art.HAT[f[7]] and f[7] or nil, hours = tonumber(f[8]) or 0,
            weight = tonumber(f[9]) or 20, happy = tonumber(f[10]) or 2, traits = traitsOf(f[11]),
            mated = f[12] == "1", seen = GetTime(),
            variant = Sim.VARIANTS[f[13] or ""] and f[13] or "reef", shiny = f[14] == "1",
            wins = tonumber(f[15]) or 0, forms = tonumber(f[16]) or 0, oldest = tonumber(f[17]) or 0}
        if isNew and channel ~= "WHISPER" then Net.Hello(from) end
    elseif kind == "W" then
        local fr = Net.friends[from]
        local nm = clean(f[2]) ~= "" and clean(f[2]) or "murloc"
        ns.Print(from .. "'s " .. nm .. " waves at you!")
        ns.Fire("VISIT", fr or {owner = from, petName = nm, sheet = "warrior"}, "wave")
    elseif kind == "G" then
        local d = ns.db.daily
        d.gifts = d.gifts or 0
        if d.gifts < 5 then
            d.gifts = d.gifts + 1
            ns.db.pantry.candy = (ns.db.pantry.candy or 0) + 1
            ns.Print(from .. " sent your murloc a Coral Candy! (Feed menu)")
            ns.Sound("buy")
        end
    elseif kind == "R" then
        Net.pending = {kind = "race", from = from, seed = tonumber(f[2]) or 1, weight = tonumber(f[3]) or 20,
                       happy = tonumber(f[4]) or 2, at = GetTime()}
        ns.Print(from .. " challenges your murloc to a race! Open |cffffd060/murloc|r to answer.")
        ns.Fire("INVITE", Net.pending)
    elseif kind == "A" then
        local o = Net.outgoing
        if o and o.kind == "race" and o.to == from and tonumber(f[2]) == o.seed then
            Net.outgoing = nil
            Net.StartRace(from, o.seed, {name = from, weight = tonumber(f[3]) or 20, happy = tonumber(f[4]) or 2})
        end
    elseif kind == "M" then
        local p = ns.db.pet
        if p.stage == "adult" and not p.mate then
            Net.pending = {kind = "pair", from = from, traits = traitsOf(f[2]), variant = colourOf(f[3]), at = GetTime()}
            ns.Print(from .. " wants to pair their murloc with yours! Open |cffffd060/murloc|r to answer.")
            ns.Fire("INVITE", Net.pending)
        else
            send("N" .. SEP .. "pair", "WHISPER", from)
        end
    elseif kind == "K" then
        local o = Net.outgoing
        if o and o.kind == "pair" and o.to == from then
            Net.outgoing = nil
            setMate(from, clean(f[3]), traitsOf(f[2]), f[4])
            ns.Print("Your murloc and " .. from .. "'s " .. clean(f[3]) .. " are a pair! Future eggs inherit from both.")
        end
    elseif kind == "E" then
        local key = f[2]
        local d = ns.db.daily
        d.eggGifts = d.eggGifts or 0
        if Sim.VARIANTS[key or ""] and d.eggGifts < 3 and ns.Quests.AddEgg(key) then
            d.eggGifts = d.eggGifts + 1
            ns.Print(from .. " sent you a " .. Sim.VARIANTS[key].name .. " egg! It's in your egg basket (Quests page).")
            ns.Sound("buy")
        end
    elseif kind == "C" then
        Net.pending = {kind = "haul", from = from, seed = tonumber(f[2]) or 1, at = GetTime()}
        ns.Print(from .. " wants to haul a net with you! Open |cffffd060/murloc|r to answer.")
        ns.Fire("INVITE", Net.pending)
    elseif kind == "D" then
        local o = Net.outgoing
        if o and o.kind == "haul" and o.to == from and tonumber(f[2]) == o.seed then
            Net.outgoing = nil
            ns.Games.Start("haul", {partner = from, id = o.seed})
        end
    elseif kind == "Q" then
        ns.Games.PartnerScore(from, tonumber(f[2]), tonumber(f[3]))
    elseif kind == "N" then
        Net.outgoing = nil
        ns.Print(from .. " said no this time.")
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(Net.PREFIX) end
        frame.t = -5
        frame:SetScript("OnUpdate", function(self, dt)
            self.t = self.t + dt
            if self.t >= 0 and not self.said then self.said = true; Net.Hello() end
            if self.t >= 300 then self.t = 0; Net.Hello() end
            if Net.pending and GetTime() - Net.pending.at > 90 then Net.pending = nil end
        end)
    elseif event == "CHAT_MSG_ADDON" then
        Net.OnMessage(...)
    elseif event == "GROUP_ROSTER_UPDATE" then
        if ns.db then Net.HelloSoon() end
    end
end)
ns.On("EVOLVE", function() if ns.db then Net.HelloSoon() end end)
