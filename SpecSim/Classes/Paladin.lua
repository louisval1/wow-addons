-- SpecSim: Paladin spells and talents.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX, B = E.effects, E.behaviors
local landed = E.landed
local OUT_CRIT = E.OUT_CRIT
local random = E.random
local BATCH = E.BATCH

E.agents.ClassPaladin = {}

local function Pal(F)
  local p = F.paladin
  if not p then
    p = { seals = {}, by_spell = {}, echoes = {} }
    F.paladin = p
    F:hook("reset", function(F2)
      local q = F2.paladin
      q.current = nil
      for _, echo in ipairs(q.echoes) do echo.seal = nil end
    end)
  end
  return p
end

-- the n-th spell (from 1) carrying a spell id, since ranks can share one
local function nth_spell(F, id, n)
  local key, seen = "s" .. id, 0
  for _, sp in ipairs(F.spells) do
    if sp.key == key then
      seen = seen + 1
      if seen == (n or 1) then return sp end
    end
  end
end

local function is_white(sp)
  local pm = sp.proc_mask
  return (pm.ProcMaskMeleeMHAuto or pm.ProcMaskMeleeOHAuto) and not (pm.ProcMaskMeleeMHSpecial or pm.ProcMaskMeleeOHSpecial)
end
local function is_melee(sp)
  local pm = sp.proc_mask
  return pm.ProcMaskMeleeMHAuto or pm.ProcMaskMeleeOHAuto or pm.ProcMaskMeleeMHSpecial or pm.ProcMaskMeleeOHSpecial
end

local function active_seal(F)
  local p = F.paladin
  local seal = p and p.current
  if seal and seal.aura.active then return seal end
end

local function deal(F, sp, res) F:deal_damage(sp, res, false) end
local function deal_after_batch(F, sp, res)
  F:schedule(F.now + (F.paladin.deal_delay or BATCH), E.PRI_LOW, deal, sp, res)
end

-- seals -----------------------------------------------------------------------------------
local function try_command(F, seal, target, echo)
  local c = F.paladin.command
  if not echo and (F.timers[seal.icd] or -E.INF) > F.now then return end
  if random() >= c.proc_chance then return end
  if not echo then F.timers[seal.icd] = F.now + c.icd end
  F:cast(seal.proc, target)
end

local function seal_proc(F, seal, target, echo)
  if seal.kind == "seal_of_command" then
    try_command(F, seal, target, echo)
  elseif seal.proc then
    F:cast(seal.proc, target)
  end
end

local function add_seal(F, kind, rank, fields)
  local p = Pal(F)
  local seal = fields or {}
  seal.kind = kind
  seal.spell = nth_spell(F, rank.seal_spell_id)
  seal.aura = F.P.auras[rank.aura]
  seal.judgement = rank.judgement_spell_id and nth_spell(F, rank.judgement_spell_id)
  if not seal.spell or not seal.aura then return nil end
  p.seals[#p.seals + 1] = seal
  p.by_spell[seal.spell] = seal
  seal.spell.apply = function(F2)
    local q = F2.paladin
    q.current = seal
    if not seal.aura.active then
      for _, other in ipairs(q.seals) do
        if other ~= seal and other.aura.active then F2:deactivate(other.aura) end
      end
    end
    F2:activate(seal.aura)
  end
  return seal
end

-- A landed white swing under a seal makes the seal strike a moment later.
local function seal_listener(F)
  local p = Pal(F)
  if p.listening then return end
  p.listening = true
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit ~= F2.P or sp.flags.SpellFlagProc or not is_white(sp) or not landed(res) then return end
    local seal = active_seal(F2)
    if seal and seal.strikes then F2:schedule(F2.now + BATCH, E.PRI_DOT, seal_proc, seal, res.target) end
  end)
end

FX.seal_of_command = function(F, e)
  local p = Pal(F)
  p.command = e
  p.deal_delay = e.deal_delay
  for i, rank in ipairs(e.ranks or {}) do
    local proc = nth_spell(F, e.proc_spell_id, i)
    local seal = add_seal(F, "seal_of_command", rank, { proc = proc, strikes = true, icd = "seal-of-command-" .. i })
    if seal and proc then
      proc.apply = function(F2, s, target)
        local base = (e.coefficient * F2:spell_power(s) + F2:mh_weapon_damage()) * e.weapon_percent
        base = base + e.target_bonus_coefficient * (F2.T.school_bonus_spell_damage.holy or 0)
        deal_after_batch(F2, s, F2:calc_damage(s, target, base, "special"))
      end
    end
  end
  seal_listener(F)
end

FX.seal_of_righteousness = function(F, e)
  local p = Pal(F)
  p.deal_delay = e.deal_delay
  for _, rank in ipairs(e.ranks or {}) do
    local proc = nth_spell(F, rank.proc_spell_id)
    local seal = add_seal(F, "seal_of_righteousness", rank, { proc = proc, strikes = true })
    if seal and proc then
      local base = rank.per_hit_value / 100 * e.hand_multiplier * e.swing_speed
      proc.apply = function(F2, s, target)
        deal_after_batch(F2, s, F2:calc_damage(s, target, base, "crit_only"))
      end
    end
  end
  seal_listener(F)
end

FX.seal_of_fury = function(F, e)
  local p = Pal(F)
  p.deal_delay = e.deal_delay
  for _, rank in ipairs(e.ranks or {}) do
    local proc = nth_spell(F, rank.proc_spell_id)
    local seal = add_seal(F, "seal_of_fury", rank, { proc = proc, strikes = true })
    if seal and proc then
      proc.apply = function(F2, s, target)
        deal_after_batch(F2, s, F2:calc_damage(s, target, rank.proc_damage, "crit_only"))
      end
    end
  end
  seal_listener(F)
end

-- Seal of the Crusader: faster, weaker swings; its judgement leaves a debuff.
FX.seal_of_the_crusader = function(F, e)
  local autos = E.index_list(F, e.auto_spells or {})
  for _, rank in ipairs(e.ranks or {}) do
    local seal = add_seal(F, "seal_of_the_crusader", rank)
    if seal then
      local mod = F:register_mod("damage_done_percent", rank.auto_damage_percent, autos)
      F:aura_hook(seal.aura, "on_gain", function(F2)
        F2:multiply_melee_speed(rank.melee_speed)
        F2:activate_mod(mod)
      end)
      F:aura_hook(seal.aura, "on_expire", function(F2)
        F2:multiply_melee_speed(1 / rank.melee_speed)
        F2:deactivate_mod(mod)
      end)
      local debuff = rank.judgement_aura and F.T.auras[rank.judgement_aura]
      if seal.judgement and debuff then
        seal.judgement.apply = function(F2, s, target)
          F2:deal_damage(s, F2:calc_outcome(s, target, "always"), false)
          F2:activate(debuff)
        end
      end
    end
  end
end

-- judgements ------------------------------------------------------------------------------
FX.judgement = function(F, e)
  local sp = nth_spell(F, e.spell_id)
  if not sp then return end
  local function wake(F2) F2:react_to_event() end
  sp.extra_condition = function(F2) return active_seal(F2) ~= nil end
  sp.apply = function(F2, s, target)
    local seal = active_seal(F2)
    if seal and seal.judgement then F2:cast(seal.judgement, target) end
    -- nothing on the global cooldown marks Judgement coming back, so look again then
    F2:schedule(F2.now + F2:time_to_ready(s) + (e.wake_delay or 0), E.PRI_GCD, wake)
  end
end

local function judgement_damage(share)
  return { apply = function(F, sp, target)
    local base = F:roll_damage_effect(sp) * share
    F:deal_damage(sp, F:calc_damage(sp, target, base, "special_no_avoid"), false)
  end }
end
B.judgement_of_righteousness = judgement_damage(1)
B.judgement_of_fury = judgement_damage(1)
B.judgement_of_command = judgement_damage(0.5)

local function target_auras(F, labels)
  local list = {}
  for _, label in ipairs(labels or {}) do
    local a = F.T.auras[label]
    if a then list[#list + 1] = a end
  end
  return list
end
local function refresh_all(F, list)
  for i = 1, #list do
    if list[i].active then F:activate(list[i]) end
  end
end

-- White swings (and the totem's extra swing) keep judgement debuffs up.
FX.judgement_refresh = function(F, e)
  local list = target_auras(F, e.judgement_auras)
  if #list == 0 then return end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit ~= F2.P or sp.flags.SpellFlagProc or not is_melee(sp) or not landed(res) then return end
    if e.white_swings_only and not is_white(sp) then return end
    refresh_all(F2, list)
  end)
end

FX.sacred_arbiter = function(F, e)
  local list = target_auras(F, e.judgement_auras)
  if #list == 0 then return end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.class_spell ~= "holy_strike" or sp.flags.SpellFlagProc or not landed(res) then return end
    refresh_all(F2, list)
  end)
end

-- Judgement gives back part of what the seal cost.
FX.sanctified_judgement = function(F, e)
  F:hook("cast_complete", function(F2, sp)
    if sp.class_spell ~= "judgement" or sp.flags.SpellFlagProc then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    local seal = active_seal(F2)
    if seal then F2:add_mana((seal.spell.cur_cost or 0) * e.refund, "sanctified_judgement") end
  end)
end

-- strikes ---------------------------------------------------------------------------------
FX.holy_strike = function(F, e)
  for _, rank in ipairs(e.ranks or {}) do
    local sp = nth_spell(F, rank.spell_id)
    if sp then
      sp.apply = function(F2, s, target)
        local base = rank.weapon_percent * (F2:mh_normalized_damage() + F2:roll_damage_effect(s))
        F2:deal_damage(s, F2:calc_damage(s, target, base, "special"), false)
      end
    end
  end
end

FX.hammer_of_the_righteous = function(F, e)
  local sp = nth_spell(F, e.spell_id)
  if not sp then return end
  sp.apply = function(F2, s, target)
    local w = F2.autos.mh.weapon
    local dps = w.swing_speed == 0 and 0 or (w.base_damage_min + w.base_damage_max) / 2 / w.swing_speed
    F2:deal_damage(s, F2:calc_damage(s, target, e.weapon_dps * dps, "special"), false)
  end
end

B.hammer_of_wrath = {
  can_cast = function(F) return F.execute_phase <= 20 end,
  apply = function(F, sp, target)
    F:deal_damage_after_travel(sp, F:calc_damage(sp, target, F:roll_damage_effect(sp), "ranged"))
  end,
}

-- Exorcism and Holy Wrath only work on undead and demons.
B.exorcism = { can_cast = function() return false end }
B.holy_wrath = { can_cast = function() return false end }
FX.hammer_of_wrath = E.noop
FX.exorcism = E.noop
FX.holy_wrath = E.noop

FX.consecration = function(F, e)
  for _, rank in ipairs(e.ranks or {}) do
    local sp = nth_spell(F, rank.spell_id)
    if sp and sp.dot then
      sp.apply = function(F2, s, target)
        F2:deal_damage(s, F2:calc_outcome(s, target, "hit"), false)
        F2:apply_dot(s.dot)
      end
      sp.dot.on_tick = function(F2, d)
        local damage = rank.tick + rank.bonus + rank.bonus_coefficient * F2:bonus_damage(d.sp, d.target)
        F2:periodic_tick(d, damage, "tickhitcrit")
      end
    end
  end
end

-- talents ---------------------------------------------------------------------------------
-- Vengeance: crits stack a damage bonus.
FX.vengeance = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local mod = F:register_mod("damage_done_percent", e.per_stack, E.index_list(F, e.spells or {}))
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  F:aura_hook(aura, "on_stacks", function(F2, a, old, new) F2:update_mod(mod, e.per_stack * new) end)
  local function gain(F2)
    F2:activate(aura)
    F2:add_stack(aura)
  end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit ~= F2.P or res.outcome ~= OUT_CRIT then return end
    F2:schedule(F2.now + BATCH, E.PRI_DOT, gain)
  end)
end

FX.vindication = function(F, e)
  local debuff = F.T.auras[e.target_aura]
  if not debuff then return end
  local function gain(F2) F2:activate(debuff) end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit ~= F2.P or sp.flags.SpellFlagProc or not is_melee(sp) or not landed(res) then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    F2:schedule(F2.now + BATCH, E.PRI_DOT, gain)
  end)
end

-- Unsealed Wrath: each landed swing stores the active seal in its Echo. A swing
-- under another seal spends the other Echoes, one seal strike per stack.
FX.unsealed_wrath = function(F, e)
  local p = Pal(F)
  for _, x in ipairs(e.echoes or {}) do
    local aura = F.P.auras[x.aura]
    if aura then p.echoes[#p.echoes + 1] = { aura = aura, name = x.seal } end
  end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit ~= F2.P or sp.flags.SpellFlagProc or not is_white(sp) or not landed(res) then return end
    local wf = F2.windfury
    if wf and wf.extra == sp then return end
    local active = active_seal(F2)
    if not active then return end
    local q = F2.paladin
    local own
    for _, echo in ipairs(q.echoes) do
      if echo.name == active.kind then
        own = echo
      elseif echo.aura.active then
        local stacks, stored = echo.aura.stacks, echo.seal
        echo.seal = nil
        F2:deactivate(echo.aura)
        if stored then
          for _ = 1, stacks do seal_proc(F2, stored, res.target, true) end
        end
      end
    end
    if own then
      own.seal = active
      F2:activate(own.aura)
      F2:add_stack(own.aura)
    end
  end)
end

for _, k in ipairs({ "righteous_fury", "paladin_heals" }) do FX[k] = E.noop end
