-- SpecSim: effects shared by every class (consumables, raid buffs, stat procs).
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX = E.effects
local US, INF = E.US, E.INF
local landed = E.landed
local random, max = E.random, math.max

local function noop() end
E.noop = noop

-- kinds that only matter when the player is being hit, or that only label things
for _, k in ipairs({ "inert_listener", "inert_pet", "parry_haste", "chance_of_death", "mage_armor",
  "exclusive_category" }) do
  FX[k] = noop
end
-- talents that heal, root, or answer hits the player takes: nothing to do in a damage fight.
-- A class file that simulates one of them (for tanks) sets its own after this.
for _, k in ipairs({ "blood_craze", "improved_hamstring", "last_stand", "natural_reaction", "rage_on_avoid", "riposte",
  "rapid_recuperation", "concussion_blow", "shield_slam", "blast_wave" }) do
  FX[k] = noop
end

-- Buffs that make the player take more damage. Only the player's own
-- explosives hurt the player in these fights.
FX.player_damage_taken = function(F, e)
  local list = {}
  for _, a in ipairs(e.auras or {}) do
    local aura = F.P.auras[a.aura]
    if aura then list[#list + 1] = { aura = aura, multiplier = a.multiplier } end
  end
  F.self_damage_taken = list
end

-- Damage the player does to themselves with a spell-like effect.
function E.self_hit(F, base)
  local P = F.P
  local st = P.stats
  if random() < max(0.05 - (st.SpellHitPercent or 0) / 100, 0.01) then return end
  local crit = random() < (st.SpellCritPercent or 0) / 100
  local level = F.data.player.level or 60
  local damage = base * (1 - 0.75 * math.min((st.FireResistance or 0) / (5 * level), 1))
  for _, m in ipairs(F.self_damage_taken or {}) do
    if m.aura.active then damage = damage * m.multiplier end
  end
  if F.self_damage_taken_extra then damage = damage * F.self_damage_taken_extra(F) end
  for _, fn in ipairs(F.hooks.hit_taken) do fn(F, damage, crit, true) end
end

local function has_mask(sp, list)
  local pm = sp.proc_mask
  for i = 1, #list do if pm[list[i]] then return true end end
  return false
end
E.has_mask = has_mask

---------------------------------------------------------------------------
-- stat auras: a set of temporary buffs whose combined stats were resolved ahead of time
---------------------------------------------------------------------------
FX.stat_auras = function(F, e)
  local P = F.P
  local base = F.data.player.stats
  local combos = {}
  for i, c in ipairs(e.combos) do
    combos[i] = setmetatable(c, { __index = base })
  end
  F.stat_combos = combos
  F.stat_mask = 0
  local offset = 0
  for i, label in ipairs(e.auras) do
    local aura = P.auras[label]
    local stacks = e.stacks and e.stacks[i] or 0
    local width = 1
    if stacks > 0 then
      width = 0
      local v = stacks
      while v > 0 do width = width + 1; v = math.floor(v / 2) end
    end
    local unit = 2 ^ offset
    local span = 2 ^ width
    if aura then
      local function set(F2, value)
        local mask = F2.stat_mask
        local cur = math.floor(mask / unit) % span
        mask = mask + (value - cur) * unit
        F2.stat_mask = mask
        F2.P.stats = F2.stat_combos[mask + 1] or F2.P.stats
        if F2.on_stats_changed then F2:on_stats_changed() end
      end
      if stacks > 0 then
        F:aura_hook(aura, "on_stacks", function(F2, a, old, new) set(F2, new) end)
        F:aura_hook(aura, "on_expire", function(F2) set(F2, 0) end)
      else
        F:aura_hook(aura, "on_gain", function(F2) set(F2, 1) end)
        F:aura_hook(aura, "on_expire", function(F2) set(F2, 0) end)
      end
    end
    offset = offset + width
  end
end

-- Gear that was put in over the standard character: nothing to do for what was taken out,
-- and a stat buff from a worn item adds its numbers on top of whatever else is up.
FX.removed = E.noop or function() end

FX.gear_stat_aura = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local applied = 0
  local function shift(F2, stacks, quiet)
    local d = stacks - applied
    if d == 0 then return end
    applied = stacks
    local base = F2.data.player.stats
    local combos = F2.stat_combos
    for k, v in pairs(e.stats) do
      if type(v) == "number" then
        base[k] = (base[k] or 0) + v * d
        if combos then
          for i = 1, #combos do
            local r = rawget(combos[i], k)
            if r then rawset(combos[i], k, r + v * d) end
          end
        end
      end
    end
    if not quiet and F2.on_stats_changed then F2:on_stats_changed() end
  end
  if e.stats.per_stack then
    F:aura_hook(aura, "on_stacks", function(F2, a, old, new) shift(F2, new) end)
  else
    F:aura_hook(aura, "on_gain", function(F2) shift(F2, 1) end)
  end
  F:aura_hook(aura, "on_expire", function(F2) shift(F2, 0) end)
  F:hook("reset", function(F2) shift(F2, 0, true) end)
end

---------------------------------------------------------------------------
-- mana consumables
---------------------------------------------------------------------------
local function deficit_after(F, window)
  local P = F.P
  return P.max_mana - (P.mana + F:regen_casting() * window)
end

FX.potion_mana = function(F, e)
  local sp = F.spell_by_key["i" .. e.item_id]
  if not sp then return end
  local g = e.gains[1]
  local mult = e.stone_multiplier or 1
  sp.apply = function(F2)
    local gain = (g.min + random() * g.spread) * mult
    if F2.P.has_mana then F2:add_mana(gain, sp.key) end
  end
  sp.should_activate = function(F2)
    return deficit_after(F2, e.regen_window_seconds or 5) >= (g.min + g.spread) * mult
  end
end

E.mana_deficit_after = deficit_after

-- Forever's damage potions: the potion casts a spell of its own at the target, which leaves a
-- damage over time on it when it lands.
local function potion_dot(F, e, on_cast, on_tick)
  local item = F.spell_by_key["i" .. e.item_id]
  local sp = F.spells[e.spell + 1]
  if not item or not sp or not sp.dot then return end
  item.apply = function(F2, _, target) F2:cast(sp, target) end
  sp.apply = function(F2, s, target)
    local res = on_cast(F2, s, target)
    if E.landed(res) then F2:apply_dot(s.dot) end
    F2:deal_damage(s, res, false)
  end
  sp.dot.on_tick = on_tick
end

FX.dragonfire_potion = function(F, e)
  potion_dot(F, e,
    function(F2, s, target) return F2:calc_damage(s, target, e.direct_damage, "hitcrit") end,
    function(F2, dot) F2:periodic_tick(dot, e.tick_damage, "tick") end)
end

FX.caustic_smog_potion = function(F, e)
  potion_dot(F, e,
    function(F2, s, target) return F2:calc_outcome(s, target, "hitnocount") end,
    function(F2, dot)
      F2:periodic_tick(dot, e.tick_damage * (1 + (e.tick_variance or 0) * (2 * random() - 1)), "tick")
    end)
end

-- Only counts against elementals, which the raid boss of these fights is not.
FX.elemental_purging_potion = function(F, e)
  local item = F.spell_by_key["i" .. e.item_id]
  local aura = e.aura and F.P.auras[e.aura]
  if item and aura then item.apply = function(F2) F2:activate(aura) end end
end

FX.conjured_mana = function(F, e)
  local sp = F.spell_by_key["i" .. e.item_id]
  if not sp then return end
  local g = e.gains[1]
  sp.apply = function(F2)
    local rolled = random() * g.spread
    local gain = g.min + (g.spread > 1 and rolled or g.spread)
    if F2.P.has_mana then F2:add_mana(gain, sp.key) end
  end
  sp.should_activate = function(F2)
    return e.selected and deficit_after(F2, e.regen_window_seconds or 5) >= g.min + g.spread
  end
end

FX.energize_on_use = function(F, e)
  local sp = F.spell_by_key["i" .. e.item_id]
  if not sp then return end
  sp.apply = function(F2)
    local gain = F2:effect_roll(e.average, e.variance)
    local P = F2.P
    if P.has_mana and (e.bar == nil or e.bar == "mana") then
      F2:add_mana(gain, sp.key)
    elseif e.bar == "rage" and F2.add_rage then
      F2:add_rage(gain)
    elseif e.bar == "energy" and F2.add_energy then
      F2:add_energy(gain)
    end
  end
  sp.should_activate = function(F2)
    local P = F2.P
    if e.bar == "rage" then return (P.max_rage or 100) - P.rage >= e.whole end
    if e.bar == "energy" then return P.max_energy - P.energy >= e.whole end
    return P.max_mana - P.mana >= e.whole
  end
end

---------------------------------------------------------------------------
-- raid effects on the target
---------------------------------------------------------------------------
local function jow_gain(F, mana)
  if F.P.has_mana then F:add_mana(mana, "jow") end
end

FX.judgement_of_wisdom = function(F, e)
  local aura = F.T.auras[e.aura]
  if not aura then return end
  local mask = e.proc_mask
  F:hook("spell_hit", function(F2, sp, res)
    if not aura.active or sp.unit ~= F2.P then return end
    if e.landed_only and not landed(res) then return end
    if not has_mask(sp, mask) then return end
    if sp.flags.SpellFlagProc then return end
    if random() < e.proc_chance then
      if e.delay and e.delay > 0 then
        F2:schedule(F2.now + e.delay, E.PRI_GCD, jow_gain, e.mana)
      else
        jow_gain(F2, e.mana)
      end
    end
  end)
end

---------------------------------------------------------------------------
-- racials
---------------------------------------------------------------------------
local function spells_at(F, list)
  local out = {}
  for _, i in ipairs(list or {}) do
    local sp = F.spells[i + 1]
    if sp then out[#out + 1] = sp end
  end
  return out
end
E.spells_at = spells_at

FX.eureka = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local sp = F.spell_by_key["s" .. e.spell_id] or (aura.key and F.spell_by_key[aura.key])
  local mods = {
    F:register_mod("power_cost_percent", e.cost_percent, spells_at(F, e.cost_spells)),
    F:register_mod("damage_done_percent", e.damage_percent, spells_at(F, e.damage_spells)),
    F:register_mod("dot_damage_done_percent", e.tick_cancel_percent, spells_at(F, e.tick_cancel_spells)),
  }
  F:aura_hook(aura, "on_gain", function(F2) for i = 1, 3 do F2:activate_mod(mods[i]) end end)
  F:aura_hook(aura, "on_expire", function(F2) for i = 1, 3 do F2:deactivate_mod(mods[i]) end end)
  if sp then sp.apply = function(F2) F2:activate(aura) end end
end

FX.low_target_crit = function(F, e) F.low_target_crit = e.percent end

local DIRECT = { "ProcMaskMeleeMHAuto", "ProcMaskMeleeOHAuto", "ProcMaskMeleeMHSpecial", "ProcMaskMeleeOHSpecial",
  "ProcMaskRangedAuto", "ProcMaskRangedSpecial", "ProcMaskSpellDamage" }
E.DIRECT_MASK = DIRECT

FX.touch_of_the_grave = function(F, e)
  local trigger = F.P.auras[e.trigger_aura]
  local drain = F.spell_by_key["s" .. e.drain_spell_id]
  if not drain then return end
  drain.apply = function(F2, sp, target)
    local base = e.health_fraction * F2.P.stats.Health
    F2:deal_damage(sp, F2:calc_damage(sp, target, base, "hit"), false)
  end
  local function fire(F2, target) F2:cast(drain, target) end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.flags.SpellFlagProc or not landed(res) or not has_mask(sp, e.proc_mask or DIRECT) then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    if trigger then F2:icd_use(trigger) end
    F2:schedule(F2.now + (e.delay or 0), E.PRI_GCD, fire, res.target)
  end)
end

-- Many effects only carry the base tick amount of each rank's dot.
function E.set_dot_ticks(F, ranks)
  for _, r in ipairs(ranks or {}) do
    local sp = F.spell_by_key["s" .. r.spell_id]
    if sp and sp.dot then
      sp.dot.tick_base = r.tick_base
      sp.dot.tick_can_crit = r.tick_can_crit
    end
  end
end

function E.index_set(F, list)
  local s = {}
  for _, i in ipairs(list or {}) do
    local sp = F.spells[i + 1]
    if sp then s[sp] = true end
  end
  return s
end

-- An on-use spell or item that only turns on a stat aura (the stats come from stat_auras).
FX.temporary_stats = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local sp = (e.spell_id and e.spell_id ~= 0 and F.spell_by_key["s" .. e.spell_id])
    or (e.item_id and e.item_id ~= 0 and F.spell_by_key["i" .. e.item_id])
  if sp and not sp.apply then sp.apply = function(F2) F2:activate(aura) end end
end

function E.multiply_cast_speed(F, amount)
  F.P.cast_speed = F.P.cast_speed / amount
end

function E.index_list(F, list)
  local out = {}
  for _, i in ipairs(list or {}) do
    local sp = F.spells[i + 1]
    if sp then out[#out + 1] = sp end
  end
  return out
end
