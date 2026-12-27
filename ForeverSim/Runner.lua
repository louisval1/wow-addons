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
    -- a healer's list is by healing done (overhealing left out) and shields
    local amount = F.healer and ((m.healing or 0) + (m.shielding or 0)) or m.damage
    if amount > 0 then
      local id = sp.key:match("^([^:]+)")
      local row = by_id[id]
      if not row then
        row = { id = id, class_spell = sp.class_spell, damage = 0, casts = 0, hits = 0, crits = 0 }
        by_id[id] = row
        list[#list + 1] = row
      end
      row.damage = row.damage + amount / fights
      row.casts = row.casts + m.casts / fights
      row.hits = row.hits + (m.hits + m.ticks) / fights
      row.crits = row.crits + (m.crits + m.crit_ticks) / fights
      total = total + amount / fights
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
  -- delta: a stat test; change: one worn item left out; v: an item tried in a slot
  local function make(delta, change, v)
    local data = NS.Data[j.build]()
    -- a fight of another length than the build's standard one
    if j.fight_seconds and data.encounter then data.encounter.duration = j.fight_seconds * 1000000 end
    local sheet = (v and v.sheet) or j.sheet
    if v and v.delta then
      local d = {}
      for k, x in pairs(v.delta) do d[k] = x end
      for k, x in pairs(delta or {}) do d[k] = (d[k] or 0) + x end
      delta = d
    end
    local plain = not delta and not change and not v
    -- a character built from its gear: what the gear gives is one more change to the stats
    local built = sheet and sheet.built
    -- the offline tests look at the character after each step
    local function stage(name) if plain and NS.OnStage then NS.OnStage(name, data) end end
    stage("standard")
    if sheet or delta then NS.Stats.Apply(data, sheet, delta, build) end
    stage("sheet")
    if j.talents and NS.Talents then
      local report = NS.Talents.Apply(data, build, j.talents, sheet ~= nil and not built)
      if plain then j.talent_report = report end
    end
    stage("talents")
    if sheet and not built and j.mine and NS.Stats.OwnAuras then
      local own = NS.Stats.OwnAuras(data, j.mine)
      if plain then j.own_auras = own end
    end
    if j.raid and NS.Raid then
      local counted = sheet and not built
      local report = NS.Raid.Apply(data, build, j.raid, counted and (j.mine or { ids = {}, names = {} }) or nil, counted and sheet or nil)
      if plain then j.raid_report = report end
    end
    stage("raid")
    -- after the stats: proc chances follow the speed of the weapons now in hand
    local worn = (v and v.worn) or j.worn
    if worn and NS.Worn then
      local report = NS.Worn.Apply(data, worn, build, change)
      if plain then j.gear = report end
    end
    stage("gear")
    local F = E.new(data)
    F.pause = pause
    return F
  end
  local n = j.fights
  local F = make(nil)
  local base, sum, sumsq = {}, 0, 0
  local extra = {}
  j.stage = "Fights"
  for i = 1, n do
    E.seed(seed_of(i))
    local dps = F:run_one()
    base[i] = dps
    sum, sumsq = sum + dps, sumsq + dps * dps
    for k, x in pairs(F.measures or {}) do extra[k] = (extra[k] or 0) + x end
    j.done = j.done + 1
    j.dps = sum / i
  end
  local mean = sum / n
  j.dps = mean
  j.err = n > 1 and math.sqrt(math.max(0, sumsq / n - mean * mean) / (n - 1)) or 0
  j.measures = {}
  for k, x in pairs(extra) do j.measures[k] = x / n end
  j.spells = spell_table(F, n)
  j.unbound = F.unbound
  -- the same fights again with one thing changed: the difference is what that thing is worth
  local function against(F2)
    local dsum, dsq = 0, 0
    local more = {}
    for i = 1, n do
      E.seed(seed_of(i))
      local d = F2:run_one() - base[i]
      dsum, dsq = dsum + d, dsq + d * d
      for k, x in pairs(F2.measures or {}) do more[k] = (more[k] or 0) + x end
      j.done = j.done + 1
    end
    local dmean = dsum / n
    local other = {}
    for k, x in pairs(more) do other[k] = x / n - (j.measures[k] or 0) end
    return dmean, n > 1 and math.sqrt(math.max(0, dsq / n - dmean * dmean) / (n - 1)) or 0, other
  end
  j.compared = {}
  for _, v in ipairs(j.variants or {}) do
    j.stage = v.label or "Item"
    local value, err, other = against(make(nil, nil, v))
    j.compared[#j.compared + 1] = { key = v.key, value = value, err = err, other = other, variant = v }
  end
  j.effects = {}
  for _, id in ipairs(j.pieces or {}) do
    j.stage = "Item effects"
    local v, e = against(make(nil, { without = id }))
    j.effects[id] = { value = -v, err = e }
  end
  if not j.want_weights then return end
  for _, stat in ipairs(NS.Stats.List(build)) do
    j.stage = stat.label
    local dmean, derr, other = against(make({ [stat.key] = stat.step }))
    local w = {
      key = stat.key, label = stat.label, unit = stat.unit,
      value = dmean / stat.step, err = derr / stat.step,
    }
    for k, x in pairs(other) do w[k] = x / stat.step end
    j.weights[#j.weights + 1] = w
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

-- opts: build, fights, budget (ms of each frame), sheet (or nil), worn, weights (bool),
-- measure_gear (bool), raid ({ buffs =, consumables =, debuffs = }), mine (Raid.Mine()),
-- talents (a Talents.Plan), variants ({ { key =, label =, worn =, delta =, sheet = }, ... }),
-- on_update, on_done
function Runner.Start(opts)
  Runner.Stop()
  local build = NS.FindBuild(opts.build)
  if not build or not NS.Data[opts.build] then return nil, "That build is not ready yet." end
  local stats = opts.weights and #NS.Stats.List(build) or 0
  local pieces = opts.worn and opts.measure_gear and NS.Worn and NS.Worn.Pieces(opts.worn, opts.build) or {}
  stats = stats + #pieces + #(opts.variants or {})
  job = {
    pieces = pieces, variants = opts.variants,
    build = opts.build, fights = opts.fights or 300, budget = opts.budget or 4, sheet = opts.sheet,
    worn = opts.worn, raid = opts.raid, mine = opts.mine, talents = opts.talents,
    fight_seconds = opts.fight_seconds,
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
