-- SpecSim fight engine: core.
-- Original Lua implementation. Combat rules follow the MythicSim Forever
-- engine (MIT, (c) 2026 MythicSim contributors, (c) 2022 wowsims team).
-- See SpecSim/LICENSE-THIRD-PARTY.txt.
--
-- All times are whole microseconds held in Lua numbers.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = {}
NS.Engine = E

local INF = math.huge
local floor, max, min = math.floor, math.max, math.min

-- Own random numbers (Park-Miller): the game has no way to seed its own, and seeded runs let
-- two gear sets be compared on the same luck.
local rng_state = 20261226
local function random()
  rng_state = (rng_state * 48271) % 2147483647
  return rng_state / 2147483647
end
local US = 1000000
E.US, E.INF = US, INF

E.effects = {}    -- effect kind  -> binder(F, effect)
E.behaviors = {}  -- class_spell  -> { apply = fn(F, sp, target), ... }
E.agents = {}     -- class name   -> { reset = fn(F), ... }

local PRI_LOW, PRI_GCD, PRI_REGEN, PRI_AUTO, PRI_DOT, PRI_PREPULL = -1, 0, 1, 2, 3, 10
E.PRI_GCD, E.PRI_REGEN, E.PRI_AUTO, E.PRI_DOT, E.PRI_LOW = PRI_GCD, PRI_REGEN, PRI_AUTO, PRI_DOT, PRI_LOW
local QUEUE_WINDOW = 400000
local BATCH = 10000
E.BATCH = BATCH

local OUT_MISS, OUT_HIT, OUT_CRIT, OUT_DODGE, OUT_PARRY, OUT_GLANCE, OUT_BLOCK = 1, 2, 3, 4, 5, 6, 7
E.OUT_MISS, E.OUT_HIT, E.OUT_CRIT, E.OUT_DODGE, E.OUT_PARRY, E.OUT_GLANCE, E.OUT_BLOCK =
  OUT_MISS, OUT_HIT, OUT_CRIT, OUT_DODGE, OUT_PARRY, OUT_GLANCE, OUT_BLOCK

local SCHOOL_NAME = { [1] = "physical", [2] = "holy", [4] = "fire", [8] = "nature", [16] = "frost", [32] = "shadow", [64] = "arcane" }
local SCHOOL_STAT = { physical = "PhysicalDamage", holy = "HolyDamage", fire = "FireDamage", nature = "NatureDamage",
  frost = "FrostDamage", shadow = "ShadowDamage", arcane = "ArcaneDamage" }
local SCHOOL_RES = { holy = false, fire = "FireResistance", nature = "NatureResistance", frost = "FrostResistance",
  shadow = "ShadowResistance", arcane = "ArcaneResistance" }
E.SCHOOL_NAME = SCHOOL_NAME

local function round_ms(t)
  return floor(t / 1000 + 0.5) * 1000
end
E.round_ms = round_ms

local Fight = {}
Fight.__index = Fight
local function landed_(res)
  local o = res.outcome
  return o == OUT_HIT or o == OUT_CRIT or o == OUT_GLANCE or o == OUT_BLOCK
end
E.Fight = Fight

function E.key(id)
  if not id then return nil end
  local k
  if id.spell_id or id.spellId then k = "s" .. (id.spell_id or id.spellId)
  elseif id.item_id or id.itemId then k = "i" .. (id.item_id or id.itemId)
  elseif id.other_id or id.otherId then k = "o" .. (id.other_id or id.otherId)
  else return nil end
  if id.tag and id.tag ~= 0 then k = k .. ":" .. id.tag end
  return k
end
local key = E.key

---------------------------------------------------------------------------
-- event queue: binary heap ordered by time, then priority (high first), then FIFO
---------------------------------------------------------------------------
local function before(a, b)
  if a.t ~= b.t then return a.t < b.t end
  if a.pri ~= b.pri then return a.pri > b.pri end
  return a.seq < b.seq
end

function Fight:schedule(t, pri, fn, a, b, c)
  local seq = self.seq + 1
  self.seq = seq
  local ev = { t = t, pri = pri, seq = seq, fn = fn, a = a, b = b, c = c }
  local heap = self.heap
  local n = self.heap_n + 1
  self.heap_n = n
  local i = n
  while i > 1 do
    local p = floor(i / 2)
    local pe = heap[p]
    if before(ev, pe) then heap[i] = pe; i = p else break end
  end
  heap[i] = ev
  return ev
end

local function heap_pop(self)
  local heap, n = self.heap, self.heap_n
  local top = heap[1]
  local last = heap[n]
  heap[n] = nil
  n = n - 1
  self.heap_n = n
  if n > 0 then
    local i = 1
    while true do
      local l = i * 2
      if l > n then break end
      local r = l + 1
      local c = (r <= n and before(heap[r], heap[l])) and r or l
      local ce = heap[c]
      if before(ce, last) then heap[i] = ce; i = c else break end
    end
    heap[i] = last
  end
  return top
end

---------------------------------------------------------------------------
-- random helpers
---------------------------------------------------------------------------
function Fight:proc(chance)
  if chance >= 1 then return true end
  if chance <= 0 then return false end
  return random() < chance
end

function Fight:roll(lo, hi)
  return lo + (hi - lo) * random()
end

function Fight:effect_roll(average, variance)
  if not variance or variance == 0 then return average end
  local lo = average * (1 - variance / 2)
  local hi = average * (1 + variance / 2)
  return lo + (hi - lo) * random()
end

function Fight:roll_damage_effect(sp)
  local d = sp.damage_effect
  if not d then return 0 end
  if d.variance == 0 then return d.average end
  if sp.physical_roll then
    local side = math.abs(d.average) * d.variance / 2
    return floor(self:roll(d.average - side, d.average + side) + 0.5)
  end
  return self:effect_roll(d.average, d.variance)
end

---------------------------------------------------------------------------
-- auras
---------------------------------------------------------------------------
function Fight:activate(aura)
  local now = self.now
  aura.procs = aura.procs + 1
  if aura.active then
    if aura.duration ~= INF then
      aura.expires = now + aura.duration
      if aura.expires < self.min_expire then self.min_expire = aura.expires end
    end
    if aura.on_refresh then aura.on_refresh(self, aura) end
    return
  end
  aura.active = true
  aura.start = now
  if aura.duration ~= INF then
    aura.expires = now + aura.duration
    if aura.expires < self.min_expire then self.min_expire = aura.expires end
  else
    aura.expires = INF
  end
  local list = self.timed
  list[#list + 1] = aura
  if aura.on_gain then aura.on_gain(self, aura) end
end

function Fight:deactivate(aura)
  if not aura.active then return end
  aura.active = false
  local now = self.now
  if now > 0 then
    local s = aura.start
    if s < 0 then s = 0 end
    aura.uptime = aura.uptime + (now - s)
  end
  aura.expires = INF
  aura.fade = now
  if aura.stacks ~= 0 then self:set_stacks(aura, 0) end
  local list = self.timed
  for i = 1, #list do
    if list[i] == aura then table.remove(list, i) break end
  end
  if aura.on_expire then aura.on_expire(self, aura) end
end

function Fight:set_stacks(aura, n)
  if aura.max_stacks > 0 and n > aura.max_stacks then n = aura.max_stacks end
  local old = aura.stacks
  if old == n then return end
  aura.stacks = n
  if aura.on_stacks then aura.on_stacks(self, aura, old, n) end
  if n == 0 then self:deactivate(aura) end
end

-- Adds a callback to an aura ("on_gain", "on_expire", "on_stacks", "on_refresh") after any already there.
function Fight:aura_hook(aura, name, fn)
  local prev = aura[name]
  if prev then
    aura[name] = function(F, a, x, y) prev(F, a, x, y); fn(F, a, x, y) end
  else
    aura[name] = fn
  end
end

function Fight:add_stack(aura)
  if aura.active then self:set_stacks(aura, aura.stacks + 1) end
end

function Fight:icd_ready(aura)
  local t = aura.icd_timer
  return not t or (self.timers[t] or -INF) <= self.now
end

function Fight:icd_use(aura)
  local t = aura.icd_timer
  if t then self.timers[t] = self.now + aura.icd end
end

function Fight:remove_stack(aura)
  if aura.active and aura.stacks > 0 then
    self:set_stacks(aura, aura.stacks - 1)
  end
end

function Fight:set_duration(aura, duration)
  aura.duration = duration
end

function Fight:remaining(aura)
  if not aura.active then return 0 end
  if aura.expires == INF then return INF end
  return max(0, aura.expires - self.now)
end

local function expire_due(self, now)
  local list = self.timed
  while true do
    local found
    local best = INF
    for i = 1, #list do
      local a = list[i]
      if a.expires <= now then
        found = a
        break
      elseif a.expires < best then
        best = a.expires
      end
    end
    if not found then
      self.min_expire = best
      return
    end
    found.by_duration = true
    self:deactivate(found)
    found.by_duration = false
  end
end

function Fight:aura(label, unit)
  local a = (unit or self.P).auras[label]
  return a
end

-- Creates an aura the data did not list (used by a few effects).
function Fight:make_aura(unit, label, duration, max_stacks, id)
  local a = unit.auras[label]
  if a then return a end
  a = { label = label, unit = unit, duration = duration or INF, max_stacks = max_stacks or 0, active = false,
    stacks = 0, expires = INF, start = 0, procs = 0, uptime = 0, key = id and key(id) or nil }
  unit.auras[label] = a
  unit.aura_list[#unit.aura_list + 1] = a
  if a.key and not unit.aura_by_key[a.key] then unit.aura_by_key[a.key] = a end
  return a
end

---------------------------------------------------------------------------
-- spell modifiers (talent and buff effects on groups of spells)
---------------------------------------------------------------------------
local mod_apply = {}
E.mod_apply = mod_apply
for k, v in pairs({
  bonus_crit_percent = function(sp, v, s) sp.bonus_crit_percent = sp.bonus_crit_percent + s * v end,
  power_cost_percent_add = function(sp, v, s) if sp.cost then sp.cost.additive = sp.cost.additive + s * v end end,
  power_cost_flat = function(sp, v, s) if sp.cost then sp.cost.flat = sp.cost.flat + s * v end end,
  damage_done_flat = function(sp, v, s) sp.damage_multiplier_additive = sp.damage_multiplier_additive + s * v end,
  direct_damage_done_flat = function(sp, v, s) sp.direct_additive = sp.direct_additive + s * v end,
  damage_done_percent = function(sp, v, s)
    if s > 0 then sp.damage_multiplier = sp.damage_multiplier * (1 + v) else sp.damage_multiplier = sp.damage_multiplier / (1 + v) end
  end,
  power_cost_percent = function(sp, v, s)
    if sp.cost then
      if s > 0 then sp.cost.percent = sp.cost.percent * (1 + v) else sp.cost.percent = sp.cost.percent / (1 + v) end
    end
  end,
  dot_damage_done_percent = function(sp, v, s)
    local d = sp.dot
    if d then
      if s > 0 then d.periodic_multiplier = d.periodic_multiplier * (1 + v) else d.periodic_multiplier = d.periodic_multiplier / (1 + v) end
    end
  end,
  threat_percent = function(sp, v, s)
    local t = sp.threat_multiplier or 1
    if s > 0 then sp.threat_multiplier = t * (1 + v) else sp.threat_multiplier = t / (1 + v) end
  end,
  cast_time_percent = function(sp, v, s) sp.cast_time_multiplier = sp.cast_time_multiplier + s * v end,
  crit_multiplier_flat = function(sp, v, s) sp.crit_multiplier_additive = sp.crit_multiplier_additive + s * v end,
  cast_time_flat = function(sp, v, s) sp.cast_time = sp.cast_time + s * v end,
  global_cooldown_flat = function(sp, v, s) sp.gcd = sp.gcd + s * v end,
  cooldown_flat = function(sp, v, s) if sp.cd then sp.cd_duration = sp.cd_duration + s * v end end,
  dot_tick_length_flat = function(sp, v, s) if sp.dot then sp.dot.base_tick_length = sp.dot.base_tick_length + s * v end end,
}) do mod_apply[k] = v end

function Fight:register_mod(kind, value, spells)
  local m = { fn = mod_apply[kind], value = value, active = false, spells = spells }
  assert(m.fn, "unknown spell mod " .. tostring(kind))
  self.mods[#self.mods + 1] = m
  return m
end

function Fight:activate_mod(m)
  if m.active then return end
  m.active = true
  local fn, v, spells = m.fn, m.value, m.spells
  for i = 1, #spells do fn(spells[i], v, 1) end
end

function Fight:deactivate_mod(m)
  if not m.active then return end
  m.active = false
  local fn, v, spells = m.fn, m.value, m.spells
  for i = 1, #spells do fn(spells[i], v, -1) end
end

function Fight:update_mod(m, value)
  if m.active then
    self:deactivate_mod(m)
    m.value = value
    self:activate_mod(m)
  else
    m.value = value
  end
end

-- Spells whose class_spell is in the given set (a table of name -> true).
function Fight:spells_with_class(set, school)
  local out = {}
  for _, sp in ipairs(self.spells) do
    if sp.class_spell and set[sp.class_spell] and not sp.flags.SpellFlagNoSpellMods
      and (not school or sp.school % (school * 2) >= school) then
      out[#out + 1] = sp
    end
  end
  return out
end

---------------------------------------------------------------------------
-- resources
---------------------------------------------------------------------------
function Fight:add_mana(amount, source)
  local P = self.P
  local old = P.mana
  local new = old + amount
  if new > P.max_mana then new = P.max_mana end
  P.mana = new
  if source then
    local g = self.gains
    g[source] = (g[source] or 0) + (new - old)
  end
end

function Fight:spend_mana(amount)
  local P = self.P
  P.mana = P.mana - amount
  if P.mana < 0 then P.mana = 0 end
end

function Fight:regen_casting()
  local P = self.P
  local spirit = P.spirit_regen * P.spirit_regen_multiplier
  if not P.force_full_spirit then spirit = spirit * P.spirit_rate_casting end
  return (P.mp5 / 5 + spirit) * P.mana_regen_multiplier
end

function Fight:regen_not_casting()
  local P = self.P
  return (P.mp5 / 5 + P.spirit_regen * P.spirit_regen_multiplier) * P.mana_regen_multiplier
end

local function mana_tick(self)
  local P = self.P
  local regen
  if self.now < P.fsr then regen = self:regen_casting() else regen = self:regen_not_casting() end
  if regen > 0 then self:add_mana(regen * 2, "regen") end
  self:schedule(self.now + 2 * US, PRI_REGEN, mana_tick)
end

---------------------------------------------------------------------------
-- damage
---------------------------------------------------------------------------
local function school_value(sp, values)
  if sp.frostfire then
    local a, b = values.fire, values.frost
    return a > b and a or b
  end
  return values[sp.school_name] or 0
end
E.school_value = school_value

function Fight:spell_power(sp)
  local P = sp.unit
  local st = P.stats
  local school
  if sp.frostfire then
    school = max(st.FireDamage, st.FrostDamage)
  else
    school = st[sp.school_stat] or 0
  end
  return st.SpellDamage + sp.bonus_spell_damage + school
end

function Fight:bonus_damage(sp, target)
  local t = sp.flags.SpellFlagIgnoreTargetSchoolBonus and 0 or school_value(sp, self.T.school_bonus_spell_damage)
  return sp.bonus_base_damage + self:spell_power(sp) + t + (sp.unit.mob_type_spell_damage or 0)
end

function Fight:attacker_multiplier(sp, periodic)
  if sp.flags.SpellFlagIgnoreAttackerModifiers then return 1 end
  local P = sp.unit
  local additive
  if periodic then
    additive = sp.damage_multiplier_additive + P.dot_additive - 1
  else
    additive = sp.damage_multiplier_additive + sp.direct_additive
  end
  return P.damage_dealt_multiplier * school_value(sp, P.school_damage_dealt_multiplier) * P.table_damage_dealt
    * sp.damage_multiplier * additive
end

function Fight:target_multiplier(sp)
  if sp.flags.SpellFlagIgnoreTargetModifiers then return 1 end
  local T = self.T
  local m = T.damage_taken_multiplier * school_value(sp, T.school_damage_taken_multiplier) * sp.unit.table_damage_taken
  local f = self.caster_damage_multiplier
  if f then m = m * f(self, sp) end
  return m
end

local function resistance_of(self, sp)
  local T = self.T
  if sp.frostfire then return min(T.stats.FireResistance, T.stats.FrostResistance) end
  local r = sp.school_res
  return r and T.stats[r] or 0
end

function Fight:resist_coefficient(sp, binary)
  if sp.school_name == "physical" or sp.school_name == "holy" and false then return 0 end
  if not sp.school_res then return 0 end
  local P = sp.unit
  local resistance = max(0, resistance_of(self, sp) - (P.stats.SpellPiercing or 0))
  local tl = self.target_level
  if not self.level_partial_resist and tl > P.level then tl = P.level end
  local level = tl > P.level and 0.02 * (tl - P.level) or 0
  if resistance <= 0 then
    if binary then return 0 end
    return min(1, level / 0.75)
  end
  local c = resistance / (P.level * 5)
  if not binary and tl > P.level then c = c + level / 0.75 end
  return min(1, c)
end

local function piercing_tenths(average, roll)
  if average <= 0 then return 0 end
  if average <= 0.1 then
    if roll < 1 - 7.5 * average then return 0 elseif roll < 1 - 2.5 * average then return 1 else return 2 end
  end
  if average >= 0.9 then
    local rest = 1 - average
    if roll < 1 - 7.5 * rest then return 10 elseif roll < 1 - 2.5 * rest then return 9 else return 8 end
  end
  local cumulative, last = 0, 0
  for tenths = 0, 10 do
    local chance = 0.5 - 2.5 * math.abs(tenths / 10 - average)
    if chance > 0 then
      cumulative = cumulative + chance
      last = tenths
      if roll < cumulative then return tenths end
    end
  end
  return last
end

-- hit: "direct", "tick"
function Fight:piercing_multiplier(sp, hit)
  if not sp.school_res then return 1 end
  local beyond = (sp.unit.stats.SpellPiercing or 0) - max(0, resistance_of(self, sp))
  if beyond <= 0 then return 1 end
  if not self.spell_piercing_rolls then
    return 1 + beyond / (5 * self.target_level)
  end
  local flags = sp.flags
  if flags.SpellFlagNoPiercingBonus then return 1 end
  if hit ~= "direct" and not flags.SpellFlagPiercingTicks then return 1 end
  local average = beyond / (beyond + 8 * sp.unit.level + 19)
  if average < 0.01 then return 1 end
  return 1 + 0.1 * piercing_tenths(average, random())
end

function Fight:spell_hit_chance(sp)
  local P = sp.unit
  local hit = P.stats.SpellHitPercent + sp.bonus_hit_percent
  if sp.class_spell or self.wowsims_rules then hit = hit + school_value(sp, P.school_bonus_hit_chance) end
  return hit / 100
end

-- Extra crit in percent against a target below 25% health (Blackthorne Boots). Pets do not have it.
function Fight:low_target_bonus(P)
  return P == self.P and self.execute_phase <= 25 and self.low_target_crit or 0
end

function Fight:spell_crit_chance(sp)
  local P = sp.unit
  local crit = P.stats.SpellCritPercent + sp.bonus_crit_percent + P.table_bonus_spell_crit - self.T.reduced_crit_taken
    + self:low_target_bonus(P)
  crit = crit / 100 - P.table_spell_crit_suppression
  return crit > 0 and crit or 0
end

function Fight:crit_multiplier(sp)
  local P = sp.unit
  local base = sp.magic_defense and 1.5 or 2.0
  local bonus = base * sp.crit_multiplier_pct * P.crit_damage_multiplier * P.table_crit_multiplier - 1
  return bonus * (sp.crit_multiplier_additive + 1) + 1
end

function Fight:spell_miss_chance(sp)
  local P = sp.unit
  local base_hit = 1 - P.table_base_spell_miss
  if sp.flags.SpellFlagBinary then
    base_hit = base_hit * (1 - 0.75 * self:resist_coefficient(sp, true))
    if self.wowsims_rules and sp.school_res then
      -- piercing beyond the target's resistance makes a spell that is resisted whole land more often
      local beyond = (P.stats.SpellPiercing or 0) - max(0, resistance_of(self, sp))
      if beyond > 0 then base_hit = min(1, base_hit + beyond / 600) end
    end
  end
  local miss = 1 - (base_hit + self:spell_hit_chance(sp))
  local floor_ = P.table_spell_miss_floor
  return miss > floor_ and miss or floor_
end

-- Result objects: { damage, outcome, partial, sp, target }
-- outcome kinds for calc: "hitcrit", "hit", "crit", "tick", "tickcrit", "always", or a physical table name.
function Fight:calc_internal(sp, target, base, attacker, kind)
  local res = { damage = base * attacker, outcome = 0, sp = sp, target = target, partial = false }
  local flags = sp.flags
  local physical = sp.physical
  local periodic = (kind == "tick" or kind == "tickcrit" or kind == "tickphys" or kind == "tickhitcrit")
  if physical then
    if not flags.SpellFlagIgnoreResists and not periodic then
      res.armor = self:armor_modifier(sp.unit)
      res.damage = res.damage * res.armor
    end
  elseif not flags.SpellFlagIgnoreResists then
    local m = self:piercing_multiplier(sp, periodic and "tick" or "direct")
    if not flags.SpellFlagBinary then
      local c = self:resist_coefficient(sp, false)
      if c > 0 then
        local roll = random()
        local v = c * 3
        local none, quarter, half
        if v <= 1 then
          none, quarter, half = 0.76 * v, 0.21 * v, 0.03 * v
        elseif v <= 2 then
          v = v - 1
          none, quarter, half = 0.76 + 0.24 * v, 0.21 + 0.57 * v, 0.03 + 0.19 * v
        else
          v = v - 2
          none, quarter, half = 1, 0.78 + 0.18 * v, 0.22 + 0.58 * v
        end
        if roll > none then
        elseif roll > quarter then m = m * 0.75; res.partial = true
        elseif roll > half then m = m * 0.5; res.partial = true
        else m = m * 0.25; res.partial = true end
      end
    end
    res.damage = res.damage * m
  end
  if not flags.SpellFlagIgnoreTargetModifiers then
    if physical then
      res.damage = res.damage + self.T.bonus_physical_damage_taken
    elseif sp.school_res ~= nil then
      res.damage = res.damage + self.T.bonus_spell_damage_taken
    end
    res.damage = res.damage * self:target_multiplier(sp)
  end
  self:apply_outcome(sp, res, kind)
  local mods = self.damage_taken_mods
  for i = 1, #mods do mods[i](self, sp, res) end
  if res.damage < 0 then res.damage = 0 end
  return res
end

function Fight:apply_outcome(sp, res, kind)
  local m = sp.metrics
  if kind == "hitcrit" or kind == "hit" or kind == "hitnocount" then
    if self:proc(1 - self:spell_miss_chance(sp)) then
      if kind == "hitcrit" and random() < self:spell_crit_chance(sp) then
        res.outcome = OUT_CRIT
        res.damage = res.damage * self:crit_multiplier(sp)
        m.crits = m.crits + 1
      else
        res.outcome = OUT_HIT
        if kind ~= "hitnocount" then m.hits = m.hits + 1 end
      end
    else
      res.outcome = OUT_MISS
      res.damage = 0
      m.misses = m.misses + 1
    end
  elseif kind == "crit" then
    if random() < self:spell_crit_chance(sp) then
      res.outcome = OUT_CRIT
      res.damage = res.damage * self:crit_multiplier(sp)
      m.crits = m.crits + 1
    else
      res.outcome = OUT_HIT
      m.hits = m.hits + 1
    end
  elseif kind == "tick" or kind == "tickcrit" then
    if kind == "tickcrit" and random() < self:tick_crit_chance(sp) then
      res.outcome = OUT_CRIT
      res.damage = res.damage * self:crit_multiplier(sp)
      m.crit_ticks = m.crit_ticks + 1
    else
      res.outcome = OUT_HIT
      m.ticks = m.ticks + 1
    end
  elseif kind == "tickhitcrit" then
    -- a tick that can be resisted outright, and can crit
    if not self:proc(1 - self:spell_miss_chance(sp)) then
      res.outcome = OUT_MISS
      res.damage = 0
      m.misses = m.misses + 1
    elseif random() < self:spell_crit_chance(sp) then
      res.outcome = OUT_CRIT
      res.damage = res.damage * self:crit_multiplier(sp)
      m.crit_ticks = m.crit_ticks + 1
    else
      res.outcome = OUT_HIT
      m.ticks = m.ticks + 1
    end
  elseif kind == "tickphys" then
    if random() < self:physical_crit_chance(sp) then
      res.outcome = OUT_CRIT
      res.damage = res.damage * self:crit_multiplier(sp)
      m.crit_ticks = m.crit_ticks + 1
    else
      res.outcome = OUT_HIT
      m.ticks = m.ticks + 1
    end
  elseif kind == "always" then
    res.outcome = OUT_HIT
    m.hits = m.hits + 1
  else
    self:physical_outcome(sp, res, kind)
  end
end

function Fight:tick_crit_chance(sp)
  local c = self:spell_crit_chance(sp)
  local t = sp.tick_crit_takeback
  if t then
    for i = 1, #t do
      if t[i].mod.active then c = max(0, c - t[i].value) end
    end
  end
  return c
end

function Fight:calc_damage(sp, target, base, kind)
  local coef = sp.bonus_coefficient
  if coef > 0 then base = base + coef * self:bonus_damage(sp, target) end
  return self:calc_internal(sp, target, base, self:attacker_multiplier(sp, false), kind or "hitcrit")
end

-- Rolls only the outcome (no damage): used by spells that just apply a dot or debuff.
function Fight:calc_outcome(sp, target, kind)
  local res = { damage = 0, outcome = 0, sp = sp, target = target, partial = false }
  self:apply_outcome(sp, res, kind)
  return res
end

-- Standard spell shapes shared by many classes.
function Fight:direct_hit(sp, target, kind)
  local res = self:calc_damage(sp, target, self:roll_damage_effect(sp), kind)
  self:deal_damage(sp, res, false)
  return res
end

function Fight:apply_dot_if_lands(sp, target)
  local res = self:calc_outcome(sp, target, "hitnocount")
  if landed_(res) then self:apply_dot(sp.dot) end
  self:deal_damage(sp, res, false)
  return res
end

function Fight:on_stats_changed()
  local P = self.P
  local st = P.stats
  P.mp5 = st.MP5 or P.mp5
  if st.SpiritManaRegenPerSecond then P.spirit_regen = st.SpiritManaRegenPerSecond end
  if self.melee_stats_changed then self:melee_stats_changed() end
  if self.pets_owner_changed then self:pets_owner_changed() end
end

function Fight:scale_damage(res, factor)
  res.damage = res.damage * factor
end

local function landed(res)
  local o = res.outcome
  return o == OUT_HIT or o == OUT_CRIT or o == OUT_GLANCE or o == OUT_BLOCK
end
E.landed = landed
E.random = random
-- Seeds that sit close together must not start alike (the first draw sets the fight's length),
-- so the generator runs a few steps before it is used.
function E.seed(n)
  rng_state = (floor(n) % 2147483646) + 1
  random() random() random()
end

function Fight:deal_damage(sp, res, periodic)
  if self.now >= 0 then
    local m = sp.metrics
    m.damage = m.damage + res.damage
    if res.outcome == OUT_CRIT then m.crit_damage = m.crit_damage + res.damage end
    if periodic then m.tick_damage = m.tick_damage + res.damage end
    self.total_damage = self.total_damage + res.damage
  end
  if self.tank then self:threat_of(sp, res) end
  if not sp.flags.SpellFlagNoOnDamageDealt then
    local hooks = periodic and self.hooks.periodic or self.hooks.spell_hit
    for i = 1, #hooks do hooks[i](self, sp, res) end
  end
end

function Fight:travel_time(sp)
  local speed = sp.missile_speed
  if speed == 0 then return 0 end
  return floor(US * sp.unit.distance / speed)
end

local function travel_arrive(self, sp, res, dot)
  sp.in_flight = sp.in_flight - 1
  local b = sp.before_arrive
  if b then b(self, sp, res) end
  self:deal_damage(sp, res, false)
  if dot and landed(res) then self:apply_dot(dot) end
  local f = sp.after_travel
  if f then f(self, sp, res) end
end

function Fight:deal_damage_after_travel(sp, res, dot)
  local t = self:travel_time(sp)
  sp.in_flight = sp.in_flight + 1
  self:schedule(self.now + t, PRI_GCD, travel_arrive, sp, res, dot)
end

---------------------------------------------------------------------------
-- dots
---------------------------------------------------------------------------
function Fight:calc_tick_period(dot)
  if not dot.affected_by_haste then return dot.base_tick_length end
  local sp = dot.sp
  if not dot.affected_by_cast_speed then
    -- attack speed effects and haste rating count, a quiver's ranged speed does not
    local U = sp.unit
    return round_ms(floor(dot.base_tick_length / ((U.attack_speed or 1) * (1 + (U.haste_rating or 0) / 1000))))
  end
  local t = dot.base_tick_length * sp.unit.cast_speed
  if dot.channeled then t = t * sp.cast_time_multiplier end
  return round_ms(floor(t))
end

local function round_even(x)
  local f = floor(x)
  local d = x - f
  if d > 0.5 then return f + 1 elseif d < 0.5 then return f end
  return (f % 2 == 0) and f or f + 1
end

function Fight:snapshot_dot(dot, base)
  local coef = dot.bonus_coefficient
  if coef > 0 then
    local bonus = self:bonus_damage(dot.sp)
    dot.snapshot_spell_power = coef * bonus
    dot.snapshot_base = base + coef * bonus
    dot.reads_spell_power = true
  else
    dot.snapshot_spell_power = 0
    dot.snapshot_base = base
    dot.reads_spell_power = false
  end
  dot.ap_share = 0
end

function Fight:apply_dot(dot)
  local aura = dot.aura
  self:deactivate(aura)
  if dot.tick_base then self:snapshot_dot(dot, dot.tick_base) end
  local period = self:calc_tick_period(dot)
  dot.tick_period = period
  dot.ticks_done = 0
  local base_duration = floor(dot.base_tick_count * dot.base_tick_length * dot.base_duration_multiplier) + dot.base_duration_flat
  local length = (dot.affected_by_haste and not dot.haste_reduces_duration) and period or dot.base_tick_length
  dot.remaining_ticks = round_even(base_duration / length)
  aura.duration = period * dot.remaining_ticks
  self:activate(aura)
end

-- Applies the dot again without moving its next tick (Deep Wounds rolls its damage over this way).
function Fight:apply_dot_keeping_tick_timer(dot)
  local aura = dot.aura
  if not aura.active or not dot.tick_ev then return self:apply_dot(dot) end
  local until_next = dot.tick_next_at - self.now
  if dot.tick_base then self:snapshot_dot(dot, dot.tick_base) end
  local period = self:calc_tick_period(dot)
  dot.tick_period = period
  dot.ticks_done = 0
  local base_duration = floor(dot.base_tick_count * dot.base_tick_length * dot.base_duration_multiplier) + dot.base_duration_flat
  local length = (dot.affected_by_haste and not dot.haste_reduces_duration) and period or dot.base_tick_length
  local duration = period * round_even(base_duration / length)
  dot.remaining_ticks = floor((duration - until_next) / period) + 1
  aura.duration = duration
  self:activate(aura)
end

local dot_tick

-- Ends the running channel when the rotation asks for it. A cut inside the queue window waits for the global cooldown.
function Fight:interrupt_channel(dot)
  local rot, left = self.rotation, self.P.gcd - self.now
  if (left > 0 and left <= QUEUE_WINDOW) or not rot or not rot.should_interrupt_channel
    or not rot:should_interrupt_channel(self, dot) then return false end
  dot.tick_ev, dot.tick_next_at = nil, nil   -- no last tick
  self:deactivate(dot.aura)
  return true
end

function Fight:tick_once(dot)
  local f = dot.on_tick
  if f then f(self, dot) end
end

dot_tick = function(self, dot, ev)
  if dot.tick_ev ~= ev then return end
  dot.remaining_ticks = dot.remaining_ticks - 1
  dot.ticks_done = dot.ticks_done + 1
  -- a buff that one tick of a channel uses up (decided before the tick, taken off after it)
  local spend = dot.channeled and self.channel_tick_spends and self.channel_tick_spends(self, dot)
  self:tick_once(dot)
  if spend then spend(self) end
  if dot.channeled then
    if dot.remaining_ticks == 0 and self.P.gcd <= self.now then
      self:wait_until(self.now + self.channel_clip_delay)
    elseif self:interrupt_channel(dot) then
      return
    end
  end
  local aura = dot.aura
  if aura.active and (not dot.channeled or dot.remaining_ticks > 0) then
    local at = self.now + dot.tick_period
    local e = self:schedule(at, PRI_GCD, dot_tick, dot)
    e.b = e
    dot.tick_ev = e
    dot.tick_next_at = at
  end
end

local function dot_on_gain(self, aura)
  local dot = aura.dot
  if dot.on_gain then dot.on_gain(self, dot) end
  local at = self.now + dot.tick_period
  local e = self:schedule(at, PRI_GCD, dot_tick, dot)
  e.b = e
  dot.tick_ev = e
  dot.tick_next_at = at
  if dot.channeled then
    self.P.channeled_dot = dot
    local most = self.channel_clip_delay_max
    if most then self.channel_clip_delay = floor(self:roll(self.data.player.channel_clip_delay or 0, most)) end
  end
end

local function dot_on_expire(self, aura)
  local dot = aura.dot
  if dot.on_expire then dot.on_expire(self, dot) end
  if dot.tick_next_at == self.now and dot.tick_ev then
    dot.remaining_ticks = dot.remaining_ticks - 1
    dot.ticks_done = dot.ticks_done + 1
    self:tick_once(dot)
  end
  dot.tick_ev = nil
  if dot.channeled then
    self.P.channeled_dot = nil
    if self.P.gcd <= self.now then self:wait_until(self.now + self.channel_clip_delay) end
  end
  dot.snapshot_base = 0
end

-- Standard tick helpers.
function Fight:periodic_tick(dot, base, kind)
  local sp = dot.sp
  if dot.bonus_coefficient > 0 then base = base + dot.bonus_coefficient * self:bonus_damage(sp) end
  local attacker = self:attacker_multiplier(sp, true) * dot.periodic_multiplier
  local res = self:calc_internal(sp, dot.target, base, attacker, kind or (dot.tick_can_crit and "tickcrit" or "tick"))
  self:deal_damage(sp, res, true)
  return res
end

function Fight:snapshot_tick(dot, kind)
  local sp = dot.sp
  local base = dot.snapshot_base
  if dot.reads_spell_power then
    base = base + dot.bonus_coefficient * self:bonus_damage(sp) - dot.snapshot_spell_power
  end
  if dot.ap_share ~= 0 then
    base = base + dot.ap_share * self:dot_attack_power(dot) - dot.snapshot_ap
  end
  local attacker = self:attacker_multiplier(sp, true) * dot.periodic_multiplier
  local res = self:calc_internal(sp, dot.target, base, attacker, kind or (dot.tick_can_crit and "tickcrit" or "tick"))
  if dot.tick_scale then res.damage = res.damage * dot.tick_scale end
  self:deal_damage(sp, res, true)
  return res
end

---------------------------------------------------------------------------
-- casting
---------------------------------------------------------------------------
function Fight:current_cost(sp)
  local c = sp.cost
  if not c then return 0 end
  local v = c.base + c.flat
  if v < 0 then v = 0 end
  v = floor(v * sp.unit.spell_cost_percent / 100)
  if v < 0 then v = 0 end
  v = v * c.percent * c.additive
  return v > 0 and v or 0
end

function Fight:meets_cost(sp)
  local c = sp.cost
  if not c then return true end
  local cost = self:current_cost(sp)
  sp.cur_cost = cost
  local r = c.resource
  local P = sp.unit
  if r == "mana" then return P.mana >= cost
  elseif r == "energy" then return P.energy >= cost
  elseif r == "rage" then return P.rage >= cost
  elseif r == "focus" then
    self:update_focus(P)
    return P.focus >= cost
  end
  return true
end

function Fight:spell_ready(sp)
  local timers = self.timers
  local now = self.now
  if sp.cd and timers[sp.cd] > now then return false end
  if sp.shared_cd and timers[sp.shared_cd] > now then return false end
  return true
end

function Fight:spell_ready_at(sp)
  local timers = self.timers
  local r = 0
  if sp.cd then r = timers[sp.cd] end
  if sp.shared_cd and timers[sp.shared_cd] > r then r = timers[sp.shared_cd] end
  return r
end

function Fight:time_to_ready(sp)
  local r = self:spell_ready_at(sp) - self.now
  local P = self.P
  if P.picking then
    -- the cast about to land starts its own cooldowns as it does
    local hc = P.hardcast_spell
    if hc.cd and hc.cd == sp.cd then r = max(r, floor(hc.cd_duration * hc.cd_multiplier)) end
    if hc.shared_cd and hc.shared_cd == sp.shared_cd then r = max(r, floor(hc.shared_cd_duration * hc.cd_multiplier)) end
  end
  return r > 0 and r or 0
end

function Fight:in_range(sp)
  local d = sp.unit.distance
  if sp.min_range ~= 0 and d < sp.min_range then return false end
  if sp.max_range ~= 0 and d > sp.max_range then return false end
  return true
end

function Fight:can_complete_cast(sp)
  if not self:in_range(sp) then return false end
  local b = sp.behavior
  if b then
    if sp.wrong_form and sp.wrong_form(self, sp) then return false end
    local f = b.can_cast
    if f and not f(self, sp) then return false end
  end
  if sp.extra_condition and not sp.extra_condition(self, sp) then return false end
  return self:meets_cost(sp)
end

function Fight:can_cast(sp)
  if not self:can_complete_cast(sp) then return false end
  local P = sp.unit
  local now = self.now
  if P.hardcast_expires > now or P.picking then return false end
  if (sp.gcd > 0 or (sp.flags.SpellFlagMCD and self.in_sequence)) and P.gcd > now then return false end
  return self:spell_ready(sp) and sp.recast_after <= now
end

local function can_queue(self, sp)
  if not self:can_complete_cast(sp) then return false end
  local P = sp.unit
  local now = self.now
  if self.wowsims_rules and (P.picking or (P.hardcast_expires > now and P.gcd <= P.hardcast_expires))
    and (sp.flags.SpellFlagMCD or (sp.gcd <= 0 and sp.cast_time <= 0)) then
    return false   -- decided once the cast has landed
  end
  if sp.flags.SpellFlagChanneled and P.hardcast_expires > now + QUEUE_WINDOW then return false end
  if sp.gcd > 0 and P.gcd - now > QUEUE_WINDOW then return false end
  return self:time_to_ready(sp) <= QUEUE_WINDOW and sp.recast_after <= now
end

function Fight:can_cast_or_queue(sp)
  local P = sp.unit
  local q = P.queued
  if q and q.after_hardcast and not P.picking and P.hardcast_expires <= self.now then
    -- the pick made at the cast's end goes next; only a major cooldown or an instant off the global cooldown passes it
    if not sp.flags.SpellFlagMCD and (sp.gcd > 0 or sp.cast_time > 0) then return false end
    return can_queue(self, sp)
  end
  if q and q.at == self.now then return false end
  return can_queue(self, sp)
end

local function queued_cast(self, P, ev)
  local q = P.queued
  if not q or q.ev ~= ev then return end
  P.queued = nil
  if q.on_fire then q.on_fire.next = q.on_fire.next + 1 end
  local cast = self:cast(q.sp, q.target)
  -- a rotation that walks goes straight on after a queued instant, without waiting for the global cooldown
  if cast and P == self.P and (self.rotation_has_move or self.wowsims_rules) and P.hardcast_expires <= self.now then
    self:set_rotation_timer(P, self.now)
  end
  if P == self.P and P.rotation_timer <= self.now then self:do_next_action() end
end

function Fight:cancel_queued(P)
  local q = P.queued
  if q then
    q.ev.dead = true
    P.queued = nil
  end
end

function Fight:cast_or_queue(sp, target)
  if self:can_cast(sp) then
    self:cast(sp, target)
  elseif can_queue(self, sp) then
    local P = sp.unit
    local t = max(P.hardcast_expires, self:spell_ready_at(sp))
    if sp.gcd > 0 or sp.flags.SpellFlagMCD then t = max(t, P.gcd) end
    self:cancel_queued(P)
    local ev = self:schedule(t + 1, PRI_GCD, queued_cast, P)
    ev.b = ev
    P.queued = { sp = sp, target = target, ev = ev, at = self.now, fire_at = t + 1, after_hardcast = P.picking, line = self.look_line }
  else
    self:cast(sp, target)
  end
end

function Fight:trigger_cooldowns(sp)
  local timers = self.timers
  if sp.cd then
    local cd = floor(sp.cd_duration * sp.cd_multiplier)
    if cd > 0 then timers[sp.cd] = self.now + cd end
  end
  if sp.shared_cd then
    timers[sp.shared_cd] = self.now + floor(sp.shared_cd_duration * sp.cd_multiplier)
  end
  if sp.is_mcd then self.cooldowns_dirty = true end
end

function Fight:spend_cost(sp)
  local c = sp.cost
  if not c then return end
  local cost = sp.cur_cost
  local r = c.resource
  local P = sp.unit
  if r == "mana" then
    if cost > 0 then
      P.mana = P.mana - cost
      P.fsr = max(self.now + 5 * US, P.hardcast_expires)
    end
  elseif r == "energy" then
    self:spend_energy(cost)
  elseif r == "rage" then
    if cost > 0 then self:spend_rage(cost) end
  elseif r == "focus" then
    self:spend_focus(P, cost)
  end
end

function Fight:on_cast_complete(sp)
  local hooks = self.hooks.cast_complete
  for i = 1, #hooks do hooks[i](self, sp) end
end

function Fight:apply_effects(sp, target)
  sp.metrics.casts = sp.metrics.casts + 1
  sp.casts = sp.casts + 1
  if not sp.flags.SpellFlagNoOnCastComplete then
    local hooks = self.hooks.apply_effects
    for i = 1, #hooks do hooks[i](self, sp, target) end
  end
  local apply = sp.apply
  if apply then apply(self, sp, target) end
  local after = self.after_apply_effects
  if after then after(self, sp) end
end

local function finish_cast(self, sp, target)
  self:spend_cost(sp)
  self:trigger_cooldowns(sp)
  self:apply_effects(sp, target)
  if not sp.flags.SpellFlagNoOnCastComplete then self:on_cast_complete(sp) end
end

-- WoWSims' player picks the next spell as a cast ends and before it lands, so without knowing what the
-- cast did, and queues it. Only for builds whose data asks for it (wowsims_rules).
local function pick_at_cast_end(self, P)
  local now = self.now
  local rot = self.rotation
  if not rot or self.in_rotation or now < 0 or P.rotation_timer > now or P.gcd > P.hardcast_expires then return end
  P.picking = true
  if P.queued and P.queued.after_hardcast then self:cancel_queued(P) end
  self.in_rotation = true
  for _ = 1, 200 do
    if (P.queued and P.queued.after_hardcast) or not rot:step(self) then break end
  end
  self.in_rotation = false
  P.picking = nil
end

local function draw_reaction(self)
  local most = self.reaction_max
  if most and self.reaction_at ~= self.now then
    self.reaction_at = self.now
    self.reaction = floor(self:roll(self.reaction_min, most))
  end
end

local function hardcast_done(self, P)
  if P.hardcast_expires ~= -INF and P.hardcast_expires <= self.now then
    if self.wowsims_rules and P == self.P then
      draw_reaction(self)
      pick_at_cast_end(self, P)
    end
    P.hardcast_expires = -INF
    local sp, target = P.hardcast_spell, P.hardcast_target
    if sp and self:can_complete_cast(sp) then
      finish_cast(self, sp, target)
    end
  end
end

local function hardcast_event(self, P, ev)
  if P.hardcast_ev ~= ev then return end
  P.hardcast_ev = nil
  hardcast_done(self, P)
end

function Fight:cast(sp, target)
  local P = sp.unit
  local kind = sp.cast_kind
  if kind == "autos_or_procs" then
    self:apply_effects(sp, target)
    if not sp.flags.SpellFlagNoOnCastComplete then self:on_cast_complete(sp) end
    return true
  end
  if not self:in_range(sp) then return false end
  if sp.extra_condition and not sp.extra_condition(self, sp) then return false end
  local b = sp.behavior
  if b and b.can_cast and not b.can_cast(self, sp) then return false end
  if not self:spell_ready(sp) then return false end
  if kind == "simple" then
    if max(sp.gcd, sp.cast_time) > 0 then self:cancel_queued(P) end
    self:trigger_cooldowns(sp)
    self:apply_effects(sp, target)
    if not sp.flags.SpellFlagNoOnCastComplete then self:on_cast_complete(sp) end
    return true
  end
  -- full cast
  local now = self.now
  local cast_time, gcd = sp.cast_time, sp.gcd
  if max(gcd, cast_time) > 0 then self:cancel_queued(P) end
  if b and b.cast_time then cast_time = b.cast_time(self, sp) or cast_time end
  if sp.cost and not self:meets_cost(sp) then return false end
  if not sp.cost then sp.cur_cost = 0 end
  local implicit = gcd <= 0 and cast_time == 0
  if not sp.ignore_haste and not implicit then
    gcd = round_ms(max(0, floor(gcd * P.cast_speed)))
    cast_time = round_ms(floor(cast_time * P.cast_speed * sp.cast_time_multiplier))
    if cast_time < 0 then cast_time = 0 end
  end
  if gcd > 0 and gcd < sp.gcd_min then gcd = sp.gcd_min end
  if gcd > 0 and P.gcd > now then return false end
  if P.hardcast_expires > now then return false end
  sp.cur_cast_time = cast_time
  -- Slam without Improved Slam: no swings until a full swing after the cast ends
  if sp.stops_swings and cast_time > 0 and self.stop_melee_until then self:stop_melee_until(now + cast_time) end
  -- a healer's casts hold its weapon: it swings only between them
  if self.healer and cast_time > 0 and sp.unit == self.P and self.hold_melee_for_cast then self:hold_melee_for_cast(now + cast_time) end
  local effective = max(gcd, cast_time)
  if effective ~= 0 then
    self:set_gcd_timer(P, max(now + effective, P.gcd))
  end
  if cast_time > 0 then
    local expires = now + cast_time
    if not sp.flags.SpellFlagHelpful then
      local leaves = -self:travel_time(sp)
      if expires < leaves then expires = leaves end
    end
    P.hardcast_expires = expires
    P.hardcast_spell = sp
    P.hardcast_target = target
    local ev = self:schedule(expires, PRI_GCD, hardcast_event, P)
    ev.b = ev
    P.hardcast_ev = ev
    return true
  end
  finish_cast(self, sp, target)
  return true
end

---------------------------------------------------------------------------
-- rotation timing
---------------------------------------------------------------------------
local function rotation_event(self, P, ev)
  if P.rotation_ev == ev then P.rotation_ev = nil end
  hardcast_done(self, P)
  if P == self.P then self:do_next_action() else self:pet_next_action(P) end
end

function Fight:set_rotation_timer(P, ready)
  P.rotation_timer = ready
  if P.rotation_ev then P.rotation_ev.dead = true end
  local ev = self:schedule(ready, PRI_GCD, rotation_event, P)
  ev.b = ev
  P.rotation_ev = ev
end

function Fight:set_gcd_timer(P, ready)
  P.gcd = ready
  self:set_rotation_timer(P, ready)
end

function Fight:wait_until(ready)
  if ready < self.now then ready = self.now end
  self:set_rotation_timer(self.P, ready)
end

function Fight:do_next_action()
  if self.now < 0 or self.in_rotation then return end
  local P = self.P
  if P.stride then self:update_position() end
  local dot = P.channeled_dot
  if dot then
    if dot.remaining_ticks == 0 then
      self:deactivate(dot.aura)
      return
    end
    self:interrupt_channel(dot)
    return
  end
  if P.rotation_timer > self.now then return end
  draw_reaction(self)
  self.in_rotation = true
  local rot = self.rotation
  local executed = 0
  while executed < 200 do
    local q = P.queued
    if q and q.after_hardcast and P.hardcast_expires <= self.now and q.fire_at <= self.now + 1 then
      -- the pick goes off first, a major cooldown alone ahead of it
      if not rot:step(self, true) then
        self:cancel_queued(P)
        if self:cast(q.sp, q.target) and P.hardcast_expires <= self.now then self:set_rotation_timer(P, self.now) end
      end
    elseif not rot:step(self) then
      break
    end
    executed = executed + 1
  end
  self.in_rotation = false
  if P.rotation_timer <= self.now then
    -- with nothing to do, wake up when the global cooldown ends (a rotation that walks keeps looking)
    local nxt = self.now + self.reaction
    if not P.moving and not self.rotation_has_move and P.gcd > nxt then nxt = P.gcd end
    self:wait_until(nxt)
  end
end

---------------------------------------------------------------------------
-- major cooldowns (potions, runes, trinkets, class cooldowns set to autocast)
---------------------------------------------------------------------------
local function update_cooldowns(self)
  local list = self.cooldown_order
  for i = 1, #list do list[i].ready_at = self:spell_ready_at(list[i].sp) end
  table.sort(list, function(a, b)
    if a.ready_at ~= b.ready_at then return a.ready_at < b.ready_at end
    if a.priority ~= b.priority then return a.priority > b.priority end
    return a.index < b.index
  end)
  self.cooldowns_dirty = false
end

function Fight:autocast_ready()
  if self.cooldowns_dirty then update_cooldowns(self) end
  local list = self.cooldown_order
  local now = self.now
  local gcd_left = max(0, self.P.gcd - now)
  for i = 1, #list do
    local cd = list[i]
    local sp = cd.sp
    if self:spell_ready(sp) then
      local ok = sp.flags.SpellFlagReactive
      if not ok then
        if cd.explosive then
          local cast = sp.cast_time
          ok = gcd_left > 0 and not (gcd_left < cast and cast <= US)
        else
          ok = gcd_left == 0
        end
      end
      if ok and self:can_cast(sp) then
        local timing = cd.timings and cd.timings[cd.uses + 1]
        local go
        if timing then
          go = now >= timing
        else
          go = ((not sp.activation_allowed) or sp.activation_allowed(self, sp)) and ((not sp.should_activate) or sp.should_activate(self, sp))
        end
        if go then return cd end
      end
    end
  end
  return nil
end

function Fight:autocast(cd)
  local sp = cd.sp
  self:cast(sp, self.T)
  cd.uses = cd.uses + 1
  self.cooldowns_dirty = true
end

---------------------------------------------------------------------------
-- construction
---------------------------------------------------------------------------
local function copy(t)
  local o = {}
  for k, v in pairs(t) do o[k] = v end
  return o
end

local function new_aura(unit, a)
  local aura = {
    label = a.label, unit = unit, duration = a.duration or INF, max_stacks = a.max_stacks or 0,
    start_active = a.active and true or false, active = false, stacks = 0, expires = INF, start = 0,
    procs = 0, uptime = 0, key = key(a.action_id), icd = a.icd and a.icd.duration or nil, icd_timer = a.icd and a.icd.timer,
    tag = a.tag,
  }
  return aura
end

local function build_unit(F, data, is_player)
  local U = { is_player = is_player, level = data.level, auras = {}, aura_list = {}, aura_by_key = {}, data = data }
  for _, a in ipairs(data.auras or {}) do
    local aura = new_aura(U, a)
    U.aura_list[#U.aura_list + 1] = aura
    if not U.auras[aura.label] then U.auras[aura.label] = aura end
    if aura.key and not U.aura_by_key[aura.key] then U.aura_by_key[aura.key] = aura end
  end
  return U
end

local build_spell
E.build_unit = build_unit
function E.build_spell(F, U, s, index) return build_spell(F, U, s, index) end
build_spell = function(F, P, s, index)
  local dc = s.default_cast or {}
  local sp = {
    index = index, unit = P, data = s, key = key(s.action_id), class_spell = s.class_spell, rank = s.rank or 0,
    school = s.school or 0, cast_kind = s.cast_kind or "simple", flags = {},
    bonus_base_damage = s.bonus_base_damage or 0, bonus_coefficient = s.bonus_coefficient or 0,
    bonus_spell_damage = s.bonus_spell_damage or 0,
    bonus_hit_percent = s.bonus_hit_percent or 0, bonus_expertise_percent = s.bonus_expertise_percent or 0,
    crit_multiplier_pct = s.crit_multiplier_pct or 1, cd_multiplier = s.cd_multiplier or 1,
    damage_effect = s.damage_effect, missile_speed = s.missile_speed or 0, ignore_haste = s.ignore_haste,
    gcd_min = dc.gcd_min or 0, max_range = s.max_range or 0, min_range = s.min_range or 0,
    magic_defense = (s.defense_type == "DefenseTypeMagic"), defense_type = s.defense_type,
    proc_mask = {}, tag = s.action_id and s.action_id.tag or 0,
    metrics = { casts = 0, hits = 0, crits = 0, misses = 0, ticks = 0, crit_ticks = 0, damage = 0, crit_damage = 0,
      tick_damage = 0, dodges = 0, parries = 0, glances = 0, blocks = 0 },
    max_charges = s.max_charges or 0,
  }
  for _, f in ipairs(s.flags or {}) do sp.flags[f] = true end
  for _, f in ipairs(s.proc_mask or {}) do sp.proc_mask[f] = true end
  sp.is_mcd = sp.flags.SpellFlagMCD
  local name = SCHOOL_NAME[sp.school]
  if sp.school == 20 then sp.frostfire = true; name = "fire" end
  sp.school_name = name or "none"
  sp.school_stat = SCHOOL_STAT[sp.school_name]
  sp.school_res = SCHOOL_RES[sp.school_name] or nil
  if sp.school_name == "holy" then sp.school_res = false end
  if sp.school_res == false and sp.school_name ~= "holy" then sp.school_res = nil end
  sp.physical = (sp.school % 2 == 1)
  if s.cd then sp.cd = s.cd.timer end
  if s.shared_cd then sp.shared_cd = s.shared_cd.timer end
  -- mutable fields (reset every fight)
  sp.init = {
    bonus_crit_percent = s.bonus_crit_percent or 0,
    damage_multiplier = s.damage_multiplier or 1,
    damage_multiplier_additive = s.damage_multiplier_additive or 1,
    direct_additive = s.direct_damage_multiplier_additive or 0,
    crit_multiplier_additive = s.crit_multiplier_additive or 0,
    cast_time_multiplier = s.cast_time_multiplier or 1,
    cast_time = dc.cast_time or 0, gcd = dc.gcd or 0,
    cd_duration = s.cd and s.cd.duration or 0, shared_cd_duration = s.shared_cd and s.shared_cd.duration or 0,
    threat_multiplier = s.threat_multiplier or 1,
  }
  if s.cost then
    local c = s.cost
    sp.cost = { resource = c.resource, base = c.base_cost or 0, refund = c.refund or 0 }
    sp.cost_init = { flat = c.flat_modifier or 0, percent = c.percent_modifier or 1, additive = c.additive_percent_modifier or 1 }
  end
  if s.dot then
    local d = s.dot
    local unit = (d.unit == "self") and P or F.T
    local aura = unit.auras[d.aura_label] or F:make_aura(unit, d.aura_label, 0, 0, s.action_id)
    local dot = {
      sp = sp, target = unit, aura = aura, base_tick_count = d.base_tick_count, channeled = d.channeled,
      affected_by_cast_speed = d.affected_by_cast_speed,
      affected_by_haste = d.affected_by_cast_speed or d.affected_by_real_haste,
      haste_reduces_duration = d.haste_reduces_duration, base_duration_multiplier = d.base_duration_multiplier or 1,
      base_duration_flat = d.base_duration_flat or 0, bonus_coefficient = d.bonus_coefficient or 0,
      init_tick_length = d.base_tick_length, init_multiplier = d.periodic_damage_multiplier or 1,
      remaining_ticks = 0, ticks_done = 0, snapshot_base = 0, ap_share = 0,
    }
    aura.dot = dot
    aura.on_gain = dot_on_gain
    aura.on_expire = dot_on_expire
    sp.dot = dot
    F.dots[#F.dots + 1] = dot
  end
  return sp
end

function E.new(data, opts)
  opts = opts or {}
  local F = setmetatable({}, Fight)
  F.data = data
  F.opts = opts
  F.heap, F.heap_n, F.seq = {}, 0, 0
  F.hooks = { apply_effects = {}, cast_complete = {}, spell_hit = {}, periodic = {}, reset = {}, execute = {},
    melee_swing = {}, hit_taken = {}, start = {}, begin = {} }
  F.mods, F.dots, F.timers, F.damage_taken_mods = {}, {}, {}, {}
  F.timed = {}
  F.gains = {}
  F.energy_next = INF
  local pd, td = data.player, data.target
  F.T = build_unit(F, td, false)
  F.P = build_unit(F, pd, true)
  local P, T = F.P, F.T
  F.units = { P, T }
  F.target_level = td.level
  F.level_partial_resist = not td.no_level_partial_resist
  F.spell_piercing_rolls = td.spell_piercing_rolls
  F.reaction = pd.reaction or 100000
  F.wowsims_rules = pd.wowsims_rules
  F.reaction_min, F.reaction_max = F.reaction, pd.reaction_max
  F.channel_clip_delay_max = pd.channel_clip_delay_max
  F.channel_clip_delay = pd.channel_clip_delay or 0
  F.encounter = data.encounter
  F.base_stats = pd.stats
  P.distance0 = pd.distance_yards or 0
  -- spells
  F.spells, F.spell_by_key = {}, {}
  for i, s in ipairs(pd.spells) do
    local sp = build_spell(F, P, s, i)
    F.spells[i] = sp
    if sp.key and not F.spell_by_key[sp.key] then F.spell_by_key[sp.key] = sp end
  end
  F.agent = E.agents[pd.class] or {}
  -- class behaviours
  for _, sp in ipairs(F.spells) do
    local b = sp.class_spell and E.behaviors[sp.class_spell]
    if b then
      sp.behavior = b
      sp.apply = b.apply
    end
  end
  F.all_spells = {}
  for i, sp in ipairs(F.spells) do F.all_spells[i] = sp end
  if E.bind_melee then E.bind_melee(F) end
  if E.bind_pets then E.bind_pets(F) end
  if E.bind_tank then E.bind_tank(F, data) end
  if E.bind_heal then E.bind_heal(F, data) end
  -- effects
  F.effects = {}
  F.unbound = {}
  for _, e in ipairs(data.effects or {}) do
    local binder = E.effects[e.kind]
    if binder then
      binder(F, e)
    else
      F.unbound[#F.unbound + 1] = e.kind
    end
  end
  for _, sp in ipairs(F.spells) do
    if sp.behavior and sp.behavior.bind then sp.behavior.bind(F, sp) end
    if sp.dot and not sp.dot.on_tick and sp.behavior then sp.dot.on_tick = sp.behavior.tick end
  end
  -- major cooldowns
  F.cooldowns = {}
  for i, c in ipairs(pd.major_cooldowns or {}) do
    local sp = (c.spell and F.spells[c.spell + 1]) or F.spell_by_key[key(c.action_id)]
    local explosive, survival = false, false
    for _, t in ipairs(c.type or {}) do
      if t == "explosive" then explosive = true end
      if t == "survival" then survival = true end
    end
    -- survival cooldowns wait for low health, which a damage sim never reaches
    if sp and not (survival and not (c.timings and #c.timings > 0)) then
      F.cooldowns[#F.cooldowns + 1] = { sp = sp, priority = c.priority or 0, timings = (c.timings and #c.timings > 0) and c.timings or nil,
        explosive = explosive, index = i, uses = 0 }
    end
  end
  if NS.APL then F.rotation = NS.APL.compile(F, pd.rotation) end
  if F.agent.bind then F.agent.bind(F) end
  F.iterations, F.sum_dps, F.sum_sq, F.sum_duration = 0, 0, 0, 0
  return F
end

function Fight:hook(name, fn)
  local list = self.hooks[name]
  list[#list + 1] = fn
end

function Fight:spell(id)
  return self.spell_by_key[type(id) == "table" and key(id) or id]
end

function Fight:spell_id(n)
  return self.spell_by_key["s" .. n]
end

function Fight:find_aura(id)
  local k = type(id) == "table" and key(id) or id
  return self.P.aura_by_key[k] or self.T.aura_by_key[k]
end

---------------------------------------------------------------------------
-- reset and run
---------------------------------------------------------------------------
local function reset_unit_state(F, U)
  local d = U.data
  local ps = d.pseudo_stats or {}
  U.stats = d.stats
  U.school_bonus_spell_damage = copy(ps.school_bonus_spell_damage or {})
  U.school_damage_taken_multiplier = copy(ps.school_damage_taken_multiplier or {})
  U.school_damage_dealt_multiplier = copy(ps.school_damage_dealt_multiplier or {})
  U.school_bonus_hit_chance = ps.school_bonus_hit_chance or {}
  U.damage_taken_multiplier = ps.damage_taken_multiplier or 1
  U.damage_dealt_multiplier = ps.damage_dealt_multiplier or 1
  U.bonus_spell_damage_taken = ps.bonus_spell_damage_taken or 0
  U.reduced_crit_taken = ps.reduced_crit_taken_percent or 0
  U.crit_damage_multiplier = ps.crit_damage_multiplier or 1
  U.dot_additive = ps.dot_damage_multiplier_additive or 1
  U.spell_cost_percent = ps.spell_cost_percent_modifier or 100
  U.cast_speed = d.cast_speed or 1
  U.spirit_rate_casting = ps.spirit_regen_rate_casting or 0
  U.spirit_regen_multiplier = ps.spirit_regen_multiplier or 1
  U.force_full_spirit = ps.force_full_spirit_regen or false
  U.mana_regen_multiplier = 1
  for _, a in ipairs(U.aura_list) do
    if a.active then
      -- leftover from the previous fight: close it without callbacks
      a.active = false
    end
    a.stacks = 0
    a.expires = INF
    a.fade = -1
  end
end

-- State every acting unit has: the player and any pet.
function E.reset_actor(self, U, d)
  local at = d.attack_table or {}
  U.table_base_spell_miss = at.base_spell_miss_chance or 0
  U.table_bonus_spell_crit = at.bonus_spell_crit_percent or 0
  U.table_crit_multiplier = at.crit_multiplier or 1
  U.table_damage_dealt = at.damage_dealt_multiplier or 1
  U.table_damage_taken = at.damage_taken_multiplier or 1
  U.table_spell_crit_suppression = at.spell_crit_suppression or 0
  U.table_spell_miss_floor = at.spell_miss_floor or 0
  U.mob_type_spell_damage = 0
  U.distance = U.distance0 or 0
  U.moving = false
  U.stride = nil
  U.fsr = -INF
  U.gcd, U.rotation_timer = -INF, -INF
  U.hardcast_expires, U.hardcast_spell, U.hardcast_ev = -INF, nil, nil
  U.rotation_ev, U.queued, U.channeled_dot, U.picking = nil, nil, nil, nil
end

function Fight:reset()
  local data = self.data
  local P, T = self.P, self.T
  local enc = self.encounter
  local duration = enc.duration
  if enc.duration_variation and enc.duration_variation ~= 0 then
    duration = duration + floor(random() * enc.duration_variation * 2) - enc.duration_variation
  end
  if self.opts.duration then duration = self.opts.duration end
  self.duration = duration
  self.heap, self.heap_n, self.seq = {}, 0, 0
  self.timed = {}
  self.min_expire = INF
  self.now = 0
  self.total_damage = 0
  self.in_rotation = false
  self.in_sequence = false
  self.reaction_at = nil
  self.execute_phase = 100
  self.execute_index = 0
  for _, U in ipairs(self.units) do reset_unit_state(self, U) end
  E.reset_actor(self, P, data.player)
  T.bonus_physical_damage_taken = data.melee and data.melee.defender_bonus_physical_damage_taken or 0
  local mana = data.player.mana
  if mana then
    P.max_mana = self.max_mana_override or mana.max
    P.mana = P.max_mana
    P.spirit_regen = mana.spirit_regen_per_second
    P.mp5 = P.stats.MP5
    P.has_mana = true
  else
    P.max_mana, P.mana, P.spirit_regen, P.mp5 = 0, 0, 0, 0
  end
  local timers = self.timers
  for k in pairs(timers) do timers[k] = -INF end
  for _, m in ipairs(self.mods) do m.active = false end
  for _, sp in ipairs(self.all_spells) do
    local init = sp.init
    sp.bonus_crit_percent = init.bonus_crit_percent
    sp.damage_multiplier = init.damage_multiplier
    sp.threat_multiplier = init.threat_multiplier
    sp.damage_multiplier_additive = init.damage_multiplier_additive
    sp.direct_additive = init.direct_additive
    sp.crit_multiplier_additive = init.crit_multiplier_additive
    sp.cast_time_multiplier = init.cast_time_multiplier
    sp.cast_time, sp.gcd = init.cast_time, init.gcd
    sp.cd_duration, sp.shared_cd_duration = init.cd_duration, init.shared_cd_duration
    sp.in_flight, sp.recast_after, sp.casts, sp.cur_cost, sp.cur_cast_time = 0, -INF, 0, 0, 0
    if sp.cd then timers[sp.cd] = -INF end
    if sp.shared_cd then timers[sp.shared_cd] = -INF end
    local c = sp.cost
    if c then
      local ci = sp.cost_init
      c.flat, c.percent, c.additive = ci.flat, ci.percent, ci.additive
    end
    local d = sp.dot
    if d then
      d.base_tick_length = d.init_tick_length
      d.periodic_multiplier = d.init_multiplier
      d.tick_ev = nil
      d.remaining_ticks, d.ticks_done = 0, 0
    end
  end
  for _, c in ipairs(self.cooldowns) do c.uses = 0 end
  self.cooldown_order = {}
  for i, c in ipairs(self.cooldowns) do self.cooldown_order[i] = c end
  self.cooldowns_dirty = true
  self.stat_mask = 0
  if self.reset_melee then self:reset_melee() end
  -- permanent auras
  for _, U in ipairs(self.units) do
    for _, a in ipairs(U.aura_list) do
      if a.start_active then
        a.active = true
        a.start = 0
        a.procs = a.procs + 1
        self.timed[#self.timed + 1] = a
        if a.on_gain then a.on_gain(self, a) end
      end
    end
  end
  local hooks = self.hooks.reset
  for i = 1, #hooks do hooks[i](self) end
  if self.agent.reset then self.agent.reset(self) end
  if self.rotation then self.rotation:reset(self) end
end

local function encounter_start(self)
  if self.start_melee then self:start_melee() end
  local hooks = self.hooks.start
  for i = 1, #hooks do hooks[i](self) end
  local P = self.P
  self:set_gcd_timer(P, max(P.gcd, 0))
  if self.agent.encounter_start then self.agent.encounter_start(self) end
end

function Fight:advance_to(t)
  self.now = t
  if t >= self.energy_next then self:sync_energy(t) end
  local enc = self.encounter
  while t >= self.next_execute do
    self.execute_index = self.execute_index + 1
    local phase = E.EXEC_THRESHOLDS[self.execute_index]
    self.execute_phase = phase
    self.next_execute = self.execute_times[self.execute_index + 1] or INF
    local hooks = self.hooks.execute
    for i = 1, #hooks do hooks[i](self, phase) end
  end
  if t >= self.min_expire then expire_due(self, t) end
end

local EXEC = { "execute_proportion_90", "execute_proportion_45", "execute_proportion_35", "execute_proportion_25", "execute_proportion_20" }
E.EXEC_THRESHOLDS = { 90, 45, 35, 25, 20 }

function Fight:run_one()
  self:reset()
  local enc = self.encounter
  local duration = self.duration
  self.execute_times = {}
  for i, k in ipairs(EXEC) do
    self.execute_times[i] = floor(duration * (1 - (enc[k] or 0)))
  end
  self.next_execute = self.execute_times[1]
  local rot = self.rotation
  local start = 0
  if rot and rot.prepull and #rot.prepull > 0 then
    start = rot.prepull[1].at
    local count = #rot.prepull
    for i, p in ipairs(rot.prepull) do
      self:schedule(p.at, PRI_PREPULL + count - (i - 1), p.fn, p)
    end
    self.now = start
    self:schedule(0, PRI_PREPULL + count + 1, encounter_start)
  else
    self:schedule(0, PRI_PREPULL + 1, encounter_start)
  end
  if self.P.has_mana then self:schedule(start + 2 * US, PRI_REGEN, mana_tick) end
  self.prepull_start = start
  local begin = self.hooks.begin
  for i = 1, #begin do begin[i](self, start) end
  local heap = self.heap
  local steps = 0
  while true do
    local ev = heap[1]
    local next_t = ev and ev.t or INF
    local auto_t = self.auto_min or INF
    -- A fading buff is noticed at the next energy tick, not only at the next cast or swing.
    local tick_t = INF
    local exp_t = self.min_expire
    if exp_t < next_t and exp_t < auto_t and self.energy_next ~= INF then
      tick_t = self.energy_next
      if tick_t < exp_t then
        local dur = self.energy_tick
        tick_t = tick_t + math.ceil((exp_t - tick_t) / dur) * dur
      end
    end
    if tick_t <= next_t and tick_t < auto_t then
      if tick_t > duration then break end
      self:advance_to(tick_t)
    elseif auto_t <= next_t and auto_t ~= INF then
      if auto_t > duration then break end
      if auto_t > self.now then self:advance_to(auto_t) end
      self:advance_autos()
    else
      if not ev or next_t > duration then break end
      heap_pop(self)
      if not ev.dead then
        if next_t > self.now then self:advance_to(next_t) end
        ev.fn(self, ev.a, ev.b, ev.c)
      end
      -- in game the fight runs inside a coroutine and pauses when its slice of the frame is used
      local pause = self.pause
      if pause then
        steps = steps + 1
        if steps >= 48 then steps = 0; pause() end
      end
    end
  end
  -- close out
  self.now = duration
  for _, U in ipairs(self.units) do
    for _, a in ipairs(U.aura_list) do
      if a.active then
        local s = a.start
        if s < 0 then s = 0 end
        a.uptime = a.uptime + (duration - s)
      end
    end
  end
  local dps = self.total_damage / (duration / US)
  self.iterations = self.iterations + 1
  self.sum_dps = self.sum_dps + dps
  self.sum_sq = self.sum_sq + dps * dps
  self.sum_duration = self.sum_duration + duration
  -- tanks and healers have another main number than damage
  if self.finish_measures then
    local main = self:finish_measures(dps, duration)
    if main then return main, duration end
  end
  return dps, duration
end

function Fight:clear_results()
  self.iterations, self.sum_dps, self.sum_sq, self.sum_duration = 0, 0, 0, 0
  for _, sp in ipairs(self.all_spells) do
    for k in pairs(sp.metrics) do sp.metrics[k] = 0 end
  end
  for _, U in ipairs(self.units) do
    for _, a in ipairs(U.aura_list) do a.procs, a.uptime = 0, 0 end
  end
  self.gains = {}
end

function Fight:mean_dps()
  local n = self.iterations
  if n == 0 then return 0, 0 end
  local mean = self.sum_dps / n
  local var = self.sum_sq / n - mean * mean
  return mean, math.sqrt(var > 0 and var or 0)
end

-- stubs replaced by Melee.lua when a build has weapons or pets
function Fight:armor_modifier() return 1 end
function Fight:physical_outcome(sp, res) res.outcome = OUT_HIT; sp.metrics.hits = sp.metrics.hits + 1 end
function Fight:physical_crit_chance() return 0 end
function Fight:ranged_haste() return 1 end
function Fight:dot_attack_power() return 0 end
function Fight:pet_next_action() end
function Fight:update_focus() end
function Fight:spend_focus() end
