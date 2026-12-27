-- SpecSim: your own talents. Every build is simulated from a standard set of talents; this reads
-- the talents you have and lays each rank that differs over that standard character, from the
-- records in the load-on-demand ForeverSimGear_<CLASS> addon (Talents/<build>.lua, tools/talents.py).
local _, NS = ...
NS = NS or _G.SpecSimNS

local Talents = {}
NS.Talents = Talents
NS.TalentData = NS.TalentData or {}

local LOCAL = -1000000000  -- a spell a record brings itself (see tools/gear.py)
local NIL = "@nil"

local cache = {}
function Talents.Table(build_id)
  if cache[build_id] == nil then
    if not NS.TalentData[build_id] and NS.Worn and NS.Worn.Load then
      local build = NS.FindBuild and NS.FindBuild(build_id)
      NS.Worn.Load(build and build.class)
    end
    local make = NS.TalentData[build_id]
    cache = {}  -- one build's table at a time
    cache[build_id] = make and make() or false
  end
  return cache[build_id] or nil
end

local function plain(name)
  -- "Hunter's Mark" and hunters_mark are the same talent
  return (tostring(name):lower():gsub("['\226\128\153]", ""):gsub("[^%a%d]+", "_"):gsub("^_", ""):gsub("_$", ""))
end

-- The talents on the character: { { { name =, rank =, tier =, column = }, ... } per tree }, in the
-- game's own order (row, then column), which is the order the records are written in.
-- One talent by tree and place. Newer clients (Forever 1.60.1 on) answer through
-- C_SpecializationInfo with one table; older ones through GetTalentInfo with a list.
local function talent_at(tab, i)
  local C = C_SpecializationInfo
  if C and type(C.GetTalentInfo) == "function" then
    local ok, t = pcall(C.GetTalentInfo, { specializationIndex = tab, talentIndex = i })
    if ok and type(t) == "table" and t.name then return t.name, t.tier, t.column, t.rank end
  end
  if type(GetTalentInfo) == "function" then
    local ok, name, _, tier, column, rank = pcall(GetTalentInfo, tab, i)
    if ok and type(name) == "table" then return name.name, name.tier, name.column, name.rank end
    if ok and name then return name, tier, column, rank end
  end
end

-- Forever keeps talents as one "trait" tree per class, with one group of nodes for each of the
-- three trees on the talent window. Returns the trees and a few facts for /fsim debug.
local function read_traits(facts)
  local S, T = C_SpecializationInfo, C_Traits
  if not (S and T and T.GetConfigInfo and T.GetTreeNodes and T.GetNodeInfo) then
    facts[#facts + 1] = "no trait functions"
    return nil
  end
  local function call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a = pcall(fn, ...)
    if ok then return a end
  end
  local spec_group = call(S.GetActiveSpecGroup) or 1
  local config = call(S.GetCombatConfigIDForSpecGroup, spec_group)
  if not config and C_ClassTalents then config = call(C_ClassTalents.GetActiveConfigID) end
  facts[#facts + 1] = "spec group " .. tostring(spec_group) .. ", config " .. tostring(config)
  if not config then return nil end
  local info = call(T.GetConfigInfo, config)
  local tree_id = info and info.treeIDs and info.treeIDs[1]
  facts[#facts + 1] = "tree " .. tostring(tree_id)
  if not tree_id then return nil end
  -- the groups that have a header on the talent window are the three trees, left to right
  local tab_of, trees, labels = {}, {}, {}
  for i, d in ipairs(call(T.GetGroupDisplayInfoByTreeID, tree_id) or {}) do
    if d.groupID then
      tab_of[d.groupID] = i
      trees[i] = {}
      labels[i] = tostring(d.displayName or d.groupID)
    end
  end
  facts[#facts + 1] = #trees .. " groups: " .. table.concat(labels, ", ")
  local nodes = call(T.GetTreeNodes, tree_id) or {}
  local loose = 0
  for _, node_id in ipairs(nodes) do
    local node = call(T.GetNodeInfo, config, node_id)
    if node and node.ID and node.ID ~= 0 and node.isVisible ~= false then
      local tab
      for _, g in ipairs(node.groupIDs or {}) do tab = tab or tab_of[g] end
      local entry = (node.activeEntry and node.activeEntry.entryID) or (node.entryIDs and node.entryIDs[1])
      local e = entry and call(T.GetEntryInfo, config, entry)
      local def = e and e.definitionID and call(T.GetDefinitionInfo, e.definitionID)
      local name = def and def.overrideName
      local spell = def and (def.spellID or def.overriddenSpellID)
      if (not name or name == "") and spell then
        name = (C_Spell and call(C_Spell.GetSpellName, spell)) or call(GetSpellInfo, spell)
      end
      if not tab then
        if #trees == 0 then tab = 1 trees[1] = trees[1] or {} else loose = loose + 1 end
      end
      if tab then
        local list = trees[tab]
        list[#list + 1] = {
          name = name or ("node " .. node_id), rank = tonumber(node.ranksPurchased or node.activeRank) or 0,
          tier = tonumber(node.posY) or 0, column = tonumber(node.posX) or 0,
        }
      end
    end
  end
  facts[#facts + 1] = #nodes .. " nodes" .. (loose > 0 and (", " .. loose .. " in no group") or "")
  local total = 0
  for _, list in ipairs(trees) do
    total = total + #list
    table.sort(list, function(a, b)
      if a.tier ~= b.tier then return a.tier < b.tier end
      return a.column < b.column
    end)
  end
  if total == 0 then return nil end
  return trees
end

function Talents.Read(facts)
  facts = facts or {}
  local traits = read_traits(facts)
  if traits then return traits end
  local tabs = type(GetNumTalentTabs) == "function" and GetNumTalentTabs() or nil
  if type(tabs) ~= "number" or tabs < 1 then tabs = 3 end   -- every class has three trees
  local trees, total = {}, 0
  for tab = 1, tabs do
    local list = {}
    local count = type(GetNumTalents) == "function" and GetNumTalents(tab) or nil
    if type(count) ~= "number" or count < 1 then count = nil end
    for i = 1, count or 40 do
      local name, tier, column, rank = talent_at(tab, i)
      if name then
        list[#list + 1] = { name = name, rank = tonumber(rank) or 0, tier = tonumber(tier) or 0, column = tonumber(column) or 0 }
      elseif not count then
        break   -- no count from the game: the first gap ends the tree
      end
    end
    total = total + #list
    table.sort(list, function(a, b)
      if a.tier ~= b.tier then return a.tier < b.tier end
      return a.column < b.column
    end)
    trees[tab] = list
  end
  if total == 0 then return nil end
  return trees
end

-- Which of the three trees holds most of the player's points: 1 to 3 in the order the talent
-- tables use, or nil when it cannot be told. `build_id` is any build of the player's class.
function Talents.MainTree(build_id, mine)
  local data = Talents.Table(build_id)
  mine = mine or Talents.Read()
  if not data or not mine then return nil end
  local by_name, total = {}, 0
  for _, have in ipairs(mine) do
    for _, x in ipairs(have) do
      by_name[plain(x.name)] = x
      total = total + x.rank
    end
  end
  if total == 0 then return nil end
  local points, matched = {}, 0
  for t, tree in ipairs(data.trees) do
    points[t] = 0
    for _, x in ipairs(tree) do
      local m = by_name[x.name]
      if m then points[t] = points[t] + m.rank; matched = matched + m.rank end
    end
  end
  if matched < total / 2 then
    -- names in another language: the trees are taken in the order the game gives them
    for t in ipairs(data.trees) do
      points[t] = 0
      for _, x in ipairs(mine[t] or {}) do points[t] = points[t] + x.rank end
    end
  end
  local best
  for t, n in ipairs(points) do
    if n > 0 and (not best or n > points[best]) then best = t end
  end
  return best
end

-- For /fsim debug: what the game answers when asked for talents, in a few chat lines.
function Talents.Debug(build_id)
  local lines = {}
  local C = C_SpecializationInfo
  lines[1] = string.format("talent functions: GetTalentInfo %s, C_SpecializationInfo.GetTalentInfo %s, C_Traits %s",
    type(GetTalentInfo), C and type(C.GetTalentInfo) or "none", type(C_Traits))
  local facts = {}
  local trees = Talents.Read(facts)
  if #facts > 0 then lines[#lines + 1] = table.concat(facts, "; ") end
  if not trees then
    lines[#lines + 1] = "no talents could be read"
    return lines
  end
  for tab, list in ipairs(trees) do
    local points, names = 0, {}
    for i, x in ipairs(list) do
      points = points + x.rank
      if i <= 3 then names[#names + 1] = tostring(x.name) .. " " .. x.rank end
    end
    lines[#lines + 1] = string.format("tree %d: %d talents, %d points, starts %s", tab, #list, points, table.concat(names, ", "))
  end
  local plan, why, unknown = Talents.Plan(build_id, trees)
  if plan then
    lines[#lines + 1] = "matched: " .. #plan.keys .. " talents differ from the standard build, " .. plan.points .. " points counted"
      .. (plan.by_place and " (by place, not by name)" or "")
  else
    lines[#lines + 1] = "not matched: " .. tostring(why)
  end
  unknown = unknown or (plan and plan.unknown)
  if unknown and #unknown > 0 then
    local some = {}
    for i = 1, math.min(#unknown, 8) do some[i] = unknown[i] end
    lines[#lines + 1] = #unknown .. " names this version expects but did not find: " .. table.concat(some, ", ")
  end
  return lines
end

-- Which ranks differ from the build's standard talents.
-- Returns { keys = { "tree.talent.rank", ... }, same = bool, points = n } or nil and a reason.
-- Hunter talents that do something only while a pet fights
local PET_TALENTS = {
  endurance_training = true, focused_fire = true, improved_revive_pet = true, bestial_swiftness = true,
  unleashed_fury = true, improved_mend_pet = true, ferocity = true, spirit_bond = true, intimidation = true,
  bestial_discipline = true, frenzy = true, bestial_wrath = true,
}

function Talents.Plan(build_id, mine)
  local data = Talents.Table(build_id)
  if not data then return nil, "the talent tables for this build are not installed" end
  if not mine then return nil, "your talents could not be read from the game (type /fsim debug and send me the lines)" end
  -- By name where the client speaks English: the game's trees need not come in the same order
  -- or hold the same number of talents as the ones this version knows.
  local by_name = {}
  for t, have in ipairs(mine) do
    for _, x in ipairs(have) do by_name[plain(x.name)] = by_name[plain(x.name)] or x end
  end
  local unknown, known = {}, 0
  for _, tree in ipairs(data.trees) do
    for _, x in ipairs(tree) do
      if not x.name:find("^talent_%d") then
        if by_name[x.name] then known = known + 1 else unknown[#unknown + 1] = x.name end
      end
    end
  end
  local named = known > 0 and #unknown <= known / 10   -- a few renamed talents do not spoil it
  local same_shape = true
  for t, tree in ipairs(data.trees) do
    if not mine[t] or #mine[t] ~= #tree then same_shape = false end
  end
  if not named and not same_shape then
    return nil, "your talent trees are laid out differently from the ones this version knows (type /fsim debug and send me the lines)", unknown
  end
  local function rank_of(t, k, x)
    local m
    if named then m = by_name[x.name] end
    if not m and same_shape then m = mine[t][k] end
    local rank = m and m.rank or x.std   -- a talent that cannot be found stays as the build has it
    return rank > x.max and x.max or rank
  end
  -- Lone Wolf: no pet fights, and its record already holds the loss of everything the pet
  -- talents gave, so those stay as the build has them (else that loss is taken twice)
  local no_pet = false
  for t, tree in ipairs(data.trees) do
    for k, x in ipairs(tree) do
      if x.name == "lone_wolf" and rank_of(t, k, x) > 0 and x.std == 0 then no_pet = true end
    end
  end
  local keys, points = {}, 0
  for t, tree in ipairs(data.trees) do
    for k, x in ipairs(tree) do
      local rank = rank_of(t, k, x)
      points = points + rank
      if no_pet and PET_TALENTS[x.name] then rank = x.std end
      if rank ~= x.std then keys[#keys + 1] = t .. "." .. k .. "." .. rank end
    end
  end
  return { keys = keys, same = #keys == 0, points = points, by_place = not named, unknown = named and unknown or nil }
end

local function relocate(x, base)
  if type(x) ~= "table" then return end
  for k, v in pairs(x) do
    if type(v) == "number" then
      if v <= LOCAL and v > -math.huge then x[k] = base + (LOCAL - v) end
    elseif type(v) == "table" then
      relocate(v, base)
    end
  end
end

local function copy(x)
  if type(x) ~= "table" then return x end
  local out = {}
  for k, v in pairs(x) do out[k] = copy(v) end
  return out
end

local function walk(root, path)
  local at, last = root, nil
  for part in path:gmatch("[^.]+") do
    if last ~= nil then
      if type(at) ~= "table" then return nil end
      local nxt = at[last]
      if nxt == nil then nxt = {} at[last] = nxt end
      at = nxt
    end
    last = tonumber(part) or part
  end
  if type(at) ~= "table" then return nil end
  return at, last
end

-- add: an amount, mul: a factor, set: the value itself. `skip` names paths to leave alone.
local function change(root, c, base, skip)
  if type(root) ~= "table" or not c then return end
  for path, d in pairs(c.add or {}) do
    if not (skip and skip(path)) then
      local t, k = walk(root, path)
      if t and (t[k] == nil or type(t[k]) == "number") then t[k] = (t[k] or 0) + d end
    end
  end
  for path, f in pairs(c.mul or {}) do
    if not (skip and skip(path)) then
      local t, k = walk(root, path)
      if t and (t[k] == nil or type(t[k]) == "number") then t[k] = (t[k] or 1) * f end
    end
  end
  for path, v in pairs(c.set or {}) do
    if not (skip and skip(path)) then
      local t, k = walk(root, path)
      if t then
        if v == NIL then
          t[k] = nil
        elseif type(v) == "table" then
          v = copy(v)
          relocate(v, base)
          t[k] = v
        elseif type(v) == "number" and v <= LOCAL and v > -math.huge then
          t[k] = base + (LOCAL - v)
        else
          t[k] = v
        end
      end
    end
  end
end

-- Stats the character sheet gives as they are, talents included: a talent record leaves them be.
local SHEET_STATS = {
  AttackPower = true, RangedAttackPower = true, PhysicalCritPercent = true, PhysicalHitPercent = true,
  SpellDamage = true, SpellCritPercent = true, SpellHitPercent = true, Intellect = true, Spirit = true, MP5 = true,
  HolyDamage = true, FireDamage = true, NatureDamage = true, FrostDamage = true, ShadowDamage = true, ArcaneDamage = true,
}

local function by_label(list)
  local out = {}
  for i, a in ipairs(list or {}) do out[a.label] = i end
  return out
end

local function drop_labels(list, labels)
  if not list or not labels or #labels == 0 then return list end
  local gone, keep = {}, {}
  for _, l in ipairs(labels) do gone[l] = true end
  for _, a in ipairs(list) do
    if not gone[a.label] then keep[#keep + 1] = a end
  end
  return keep
end

-- Lay the ranks in plan.keys over a build's data. sheet_used: the character sheet's stats are in
-- use, so stats the sheet already shows are not moved again.
-- Returns { changed = n, missing = { kind = true } }.
function Talents.Apply(data, build, plan, sheet_used)
  local tbl = build and Talents.Table(build.id)
  if not tbl or not plan then return nil end
  local E = NS.Engine
  local P = data.player
  local report = { changed = 0, missing = {} }
  local diff = {}
  local kind = build.kind or "caster"
  local gone_keys = {}
  for _, key in ipairs(plan.keys) do
    local rec = tbl.ranks[key]
    if rec then
      report.changed = report.changed + 1
      local base = #P.spells
      for _, sp in ipairs(rec.spells_add or {}) do
        sp = copy(sp)
        relocate(sp, base)
        P.spells[#P.spells + 1] = sp
      end
      for _, i in ipairs(rec.spells_gone or {}) do
        local sp = P.spells[i + 1]
        if sp then
          gone_keys[E.key(sp.action_id) or "?"] = true
          sp.action_id = { other_id = "RemovedTalent" .. i }
          sp.flags = {}
        end
      end
      for i, c in pairs(rec.spell or {}) do change(P.spells[i], c, base) end
      for _, i in ipairs(rec.effects_gone or {}) do
        if data.effects[i] then data.effects[i] = { kind = "removed" } end
      end
      for i, c in pairs(rec.effect or {}) do
        local e = data.effects[i]
        if e and e.kind ~= "removed" then change(e, c, base) end
      end
      for _, e in ipairs(rec.effects_add or {}) do
        e = copy(e)
        relocate(e, base)
        if E.effects[e.kind] then
          data.effects[#data.effects + 1] = e
        else
          report.missing[e.kind] = true
        end
      end
      -- auras
      for unit, name in pairs({ player = "auras", target = "target_auras" }) do
        local U = data[unit]
        if U then
          U.auras = drop_labels(U.auras, rec[name .. "_gone"])
          local at = by_label(U.auras)
          for _, a in ipairs(rec[name .. "_add"] or {}) do
            if not at[a.label] then
              a = copy(a)
              relocate(a, base)
              U.auras[#U.auras + 1] = a
              at[a.label] = #U.auras
            end
          end
          for label, c in pairs(rec[name:sub(1, -2)] or {}) do
            if at[label] then change(U.auras[at[label]], c, base) end
          end
        end
      end
      for _, id in ipairs(rec.cooldowns_gone or {}) do gone_keys[E.key(id) or "?"] = true end
      for _, c in ipairs(rec.cooldowns_add or {}) do
        P.major_cooldowns = P.major_cooldowns or {}
        c = copy(c)
        relocate(c, base)
        P.major_cooldowns[#P.major_cooldowns + 1] = c
      end
      -- numbers
      if rec.stats then
        for k, d in pairs(rec.stats.add or {}) do
          if type(P.stats[k]) == "number" and not (sheet_used and SHEET_STATS[k]) then
            P.stats[k] = P.stats[k] + d
            diff[k] = (diff[k] or 0) + d
          end
        end
      end
      change(P, rec.player, base, sheet_used and kind ~= "physical" and function(path)
        return path:find("^mana%.max") ~= nil or path:find("^mana%.spirit_regen") ~= nil
      end or nil)
      change(data.melee, rec.melee, base)
      change(data.target, rec.target, base)
      if data.pets then
        if rec.pets_gone then data.pets = drop_labels(data.pets, rec.pets_gone) end
        for _, pet in ipairs(rec.pets_add or {}) do data.pets[#data.pets + 1] = copy(pet) end
        local at = by_label(data.pets)
        for label, c in pairs(rec.pet or {}) do
          if at[label] then change(data.pets[at[label]], c, 0) end
        end
      end
    end
  end
  if next(gone_keys) then
    local kept = {}
    for _, c in ipairs(P.major_cooldowns or {}) do
      if not gone_keys[E.key(c.action_id) or ""] then kept[#kept + 1] = c end
    end
    P.major_cooldowns = kept
  end
  NS.Stats.Shift(data, diff)
  return report
end

-- A plan straight from a talent string like "30303213002-050530045122100231-" (for the tests).
function Talents.FromString(build_id, text)
  local tbl = Talents.Table(build_id)
  if not tbl then return nil end
  local mine, t = {}, 0
  for part in (text .. "-"):gmatch("([^-]*)-") do
    t = t + 1
    local list = {}
    for k = 1, #(tbl.trees[t] or {}) do
      list[k] = { name = "?", rank = tonumber(part:sub(k, k)) or 0, tier = k, column = 1 }
    end
    mine[t] = list
  end
  for i = t + 1, #tbl.trees do
    local list = {}
    for k = 1, #tbl.trees[i] do list[k] = { name = "?", rank = 0, tier = k, column = 1 } end
    mine[i] = list
  end
  return Talents.Plan(build_id, mine)
end

function Talents.Describe(report, plan)
  if not plan then return nil end
  if plan.same then return "your talents are the build's standard ones" end
  local text = (report and report.changed or #plan.keys) .. " of your talents differ from the standard build and were counted"
  local missing = {}
  for kind in pairs(report and report.missing or {}) do missing[#missing + 1] = (kind:gsub("_", " ")) end
  table.sort(missing)
  if #missing > 0 then text = text .. "; not simulated yet: " .. table.concat(missing, ", ") end
  return text
end
