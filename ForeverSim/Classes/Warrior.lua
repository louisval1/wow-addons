-- SpecSim: Warrior spells and talents.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX, B = E.effects, E.behaviors
local landed = E.landed
local OUT_CRIT, OUT_DODGE, OUT_MISS = E.OUT_CRIT, E.OUT_DODGE, E.OUT_MISS
local random = E.random
local US, BATCH, INF = E.US, E.BATCH, E.INF

E.agents.ClassWarrior = {}

local function W(F)
  local w = F.warrior
  if not w then
    w = { stance = "none", queued = {}, strikes = {} }
    F.warrior = w
  end
  return w
end

local function spell(F, id) return F.spell_by_key["s" .. id] end

local function also(sp, fn)
  local prev = sp.extra_condition
  sp.extra_condition = function(F, s)
    if prev and not prev(F, s) then return false end
    return fn(F, s)
  end
end

local function is_melee(sp)
  local pm = sp.proc_mask
  return pm.ProcMaskMeleeMHAuto or pm.ProcMaskMeleeOHAuto or pm.ProcMaskMeleeMHSpecial or pm.ProcMaskMeleeOHSpecial
end
local function is_white(sp) return sp.proc_mask.ProcMaskMeleeMHAuto or sp.proc_mask.ProcMaskMeleeOHAuto end
local function is_special(sp) return sp.proc_mask.ProcMaskMeleeMHSpecial or sp.proc_mask.ProcMaskMeleeOHSpecial end
local function is_strike(sp) return sp.class_spell == "heroic_strike" or sp.class_spell == "cleave" end

-- stances -----------------------------------------------------------------------------
local STANCE_RULES = {
  whirlwind = { berserker = true }, recklessness = { berserker = true }, berserker_rage = { berserker = true },
  pummel = { berserker = true }, intercept = { berserker = true },
  mocking_blow = { battle = true }, disarm = { defensive = true },
  execute = { berserker = true, battle = true }, hamstring = { berserker = true, battle = true },
  rend = { battle = true, defensive = true }, overpower = { battle = true }, spearing_strike = { battle = true },
  revenge = { defensive = true }, thunder_clap = { battle = true, defensive = true }, taunt = { defensive = true },
  retaliation = { battle = true }, sweeping_strikes = { battle = true }, shield_wall = { defensive = true },
  shield_block = { defensive = true },
}

FX.warrior_stances = function(F, e)
  local w = W(F)
  w.default_stance = e.default_stance
  -- Berserker Stance makes the warrior take more damage
  F.self_damage_taken_extra = function(F2) return F2.warrior.stance == "berserker" and 1.1 or 1 end
  for _, st in ipairs(e.stances or {}) do
    local aura = F.P.auras[st.aura]
    local sp = spell(F, st.spell_id)
    if aura and sp then
      local name = st.stance
      also(sp, function(F2) return F2.warrior.stance ~= name end)
      sp.apply = function(F2)
        F2:activate(aura)
        local P = F2.P
        if P.rage > e.max_retained_rage then F2:spend_rage(P.rage - e.max_retained_rage) end
        F2.warrior.stance = name
      end
    end
  end
  for _, sp in ipairs(F.spells) do
    local rule = STANCE_RULES[sp.class_spell or ""]
    if rule then also(sp, function(F2) return rule[F2.warrior.stance] == true end) end
  end
  F:hook("reset", function(F2)
    local w2 = F2.warrior
    w2.stance = w2.default_stance
    w2.current = nil
    for k in pairs(w2.queued) do w2.queued[k] = false end
    w2.flurry_spent_sp, w2.flurry_spent_at = nil, nil
    w2.enrage_strong = false
  end)
end

-- Heroic Strike and Cleave wait for the next main hand swing and replace it ------------------
FX.heroic_strike_queue = function(F, e)
  local w = W(F)
  local delay = e.queue_delay or 0
  local timer = "hs-queue"
  for i, st in ipairs(e.strikes or {}) do
    local strike = spell(F, st.spell_id)
    local button = F.spell_by_key["s" .. st.spell_id .. ":1"]
    local aura = F.P.auras[st.queue_aura]
    if strike and button and aura then
      w.strikes[i] = { sp = strike, aura = aura, base = st.base_damage }
      also(button, function(F2)
        local w2, P = F2.warrior, F2.P
        return w2.current == nil and not w2.queued[i] and P.rage >= F2:current_cost(strike)
          and P.hardcast_expires <= F2.now and (F2.timers[timer] or -INF) <= F2.now
      end)
      local function arm(F2)
        F2:activate(aura)
        F2.warrior.queued[i] = false
      end
      button.apply = function(F2)
        if (F2.timers[timer] or -INF) > F2.now then return end
        F2.warrior.queued[i] = true
        F2.timers[timer] = F2.now + delay
        F2:schedule(F2.now + delay, E.PRI_GCD, arm)
      end
      F:aura_hook(aura, "on_gain", function(F2)
        local w2 = F2.warrior
        if w2.current and w2.current ~= i then F2:deactivate(w2.strikes[w2.current].aura) end
        w2.current = i
      end)
      F:aura_hook(aura, "on_expire", function(F2) F2.warrior.current = nil end)
      strike.apply = function(F2, s, target)
        local res = F2:calc_physical(s, target, st.base_damage + F2:mh_weapon_damage(), "weapon_special")
        if not landed(res) then F2:refund(s) end
        local w2 = F2.warrior
        if w2.current then F2:deactivate(w2.strikes[w2.current].aura) end
        F2:deal_damage(s, res, false)
      end
    end
  end
  F:hook("reset", function(F2) F2.timers[timer] = -INF end)
  -- the swing itself: a queued strike takes its place if it can still be paid for
  local function replace(F2, swing)
    local w2 = F2.warrior
    local cur = w2.current and w2.strikes[w2.current]
    if not cur or not cur.aura.active then return swing end
    if not F2:can_cast(cur.sp) then
      F2:deactivate(cur.aura)
      return swing
    end
    return cur.sp
  end
  w.replace_swing = replace
  local mh = F.autos and F.autos.mh
  if mh then mh.before = function(F2, a) return replace(F2, a.sp) end end
end

-- abilities ---------------------------------------------------------------------------
local function simple_strike(F, sp, base_fn, kind, no_refund)
  sp.apply = function(F2, s, target)
    local res = F2:calc_physical(s, target, base_fn(F2), kind)
    F2:deal_damage(s, res, false)
    if not no_refund and not landed(res) then F2:refund(s) end
  end
end

FX.mortal_strike = function(F, e)
  local sp = spell(F, e.spell_id)
  if sp then simple_strike(F, sp, function(F2) return e.weapon_share * (e.base_damage + F2:mh_normalized_damage()) end, "weapon_special") end
end

FX.bloodthirst = function(F, e)
  local sp = spell(F, e.spell_id)
  if sp then simple_strike(F, sp, function(F2) return e.base_damage + e.attack_power_share * F2:melee_attack_power() end, "special") end
end

FX.slam = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  simple_strike(F, sp, function(F2) return e.base_damage + F2:mh_weapon_damage() end, "weapon_special")
  if e.stops_swings then sp.stops_swings = true end
end

local function flat_strike(F, e)
  local sp = spell(F, e.spell_id)
  if sp then simple_strike(F, sp, function() return e.base_damage end, "special") end
end
FX.hamstring = flat_strike
FX.pummel = flat_strike
FX.shield_bash = flat_strike
FX.mocking_blow = flat_strike

FX.overpower = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  W(F).overpower = e
  also(sp, function(F2)
    local win = F2.warrior.overpower_window
    return win ~= nil and win.active
  end)
  sp.apply = function(F2, s, target)
    local res = F2:calc_physical(s, target, e.base_damage + F2:mh_normalized_damage(), "special_no_avoid")
    F2:deal_damage(s, res, false)
    local win = F2.warrior.overpower_window
    if win then F2:deactivate(win) end
    if not landed(res) then F2:refund(s) end
  end
end

FX.overpower_window = function(F, e)
  local w = W(F)
  local win = F.P.auras[e.aura]
  w.overpower_window = win
  if not win then return end
  F:hook("spell_hit", function(F2, sp, res)
    if res.outcome == OUT_DODGE and sp.unit == F2.P and not sp.flags.SpellFlagProc then F2:activate(win) end
  end)
end

FX.spearing_strike = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  sp.apply = function(F2, s, target)
    local base = e.weapon_share * F2:mh_normalized_damage()
    if (e.mob_multiplier or 1) ~= 1 then base = base * e.mob_multiplier end
    local res = F2:calc_physical(s, target, base, "weapon_special")
    F2:deal_damage(s, res, false)
    if e.rage_gain then F2:add_rage(e.rage_gain) elseif not landed(res) then F2:refund(s) end
  end
end

FX.execute = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  also(sp, function(F2) return F2.execute_phase <= 20 end)
  sp.apply = function(F2, s, target)
    local P = F2.P
    local extra = math.min(P.rage, P.max_rage - F2:current_cost(s))
    if not e.extra_rage_on_landed then F2:spend_rage(extra) end
    if e.cast_attack_rolls_windfury_totem and F2.windfury and F2.windfury.roll then
      local probe = F2:calc_outcome(s, target, "special_hit_quiet")
      F2.windfury.roll(F2, s, probe)
    end
    local res = F2:calc_physical(s, target, e.base_damage + e.damage_per_rage * extra, "special")
    if e.extra_rage_on_landed then
      if landed(res) then F2:spend_rage(extra) end
      F2:deal_damage(s, res, false)
      return
    end
    F2:deal_damage(s, res, false)
    if not landed(res) then F2:refund(s) end
  end
end

FX.whirlwind = function(F, e)
  local main = F.spell_by_key["s" .. e.spell_id .. ":1"]
  local off = e.off_hand and F.spell_by_key["s" .. e.spell_id .. ":2"]
  if not main then return end
  local bonus = 1 + (e.closest_bonus or 0)
  main.apply = function(F2, s, target)
    local res = F2:calc_physical(s, target, F2:mh_normalized_damage(), "weapon_special")
    res.damage = res.damage * bonus
    F2:deal_damage(s, res, false)
    if off then F2:cast(off, target) end
  end
  if off then
    off.apply = function(F2, s, target)
      local res = F2:calc_physical(s, target, F2:oh_normalized_damage(), "weapon_special")
      res.damage = res.damage * bonus
      F2:deal_damage(s, res, false)
    end
  end
end

FX.rend = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp or not sp.dot then return end
  W(F).rend = sp.dot
  local kind = e.tick_can_crit and (e.tick_magic and "tickcrit" or "tickphys") or "tick"
  sp.dot.on_tick = function(F2, d)
    F2:periodic_tick(d, e.tick_base + e.attack_power_per_tick * F2:melee_attack_power(), kind)
  end
  sp.apply = function(F2, s, target)
    local res = F2:calc_outcome(s, target, "special_hit")
    F2:deal_damage(s, res, false)
    if landed(res) then F2:apply_dot(s.dot) else F2:refund(s) end
  end
end

-- Sunder Armor: no damage, a stack of the armor debuff when it lands. A raid that keeps its own
-- up leaves nothing for ours to add.
FX.sunder_armor = function(F, e)
  local sp = spell(F, e.spell_id)
  local own = F.T.auras[e.aura]
  if not sp or not own then return end
  sp.apply = function(F2, s, target)
    if (e.threat_per_attack_power or 0) ~= 0 then
      s.flat_threat_bonus = e.flat_threat + e.threat_per_attack_power * F2:melee_attack_power()
    end
    local res = F2:calc_outcome(s, target, "special_hit")
    F2:deal_damage(s, res, false)
    if not landed(res) then F2:refund(s) return end
    if e.blocked and not own.active then return end
    F2:activate(own)
    if own.active then F2:add_stack(own) end
  end
end

-- rage tools --------------------------------------------------------------------------
FX.bloodrage = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  local function tick(F2, left)
    F2:add_rage(e.rage_per_tick)
    if left > 1 then F2:schedule(F2.now + e.period, E.PRI_GCD, tick, left - 1) end
  end
  sp.apply = function(F2)
    F2:add_rage(e.instant_rage, e.instant_threat_unscaled)
    if e.ticks > 0 then F2:schedule(F2.now + e.period, E.PRI_GCD, tick, e.ticks) end
  end
  sp.should_activate = function(F2) return F2.P.rage < e.rage_threshold end
end

FX.berserker_rage = function(F, e)
  local sp = spell(F, e.spell_id)
  local aura = F.P.auras[e.aura]
  if not sp then return end
  sp.apply = function(F2)
    if e.rage_gain > 0 then F2:add_rage(e.rage_gain) end
    if aura then F2:activate(aura) end
  end
  sp.should_activate = function(F2) return e.rage_gain > 0 and F2.P.rage + e.rage_gain <= F2.P.max_rage end
end

FX.anger_management = function(F, e)
  local function tick(F2)
    if F2.now > 0 then F2:add_rage(e.rage) end
    F2:schedule(F2.now + e.period, E.PRI_GCD, tick)
  end
  F:hook("begin", function(F2, start) F2:schedule(start + e.period, E.PRI_GCD, tick) end)
end

FX.unbridled_wrath = function(F, e)
  local function grant(F2) F2:add_rage(e.rage) end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit ~= F2.P or sp.flags.SpellFlagProc or not is_white(sp) then return end
    if is_special(sp) and not (e.strikes_proc and is_strike(sp)) then return end
    if not landed(res) or res.damage == 0 then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    F2:schedule(F2.now + BATCH, E.PRI_DOT, grant)
  end)
end

FX.reckless_swings = function(F, e)
  local sp = spell(F, e.spell_id)
  local aura = F.P.auras[e.aura]
  if not sp or not aura then return end
  sp.apply = function(F2)
    F2:activate(aura)
    F2:set_stacks(aura, e.charges)
  end
  local function grant(F2)
    F2:add_rage(e.rage)
    F2:remove_stack(aura)
  end
  F:hook("spell_hit", function(F2, s, res)
    if s.unit ~= F2.P or s.flags.SpellFlagProc or not is_white(s) then return end
    if is_special(s) and not is_strike(s) then return end
    if not landed(res) or res.damage == 0 or not aura.active then return end
    F2:schedule(F2.now + BATCH, E.PRI_DOT, grant)
  end)
end

-- cooldowns -----------------------------------------------------------------------------
FX.recklessness = function(F, e)
  local sp = spell(F, e.spell_id)
  local aura = F.P.auras[e.aura]
  if sp and aura then sp.apply = function(F2) F2:activate(aura) end end
end

FX.death_wish = function(F, e)
  local sp = spell(F, e.spell_id)
  local aura = F.P.auras[e.aura]
  if not sp or not aura then return end
  sp.apply = function(F2)
    F2:activate(aura)
    F2:wait_until(F2.now + (e.wait or 0))
  end
  F:aura_hook(aura, "on_gain", function(F2)
    local m = F2.P.school_damage_dealt_multiplier
    m.physical = m.physical * e.physical_multiplier
  end)
  F:aura_hook(aura, "on_expire", function(F2)
    local m = F2.P.school_damage_dealt_multiplier
    m.physical = m.physical / e.physical_multiplier
  end)
end

FX.battle_shout = function(F, e)
  local sp = spell(F, e.spell_id)
  local aura = F.P.auras[e.aura]
  if not sp or not aura then return end
  local others = {}
  for _, a in ipairs(F.exclusive and F.exclusive.BattleShout or {}) do
    if a ~= aura then others[#others + 1] = a end
  end
  also(sp, function(F2)
    if aura.active then return F2:remaining(aura) <= e.refresh_threshold end
    for _, a in ipairs(others) do
      if a.active then return e.value >= (a.exclusive_priority or 0) end
    end
    return true
  end)
  sp.apply = function(F2, s)
    s.metrics.hits = s.metrics.hits + 1
    F2:activate(aura)
  end
end

FX.sweeping_strikes = function(F, e)
  local sp = F.spell_by_key["s" .. e.spell_id]
  for _, s in ipairs(F.spells) do
    if s.class_spell == "sweeping_strikes" then s.should_activate = function() return false end end
  end
end

-- talents -------------------------------------------------------------------------------
FX.deep_wounds = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp or not sp.dot then return end
  local dot = sp.dot
  dot.ap_share = 0
  local kind = e.tick_can_crit and (e.tick_magic and "tickcrit" or "tickphys") or "tick"
  dot.on_tick = function(F2, d) F2:snapshot_tick(d, kind) end
  local w = W(F)
  sp.apply = function(F2, s, target)
    local res = F2:calc_outcome(s, target, "always")
    s.metrics.hits = s.metrics.hits - 1
    F2:deal_damage(s, res, false)
    local owed = dot.aura.active and (dot.snapshot_base * dot.remaining_ticks) or 0
    F2:apply_dot_keeping_tick_timer(dot)
    local A = F2.autos
    local weapon = (w.deep_off and A.oh and A.oh.weapon) or (A.mh and A.mh.weapon) or F2.P.melee.main_hand
    local average = (weapon.base_damage_min + weapon.base_damage_max) / 2
    dot.snapshot_base = (average * e.share + owed) / dot.remaining_ticks
    dot.snapshot_ap, dot.snapshot_spell_power, dot.reads_spell_power = 0, 0, false
  end
  F:hook("spell_hit", function(F2, s, res)
    if res.outcome ~= OUT_CRIT or s.unit ~= F2.P or s.flags.SpellFlagProc or s.proc_mask.ProcMaskEmpty then return end
    if not s.physical then return end
    local pm = s.proc_mask
    w.deep_off = (pm.ProcMaskMeleeOHAuto or pm.ProcMaskMeleeOHSpecial) and F2.autos.oh ~= nil
    F2:cast(sp, res.target or F2.T)
    w.deep_off = false
  end)
end

FX.bloodthrill = function(F, e)
  local w = W(F)
  local function open(F2)
    local win = F2.warrior.overpower_window
    if not win then return end
    F2:activate(win)
    win.expires = F2.now + e.window
    if win.expires < F2.min_expire then F2.min_expire = win.expires end
  end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit ~= F2.P or sp.flags.SpellFlagProc or not landed(res) then return end
    local pm = sp.proc_mask
    if not (pm.ProcMaskMeleeMHAuto or pm.ProcMaskMeleeMHSpecial) then return end
    local swing = (pm.ProcMaskMeleeMHAuto and sp.class_spell ~= "retaliation" and sp.class_spell ~= "retaliation_hit") or is_strike(sp)
    if not swing then return end
    local rend = F2.warrior.rend
    if not rend or not rend.aura.active then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    F2:schedule(F2.now + BATCH, E.PRI_DOT, open)
  end)
end

FX.weaponmaster_sword = function(F, e)
  local w = W(F)
  local extra = F.spell_by_key["oOtherActionAttack:" .. e.extra_attack_tag]
  if not extra then return end
  extra.apply = E.melee_internal.auto_apply("mh")
  local hands = {}
  for _, h in ipairs(e.sword_hands or {}) do hands[h] = true end
  local excluded, once = {}, {}
  for _, k in ipairs(e.excluded_class_spells or {}) do excluded[k] = true end
  for _, k in ipairs(e.once_a_cast_class_spells or {}) do once[k] = true end
  local rolled_at = {}
  F:hook("reset", function() for k in pairs(rolled_at) do rolled_at[k] = nil end end)
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit ~= F2.P or sp.flags.SpellFlagProc or not is_melee(sp) or not landed(res) then return end
    local pm = sp.proc_mask
    local sword = ((hands.main and (pm.ProcMaskMeleeMHAuto or pm.ProcMaskMeleeMHSpecial))
      or (hands.off and (pm.ProcMaskMeleeOHAuto or pm.ProcMaskMeleeOHSpecial))) and not excluded[sp.class_spell or ""]
    if once[sp.class_spell or ""] and rolled_at[sp] == F2.now then sword = false end
    if not sword or sp == extra then return end
    if e.skips_windfury_totem_swing and F2.windfury and F2.windfury.extra == sp then return end
    if once[sp.class_spell or ""] then rolled_at[sp] = F2.now end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    local attack = extra
    local w2 = F2.warrior
    if w2.replace_swing and F2.P.melee.replace_main_hand_swing then attack = w2.replace_swing(F2, extra) end
    F2:cast(attack, res.target or F2.T)
  end)
end

FX.warrior_flurry = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  W(F)
  local speed = e.melee_speed_multiplier
  F:aura_hook(aura, "on_gain", function(F2) F2:multiply_melee_speed(speed) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:multiply_melee_speed(1 / speed) end)
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit ~= F2.P or sp.flags.SpellFlagProc or not is_melee(sp) then return end
    if not (e.every_swing_spends or landed(res)) then return end
    if sp.class_spell == "whirlwind_off_hand" and not e.whirlwind_off_hand_starts then return end
    local strike = is_strike(sp)
    local white = is_white(sp)
    local w = F2.warrior
    if e.strikes_spend_once and strike then
      if w.flurry_spent_sp ~= sp or w.flurry_spent_at ~= F2.now then
        w.flurry_spent_sp, w.flurry_spent_at = sp, F2.now
        if aura.active then F2:remove_stack(aura) end
      end
    end
    if res.outcome == OUT_CRIT then
      F2:activate(aura)
      F2:set_stacks(aura, e.charges)
      return
    end
    if not aura.active then return end
    local spends
    if not e.every_swing_spends then
      spends = white
    elseif strike then
      spends = (not e.strikes_spend_once) and res.outcome == OUT_MISS
    else
      spends = white
    end
    if spends then F2:remove_stack(aura) end
  end)
end

FX.warrior_enrage = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local phys = {}
  for _, sp in ipairs(F.spells) do if sp.physical then phys[#phys + 1] = sp end end
  local mod = F:register_mod("damage_done_flat", e.physical_damage_done, phys)
  local en = { aura = aura, mod = mod, e = e, strong = false }
  W(F).enrage = en
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  F:hook("reset", function(F2)
    en.strong = false
    F2:update_mod(mod, e.physical_damage_done)
  end)
  local function apply(F2, critical)
    local left = aura.active and (aura.expires - F2.now) or 0
    if en.strong and not critical and left >= 3000000 then return end
    if en.strong ~= critical then
      en.strong = critical
      F2:update_mod(mod, critical and e.crit_physical_damage_done or e.physical_damage_done)
    end
    F2:activate(aura)
  end
  -- being hit (here only by the player's own explosives) can enrage
  F:hook("hit_taken", function(F2, damage, crit)
    if damage <= 0 then return end
    local critical = crit and e.crit_physical_damage_done ~= nil
    if not critical and e.proc_chance ~= 1 and random() > e.proc_chance then return end
    F2:schedule(F2.now + E.BATCH, E.PRI_DOT, apply, critical)
  end)
end

local function never(F, e)
  local sp = e.spell_id and spell(F, e.spell_id)
  if sp then sp.should_activate = function() return false end end
end
FX.shield_wall = never

-- ---- Protection: what a tank does while the boss hits back ----
local OUT_BLOCK, OUT_DODGE, OUT_PARRY = E.OUT_BLOCK, E.OUT_DODGE, E.OUT_PARRY

FX.retaliation = function(F, e)
  local sp, hit, aura = spell(F, e.spell_id), spell(F, e.hit_spell_id), F.P.auras[e.aura]
  if not F.tank or not sp or not hit or not aura then return never(F, e) end
  sp.apply = function(F2)
    F2:activate(aura)
    F2:set_stacks(aura, e.charges)
  end
  hit.apply = function(F2, s, target)
    local res = F2:calc_physical(s, target, e.hit_base_damage + F2:mh_weapon_damage(), "special")
    F2:deal_damage(s, res, false)
  end
  F:on_struck(function(F2, res)
    if aura.active and res.landed and res.damage > 0 then
      F2:cast(hit, F2.T)
      F2:remove_stack(aura)
    end
  end)
end

FX.revenge = function(F, e)
  local sp, aura = spell(F, e.spell_id), F.P.auras[e.aura]
  if not F.tank or not sp or not aura then return end
  sp.apply = function(F2, s, target)
    local base = F2:effect_roll(e.damage.average, e.damage.variance) + e.attack_power_share * F2:melee_attack_power()
    local res = F2:calc_physical(s, target, base, "special")
    F2:deal_damage(s, res, false)
    F2:deactivate(aura)
    if not landed(res) then F2:refund(s) end
  end
  F:on_struck(function(F2, res)
    local o = res.outcome
    if o == OUT_BLOCK or o == OUT_DODGE or o == OUT_PARRY then F2:activate(aura) end
  end)
end

FX.shield_slam = function(F, e)
  local sp = spell(F, e.spell_id)
  if not F.tank or not sp then return end
  sp.apply = function(F2, s, target)
    local block = F2:block_reduction()
    local base = F2:effect_roll(e.damage.average, e.damage.variance) + (e.twice_block_value and 2 or 1) * block
    local res = F2:calc_physical(s, target, base, "special")
    F2:deal_damage(s, res, false)
    if not landed(res) then F2:refund(s) end
  end
end

FX.shield_block = function(F, e)
  local sp, aura = spell(F, e.spell_id), F.P.auras[e.aura]
  if not F.tank or not sp or not aura then return end
  sp.apply = function(F2)
    F2:activate(aura)
    F2:set_stacks(aura, aura.max_stacks)
  end
  F:on_struck(function(F2, res)
    if res.outcome == OUT_BLOCK and aura.active then F2:remove_stack(aura) end
  end)
end

FX.thunder_clap = function(F, e)
  local sp, aura = spell(F, e.spell_id), F.T.auras[e.aura]
  if not F.tank or not sp then return end
  sp.apply = function(F2, s, target)
    local res = F2:calc_damage(s, target, e.base_damage + e.attack_power_share * F2:melee_attack_power(), "hitcrit")
    if aura and landed(res) then F2:activate(aura) end
    F2:deal_damage(s, res, false)
  end
  if aura then
    local speed = 1 - e.bid
    F:aura_hook(aura, "on_gain", function(F2) E.multiply_enemy_speed(F2, true, speed) end)
    F:aura_hook(aura, "on_expire", function(F2) E.multiply_enemy_speed(F2, true, 1 / speed) end)
  end
end

FX.demoralizing_shout = function(F, e)
  local sp, aura = F.spells[e.spell + 1], F.T.auras[e.aura]
  if not F.tank or not sp or not aura then return end
  sp.apply = function(F2, s, target)
    local res = F2:calc_outcome(s, target, "hit")
    F2:deal_damage(s, res, false)
    if landed(res) then F2:activate(aura) end
  end
end

FX.rage_on_avoid = function(F, e)
  if not F.tank then return end
  for _, t in ipairs(e.triggers or {}) do
    if not t.needs_block or e.can_block then
      local want = {}
      for _, o in ipairs(t.outcomes) do want[o] = true end
      F:on_struck(function(F2, res)
        local o = res.outcome
        if not ((o == OUT_BLOCK and want.block) or (o == OUT_DODGE and want.dodge) or (o == OUT_PARRY and want.parry)) then return end
        if t.chance ~= 1 and random() > t.chance then return end
        F2:add_rage(t.rage, t.unscaled_threat)
      end)
    end
  end
end

-- Charge (before the pull, in Battle Stance) and Intercept (in Berserker Stance): the warrior
-- runs in at three times the speed and stops just short of the boss. Charge gives rage;
-- Intercept hits when it lands.
FX.warrior_charge = function(F, e)
  local sp, aura = F.spell_by_key["s" .. e.spell_id], F.P.auras[e.aura]
  if not sp then return end
  sp.extra_condition = function(F2)
    local st = F2.warrior.stance
    return F2.now < 0 and (st == "battle" or (e.vanguard and st == "defensive")) and not F2.P.moving
  end
  sp.apply = function(F2)
    if aura then F2:activate(aura) end
    F2:add_rage(e.rage or 0)
    F2:move_to(e.min_range - e.overshoot, e.speed_multiplier, function(F3)
      if aura and aura.active then F3:deactivate(aura) end
    end)
  end
end

FX.warrior_intercept = function(F, e)
  local sp, aura = F.spell_by_key["s" .. e.spell_id], F.P.auras[e.aura]
  if not sp then return end
  sp.extra_condition = function(F2)
    return F2.warrior.stance == "berserker" and not F2.P.moving and F2.P.distance >= e.min_range
  end
  sp.apply = function(F2, s, target)
    if aura then F2:activate(aura) end
    F2:move_to(e.min_range - e.overshoot, e.speed_multiplier, function(F3)
      if aura and aura.active then F3:deactivate(aura) end
      F3:deal_damage(s, F3:calc_damage(s, target or F3.T, e.damage or 0, "always"), false)
    end)
  end
end

for _, k in ipairs({ "thunder_clap", "revenge", "retaliation", "shield_wall", "taunt", "challenging_shout",
  "demoralizing_shout", "intimidating_shout",
  "warrior_disarm", "victory_rush", "pseudo_stat_auras" }) do
  FX[k] = FX[k] or E.noop
end
