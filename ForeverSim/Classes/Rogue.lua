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
  local knife = e.boot_knife_aura and F.P.auras[e.boot_knife_aura]
  if knife and (e.boot_knife_chance or 0) > 0 then
    E.discount_aura(F, knife, e.boot_knife_class_spells, e.boot_knife_cost_reduction or 0)
  else
    knife = nil
  end
  sp.apply = function(F2, s, target)
    local res = F2:physical_hit(s, target, F2:oh_weapon_damage(), "special_block_crit")
    F2:add_energy(e.energy_gain)
    if knife and landed(res) and F2:proc(e.boot_knife_chance) then
      F2:add_combo_points(e.boot_knife_combo_points)
      F2:activate(knife)
    end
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
  R(F).deadly_dot = dot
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


local function poisoned(F)
  local r = F.rogue
  local dp = r.deadly_dot
  return (dp and dp.aura.active) or (r.wound_debuff and r.wound_debuff.active) or false
end

-- Mutilate: one roll to connect, then a strike from each dagger that hits harder on a poisoned target.
FX.mutilate = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  local mh, oh = F.spell_by_key["s" .. e.spell_id .. ":1"], F.spell_by_key["s" .. e.spell_id .. ":2"]
  if not sp or not mh or not oh then return end
  sp.extra_condition = function() return e.daggers end
  sp.apply = function(F2, s, target)
    local res = F2:calc_outcome(s, target, "special_hit")
    if landed(res) then
      F2:add_combo_points(e.combo_points)
      F2:cast(mh, target)
      F2:cast(oh, target)
    else
      F2:refund(s)
    end
    F2:deal_damage(s, res, false)
  end
  local function hit(off)
    return function(F2, s, target)
      local base = e.flat_damage + (off and F2:oh_normalized_damage() or F2:mh_normalized_damage())
      local saved = s.damage_multiplier
      if poisoned(F2) then s.damage_multiplier = saved * (1 + e.poison_bonus) end
      local res = F2:calc_physical(s, target, base, "special_block_crit")
      F2:deal_damage(s, res, false)
      s.damage_multiplier = saved
    end
  end
  mh.apply = hit(false)
  oh.apply = hit(true)
  F.rogue.mutilate_oh = oh
end

-- Cold Blood: the next strike is a certain critical hit.
FX.cold_blood = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  local aura = F.P.auras[e.aura]
  if not sp or not aura then return end
  local set, spends = {}, {}
  for _, c in ipairs(e.class_spells or {}) do set[c] = true end
  for _, c in ipairs(e.spend_class_spells or {}) do spends[c] = true end
  local mod = F:register_mod("bonus_crit_percent", e.crit_bonus, F:spells_with_class(set))
  sp.apply = function(F2) F2:activate(aura) end
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  F:hook("spell_hit", function(F2, hit)
    if not aura.active then return end
    if (hit.class_spell and spends[hit.class_spell]) or hit == F2.rogue.mutilate_oh then F2:deactivate(aura) end
  end)
end

-- Talents that react to a hit: Seal Fate, Initiative, Sword Specialization and the like.
FX.rogue_proc = function(F, e)
  R(F)
  local set = E.index_set(F, e.spells)
  local trigger = F.P.auras[e.trigger_aura]
  local aura = e.aura and F.P.auras[e.aura]
  local handler = e.handler
  local function handle(F2)
    if handler == "combo_point" then F2:add_combo_points(1)
    elseif handler == "activate" then if aura then F2:activate(aura) end
    elseif handler == "stack" then if aura then F2:activate(aura); F2:add_stack(aura) end
    elseif handler == "extra_attack" then F2:extra_mh_attacks(1) end
  end
  local outcome = e.outcome
  F:hook(e.periodic and "periodic" or "spell_hit", function(F2, sp, res)
    if not set[sp] then return end
    if outcome == "crit" then
      if res.outcome ~= E.OUT_CRIT then return end
    elseif outcome == "landed" then
      if not landed(res) then return end
    end
    if trigger and not F2:icd_ready(trigger) then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    if trigger then F2:icd_use(trigger) end
    if (e.delay or 0) == 0 then handle(F2) else F2:schedule(F2.now + e.delay, E.PRI_DOT, handle) end
  end)
end


---------------------------------------------------------------------------
-- stealth and openers
---------------------------------------------------------------------------
local BREAKS = { sinister_strike = true, backstab = true, eviscerate = true, blade_flurry = true, adrenaline_rush = true,
  ambush = true, rupture = true, mutilate = true, venom = true, ghostly_strike = true, hemorrhage = true, garrote = true,
  kidney_shot = true, expose_armor = true, shank = true, death_mark = true }

FX.stealth = function(F, e)
  local r = R(F)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  r.stealth = aura
  local sp = spell(F, e.spell_id)
  if sp then
    sp.extra_condition = function(F2) return F2.now < 0 end
    sp.apply = function(F2) F2:activate(aura) end
  end
  local vanish = e.vanish_spell_id and spell(F, e.vanish_spell_id)
  if vanish then
    vanish.apply = function(F2)
      F2:stop_melee()
      F2:activate(aura)
    end
  end
  F:hook("apply_effects", function(F2, s)
    if aura.active and s.class_spell and BREAKS[s.class_spell] then
      F2:deactivate(aura)
      F2:resume_melee()
    end
  end)
end

local function hidden(F, other)
  local st = F.rogue.stealth
  return (st and st.active) or (other and other.active) or false
end

FX.ambush = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  local cut = e.cutthroat_aura and e.cutthroat_aura ~= "" and F.P.auras[e.cutthroat_aura] or nil
  sp.extra_condition = function(F2)
    if not e.main_hand_dagger or F2.P.melee.in_front_of_target then return false end
    return hidden(F2, cut)
  end
  sp.apply = function(F2, s, target)
    if cut then F2:deactivate(cut) end
    local res = F2:physical_hit(s, target, e.base_damage + F2:mh_normalized_damage(), "special_no_avoid")
    if landed(res) then F2:add_combo_points(1) else F2:refund(s) end
  end
end

local function bleed(F, dot, flat, share)
  local ap = F:melee_attack_power()
  F:snapshot_dot(dot, flat + share * ap)
  dot.ap_share = share
  dot.snapshot_ap = share * ap
end

FX.garrote = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  if not sp or not sp.dot then return end
  local dot = sp.dot
  local ghost = e.ghostly_aura and e.ghostly_aura ~= "" and F.P.auras[e.ghostly_aura] or nil
  local kind = e.tick_can_crit and (e.magic and "tickcrit" or "tickphys") or "tick"
  dot.on_tick = function(F2, d) F2:snapshot_tick(d, kind) end
  sp.extra_condition = function(F2)
    if not hidden(F2, ghost) then return false end
    return e.dirty_deeds or not F2.P.melee.in_front_of_target
  end
  sp.apply = function(F2, s, target)
    if ghost then F2:deactivate(ghost) end
    local res = F2:calc_outcome(s, target, "special_no_crit")
    if landed(res) then
      F2:add_combo_points(1)
      F2:apply_dot(dot)
      bleed(F2, dot, e.tick_damage, e.attack_power_share)
    else
      F2:refund(s)
    end
    F2:deal_damage(s, res, false)
  end
end

FX.rupture = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  if not sp or not sp.dot then return end
  local dot = sp.dot
  local kind = e.tick_can_crit and (e.magic and "tickcrit" or "tickphys") or "tick"
  dot.on_tick = function(F2, d) F2:snapshot_tick(d, kind) end
  sp.extra_condition = has_points
  sp.apply = function(F2, s, target)
    local res = F2:calc_outcome(s, target, "special_hit")
    if landed(res) then
      local points = F2.P.combo_points
      dot.base_tick_count = e.base_tick_count + points
      F2:apply_dot(dot)
      bleed(F2, dot, e.tick_damage + e.damage_per_combo_point * points, e.attack_power_shares[points + 1])
      finish(F2)
    else
      F2:refund(s)
    end
    F2:deal_damage(s, res, false)
  end
  local debuff = e.hemorrhage_aura and e.hemorrhage_aura ~= "" and F.T.auras[e.hemorrhage_aura] or nil
  if debuff then
    F.caster_damage_multiplier = function(F2, s)
      if debuff.active and (s.class_spell == "rupture" or (e.hemorrhage_garrote and s.class_spell == "garrote")) then
        return e.hemorrhage_multiplier
      end
      return 1
    end
  end
end

FX.ghostly_strike = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  local dodge, ready = F.P.auras[e.dodge_aura], F.P.auras[e.ready_aura]
  sp.apply = function(F2, s, target)
    local base = e.normalized and F2:mh_normalized_damage() or F2:mh_weapon_damage()
    local res = F2:physical_hit(s, target, base, "weapon_special")
    if dodge then F2:activate(dodge) end
    if ready then F2:activate(ready) end
    if landed(res) then F2:add_combo_points(1) else F2:refund(s) end
  end
end

FX.hemorrhage = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  local debuff = F.T.auras[e.debuff_aura]
  sp.apply = function(F2, s, target)
    local res = F2:physical_hit(s, target, F2:mh_normalized_damage(), "weapon_special")
    if landed(res) then
      F2:add_combo_points(1)
      if debuff then F2:activate(debuff) end
    else
      F2:refund(s)
    end
  end
end

FX.premeditation = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  sp.extra_condition = function(F2) return hidden(F2) end
  sp.apply = function(F2) F2:add_combo_points(e.combo_points) end
end

FX.preparation = function(F, e)
  R(F)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  local vanish = by_class(F, "vanish")
  sp.apply = function(F2)
    for _, i in ipairs(e.reset_spells or {}) do
      local s = F2.spells[i + 1]
      if s and s.cd then F2.timers[s.cd] = -INF end
    end
    F2.cooldowns_dirty = true
  end
  sp.should_activate = function(F2) return vanish ~= nil and vanish.cd ~= nil and F2.timers[vanish.cd] > F2.now end
end

-- Adrenaline Rush: energy comes in twice as fast for fifteen seconds. The tick under way is paid
-- out in part when the speed changes, as the reference does.
FX.adrenaline_rush = function(F, e)
  local sp = spell(F, e.spell_id)
  local aura = F.P.auras[e.aura]
  if not sp or not aura then return end
  local function change_speed(F2, factor)
    local P = F2.P
    if F2.energy_next and F2.energy_tick then
      if F2.energy_next <= F2.now then F2:sync_energy(F2.now) end
      local since = F2.now - (F2.energy_next - F2.energy_tick)
      if since < 0 then since = 0 end
      F2:add_energy(P.energy_per_tick * (P.energy_regen or 1) * since / F2.energy_tick)
      F2.energy_next = F2.now + F2.energy_tick
    end
    P.energy_regen = (P.energy_regen or 1) * factor
  end
  sp.apply = function(F2) F2:activate(aura) end
  sp.should_activate = function(F2) return F2.P.energy <= (e.energy_threshold or 0) end
  F:aura_hook(aura, "on_gain", function(F2) change_speed(F2, e.regen_multiplier) end)
  F:aura_hook(aura, "on_expire", function(F2) change_speed(F2, 1 / e.regen_multiplier) end)
  F:hook("reset", function(F2) F2.P.energy_regen = 1 end)
end

-- Death Mark: stores part of the damage dealt while it is up and releases it when it runs out.
FX.death_mark = function(F, e)
  local r = R(F)
  local sp = spell(F, e.spell_id)
  local aura = F.P.auras[e.aura]
  if not sp or not aura then return end
  local rate = {}
  local A = F.autos
  if A and A.mh then rate[A.mh.sp] = 1 end
  if A and A.oh then rate[A.oh.sp] = 1 end
  for _, pair in ipairs({ { e.stored_class_spells, 1 }, { e.doubled_class_spells, 2 } }) do
    local set = {}
    for _, c in ipairs(pair[1] or {}) do set[c] = true end
    for _, s in ipairs(F.spells) do
      if s.class_spell and set[s.class_spell] and s.school == 1 then rate[s] = pair[2] end
    end
  end
  local mark = { points = 0, stored = 0 }
  F:hook("reset", function() mark.points, mark.stored = 0, 0 end)
  sp.extra_condition = has_points
  sp.apply = function(F2)
    local points = finish(F2)
    F2:deactivate(aura)
    F2:activate(aura)
    mark.points, mark.stored = points, 0
  end
  local function store(F2, s, res)
    if not aura.active or s == sp or not landed(res) then return end
    local share = rate[s]
    if not share then return end
    mark.stored = mark.stored + res.damage * e.stored_per_point * mark.points * e.coup_de_grace * share
  end
  F:hook("spell_hit", store)
  F:hook("periodic", store)
  F:aura_hook(aura, "on_expire", function(F2)
    local points, stored = mark.points, mark.stored
    mark.points, mark.stored = 0, 0
    if not aura.by_duration then return end
    local cap = (e.cap_base + points * (e.cap_per_point + e.attack_power_per_point * F2:melee_attack_power()))
      * (1 + F2:physical_crit_chance(sp)) * e.coup_de_grace * e.cap_multiplier
    local damage = stored < cap and stored or cap
    if damage <= 0 then return end
    F2:deal_damage(sp, { damage = damage, outcome = E.OUT_HIT, sp = sp, target = F2.T, partial = false }, false)
  end)
end

for _, k in ipairs({ "kidney_shot", "expose_armor" }) do
  FX[k] = FX[k] or E.noop
end
