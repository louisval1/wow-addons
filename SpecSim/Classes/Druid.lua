-- SpecSim: Druid spells and talents.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX, B = E.effects, E.behaviors
local landed = E.landed
local OUT_CRIT = E.OUT_CRIT
local random = math.random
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

for _, k in ipairs({ "starfire", "wrath", "hurricane", "druid_forms" }) do FX[k] = FX[k] or E.noop end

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
      seconds = F2.mh and F2.mh.swing_speed or 0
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
