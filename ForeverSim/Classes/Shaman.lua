-- SpecSim: Shaman spells and talents.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX, B = E.effects, E.behaviors
local landed = E.landed
local random = E.random

E.agents.ClassShaman = {
  reset = function(F)
    F.totem_expires = nil
    local s = F.shaman
    if s then s.fire_totem_distance = 0; s.focus_spell = nil; s.focus_time = nil end
  end,
}

local set_totem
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
    set_totem(F2, "Fire", e.duration)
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
    set_totem(F2, "Fire", e.duration)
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

set_totem = function(F, school, duration)
  local t = F.totem_expires
  if not t then t = {}; F.totem_expires = t end
  t[school] = F.now + (duration or 0)
end

local function party_totem(school)
  return function(F, e)
    local aura = F.P.auras[e.aura]
    local sp = F.spell_by_key["s" .. e.spell_id]
    if aura and sp then
      sp.apply = function(F2)
        F2:deactivate(aura)
        F2:activate(aura)
        set_totem(F2, school, e.duration)
      end
    end
  end
end
FX.grace_of_air_totem = party_totem("Air")
FX.mana_spring_totem = party_totem("Water")
FX.strength_of_earth_totem = party_totem("Earth")
-- The shaman's own Windfury Totem. In Forever it is the same aura as the party's totem, so with
-- that one down (the standard raid has it) dropping your own only takes the Air totem's place.
FX.windfury_totem_self = function(F, e)
  local sp = F.spell_by_key["s" .. e.spell_id]
  if not sp then return end
  sp.apply = function(F2) set_totem(F2, "Air", e.duration) end
end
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

-- enhancement ---------------------------------------------------------------------
local landed = E.landed
local OUT_CRIT = E.OUT_CRIT
local random = E.random
local BATCH = E.BATCH

local function is_melee(sp)
  local pm = sp.proc_mask
  return pm.ProcMaskMeleeMHAuto or pm.ProcMaskMeleeOHAuto or pm.ProcMaskMeleeMHSpecial or pm.ProcMaskMeleeOHSpecial
end

FX.blood_fury = FX.temporary_stats
FX.shatter_curse = FX.temporary_stats
FX.rockbiter_weapon = E.noop
FX.rockbiter_threat = E.noop
FX.weapon_sync = E.noop

local SS_BOOSTED = { lightning_bolt = true, chain_lightning = true, earth_shock = true,
  lightning_bolt_overload = true, chain_lightning_overload = true }
local SS_SPENDS = { lightning_bolt = true, chain_lightning = true, lightning_bolt_overload = true,
  chain_lightning_overload = true }

FX.stormstrike = function(F, e)
  local debuff = F.T.auras[e.aura]
  if not debuff then return end
  local main = e.has_main_hand and F.spell_by_key["s" .. e.spell_id .. ":1"]
  local mult = e.damage_multiplier
  for _, sp in ipairs(F:spells_with_class({ stormstrike_cast = true })) do
    sp.extra_condition = function() return e.has_main_hand or e.has_off_hand end
    sp.apply = function(F2, s, target)
      local res = F2:calc_outcome(s, target, "special_hit_quiet")
      F2:deal_damage(s, res, false)
      if landed(res) then
        F2:activate(debuff)
        F2:set_stacks(debuff, debuff.max_stacks)
        if main then F2:cast(main, target) end
      end
    end
  end
  for _, sp in ipairs(F:spells_with_class({ stormstrike_damage = true })) do
    local off = sp.tag == 2
    sp.apply = function(F2, s, target)
      local ap = F2:melee_attack_power(F2.P)
      local base = off and F2:oh_weapon_damage(ap) or F2:mh_weapon_damage(ap)
      F2:deal_damage(s, F2:calc_physical(s, target, base, "special_block_crit"), false)
    end
  end
  F.caster_damage_multiplier = function(F2, sp)
    if debuff.active and SS_BOOSTED[sp.class_spell] then return mult end
    return 1
  end
  F:hook("spell_hit", function(F2, sp, res)
    if debuff.active and SS_SPENDS[sp.class_spell] and landed(res) and res.damage ~= 0 then
      F2:remove_stack(debuff)
    end
  end)
end

FX.flurry = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local speed = e.melee_speed_multiplier
  F:aura_hook(aura, "on_gain", function(F2) F2:multiply_melee_speed(speed) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:multiply_melee_speed(1 / speed) end)
  SH(F)
  for _, k in ipairs({ "oOtherActionAttack:25584", "oOtherActionAttack:10610" }) do
    local sp = F.spell_by_key[k]
    if sp then sp.windfury_totem_strike = true end
  end
  F:hook("reset", function(F2) F2.shaman.flurry_icd = -E.INF end)
  local function handle(F2, sp, crit)
    if crit then
      F2:activate(aura)
      F2:set_stacks(aura, aura.max_stacks)
      return
    end
    if e.totem_strike_spends_none and sp.windfury_totem_strike then return end
    local white = sp.proc_mask.ProcMaskMeleeMHAuto or sp.proc_mask.ProcMaskMeleeOHAuto
    local s = F2.shaman
    if aura.active and white and s.flurry_icd <= F2.now then
      s.flurry_icd = F2.now + e.charge_icd
      F2:remove_stack(aura)
    end
  end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit == F2.P and is_melee(sp) and (e.can_proc_from_procs or not sp.flags.SpellFlagProc) then
      F2:schedule(F2.now + BATCH, E.PRI_DOT, handle, sp, res.outcome == OUT_CRIT)
    end
  end)
end

FX.rage_of_the_farseer = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local speed = e.melee_speed_multiplier
  F:aura_hook(aura, "on_gain", function(F2) F2:multiply_melee_speed(speed) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:multiply_melee_speed(1 / speed) end)
  local sp = F.spell_by_key["s" .. e.spell_id]
  if sp and not sp.apply then sp.apply = function(F2) F2:activate(aura) end end
end

FX.maelstrom_weapon = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local bolts = F:spells_with_class({ lightning_bolt = true })
  local cast = F:register_mod("cast_time_percent", 0, bolts)
  local cost = F:register_mod("power_cost_percent_add", 0, bolts)
  local damage = (e.damage_per_stack or 0) ~= 0 and F:register_mod("damage_done_percent", 0, bolts)
  local chances = {}
  for _, c in ipairs(e.chances or {}) do
    local sp = F.spells[c.spell + 1]
    if sp then chances[sp] = c.chance end
  end
  F:aura_hook(aura, "on_stacks", function(F2, a, old, new)
    local v = e.per_stack * new
    F2:update_mod(cast, v); F2:update_mod(cost, v)
    F2:activate_mod(cast); F2:activate_mod(cost)
    if damage then F2:update_mod(damage, e.damage_per_stack * new); F2:activate_mod(damage) end
  end)
  F:aura_hook(aura, "on_expire", function(F2)
    F2:deactivate_mod(cast); F2:deactivate_mod(cost)
    if damage then F2:deactivate_mod(damage) end
  end)
  local function grant(F2) F2:activate(aura); F2:add_stack(aura) end
  F:hook("spell_hit", function(F2, sp, res)
    local chance = chances[sp]
    if chance and landed(res) and F2:proc(chance) then F2:schedule(F2.now + BATCH, E.PRI_DOT, grant) end
  end)
  F:hook("cast_complete", function(F2, sp)
    if aura.active and sp.class_spell == "lightning_bolt" then F2:deactivate(aura) end
  end)
end

FX.elemental_devastation = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local melee = {}
  for _, sp in ipairs(F.spells) do
    if is_melee(sp) and not sp.flags.SpellFlagNoSpellMods then melee[#melee + 1] = sp end
  end
  local mod = F:register_mod("bonus_crit_percent", e.melee_crit, melee)
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  local excluded = {}
  for _, k in ipairs(e.excluded_class_spells or {}) do excluded[k] = true end
  local function grant(F2) F2:activate(aura) end
  F:hook("spell_hit", function(F2, sp, res)
    if res.outcome == OUT_CRIT and sp.proc_mask.ProcMaskSpellDamage and not excluded[sp.class_spell]
      and (e.can_proc_from_procs or not sp.flags.SpellFlagProc) then
      F2:schedule(F2.now + BATCH, E.PRI_DOT, grant)
    end
  end)
end

FX.improved_stormstrike = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local rate = e.spirit_regen_rate_casting or 0
  F:aura_hook(aura, "on_gain", function(F2) F2.P.spirit_rate_casting = F2.P.spirit_rate_casting + rate end)
  F:aura_hook(aura, "on_expire", function(F2) F2.P.spirit_rate_casting = F2.P.spirit_rate_casting - rate end)
  local function grant(F2) F2:activate(aura) end
  F:hook("cast_complete", function(F2, sp)
    if sp.class_spell == "stormstrike_cast" and (e.proc_chance == 1 or random() <= e.proc_chance) then
      F2:schedule(F2.now + BATCH, E.PRI_DOT, grant)
    end
  end)
end

-- Windfury Weapon: a chance on a landed weapon hit, with its own cooldown, for two extra
-- strikes with the hand that procced it, each with the rank's attack power added.
FX.windfury_weapon = function(F, e)
  local trigger = F.P.auras[e.trigger_aura]
  local mh, oh = F.spells[e.main_hand_attack + 1], F.spells[e.off_hand_attack + 1]
  if not trigger or not mh then return end
  local bonus = e.attack_power or 0
  local function strike(main)
    return function(F2, sp, target)
      local ap = F2:melee_attack_power(sp.unit) + bonus
      local base = main and F2:mh_weapon_damage(ap) or F2:oh_weapon_damage(ap)
      F2:deal_damage(sp, F2:calc_physical(sp, target, base, "special"), false)
    end
  end
  mh.apply = strike(true)
  if oh then oh.apply = strike(false) end
  local chance, main = {}, E.index_set(F, e.main_hand_spells)
  for _, c in ipairs(e.chances or {}) do chance[F.spells[c.spell + 1]] = c.chance end
  local set = E.index_set(F, e.trigger_spells)
  F:hook("spell_hit", function(F2, sp, res)
    if not set[sp] or not trigger.active then return end
    if not landed(res) then return end
    if not F2:icd_ready(trigger) then return end
    local c = chance[sp]
    if not c or (c ~= 1 and random() > c) then return end
    F2:icd_use(trigger)
    local attack = main[sp] and mh or oh or mh
    local target = res.target or F2.T
    F2:cast(attack, target)
    F2:cast(attack, target)
  end)
end
