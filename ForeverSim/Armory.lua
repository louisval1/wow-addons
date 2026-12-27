-- SpecSim: the gear window. What you wear, slot by slot, and for each slot a list of the items
-- your class can wear there. Pick one and it is simulated in place of what you wear.
local _, NS = ...
NS = NS or _G.SpecSimNS

local Armory = {}
NS.Armory = Armory

local SLOTS = {
  { 1, "Head", { head = true } }, { 2, "Neck", { neck = true } }, { 3, "Shoulders", { shoulder = true } },
  { 15, "Back", { back = true } }, { 5, "Chest", { chest = true } }, { 9, "Wrists", { wrist = true } },
  { 10, "Hands", { hands = true } }, { 6, "Waist", { waist = true } }, { 7, "Legs", { legs = true } },
  { 8, "Feet", { feet = true } }, { 11, "Ring 1", { finger = true } }, { 12, "Ring 2", { finger = true } },
  { 13, "Trinket 1", { trinket = true } }, { 14, "Trinket 2", { trinket = true } },
  { 16, "Main hand", { one = true, main = true, two = true } }, { 17, "Off hand", { off = true } },
  { 18, "Ranged", { ranged = true } },
}
Armory.Slots = SLOTS
local DUAL_WIELD = { WARRIOR = true, ROGUE = true, HUNTER = true, SHAMAN = true }
-- the stats of an item that the simulation can change
local KEYS = {
  "Strength", "Agility", "Intellect", "Spirit", "SpellDamage", "HealingPower", "MP5", "AttackPower",
  "SpellCritPercent", "SpellHitPercent", "PhysicalCritPercent", "PhysicalHitPercent", "Armor", "Defense",
  "DodgePercent", "ParryPercent", "BlockPercent", "BlockValue", "ArcaneDamage", "FireDamage", "FrostDamage",
  "HolyDamage", "NatureDamage", "ShadowDamage",
}

-- Items ----------------------------------------------------------------------------------
local lists, by_id = {}, {}
function Armory.Items(class)
  if lists[class] == nil then
    if NS.Worn and NS.Worn.Load then NS.Worn.Load(class) end
    local make = NS.Items and NS.Items[class]
    lists[class] = make and make() or false
    by_id[class] = {}
    for _, item in ipairs(lists[class] or {}) do by_id[class][item[1]] = item end
  end
  return lists[class] or nil
end

function Armory.Item(class, id)
  Armory.Items(class)
  return by_id[class] and by_id[class][id] or nil
end

-- Whether a build fights with a weapon in each hand. A two-hander cannot stand in for that
-- (the run would be refused), so such builds are not offered two-handers.
local two_hands = {}
local function fights_with_two(build_id)
  if two_hands[build_id] == nil then
    local make = NS.Data and NS.Data[build_id]
    local ok, data = pcall(function() return make and make() end)
    local m = ok and data and data.melee
    local off = m and m.off_hand
    two_hands[build_id] = (m and m.dual_wielding and type(off) == "table" and next(off) ~= nil) and true or false
  end
  return two_hands[build_id]
end

local function fits(item, slot, class, build_id)
  local kind = item[3]
  for _, s in ipairs(SLOTS) do
    if s[1] == slot then
      if kind == "two" and build_id and fights_with_two(build_id) then
        local build = NS.FindBuild(build_id)
        if not (build and build.ranged) then return false end
      end
      if s[3][kind] then return true end
      return slot == 17 and kind == "one" and DUAL_WIELD[class] == true
    end
  end
  return false
end

-- An item's stats as this build takes them.
local function stats_of(item, build)
  local out, s = {}, item[5] or {}
  for _, k in ipairs(KEYS) do
    if s[k] then out[k] = s[k] end
  end
  -- "ranged attack power" on a bow counts for shot builds only
  if build.ranged and s.RangedAttackPower then out.AttackPower = s.RangedAttackPower end
  -- a Druid's "attack power in forms" counts for the builds that fight in a form
  if s.FeralAttackPower and build.class == "DRUID" and build.kind ~= "caster" then
    out.AttackPower = (out.AttackPower or 0) + s.FeralAttackPower
  end
  return out
end

local function worn_in(slot)
  local link = type(GetInventoryItemLink) == "function" and GetInventoryItemLink("player", slot) or nil
  local id, enchant
  if type(link) == "string" then
    id, enchant = link:match("item:(%d+):(%d*)")
    id, enchant = tonumber(id), tonumber(enchant)
  end
  return id, enchant, link
end

-- The stats of what is worn in a slot now.
local function old_stats(slot, build, sheet)
  local id, _, link = worn_in(slot)
  local known = id and Armory.Item(build.class, id)
  if known then return stats_of(known, build) end
  if link and NS.Compare and NS.Compare.Points then return NS.Compare.Points(link, build, sheet) end
  return {}
end

-- What changes on the character when `item` goes in `slot`. `memo` (optional) keeps what the
-- worn pieces give between calls for the same slot.
function Armory.Delta(item, slot, build, sheet, memo)
  memo = memo or {}
  memo.old = memo.old or old_stats(slot, build, sheet)
  local delta = {}
  for k, v in pairs(stats_of(item, build)) do delta[k] = v end
  for k, v in pairs(memo.old) do delta[k] = (delta[k] or 0) - v end
  -- a two-hander pushes the off hand out
  if slot == 16 and item[3] == "two" then
    memo.off = memo.off or old_stats(17, build, sheet)
    for k, v in pairs(memo.off) do delta[k] = (delta[k] or 0) - v end
  end
  for k, v in pairs(delta) do if v == 0 then delta[k] = nil end end
  return delta
end

-- A quick guess from the stat values of the last run (no special effects, no weapon damage).
function Armory.Estimate(delta, weights)
  if not weights then return nil end
  local total = 0
  for k, v in pairs(delta) do
    if weights[k] then total = total + weights[k] * v end
  end
  return total
end

local function weights_of(build)
  local db = NS.db
  local result = db and db.results and db.results[build.id]
  if not result or not result.mine or not result.weights or #result.weights == 0 then return nil end
  local w = {}
  for _, x in ipairs(result.weights) do w[x.key] = x.value end
  return w
end

-- The reference list also holds items this game does not have: the game is asked, where it can say.
local function in_game(id)
  local fn = C_Item and C_Item.DoesItemExistByID
  if type(fn) ~= "function" then return true end
  local ok, there = pcall(fn, id)
  return not ok or there ~= false
end

-- The highest item level listed. Unset, it is 72: what the game hands out for now. The box in
-- the gear panel changes it; emptied, every item shows (gear_cap = false).
Armory.DEFAULT_CAP = 72
function Armory.Cap()
  local set = NS.db and NS.db.gear_cap
  if set == false then return nil end
  return tonumber(set) or Armory.DEFAULT_CAP
end

-- The items for a slot, best guess first. filter: part of a name, or nil.
function Armory.Candidates(slot, build, filter)
  local items = Armory.Items(build.class)
  if not items then return nil end
  local weights = weights_of(build)
  local worn = worn_in(slot)
  local out, memo = {}, {}
  local mine = weights and weights.WeaponDPS and Armory.worn_weapon_dps(slot) or 0
  filter = filter and filter ~= "" and filter:lower() or nil
  -- the list holds items of later phases too: the player says how high the game goes for now
  local cap = Armory.Cap()
  for _, item in ipairs(items) do
    if item[1] ~= worn and fits(item, slot, build.class, build.id) and (not filter or item[2]:lower():find(filter, 1, true))
      and in_game(item[1]) and (not cap or item[4] <= cap) then
      local row = { item = item }
      if weights then
        row.estimate = Armory.Estimate(Armory.Delta(item, slot, build, nil, memo), weights)
        -- the weapon's own damage, where the build hits with this slot
        local w = item[6]
        if w and weights.WeaponDPS and slot == (build.ranged and 18 or 16) and w.speed > 0 then
          row.estimate = row.estimate + weights.WeaponDPS * ((w.min + w.max) / 2 / w.speed - mine)
        end
      end
      row.effect = NS.Worn and NS.Worn.Has and NS.Worn.Has(build.id, item[1]) or false
      out[#out + 1] = row
    end
  end
  table.sort(out, function(a, b)
    if weights and a.estimate ~= b.estimate then return a.estimate > b.estimate end
    if a.item[4] ~= b.item[4] then return a.item[4] > b.item[4] end
    return a.item[2] < b.item[2]
  end)
  return out, weights ~= nil
end

function Armory.worn_weapon_dps(slot)
  local w = NS.Stats.ReadWeapons()
  local x = slot == 18 and w.ranged or (slot == 17 and w.off or w.main)
  if not x or not x.speed or x.speed <= 0 then return 0 end
  return (x.min + x.max) / 2 / x.speed
end

-- The run's description of `item` in `slot`: the same form Compare.lua makes from an item link.
local function variant(item, slot, build, opts)
  local id, enchant = worn_in(slot)
  local list = {}
  for _, w in ipairs(opts.worn or {}) do
    local gone = w.slot == slot or (slot == 16 and item[3] == "two" and w.slot == 17)
    if not gone then list[#list + 1] = w end
  end
  -- the enchant of the piece it replaces is kept, as you would put it on again
  list[#list + 1] = { id = item[1], enchant = enchant, role = NS.Worn.Role(slot), slot = slot }
  local delta = Armory.Delta(item, slot, build, opts.sheet)
  -- a set's plain stats come and go with the number of its pieces worn
  if NS.Stats.SetPlain and NS.SetStats then
    local before, after = {}, {}
    for _, w in ipairs(opts.worn or {}) do before[w.id] = true end
    for _, w in ipairs(list) do after[w.id] = true end
    local had, has = NS.Stats.SetPlain(build, before), NS.Stats.SetPlain(build, after)
    local changed
    for k, x in pairs(has) do if x ~= (had[k] or 0) then changed = true end end
    for k, x in pairs(had) do if x ~= (has[k] or 0) then changed = true end end
    if changed then
      local d = {}
      for k, x in pairs(delta) do d[k] = x end
      for k, x in pairs(has) do d[k] = (d[k] or 0) + x end
      for k, x in pairs(had) do d[k] = (d[k] or 0) - x end
      delta = d
    end
  end
  local v = {
    key = item[1], label = item[2], worn = list, delta = delta,
    against = id or 0, slot = slot, item = item,
  }
  if slot >= 16 and build.kind ~= "caster" and not build.no_weapon and item[6] then
    local s = {}
    for k, x in pairs(opts.sheet) do s[k] = x end
    local have = opts.sheet.weapons or {}
    s.weapons = { main = have.main, off = have.off, ranged = have.ranged }
    if slot == 16 then
      s.weapons.main = item[6]
      if item[3] == "two" then s.weapons.off = nil end
    elseif slot == 17 then
      s.weapons.off = item[6]
    else
      s.weapons.ranged = item[6]
    end
    local plan, why = NS.Stats.WeaponsFit(s.weapons, build)
    if not plan and why then return nil, why end
    v.sheet = s
  end
  return v
end

Armory.results = {}   -- [build id][slot][item id] = { value =, err =, dtps = }

-- Simulate each of `items` in `slot` in place of what is worn. Returns true, or nil and why not.
function Armory.Simulate(items, slot)
  local db = NS.db
  local build = NS.FindBuild(db.build)
  if not build or build.class ~= NS.player_class then return nil, "Pick one of your own class's builds first." end
  if not db.my_stats then return nil, "Tick \"Use my character\" first: an item is compared with what you wear." end
  if NS.Runner.Job() then return nil, "A run is going. Try again when it is done." end
  local opts = NS.RunOptions(build)
  local variants, why = {}, nil
  for _, item in ipairs(items) do
    local v, reason = variant(item, slot, build, opts)
    if v then variants[#variants + 1] = v else why = reason end
  end
  if #variants == 0 then return nil, why and ("That cannot be simulated: " .. why .. ".") or "Nothing to simulate." end
  opts.weights, opts.measure_gear, opts.variants = false, false, variants
  opts.on_update = function() NS.Refresh() if Armory.Refresh then Armory.Refresh() end end
  opts.on_done = function(job)
    if job.error then
      NS.Print("the gear simulation stopped on an error: " .. job.error)
    else
      Armory.results[job.build] = Armory.results[job.build] or {}
      local store = Armory.results[job.build]
      store[slot] = store[slot] or {}
      local result = db.results[job.build]
      local best
      for _, c in ipairs(job.compared or {}) do
        store[slot][c.key] = { value = c.value, err = c.err, dtps = c.other and c.other.dtps }
        NS.History.Add(job.build, { label = c.variant.label or "Item", value = job.dps + c.value, err = c.err, kind = "gear",
          detail = string.format("%+.1f against what you wear, in your %s.", c.value, Armory.SlotName(slot):lower()) })
        if result then
          result.compared = result.compared or {}
          result.compared[c.key] = { value = c.value, err = c.err, slot = slot, against = c.variant.against }
        end
        if not best or c.value > best.value then best = c end
      end
      if best then
        NS.Print(string.format("%s in your %s: %+.1f %s (give or take %.1f) against what you wear.%s",
          best.variant.label, Armory.SlotName(slot):lower(), best.value, NS.Unit(build), best.err * 2,
          #job.compared > 1 and (" It is the best of the " .. #job.compared .. " simulated.") or ""))
      end
    end
    NS.Refresh("Gear simulated.")
    if Armory.Refresh then Armory.Refresh() end
  end
  local job, problem = NS.Runner.Start(opts)
  if not job then return nil, problem end
  NS.Refresh()
  return true
end

-- Raid upgrades --------------------------------------------------------------------------
Armory.Raids = {
  { key = "hyjal", name = "Hyjal Summit" }, { key = "barrow", name = "The Barrow Deeps" },
  { key = "onyxia", name = "Onyxia's Lair" },
}
Armory.raid_results = {}   -- [build id][raid key] = { rows = { { item, slot, value, err, who } ... }, tried = n }
local RAID_TRY = 14        -- how many of a raid's drops are fought with, the likeliest first

-- What the raid drops that this build can wear, likeliest upgrade first: each item once, in
-- the slot where it gains most.  nil and why when there is nothing to go by.
function Armory.RaidCandidates(raid, build)
  local items = Armory.Items(build.class)
  if not items then return nil, "The item lists for your class are not installed." end
  local weights = weights_of(build)
  if not weights then return nil, "Press Run once first: its stat values say which drops to try." end
  local cap, memo, best = Armory.Cap(), {}, {}
  for _, s in ipairs(SLOTS) do
    local slot = s[1]
    local worn = worn_in(slot)
    local mine = weights.WeaponDPS and Armory.worn_weapon_dps(slot) or 0
    for _, item in ipairs(items) do
      local from = item[7]
      if from and from[1] == raid and item[1] ~= worn and fits(item, slot, build.class, build.id)
        and in_game(item[1]) and (not cap or item[4] <= cap) then
        local estimate = Armory.Estimate(Armory.Delta(item, slot, build, nil, memo), weights)
        local w = item[6]
        if w and weights.WeaponDPS and slot == (build.ranged and 18 or 16) and w.speed > 0 then
          estimate = estimate + weights.WeaponDPS * ((w.min + w.max) / 2 / w.speed - mine)
        end
        local effect = NS.Worn and NS.Worn.Has and NS.Worn.Has(build.id, item[1]) or false
        local have = best[item[1]]
        if not have or estimate > have.estimate then
          best[item[1]] = { item = item, slot = slot, estimate = estimate, effect = effect }
        end
      end
    end
  end
  local out = {}
  for _, row in pairs(best) do out[#out + 1] = row end
  -- an effect is worth something the stat values cannot see: such items go first among equals
  table.sort(out, function(a, b)
    local x, y = a.estimate + (a.effect and 5 or 0), b.estimate + (b.effect and 5 or 0)
    if x ~= y then return x > y end
    return a.item[1] < b.item[1]
  end)
  return out
end

-- Fight with the likeliest drops of a raid, one at a time, and keep the five that gain most.
function Armory.SimulateRaid(raid)
  local db = NS.db
  local build = NS.FindBuild(db.build)
  if not build or build.class ~= NS.player_class then return nil, "Pick one of your own class's builds first." end
  if NS.Runner.Job() then return nil, "A run is going. Try again when it is done." end
  local list, why = Armory.RaidCandidates(raid, build)
  if not list then return nil, why end
  if #list == 0 then return nil, "Nothing this raid drops fits your build." end
  local opts = NS.RunOptions(build)
  local variants = {}
  for i = 1, math.min(RAID_TRY, #list) do
    local v = variant(list[i].item, list[i].slot, build, opts)
    if v then variants[#variants + 1] = v end
  end
  if #variants == 0 then return nil, "None of this raid's drops can be simulated on your build." end
  opts.weights, opts.measure_gear, opts.variants = false, false, variants
  opts.on_update = function() NS.Refresh() if NS.Raids then NS.Raids.Refresh() end end
  opts.on_done = function(job)
    if job.error then
      NS.Print("the raid simulation stopped on an error: " .. job.error)
    else
      local rows = {}
      for _, c in ipairs(job.compared or {}) do
        rows[#rows + 1] = { item = c.variant.item, slot = c.variant.slot, value = c.value, err = c.err,
          who = c.variant.item[7] and c.variant.item[7][2] or "" }
      end
      table.sort(rows, function(a, b) return a.value > b.value end)
      local top = {}
      for i = 1, math.min(5, #rows) do top[i] = rows[i] end
      Armory.raid_results[job.build] = Armory.raid_results[job.build] or {}
      Armory.raid_results[job.build][raid] = { rows = top, tried = #rows, of = #list, base = job.dps }
    end
    NS.Refresh("Raid drops simulated.")
    if NS.Raids then NS.Raids.Refresh() end
  end
  local job, problem = NS.Runner.Start(opts)
  if not job then return nil, problem end
  NS.Refresh()
  return true
end
Armory.IconOf, Armory.QualityColor, Armory.ShowTip = nil, nil, nil   -- set below

-- The run's description of several picks at once: picks[slot] = item.
local function set_variant(picks, build, opts)
  local slots = {}
  for slot in pairs(picks) do slots[#slots + 1] = slot end
  table.sort(slots)
  if #slots == 0 then return nil, "pick at least one item first" end
  local replaced = {}
  for _, slot in ipairs(slots) do
    replaced[slot] = true
    if slot == 16 and picks[slot][3] == "two" then replaced[17] = true end
  end
  local list = {}
  for _, w in ipairs(opts.worn or {}) do
    if not replaced[w.slot] then list[#list + 1] = w end
  end
  local delta, names = {}, {}
  local s = {}
  for k, x in pairs(opts.sheet) do s[k] = x end
  local have = opts.sheet.weapons or {}
  s.weapons = { main = have.main, off = have.off, ranged = have.ranged }
  local weapons_changed = false
  for _, slot in ipairs(slots) do
    local item = picks[slot]
    local _, enchant = worn_in(slot)
    list[#list + 1] = { id = item[1], enchant = enchant, role = NS.Worn.Role(slot), slot = slot }
    for k, v in pairs(Armory.Delta(item, slot, build, opts.sheet)) do delta[k] = (delta[k] or 0) + v end
    names[#names + 1] = item[2]
    if slot >= 16 and build.kind ~= "caster" and not build.no_weapon and item[6] then
      weapons_changed = true
      if slot == 16 then
        s.weapons.main = item[6]
        if item[3] == "two" then s.weapons.off = nil end
      elseif slot == 17 then
        s.weapons.off = item[6]
      else
        s.weapons.ranged = item[6]
      end
    end
  end
  local v = { key = "set", label = #names == 1 and names[1] or (#names .. " picked items"), worn = list, delta = delta, slots = slots }
  if weapons_changed then
    local plan, why = NS.Stats.WeaponsFit(s.weapons, build)
    if not plan and why then return nil, why end
    v.sheet = s
  end
  return v
end

Armory.set_result = nil   -- { build =, value =, err =, dtps =, count = } of the last simulated picks

-- Simulate every pick together, in place of what is worn in those slots.
function Armory.SimulateSet(picks)
  local db = NS.db
  local build = NS.FindBuild(db.build)
  if not build or build.class ~= NS.player_class then return nil, "Pick one of your own class's builds first." end
  if not db.my_stats then return nil, "Tick \"Use my character\" first: the picks are compared with what you wear." end
  if NS.Runner.Job() then return nil, "A run is going. Try again when it is done." end
  local opts = NS.RunOptions(build)
  local v, why = set_variant(picks, build, opts)
  if not v then return nil, "That cannot be simulated: " .. tostring(why) .. "." end
  opts.weights, opts.measure_gear, opts.variants = false, false, { v }
  opts.on_update = function() NS.Refresh() if Armory.Refresh then Armory.Refresh() end end
  opts.on_done = function(job)
    if job.error then
      NS.Print("the gear simulation stopped on an error: " .. job.error)
    else
      local c = job.compared and job.compared[1]
      if c then
        Armory.set_result = { build = job.build, value = c.value, err = c.err, dtps = c.other and c.other.dtps, count = #v.slots,
          base = job.dps }
        -- one pick alone is also that item's own result
        if #v.slots == 1 then
          local slot, item = v.slots[1], picks[v.slots[1]]
          Armory.results[job.build] = Armory.results[job.build] or {}
          Armory.results[job.build][slot] = Armory.results[job.build][slot] or {}
          Armory.results[job.build][slot][item[1]] = { value = c.value, err = c.err, dtps = c.other and c.other.dtps }
        end
        local names = {}
        for _, slot in ipairs(v.slots) do names[#names + 1] = picks[slot][2] end
        NS.History.Add(job.build, { label = table.concat(names, " + "), value = job.dps + c.value, err = c.err, kind = "gear",
          detail = string.format("%+.1f against what you wear in the same fights.", c.value) })
        NS.Print(string.format("%s: %+.1f %s (give or take %.1f) against what you wear.", v.label, c.value, NS.Unit(build), c.err * 2))
      end
    end
    NS.Refresh("Gear simulated.")
    if Armory.Refresh then Armory.Refresh() end
  end
  local job, problem = NS.Runner.Start(opts)
  if not job then return nil, problem end
  NS.Refresh()
  return true
end

function Armory.SlotName(slot)
  for _, s in ipairs(SLOTS) do if s[1] == slot then return s[2] end end
  return "slot"
end

-- The gear panel ------------------------------------------------------------------------
-- It lives in the panel that slides out of the main window (UI.lua): what you wear on the left,
-- the items for the chosen slot on the right.
local ui
local ROWS, ROW_H, BEST = 14, 22, 8
local state = { slot = 16, offset = 0, filter = "", list = {}, sorted = false, note = "", picks = {} }
Armory.state = state

local function pick_count()
  local n = 0
  for _ in pairs(state.picks) do n = n + 1 end
  return n
end

-- Click on a list item: it becomes the pick for the slot shown; a second click takes it back.
function Armory.Pick(item)
  local slot = state.slot
  if state.picks[slot] and state.picks[slot][1] == item[1] then
    state.picks[slot] = nil
  else
    state.picks[slot] = item
    -- a two-hander and an off hand cannot be picked together
    if slot == 16 and item[3] == "two" then state.picks[17] = nil end
    if slot == 17 and state.picks[16] and state.picks[16][3] == "two" then state.picks[16] = nil end
  end
  Armory.set_result, state.note = nil, ""
end

local function icon_of(id)
  local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  if type(fn) == "function" then
    local ok, tex = pcall(fn, id)
    if ok and tex and tex ~= 134400 then return tex end
  end
  return "Interface\\Icons\\INV_Misc_Gear_01"
end

local function quality_color(id)
  do
    local _, _, quality = NS.ItemInfo(id)
    if type(quality) == "number" then
      local r, g, b = NS.ItemQualityColor(quality)
      if r then return r, g, b end
    end
  end
  return 0.929, 0.945, 0.961
end

local function show_tip(owner, id)
  if not id then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. id)
  if ok then GameTooltip:Show() end
end

Armory.IconOf, Armory.QualityColor, Armory.ShowTip = icon_of, quality_color, show_tip

local function rebuild_list()
  local build = NS.FindBuild(NS.db.build)
  state.list, state.sorted = {}, false
  if build and build.class == NS.player_class then
    local list, sorted = Armory.Candidates(state.slot, build, state.filter)
    state.list, state.sorted = list or {}, sorted
    state.missing = list == nil
  end
  if state.offset > math.max(0, #state.list - ROWS) then state.offset = math.max(0, #state.list - ROWS) end
end

function Armory.Refresh()
  if not ui or not ui:IsVisible() then return end
  local W = NS.W
  local C = W.COLORS
  local db = NS.db
  local build = NS.FindBuild(db.build)
  -- another build, or a new result with new stat values: the list is made again
  local seen = tostring(db.build) .. tostring(db.results and db.results[db.build])
  if seen ~= state.seen then
    state.seen = seen
    rebuild_list()
  end
  local own = build and build.class == NS.player_class
  -- what you wear, with your picks in their place
  for i, s in ipairs(SLOTS) do
    local row = ui.slots[i]
    local id, _, link = worn_in(s[1])
    local pick = state.picks[s[1]]
    local pushed_out = s[1] == 17 and state.picks[16] and state.picks[16][3] == "two"
    row.id = pick and pick[1] or id
    if pick then
      row.icon:SetTexture(icon_of(pick[1]))
      row.name:SetText(pick[2])
      row.name:SetTextColor(unpack(W.GOOD))
    else
      row.icon:SetTexture(id and icon_of(id) or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
      local name = link and link:match("%[(.-)%]") or (id and ("Item " .. id)) or "Empty"
      row.name:SetText(pushed_out and "Two-hander picked" or name)
      if id and not pushed_out then row.name:SetTextColor(quality_color(id)) else row.name:SetTextColor(unpack(C.sub)) end
    end
    row.dot:SetShown(pick ~= nil)
    local chosen = s[1] == state.slot
    row.shape:SetColor(C.hover, chosen and 1 or 0)
    row.mark:SetShown(chosen)
    row.label:SetTextColor(unpack(chosen and C.text or C.sub))
  end
  -- the list for the chosen slot
  ui.head:SetText(Armory.SlotName(state.slot))
  local store = build and Armory.results[build.id] and Armory.results[build.id][state.slot] or {}
  local unit = NS.Unit(build)
  for i = 1, ROWS do
    local row = ui.rows[i]
    local x = state.list[state.offset + i]
    if x then
      local item = x.item
      row.item = item
      row.icon:SetTexture(icon_of(item[1]))
      local picked = state.picks[state.slot] and state.picks[state.slot][1] == item[1]
      row.name:SetText(item[2] .. (x.effect and " *" or ""))
      row.name:SetTextColor(quality_color(item[1]))
      row.shape:SetColor(picked and C.accent or C.hover, picked and 0.22 or (row.hovered and 1 or 0))
      row.picked = picked
      row.ilvl:SetText(item[4])
      local r = store[item[1]]
      if r then
        local c = r.value > r.err * 2 and W.GOOD or (r.value < -r.err * 2 and W.BAD or C.text)
        row.value:SetTextColor(c[1], c[2], c[3])
        row.value:SetText(string.format("%+.1f %s", r.value, unit))
      elseif x.estimate then
        row.value:SetTextColor(unpack(C.sub))
        row.value:SetText(string.format("about %+.0f", x.estimate))
      else
        row.value:SetText("")
      end
      row:Show()
    else
      row.item = nil
      row:Hide()
    end
  end
  ui.scroll:Set(state.offset, ROWS, #state.list)
  local job = NS.Runner.Job()
  local n = pick_count()
  ui.count:SetText(#state.list == 0 and "No items" or string.format("%d to %d of %d", state.offset + 1,
    math.min(state.offset + ROWS, #state.list), #state.list))
  ui.best:SetLabel("Try the " .. math.min(BEST, math.max(1, #state.list)) .. " best")
  ui.best:Enable2(#state.list > 0 and not job)
  ui.run:SetLabel(n > 0 and ("Simulate my " .. n .. (n == 1 and " pick" or " picks")) or "Simulate my picks")
  ui.run:Enable2(n > 0 and not job)
  ui.reset:Enable2(n > 0)
  -- one line under the list: a problem, the progress, the result, or what to do next
  local r = Armory.set_result
  local line, color
  if not own then
    line, color = "This is not your class's build.", C.warn
  elseif state.missing then
    line, color = "The item list of your class is not installed (the ForeverSimGear folder of your class).", C.warn
  elseif job then
    line, color = string.format("Simulating: %d of %d fights", job.done or 0, job.total or 0), C.sub
  elseif state.note ~= "" then
    line, color = state.note, C.warn
  elseif n > 0 and r and build and r.build == build.id then
    color = r.value > r.err * 2 and W.GOOD or (r.value < -r.err * 2 and W.BAD or C.text)
    line = string.format("With your %s: %+.1f %s (give or take %.1f)%s", r.count == 1 and "pick" or (r.count .. " picks"),
      r.value, unit, r.err * 2, r.dtps and string.format(", damage taken %+.1f", r.dtps) or "")
  elseif n > 0 then
    line, color = n .. (n == 1 and " item picked." or " items picked.") .. " Simulate them together when you are ready.", C.text
  elseif not state.sorted then
    line, color = "Sorted by item level. After a run, the list is sorted by what each item should add.", C.sub
  else
    line, color = "Click an item to pick it. Items with * have an effect that only a simulation counts.", C.sub
  end
  ui.result:SetText(line)
  ui.result:SetTextColor(unpack(color))
end

local function simulate(items)
  state.note = ""
  local ok, why = Armory.Simulate(items, state.slot)
  if not ok then state.note = why or "" end
  Armory.Refresh()
end

local function simulate_picks()
  state.note = ""
  local ok, why = Armory.SimulateSet(state.picks)
  if not ok then state.note = why or "" end
  Armory.Refresh()
end

-- Builds the panel inside `parent` (the inside of the slide-out panel), `width` by `height`.
function Armory.Build(parent, width, height)
  local W = NS.W
  local C = W.COLORS
  ui = CreateFrame("Frame", nil, parent)
  ui:SetAllPoints()
  local sub = W.Text(ui, 11, C.sub)
  sub:SetPoint("TOPLEFT", 0, -28)
  sub:SetText("What you wear. Pick a slot, then an item to try in it.")

  -- left: the slots
  local SLOT_W, top = 220, 54
  local slot_h = math.floor((height - top) / #SLOTS)
  ui.slots = {}
  for i, s in ipairs(SLOTS) do
    local row = CreateFrame("Button", nil, ui)
    row:SetSize(SLOT_W, slot_h - 2)
    row:SetPoint("TOPLEFT", 0, -top - (i - 1) * slot_h)
    row.shape = W.Shape(row, "Round", C.hover, 0, 6)
    row.mark = row:CreateTexture(nil, "ARTWORK")
    row.mark:SetColorTexture(unpack(C.accent))
    row.mark:SetSize(2, slot_h - 12)
    row.mark:SetPoint("LEFT", 0, 0)
    row.label = W.Text(row, 10, C.sub)
    row.label:SetPoint("LEFT", 8, 0)
    row.label:SetWidth(62)
    row.label:SetText(s[2])
    row.icon = W.GameIcon(row, 18)
    row.icon:SetPoint("LEFT", 70, 0)
    row.name = W.Text(row, 11)
    row.name:SetPoint("LEFT", 94, 0)
    row.name:SetWidth(SLOT_W - 94 - 12)
    row.name:SetWordWrap(false)
    row.dot = W.Icon(row, "Dot", 6, W.GOOD)
    row.dot:SetPoint("RIGHT", -4, 0)
    row:SetScript("OnClick", function()
      state.slot, state.offset, state.note = s[1], 0, ""
      rebuild_list()
      Armory.Refresh()
    end)
    row:SetScript("OnEnter", function(self) show_tip(self, self.id) end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.slots[i] = row
  end

  -- right: the items for the chosen slot
  local X = SLOT_W + 14
  local LIST_W = width - X
  ui.head = W.Text(ui, 13, C.text, true)
  ui.head:SetPoint("TOPLEFT", X, -top - 2)
  ui.search = W.Field(ui, LIST_W - 80, 12)
  ui.search:SetPoint("TOPLEFT", X + 80, -top + 4)
  ui.search:SetScript("OnTextChanged", function(self)
    state.filter, state.offset = self:GetText() or "", 0
    rebuild_list()
    Armory.Refresh()
  end)
  ui.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  ui.search.hint = W.Text(ui.search, 11, C.sub)
  ui.search.hint:SetPoint("LEFT", 9, 0)
  ui.search.hint:SetText("Find by name")
  ui.search:HookScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == "") end)

  local list_top = top + 34
  local list = CreateFrame("Frame", nil, ui)
  list:SetPoint("TOPLEFT", X, -list_top)
  list:SetSize(LIST_W, ROWS * ROW_H)
  list:EnableMouseWheel(true)
  local function scroll_to(at)
    state.offset = math.max(0, math.min(math.max(0, #state.list - ROWS), at))
    Armory.Refresh()
  end
  list:SetScript("OnMouseWheel", function(_, direction) scroll_to(state.offset - direction * 3) end)
  ui.scroll = W.ScrollBar(list, ROWS * ROW_H, scroll_to)
  ui.scroll:SetPoint("TOPRIGHT", 0, 0)
  ui.rows = {}
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, list)
    row:SetSize(LIST_W - 12, ROW_H - 2)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row.shape = W.Shape(row, "Round", C.hover, 0, 5)
    row.icon = W.GameIcon(row, 16)
    row.icon:SetPoint("LEFT", 4, 0)
    row.name = W.Text(row, 11)
    row.name:SetPoint("LEFT", 26, 0)
    row.name:SetWidth(LIST_W - 12 - 26 - 24 - 74)
    row.name:SetWordWrap(false)
    row.ilvl = W.Text(row, 10, C.sub)
    row.ilvl:SetPoint("RIGHT", -76, 0)
    row.ilvl:SetJustifyH("RIGHT")
    row.value = W.Text(row, 11, C.sub, true)
    row.value:SetPoint("RIGHT", -6, 0)
    row.value:SetJustifyH("RIGHT")
    row:SetScript("OnClick", function(self)
      if self.item then
        Armory.Pick(self.item)
        Armory.Refresh()
      end
    end)
    row:SetScript("OnEnter", function(self)
      self.hovered = true
      if not self.picked then self.shape:SetColor(C.hover, 1) end
      if self.item then show_tip(self, self.item[1]) end
    end)
    row:SetScript("OnLeave", function(self)
      self.hovered = false
      if not self.picked then self.shape:SetColor(C.hover, 0) end
      GameTooltip:Hide()
    end)
    ui.rows[i] = row
  end
  local y = list_top + ROWS * ROW_H + 6
  ui.count = W.Text(ui, 10, C.sub)
  ui.count:SetPoint("TOPLEFT", X, -y)
  -- the highest item level to list, for items the game data has but the game does not hand out yet
  ui.cap = W.Field(ui, 44, 11)
  ui.cap:SetHeight(20)
  ui.cap:SetPoint("TOPRIGHT", 0, -y + 5)
  ui.cap:SetNumeric(true)
  ui.cap:SetMaxLetters(3)
  ui.cap:SetText(Armory.Cap() and tostring(Armory.Cap()) or "")
  ui.cap:SetScript("OnTextChanged", function(self)
    local n = tonumber(self:GetText())
    NS.db.gear_cap = n and n > 0 and n or false
    state.offset = 0
    rebuild_list()
    Armory.Refresh()
  end)
  ui.cap:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  W.Tip(ui.cap, "Highest item level",
    "The list comes from the game's own data, which also holds items of raids that are not open yet. Type the highest item level you can get now, for example 78, and higher items are left out. Empty lists everything.")
  local legend = W.Text(ui, 10, C.sub)
  legend:SetPoint("RIGHT", ui.cap, "LEFT", -6, 0)
  legend:SetText("Item level up to")
  ui.result = W.Text(ui, 11, C.sub)
  ui.result:SetPoint("TOPLEFT", X, -y - 18)
  ui.result:SetWidth(LIST_W)

  ui.run = W.Button(ui, "Simulate my picks", LIST_W, "main", simulate_picks)
  ui.run:SetHeight(32)
  ui.run:SetPoint("BOTTOMLEFT", X, 36)
  local half = (LIST_W - 6) / 2
  ui.reset = W.Button(ui, "Reset to worn", half, "plain", function()
    state.picks, Armory.set_result, state.note = {}, nil, ""
    Armory.Refresh()
  end)
  ui.reset:SetPoint("BOTTOMLEFT", X, 0)
  W.Tip(ui.reset, "Reset to worn", "Takes every pick back: each slot shows what you wear again.")
  ui.best = W.Button(ui, "Try the 8 best", half, "plain", function()
    local items = {}
    for i = 1, math.min(BEST, #state.list) do items[i] = state.list[i].item end
    simulate(items)
  end)
  ui.best:SetPoint("LEFT", ui.reset, "RIGHT", 6, 0)
  W.Tip(ui.best, "Try the best one by one",
    "Fights with each of the top items of this list on its own, and writes the real change beside each. Your picks stay as they are.")

  ui:SetScript("OnShow", function()
    rebuild_list()
    Armory.Refresh()
  end)
  ui:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  ui:SetScript("OnEvent", function()
    if ui:IsVisible() then
      rebuild_list()
      Armory.Refresh()
    end
  end)
  return ui
end

-- The simulated picks that are still picked, for the window's big number; nil when there are none.
function Armory.Shown(build)
  local r = Armory.set_result
  if r and build and r.build == build.id and pick_count() > 0 then return r end
  return nil
end

-- For /fsim ui: two of the panel's texts, one that showed in the first test and one that did not.
function Armory.Texts()
  if not ui then return {} end
  return { { "slot label", ui.slots[1].label }, { "slot name", ui.slots[1].name } }
end

-- Kept for the slash command and older callers: opens or closes the gear panel.
function Armory.Toggle()
  if NS.Window then NS.Window():Show() end
  if NS.OpenDrawer then NS.OpenDrawer("gear") end
end
