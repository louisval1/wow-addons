-- Offline: take the standard gear's effects out and put them back in from the Gear tables.
-- The DPS should stay where it was. Extra item ids are worn on top.
-- Usage: lua5.1 tests/gear.lua <build> <fights> [item id | -item id | e<enchant>:<role>] ...
local root = arg[0]:match("^(.*)/tests/[^/]*$") or "."
local NS = {}
_G.SpecSimNS = NS
local build_id, fights = arg[1], tonumber(arg[2]) or 300
for _, f in ipairs({ "Engine/Core.lua", "Engine/APL.lua", "Engine/Common.lua", "Engine/Melee.lua", "Engine/Pets.lua", "Engine/Items.lua", "Engine/Tank.lua", "Engine/Heal.lua",
  "Classes/Mage.lua", "Classes/Priest.lua", "Classes/Warlock.lua", "Classes/Druid.lua", "Classes/Shaman.lua",
  "Classes/Rogue.lua", "Classes/Warrior.lua", "Classes/Hunter.lua", "Classes/Paladin.lua",
  "Data/" .. build_id .. ".lua", "Gear/" .. build_id .. ".lua", "Builds.lua", "Convert.lua", "Stats.lua", "Gear.lua" }) do
  assert(loadfile(root .. "/" .. f))("SpecSim", NS)
end
local E = NS.Engine
local build = assert(NS.FindBuild(build_id))
local function run(worn)
  local data = NS.Data[build_id]()
  local report
  if worn then report = NS.Worn.Apply(data, worn, build) end
  local F = E.new(data)
  local sum, sq = 0, 0
  for i = 1, fights do
    E.seed(500 + i)
    local d = F:run_one()
    sum, sq = sum + d, sq + d * d
  end
  local mean = sum / fights
  return mean, math.sqrt(math.max(0, sq / fights - mean * mean) / fights), report, F
end
local base, err = run(nil)
print(string.format("STANDARD %.1f +- %.1f", base, err))
local worn = NS.Worn.Standard(build_id)
local again, err2, report = run(worn)
print(string.format("REBUILT  %.1f +- %.1f  (%+.2f%%)  %s", again, err2, (again / base - 1) * 100, NS.Worn.Describe(report)))
local bare = run({})
print(string.format("BARE     %.1f  (%+.2f%%)", bare, (bare / base - 1) * 100))
for a = 3, #arg do
  local w = {}
  local drop = arg[a]:match("^%-(%d+)$")
  for _, x in ipairs(worn) do if tostring(x.id) ~= drop then w[#w + 1] = x end end
  local en, role = arg[a]:match("^e(%d+):(%a+)$")
  if en then w[#w + 1] = { id = 0, enchant = tonumber(en), role = role }
  elseif not drop then w[#w + 1] = { id = tonumber(arg[a]), role = "other" } end
  local dps, e3, rep, F = run(w)
  print(string.format("WITH %s  %.1f +- %.1f  (%+.2f%%)  %s", arg[a], dps, e3, (dps / base - 1) * 100, NS.Worn.Describe(rep)))
end
