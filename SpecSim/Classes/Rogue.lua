-- SpecSim: rogue abilities, poisons and talents.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX = E.effects
local US, INF = E.US, E.INF
local random, landed, has_mask = E.random, E.landed, E.has_mask

local function R(F)
  local r = F.rogue
  if not r then
    r = { poison_bonus = 0 }
    F.rogue = r
    F:hook("reset", function(F2) F2.rogue.poison_bonus = 0 end)
  end
  return r
end

local function spell(F, id) return F.spell_by_key["s" .. id] end

local function by_class(F, name)
  for _, sp in ipairs(F.spells) do
    if sp.class_spell == name then return sp end
  end
end

local function has_points(F) return F.P.combo_points > 0 end

-- Spends every combo point; talents may hand some energy or a point back.
local function finish(F)
  local P = F.P
  local points = P.combo_points
  P.combo_points = 0
  local fin = F.rogue.finisher
  if fin then
    if fin.relentless_strikes and F:proc(fin.relentless_strikes_chance_per_point * points) then
      F:add_energy(fin.relentless_strikes_energy)
    end
    if fin.ruthlessness_chance > 0 and F:proc(fin.ruthlessness_chance) then F:add_combo_points(1) end
  end
  return points
end
E.rogue_finish = finish

FX.rogue_finisher = function(F, e) R(F).finisher = e end

local function builder(F, sp, res, points)
  if landed(res) then F:add_combo_points(points or 1) else F:refund(sp) end
  F:deal_damage(sp, res, false)
end

FX.sinister_strike = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  sp.apply = function(F2, s, target)
    builder(F2, s, F2:calc_physical(s, target, e.base_damage + F2:mh_normalized_damage(), "weapon_special"))
  end
end

FX.backstab = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  sp.extra_condition = function(F2) return e.main_hand_dagger and not F2.P.melee.in_front_of_target end
  sp.apply = function(F2, s, target)
    local res = F2:calc_physical(s, target, e.base_damage + F2:mh_normalized_damage(), "weapon_special")
    local points = 1
    if landed(res) and e.extra_combo_point_chance > 0 and F2:proc(e.extra_combo_point_chance) then points = 2 end
    builder(F2, s, res, points)
  end
end

FX.eviscerate = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  sp.extra_condition = has_points
  sp.apply = function(F2, s, target)
    local points = F2.P.combo_points
    local base = F2:whole_roll(e.damage_average, e.damage_variance) + e.combo_point_damage * points
      + e.attack_power_per_combo_point * points * F2:melee_attack_power()
    local res = F2:calc_physical(s, target, base, "special")
    if landed(res) then finish(F2) else F2:refund(s) end
    F2:deal_damage(s, res, false)
  end
end

FX.slice_and_dice = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  local aura = F.P.auras[e.aura]
  if not sp or not aura then return end
  sp.extra_condition = has_points
  sp.apply = function(F2)
    local points = finish(F2)
    F2:deactivate(aura)
    aura.duration = e.durations[points + 1]
    F2:activate(aura)
  end
  F:aura_hook(aura, "on_gain", function(F2) F2:multiply_melee_speed(e.melee_speed_multiplier) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:multiply_melee_speed(1 / e.melee_speed_multiplier) end)
end

FX.blade_flurry = function(F, e)
  local sp = spell(F, e.spell_id)
  local aura = F.P.auras[e.aura]
  if not sp or not aura then return end
  sp.apply = function(F2) F2:activate(aura) end
  F:aura_hook(aura, "on_gain", function(F2) F2:multiply_attack_speed(e.attack_speed_multiplier) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:multiply_attack_speed(1 / e.attack_speed_multiplier) end)
end

FX.shank = function(F, e)
  local r = R(F)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  sp.apply = function(F2, s, target)
    F2:physical_hit(s, target, F2:oh_weapon_damage(), "special_block_crit")
    F2:add_energy(e.energy_gain)
    local venom = r.venom
    if venom then
      F2:deactivate(venom.aura)
      venom.aura.duration = venom.durations[1]
      F2:activate(venom.aura)
    end
  end
end

-- Venom: poisons hit harder and land more often for a few seconds.
FX.venom = function(F, e)
  local r = R(F)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local set = {}
  for _, c in ipairs(e.class_spells or {}) do set[c] = true end
  local mod = F:register_mod("damage_done_flat", e.damage_bonus, F:spells_with_class(set))
  r.venom = { aura = aura, durations = e.durations }
  F:aura_hook(aura, "on_gain", function(F2)
    F2.rogue.poison_bonus = F2.rogue.poison_bonus + e.chance_bonus
    F2:activate_mod(mod)
  end)
  F:aura_hook(aura, "on_expire", function(F2)
    F2.rogue.poison_bonus = F2.rogue.poison_bonus - e.chance_bonus
    F2:deactivate_mod(mod)
  end)
  local sp = spell(F, e.spell_id)
  if sp then
    sp.extra_condition = has_points
    sp.apply = function(F2)
      local points = finish(F2)
      F2:deactivate(aura)
      aura.duration = e.durations[points + 1]
      F2:activate(aura)
    end
  end
end

local function poison_proc(F, e, sp)
  local r = R(F)
  local mask = e.proc_mask
  F:hook("spell_hit", function(F2, hit, res)
    if not landed(res) or not has_mask(hit, mask) then return end
    if random() < e.proc_chance + r.poison_bonus then F2:cast(sp, res.target or F2.T) end
  end)
end

FX.instant_poison = function(F, e)
  local sp = by_class(F, "instant_poison")
  if not sp then return end
  sp.apply = function(F2, s, target)
    local base = F2:roll(e.min_damage, e.max_damage) + e.attack_power_share * F2:melee_attack_power()
    F2:deal_damage(s, F2:calc_damage(s, target, base, "hitcrit"), false)
  end
  poison_proc(F, e, sp)
end

FX.deadly_poison = function(F, e)
  local sp = by_class(F, "deadly_poison")
  if not sp or not sp.dot then return end
  local dot = sp.dot
  dot.on_tick = function(F2, d) F2:snapshot_tick(d, "tickcrit") end
  sp.apply = function(F2, s, target)
    local res = F2:calc_outcome(s, target, "hit")
    F2:deal_damage(s, res, false)
    if not landed(res) then return end
    local aura = dot.aura
    if aura.active then
      F2:activate(aura)
      if aura.stacks < aura.max_stacks then F2:set_stacks(aura, aura.stacks + 1) end
    else
      F2:apply_dot(dot)
      F2:set_stacks(aura, 1)
    end
    local stacks = aura.stacks
    local share = e.attack_power_share * stacks
    local ap = F2:melee_attack_power()
    F2:snapshot_dot(dot, e.tick_damage * stacks + share * ap)
    dot.ap_share = share
    dot.snapshot_ap = share * ap
  end
  poison_proc(F, e, sp)
end

for _, k in ipairs({ "stealth", "ambush", "rupture", "garrote", "kidney_shot", "expose_armor" }) do
  FX[k] = FX[k] or E.noop
end
