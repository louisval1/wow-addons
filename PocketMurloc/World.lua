-- Pocket Murloc: your murloc notices the world around you. Reactions to murloc
-- targets, rare loot and your death; spooky Duskwood and snowy zones; real
-- night by your clock and zone weather; WoW holidays; a daily login gift and
-- streak; answering your emotes; and its little murloc voice.
local ADDON, ns = ...
local World = {}
ns.World = World
local Sim, Art = ns.Sim, ns.Art

-- C_Timer may be missing in very old clients; fall back to a frame timer.
local function C_Timer_After(secs, fn)
    if C_Timer and C_Timer.After then return C_Timer.After(secs, fn) end
    local t = CreateFrame("Frame")
    local left = secs
    t:SetScript("OnUpdate", function(self, dt)
        left = left - dt
        if left <= 0 then self:SetScript("OnUpdate", nil); fn() end
    end)
end

---------------------------------------------------------------- holidays
-- Approximate yearly windows (month, day) of the WoW holidays.
World.HOLIDAYS = {
    {key = "hallows",    name = "Hallow's End", from = {10, 18}, to = {11, 1},  bg = "hallowsend", fx = "2:ghost"},
    {key = "winterveil", name = "Winter Veil",  from = {12, 15}, to = {1, 2},   bg = "winterveil", fx = "2:snow"},
    {key = "lunar",      name = "Lunar Festival", from = {1, 26}, to = {2, 9},  fx = "glow"},
    {key = "love",       name = "Love is in the Air", from = {2, 7}, to = {2, 14}, fx = "heart"},
}

local function md(t) return t.month * 100 + t.day end
function World.Holiday(now)
    local t = date("*t", now or time())
    local v = md(t)
    for _, h in ipairs(World.HOLIDAYS) do
        local a, b = h.from[1] * 100 + h.from[2], h.to[1] * 100 + h.to[2]
        if (a <= b and v >= a and v <= b) or (a > b and (v >= a or v <= b)) then return h end
    end
end

-- Once per holiday per year: a greeting, the holiday home as a keepsake and
-- the achievement.
function World.Celebrate()
    local db = ns.db
    local h = World.Holiday()
    if not h then return end
    local key = h.key .. date("%Y")
    if db.holidays[key] then return end
    db.holidays[key] = true
    if h.bg then db.owned[h.bg] = true end
    ns.Awards.Bump("holidays")
    local p = db.pet
    ns.Print("Happy " .. h.name .. "! " .. (p.name or "Your murloc") .. " is celebrating."
        .. (h.bg and " A festive home is now in the Shop." or "") .. " Holiday treats are in the Feed menu.")
    if ns.Screens.S.screen and not p.picking then ns.Screens.Toast("Happy " .. h.name .. "!", 4) end
end

---------------------------------------------------------------- daily gift
function World.Daily()
    local db = ns.db
    local s = db.streak
    local today = date("%Y-%m-%d")
    if s.last == today then return end
    local yesterday = date("%Y-%m-%d", time() - 86400)
    s.count = (s.last == yesterday) and (s.count or 0) + 1 or 1
    s.best = math.max(s.best or 0, s.count)
    s.last = today
    ns.AddShells(5)
    db.pantry.candy = (db.pantry.candy or 0) + 1
    local msg = "Daily gift: +5 shells and a Coral Candy. Visit streak: " .. s.count .. (s.count == 1 and " day." or " days.")
    if s.count % 7 == 0 then
        -- a week in a row: a free hat you don't have yet
        local pick
        for _, h in ipairs(Art.HATS) do
            if not db.hats[h.key] and not h.season then pick = h break end
        end
        if pick then
            db.hats[pick.key] = true
            msg = msg .. " A whole week! Free hat: " .. pick.name .. " (Wardrobe)."
        else
            ns.AddShells(30)
            msg = msg .. " A whole week! +30 shells."
        end
    end
    ns.Print(msg)
    ns.Log("daily", s.count)
    ns.Awards.Bump("days")
end

---------------------------------------------------------------- voice
World.REAL_MURLOC = 11801 -- "Item - Murloc Costume Sound" (wowhead sound=11801)
local VOICE = {happy = "mrgl_happy", call = "mrgl_call", sad = "mrgl_sad", wow = "mrgl_wow"}
function World.Voice(kind)
    local db = ns.db
    if not db or not db.settings.voice or not db.settings.sound then return end
    local now = GetTime()
    if World.lastVoice and now - World.lastVoice < 2 then return end
    World.lastVoice = now
    -- the game's own murloc voice (sound kit of the Murloc Costume), if this
    -- client has it; PlaySound says false when it can't play it
    if db.settings.realVoice and kind ~= "sad" and PlaySound then
        local ok, played = pcall(PlaySound, World.REAL_MURLOC, "SFX")
        if ok and played then return end
    end
    PlaySoundFile(ns.SOUNDS .. (VOICE[kind] or VOICE.happy) .. ".ogg", "SFX")
end

---------------------------------------------------------------- reactions
local function screens() return ns.Screens.S.screen and ns.Device.frame:IsShown() end
local function canReact()
    local p = ns.db and ns.db.pet
    return p and Sim.Awake(p) and screens() and not ns.Screens.Busy() and not ns.Screens.S.game
end

-- kind: murloc, loot, rareloot, died, scared, shiver
function World.React(kind)
    local p = ns.db and ns.db.pet
    if not p or not Sim.Awake(p) then return end
    ns.Log("react", kind)
    if kind == "rareloot" then p.happy = math.min(Sim.MAX, p.happy + 0.5) end
    if kind == "died" and not ns.Adventure.InInstance() then p.happy = math.max(0, p.happy - 0.5) end
    if not canReact() then return end
    local S, a = ns.Screens.S, ns.Screens.S.actor
    local x, y = a.x, ns.Screens.GROUND + 120
    if kind == "murloc" then
        a:SetPose("surprised")
        a:Do("hop", {hops = 2})
        ns.Screens.BusyFor(1.4)
        S.fx:Emit({kind = "2:exclaim", x = x + 24 * a.facing, y = y, vy = 12, life = 1.3, size = 26})
        ns.Screens.Toast("Mrglglgl! A cousin!", 2.5)
        World.Voice("wow")
    elseif kind == "rareloot" then
        ns.Screens.Cheer(3)
        S.fx:Burst("2:confetti", x, y, 10, {speed = 90, size = 16, life = 1.4, gravity = 80})
        ns.Screens.Toast("Ooh, shiny loot!", 2.5)
        World.Voice("happy")
    elseif kind == "loot" then
        a:SetPose("happy")
        ns.Screens.BusyFor(0.8)
    elseif kind == "died" then
        a:SetPose("sad")
        S.fx:Emit({kind = "2:tear", x = x + 10 * a.facing, y = y - 30, vy = -20, life = 1.2, size = 14})
        ns.Screens.Toast((p.name or "Your murloc") .. " is worried about you!", 3)
        World.Voice("sad")
        ns.Screens.BusyFor(3)
    elseif kind == "scared" then
        a:SetPose("surprised")
        S.fx:Emit({kind = "2:sweat", x = x + 22 * a.facing, y = y - 10, vy = -10, life = 1, size = 14})
        ns.Screens.BusyFor(1.2)
    elseif kind == "shiver" then
        a:Do("shake")
        ns.Screens.BusyFor(0.8)
    end
end

---------------------------------------------------------------- zone mood and weather
World.SNOW = {[1426] = true, [1452] = true, [1416] = true}             -- Dun Morogh, Winterspring, Alterac Mts
World.RAIN = {[1437] = true, [1445] = true, [1435] = true, [1444] = true} -- Wetlands, Dustwallow, Swamp of Sorrows, Feralas
World.DARK = {[1431] = true}                                             -- Duskwood

function World.Zone()
    if not (C_Map and C_Map.GetBestMapForUnit) then return end
    local id = C_Map.GetBestMapForUnit("player")
    local guard = 0
    while id and guard < 6 do
        local info = C_Map.GetMapInfo(id)
        if not info or (info.mapType and info.mapType <= 3) then break end
        id = info.parentMapID
        guard = guard + 1
    end
    return id
end

-- Night by your own clock: dark from 21:00 to 05:00, fading at dusk and dawn.
function World.Night(now)
    local t = date("*t", now or time())
    local h = t.hour + t.min / 60
    if h >= 21 or h < 5 then return 1 end
    if h >= 19 then return (h - 19) / 2 end
    if h < 7 then return 1 - (h - 5) / 2 end
    return 0
end

World.state = {}
function World.Update(dt)
    local S = ns.Screens.S
    if not S.screen or not ns.db then return end
    local st = World.state
    st.t = (st.t or 0) - dt
    if st.t <= 0 then
        st.t = 5
        st.zone = World.Zone()
        st.night = World.Night()
        st.holiday = World.Holiday()
    end
    local on = ns.db.settings.weather
    -- dusk tint (separate from the lights-off darkness)
    local dark = on and math.max((st.night or 0) * 0.42, World.DARK[st.zone or 0] and 0.36 or 0) or 0
    st.dark = ns.Approach(st.dark or 0, dark, 1.5, dt)
    S.dusk:SetAlpha(st.dark)
    if not on or not ns.Device.frame:IsShown() then return end
    local W = ns.Screens.W
    -- weather particles
    st.p = (st.p or 0) - dt
    local home = ns.Art.BG[ns.db.settings.bg or "shore"]
    if home and home.underwater then st.p = 1 end
    if st.p <= 0 then
        local kind
        if World.SNOW[st.zone or 0] then kind = "snow"
        elseif World.RAIN[st.zone or 0] then kind = "rain" end
        local hfx = st.holiday and st.holiday.fx
        if kind == "snow" then
            st.p = 0.12
            S.fx:Emit({kind = "2:snow", x = math.random() * W, y = ns.Screens.H + 10, vx = (math.random() - 0.5) * 12,
                       vy = -28 - math.random() * 14, life = 7, size = 7 + math.random() * 5, wobble = 10})
        elseif kind == "rain" then
            st.p = 0.05
            S.fx:Emit({kind = "2:rain", x = math.random() * (W + 40), y = ns.Screens.H + 10, vx = -30,
                       vy = -260, life = 1.4, size = 9, gravity = 0})
        elseif hfx then
            st.p = 0.9
            S.fx:Emit({kind = hfx, x = math.random() * W, y = ns.Screens.H * (0.55 + math.random() * 0.35),
                       vy = hfx == "2:snow" and -18 or 6, life = 4, size = 12 + math.random() * 6, wobble = 8,
                       add = hfx == "glow", color = hfx == "glow" and {1, 0.4, 0.3} or nil})
        else
            st.p = 1
        end
    end
    -- moods: shivers in the snow, nerves in Duskwood
    st.mood = (st.mood or 20) - dt
    if st.mood <= 0 then
        st.mood = 25 + math.random() * 30
        if World.SNOW[st.zone or 0] and canReact() then World.React("shiver")
        elseif World.DARK[st.zone or 0] and canReact() then World.React("scared") end
    end
end

---------------------------------------------------------------- emotes
-- Your /dance, /wave, /bow and friends: your murloc answers.
local EMOTES = {DANCE = "dance", WAVE = "wave", BOW = "bow", HUG = "love", KISS = "love", LOVE = "love",
                CHEER = "cheer", CRY = "cry", APPLAUD = "cheer", CLAP = "cheer"}
function World.Emote(token)
    local what = EMOTES[tostring(token or ""):upper()]
    if not what or not canReact() then return end
    local p = ns.db.pet
    local S = ns.Screens.S
    ns.Log("emote", what)
    ns.Awards.Bump("emotes")
    if what == "dance" or what == "wave" or what == "bow" then
        if ((p.tricks or {})[what] or 0) >= 100 then
            ns.Screens.Perform(what, function() end)
        else
            S.actor:SetPose("happy")
            S.actor:Do("hop", {hops = 1})
            ns.Screens.BusyFor(1)
            ns.Screens.Toast((p.name or "Your murloc") .. " tries to " .. what .. "! (Teach it in Play)", 2.5)
        end
    elseif what == "love" then
        S.fx:Burst("heart", S.actor.x, ns.Screens.GROUND + 80, 6, {speed = 50, size = 14, life = 1.2, gravity = -10, lift = 30})
        p.happy = math.min(Sim.MAX, p.happy + 0.25)
        World.Voice("happy")
    elseif what == "cheer" then
        ns.Screens.Cheer(2)
    elseif what == "cry" then
        World.React("died")
    end
end

---------------------------------------------------------------- events
local LOOT_SELF = LOOT_ITEM_SELF and LOOT_ITEM_SELF:gsub("%%s", "(.+)"):gsub("%.$", "")
local LOOT_SELF_MULTI = LOOT_ITEM_SELF_MULTIPLE and LOOT_ITEM_SELF_MULTIPLE:gsub("%%s", "(.+)"):gsub("%%d", "%%d+"):gsub("%.$", "")

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:RegisterEvent("CHAT_MSG_LOOT")
f:RegisterEvent("PLAYER_DEAD")
f:SetScript("OnEvent", function(_, event, ...)
    if not ns.db then
        if event ~= "PLAYER_LOGIN" then return end
    end
    if event == "PLAYER_LOGIN" then
        C_Timer_After(3, function()
            if not ns.db then return end
            World.Daily()
            World.Celebrate()
        end)
        if hooksecurefunc and DoEmote then hooksecurefunc("DoEmote", function(token) World.Emote(token) end) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        local name = ns.UnitSafe(UnitName, "target")
        if name and ns.UnitSafe(UnitIsPlayer, "target") == false then
            local n = name:lower()
            if n:find("murloc") or n:find("mrgl") then
                local now = GetTime()
                if not World.lastMurloc or now - World.lastMurloc > 60 then
                    World.lastMurloc = now
                    World.React("murloc")
                end
            end
        end
    elseif event == "CHAT_MSG_LOOT" then
        local msg = ...
        if not ns.Usable(msg) then return end
        local link = (LOOT_SELF_MULTI and msg:match(LOOT_SELF_MULTI)) or (LOOT_SELF and msg:match(LOOT_SELF))
        if link then
            local q = GetItemInfo and select(3, GetItemInfo(link))
            if q and q >= 3 then World.React("rareloot") else World.React("loot") end
        end
    elseif event == "PLAYER_DEAD" then
        World.React("died")
    end
end)

