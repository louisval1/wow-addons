-- SpecSim: Shaman spells and talents.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX, B = E.effects, E.behaviors
local landed = E.landed
local random = math.random

E.agents.ClassShaman = {
  reset = function(F)
    local s = F.shaman
    if s then s.fire_totem_distance = 0; s.focus_spell = nil; s.focus_time = nil end
  end,
}

local function SH(F)
  local s = F.shaman
  if not s then s = { fire_totem_distance = 0 }; F.shaman = s end
  return s
end

local function tagged(F, sp, tag)
  return F.spell_by_key[sp.key .. ":" .. tag]
end

local function fire_totem_reaches(F, radius)
  return radius == 0 or F.shaman.fire_totem_distance <= radius
end

local function drop_fire_totem(F) F.shaman.fire_totem_distance = F.P.distance end

-- Lightning Bolt and its Overload copy --------------------------------------
local function bolt(F, sp, target)
  F:deal_damage_after_travel(sp, F:calc_damage(sp, target, F:roll_damage_effect(sp)))
end
B.lightning_bolt = { apply = bolt }
B.lightning_bolt_overload = { apply = bolt }

FX.lightning_bolt = function(F, e)
  for _, sp in ipairs(F:spells_with_class({ lightning_bolt = true })) do
    local copy = tagged(F, sp, e.overload_tag)
    if copy then
      sp.before_arrive = function(F2, _, res)
        if landed(res) and F2:proc(e.overload_chance) then F2:cast(copy, res.target) end
      end
    end
  end
end

local MAX_CHAIN_HITS = 3
local function chain(F, sp, target, state, copy)
  local bounce = state.bounce_reduction + state.bounce_bonus
  local n = math.min(MAX_CHAIN_HITS, F.num_targets or 1)
  local results = {}
  for i = 1, n do
    results[i] = F:calc_damage(sp, target, F:roll_damage_effect(sp))
    sp.damage_multiplier = sp.damage_multiplier * bounce
  end
  for i = 1, n do
    local res = results[i]
    if copy and landed(res) and F:proc(state.overload_chance / 3) then F:cast(copy, res.target) end
    F:deal_damage(sp, res, false)
    sp.damage_multiplier = sp.damage_multiplier / bounce
  end
end

FX.chain_lightning = function(F, e)
  SH(F)
  for _, sp in ipairs(F:spells_with_class({ chain_lightning = true })) do
    local copy = tagged(F, sp, e.overload_tag)
    sp.apply = function(F2, s, target) chain(F2, s, target, e, copy) end
    if copy then copy.apply = function(F2, s, target) chain(F2, s, target, e, nil) end end
  end
end

-- Shocks ---------------------------------------------------------------------
local function shock(F, sp, target) F:direct_hit(sp, target) end
B.earth_shock = { apply = shock }
B.frost_shock = { apply = shock }
FX.earth_shock = E.noop
FX.frost_shock = E.noop

B.flame_shock_direct = { apply = function(F, sp, target)
  local res = F:calc_damage(sp, target, F:roll_damage_effect(sp))
  local dot = F.shaman.flame_shock_dot
  if landed(res) and dot then F:cast(dot, target) end
  F:deal_damage(sp, res, false)
end }
B.flame_shock_dot = {
  apply = function(F, sp) F:apply_dot(sp.dot) end,
  tick = function(F, dot) F:snapshot_tick(dot) end,
}
FX.flame_shock = function(F, e)
  local sp = F.spell_by_key["s" .. e.spell_id .. ":1"]
  if sp and sp.dot then
    sp.dot.tick_base = e.tick_base
    sp.dot.tick_can_crit = e.tick_can_crit
    SH(F).flame_shock_dot = sp
  end
end

-- Fire totems ----------------------------------------------------------------
FX.searing_totem = function(F, e)
  local S = SH(F)
  local totem = F.spell_by_key["s" .. e.spell_id]
  local attack = F.spell_by_key["s" .. e.attack_spell_id]
  if not totem or not totem.dot or not attack then return end
  local magma = e.magma_totem_aura and F.P.auras[e.magma_totem_aura]
  local flametongue = e.flametongue_totem_aura and F.P.auras[e.flametongue_totem_aura]
  S.searing = totem
  totem.apply = function(F2, sp)
    if magma then F2:deactivate(magma) end
    F2:deactivate(sp.dot.aura)
    if flametongue then F2:deactivate(flametongue) end
    F2:apply_dot(sp.dot)
    drop_fire_totem(F2)
  end
  totem.dot.on_tick = function(F2, dot)
    if fire_totem_reaches(F2, e.attack_range_yards) then F2:cast(attack, dot.target or F2.T) end
  end
  attack.apply = function(F2, sp, target)
    F2:deal_damage_after_travel(sp, F2:calc_damage(sp, target, e.attack_damage))
  end
end

FX.magma_totem = function(F, e)
  local S = SH(F)
  local totem = F.spell_by_key["s" .. e.spell_id]
  if not totem or not totem.dot then return end
  S.magma = totem
  totem.apply = function(F2, sp)
    local searing = F2.shaman.searing
    F2:deactivate(sp.dot.aura)
    if searing then F2:deactivate(searing.dot.aura) end
    drop_fire_totem(F2)
    F2:apply_dot(sp.dot)
  end
  totem.dot.on_tick = function(F2, dot)
    if fire_totem_reaches(F2, e.radius_yards) then F2:periodic_tick(dot, e.pulse_damage, "tickcrit") end
  end
end

FX.fire_nova = function(F, e)
  SH(F)
  local sp = F.spell_by_key["s" .. e.spell_id]
  if not sp then return end
  sp.apply = function(F2, s, target)
    if fire_totem_reaches(F2, e.radius_yards) then
      F2:deal_damage(s, F2:calc_damage(s, target, e.base_damage), false)
    end
  end
end

-- Shields and party totems -----------------------------------------------------
FX.lightning_shield = function(F, e)
  local aura = F.P.auras[e.aura]
  local sp = F.spell_by_key["s" .. e.spell_id]
  if aura and sp then
    sp.apply = function(F2)
      F2:deactivate(aura)
      F2:activate(aura)
      F2:set_stacks(aura, e.charges)
    end
  end
end

local function party_totem(F, e)
  local aura = F.P.auras[e.aura]
  local sp = F.spell_by_key["s" .. e.spell_id]
  if aura and sp then
    sp.apply = function(F2)
      F2:deactivate(aura)
      F2:activate(aura)
    end
  end
end
FX.grace_of_air_totem = party_totem
FX.mana_spring_totem = party_totem
FX.strength_of_earth_totem = party_totem
FX.windfury_totem_self = FX.windfury_totem_self or E.noop
FX.flametongue_totem = FX.flametongue_totem or E.noop

-- Talents ----------------------------------------------------------------------
FX.elemental_mastery = function(F, e)
  local aura = F.P.auras[e.aura]
  local sp = F.spell_by_key["s" .. e.spell_id]
  if not aura then return end
  if sp then sp.apply = function(F2) F2:activate(aura) end end
  local cast = F:register_mod("cast_time_flat", e.cast_time_delta,
    F:spells_with_class({ lightning_bolt = true, lava_burst = true }))
  local cd = F:register_mod("cooldown_flat", -e.chain_lightning_cooldown,
    F:spells_with_class({ chain_lightning = true }))
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(cast); F2:activate_mod(cd) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(cast); F2:deactivate_mod(cd) end)
end

local FOCUS_CONSUMERS = {
  lightning_bolt = true, chain_lightning = true, lava_burst = true, fire_nova = true,
  flame_shock_direct = true, earth_shock = true, frost_shock = true,
}
local NO_FOCUS = { magma_totem = true, searing_totem = true, flame_shock_dot = true }
local ELEMENTAL = { [4] = true, [8] = true, [16] = true }

FX.elemental_focus = function(F, e)
  local S = SH(F)
  local clear = F.P.auras[e.aura]
  if not clear then return end
  local mod = F:register_mod("power_cost_percent_add", e.cost_percent_add, F:spells_with_class(FOCUS_CONSUMERS))
  F:aura_hook(clear, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(clear, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  F:hook("cast_complete", function(F2, sp)
    local class = sp.class_spell
    if sp.proc_mask.ProcMaskSpellDamage
      and not (e.proc_chance ~= 1 and random() > e.proc_chance)
      and ELEMENTAL[sp.school] and not NO_FOCUS[class] then
      S.focus_spell, S.focus_time = sp, F2.now
      F2:activate(clear)
      F2:set_stacks(clear, e.max_stacks)
    end
    if clear.active and FOCUS_CONSUMERS[class]
      and not (S.focus_spell == sp and S.focus_time == F2.now) then
      F2:remove_stack(clear)
    end
  end)
end
