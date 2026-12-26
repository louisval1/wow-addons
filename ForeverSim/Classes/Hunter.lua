-- SpecSim: Hunter spells, talents and pet.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local FX, B = E.effects, E.behaviors
local landed = E.landed
local OUT_CRIT = E.OUT_CRIT
local random, floor = E.random, math.floor
local BATCH = E.BATCH

E.agents.ClassHunter = {}

local function spell(F, id) return F.spell_by_key["s" .. id] end

-- Shots are cast faster with ranged attack speed.
local function shot_cast_time(F, sp)
  if sp.cast_time > 0 then return floor(sp.cast_time / F:ranged_haste()) end
end

local function weapon_shot(flat)
  return function(F, sp, target)
    local base = F:ranged_normalized_damage() + flat
    F:deal_damage_after_travel(sp, F:calc_physical(sp, target, base, "ranged"))
  end
end

FX.aimed_shot = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  sp.apply = weapon_shot(e.flat_bonus)
  sp.behavior = { cast_time = shot_cast_time, apply = sp.apply }
end
FX.sniper_shot = FX.aimed_shot

FX.multi_shot = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  sp.apply = weapon_shot(0)
  sp.behavior = { cast_time = shot_cast_time, apply = sp.apply }
end

FX.arcane_shot = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  sp.apply = function(F2, s, target)
    local base = e.base_damage + e.rap_coefficient * F2:ranged_attack_power()
    F2:deal_damage_after_travel(s, F2:calc_damage(s, target, base, "ranged"))
  end
  sp.behavior = { cast_time = shot_cast_time, apply = sp.apply }
end

-- Serpent Sting: the sting lands after its flight, and each tick follows attack power.
FX.serpent_sting = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp or not sp.dot then return end
  local dot = sp.dot
  local kind = e.tick_outcome == "physical_crit" and "tickphys" or (e.tick_outcome == "magic_crit" and "tickcrit" or "tick")
  dot.on_tick = function(F2, d) F2:snapshot_tick(d, kind) end
  sp.after_travel = function(F2, s, res)
    if not landed(res) then return end
    local ap = F2:ranged_attack_power()
    dot.tick_base = e.tick_base + e.attack_power_share * ap
    F2:apply_dot(dot)
    dot.ap_share, dot.snapshot_ap, dot.ap_ranged = e.attack_power_share, e.attack_power_share * ap, true
  end
  sp.apply = function(F2, s, target)
    local res = F2:calc_outcome(s, target, "ranged_hit")
    if landed(res) then s.metrics.hits = s.metrics.hits - 1 end
    F2:deal_damage_after_travel(s, res)
  end
  sp.behavior = { cast_time = shot_cast_time, apply = sp.apply }
end

-- aspects and Rapid Fire -----------------------------------------------------------------
local function aspect(melee)
  return function(F, e)
    local sp = spell(F, e.spell_id)
    local aura = F.P.auras[e.aura]
    if not sp or not aura then return end
    sp.extra_condition = function() return not aura.active end
    sp.apply = function(F2) F2:activate(aura) end
    local quick = e.proc_aura and F.P.auras[e.proc_aura]
    if not quick then return end
    local haste = e.haste_multiplier
    F:aura_hook(quick, "on_gain", function(F2)
      if melee then F2:multiply_melee_speed(haste) else F2:multiply_ranged_speed(haste) end
    end)
    F:aura_hook(quick, "on_expire", function(F2)
      if melee then F2:multiply_melee_speed(1 / haste) else F2:multiply_ranged_speed(1 / haste) end
    end)
    F:hook("spell_hit", function(F2, s, res)
      if not aura.active or s.unit ~= F2.P then return end
      local pm = s.proc_mask
      if melee then
        if not (pm.ProcMaskMeleeMHAuto or pm.ProcMaskMeleeOHAuto) or not landed(res) then return end
      elseif not pm.ProcMaskRangedAuto then
        return
      end
      if random() < e.proc_chance then F2:activate(quick) end
    end)
  end
end
FX.aspect_of_the_hawk = aspect(false)
FX.aspect_of_the_beast = aspect(true)

FX.rapid_fire = function(F, e)
  local sp = spell(F, e.spell_id)
  local aura = F.P.auras[e.aura]
  if not sp or not aura then return end
  sp.extra_condition = function() return not aura.active end
  sp.should_activate = function() return not aura.active end
  sp.apply = function(F2) F2:activate(aura) end
  F:aura_hook(aura, "on_gain", function(F2) F2:multiply_attack_speed(e.haste_multiplier) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:multiply_attack_speed(1 / e.haste_multiplier) end)
end

-- Summon Hawk: a dive that always lands, then the hawk stays and pecks for a while.
FX.summon_hawk = function(F, e)
  local cast
  for _, sp in ipairs(F.spells) do
    if sp.key == "s" .. e.spell_id and sp.flags.SpellFlagAPL then cast = sp end
  end
  if not cast then return end
  local hawks = {}
  for i, index in ipairs(e.hawk_spells or {}) do
    local hs = F.spells[index + 1]
    if hs and hs.dot then hawks[#hawks + 1] = hs.dot end
  end
  local g = e.guardian
  local kind = e.always_hits and "crit_only" or "special"
  local function physical_bonus(F2, s)
    return s.bonus_base_damage + (F2.P.stats.PhysicalDamage or 0)
  end
  for _, dot in ipairs(hawks) do
    dot.on_tick = function(F2, d)
      local s = d.sp
      if not g then return F2:snapshot_tick(d, "special_hit") end
      local low, high = g.swing_average * (1 - g.swing_spread), g.swing_average * (1 + g.swing_spread)
      local base = F2:roll(low, high) + g.attack_power_coefficient * (F2.P.stats.RangedAttackPower or 0) + physical_bonus(F2, s)
      local crit = F2.P.stats.PhysicalCritPercent or 0
      local saved = s.bonus_crit_percent
      s.bonus_crit_percent = saved + g.crit_share * (crit + g.crit_offset) + g.crit_bonus - crit
      local res = F2:calc_internal(s, d.target, base, F2:attacker_multiplier(s, false), "guardian_white")
      s.bonus_crit_percent = saved
      F2:deal_damage(s, res, true)
    end
  end
  cast.apply = function(F2, s, target)
    local base = e.base_damage + e.attack_power_share * F2:ranged_attack_power()
    local res
    if g then
      -- the hawk goes by the hunter's own attack power, without what the target adds
      base = e.base_damage + e.attack_power_share * (F2.P.stats.RangedAttackPower or 0)
      -- the dive is the hawk's own: the hunter's damage bonuses and the spell's crit bonus do not count
      local saved = s.bonus_crit_percent
      s.bonus_crit_percent = 0
      res = F2:calc_internal(s, target, base + physical_bonus(F2, s), 1, kind)
      s.bonus_crit_percent = saved
    else
      res = F2:calc_physical(s, target, base, kind)
    end
    F2:deal_damage(s, res, false)
    if not landed(res) or #hawks == 0 then return end
    local now = F2.now
    local hawk = hawks[1]
    for i = 2, #hawks do
      local d = hawks[i]
      if hawk.aura.active and (not d.aura.active or d.aura.expires - now < hawk.aura.expires - now) then hawk = d end
    end
    F2:apply_dot(hawk)
    F2:tick_once(hawk)
  end
end

-- pet ---------------------------------------------------------------------------------------
local function pet_of(F, label)
  if label then return F.pet_by_label and F.pet_by_label[label] end
  return F.pets and F.pets[1]
end

FX.hunter_pet = function(F, e)
  local U = pet_of(F, e.pet)
  if not U then return end
  local function at(i) if i and i >= 0 then return U.spells[i + 1] end end
  local special, dump, extra = at(e.special_ability), at(e.focus_dump), at(e.extra_ability)
  local order = e.rotation == "cat" and { special, dump } or { extra, special, dump }
  local list = {}
  for i = 1, 3 do if order[i] then list[#list + 1] = order[i] end end
  U.walk = { melee_range = e.melee_range or 5, move_to = e.move_to or 4 }
  local wait = e.wait or 500000
  U.ai = function(F2, pet)
    if pet.distance > U.walk.melee_range then return end
    for i = 1, #list do
      if F2:can_cast(list[i]) then
        F2:cast(list[i], F2.T)
        return
      end
    end
    if pet.gcd <= F2.now then F2:set_rotation_timer(pet, F2.now + wait) end
  end
end

FX.hunter_pet_strike = function(F, e)
  for _, U in ipairs(F.pets or {}) do
    local sp = U.spell_by_key["s" .. e.spell_id]
    if sp then
      local magic = e.outcome == "magic"
      sp.apply = function(F2, s, target)
        local base = e.min_damage
        if e.draws then
          base = F2:roll(e.min_damage, e.max_damage)
          if not magic then base = floor(base + 0.5) end
        end
        if magic then
          F2:deal_damage(s, F2:calc_damage(s, target, base), false)
        else
          F2:deal_damage(s, F2:calc_physical(s, target, base, "special"), false)
        end
      end
    end
  end
end

local function pet_aura(F, label)
  local U = pet_of(F)
  return U, U and U.auras[label]
end

FX.bestial_wrath = function(F, e)
  local sp = spell(F, e.spell_id)
  local U, aura = pet_aura(F, e.aura)
  if not sp or not aura then return end
  sp.apply = function(F2) F2:activate(aura) end
  F:aura_hook(aura, "on_gain", function() U.damage_dealt_multiplier = U.damage_dealt_multiplier * e.damage_multiplier end)
  F:aura_hook(aura, "on_expire", function() U.damage_dealt_multiplier = U.damage_dealt_multiplier / e.damage_multiplier end)
end

-- Intimidation makes the pet's next hit a sure crit.
FX.intimidation = function(F, e)
  local sp = spell(F, e.spell_id)
  local U, aura = pet_aura(F, e.aura)
  if not sp or not aura then return end
  sp.apply = function(F2) F2:activate(aura) end
  F:aura_hook(aura, "on_gain", function() U.stats.PhysicalCritPercent = (U.stats.PhysicalCritPercent or 0) + e.crit_bonus end)
  F:aura_hook(aura, "on_expire", function() U.stats.PhysicalCritPercent = (U.stats.PhysicalCritPercent or 0) - e.crit_bonus end)
  F:hook("spell_hit", function(F2, s, res)
    if s.unit == U and aura.active and landed(res) then F2:deactivate(aura) end
  end)
end

-- Frenzy: a pet crit speeds its attacks for a while.
FX.frenzy = function(F, e)
  local U, aura = pet_aura(F, e.aura)
  if not aura then return end
  local function gain(F2) F2:activate(aura) end
  F:aura_hook(aura, "on_gain", function(F2)
    U.attack_speed = U.attack_speed * e.speed_multiplier
    F2:rescale_pet_swing(U)
  end)
  F:aura_hook(aura, "on_expire", function(F2)
    U.attack_speed = U.attack_speed / e.speed_multiplier
    F2:rescale_pet_swing(U)
  end)
  F:hook("spell_hit", function(F2, s, res)
    if s.unit ~= U or s.flags.SpellFlagProc or res.outcome ~= OUT_CRIT then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    F2:schedule(F2.now + (e.delay or BATCH), E.PRI_DOT, gain)
  end)
end

-- melee (Survival) ----------------------------------------------------------------------
-- Raptor Strike waits for the next main hand swing and replaces it.
FX.raptor_strike = function(F, e)
  local strike, hit, button
  for _, sp in ipairs(F.spells) do
    if sp.key == "s" .. e.spell_id then strike = strike or sp end
    if sp.key == "s" .. e.spell_id .. ":1" then hit = sp end
    if sp.key == "s" .. e.spell_id .. ":3" then button = sp end
  end
  local aura = F.P.auras[e.queue_aura]
  if not strike or not hit or not button or not aura then return end
  local range = e.melee_range or 5
  button.extra_condition = function(F2)
    local P = F2.P
    return not aura.active and P.mana >= F2:current_cost(strike) and P.hardcast_expires <= F2.now
      and P.distance <= range and F2:spell_ready(strike)
  end
  button.apply = function(F2) F2:activate(aura) end
  strike.apply = function(F2, s, target)
    F2:cast(hit, target)
    F2:deactivate(aura)
  end
  hit.apply = function(F2, s, target)
    F2:deal_damage(s, F2:calc_physical(s, target, e.base_damage + F2:mh_weapon_damage(), "weapon_special"), false)
  end
  -- with a strike queued, both hands swing without the dual wield penalty
  local m = F.P.melee
  local normal = m.disable_dw_miss_penalty or false
  F:aura_hook(aura, "on_gain", function() m.disable_dw_miss_penalty = true end)
  F:aura_hook(aura, "on_expire", function() m.disable_dw_miss_penalty = normal end)
  F:hook("reset", function() m.disable_dw_miss_penalty = normal end)
  local mh = F.autos and F.autos.mh
  if mh then
    mh.before = function(F2, a)
      if aura.active and F2:can_cast(strike) then return strike end
      return a.sp
    end
  end
end

-- Mongoose Bite needs its opening, and leaves a bleed that rolls what is still owed forward.
FX.mongoose_bite = function(F, e)
  local sp = spell(F, e.spell_id)
  local window = F.P.auras[e.aura]
  if not sp or not window then return end
  local bleed
  if e.lacerating_share then
    for _, x in ipairs(F.spells) do
      if x.class_spell == "lacerating_strikes" and x.dot then bleed = x end
    end
  end
  local tick_base = 0
  if bleed then
    local dot = bleed.dot
    local kind = e.lacerating_tick_outcome == "physical_crit" and "tickphys"
      or (e.lacerating_tick_outcome == "magic_crit" and "tickcrit" or "tick")
    bleed.apply = function(F2) F2:apply_dot_keeping_tick_timer(dot) end
    dot.on_tick = function(F2, d)
      F2:deal_damage(d.sp, F2:calc_internal(d.sp, d.target, tick_base, 1, kind), true)
    end
    F:hook("reset", function() tick_base = 0 end)
  end
  sp.extra_condition = function() return window.active end
  sp.apply = function(F2, s, target)
    F2:deactivate(window)
    local res = F2:calc_physical(s, target, e.base_damage + F2:mh_normalized_damage(), "weapon_special")
    F2:deal_damage(s, res, false)
    if not bleed or not landed(res) then return end
    local dot = bleed.dot
    local owed = dot.aura.active and (tick_base * dot.remaining_ticks) or 0
    F2:cast(bleed, target)
    tick_base = (res.damage * e.lacerating_share + owed) / dot.remaining_ticks
  end
end

FX.strider_kick = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  local speed = e.speed_aura and F.P.auras[e.speed_aura]
  sp.apply = function(F2, s, target)
    F2:deal_damage(s, F2:calc_physical(s, target, F2:mh_normalized_damage(), "weapon_special"), false)
    if speed then F2:activate(speed) end
  end
end

FX.wing_clip = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp then return end
  sp.apply = function(F2, s, target)
    F2:deal_damage(s, F2:calc_physical(s, target, e.base_damage, "weapon_special"), false)
  end
end

-- Immolation Trap: a burn that follows whichever attack power is higher.
FX.immolation_trap = function(F, e)
  local sp = spell(F, e.spell_id)
  if not sp or not sp.dot then return end
  local dot = sp.dot
  local kind = e.tick_can_crit and (e.tick_magic and "tickcrit" or "tickphys") or "tick"
  dot.on_tick = function(F2, d) F2:snapshot_tick(d, kind) end
  sp.apply = function(F2, s, target)
    local res = F2:calc_outcome(s, target, "hitnocount")
    F2:deal_damage(s, res, false)
    if not landed(res) then return end
    local ranged, melee = F2:ranged_attack_power(), F2:melee_attack_power()
    local ap = ranged > melee and ranged or melee
    local share = e.attack_power_share / dot.base_tick_count   -- the share is split over the burn's ticks
    dot.tick_base = e.tick_base + share * ap
    F2:apply_dot(dot)
    dot.ap_share, dot.snapshot_ap, dot.ap_ranged = share, share * ap, ranged >= melee
  end
end

-- Expose Prey: any attack can open the window for Mongoose Bite.
FX.expose_prey = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local function open(F2, ok)
    if ok and e.marked then F2:activate(aura) end
  end
  F:hook("spell_hit", function(F2, s, res)
    if s.unit ~= F2.P or s.flags.SpellFlagProc then return end
    local pm = s.proc_mask
    if not (pm.ProcMaskMeleeMHAuto or pm.ProcMaskMeleeOHAuto or pm.ProcMaskMeleeMHSpecial or pm.ProcMaskMeleeOHSpecial
      or pm.ProcMaskRangedAuto or pm.ProcMaskRangedSpecial) then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    F2:schedule(F2.now + BATCH, E.PRI_DOT, open, landed(res))
  end)
end

-- Resourcefulness: crits let mana come back while casting for a while.
FX.resourcefulness = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local hears = E.index_set(F, e.spells or {})
  local function gain(F2) F2:activate(aura) end
  F:aura_hook(aura, "on_gain", function(F2) F2.P.spirit_rate_casting = F2.P.spirit_rate_casting + e.regen end)
  F:aura_hook(aura, "on_expire", function(F2) F2.P.spirit_rate_casting = F2.P.spirit_rate_casting - e.regen end)
  F:hook("spell_hit", function(F2, s, res)
    if not hears[s] or s.flags.SpellFlagProc or res.outcome ~= OUT_CRIT then return end
    if e.proc_chance ~= 1 and random() > e.proc_chance then return end
    F2:schedule(F2.now + BATCH, E.PRI_DOT, gain)
  end)
end

-- Rapid Recuperation: after a Serpent Sting, half of the spirit regeneration goes on while casting.
FX.rapid_recuperation = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  local function gain(F2) F2:activate(aura) end
  F:aura_hook(aura, "on_gain", function(F2) F2.P.spirit_rate_casting = F2.P.spirit_rate_casting + e.regen end)
  F:aura_hook(aura, "on_expire", function(F2) F2.P.spirit_rate_casting = F2.P.spirit_rate_casting - e.regen end)
  F:hook("spell_hit", function(F2, s)
    if s.class_spell ~= "serpent_sting" or s.flags.SpellFlagProc then return end
    F2:schedule(F2.now + BATCH, E.PRI_DOT, gain)
  end)
end

for _, k in ipairs({ "freezing_trap", "volley", "explosive_trap" }) do FX[k] = FX[k] or E.noop end
