-- Offline runner: lua5.1 tests/run.lua <spec> [iterations] [seed]
-- Prints mean DPS and per-spell numbers as JSON-ish lines for tools/compare.py.
local root = arg[0]:match("^(.*)/tests/[^/]*$") or "."
_G.SpecSimNS = {}
local NS = _G.SpecSimNS
local function load(path)
  local f = assert(loadfile(root .. "/" .. path))
  f("SpecSim", NS)
end
for _, f in ipairs({ "Engine/Core.lua", "Engine/APL.lua", "Engine/Common.lua", "Engine/Melee.lua", "Engine/Pets.lua", "Engine/Items.lua", "Engine/Tank.lua", "Engine/Heal.lua", "Classes/Mage.lua",
  "Classes/Warlock.lua", "Classes/Priest.lua", "Classes/Druid.lua", "Classes/Shaman.lua", "Classes/Rogue.lua",
  "Classes/Warrior.lua", "Classes/Hunter.lua", "Classes/Paladin.lua" }) do
  local fh = io.open(root .. "/" .. f)
  if fh then fh:close(); load(f) end
end
local spec = arg[1]
local n = tonumber(arg[2]) or 1000
NS.Engine.seed(tonumber(arg[3]) or 12345)
load("Data/" .. spec .. ".lua")
local F = NS.Engine.new(NS.Data[spec]())
local t0 = os.clock()
local sums = {}
for i = 1, n do
  F:run_one()
  if F.measures then for k, v in pairs(F.measures) do sums[k] = (sums[k] or 0) + v end end
end
for k, v in pairs(sums) do print(string.format("MEASURE %s %.1f", k, v / n)) end
if F.tank then
  local m = F.tank.metrics
  local t = {}
  for k, v in pairs(m) do t[#t + 1] = string.format("%s %.1f", k, v / n) end
  table.sort(t); print("BOSS " .. table.concat(t, " "))
end
local dt = os.clock() - t0
local mean, sd = F:mean_dps()
print(string.format("DPS %.2f sd %.2f n %d secs %.3f per_fight_ms %.3f", mean, sd, n, dt, dt / n * 1000))
if #F.unbound > 0 then print("UNBOUND " .. table.concat(F.unbound, " ")) end
if F.apl_unknown then local t = {} for k in pairs(F.apl_unknown) do t[#t + 1] = k end print("APLUNKNOWN " .. table.concat(t, " ")) end
print("ITEMS " .. #F.rotation.items .. " PREPULL " .. #F.rotation.prepull)
for _, sp in ipairs(F.spells) do
  local m = sp.metrics
  if m.casts > 0 or m.damage > 0 then
    print(string.format("SPELL %s casts %.3f hits %.3f crits %.3f misses %.3f ticks %.3f dmg %.1f thr %.0f class %s", sp.key, m.casts / n,
      m.hits / n, m.crits / n, m.misses / n, (m.ticks + m.crit_ticks) / n, m.damage / n, (m.threat or 0) / n, tostring(sp.class_spell)))
  end
end
for _, U in ipairs(F.pets or {}) do
  for _, sp in ipairs(U.spells) do
    local m = sp.metrics
    if m.casts > 0 or m.damage > 0 then
      print(string.format("SPELL pet:%s casts %.3f hits %.3f crits %.3f misses %.3f ticks %.3f dmg %.1f class %s", sp.key, m.casts / n,
        m.hits / n, m.crits / n, m.misses / n, (m.ticks + m.crit_ticks) / n, m.damage / n, (m.threat or 0) / n, tostring(sp.class_spell)))
    end
  end
end
for _, U in ipairs(F.units) do
  for _, a in ipairs(U.aura_list) do
    if a.key and a.procs > 0 and (a.duration ~= math.huge or os.getenv("ALLAURAS")) then
      print(string.format("AURA %s procs %.3f uptime %.2f label %s", a.key, a.procs / n, a.uptime / n / 1e6, a.label))
    end
  end
end
for k, v in pairs(F.gains) do print(string.format("GAIN %s %.1f", k, v / n)) end
