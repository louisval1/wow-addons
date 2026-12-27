-- SpecSim: Warlock spells and talents.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX, B = E.effects, E.behaviors
local landed = E.landed
local OUT_CRIT = E.OUT_CRIT
local random = E.random

E.agents.ClassWarlock = {
  reset = function(F)
    local w = F.warlock
    if w then w.curse_slot, w.bane_slot = nil, nil end
  end,
}

local function WL(F)
  local w = F.warlock
  if not w then w = {}; F.warlock = w end
  return w
end

local function take_slot(F, slot, aura)
  local w = F.warlock
  local active = w[slot]
  if active and active ~= aura then F:deactivate(active) end
  w[slot] = aura
end

local function snapshot_tick(F, dot) F:snapshot_tick(dot) end

-- direct spells -----------------------------------------------------------------
local function bolt(F, sp, target)
  F:deal_damage_after_travel(sp, F:calc_damage(sp, target, F:roll_damage_effect(sp)))
end
local function instant(F, sp, target) F:direct_hit(sp, target) end
B.shadow_bolt = { apply = bolt }
B.soul_fire = { apply = bolt }
-- Incinerate hits harder on a target burning with Immolate, read as the cast ends.
B.incinerate = { apply = function(F, sp, target)
  local res = F:calc_damage(sp, target, F:roll_damage_effect(sp))
  local w = F.warlock
  local d = w.immolate_dot
  if d and d.aura.active then F:scale_damage(res, w.incinerate_bonus or 1) end
  F:deal_damage_after_travel(sp, res)
end }
FX.incinerate = function(F, e) WL(F).incinerate_bonus = e.immolate_bonus end
B.shadowburn = { apply = instant }
B.searing_pain = { apply = instant }
for _, k in ipairs({ "shadow_bolt", "soul_fire", "shadowburn", "searing_pain", "hellfire", "rain_of_fire" }) do
  FX[k] = FX[k] or E.noop
end

-- dots ------------------------------------------------------------------------
B.immolate = { apply = function(F, sp, target)
  local res = F:calc_damage(sp, target, F:roll_damage_effect(sp))
  local d = F.warlock.immolate_dot
  if landed(res) and d then F:apply_dot(d) end
  F:deal_damage(sp, res, false)
end }
B.immolate_dot = { tick = snapshot_tick }
FX.immolate = function(F, e)
  local sp = F.spell_by_key["s" .. e.spell_id .. ":1"]
  if sp and sp.dot then
    sp.dot.tick_base, sp.dot.tick_can_crit = e.tick_base, e.tick_can_crit
    WL(F).immolate_dot = sp.dot
  end
end

local function dot_cast(F, sp, target)
  local res = F:calc_outcome(sp, target, "hitnocount")
  if landed(res) then F:apply_dot(sp.dot) end
  F:deal_damage(sp, res, false)
end
B.corruption = { apply = dot_cast, tick = snapshot_tick }
FX.corruption = function(F, e) WL(F); E.set_dot_ticks(F, { e }) end

B.bane_of_doom = {
  apply = function(F, sp, target)
    local res = F:calc_outcome(sp, target, "hitnocount")
    if landed(res) then
      take_slot(F, "bane_slot", sp.dot.aura)
      F:apply_dot(sp.dot)
    end
    F:deal_damage(sp, res, false)
  end,
  tick = snapshot_tick,
}
FX.bane_of_doom = function(F, e) WL(F); E.set_dot_ticks(F, { e }) end

B.siphon_life = { apply = dot_cast, tick = snapshot_tick }
FX.siphon_life = function(F, e) WL(F); E.set_dot_ticks(F, { e }) end

-- Soul Siphon: the channel's ticks gain for each of the warlock's named effects on the target.
local function siphon_tick(F, dot)
  local live = dot.soul_siphon_live
  if live then
    local n = 0
    for _, id in ipairs(live.dot_spells) do
      local sp = F.spell_by_key["s" .. id]
      if sp and sp.dot and sp.dot.aura.active then n = n + 1 end
    end
    dot.tick_scale = 1 + live.per_effect * math.min(n, live.max_effects)
  else
    dot.tick_scale = dot.soul_siphon or 1
  end
  F:snapshot_tick(dot)
end
local function siphon_channel(F, e)
  WL(F)
  E.set_dot_ticks(F, { e })
  local sp = F.spell_by_key["s" .. e.spell_id]
  local dot = sp and sp.dot
  if dot then dot.soul_siphon, dot.soul_siphon_live = e.soul_siphon, e.soul_siphon_live end
  return dot
end
B.drain_life = { apply = dot_cast, tick = siphon_tick }
FX.drain_life = siphon_channel

-- Wrack: while it runs, the half points between the ticks of the warlock's effects on the target tick too, in full.
-- They run after everything else due at the same time, so a channel starting or ending then is settled first.
B.wrack = { apply = dot_cast, tick = siphon_tick }
FX.wrack = function(F, e)
  local wrack = siphon_channel(F, e)
  if not wrack or (e.dot_rate or 1) == 1 then return end
  local dots = {}
  for sp in pairs(E.index_set(F, e.dot_spells)) do
    if sp.dot then dots[#dots + 1] = sp.dot end
  end
  local run = 0   -- counts channels, so a half point left from an earlier one does nothing
  local half_point
  local function queue(F2, dot, points, id)
    local fast = dot.tick_period / e.dot_rate
    -- a point that is one of the effect's own ticks is not a half point
    if points * fast % dot.tick_period == 0 then points = points - 1 end
    if points <= 0 then return end
    local expires = dot.aura.expires
    F2:schedule(expires - points * fast, E.PRI_LOW, half_point, dot, { points = points, expires = expires, id = id })
  end
  half_point = function(F2, dot, p)
    if p.id ~= run or not wrack.aura.active or not dot.aura.active or dot.aura.expires ~= p.expires then return end
    F2:tick_once(dot)
    if wrack.aura.active and dot.aura.active then queue(F2, dot, p.points - 1, p.id) end
  end
  wrack.on_gain = function(F2)
    run = run + 1
    for _, dot in ipairs(dots) do
      if dot.aura.active then
        queue(F2, dot, math.floor((dot.aura.expires - F2.now) / (dot.tick_period / e.dot_rate)), run)
      end
    end
  end
end

-- Bane of Agony starts weak and grows in thirds of its duration.
B.bane_of_agony = {
  apply = function(F, sp, target)
    local res = F:calc_outcome(sp, target, "hitnocount")
    if landed(res) then
      local w, dot = F.warlock, sp.dot
      local aura = dot.aura
      take_slot(F, "bane_slot", aura)
      F:deactivate(aura)
      local amp = 1
      local a = w.amplify
      if a and a.active then
        amp = w.amplify_factor
        F:deactivate(a)
      end
      dot.tick_scale = amp
      dot.ramp_step = w.agony_base * w.agony_share
      dot.tick_base = dot.ramp_step
      F:apply_dot(dot)
      dot.ramp_level = 0
    end
    F:deal_damage(sp, res, false)
  end,
  tick = function(F, dot)
    local aura = dot.aura
    if aura.active then
      local duration = aura.duration
      local elapsed = duration - (aura.expires - F.now)
      local level = 3 * elapsed <= duration and 0 or (3 * elapsed <= 2 * duration and 1 or 2)
      local delta = level - dot.ramp_level
      dot.ramp_level = level
      dot.snapshot_base = dot.snapshot_base + delta * dot.ramp_step
    end
    F:snapshot_tick(dot)
  end,
}
FX.bane_of_agony = function(F, e)
  local w = WL(F)
  w.agony_base, w.agony_share = e.tick_base, e.ramp_share
  if e.amplify then w.amplify_factor = e.amplify end
  local sp = F.spell_by_key["s" .. e.spell_id]
  if sp and sp.dot then sp.dot.tick_can_crit = e.tick_can_crit end
end

FX.amplify_curse = function(F, e)
  local w = WL(F)
  local aura = F.P.auras[e.aura]
  w.amplify = aura
  w.amplify_factor = w.amplify_factor or e.agony_multiplier or e.multiplier or 1
  local sp = e.spell_id and F.spell_by_key["s" .. e.spell_id]
  if sp and aura then sp.apply = function(F2) F2:activate(aura) end end
end
B.amplify_curse = { apply = function(F) local a = F.warlock.amplify; if a then F:activate(a) end end }

-- curses ------------------------------------------------------------------------
local RES = { arcane = "ArcaneResistance", fire = "FireResistance", frost = "FrostResistance",
  nature = "NatureResistance", shadow = "ShadowResistance", holy = "HolyResistance" }

FX.curse_of_the_elements = function(F, e)
  WL(F)
  local aura = F.T.auras[e.aura]
  local sp = F.spell_by_key["s" .. e.spell_id]
  if not aura then return end
  F:aura_hook(aura, "on_gain", function(F2)
    local T = F2.T
    for school, delta in pairs(e.resistance_delta or {}) do
      local k = RES[school]
      T.stats[k] = (T.stats[k] or 0) + delta
    end
    local m = T.school_damage_taken_multiplier
    for school, f in pairs(e.school_damage_taken_multiplier or {}) do m[school] = (m[school] or 1) * f end
  end)
  F:aura_hook(aura, "on_expire", function(F2)
    local T = F2.T
    for school, delta in pairs(e.resistance_delta or {}) do
      local k = RES[school]
      T.stats[k] = (T.stats[k] or 0) - delta
    end
    local m = T.school_damage_taken_multiplier
    for school, f in pairs(e.school_damage_taken_multiplier or {}) do m[school] = (m[school] or 1) / f end
  end)
  if sp then
    sp.apply = function(F2, s, target)
      local res = F2:calc_outcome(s, target, "hitnocount")
      if landed(res) then
        take_slot(F2, "curse_slot", aura)
        if e.blocked then aura.procs = (aura.procs or 0) + 1 else F2:activate(aura) end
      end
      F2:deal_damage(s, res, false)
    end
  end
end

FX.curse_of_recklessness = function(F, e)
  WL(F)
  local aura = F.T.auras[e.aura]
  local sp = F.spell_by_key["s" .. e.spell_id]
  if not aura then return end
  if e.armor_delta ~= 0 then
    F:aura_hook(aura, "on_gain", function(F2) F2:add_target_armor(e.armor_delta) end)
    F:aura_hook(aura, "on_expire", function(F2) F2:add_target_armor(-e.armor_delta) end)
  end
  if sp then
    sp.apply = function(F2, s, target)
      local res = F2:calc_outcome(s, target, "hitnocount")
      if landed(res) then
        take_slot(F2, "curse_slot", aura)
        F2:activate(aura)
      end
      F2:deal_damage(s, res, false)
    end
  end
end

-- utility ---------------------------------------------------------------------------
FX.life_tap = function(F, e)
  WL(F)
  local function health_cost(F2)
    return (e.base_amount + F2.P.stats.Spirit) * e.mana_multiplier
  end
  for _, sp in ipairs(F:spells_with_class({ life_tap = true })) do
    sp.apply = function(F2)
      local mana = health_cost(F2) * (1 + (e.mana_bonus or 0))
      F2:add_mana(mana, sp.key)
      local pet = F2.pets and F2.pets[1]
      if pet and (e.pet_mana_share or 0) > 0 and pet.has_mana then
        local v = pet.mana + mana * e.pet_mana_share
        pet.mana = v < pet.max_mana and v or pet.max_mana
      end
    end
  end
end

FX.death_coil = function(F, e)
  for _, sp in ipairs(F:spells_with_class({ death_coil = true })) do
    sp.apply = function(F2, s, target)
      F2:deal_damage_after_travel(s, F2:calc_damage(s, target, e.base_damage))
    end
  end
end

FX.conflagrate = function(F, e)
  local w = WL(F)
  local sp = F.spell_by_key["s" .. e.spell_id]
  if not sp then return end
  sp.apply = function(F2, s, target)
    F2:direct_hit(s, target)
    local d = F2.warlock.immolate_dot
    if d and d.aura.active and not F2:proc(e.keep_immolate_chance) then F2:deactivate(d.aura) end
  end
end
B.conflagrate = { can_cast = function(F)
  local d = F.warlock.immolate_dot
  return d ~= nil and d.aura.active
end }

-- talents ---------------------------------------------------------------------------
FX.improved_shadow_bolt = function(F, e)
  local aura = F.T.auras[e.aura]
  if not aura then return end
  local triggers = E.index_set(F, e.trigger_spells)
  local mult = e.multiplier
  table.insert(F.damage_taken_mods, function(F2, sp, res)
    if aura.active and sp.school % 64 >= 32 and sp.unit == F2.P then res.damage = res.damage * mult end
  end)
  F:hook("spell_hit", function(F2, sp, res)
    if triggers[sp] and res.outcome == OUT_CRIT then F2:activate(aura) end
  end)
end

FX.shadow_and_flame = function(F, e)
  local P = F.P
  local shadow, fire = P.auras[e.shadow_aura], P.auras[e.fire_aura]
  if not shadow or not fire then return end
  local triggers = E.index_set(F, e.trigger_spells)
  local shadow_spells = E.index_set(F, e.shadow_spells)
  local function wire(aura, school)
    F:aura_hook(aura, "on_gain", function(F2)
      local m = F2.P.school_damage_dealt_multiplier
      m[school] = m[school] * e.multiplier
    end)
    F:aura_hook(aura, "on_expire", function(F2)
      local m = F2.P.school_damage_dealt_multiplier
      m[school] = m[school] / e.multiplier
    end)
  end
  wire(shadow, "shadow")
  wire(fire, "fire")
  F:hook("spell_hit", function(F2, sp, res)
    if not triggers[sp] or not landed(res) then return end
    F2:activate(shadow_spells[sp] and shadow or fire)
  end)
end

-- the demon -------------------------------------------------------------------------
FX.warlock_pet = function(F, e)
  local U = F.pet_by_label and F.pet_by_label[e.pet]
  if not U then return end
  local list = {}
  for i, index in ipairs(e.autocast_spells or {}) do list[i] = U.spells[index + 1] end
  local min_mana, wait = e.min_mana or 0, e.wait or 100000
  U.ai = function(F2, pet)
    for i = 1, #list do
      local sp = list[i]
      if F2:can_cast(sp) and pet.mana > min_mana then
        F2:cast(sp, F2.T)
        return
      end
    end
    F2:set_rotation_timer(pet, F2.now + wait)
  end
end

local function pet_spells(F, class)
  local out = {}
  for _, U in ipairs(F.pets or {}) do
    for _, sp in ipairs(U.spells) do
      if sp.class_spell == class then out[#out + 1] = sp end
    end
  end
  return out
end

FX.lash_of_pain = function(F, e)
  for _, sp in ipairs(pet_spells(F, "succubus_lash_of_pain")) do
    sp.apply = function(F2, s, target)
      F2:deal_damage(s, F2:calc_damage(s, target, e.base_damage), false)
    end
  end
end

FX.firebolt = function(F, e)
  for _, sp in ipairs(pet_spells(F, "imp_firebolt")) do
    sp.apply = function(F2, s, target)
      local base = F2:roll(e.min_damage, e.max_damage)
      F2:deal_damage_after_travel(s, F2:calc_damage(s, target, base))
    end
  end
end

FX.demonic_brand = function(F, e)
  local U = F.pet_by_label and F.pet_by_label[e.pet]
  local brand = F.T.auras[e.target_aura]
  if not U or not brand then return end
  local marker = U.auras[e.marker_aura]
  local spell = U.spells[e.brand_spell + 1]
  local triggers = E.index_set(F, e.trigger_spells)
  local school = e.school_power_stat
  spell.apply = function(F2, s, target)
    local st = F2.P.stats
    local base = F2:roll(e.min_damage, e.max_damage) + e.spell_power_coefficient * ((st.SpellDamage or 0) + (st[school] or 0))
    F2:deal_damage(s, F2:calc_damage(s, target, base, "crit"), false)
  end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit == U then
      if sp == spell or not landed(res) or not brand.active then return end
      F2:remove_stack(brand)
      if marker then F2:set_stacks(marker, brand.stacks) end
      F2:cast(spell, res.target or F2.T)
    elseif triggers[sp] and landed(res) then
      F2:activate(brand)
      F2:set_stacks(brand, e.charges)
      if marker then
        F2:activate(marker)
        F2:set_stacks(marker, e.charges)
      end
    end
  end)
end

FX.decimation = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local triggers = E.index_set(F, e.trigger_spells)
  local damage = F:register_mod("damage_done_flat", e.damage_done_flat, E.index_list(F, e.damage_spells))
  local cast = F:register_mod("cast_time_percent", e.cast_time_percent, E.index_list(F, e.cast_spells))
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(damage); F2:activate_mod(cast) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(damage); F2:deactivate_mod(cast) end)
  F:hook("spell_hit", function(F2, sp, res)
    if triggers[sp] and landed(res) and F2.execute_phase <= e.execute_phase then F2:activate(aura) end
  end)
end

FX.nightfall = function(F, e)
  local trance = F.P.auras[e.aura]
  if not trance then return end
  local triggers = E.index_set(F, e.trigger_spells)
  local consume = E.index_set(F, e.consume_spells)
  local mod = F:register_mod("cast_time_percent", e.cast_time_percent, E.index_list(F, e.modded_spells))
  F:aura_hook(trance, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(trance, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  local function gain(F2) F2:activate(trance) end
  local function used(F2, sp, cast_time)
    if cast_time == 0 then F2:deactivate(trance) end
  end
  F:hook("periodic", function(F2, sp)
    if triggers[sp] and random() <= e.proc_chance then F2:schedule(F2.now + E.BATCH, E.PRI_DOT, gain) end
  end)
  F:hook("cast_complete", function(F2, sp)
    if consume[sp] then F2:schedule(F2.now + E.BATCH, E.PRI_DOT, used, sp, sp.cur_cast_time) end
  end)
end

-- Only matters with a second target.
FX.bane_of_havoc = FX.bane_of_havoc or E.noop
FX.sunder_armor_ramp = FX.sunder_armor_ramp or E.noop
