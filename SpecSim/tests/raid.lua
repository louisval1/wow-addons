-- Offline: DPS of a build with groups of raid buffs, consumables and boss debuffs switched off.
-- Usage: lua5.1 tests/raid.lua <build> <fights>   (prints one line per choice, for tools/raidcheck.py)
local root = arg[0]:match("^(.*)/tests/[^/]*$") or "."
local NS = {}
_G.SpecSimNS = NS
local build_id, fights = arg[1], tonumber(arg[2]) or 500
for line in io.lines(root .. "/SpecSim.toc") do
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
for _, c in ipairs(choices) do
  local data = NS.Data[build_id]()
  NS.Raid.Apply(data, build, c[2], nil)
  local F = E.new(data)
  local sum = 0
  for i = 1, fights do
    E.seed(7919 * i + 104729)
    sum = sum + F:run_one()
  end
  print(string.format("RAID %s %.2f", c[1], sum / fights))
end
