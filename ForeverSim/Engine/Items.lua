-- SpecSim: effects that items, enchants and set bonuses bring, beyond the ones the standard
-- characters already wear. Rules follow the MythicSim Forever engine (MIT), see LICENSE-THIRD-PARTY.txt.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX = E.effects
local random, landed = E.random, E.landed
local PRI_DOT = E.PRI_DOT

local function chance_map(F, list)
  local map = {}
  for _, c in ipairs(list or {}) do
    local sp = F.spells[c.spell + 1]
    if sp then map[sp] = c.chance end
  end
  return map
end

local function item_spell(F, e)
  return (e.item_id and e.item_id ~= 0 and F.spell_by_key["i" .. e.item_id])
    or (e.spell_id and e.spell_id ~= 0 and F.spell_by_key["s" .. e.spell_id])
end

local function has(list, name)
  for _, v in ipairs(list or {}) do if v == name then return true end end
  return false
end

-- An aura that speeds up swings, shots and casts while it is up.
local function speed_aura(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return nil end
  local function turn(F2, on)
    local m, r, c = e.melee_multiplier or 1, e.ranged_multiplier or 1, e.cast_multiplier or 1
    if not on then m, r, c = 1 / m, 1 / r, 1 / c end
    if m ~= 1 and F2.multiply_melee_speed then F2:multiply_melee_speed(m) end
    if r ~= 1 and F2.multiply_ranged_speed then F2:multiply_ranged_speed(r) end
    if c ~= 1 then E.multiply_cast_speed(F2, c) end
  end
  F:aura_hook(aura, "on_gain", function(F2) turn(F2, true) end)
  F:aura_hook(aura, "on_expire", function(F2) turn(F2, false) end)
  return aura
end

FX.speed_aura = function(F, e) speed_aura(F, e) end

FX.speed_on_use = function(F, e)
  local aura = speed_aura(F, e)
  local sp = item_spell(F, e)
  if aura and sp then sp.apply = function(F2) F2:activate(aura) end end
end

-- A weapon proc that lowers the target's armor, one stack at a time.
FX.armor_debuff_proc = function(F, e)
  local chances = chance_map(F, e.chances)
  local trigger = F.P.auras[e.trigger_aura]
  local aura = F.T.auras[e.aura]
  if not aura or not F.add_target_armor then return end
  local by = e.armor_by_stacks or {}
  F:aura_hook(aura, "on_stacks", function(F2, a, old, new)
    local was, now = by[math.min(old, #by - 1) + 1] or 0, by[math.min(new, #by - 1) + 1] or 0
    if now ~= was then F2:add_target_armor(now - was) end
  end)
  local function fire(F2)
    for _, label in ipairs(e.blocked_by or {}) do
      local other = F2.T.auras[label]
      if other and other.active then return end
    end
    F2:activate(aura)
    F2:add_stack(aura)
  end
  F:hook("spell_hit", function(F2, sp, res)
    local c = chances[sp]
    if not c or not landed(res) then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if random() >= c then return end
    if trigger then F2:icd_use(trigger) end
    if e.immediate then fire(F2) else F2:schedule(F2.now + E.BATCH, PRI_DOT, fire) end
  end)
end

-- A chance on hit or on cast to turn on a stat buff.
FX.spell_data_stat_proc = function(F, e)
  if e.struck then return end  -- only when the boss hits you: not in a damage fight
  local aura, trigger = F.P.auras[e.aura], F.P.auras[e.trigger_aura]
  if not aura then return end
  local hears = E.index_set(F, e.trigger_spells or {})
  local function fire(F2)
    F2:activate(aura)
    if e.add_stack then F2:add_stack(aura) end
  end
  local function heard(F2, sp, res)
    if not hears[sp] then return end
    if res then
      if e.landed_only and not landed(res) then return end
      if e.require_damage and (res.damage or 0) == 0 then return end
    end
    if trigger and not F2:icd_ready(trigger) then return end
    local c = e.proc_chance or 0
    if e.cast_time_ppm then c = e.cast_time_ppm * math.max(sp.cast_time or 0, 1500000) / 60000000 end
    if c < 1 and random() >= c then return end
    if trigger then F2:icd_use(trigger) end
    F2:schedule(F2.now + E.BATCH, PRI_DOT, fire)
  end
  local cb = e.callbacks or {}
  if #cb == 0 or has(cb, "on_spell_hit_dealt") or has(cb, "on_heal_dealt") then F:hook("spell_hit", heard) end
  if has(cb, "on_periodic_damage_dealt") then F:hook("periodic", heard) end
  if has(cb, "on_cast_complete") then F:hook("cast_complete", function(F2, sp) heard(F2, sp, nil) end) end
end

-- An item use that hits the target, with or without damage over time after it.
FX.damage_on_use = function(F, e)
  local sp = e.spell and F.spells[e.spell + 1]
  if not sp then return end
  local d, p = e.direct, e.periodic
  sp.apply = function(F2, s, target)
    local hit = true
    if d then
      local kind = (d.outcome == "magic_hit_and_crit" or d.outcome == "hitcrit") and "hitcrit" or "hit"
      local res = F2:calc_damage(s, target, F2:effect_roll(d.average or 0, d.variance or 0) * (d.scale or 1), kind)
      F2:deal_damage(s, res, false)
      hit = landed(res)
    end
    if p and s.dot and hit then
      s.dot.tick_base = p.tick_base
      F2:apply_dot(s.dot)
    end
  end
end

-- Hits that give a resource back.
local function resource_proc(F, e)
  if e.struck then return end
  local chances = chance_map(F, e.chances)
  local trigger = F.P.auras[e.trigger_aura]
  local function fire(F2)
    if e.energy and e.energy ~= 0 and F2.add_energy then F2:add_energy(e.energy) end
    if e.mana and e.mana ~= 0 and F2.P.has_mana then F2:add_mana(e.mana, "energize") end
    if e.rage and e.rage ~= 0 and F2.add_rage then F2:add_rage(e.rage) end
  end
  F:hook("spell_hit", function(F2, sp, res)
    local c = chances[sp]
    if not c or not landed(res) then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if c < 1 and random() >= c then return end
    if trigger then F2:icd_use(trigger) end
    F2:schedule(F2.now + (e.delay or E.BATCH), PRI_DOT, fire)
  end)
end
FX.mana_proc = resource_proc
FX.energy_proc = resource_proc
FX.health_rage_proc = resource_proc

-- Casts that give mana back.
FX.mana_on_cast = function(F, e)
  if not F.P.has_mana then return end
  local trigger = F.P.auras[e.trigger_aura]
  local gain = {}
  for _, s in ipairs(e.spells or {}) do
    local sp = F.spells[s.spell + 1]
    if sp then gain[sp] = s.mana end
  end
  if e.crit_only then return end  -- heals that crit: not in a damage fight
  F:hook("cast_complete", function(F2, sp)
    local mana = gain[sp]
    if not mana then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if (e.proc_chance or 1) < 1 and random() >= e.proc_chance then return end
    if trigger then F2:icd_use(trigger) end
    F2:schedule(F2.now + E.BATCH, PRI_DOT, function(F3) F3:add_mana(mana, "energize") end)
  end)
end

-- An item use whose buff gains a stack now and one more every period (Jom Gabbar).
FX.stacking_on_use = function(F, e)
  local aura = F.P.auras[e.aura]
  local sp = item_spell(F, e)
  if not aura or not sp then return end
  local run = 0
  local function tick(F2, mine, left)
    if mine ~= run or not aura.active then return end
    F2:add_stack(aura)
    if left > 1 then F2:schedule(F2.now + e.period, PRI_DOT, function(F3) tick(F3, mine, left - 1) end) end
  end
  sp.apply = function(F2)
    run = run + 1
    F2:activate(aura)
    tick(F2, run, e.ticks or 1)
  end
  F:hook("reset", function() run = run + 1 end)
end

-- An item use that opens a window in which a stat buff gains or loses stacks.
FX.stacking_cd_on_use = function(F, e)
  local stat, window = F.P.auras[e.stat_aura], F.P.auras[e.window_aura]
  local sp = item_spell(F, e)
  if not stat or not window or not sp then return end
  sp.apply = function(F2) F2:activate(window) end
  F:aura_hook(window, "on_gain", function(F2)
    F2:activate(stat)
    if e.decay and stat.max_stacks > 0 then F2:set_stacks(stat, stat.max_stacks) end
  end)
  F:aura_hook(window, "on_expire", function(F2) F2:deactivate(stat) end)
  local hears = E.index_set(F, e.trigger_spells or {})
  local chances = e.chances and chance_map(F, e.chances)
  local function move(F2)
    if not window.active or not stat.active then return end
    if e.decay then
      if stat.stacks > 1 then F2:set_stacks(stat, stat.stacks - 1) end
    else
      F2:add_stack(stat)
    end
  end
  local function heard(F2, spell, res)
    if not window.active then return end
    local c
    if chances then c = chances[spell] elseif hears[spell] then c = e.proc_chance or 1 end
    if not c then return end
    if res then
      if e.landed_only and not landed(res) then return end
      if e.require_damage and (res.damage or 0) == 0 then return end
    end
    if c < 1 and random() >= c then return end
    F2:schedule(F2.now + E.BATCH, PRI_DOT, move)
  end
  local cb = e.callbacks or {}
  if #cb == 0 or has(cb, "on_spell_hit_dealt") or has(cb, "on_heal_dealt") then F:hook("spell_hit", heard) end
  if has(cb, "on_cast_complete") then F:hook("cast_complete", function(F2, spell) heard(F2, spell, nil) end) end
end

-- An item use whose buff changes some spells while it is up.
FX.spell_mod_aura_on_use = function(F, e)
  local aura = F.P.auras[e.aura]
  local sp = item_spell(F, e)
  if not aura or not sp then return end
  local function turn(F2, sign)
    for _, c in ipairs(e.changes or {}) do
      local target, fn = F2.spells[c.spell + 1], E.mod_apply[c.kind]
      if target and fn then fn(target, c.value, sign) end
    end
  end
  F:aura_hook(aura, "on_gain", function(F2) turn(F2, 1) end)
  F:aura_hook(aura, "on_expire", function(F2) turn(F2, -1) end)
  sp.apply = function(F2) F2:activate(aura) end
end

FX.spell_cost_aura_on_use = function(F, e)
  local aura = F.P.auras[e.aura]
  local sp = item_spell(F, e)
  if not aura or not sp then return end
  local function turn(F2, sign)
    for _, c in ipairs(e.cost_changes or {}) do
      local target = F2.spells[c.spell + 1]
      if target and target.cost then target.cost.flat = target.cost.flat + sign * (c.flat or 0) end
    end
  end
  F:aura_hook(aura, "on_gain", function(F2) turn(F2, 1) end)
  F:aura_hook(aura, "on_expire", function(F2) turn(F2, -1) end)
  sp.apply = function(F2) F2:activate(aura) end
end

---------------------------------------------------------------------------
-- single items and sets with rules of their own
---------------------------------------------------------------------------
-- Thunderfury: a nature strike, and a debuff that lowers the target's nature resistance.
FX.thunderfury = function(F, e)
  local chances = chance_map(F, e.chances)
  local trigger = F.P.auras[e.trigger_aura]
  local strike = e.strike_spell and F.spells[e.strike_spell + 1]
  local debuff = F.T.auras[e.resistance_aura]
  if not strike or not next(chances) then return end
  if debuff then
    local function shift(F2, d)
      local st = F2.T.stats
      st.NatureResistance = (st.NatureResistance or 0) + d
    end
    local on = false
    F:aura_hook(debuff, "on_gain", function(F2) if not on then on = true; shift(F2, e.nature_resistance or 0) end end)
    F:aura_hook(debuff, "on_expire", function(F2) if on then on = false; shift(F2, -(e.nature_resistance or 0)) end end)
    F:hook("reset", function() on = false end)
  end
  strike.apply = function(F2, s, target)
    local res = F2:calc_damage(s, target, e.strike_damage or 0, "hitcrit")
    F2:deal_damage(s, res, false)
    if debuff then F2:activate(debuff) end
  end
  local function fire(F2) F2:cast(strike, F2.T) end
  F:hook("spell_hit", function(F2, sp, res)
    local c = chances[sp]
    if not c or not landed(res) then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if random() >= c then return end
    if trigger then F2:icd_use(trigger) end
    F2:schedule(F2.now + E.BATCH, PRI_DOT, fire)
  end)
end

-- Sulfuras, Hand of Ragnaros: a fireball on hit that leaves a burn.
FX.sulfuras_hand_of_ragnaros = function(F, e)
  local chances = chance_map(F, e.chances)
  local trigger = F.P.auras[e.trigger_aura]
  local ball = e.fireball_spell and F.spells[e.fireball_spell + 1]
  if not ball or not next(chances) then return end
  ball.apply = function(F2, s, target)
    local res = F2:calc_damage(s, target, F2:roll(e.roll_min, e.roll_max), "hit")
    F2:deal_damage(s, res, false)
    if landed(res) and s.dot then
      s.dot.tick_base = e.dot_base
      F2:apply_dot(s.dot)
    end
  end
  F:hook("spell_hit", function(F2, sp, res)
    local c = chances[sp]
    if not c or not landed(res) then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if random() >= c then return end
    if trigger then F2:icd_use(trigger) end
    F2:cast(ball, res.target or F2.T)
  end)
end

-- Blade of Hanna: swings build stacks; at the top they turn into a strike and a buff.
FX.blade_of_hanna = function(F, e)
  local stacks, buff = F.P.auras[e.stacks_aura], F.P.auras[e.buff_aura]
  local strike = e.strike_spell and F.spells[e.strike_spell + 1]
  local hears = E.index_set(F, e.trigger_spells or {})
  if not stacks or not next(hears) then return end
  if strike and F.calc_physical then
    strike.apply = function(F2, s, target)
      F2:deal_damage(s, F2:calc_physical(s, target, e.damage or 0, "special"), false)
    end
  end
  F:hook("spell_hit", function(F2, sp, res)
    if not hears[sp] then return end
    if not e.every_swing and not landed(res) then return end
    F2:activate(stacks)
    if stacks.max_stacks > 0 and stacks.stacks + 1 >= stacks.max_stacks then
      F2:deactivate(stacks)
      if strike and strike.apply then F2:cast(strike, res.target or F2.T) end
      if buff then F2:activate(buff) end
    else
      F2:add_stack(stacks)
    end
  end)
end

-- Enchant Weapon - Revelation: a hit that did not crit can make the next spell crit.
FX.revelation = function(F, e)
  local buff = F.P.auras[e.aura]
  local hit_icd, tick_icd = F.P.auras[e.trigger_aura], F.P.auras[e.ticks_trigger_aura]
  if not buff then return end
  local hits, ticks = E.index_set(F, e.hit_spells or {}), E.index_set(F, e.tick_spells or {})
  local consuming, channels = E.index_set(F, e.consuming_spells or {}), E.index_set(F, e.channel_spells or {})
  local affected = E.index_list(F, e.affected_spells or {})
  local on, last_spell, last_time = false, nil, -1
  local function turn(want)
    if on == want then return end
    on = want
    local d = (want and 1 or -1) * (e.bonus_crit_percent or 0)
    for _, sp in ipairs(affected) do sp.bonus_crit_percent = sp.bonus_crit_percent + d end
  end
  F:aura_hook(buff, "on_gain", function() turn(true) end)
  F:aura_hook(buff, "on_expire", function() turn(false) end)
  F:hook("reset", function() on, last_spell, last_time = false, nil, -1 end)
  local function fire(F2) F2:activate(buff) end
  local function heard(set, icd)
    return function(F2, sp, res)
      if not set[sp] or not landed(res) or res.outcome == E.OUT_CRIT or (res.damage or 0) <= 0 then return end
      if e.per_wave then
        if last_spell == sp and last_time == F2.now then return end
        last_spell, last_time = sp, F2.now
      end
      if icd and not F2:icd_ready(icd) then return end
      local crit = math.min(1, math.max(0, (F2.P.stats.SpellCritPercent or 0) / 100))
      local c = (e.chance_at_no_crit or 0) * (1 - crit)
      if c < 1 and random() > c then return end
      if icd then F2:icd_use(icd) end
      F2:schedule(F2.now + (e.delay or E.BATCH), PRI_DOT, fire)
    end
  end
  F:hook("spell_hit", heard(hits, hit_icd))
  F:hook("periodic", heard(ticks, tick_icd))
  if e.per_wave then
    local function spend(F2) if buff.active then F2:deactivate(buff) end end
    F.channel_tick_spends = function(_, dot)
      if channels[dot.sp] and buff.active then return spend end
    end
  end
  F:hook("cast_complete", function(F2, sp)
    if consuming[sp] and buff.active then F2:deactivate(buff) end
  end)
end

-- Second Wind: mana back over ten seconds, used once enough mana is missing.
FX.second_wind = function(F, e)
  local sp = item_spell(F, e)
  if not sp or not F.P.has_mana then return end
  local run = 0
  local function tick(F2, mine, left)
    if mine ~= run then return end
    F2:add_mana(e.mana or 0, sp.key)
    if left > 1 then F2:schedule(F2.now + e.period, PRI_DOT, function(F3) tick(F3, mine, left - 1) end) end
  end
  sp.apply = function(F2)
    run = run + 1
    local mine = run
    F2:schedule(F2.now + e.period, PRI_DOT, function(F3) tick(F3, mine, e.ticks or 1) end)
  end
  sp.should_activate = function(F2) return F2.P.max_mana - F2.P.mana >= (e.min_deficit or 0) end
  F:hook("reset", function() run = run + 1 end)
end

-- Beaststalker and similar: shots that sometimes give mana back.
FX.hunter_set_mana_proc = function(F, e)
  if not F.P.has_mana then return end
  local hears = E.index_set(F, e.spells or {})
  local trigger = F.P.auras[e.trigger_aura]
  local function fire(F2) F2:add_mana(e.mana or 0, "energize") end
  F:hook("spell_hit", function(F2, sp, res)
    if not hears[sp] or not landed(res) then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if random() >= (e.proc_chance or 0) then return end
    if trigger then F2:icd_use(trigger) end
    F2:schedule(F2.now + (e.delay or E.BATCH), PRI_DOT, fire)
  end)
end

-- Only matter when the boss hits you, which a damage fight leaves out.
FX.battlegear_of_might_rage = E.noop or function() end
FX.cheat_death = FX.battlegear_of_might_rage
FX.health_on_cast = FX.battlegear_of_might_rage
