-- Pocket Murloc: shared helpers, saved data and a tiny event bus.
local ADDON, ns = ...
ns.NAME = "Pocket Murloc"
ns.VERSION = "1.0.1-dev1"
ns.MEDIA = "Interface\\AddOns\\PocketMurloc\\Media\\"
ns.SOUNDS = "Interface\\AddOns\\PocketMurloc\\Sounds\\"

local listeners = {}
function ns.On(event, fn)
    listeners[event] = listeners[event] or {}
    table.insert(listeners[event], fn)
end
local LOGGED = {HATCH = true, EVOLVE = true, DIE = true, MISTAKE = true, SICK = true, POOP = true, SLEEP = true,
                WAKE = true, CALL = true, WISH = true, WISH_END = true, ELDER = true, MATED = true, FAKE = true}
function ns.Fire(event, ...)
    if LOGGED[event] and ns.Log then
        local a, b = select(2, ...)
        ns.Log(event, type(a) ~= "table" and a or nil, type(b) ~= "table" and b or nil)
    end
    local list = listeners[event]
    if not list then return end
    for i = 1, #list do list[i](...) end
end

function ns.Clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
function ns.Lerp(a, b, t) return a + (b - a) * t end
function ns.Smooth(t) t = ns.Clamp(t, 0, 1) return t * t * (3 - 2 * t) end
function ns.EaseOutBack(t)
    t = ns.Clamp(t, 0, 1)
    local c = 1.70158
    return 1 + (c + 1) * (t - 1) ^ 3 + c * (t - 1) ^ 2
end
-- Moves `cur` toward `target` without overshoot, frame-rate independent.
function ns.Approach(cur, target, rate, dt)
    return target + (cur - target) * math.exp(-rate * dt)
end

function ns.AddShells(n)
    ns.db.shells = math.max(0, ns.db.shells + n)
    if ns.Awards then ns.Awards.Check() end
end

function ns.Print(msg)
    print("|cff33ddccPocket Murloc|r: " .. msg)
end

function ns.FormatAge(secs)
    -- Like the toy, age counts in murloc "years": one per 4 hours lived.
    local years = math.floor((secs or 0) / (4 * 3600))
    if years == 0 then return (secs or 0) < 3600 and "a few weeks" or "a few months" end
    return years == 1 and "1 year" or (years .. " years")
end

function ns.FormatTime(secs)
    secs = math.max(0, math.floor(secs + 0.5))
    if secs >= 3600 then return string.format("%dh %02dm", math.floor(secs / 3600), math.floor(secs % 3600 / 60)) end
    if secs >= 60 then return string.format("%dm %02ds", math.floor(secs / 60), secs % 60) end
    return secs .. "s"
end

local DEFAULTS = {
    settings = {
        awayPace = 0.25,     -- share of real time that passes while logged out
        canDie = true,       -- neglect and old age can end a life
        sound = true,
        chatAlerts = true,
        mini = true,         -- little pet bubble while the device is closed
        scale = 1,
        bg = "shore",
        voice = true,        -- little "mrglglgl" calls
        alerts = "all",      -- chat reminders: all, important (sick/hungry), off
        repeatMin = 0,       -- remind again every N minutes while it still calls (0 = once)
        weather = true,      -- real night by your clock and zone weather on the screen
        minimap = {angle = 200, hide = false},
        skin = "teal",       -- device shell colour
        chatter = true,      -- murloc speech bubbles
        translate = true,    -- with a translation under the mrgls
        bigText = false,     -- larger text in menus
        realVoice = true,    -- the game's murloc sound when available, else the synthesized mrgl
    },
    shells = 20,
    pantry = {},             -- bought food: key -> count
    owned = {shore = true},  -- backgrounds and toys bought
    memorial = {},
    gen = 0,
    stats = {gamesWon = 0, gamesPlayed = 0, raised = 0},
    album = {},              -- adult form -> times raised
    awards = {},             -- achievement key -> time earned
    hats = {},               -- hat key -> owned
    zones = {},              -- map ids visited (for "new zone" rewards)
    daily = {},              -- day, earned: adventure shells today
    colours = {},            -- colour variant -> times hatched
    streak = {count = 0, best = 0},  -- days in a row you visited
    holidays = {},           -- holiday key .. year -> celebrated
    log = {},                -- playtest log (see ns.Log, /murloc log)
    skins = {teal = true},   -- device shells owned
    furniture = {},          -- furniture key -> owned
    decor = {},              -- home slot (left, back, right) -> furniture key
    eggs = {},               -- egg basket: spare eggs (colour keys) to hatch or gift
    collection = {},         -- "form:colour" -> raised as an adult
    gifts = {},              -- mailbox gift key -> times found
    week = {},               -- weekly quests and treasure hunt
}

-- Playtest log: a small ring of events with the pet's state, so testers can
-- send their SavedVariables and timers can be tuned from real play.
ns.LOG_MAX = 1500
function ns.Log(kind, a, b)
    local db = ns.db
    if not db or not db.log then return end
    local p = db.pet or {}
    local log = db.log
    log[#log + 1] = string.format("%d|%s|%s|%d|%.1f|%.1f|%d|%d|%s|%s", time and time() or 0, kind, p.stage or "-",
        math.floor(p.age or 0), p.hunger or 0, p.happy or 0, p.total or 0, math.floor(p.weight or 0),
        tostring(a or ""), tostring(b or ""))
    while #log > ns.LOG_MAX do table.remove(log, 1) end
end

-- Balance numbers from the log, per hour played: how often it calls, how
-- many care mistakes, how hungry it is when fed. (/murloc log stats)
function ns.LogStats(log)
    local played, lastT, n = 0, nil, {}
    local hungerAtFeed, feeds = 0, 0
    for _, line in ipairs(log) do
        local t, kind, _, _, hunger = line:match("^(%d+)|([^|]*)|([^|]*)|(%d+)|([%d.]+)")
        t = tonumber(t)
        if t then
            if kind == "login" then lastT = t
            elseif lastT and t >= lastT then played = played + math.min(t - lastT, 900); lastT = t end
            if kind == "logout" then lastT = nil end
            n[kind] = (n[kind] or 0) + 1
            if kind == "food" or kind == "feed" then hungerAtFeed, feeds = hungerAtFeed + tonumber(hunger), feeds + 1 end
        end
    end
    local hours = math.max(played / 3600, 0.01)
    local function per(k) return string.format("%.1f", (n[k] or 0) / hours) end
    return {
        string.format("Playtest stats over %.1f hours played (%d lines):", played / 3600, #log),
        "Per hour: calls " .. per("CALL") .. ", care mistakes " .. per("MISTAKE") .. ", sick " .. per("SICK")
            .. ", poops " .. per("POOP") .. ", naps " .. per("SLEEP") .. ", games " .. per("game"),
        feeds > 0 and string.format("Average hunger right after a meal: %.1f of 4 hearts (%d meals)", hungerAtFeed / feeds, feeds)
            or "No meals logged yet.",
    }
end

local function fill(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            fill(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

-- One murloc for the whole account, or (per character, after /reload) a
-- character's own murloc kept in PocketMurlocCharDB.
-- Newer clients hand addons "secret" values (unit tokens, names, chat text)
-- in some places, such as world tooltips and instances. Using one in any way
-- throws an error, so check first. Returns true for a plain, usable value.
function ns.Usable(v)
    if v == nil then return false end
    if issecretvalue and issecretvalue(v) then return false end
    return true
end

-- Calls a unit function, giving nil instead of an error or a secret value.
function ns.UnitSafe(fn, unit)
    if not fn or not ns.Usable(unit) then return nil end
    local ok, v = pcall(fn, unit)
    if ok and ns.Usable(v) then return v end
    return nil
end

function ns.InitDB()
    -- Saved data from when the addon was called TamaWOW: after renaming the
    -- saved file to PocketMurloc.lua its old variable names still load.
    if PocketMurlocDB == nil and TamaWOWDB ~= nil then PocketMurlocDB, TamaWOWDB = TamaWOWDB, nil end
    if PocketMurlocCharDB == nil and TamaWOWCharDB ~= nil then PocketMurlocCharDB, TamaWOWCharDB = TamaWOWCharDB, nil end
    PocketMurlocDB = PocketMurlocDB or {}
    if PocketMurlocCharDB and PocketMurlocCharDB.own then
        PocketMurlocCharDB.db = PocketMurlocCharDB.db or {}
        ns.db, ns.charOwn = PocketMurlocCharDB.db, true
    else
        ns.db, ns.charOwn = PocketMurlocDB, false
    end
    fill(ns.db, DEFAULTS)
    return ns.db
end
