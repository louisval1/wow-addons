-- TamaWOW: shared helpers, saved data and a tiny event bus.
local ADDON, ns = ...
ns.NAME = "TamaWOW"
ns.VERSION = "1.0.0-dev6"
ns.MEDIA = "Interface\\AddOns\\TamaWOW\\Media\\"
ns.SOUNDS = "Interface\\AddOns\\TamaWOW\\Sounds\\"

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
    print("|cff33ddccTamaWOW|r: " .. msg)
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
    log = {},                -- playtest log (see ns.Log, /tama log)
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

function ns.InitDB()
    TamaWOWDB = TamaWOWDB or {}
    fill(TamaWOWDB, DEFAULTS)
    ns.db = TamaWOWDB
    return ns.db
end
