-- Offline: how much DPS a stat change adds in this addon, on the same fights with and without it.
-- Usage: lua5.1 tests/weights.lua <build> <fights> Key=amount[,Key=amount] ...
local root = arg[0]:match("^(.*)/tests/[^/]*$") or "."
local NS = {}
_G.SpecSimNS = NS
local build_id, fights = arg[1], tonumber(arg[2]) or 500
for line in io.lines(root .. "/ForeverSim.toc") do
  local path = line:match("^([%w_\\%-]+%.lua)%s*$")
  if path then
    path = path:gsub("\\", "/")
    local is_data = path:match("^Data/")
    local is_ui = path == "UI.lua" or path == "Tooltip.lua" or path == "Runner.lua"
    if not is_ui and (not is_data or path == "Data/" .. build_id .. ".lua") then
      assert(loadfile(root .. "/" .. path))("SpecSim", NS)
    end
  end
end
local E = NS.Engine
local build = assert(NS.FindBuild(build_id), "unknown build")
local function make(delta)
  local data = NS.Data[build_id]()
  if delta then NS.Stats.Apply(data, nil, delta, build) end
  return E.new(data)
end
local F = make(nil)
local base, sum = {}, 0
for i = 1, fights do
  E.seed(7919 * i + 104729)
  base[i] = F:run_one()
  sum = sum + base[i]
end
print(string.format("BASE %.2f", sum / fights))
for a = 3, #arg do
  local delta = {}
  for key, amount in arg[a]:gmatch("([%w]+)=([%-%d%.]+)") do delta[key] = tonumber(amount) end
  local F2 = make(delta)
  local dsum, dsq = 0, 0
  for i = 1, fights do
    E.seed(7919 * i + 104729)
    local d = F2:run_one() - base[i]
    dsum, dsq = dsum + d, dsq + d * d
  end
  local mean = dsum / fights
  local err = math.sqrt(math.max(0, dsq / fights - mean * mean) / (fights - 1))
  print(string.format("DELTA %s %.2f %.2f", arg[a], mean, err))
end
