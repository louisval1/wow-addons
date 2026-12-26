-- SpecSim: fights where the boss hits back. A tank build's data carries an `enemy` section: the
-- boss's swing and, for every combination of the player's buffs, its chances to miss, be dodged,
-- parried or blocked, to crit or crush, and what armor leaves of the hit. This file swings for
-- the boss, counts the damage taken and counts threat for everything the player does.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local Fight, FX = E.Fight, E.effects
local US, INF = E.US, E.INF
local random, landed = E.random, E.landed
local floor, max = math.floor, math.max
local OUT_MISS, OUT_HIT, OUT_CRIT, OUT_DODGE, OUT_PARRY, OUT_BLOCK =
  E.OUT_MISS, E.OUT_HIT, E.OUT_CRIT, E.OUT_DODGE, E.OUT_PARRY, E.OUT_BLOCK
local OUT_CRUSH = "crush"
E.OUT_CRUSH = OUT_CRUSH

local function find_aura(F, name)
  local unit, label = tostring(name):match("^(%a+):(.+)$")
  if not unit then unit, label = "player", name end
  return (unit == "target" and F.T or F.P).auras[label]
end

-- Stance and cooldown auras multiply threat, damage taken and damage dealt while they are up.
-- The data's starting values already hold the ones that are up at the start.
local function pseudo(F, stat)
  local T = F.tank
  local list = T.pseudo[stat]
  local v = T.base[stat] or 1
  if list then
    for i = 1, #list do
      if list[i].aura.active then v = v * list[i].multiplier end
    end
  end
  return v
end

-- What a block takes off a hit right now (Shield Slam hits for it).
function Fight:block_reduction()
  local T = self.tank
  if not T then return 0 end
  local r = T.rolls[T.index[(self.stat_mask or 0) % #T.index + 1]]
  return r.block_reduction or (r.block_value or 0) * (r.block_value_multiplier or 1)
end

function Fight:threat_multiplier() return pseudo(self, "threat") end

function Fight:add_threat(amount)
  if self.now >= 0 then self.tank.threat = self.tank.threat + amount end
end

-- Called for everything the player lands: damage times the spell's threat factor, plus its flat
-- threat, times the player's own factor.
function Fight:threat_of(sp, res)
  if sp.unit ~= self.P or not landed(res) then return end
  local d = sp.data
  local t = (res.damage * (sp.threat_multiplier or 1) + (sp.flat_threat_bonus or d.flat_threat_bonus or 0)) * pseudo(self, "threat")
  if t ~= 0 then
    sp.metrics.threat = (sp.metrics.threat or 0) + (self.now >= 0 and t or 0)
    self:add_threat(t)
  end
end

local function duration_of(T)
  local v = T.values
  local haste
  if v.attack_speed_multiplier and v.melee_haste_rating_multiplier then
    haste = T.attack_speed * T.melee_speed * v.melee_haste_rating_multiplier
  else
    haste = v.melee_haste_multiplier or 1
  end
  T.haste = haste
  return floor(US * v.swing_speed / haste)
end

local enemy_swing

local function schedule_swing(F, at)
  local T = F.tank
  if T.ev then T.ev.dead = true end
  T.swing_at = at
  T.ev = F:schedule(at, E.PRI_DOT, enemy_swing)
end

-- The boss's swing speed changed (Thunder Clap): what is left of the swing stretches with it.
local function multiply_enemy_speed(F, melee, amount)
  local T = F.tank
  if melee then T.melee_speed = T.melee_speed * amount else T.attack_speed = T.attack_speed * amount end
  local old = T.haste
  T.duration = duration_of(T)
  if T.swing_at and T.swing_at ~= INF then
    local remaining = T.swing_at - F.now
    if remaining > 0 then schedule_swing(F, F.now + floor(remaining * old / T.haste)) end
  end
end
E.multiply_enemy_speed = multiply_enemy_speed

-- A parried attack brings the parrying side's next swing forward.
local function parry_haste_time(swing_at, duration, now)
  local remaining = swing_at - now
  local least = floor(duration * 0.2)
  if remaining <= least then return nil end
  local cut = least * 2
  if remaining - least < cut then cut = remaining - least end
  return swing_at - cut
end

enemy_swing = function(F)
  local T = F.tank
  local v = T.values
  T.ev = nil
  local ap = v.attack_power
  for i = 1, #T.ap_auras do
    if T.ap_auras[i].aura.active then ap = T.ap_auras[i].attack_power break end
  end
  local tbl, index = T.rolls, T.index
  if T.reduced and T.reduced_aura and T.reduced_aura.active then tbl, index = T.reduced, T.reduced_index end
  local r = tbl[index[(F.stat_mask or 0) % #index + 1]]
  local spread = 1 + v.damage_spread * random()
  local damage = (v.base_damage_min * (spread + max(0, ap * v.attack_power_coefficient)) + (v.bonus_damage or 0)) * v.attacker_multiplier
  local after_attacker = damage
  damage = damage * r.armor_multiplier + (r.bonus_damage_taken or 0)
  local taken = r.target_multiplier
  if r.school_damage_taken_multiplier and r.table_damage_taken_multiplier then
    taken = pseudo(F, "damage_taken") * r.school_damage_taken_multiplier * r.table_damage_taken_multiplier
  end
  damage = damage * taken
  local m = T.metrics
  local res = T.result
  res.outcome, res.blocked = OUT_HIT, false
  local roll = random()
  local chance = r.miss_chance
  local factor = 1
  if roll < chance then
    res.outcome, damage = OUT_MISS, 0
    m.misses = m.misses + 1
  else
    chance = chance + r.dodge_chance
    if roll < chance then
      res.outcome, damage = OUT_DODGE, 0
      m.dodges = m.dodges + 1
    else
      chance = chance + r.parry_chance
      if roll < chance then
        res.outcome, damage = OUT_PARRY, 0
        m.parries = m.parries + 1
      else
        chance = chance + r.block_chance
        if roll < chance then
          res.outcome, res.blocked = OUT_BLOCK, true
          m.blocks = m.blocks + 1
          if r.block_value and r.block_value_multiplier then
            damage = damage - r.block_value * r.block_value_multiplier
          else
            damage = damage - r.block_reduction
          end
          if damage < 0 then damage = 0 end
        else
          chance = chance + r.crit_chance
          if roll < chance then
            res.outcome, factor = OUT_CRIT, 2
            m.crits = m.crits + 1
          else
            chance = chance + r.crush_chance
            if roll < chance then
              res.outcome, factor = OUT_CRUSH, 1.5
              m.crushes = m.crushes + 1
            else
              m.hits = m.hits + 1
            end
          end
          damage = damage * factor
        end
      end
    end
  end
  res.pre_armor = after_attacker * taken * factor
  res.blocked_in_full = res.blocked and damage == 0
  res.damage = damage
  res.landed = res.outcome ~= OUT_MISS and res.outcome ~= OUT_DODGE and res.outcome ~= OUT_PARRY
  -- the class may take some of it off (a paladin's blocks, a bear's Barkskin)
  local mods = T.modifiers
  for i = 1, #mods do mods[i](F, res) end
  if res.damage < 0 then res.damage = 0 end
  if F.now >= 0 then
    T.taken = T.taken + res.damage
    m.swings = m.swings + 1
  end
  -- the next swing is set before anything answers this one, so parry haste can move it
  schedule_swing(F, F.now + T.duration)
  if res.landed and not res.blocked_in_full then
    local hooks = F.hooks.hit_taken
    for i = 1, #hooks do hooks[i](F, res.pre_armor, res.outcome == OUT_CRIT, false, res) end
  end
  local struck = T.struck
  for i = 1, #struck do struck[i](F, res) end
  -- the player parried: the player's own main hand swing comes sooner
  if res.outcome == OUT_PARRY and T.player_parry_haste then
    local A = F.autos
    local mh = A and A.mh
    if mh and mh.enabled and mh.swing_at ~= INF then
      local at = parry_haste_time(mh.swing_at, mh.duration, F.now)
      if at then
        mh.swing_at = at
        E.melee_internal.recompute_min(A)
      end
    end
  end
  F:react_to_event()
end

-- Run something every time the boss's swing has been resolved: fn(F, res).
function Fight:on_struck(fn)
  local T = self.tank
  if T then T.struck[#T.struck + 1] = fn end
end

-- Change the damage of the boss's swing before it is counted: fn(F, res).
function Fight:on_damage_taken(fn)
  local T = self.tank
  if T then T.modifiers[#T.modifiers + 1] = fn end
end

-- Called while the fight is built, before the effects are bound.
function E.bind_tank(F, data)
  local v = data.enemy
  if not v then return end
  local T = {
    values = v, rolls = v.rolls, index = v.rolls_index, reduced_index = v.reduced_avoidance_rolls_index,
    reduced = v.reduced_avoidance_rolls and #v.reduced_avoidance_rolls > 0 and v.reduced_avoidance_rolls or nil,
    ap_auras = {}, pseudo = {}, struck = {}, modifiers = {}, result = {},
    threat = 0, taken = 0,
    metrics = { swings = 0, misses = 0, dodges = 0, parries = 0, blocks = 0, crits = 0, crushes = 0, hits = 0 },
  }
  F.tank = T
  for _, name in ipairs(v.changing_auras or {}) do
    if tostring(name):find("Reduced avoidance", 1, true) then T.reduced_aura = find_aura(F, name) end
  end
  for _, x in ipairs(v.attack_power_auras or {}) do
    local aura = F.T.auras[x.aura]
    if aura then T.ap_auras[#T.ap_auras + 1] = { aura = aura, attack_power = x.attack_power } end
  end
  local ps = data.player.pseudo_stats or {}
  T.base = { threat = ps.threat_multiplier or 1, damage_taken = ps.damage_taken_multiplier or 1 }
  T.melee_speed, T.attack_speed = v.melee_speed_multiplier or 1, v.attack_speed_multiplier or 1
  T.duration = duration_of(T)
  F:hook("reset", function(F2)
    local t = F2.tank
    t.threat, t.taken = 0, 0
    if t.base0 then
      for k, x in pairs(t.base0) do t.base[k] = x end
    else
      t.base0 = {}
      for k, x in pairs(t.base) do t.base0[k] = x end
    end
    t.melee_speed, t.attack_speed = v.melee_speed_multiplier or 1, v.attack_speed_multiplier or 1
    t.duration = duration_of(t)
    t.ev, t.swing_at = nil, INF
  end)
  F:hook("begin", function(F2)
    local t = F2.tank
    schedule_swing(F2, floor(random() * t.duration))
  end)
  -- the boss parried: its next swing comes sooner
  F:hook("spell_hit", function(F2, sp, res)
    local t = F2.tank
    if res.outcome ~= OUT_PARRY or not t.enemy_parry_haste or sp.unit ~= F2.P then return end
    if t.swing_at and t.swing_at ~= INF then
      local at = parry_haste_time(t.swing_at, t.duration, F2.now)
      if at then schedule_swing(F2, at) end
    end
  end)
end

-- The fight's numbers for a tank: threat is the main one.
function Fight:finish_measures(dps, duration)
  local T = self.tank
  if not T then return nil end
  local secs = duration / US
  self.measures = { dps = dps, tps = T.threat / secs, dtps = T.taken / secs }
  return self.measures.tps
end

FX.parry_haste = function(F, e)
  local T = F.tank
  if not T then return end
  if e.unit == "target" then T.enemy_parry_haste = true else T.player_parry_haste = true end
end

FX.pseudo_stat_auras = function(F, e)
  local T = F.tank
  if not T then return end
  local start = {}
  for _, x in ipairs(e.auras or {}) do
    local aura = F.P.auras[x.aura]
    if aura then
      local list = T.pseudo[x.stat] or {}
      T.pseudo[x.stat] = list
      list[#list + 1] = { aura = aura, multiplier = x.multiplier }
      -- the starting value holds the auras that are up at the start: take them out of the base
      if aura.start_active then start[x.stat] = (start[x.stat] or 1) * x.multiplier end
    end
  end
  for stat, m in pairs(start) do
    if T.base[stat] and m ~= 0 then T.base[stat] = T.base[stat] / m end
  end
end

-- The raid's Expose Armor lands a few seconds into the fight; until then the boss has more armor.
FX.external_expose_armor = function(F, e)
  local aura = F.T.auras[e.aura]
  local T = F.T
  local after = T.armor0
  if not after then return end
  local function lands(F2)
    if aura then F2:activate(aura) end
    T.armor0 = after
    F2:add_target_armor(0)
  end
  F:hook("begin", function(F2)
    if aura and aura.active then F2:deactivate(aura) end
    T.armor0 = e.armor_before
    F2:add_target_armor(0)
    F2:schedule(e.delay, E.PRI_DOT, lands)
  end)
end

-- Thrown explosives (Dense Dynamite and the like): one roll, a spell hit that can crit.
FX.basic_explosive = function(F, e)
  local sp = F.spell_by_key["i" .. e.item_id]
  if not sp then return end
  sp.apply = function(F2, s, target)
    local base = (e.min_damage + (e.max_damage - e.min_damage) * random()) * (e.aoe_cap_multiplier or 1)
    F2:deal_damage(s, F2:calc_damage(s, target, base, "hitcrit"), false)
  end
end

FX.pushback_trigger = E.noop
FX.chance_of_death = E.noop
