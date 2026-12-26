-- SpecSim: Druid spells and talents.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX, B = E.effects, E.behaviors
local landed = E.landed
local OUT_CRIT = E.OUT_CRIT
local random = E.random
local US, BATCH = E.US, E.BATCH

E.agents.ClassDruid = {}

local function DR(F)
  local d = F.druid
  if not d then d = {}; F.druid = d end
  return d
end

local function snapshot_tick(F, dot) F:snapshot_tick(dot) end

B.starfire = { apply = function(F, sp, target) F:direct_hit(sp, target) end }
B.wrath = { apply = function(F, sp, target)
  F:deal_damage_after_travel(sp, F:calc_damage(sp, target, F:roll_damage_effect(sp)))
end }
B.moonfire = { apply = function(F, sp, target)
  local res = F:calc_damage(sp, target, F:roll_damage_effect(sp))
  local d = F.druid.moonfire_dot
  if landed(res) and d then F:apply_dot(d) end
  F:deal_damage(sp, res, false)
end }
B.moonfire_dot = { apply = function(F, sp) F:apply_dot(sp.dot) end, tick = snapshot_tick }
B.insect_swarm = {
  apply = function(F, sp, target)
    local res = F:calc_outcome(sp, target, "hit")
    if landed(res) then F:apply_dot(sp.dot) end
    F:deal_damage(sp, res, false)
  end,
  tick = snapshot_tick,
}
B.moonkin_form = { apply = function(F) F:activate(F.druid.moonkin) end }
B.innervate = {
  apply = function(F) F:activate(F.druid.innervate) end,
  can_cast = function(F) return not F.druid.innervate.active end,
}
B.faerie_fire = { apply = function(F, sp, target)
  local res = F:calc_outcome(sp, target, "hit")
  F:deal_damage(sp, res, false)
  local ff = F.druid.faerie_fire
  if landed(res) and ff then F:activate(ff) end
end }

for _, k in ipairs({ "starfire", "wrath", "hurricane" }) do FX[k] = FX[k] or E.noop end

FX.moonkin_form = function(F, e) DR(F).moonkin = F.P.auras[e.aura] end

FX.moonfire = function(F, e)
  local sp = F.spell_by_key["s" .. e.rank.spell_id .. ":1"]
  if sp and sp.dot then
    sp.dot.tick_base = e.rank.tick_base
    sp.dot.tick_can_crit = e.rank.tick_can_crit
    DR(F).moonfire_dot = sp.dot
  end
end

FX.insect_swarm = function(F, e)
  E.set_dot_ticks(F, { e.rank })
  local sp = F.spell_by_key["s" .. e.rank.spell_id]
  local debuff = e.debuff_aura and F.T.auras[e.debuff_aura]
  if sp and sp.dot and debuff then
    sp.dot.on_gain = function(F2) F2:activate(debuff) end
    sp.dot.on_expire = function(F2) F2:deactivate(debuff) end
  end
end

FX.innervate = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  DR(F).innervate = aura
  local sp = F.spell_by_key["s" .. e.spell_id]
  if sp then sp.should_activate = function() return false end end
  F:aura_hook(aura, "on_gain", function(F2)
    local P = F2.P
    P.force_full_spirit = true
    P.spirit_regen_multiplier = P.spirit_regen_multiplier * e.spirit_regen_multiplier
  end)
  F:aura_hook(aura, "on_expire", function(F2)
    local P = F2.P
    P.force_full_spirit = false
    P.spirit_regen_multiplier = P.spirit_regen_multiplier / e.spirit_regen_multiplier
  end)
end

FX.faerie_fire = function(F, e)
  local aura = F.T.auras[e.aura]
  if not aura then return end
  DR(F).faerie_fire = aura
  for _, r in ipairs(e.refresh or {}) do if r == "never" then aura.never_refresh = true end end
  if e.armor_reduction and not aura.never_refresh then
    F:aura_hook(aura, "on_gain", function(F2) F2:add_target_armor(e.armor_reduction) end)
    F:aura_hook(aura, "on_expire", function(F2) F2:add_target_armor(-e.armor_reduction) end)
  end
end

FX.natures_grace = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local triggers = E.index_set(F, e.trigger_spells)
  local mod = F:register_mod("global_cooldown_flat", e.gcd_reduction, E.spells_at(F, e.gcd_spells))
  F:aura_hook(aura, "on_gain", function(F2)
    E.multiply_cast_speed(F2, e.haste_multiplier)
    F2:activate_mod(mod)
  end)
  F:aura_hook(aura, "on_expire", function(F2)
    E.multiply_cast_speed(F2, 1 / e.haste_multiplier)
    F2:deactivate_mod(mod)
  end)
  F:hook("spell_hit", function(F2, sp, res)
    if triggers[sp] and res.outcome == OUT_CRIT then F2:activate(aura) end
  end)
end

FX.eclipse = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local mod = F:register_mod("cast_time_flat", e.cast_time_reduction, F:spells_with_class({ starfire = true }))
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  local function bank(F2)
    F2:activate(aura)
    F2:set_stacks(aura, aura.stacks + e.charges_per_wrath)
  end
  F:hook("cast_complete", function(F2, sp)
    local class = sp.class_spell
    if class == "wrath" and not e.bank_on_landed_hit then
      bank(F2)
    elseif class == "starfire" and aura.active then
      F2:remove_stack(aura)
    end
  end)
  F:hook("spell_hit", function(F2, sp, res)
    if e.bank_on_landed_hit and sp.class_spell == "wrath" and landed(res) then bank(F2) end
  end)
end

FX.omen_of_clarity = function(F, e)
  local P = F.P
  local aura, trigger = P.auras[e.aura], P.auras[e.trigger_aura]
  if not aura or not trigger then return end
  local triggers = E.index_set(F, e.trigger_spells)
  local half = E.index_set(F, e.half_chance_spells)
  local cost_set = E.index_set(F, e.cost_spells)
  local costed = {}
  for _, sp in ipairs(E.spells_at(F, e.cost_spells)) do
    if sp.cost then costed[#costed + 1] = sp end
  end
  local mod = F:register_mod("power_cost_percent_add", e.cost_percent_add, costed)
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  local function gain(F2) F2:activate(aura) end
  local timer = trigger.icd_timer or "omen-icd"
  F:hook("spell_hit", function(F2, sp, res)
    if not triggers[sp] or not landed(res) then return end
    if (F2.timers[timer] or -E.INF) > F2.now then return end
    local seconds
    if sp.proc_mask.ProcMaskSpellDamage or sp.proc_mask.ProcMaskSpellHealing then
      local ct = sp.init.cast_time
      seconds = (ct > 0 and ct or e.gcd) / US
    else
      local mh = F2.autos and F2.autos.mh
      seconds = mh and mh.weapon.swing_speed or 0
    end
    local chance = e.ppm * seconds / 60
    if half[sp] then chance = chance * 0.5 end
    local icd = e.icd or 0
    local moonkin = F2.druid and F2.druid.moonkin
    if moonkin and moonkin.active then
      chance = chance * e.moonkin_chance_multiplier
      icd = math.floor(icd * e.moonkin_cooldown_multiplier)
    end
    if not F2:proc(chance) then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    if icd ~= 0 then F2.timers[timer] = F2.now + icd end
    if e.trigger_immediately then gain(F2) else F2:schedule(F2.now + BATCH, E.PRI_GCD, gain) end
  end)
  F:hook("cast_complete", function(F2, sp)
    if aura.active and cost_set[sp] and sp.cost and sp.cost.base > 0 then F2:deactivate(aura) end
  end)
end

-- feral: forms ---------------------------------------------------------------------
local FORM = { humanoid = 1, bear = 2, cat = 4, moonkin = 8, tree = 16 }
local ANY_FORM = 31

local function form_mask(names)
  local m = 0
  for _, n in ipairs(names or {}) do m = m + (FORM[n] or 0) end
  return m
end
local function has(mask, bit) return mask % (bit * 2) >= bit end

local function clear_form(F)
  local d = F.druid
  if d.form == FORM.cat and d.cat and d.cat.active then F:deactivate(d.cat) end
  d.form = FORM.humanoid
end

FX.druid_forms = function(F, e)
  local d = DR(F)
  d.starting_form = form_mask(e.starting_form)
  if d.starting_form == 0 then d.starting_form = FORM.humanoid end
  d.form = d.starting_form
  for _, entry in ipairs(e.spells or {}) do
    local sp = F.spells[entry.spell + 1]
    if sp then
      local mask = form_mask(entry.forms)
      sp.form_mask = mask
      if mask ~= ANY_FORM and not has(mask, FORM.humanoid) then
        local prev = sp.extra_condition
        sp.extra_condition = function(F2, s)
          local form = F2.druid.form
          if not has(mask, form) then return false end
          return (not prev) or prev(F2, s)
        end
      end
    end
  end
  -- a spell the form cannot cast drops the form as the cast starts
  F:hook("apply_effects", function(F2, sp)
    local mask = sp.form_mask
    if mask and has(mask, FORM.humanoid) and not has(mask, F2.druid.form) then clear_form(F2) end
  end)
  F:hook("reset", function(F2) F2.druid.form = F2.druid.starting_form end)
end

FX.cat_form = function(F, e)
  local d = DR(F)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  d.cat = aura
  aura.duration = E.INF
  local breaking = E.index_set(F, e.form_breaking_spells)
  F:aura_hook(aura, "on_gain", function(F2)
    local P = F2.P
    F2.druid.form = FORM.cat
    P.spirit_regen_multiplier = P.spirit_regen_multiplier * e.spirit_regen_multiplier
    F2:set_main_hand(e.cat_weapon)
  end)
  F:aura_hook(aura, "on_expire", function(F2)
    local P = F2.P
    F2.druid.form = FORM.humanoid
    P.spirit_regen_multiplier = P.spirit_regen_multiplier / e.spirit_regen_multiplier
    F2:set_main_hand(e.main_hand)
    local prowl = F2.druid.prowl
    if prowl and prowl.active then F2:deactivate(prowl) end
  end)
  local sp = F.spell_by_key["s" .. e.spell_id]
  if sp then
    sp.apply = function(F2)
      if aura.active then F2:deactivate(aura) end
      F2:activate(aura)
    end
  end
  for b in pairs(breaking) do
    b.activation_allowed = function(F2) return F2.druid.form == FORM.humanoid end
  end
  local prev_after = F.after_apply_effects
  F.after_apply_effects = function(F2, s)
    if prev_after then prev_after(F2, s) end
    if breaking[s] and F2.druid.form ~= FORM.humanoid then clear_form(F2) end
  end
  F:hook("reset", function(F2)
    if aura.active then
      F2.druid.form = FORM.cat
      F2.P.spirit_regen_multiplier = e.initial_spirit_regen_multiplier or 1
    elseif has(F2.druid.starting_form or 0, FORM.cat) then
      F2.druid.form = FORM.humanoid
      F2:activate(aura)
    end
  end)
end

FX.prowl = function(F, e)
  local d = DR(F)
  local aura = F.P.auras[e.aura]
  local sp = F.spell_by_key["s" .. e.spell_id]
  if not aura or not sp then return end
  d.prowl = aura
  sp.extra_condition = function(F2) return F2.now < 0 end
  sp.apply = function(F2)
    local cat = F2.druid.cat
    if cat and F2.druid.form ~= FORM.cat then F2:activate(cat) end
    F2:activate(aura)
  end
  F:aura_hook(aura, "on_expire", function(F2)
    if sp.cd then F2.timers[sp.cd] = F2.now + sp.cd_duration end
  end)
  F:hook("spell_hit", function(F2, s)
    if aura.active and s.unit == F2.P then F2:deactivate(aura) end
  end)
end

-- feral: cat attacks ------------------------------------------------------------------
local function cat_points(F) return F.P.combo_points > 0 end

FX.cat_builders = function(F, e)
  DR(F)
  for _, b in ipairs(e.builders or {}) do
    local sp = F.spells[b.spell + 1]
    if sp then
      local kind, flat = b.kind, b.flat_damage
      local prev = sp.extra_condition
      sp.extra_condition = function(F2, s)
        if prev and not prev(F2, s) then return false end
        local behind = not F2.in_front and not e.cannot_shred
        if kind == "ravage" then
          local prowl = F2.druid.prowl
          return prowl ~= nil and prowl.active and behind
        elseif kind == "shred" then
          return behind
        end
        return true
      end
      sp.apply = function(F2, s, target)
        local res = F2:calc_physical(s, target, flat + F2:mh_weapon_damage(), "weapon_special")
        F2:deal_damage(s, res, false)
        if landed(res) then F2:add_combo_points(1) else F2:refund(s) end
      end
    end
  end
end

FX.ferocious_bite = function(F, e)
  local sp = F.spells[e.spell + 1]
  if not sp then return end
  local prev = sp.extra_condition
  sp.extra_condition = function(F2, s) return ((not prev) or prev(F2, s)) and cat_points(F2) end
  sp.apply = function(F2, s, target)
    local P = F2.P
    local points, energy = P.combo_points, P.energy
    local base = F2:roll_damage_effect(s) + e.damage_per_combo_point * points
      + e.attack_power_per_combo_point * points * F2:melee_attack_power() + e.damage_per_energy * energy
    local res = F2:calc_physical(s, target, base, "weapon_special")
    F2:deal_damage(s, res, false)
    if landed(res) then
      if not e.keeps_energy then F2:spend_energy(energy) end
      P.combo_points = 0
    else
      F2:refund(s)
    end
  end
end

local function cat_bleed(F, dot, flat, share)
  local ap = F:melee_attack_power()
  F:snapshot_dot(dot, flat + share * ap)
  dot.ap_share = share
  dot.snapshot_ap = share * ap
end

FX.rip = function(F, e)
  local sp = F.spells[e.spell + 1]
  if not sp or not sp.dot then return end
  local dot = sp.dot
  local kind = e.tick_can_crit and (e.tick_magic and "tickcrit" or "tickphys") or "tick"
  dot.on_tick = function(F2, d) F2:snapshot_tick(d, kind) end
  local prev = sp.extra_condition
  sp.extra_condition = function(F2, s) return ((not prev) or prev(F2, s)) and cat_points(F2) end
  sp.apply = function(F2, s, target)
    local res = F2:calc_outcome(s, target, "special_hit_quiet")
    if landed(res) then
      local points = F2.P.combo_points
      F2:deactivate(dot.aura)
      F2:apply_dot(dot)
      local share = e.attack_power_share_per_combo_point * math.min(points, e.attack_power_share_max_points)
      cat_bleed(F2, dot, e.tick_base + e.tick_per_combo_point * points, share)
      F2.P.combo_points = 0
    else
      F2:refund(s)
    end
    F2:deal_damage(s, res, false)
  end
end

FX.rake = function(F, e)
  local sp = F.spells[e.spell + 1]
  if not sp or not sp.dot then return end
  local dot = sp.dot
  local kind = e.tick_can_crit and (e.tick_magic and "tickcrit" or "tickphys") or "tick"
  dot.on_tick = function(F2, d) F2:snapshot_tick(d, kind) end
  sp.apply = function(F2, s, target)
    local res = F2:calc_physical(s, target, e.flat_damage + e.attack_power_share * F2:melee_attack_power(), "weapon_special")
    F2:deal_damage(s, res, false)
    if landed(res) then
      F2:add_combo_points(1)
      F2:deactivate(dot.aura)
      F2:apply_dot(dot)
      cat_bleed(F2, dot, e.tick_base, e.attack_power_share)
    else
      F2:refund(s)
    end
  end
end

FX.shifting_power = function(F, e)
  local sp = F.spells[e.spell + 1]
  if not sp then return end
  local prev = sp.extra_condition
  sp.extra_condition = function(F2, s)
    return ((not prev) or prev(F2, s)) and F2.P.energy < F2.P.max_energy
  end
  sp.apply = function(F2) F2:add_energy(e.energy) end
end

FX.blood_frenzy = function(F, e)
  local triggers = E.index_set(F, e.trigger_spells)
  local function gain(F2) F2:add_combo_points(1) end
  F:hook("spell_hit", function(F2, sp, res)
    if not triggers[sp] or res.outcome ~= OUT_CRIT or F2.druid.form ~= FORM.cat then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    if e.trigger_immediately then gain(F2) else F2:schedule(F2.now + BATCH, E.PRI_DOT, gain) end
  end)
end

FX.rend_and_tear = function(F, e)
  local spells = E.index_set(F, e.spells)
  local auras = {}
  for _, i in ipairs(e.bleed_spells or {}) do
    local sp = F.spells[i + 1]
    if sp and sp.dot then auras[#auras + 1] = sp.dot.aura end
  end
  table.insert(F.damage_taken_mods, function(F2, sp, res)
    if not spells[sp] then return end
    for i = 1, #auras do
      if auras[i].active then res.damage = res.damage * e.multiplier; return end
    end
  end)
end

FX.rage_bar = FX.rage_bar or E.noop
FX.aura_should_refresh = FX.aura_should_refresh or E.noop
FX.player_movement = FX.player_movement or E.noop
