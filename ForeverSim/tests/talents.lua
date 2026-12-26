-- Offline: DPS of a build with another set of talents laid over its standard ones.
-- Usage: lua5.1 tests/talents.lua <build> <fights> <talent string> [more strings]
-- Prints one line per string, for tools/talentcheck.py.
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
assert(loadfile(root .. "/Talents/" .. build_id .. ".lua"))("SpecSim", NS)
local E = NS.Engine
local build = assert(NS.FindBuild(build_id), "unknown build")
for i = 3, #arg do
  local data = NS.Data[build_id]()
  local plan = assert(NS.Talents.FromString(build_id, arg[i]))
  local report = NS.Talents.Apply(data, build, plan, false)
  local ok, F = pcall(E.new, data)
  if not ok then
    print("TALENTS " .. arg[i] .. " ERROR " .. tostring(F))
  else
    local sum, bad = 0, nil
    for n = 1, fights do
      E.seed(7919 * n + 104729)
      local good, dps = pcall(F.run_one, F)
      if not good then bad = dps break end
      sum = sum + dps
    end
    local missing = {}
    for kind in pairs(report.missing) do missing[#missing + 1] = kind end
    for _, u in ipairs(F.unbound or {}) do missing[#missing + 1] = "unbound:" .. tostring(u) end
    if bad then
      print("TALENTS " .. arg[i] .. " ERROR " .. tostring(bad))
    else
      print(string.format("TALENTS %s %.2f %d %s", arg[i], sum / fights, report.changed, table.concat(missing, ",")))
    end
  end
end
