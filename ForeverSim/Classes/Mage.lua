-- SpecSim: Mage spells and talents.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX, B = E.effects, E.behaviors
local US, INF = E.US, E.INF
local landed = E.landed
local OUT_CRIT = E.OUT_CRIT
local random = E.random
local min = math.min

local function set(list)
  local s = {}
  for _, v in ipairs(list) do s[v] = true end
  return s
end

local DAMAGING = set { "arcane_blast", "arcane_explosion", "arcane_missiles_tick", "blizzard", "fire_blast", "fireball",
  "flamestrike", "frostbolt", "ice_lance", "pyroblast", "pyroblast_dot", "scorch", "blast_wave", "cone_of_cold",
  "frost_nova", "frostfire_bolt", "arcane_wrath", "frost_blast" }
local ALL = set { "arcane_blast", "arcane_explosion", "arcane_power", "arcane_missiles_cast", "arcane_missiles_tick",
  "blast_wave", "blizzard", "cold_snap", "cone_of_cold", "evocation", "fire_blast", "fireball", "flamestrike",
  "flamestrike_dot", "frost_armor", "frostbolt", "frost_nova", "ice_barrier", "ice_block", "ice_lance", "ignite",
  "mage_armor", "mana_gems", "molten_armor", "presence_of_mind", "pyroblast", "pyroblast_dot", "scorch", "mana_gem",
  "combustion", "improved_blizzard", "frostfire_bolt", "arcane_wrath", "frost_blast" }
local INSTANT = set { "arcane_missiles_cast", "arcane_missiles_tick", "fire_blast", "arcane_explosion", "pyroblast_dot",
  "combustion", "cone_of_cold", "ice_lance", "mana_gems", "presence_of_mind" }

local function except(a, b)
  local s = {}
  for k in pairs(a) do if not b[k] then s[k] = true end end
  return s
end

E.agents.ClassMage = {
  reset = function(F)
    local M = F.mage
    if not M then return end
    M.launcher = nil
    M.wave = nil
    M.combustion_crits = 0
    if M.gems then for i = 1, #M.gems do M.gems[i].used = false end end
  end,
  bind = function(F)
    F.mage = F.mage or {}
  end,
}

local function M(F)
  local m = F.mage
  if not m then m = {}; F.mage = m end
  return m
end

---------------------------------------------------------------------------
-- spells
---------------------------------------------------------------------------
local function launch_fingers(F, sp, res)
  local m = F.mage
  local fof = m and m.fof
  if not fof or F.wowsims_rules then return end   -- WoWSims rolls as the bolt lands
  if landed(res) and F:proc(fof.chance) then
    m.launcher = sp
    F:activate(fof.aura)
    F:set_stacks(fof.aura, fof.aura.max_stacks)
  end
end

local function bolt(F, sp, target)
  local res = F:calc_damage(sp, target, F:roll_damage_effect(sp))
  launch_fingers(F, sp, res)
  F:deal_damage_after_travel(sp, res)
end
B.frostbolt = { apply = bolt }
B.frost_blast = { apply = bolt }

local function snapshot_tick(F, dot) F:snapshot_tick(dot) end

local function dot_bolt(fingers)
  return {
    apply = function(F, sp, target)
      local res = F:calc_damage(sp, target, F:roll_damage_effect(sp))
      if fingers then launch_fingers(F, sp, res) end
      F:deal_damage_after_travel(sp, res, sp.dot)
    end,
    tick = snapshot_tick,
  }
end
B.fireball = dot_bolt(false)
B.pyroblast = dot_bolt(false)
B.frostfire_bolt = dot_bolt(true)

B.fire_blast = { apply = function(F, sp, target)
  F:deal_damage(sp, F:calc_damage(sp, target, F:roll_damage_effect(sp)), false)
end }

B.scorch = { apply = function(F, sp, target)
  local res = F:calc_damage(sp, target, F:roll_damage_effect(sp))
  F:deal_damage(sp, res, false)
  local imp = F.mage and F.mage.improved_scorch
  if imp and landed(res) and F:proc(imp.chance) then
    F:activate(imp.aura)
    F:add_stack(imp.aura)
  end
end }

B.ice_lance = { apply = function(F, sp, target)
  local m = F.mage
  local res = F:calc_damage(sp, target, F:roll_damage_effect(sp))
  local frozen = m.fof and m.fof.aura.active
  if frozen then
    local wc = m.winters_chill
    if wc and wc.consumes and landed(res) then wc.roll(F) end
    if m.ice_lance_multiplier then F:scale_damage(res, m.ice_lance_multiplier) end
  end
  F:deal_damage_after_travel(sp, res)
end }

local function area_hit(F, sp, target)
  local base = F:roll_damage_effect(sp)
  if sp.class_spell == "cone_of_cold" then
    local wc = F.mage and F.mage.winters_chill
    if wc and wc.aura.active then
      local share = wc.spell_power_per_stack * wc.aura.stacks
      if share > 0 then base = base + share * F:bonus_damage(sp, target) end
    end
  end
  local res = F:calc_damage(sp, target, base)
  F:deal_damage(sp, res, false)
  if F.wowsims_rules and sp.class_spell == "cone_of_cold" and landed(res) then
    local wc = F.mage and F.mage.winters_chill
    if wc and wc.consumes then F:deactivate(wc.aura) end
  end
end
B.arcane_explosion = { apply = area_hit }
B.cone_of_cold = { apply = area_hit }
B.frost_nova = { apply = area_hit }
B.blast_wave = { apply = area_hit }

local function add_charge(F)
  local aura = F.mage.arcane_charges
  if aura then
    if not aura.active then F:activate(aura) end
    F:add_stack(aura)
  end
end

B.arcane_blast = { apply = function(F, sp, target)
  if F.wowsims_rules then   -- the charge comes before the damage
    add_charge(F)
    F:deal_damage(sp, F:calc_damage(sp, target, F:roll_damage_effect(sp)), false)
    return
  end
  F:deal_damage(sp, F:calc_damage(sp, target, F:roll_damage_effect(sp)), false)
  add_charge(F)
end }

B.arcane_wrath = { apply = function(F, sp, target)
  local w = F.mage.arcane_wrath
  local base = F:roll_damage_effect(sp)
  if w then base = base + w.coefficient * w.mana_share * F.P.max_mana end
  F:deal_damage_after_travel(sp, F:calc_damage(sp, target, base))
end }

B.arcane_missiles_cast = {
  apply = function(F, sp)
    local ac = F.mage.concentration
    if ac and ac.missiles then
      ac.missile_share = 1 / (1 + math.max(0, sp.dot.base_tick_count))
      ac.roll(F, ac.missile_share)
    end
    F:apply_dot(sp.dot)
  end,
  tick = function(F, dot)
    local missile = dot.sp.missile
    if missile then F:cast(missile, dot.target) end
  end,
}

B.arcane_missiles_tick = { apply = function(F, sp, target)
  local res = F:calc_damage(sp, target, F:roll_damage_effect(sp))
  local use = F.wowsims_rules and F.mage.missile_uses_charge
  if use and landed(res) then use(F) end
  F:deal_damage_after_travel(sp, res)
end }

B.ignite = {
  apply = function(F, sp) F:apply_dot(sp.dot) end,
  tick = function(F, dot) F:periodic_tick(dot, dot.snapshot_base) end,
}

-- The scroll thrown while the global cooldown runs: its damage takes nothing from the mage's own bonuses.
B.scroll_blast = { apply = function(F, sp, target)
  F:deal_damage_after_travel(sp, F:calc_internal(sp, target, F:roll_damage_effect(sp), 1, "hitcrit"))
end }

-- Blink carries the mage toward the target over the spell's duration.
local function blink_step(F, from, to, start, length)
  local share = min(1, (F.now - start) / length)
  F.P.distance = from + (to - from) * share
  F.P.moving = share < 1
  if share < 1 then F:schedule(F.now + length / 10, E.PRI_AUTO, function(F2) blink_step(F2, from, to, start, length) end) end
end
B.blink = { apply = function(F, sp)
  local blink = F.mage.blink
  if not blink then return end
  F:activate(blink.aura)
  blink_step(F, F.P.distance, math.abs(F.P.distance - blink.yards), F.now, blink.aura.duration)
end }

B.cold_snap = { apply = function(F)
  for _, sp in ipairs(F.spells) do
    if sp.school % 32 >= 16 and sp.cd then F.timers[sp.cd] = -INF end
  end
  F.cooldowns_dirty = true
end }

B.evocation = {
  apply = function(F, sp) F:apply_dot(sp.dot) end,
  should_activate = function() return false end,
}

B.arcane_power = { apply = function(F) F:activate(F.mage.arcane_power) end }

B.presence_of_mind = {
  apply = function(F) F:activate(F.mage.pom) end,
  can_cast = function(F) return F.P.gcd <= F.now end,
}

B.combustion = {
  apply = function(F)
    local aura = F.mage.combustion
    F:activate(aura)
    F:add_stack(aura)
  end,
  can_cast = function(F) return not F.mage.combustion.active end,
}

B.ice_barrier = { apply = function(F)
  local ib = F.mage.ice_barrier
  if ib then
    F:activate(ib.shield)
    F:activate(ib.frigid)
  end
end }

B.mana_gem = {
  apply = function(F, sp)
    local g = sp.gem
    if g then
      F:add_mana(g.mana, sp.key)
      g.used = true
    end
  end,
  can_cast = function(F, sp) return sp.gem and not sp.gem.used end,
}

---------------------------------------------------------------------------
-- talents and effects
---------------------------------------------------------------------------
for _, k in ipairs({ "frostbolt", "fire_blast", "scorch", "arcane_explosion", "cone_of_cold", "frost_nova",
  "flamestrike", "blizzard" }) do
  FX[k] = FX[k] or E.noop
end

FX.scorch = function(F, e)
  local imp = e.improved_scorch
  if not imp then return end
  local m = M(F)
  local aura = F.T.auras[imp.aura] or F.P.auras[imp.aura]
  if not aura then return end
  local mod = F:register_mod("damage_done_percent", 0, F:spells_with_class(ALL, 4))
  m.improved_scorch = { aura = aura, chance = imp.proc_chance }
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  F:aura_hook(aura, "on_stacks", function(F2, a, old, new) F2:update_mod(mod, imp.damage_per_stack * new) end)
end

local function set_dot_ticks(F, ranks)
  for _, r in ipairs(ranks) do
    local sp = F.spell_by_key["s" .. r.spell_id]
    if sp and sp.dot then
      sp.dot.tick_base = r.tick_base
      sp.dot.tick_can_crit = r.tick_can_crit
    end
  end
end
FX.fireball = function(F, e) set_dot_ticks(F, e.ranks) end
FX.frostfire_bolt = function(F, e) set_dot_ticks(F, e.ranks) end
FX.pyroblast = function(F, e) set_dot_ticks(F, { e }) end

FX.arcane_missiles = function(F, e)
  for _, r in ipairs(e.ranks) do
    local channel, missile = F.spell_by_key["s" .. r.channel_spell_id], F.spell_by_key["s" .. r.tick_spell_id]
    if channel and missile then channel.missile = missile end
  end
end

FX.ice_lance = function(F, e) M(F).ice_lance_multiplier = e.frozen_multiplier end
FX.cold_snap = E.noop
FX.blink = function(F, e) M(F).blink = { aura = F.P.auras[e.aura], yards = e.yards } end
FX.arcane_wrath = function(F, e) M(F).arcane_wrath = e end

FX.mana_gems = function(F, e)
  local m = M(F)
  m.gems = {}
  for i, g in ipairs(e.gems) do
    local gem = { mana = g.mana, used = false, index = i }
    m.gems[i] = gem
    local sp = F.spell_by_key["i" .. g.item_id]
    if sp then
      sp.gem = gem
      sp.should_activate = function(F2)
        for j = i + 1, #m.gems do
          if not m.gems[j].used then return false end
        end
        local P = F2.P
        return P.max_mana - (P.mana + F2:regen_casting() * e.regen_window_seconds) >= g.mana
      end
    end
  end
end

FX.evocation = function(F, e)
  local regen = F.P.auras[e.regen_aura]
  local sp = F.spell_by_key["s" .. e.spell_id]
  if not regen or not sp or not sp.dot then return end
  sp.should_activate = function() return false end
  sp.dot.on_gain = function(F2) F2:activate(regen) end
  sp.dot.on_expire = function(F2) F2:deactivate(regen) end
  F:aura_hook(regen, "on_gain", function(F2)
    local P = F2.P
    P.spirit_regen_multiplier = P.spirit_regen_multiplier + e.regen_multiplier
    P.force_full_spirit = true
  end)
  F:aura_hook(regen, "on_expire", function(F2)
    local P = F2.P
    P.spirit_regen_multiplier = P.spirit_regen_multiplier - e.regen_multiplier
    P.force_full_spirit = false
  end)
end

FX.arcane_concentration = function(F, e)
  local m = M(F)
  local P = F.P
  local cc, trigger = P.auras[e.aura], P.auras[e.trigger_aura]
  if not cc or not trigger then return end
  local barrage = e.missiles and P.auras["Missile Barrage"] or nil
  local ac = { missiles = e.missiles, missile_share = 1 }
  m.concentration = ac
  F:aura_hook(cc, "on_gain", function(F2) F2.P.spell_cost_percent = F2.P.spell_cost_percent - 100 end)
  F:aura_hook(cc, "on_expire", function(F2) F2.P.spell_cost_percent = F2.P.spell_cost_percent + 100 end)
  if F.wowsims_rules then
    -- used by the next spell with a cost, whenever the buff came up; the buff comes a spell batch
    -- after the hit; a spell rolls once at one instant
    F:hook("apply_effects", function(F2, sp)
      if not cc.active or not sp.class_spell or not sp.cost or sp.cost.base == 0 then return end
      if sp.class_spell == "arcane_missiles_cast" and barrage and barrage.active then return end
      F2:deactivate(cc)
    end)
    local rolled, rolled_at
    ac.roll = function(F2, share, sp)
      if not F2:icd_ready(trigger) or (sp and sp == rolled and rolled_at == F2.now) then return end
      rolled, rolled_at = sp, F2.now
      if not F2:proc(e.proc_chance * share) then return end
      F2:icd_use(trigger)
      F2:schedule(F2.now + E.BATCH, E.PRI_DOT, function(F3) F3:activate(cc) end)
    end
    F:hook("reset", function() rolled = nil end)
    F:hook("spell_hit", function(F2, sp, res)
      local class = sp.class_spell
      if not class or not DAMAGING[class] or sp.flags.SpellFlagProc or not landed(res) then return end
      if class == "arcane_missiles_tick" then
        if e.missiles then ac.roll(F2, ac.missile_share, sp) end
      else
        ac.roll(F2, 1, sp)
      end
    end)
    return
  end
  local function spend(F2, sp)
    if not cc.active then return end
    if cc.expires - F2.now == cc.duration then return end
    if not sp.class_spell or not sp.cost or sp.cost.base == 0 then return end
    if sp.class_spell == "arcane_missiles_cast" and barrage and barrage.active then return end
    F2:deactivate(cc)
  end
  F:hook("cast_complete", spend)
  F:hook("apply_effects", spend)
  ac.roll = function(F2, share)
    if not F2:icd_ready(trigger) then return end
    local chance = e.proc_chance * share
    if chance ~= 1 and random() > chance then return end
    F2:icd_use(trigger)
    F2:activate(cc)
  end
  F:hook("spell_hit", function(F2, sp, res)
    local class = sp.class_spell
    if not class or not DAMAGING[class] or sp.flags.SpellFlagProc or not landed(res) then return end
    if class == "arcane_missiles_tick" then
      if not e.missiles then return end
      ac.roll(F2, ac.missile_share)
    else
      ac.roll(F2, 1)
    end
  end)
end

FX.missile_barrage = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local channels = F:spells_with_class({ arcane_missiles_cast = true })
  local cost_mod = F:register_mod("power_cost_percent_add", e.cost_percent_add, channels)
  local tick_mod = F:register_mod("dot_tick_length_flat", e.tick_length_delta, channels)
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(cost_mod); F2:activate_mod(tick_mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(cost_mod); F2:deactivate_mod(tick_mod) end)
  F:hook("cast_complete", function(F2, sp)
    if aura.active and sp.class_spell == "arcane_missiles_cast" then F2:deactivate(aura) end
  end)
  local bolts = set { "arcane_wrath", "fireball", "frostbolt", "frost_blast", "frostfire_bolt" }
  if F.wowsims_rules then
    -- rolled as the cast ends, whether or not it hits
    F:hook("cast_complete", function(F2, sp)
      local class = sp.class_spell
      local chance = class == "arcane_blast" and e.arcane_blast_chance or class and bolts[class] and e.bolt_chance
      if chance and not sp.flags.SpellFlagProc and F2:proc(chance) then F2:activate(aura) end
    end)
    return
  end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.flags.SpellFlagProc or not landed(res) then return end
    local class = sp.class_spell
    local chance
    if class == "arcane_blast" then chance = e.arcane_blast_chance
    elseif class == "arcane_missiles_tick" and e.missile_chance > 0 then chance = e.missile_chance
    elseif class and bolts[class] then chance = e.bolt_chance
    else return end
    if F2:proc(chance) then F2:activate(aura) end
  end)
end

local function fof_landing(F)
  local aura = F.mage.fof.aura
  if aura.active then F:remove_stack(aura) end
end

FX.fingers_of_frost = function(F, e)
  local m = M(F)
  local P = F.P
  local aura, trigger = P.auras[e.aura], P.auras[e.trigger_aura]
  if not aura then return end
  local affected = {}
  for _, sp in ipairs(F.spells) do
    if sp.class_spell and sp.class_spell ~= "scroll_blast" and not sp.flags.SpellFlagNoSpellMods then affected[#affected + 1] = sp end
  end
  local mod = F:register_mod("bonus_crit_percent", e.shatter_crit, affected)
  m.fof = { aura = aura, chance = e.proc_chance }
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  if F.wowsims_rules then
    -- A cast uses its charge a spell batch later, unless new charges came in between. Charges a cast
    -- grants as it hits at once are not used by that cast. A chilling spell rolls as it lands.
    local grants, granted_by = 0, nil
    F:hook("reset", function() grants, granted_by = 0, nil end)
    F:hook("cast_complete", function(F2, sp)
      if not aura.active then return end
      if granted_by == sp then granted_by = nil return end
      if not sp.class_spell or not DAMAGING[sp.class_spell] or not sp.flags.SpellFlagAPL or sp.flags.SpellFlagChanneled then return end
      F2:schedule(F2.now + E.BATCH, E.PRI_DOT, function(F3, seen)
        if seen == grants then F3:remove_stack(aura) end
      end, grants)
    end)
    local chills = set { "frostbolt", "cone_of_cold", "frostfire_bolt" }
    m.missile_uses_charge = function(F2) F2:remove_stack(aura) end
    F:hook("spell_hit", function(F2, sp, res)
      if not chills[sp.class_spell or ""] or not landed(res) or not F2:proc(e.proc_chance) then return end
      if sp.missile_speed == 0 then granted_by = sp end
      F2:activate(aura)
      F2:set_stacks(aura, aura.max_stacks)
      grants = grants + 1
    end)
    return
  end
  F:hook("cast_complete", function(F2, sp)
    if not aura.active then return end
    if not sp.class_spell or not DAMAGING[sp.class_spell] then return end
    local mg = F2.mage
    if mg.launcher == sp then
      mg.launcher = nil
      return
    end
    local travel = F2:travel_time(sp)
    if travel <= 0 or sp.class_spell == "ice_lance" then
      F2:remove_stack(aura)
    else
      F2:schedule(F2.now + travel, E.PRI_AUTO, fof_landing)
    end
  end)
  F:hook("spell_hit", function(F2, sp, res)
    local class = sp.class_spell
    if sp.flags.SpellFlagProc or not (class == "cone_of_cold" or class == "improved_blizzard") or not landed(res) then return end
    local mg = F2.mage
    if e.once_per_wave then
      if mg.wave_sp == sp and mg.wave == F2.now then return end
      mg.wave_sp, mg.wave = sp, F2.now
    end
    if e.proc_chance == 1 or random() <= e.proc_chance then
      F2:activate(aura)
      F2:set_stacks(aura, aura.max_stacks)
    end
  end)
end

FX.winters_chill = function(F, e)
  local m = M(F)
  local P = F.P
  local aura = P.auras[e.aura]
  if not aura then return end
  -- WoWSims: damage the target takes more of, on top of the mage's own bonuses
  local mod = F:register_mod(F.wowsims_rules and "damage_done_percent" or "damage_done_flat", 0,
    F:spells_with_class({ cone_of_cold = true }))
  local wc = { aura = aura, consumes = e.cone_of_cold_consumes, spell_power_per_stack = e.spell_power_per_stack }
  m.winters_chill = wc
  wc.roll = function(F2)
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    F2:activate(aura)
    F2:add_stack(aura)
  end
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  F:aura_hook(aura, "on_stacks", function(F2, a, old, new) F2:update_mod(mod, e.damage_per_stack * new) end)
  F:hook("spell_hit", function(F2, sp, res)
    if sp.flags.SpellFlagProc or not sp.proc_mask.ProcMaskSpellDamage or not landed(res) or sp.school % 32 < 16 then return end
    if wc.consumes and not (sp.class_spell == "frostbolt" or sp.class_spell == "frost_blast") then return end
    wc.roll(F2)
  end)
  F:hook("cast_complete", function(F2, sp)
    if wc.consumes and not F2.wowsims_rules and sp.class_spell == "cone_of_cold" and aura.active then F2:deactivate(aura) end
  end)
end

local function frost_bonus(F, hit, dot)
  if F.wowsims_rules then   -- each bonus multiplies on its own
    local class = F:spells_with_class(ALL, 16)
    return { F:register_mod("damage_done_percent", hit, class) }
  end
  local others = F:spells_with_class(except(ALL, { frostfire_bolt = true }), 16)
  local ff = F:spells_with_class({ frostfire_bolt = true })
  return {
    F:register_mod("damage_done_flat", hit, others),
    F:register_mod("damage_done_flat", dot, ff),
    F:register_mod("direct_damage_done_flat", hit - dot, ff),
  }
end

FX.ice_barrier = function(F, e)
  local m = M(F)
  local P = F.P
  local shield, frigid = P.auras[e.aura], P.auras[e.frigid_power_aura]
  if not shield or not frigid then return end
  m.ice_barrier = { shield = shield, frigid = frigid }
  local fm = frost_bonus(F, e.frigid_hit, e.frigid_dot)
  local sm = frost_bonus(F, e.hit, e.dot)
  local function wire(aura, mods)
    F:aura_hook(aura, "on_gain", function(F2) for i = 1, #mods do F2:activate_mod(mods[i]) end end)
    F:aura_hook(aura, "on_expire", function(F2) for i = 1, #mods do F2:deactivate_mod(mods[i]) end end)
  end
  wire(shield, sm)
  wire(frigid, fm)
end

FX.arcane_blast = function(F, e)
  local m = M(F)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  m.arcane_charges = aura
  local mod = F:register_mod("power_cost_percent_add", 0, F:spells_with_class({ arcane_blast = true }))
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  F:aura_hook(aura, "on_stacks", function(F2, a, old, new) F2:update_mod(mod, e.cost_per_stack * new) end)
end

FX.arcane_power = function(F, e)
  local m = M(F)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  m.arcane_power = aura
  local mods = {
    F:register_mod("damage_done_flat", e.damage, F:spells_with_class(except(ALL, { frostfire_bolt = true }))),
    F:register_mod("direct_damage_done_flat", e.damage, F:spells_with_class({ frostfire_bolt = true })),
    F:register_mod("power_cost_percent_add", e.cost_percent_add, F:spells_with_class(ALL)),
  }
  F:aura_hook(aura, "on_gain", function(F2) for i = 1, 3 do F2:activate_mod(mods[i]) end end)
  F:aura_hook(aura, "on_expire", function(F2) for i = 1, 3 do F2:deactivate_mod(mods[i]) end end)
end

FX.presence_of_mind = function(F, e)
  local m = M(F)
  local aura = F.P.auras[e.aura]
  local spell = F.spell_by_key["s" .. e.spell_id]
  if not aura or not spell then return end
  m.pom = aura
  local excluded = { blizzard = true, evocation = true }
  for k in pairs(INSTANT) do excluded[k] = true end
  local has_cast = except(ALL, excluded)
  local mod = F:register_mod("cast_time_percent", e.cast_time_percent, F:spells_with_class(has_cast))
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2)
    F2:deactivate_mod(mod)
    if spell.cd then F2.timers[spell.cd] = F2.now + spell.cd_duration end
  end)
  F:hook("cast_complete", function(F2, sp)
    if aura.active and sp.class_spell and has_cast[sp.class_spell] and sp.init.cast_time > 0 then
      F2:deactivate(aura)
    end
  end)
end

FX.combustion = function(F, e)
  local m = M(F)
  local aura = F.P.auras[e.aura]
  local spell = F.spell_by_key["s" .. e.spell_id]
  if not aura or not spell then return end
  m.combustion = aura
  local mod = F:register_mod("bonus_crit_percent", 0, F:spells_with_class(ALL, 4))
  F:aura_hook(aura, "on_gain", function(F2)
    F2.mage.combustion_crits = 0
    F2:activate_mod(mod)
  end)
  F:aura_hook(aura, "on_expire", function(F2)
    F2:deactivate_mod(mod)
    if spell.cd then F2.timers[spell.cd] = F2.now + spell.cd_duration end
    F2.cooldowns_dirty = true
  end)
  F:aura_hook(aura, "on_stacks", function(F2, a, old, new) F2:update_mod(mod, e.crit_per_stack * new) end)
  F:hook("spell_hit", function(F2, sp, res)
    if not aura.active then return end
    if not landed(res) or not sp.class_spell or not DAMAGING[sp.class_spell] or sp.school % 8 < 4 then return end
    F2:add_stack(aura)
    if res.outcome == OUT_CRIT then
      local mg = F2.mage
      mg.combustion_crits = mg.combustion_crits + 1
      if mg.combustion_crits >= e.max_crits then F2:deactivate(aura) end
    end
  end)
end

FX.heating_up = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local mod = F:register_mod("cast_time_percent", 0, F:spells_with_class({ pyroblast = true }))
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  F:aura_hook(aura, "on_stacks", function(F2, a, old, new) F2:update_mod(mod, e.cast_time_per_stack * new) end)
  local stackers = set { "fireball", "frostfire_bolt", "fire_blast", "scorch" }
  F:hook("cast_complete", function(F2, sp)
    local class = sp.class_spell
    if class == "pyroblast" then
      if aura.active and sp.cur_cast_time > 0 then F2:deactivate(aura) end
    elseif class == "fire_blast" and not F2.wowsims_rules then
      F2:activate(aura)
      F2:add_stack(aura)
    end
  end)
  if F.wowsims_rules then
    -- a stack for a crit, and one for a Fire Blast that lands, a spell batch after the hit
    local function stack(F2) F2:activate(aura); F2:add_stack(aura) end
    F:hook("spell_hit", function(F2, sp, res)
      if sp.flags.SpellFlagProc or not sp.class_spell or not stackers[sp.class_spell] then return end
      if res.outcome == OUT_CRIT then F2:schedule(F2.now + E.BATCH, E.PRI_DOT, stack) end
      if sp.class_spell == "fire_blast" and landed(res) then F2:schedule(F2.now + E.BATCH, E.PRI_DOT, stack) end
    end)
    return
  end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.flags.SpellFlagProc or res.outcome ~= OUT_CRIT or not sp.class_spell or not stackers[sp.class_spell] then return end
    F2:activate(aura)
    F2:add_stack(aura)
  end)
end

FX.ignite = function(F, e)
  local ignite = F.spell_by_key["s" .. e.spell_id]
  if not ignite or not ignite.dot then return end
  local dot = ignite.dot
  F:hook("spell_hit", function(F2, sp, res)
    if res.outcome ~= OUT_CRIT or sp == ignite or sp.school % 8 < 4 or not sp.proc_mask.ProcMaskSpellDamage then return end
    if sp.flags.SpellFlagProc and not e.can_proc_from_procs then return end
    local owed = 0
    if dot.aura.active then owed = dot.snapshot_base * dot.remaining_ticks end
    F2:cast(ignite, res.target)
    dot.snapshot_base = (res.damage * e.share + owed) / e.num_ticks
  end)
end

FX.master_of_elements = function(F, e)
  local trigger = F.P.auras[e.trigger_aura]
  F:hook("spell_hit", function(F2, sp, res)
    if res.outcome ~= OUT_CRIT or sp.flags.SpellFlagProc or not sp.class_spell or not ALL[sp.class_spell] then return end
    if trigger and not F2:icd_ready(trigger) then return end
    local c = sp.cost
    if not c or c.base <= 0 then return end
    local s = sp.school
    if s % 8 < 4 and s % 32 < 16 then return end
    if trigger then F2:icd_use(trigger) end
    F2:add_mana(c.base * e.refund, "moe")
  end)
end

FX.fire_power = function(F, e)
  local families = {}
  for _, names in ipairs({ { "fireball" }, { "flamestrike", "flamestrike_dot" }, { "ignite" }, { "pyroblast", "pyroblast_dot" } }) do
    local ns = set(names)
    local dots = {}
    for _, sp in ipairs(F.spells) do
      if sp.school == 4 and sp.class_spell and ns[sp.class_spell] and sp.dot then dots[#dots + 1] = sp.dot end
    end
    families[#families + 1] = dots
  end
  F.caster_damage_multiplier = function(F2, sp)
    if sp.school % 8 < 4 or sp.class_spell == "ignite" then return 1 end
    local count = 0
    for i = 1, #families do
      local dots = families[i]
      for j = 1, #dots do
        if dots[j].aura.active then count = count + 1 break end
      end
    end
    local imp = F2.mage.improved_scorch
    if imp and imp.aura.active then count = count + 1 end
    if count > e.max_effects then count = e.max_effects end
    return 1 + e.per_effect * count
  end
end
