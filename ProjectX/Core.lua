-- Project X: shared helpers, settings and the playtest log.
local ADDON, ns = ...
ns.VERSION = "0.6.0-dev10"
ns.PATH = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"

function ns.Print(msg) print("|cffe04030Project X:|r " .. tostring(msg)) end

function ns.InitDB()
    ProjectXDB = ProjectXDB or {}
    local db = ProjectXDB
    db.settings = db.settings or {}
    local s = db.settings
    if s.sound == nil then s.sound = true end
    if s.combatHide == nil then s.combatHide = true end
    if s.scale == 0.68 then s.scale = nil end -- the old fixed size; no size now means "fit the screen"
    s.speed = s.speed == 1.6 and 2 or s.speed == 2.5 and 3 or s.speed or 1 -- older builds had other steps
    s.minimap = s.minimap or {angle = 215}
    db.stats = db.stats or {runs = 0, wins = 0, best = 0}
    db.stats.heroes = db.stats.heroes or {}
    db.war = db.war or 0 -- highest War Rank unlocked
    db.stats.feats = db.stats.feats or {} -- abilities opened by a feat
    db.tip = db.tip or 1 -- the next of the short tips in the first fight
    db.log = db.log or {}
    ns.db = db
    return db
end

local last = {}
function ns.Sound(name)
    if not ns.db.settings.sound then return end
    local now = GetTime()
    if last[name] and now - last[name] < 0.06 then return end -- three wards at once are one sound
    last[name] = now
    PlaySoundFile("Interface\\AddOns\\" .. ADDON .. "\\Sounds\\" .. name .. ".ogg", "SFX")
end

-- One short line per fight or choice, for playtest reports.
function ns.Log(...)
    local t = {date("%m-%d %H:%M")}
    for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end
    local log = ns.db.log
    log[#log + 1] = table.concat(t, " | ")
    while #log > 200 do table.remove(log, 1) end
end

function ns.Clamp(v, a, b) return v < a and a or v > b and b or v end
