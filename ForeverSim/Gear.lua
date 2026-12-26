-- SpecSim: puts the special effects of the gear you wear into the fight.
-- Each build's standard character comes with its own gear's procs, enchants and set bonuses.
-- Here those are taken out and the ones of your gear are put in, from the tables in Gear/.
local _, NS = ...
NS = NS or _G.SpecSimNS

local Worn = {}
NS.Worn = Worn
-- The gear tables are large, so each class has its own small addon that loads only when asked
-- (ForeverSimGear_<CLASS>). Those addons find the shared tables through this global.
_G.SpecSimNS = NS
NS.Gear = NS.Gear or {}

local tried_loading = {}
local function load_class(class)
  if not class or tried_loading[class] then return end
  tried_loading[class] = true
  local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
  if type(load) == "function" then pcall(load, "ForeverSimGear_" .. class) end
end

Worn.Load = load_class

local LOCAL = -1000000000  -- a spell a bundle brings itself (see tools/gear.py)
local ROLE = { [16] = "main", [17] = "off", [18] = "ranged" }

function Worn.Role(slot) return ROLE[slot] or "other" end

-- What is in each slot: { { id =, enchant =, role = }, ... }
function Worn.Read()
  local worn = {}
  if type(GetInventoryItemLink) ~= "function" then return worn end
  for slot = 1, 18 do
    local ok, link = pcall(GetInventoryItemLink, "player", slot)
    if ok and type(link) == "string" then
      local id, enchant = link:match("item:(%d+):(%d*)")
      if id then
        worn[#worn + 1] = { id = tonumber(id), enchant = tonumber(enchant), role = ROLE[slot] or "other", slot = slot }
      end
    end
  end
  return worn
end

-- The standard gear of a build, in the same form (for tests and for "nothing changed").
function Worn.Standard(build_id)
  local g = Worn.Table(build_id)
  return g and g.standard or {}
end

local function is_multiplier(name)
  return type(name) == "string" and name:find("multiplier") ~= nil
end

-- Make (or undo) one recorded change to a spell, the weapon table or the player's modifiers.
local function patch(data, p, undo)
  local t
  if p.on == "spell" then t = data.player.spells[p.spell + 1]
  elseif p.on == "pseudo" then t = data.player.pseudo_stats
  elseif p.on == "melee" then t = data.melee end
  if not t then return end
  local path = p.path
  for i = 1, #path - 1 do
    local nxt = t[path[i]]
    if type(nxt) ~= "table" then return end
    t = nxt
  end
  local name = path[#path]
  local old, new = p.old, p.new
  if undo then old, new = new, old end
  local numeric = (type(old) == "number" or old == nil) and (type(new) == "number" or new == nil)
    and (old ~= nil or new ~= nil)
  if not numeric then
    t[name] = new
    return
  end
  local default = is_multiplier(name) and 1 or 0
  local cur = t[name]
  if cur == nil then cur = default end
  old, new = old or default, new or default
  if is_multiplier(name) and old ~= 0 then
    t[name] = cur * new / old
  else
    t[name] = cur + (new - old)
  end
end

Worn.Patch = patch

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

local function hand_of(spell)
  for _, m in ipairs(spell and spell.proc_mask or {}) do
    if m == "ProcMaskMeleeOHAuto" or m == "ProcMaskMeleeOHSpecial" then return "off" end
    if m == "ProcMaskRangedAuto" or m == "ProcMaskRangedSpecial" then return "ranged" end
  end
  return "main"
end

-- Chances worked out for a plain weapon's speed are moved to the speed of the weapon held.
local function follow_speed(data, e, bare)
  local m = data.melee or {}
  local now = {
    main = m.main_hand and m.main_hand.swing_speed or 0,
    off = m.off_hand and m.off_hand.swing_speed or 0,
    ranged = m.ranged and m.ranged.swing_speed or 0,
  }
  local function factor(hand)
    local b = bare and bare[hand] or 0
    if b > 0 and now[hand] > 0 then return now[hand] / b end
    return 1
  end
  for _, name in ipairs({ "chances", "cast_chances" }) do
    for _, c in ipairs(e[name] or {}) do
      if type(c) == "table" and type(c.chance) == "number" then
        c.chance = math.min(1, c.chance * factor(hand_of(data.player.spells[(c.spell or -1) + 1])))
      end
    end
  end
  for _, name in ipairs({ "proc_chance", "trigger_proc_chance" }) do
    if type(e[name]) == "number" then e[name] = math.min(1, e[name] * factor("main")) end
  end
end

local function labels_of(list)
  local have = {}
  for _, a in ipairs(list or {}) do have[a.label] = true end
  return have
end

-- Lay the worn gear's effects over a build's data. Returns what was done, for the window:
-- { pieces = n, missing = { kind = true }, sets = { name = count } }
local cache = {}
local function table_of(build_id)
  if cache[build_id] == nil then
    if not NS.Gear[build_id] then
      local build = NS.FindBuild and NS.FindBuild(build_id)
      load_class(build and build.class)
    end
    local make = NS.Gear[build_id]
    cache = {}  -- one build's table at a time: they are large
    cache[build_id] = make and make() or false
  end
  return cache[build_id] or nil
end
Worn.Table = table_of

local function copy(x)
  if type(x) ~= "table" then return x end
  local out = {}
  for k, v in pairs(x) do out[k] = copy(v) end
  return out
end

-- Does this build's table know a special effect for the item?
function Worn.Has(build_id, item_id)
  local g = table_of(build_id)
  return g ~= nil and ((g.items and g.items[item_id] ~= nil) or (g.off_items and g.off_items[item_id] ~= nil)) or false
end

-- The worn items that bring an effect of their own, for measuring one by one.
function Worn.Pieces(worn, build_id)
  local g, out, seen = table_of(build_id), {}, {}
  if not g then return out end
  for _, w in ipairs(worn or {}) do
    if not seen[w.id] and Worn.Has(build_id, w.id) then
      seen[w.id] = true
      out[#out + 1] = w.id
    end
  end
  return out
end

-- change: { without = item id } leaves that item's own effect out,
--         { with = item id } adds one more item's effect (to try an item you do not wear).
function Worn.Apply(data, worn, build, change)
  local g = build and table_of(build.id)
  if not g or not worn then return nil end
  if change and change.with then
    local more = {}
    for i, w in ipairs(worn) do more[i] = w end
    more[#more + 1] = { id = change.with, role = "other", tried = true }
    worn = more
  end
  local E = NS.Engine
  local report = { pieces = 0, missing = {}, sets = {}, items = {} }
  -- 1. the standard gear's own effects go out
  local strip = g.strip or {}
  for _, i in ipairs(strip.effects or {}) do
    if data.effects[i] then data.effects[i] = { kind = "removed" } end
  end
  for i = #(strip.patches or {}), 1, -1 do patch(data, strip.patches[i], true) end
  local gone = {}
  for _, id in ipairs(strip.cooldowns or {}) do gone[E.key(id) or "?"] = true end
  for _, i in ipairs(strip.spells or {}) do
    local sp = data.player.spells[i + 1]
    if sp then
      gone[E.key(sp.action_id) or "?"] = true
      -- nothing can find it any more: not the rotation, not the cooldown list
      sp.action_id = { other_id = "RemovedGear" .. i }
      sp.flags = {}
    end
  end
  local kept = {}
  for _, c in ipairs(data.player.major_cooldowns or {}) do
    if not gone[E.key(c.action_id) or ""] then kept[#kept + 1] = c end
  end
  data.player.major_cooldowns = kept
  -- 2. what is worn comes in
  local std_stat_auras = {}
  for _, e in ipairs(data.effects) do
    if e.kind == "stat_auras" then
      for _, label in ipairs(e.auras or {}) do std_stat_auras[label] = true end
    end
  end
  local have_aura, have_target_aura = labels_of(data.player.auras), labels_of(data.target and data.target.auras)
  local function add(b)
    if not b then return false end
    b = copy(b)
    local base = #data.player.spells
    for _, sp in ipairs(b.spells or {}) do
      relocate(sp, base)
      data.player.spells[#data.player.spells + 1] = sp
    end
    for i, p in ipairs(b.patches or {}) do patch(data, p, false) end
    for _, a in ipairs(b.auras or {}) do
      if not have_aura[a.label] then
        have_aura[a.label] = true
        data.player.auras[#data.player.auras + 1] = a
      end
    end
    for _, a in ipairs(b.target_auras or {}) do
      if data.target and not have_target_aura[a.label] then
        have_target_aura[a.label] = true
        data.target.auras[#data.target.auras + 1] = a
      end
    end
    for _, e in ipairs(b.effects or {}) do
      relocate(e, base)
      if e.follows_weapon_speed then follow_speed(data, e, g.bare_speeds) end
      if E.effects[e.kind] then
        data.effects[#data.effects + 1] = e
      else
        report.missing[e.kind] = true
      end
    end
    for label, stats in pairs(b.stats or {}) do
      if not std_stat_auras[label] then
        data.effects[#data.effects + 1] = { kind = "gear_stat_aura", aura = label, stats = stats }
      end
    end
    for _, c in ipairs(b.cooldowns or {}) do
      data.player.major_cooldowns[#data.player.major_cooldowns + 1] = c
    end
    return true
  end
  local seen, ids = {}, {}
  for _, w in ipairs(worn) do
    if not w.tried then ids[w.id] = true end
    if not seen[w.id] and not (change and change.without == w.id) then
      seen[w.id] = true
      local b = g.items and g.items[w.id]
      if w.role == "off" and g.off_items and g.off_items[w.id] then b = g.off_items[w.id] end
      if add(b) then
        report.pieces = report.pieces + 1
        report.items[#report.items + 1] = w.id
      end
    end
    if w.enchant and w.enchant > 0 and g.enchants then
      if add(g.enchants[w.enchant .. ":" .. (w.role or "other")]) then report.pieces = report.pieces + 1 end
    end
  end
  for _, set in pairs(g.sets or {}) do
    local count = 0
    for _, id in ipairs(set.items or {}) do
      if ids[id] then count = count + 1 end
    end
    local any = false
    for n = 2, count do
      if add(set[n]) then any = true end
    end
    if any then report.sets[set.name or "Set"] = count end
  end
  return report
end

-- Something that comes with its own spell, effects and cooldown, beyond gear (a potion chosen in
-- place of the standard one): the same bundle form, added to the fight.
function Worn.Add(data, b)
  if not b then return false end
  local E = NS.Engine
  b = copy(b)
  local base = #data.player.spells
  for _, sp in ipairs(b.spells or {}) do
    relocate(sp, base)
    data.player.spells[#data.player.spells + 1] = sp
  end
  for _, p in ipairs(b.patches or {}) do patch(data, p, false) end
  local have_aura, have_target_aura = labels_of(data.player.auras), labels_of(data.target and data.target.auras)
  for _, a in ipairs(b.auras or {}) do
    if not have_aura[a.label] then data.player.auras[#data.player.auras + 1] = a end
  end
  for _, a in ipairs(b.target_auras or {}) do
    if data.target and not have_target_aura[a.label] then data.target.auras[#data.target.auras + 1] = a end
  end
  local missing
  for _, e in ipairs(b.effects or {}) do
    relocate(e, base)
    if E.effects[e.kind] then data.effects[#data.effects + 1] = e else missing = e.kind end
  end
  -- what its buff gives while it is up
  for label, stats in pairs(b.stats or {}) do
    data.effects[#data.effects + 1] = { kind = "gear_stat_aura", aura = label, stats = stats }
  end
  data.player.major_cooldowns = data.player.major_cooldowns or {}
  for _, c in ipairs(b.cooldowns or {}) do
    data.player.major_cooldowns[#data.player.major_cooldowns + 1] = c
  end
  return true, missing
end

-- One line for the window.
function Worn.Describe(report)
  if not report then return nil end
  local parts = { report.pieces .. " gear effect" .. (report.pieces == 1 and "" or "s") .. " counted" }
  for name, count in pairs(report.sets) do parts[#parts + 1] = count .. " pieces of " .. name end
  local missing = {}
  for kind in pairs(report.missing) do missing[#missing + 1] = (kind:gsub("_", " ")) end
  table.sort(missing)
  if #missing > 0 then parts[#parts + 1] = "not simulated yet: " .. table.concat(missing, ", ") end
  return table.concat(parts, "; ")
end
