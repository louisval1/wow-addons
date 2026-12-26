-- SpecSim: Priest spells and talents (damage side).
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX, B = E.effects, E.behaviors
local landed = E.landed
local random = E.random
local BATCH = E.BATCH

E.agents.ClassPriest = {}

local function PR(F)
  local p = F.priest
  if not p then p = {}; F.priest = p end
  return p
end

local direct = { apply = function(F, sp, target) F:direct_hit(sp, target) end }
B.mind_blast = direct
B.smite = direct
B.chastise = direct
B.holy_nova = direct

B.shadow_word_death = { apply = function(F, sp, target)
  local bonus = 0
  local crit = F.priest and F.priest.early_demise_crit or 0
  if crit > 0 and F.execute_phase <= 20 then bonus = crit end
  sp.bonus_crit_percent = sp.bonus_crit_percent + bonus
  F:direct_hit(sp, target)
  sp.bonus_crit_percent = sp.bonus_crit_percent - bonus
end }

local function snapshot_tick(F, dot) F:snapshot_tick(dot) end
local periodic = { apply = function(F, sp, target) F:apply_dot_if_lands(sp, target) end, tick = snapshot_tick }
B.shadow_word_pain = periodic
B.devouring_plague = periodic
B.starshards = periodic

B.mind_flay = {
  apply = periodic.apply,
  tick = function(F, dot)
    local p = F.priest
    local ramp = p and p.mind_flay_ramp or 0
    if ramp == 0 then return F:snapshot_tick(dot) end
    local ticks = dot.ticks_done - 1
    local factor
    if p.mind_flay_compounds then factor = (1 + ramp) ^ ticks else factor = 1 + ramp * ticks end
    dot.tick_scale = factor
    F:snapshot_tick(dot)
    dot.tick_scale = nil
  end,
}

B.holy_fire = {
  apply = function(F, sp, target)
    local res = F:calc_damage(sp, target, F:roll_damage_effect(sp))
    if landed(res) then F:apply_dot(sp.dot) end
    F:deal_damage(sp, res, false)
  end,
  tick = snapshot_tick,
}

B.penance = {
  apply = function(F, sp, target)
    local res = F:calc_outcome(sp, target, "hitnocount")
    if landed(res) then
      F:apply_dot(sp.dot)
      F:snapshot_tick(sp.dot)
    end
    F:deal_damage(sp, res, false)
  end,
  tick = snapshot_tick,
}

B.vampiric_embrace = { apply = function(F, sp, target)
  local aura = F.priest and F.priest.vampiric_embrace
  if aura then F:activate(aura) end
end }

B.shadowform = { apply = function(F) F:activate(F.priest.shadowform) end }
B.inner_focus = { apply = function(F) F:activate(F.priest.inner_focus) end }

B.dark_sacrifice = {
  apply = function(F, sp) F:apply_dot(sp.dot) end,
  tick = function(F, dot)
    local d = F.priest.dark_sacrifice
    F:add_mana(d.tick_base + F.P.stats.Spirit / d.spirit_divisor, "dark_sacrifice")
  end,
}

for _, k in ipairs({ "mind_blast", "smite", "holy_nova" }) do FX[k] = E.noop end
for _, k in ipairs({ "shadow_word_pain", "devouring_plague", "mind_flay", "holy_fire", "penance" }) do
  FX[k] = function(F, e) E.set_dot_ticks(F, e.ranks) end
end

FX.shadow_word_death = function(F, e) PR(F).early_demise_crit = e.early_demise_crit end

FX.improved_mind_flay = function(F, e)
  local p = PR(F)
  p.mind_flay_ramp = e.ramp_per_tick
  p.mind_flay_compounds = e.compounding
end

FX.vampiric_embrace = function(F, e)
  PR(F).vampiric_embrace = F.T.auras[e.aura]
end

FX.dark_sacrifice = function(F, e)
  local p = PR(F)
  p.dark_sacrifice = e
  local sp = F.spell_by_key["s" .. e.spell_id]
  if sp and sp.dot then
    sp.apply = B.dark_sacrifice.apply
    sp.dot.on_tick = B.dark_sacrifice.tick
    local ticks = sp.dot.base_tick_count
    sp.should_activate = function(F2)
      local P = F2.P
      return P.max_mana - P.mana >= (e.tick_base + P.stats.Spirit / e.spirit_divisor) * ticks
    end
  end
end

FX.dark_inspiration = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local function gain(F2) F2:activate(aura) end
  local function flay_done(F2, sp)
    if sp.dot and sp.dot.remaining_ticks == 0 then F2:activate(aura) end
  end
  F:hook("cast_complete", function(F2, sp)
    if sp.class_spell == "mind_blast" then F2:schedule(F2.now + BATCH, E.PRI_GCD, gain) end
  end)
  F:hook("periodic", function(F2, sp)
    if sp.class_spell == "mind_flay" then F2:schedule(F2.now + BATCH, E.PRI_GCD, flay_done, sp) end
  end)
end

FX.shadowform = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  PR(F).shadowform = aura
  local school = E.spells_at(F, e.school_spells)
  local mods = {
    F:register_mod("damage_done_percent", e.damage_percent, school),
    F:register_mod("power_cost_percent", e.cost_percent, school),
    F:register_mod("crit_multiplier_flat", e.crit_multiplier, E.spells_at(F, e.crit_spells)),
  }
  F:aura_hook(aura, "on_gain", function(F2) for i = 1, 3 do F2:activate_mod(mods[i]) end end)
  F:aura_hook(aura, "on_expire", function(F2) for i = 1, 3 do F2:deactivate_mod(mods[i]) end end)
end

FX.inner_focus = function(F, e)
  local aura = F.P.auras[e.aura]
  local spell = F.spell_by_key["s" .. e.spell_id]
  if not aura then return end
  PR(F).inner_focus = aura
  -- the talent's own spell carries no class name in the data, so it is given its effect here
  if spell and not spell.apply then spell.apply = function(F2) F2:activate(aura) end end
  local crit_spells = E.spells_at(F, e.crit_spells)
  local mod = F:register_mod("bonus_crit_percent", e.crit_percent, crit_spells)
  for _, sp in ipairs(crit_spells) do
    sp.tick_crit_takeback = sp.tick_crit_takeback or {}
    table.insert(sp.tick_crit_takeback, { mod = mod, value = e.crit_percent / 100 })
  end
  local spenders = E.index_set(F, e.spender_spells)
  F:aura_hook(aura, "on_gain", function(F2)
    F2.P.spell_cost_percent = F2.P.spell_cost_percent + e.cost_percent
    F2:activate_mod(mod)
  end)
  F:aura_hook(aura, "on_expire", function(F2)
    F2.P.spell_cost_percent = F2.P.spell_cost_percent - e.cost_percent
    F2:deactivate_mod(mod)
    if spell and spell.cd then F2.timers[spell.cd] = F2.now + spell.cd_duration end
  end)
  F:hook("cast_complete", function(F2, sp)
    if aura.active and spenders[sp] then F2:deactivate(aura) end
  end)
end

FX.shadow_weaving = function(F, e)
  local aura = F.T.auras[e.aura]
  if not aura then return end
  local triggers = E.index_set(F, e.trigger_spells)
  local per = e.damage_per_stack
  table.insert(F.damage_taken_mods, function(F2, sp, res)
    if aura.active and sp.school % 64 >= 32 and sp.unit == F2.P then
      res.damage = res.damage * (1 + per * aura.stacks)
    end
  end)
  local function handler(F2)
    F2:activate(aura)
    F2:add_stack(aura)
  end
  F:hook("spell_hit", function(F2, sp, res)
    if not triggers[sp] or not landed(res) then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    if e.trigger_immediately then handler(F2) else F2:schedule(F2.now + BATCH, E.PRI_GCD, handler) end
  end)
end

FX.searing_light = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local triggers, cancels = E.index_set(F, e.trigger_spells), E.index_set(F, e.cancel_spells)
  local mod = F:register_mod("power_cost_percent_add", e.cost_percent_add, E.spells_at(F, e.cost_spells))
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  local function gain(F2) F2:activate(aura) end
  F:hook("periodic", function(F2, sp)
    if not triggers[sp] then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    if e.trigger_immediately then gain(F2) else F2:schedule(F2.now + BATCH, E.PRI_GCD, gain) end
  end)
  F:hook("cast_complete", function(F2, sp)
    if aura.active and cancels[sp] then F2:deactivate(aura) end
  end)
end

FX.power_in_light = function(F, e)
  local spells = E.index_set(F, e.spells)
  local auras = {}
  for _, sp in ipairs(E.spells_at(F, e.dot_spells)) do
    if sp.dot then auras[#auras + 1] = sp.dot.aura end
  end
  local mult = e.multiplier
  table.insert(F.damage_taken_mods, function(F2, sp, res)
    if not spells[sp] then return end
    for i = 1, #auras do
      if auras[i].active then
        res.damage = res.damage * mult
        return
      end
    end
  end)
end

-- ---- Holy: what the heal table needs beside the heals themselves ----
local FLASH_HEAL = { [2061] = true, [9472] = true, [9473] = true, [9474] = true, [10915] = true, [10916] = true, [10917] = true }

FX.priest_heal_talents = function(F, e)
  if not F.healer then return end
  -- Litany of Light: a heal of another kind than the last one gives back part of its cost
  local lit = e.litany_of_light
  if lit then
    local family = {}
    for i, ranks in ipairs(lit.families or {}) do
      for _, id in ipairs(ranks) do family[id] = i end
    end
    local last
    F:hook("reset", function() last = nil end)
    F:hook("cast_complete", function(F2, sp)
      local id = sp.data and sp.data.action_id
      local fam = id and (id.tag or 0) == 0 and family[id.spell_id or 0]
      if not fam or sp.unit ~= F2.P then return end
      local before = last
      last = fam
      if before == fam then return end
      local c = sp.data.cost
      if c and c.base_cost and c.base_cost > 0 then F2:add_mana(lit.share * c.base_cost, "litany_of_light") end
    end)
  end
  -- Holy Binding: Flash Heal heals a second target for half
  local binding = F.spell_by_key["s1328570"]
  local done = false
  F:hook("reset", function(F2)
    if done or not F2.heal_book then return end
    done = true
    if not binding then return end
    for id in pairs(FLASH_HEAL) do
      local rec = F2.heal_book.by_id[id]
      if rec then rec.after_heal = function(F3, _, res) F3:heal_flat(binding, res.gross * 0.5) end end
    end
  end)
end

-- A healer's Shadowfiend is there for mana: each hit it lands returns a share of the priest's
-- mana. The fiend itself is not simulated here; it swings every 1.5 seconds while it lasts.
FX.shadowfiend = FX.shadowfiend or function(F, e)
  local sp, aura = F.spell_by_key["s" .. e.spell_id], F.P.auras[e.aura]
  if not sp then return end
  local SWING, LANDS = 1500000, 0.94
  local function swing(F2, left)
    if random() < LANDS then F2:add_mana(F2.P.max_mana * (e.mana_restore_fraction or 0), "shadowfiend") end
    if left > 1 then F2:schedule(F2.now + SWING, E.PRI_AUTO, swing, left - 1) end
  end
  sp.apply = function(F2)
    if aura then F2:activate(aura) end
    local n = math.floor((e.duration or 15000000) / SWING)
    if n > 0 then F2:schedule(F2.now + SWING, E.PRI_AUTO, swing, n) end
  end
end
