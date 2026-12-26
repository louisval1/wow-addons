-- Offline: DPS of a build with groups of raid buffs, consumables and boss debuffs switched off.
-- Usage: lua5.1 tests/raid.lua <build> <fights>   (prints one line per choice, for tools/raidcheck.py)
local root = arg[0]:match("^(.*)/tests/[^/]*$") or "."
local NS = {}
_G.SpecSimNS = NS
local build_id, fights = arg[1], tonumber(arg[2]) or 500
for line in io.lines(root .. "/ForeverSim.toc") do
  local path = line:match("^([%w_\\%-]+%.lua)%s*$")
  if path then
    path = path:gsub("\\", "/")
    local is_data = path:match("^Data/")
    local is_ui = path == "UI.lua" or path == "Tooltip.lua" or path == "Runner.lua" or path == "Sheet.lua" or path == "Compare.lua"
    if not is_ui and (not is_data or path == "Data/" .. build_id .. ".lua") then
      assert(loadfile(root .. "/" .. path))("SpecSim", NS)
    end
  end
end
local E = NS.Engine
local build = assert(NS.FindBuild(build_id), "unknown build")
local choices = {
  { "all", {} },
  { "nobuffs", { buffs = false } },
  { "noconsumables", { consumables = false } },
  { "nodebuffs", { debuffs = false } },
  { "none", { buffs = false, consumables = false, debuffs = false } },
}
-- SINGLES=1: every buff, consumable and debuff left out on its own instead, then two pairs
if os.getenv("SINGLES") then
  choices = {}
  local by_group = {}
  for _, g in ipairs(NS.Raid.Groups) do
    by_group[g.id] = NS.Raid.Members(build_id, g.id)
    for _, m in ipairs(by_group[g.id]) do choices[#choices + 1] = { "single:" .. m.key, { off = { [m.key] = true } } } end
  end
  for _, g in ipairs({ "debuffs", "buffs" }) do
    local l = by_group[g]
    if #l >= 2 then
      choices[#choices + 1] = { "pair:" .. l[1].key .. "+" .. l[#l].key, { off = { [l[1].key] = true, [l[#l].key] = true } } }
    end
  end
end
-- EXTRAS=1: every buff and debuff outside the standard set switched on by itself, then all of them
if os.getenv("EXTRAS") then
  choices = {}
  local all = {}
  for _, g in ipairs(NS.Raid.Groups) do
    for _, m in ipairs(NS.Raid.Members(build_id, g.id)) do
      if m.extra then
        choices[#choices + 1] = { "extra:" .. m.key, { extra = { [m.key] = true } } }
        all[m.key] = true
      end
    end
  end
  choices[#choices + 1] = { "extra:all", { extra = all } }
end
-- CHOICES=1: every other flask, food, elixir and potion in place of the standard one, and none
if os.getenv("CHOICES") then
  choices = {}
  local only = os.getenv("KIND")
  for _, kind in ipairs(NS.Raid.Kinds(build_id)) do
    if not only or only == kind.key then
      if kind.standard then choices[#choices + 1] = { "choice:" .. kind.key .. ":0", { choice = { [kind.key] = 0 } } } end
      for _, o in ipairs(kind.options) do
        if o.id ~= kind.standard then
          choices[#choices + 1] = { "choice:" .. kind.key .. ":" .. o.id, { choice = { [kind.key] = o.id } } }
        end
      end
    end
  end
end
for _, c in ipairs(choices) do
  local data = NS.Data[build_id]()
  -- SECONDS=180: a fight of another length
  if os.getenv("SECONDS") then data.encounter.duration = tonumber(os.getenv("SECONDS")) * 1000000 end
  NS.Raid.Apply(data, build, c[2], nil)
  local F = E.new(data)
  local sum = 0
  for i = 1, fights do
    E.seed(7919 * i + 104729)
    sum = sum + F:run_one()
  end
  print(string.format("RAID %s %.2f", c[1], sum / fights))
end
