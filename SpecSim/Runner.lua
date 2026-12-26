-- SpecSim: runs the fights a little at a time, so the game keeps its frame rate.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine

local Runner = {}
NS.Runner = Runner

local clock = debugprofilestop or function() return os.clock() * 1000 end
local driver = CreateFrame and CreateFrame("Frame") or nil
local job
local slice_start, slice_budget = 0, 4

local function pause()
  if clock() - slice_start >= slice_budget then coroutine.yield() end
end

local function seed_of(i) return 7919 * i + 104729 end

local function spell_table(F, fights)
  local by_id, list, total = {}, {}, 0
  for _, sp in ipairs(F.spells) do
    local m = sp.metrics
    if m.damage > 0 then
      local id = sp.key:match("^([^:]+)")
      local row = by_id[id]
      if not row then
        row = { id = id, class_spell = sp.class_spell, damage = 0, casts = 0, hits = 0, crits = 0 }
        by_id[id] = row
        list[#list + 1] = row
      end
      row.damage = row.damage + m.damage / fights
      row.casts = row.casts + m.casts / fights
      row.hits = row.hits + (m.hits + m.ticks) / fights
      row.crits = row.crits + (m.crits + m.crit_ticks) / fights
      total = total + m.damage / fights
    end
  end
  -- a pet or guardian is one line, with all it does added up
  for _, U in ipairs(F.pets or {}) do
    local name = tostring(U.label or "Pet")
    local row = { id = "p" .. (name:match(" %- (.+)$") or name), damage = 0, casts = 0, hits = 0, crits = 0 }
    for _, sp in ipairs(U.spells or {}) do
      local m = sp.metrics
      row.damage = row.damage + m.damage / fights
      row.casts = row.casts + m.casts / fights
      row.hits = row.hits + (m.hits + m.ticks) / fights
      row.crits = row.crits + (m.crits + m.crit_ticks) / fights
    end
    if row.damage > 0 then
      list[#list + 1] = row
      total = total + row.damage
    end
  end
  table.sort(list, function(a, b) return a.damage > b.damage end)
  for _, row in ipairs(list) do row.share = total > 0 and row.damage / total or 0 end
  return list
end

local function work(j)
  local build = NS.FindBuild(j.build)
  local function make(delta, change)
    local data = NS.Data[j.build]()
    if j.sheet or delta then NS.Stats.Apply(data, j.sheet, delta, build) end
    -- after the stats: proc chances follow the speed of the weapons now in hand
    if j.worn and NS.Worn then
      local report = NS.Worn.Apply(data, j.worn, build, change)
      if not change then j.gear = report end
    end
    local F = E.new(data)
    F.pause = pause
    return F
  end
  local n = j.fights
  local F = make(nil)
  local base, sum, sumsq = {}, 0, 0
  j.stage = "Fights"
  for i = 1, n do
    E.seed(seed_of(i))
    local dps = F:run_one()
    base[i] = dps
    sum, sumsq = sum + dps, sumsq + dps * dps
    j.done = j.done + 1
    j.dps = sum / i
  end
  local mean = sum / n
  j.dps = mean
  j.err = n > 1 and math.sqrt(math.max(0, sumsq / n - mean * mean) / (n - 1)) or 0
  j.spells = spell_table(F, n)
  j.unbound = F.unbound
  -- the same fights again with one thing changed: the difference is what that thing is worth
  local function against(F2)
    local dsum, dsq = 0, 0
    for i = 1, n do
      E.seed(seed_of(i))
      local d = F2:run_one() - base[i]
      dsum, dsq = dsum + d, dsq + d * d
      j.done = j.done + 1
    end
    local dmean = dsum / n
    return dmean, n > 1 and math.sqrt(math.max(0, dsq / n - dmean * dmean) / (n - 1)) or 0
  end
  j.effects = {}
  if j.try_item then
    j.stage = "Item effect"
    local v, e = against(make(nil, { with = j.try_item }))
    j.effects[j.try_item] = { value = v, err = e }
  end
  for _, id in ipairs(j.pieces or {}) do
    j.stage = "Item effects"
    local v, e = against(make(nil, { without = id }))
    j.effects[id] = { value = -v, err = e }
  end
  if not j.want_weights then return end
  for _, stat in ipairs(NS.Stats.List(build)) do
    j.stage = stat.label
    local dmean, derr = against(make({ [stat.key] = stat.step }))
    j.weights[#j.weights + 1] = {
      key = stat.key, label = stat.label, unit = stat.unit,
      value = dmean / stat.step, err = derr / stat.step,
    }
  end
end

local function finish(ok, err)
  local j = job
  job = nil
  if driver then driver:SetScript("OnUpdate", nil) end
  if not j then return end
  j.running = false
  if not ok then j.error = tostring(err) end
  j.elapsed = (clock() - j.started) / 1000
  if j.on_done then j.on_done(j) end
end

local last_report = 0
local function step()
  local j = job
  if not j then return end
  if UnitAffectingCombat and UnitAffectingCombat("player") then
    j.waiting = true
    return
  end
  j.waiting = false
  slice_start, slice_budget = clock(), j.budget
  local ok, err = coroutine.resume(j.co)
  j.cpu = j.cpu + (clock() - slice_start)
  if not ok then return finish(false, err) end
  if coroutine.status(j.co) == "dead" then return finish(true) end
  if j.on_update and slice_start - last_report > 150 then
    last_report = slice_start
    j.on_update(j)
  end
end

-- opts: build, fights, budget (ms of each frame), sheet (or nil), weights (bool), on_update, on_done
function Runner.Start(opts)
  Runner.Stop()
  local build = NS.FindBuild(opts.build)
  if not build or not NS.Data[opts.build] then return nil, "That build is not ready yet." end
  local stats = opts.weights and #NS.Stats.List(build) or 0
  local pieces = opts.worn and opts.measure_gear and NS.Worn and NS.Worn.Pieces(opts.worn, opts.build) or {}
  stats = stats + #pieces + (opts.try_item and 1 or 0)
  job = {
    pieces = pieces, try_item = opts.try_item,
    build = opts.build, fights = opts.fights or 300, budget = opts.budget or 4, sheet = opts.sheet,
    worn = opts.worn,
    want_weights = opts.weights, on_update = opts.on_update, on_done = opts.on_done,
    done = 0, total = (opts.fights or 300) * (1 + stats), weights = {}, running = true,
    started = clock(), cpu = 0, stage = "Starting",
  }
  local j = job
  j.co = coroutine.create(function() work(j) end)
  if driver then driver:SetScript("OnUpdate", step) end
  return j
end

function Runner.Stop()
  if job then
    local j = job
    job = nil
    j.running, j.stopped = false, true
    if driver then driver:SetScript("OnUpdate", nil) end
  end
end

function Runner.Job() return job end

-- For the offline test: run a whole job to its end in slices, as the game would.
function Runner.Drain(max_slices)
  local slices = 0
  while job and slices < (max_slices or 1e9) do
    step()
    slices = slices + 1
  end
  return slices
end
