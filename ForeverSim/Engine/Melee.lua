-- SpecSim: weapon swings, physical hit tables, armor, energy and combo points, and the
-- weapon procs every melee build shares.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local Fight, FX = E.Fight, E.effects
local US, INF = E.US, E.INF
local random, landed = E.random, E.landed
local floor, max, min = math.floor, math.max, math.min
local OUT_MISS, OUT_HIT, OUT_CRIT, OUT_DODGE, OUT_PARRY, OUT_GLANCE, OUT_BLOCK =
  E.OUT_MISS, E.OUT_HIT, E.OUT_CRIT, E.OUT_DODGE, E.OUT_PARRY, E.OUT_GLANCE, E.OUT_BLOCK
local PRI_DOT = E.PRI_DOT

---------------------------------------------------------------------------
-- target armor
---------------------------------------------------------------------------
local function update_armor(F)
  local T = F.T
  local by_stacks = F.armor_by_stacks
  local armor = T.armor0
  if by_stacks then
    local aura = F.armor_stack_aura
    armor = by_stacks[(aura and aura.active and aura.stacks or 0) + 1] or armor
  end
  T.armor = max(0, armor + T.armor_delta)
end

function Fight:add_target_armor(delta)
  local T = self.T
  T.armor_delta = (T.armor_delta or 0) + delta
  update_armor(self)
end

function Fight:armor_modifier(U)
  local m = U.melee
  if not m or m.ignore_armor then return 1 end
  local ignore = m.armor_ignore_factor or 0
  if ignore < 0 then ignore = 0 elseif ignore > 1 then ignore = 1 end
  local armor = self.T.armor * (1 - ignore) - (U.stats.ArmorPenetration or 0)
  if armor < 0 then armor = 0 end
  local v = 1 - armor / (armor + 400 + 85 * U.level)
  return v > 0.25 and v or 0.25
end

---------------------------------------------------------------------------
-- hit tables
---------------------------------------------------------------------------
function Fight:physical_crit_chance(sp)
  local U = sp.unit
  local st = U.stats
  local crit = st.PhysicalCritPercent + sp.bonus_crit_percent - self.T.reduced_crit_taken + self:low_target_bonus(U)
  if sp.ranged then crit = crit + (st.RangedCritPercent or 0) end
  crit = crit / 100 - U.melee.melee_crit_suppression
  return crit > 0 and crit or 0
end

-- A weapon whose skill is not the usual one for the level has its own table of chances.
local function skill_table(sp, m)
  local t = sp.skill_table
  if t == nil then
    local pm = sp.proc_mask
    if pm.ProcMaskMeleeMHAuto or pm.ProcMaskMeleeMHSpecial then t = m.main_hand_skill
    elseif pm.ProcMaskMeleeOHAuto or pm.ProcMaskMeleeOHSpecial then t = m.off_hand_skill
    elseif pm.ProcMaskRangedAuto or pm.ProcMaskRangedSpecial then t = m.ranged_skill end
    t = t or false
    sp.skill_table = t
  end
  return t or m
end

local function miss_chance(sp, m, white)
  local st = sp.unit.stats
  local hit = st.PhysicalHitPercent + sp.bonus_hit_percent - m.defender_reduced_physical_hit_taken
  if sp.ranged then hit = hit + (st.RangedHitPercent or 0) end
  local t = skill_table(sp, m)
  hit = hit / 100 - t.hit_suppression
  if hit < 0 then hit = 0 end
  local miss = (t.miss_chance or m.base_miss_chance) - hit
  if white and m.dual_wielding and not m.disable_dw_miss_penalty then miss = miss + 0.19 end
  return miss > 0 and miss or 0
end

local function avoid_suppression(sp)
  return ((sp.unit.stats.ExpertisePercent or 0) + sp.bonus_expertise_percent) / 100
end

local function dodge_chance(sp, m)
  if sp.flags.SpellFlagCannotBeDodged then return 0 end
  local d = skill_table(sp, m).defender_dodge - avoid_suppression(sp) - m.dodge_reduction
  return d > 0 and d or 0
end

local function parry_chance(sp, m)
  local p = m.defender_parry - avoid_suppression(sp)
  return p > 0 and p or 0
end

local function set_miss(res, met) res.outcome = OUT_MISS; res.damage = 0; met.misses = met.misses + 1 end
local function set_dodge(res, met) res.outcome = OUT_DODGE; res.damage = 0; met.dodges = met.dodges + 1 end
local function set_parry(res, met) res.outcome = OUT_PARRY; res.damage = 0; met.parries = met.parries + 1 end
local function set_hit(res, met) res.outcome = OUT_HIT; met.hits = met.hits + 1 end

local function set_crit(F, sp, res, met)
  res.outcome = OUT_CRIT
  res.damage = res.damage * F:crit_multiplier(sp)
  met.crits = met.crits + 1
end

local function set_block(sp, res, met, m)
  if res.outcome == OUT_CRIT then
    met.crits = met.crits - 1
  else
    res.outcome = OUT_BLOCK
  end
  met.blocks = met.blocks + 1
  local d = sp.flags.SpellFlagBinary and 0 or (res.damage - m.defender_block_reduction)
  res.damage = d > 0 and d or 0
end

local function roll_crit(F, sp, res, met)
  if random() < F:physical_crit_chance(sp) then
    set_crit(F, sp, res, met)
    return true
  end
  return false
end

-- kind: white, special_hit, special, weapon_special, special_block_crit, special_no_avoid,
-- special_no_crit, crit_only, ranged_hit, ranged.
local function special(F, sp, res, met, m, front)
  local roll = random()
  local chance = miss_chance(sp, m, false)
  if roll < chance then return set_miss(res, met) end
  chance = chance + dodge_chance(sp, m)
  if roll < chance then return set_dodge(res, met) end
  if front then
    chance = chance + parry_chance(sp, m)
    if roll < chance then return set_parry(res, met) end
    if roll_crit(F, sp, res, met) then
      if roll < chance + m.defender_block then set_block(sp, res, met, m) end
    elseif roll < chance + m.defender_block then
      set_block(sp, res, met, m)
    else
      set_hit(res, met)
    end
  elseif not roll_crit(F, sp, res, met) then
    set_hit(res, met)
  end
end

function Fight:physical_outcome(sp, res, kind)
  local m = sp.unit.melee
  local met = sp.metrics
  local front = m.in_front_of_target
  if kind == "white" or kind == "guardian_white" then
    local roll = random()
    -- a guardian swings with one hand of its own, so no dual wield penalty
    local chance = miss_chance(sp, m, kind == "white")
    if roll < chance then return set_miss(res, met) end
    chance = chance + dodge_chance(sp, m)
    if roll < chance then return set_dodge(res, met) end
    if front then
      chance = chance + parry_chance(sp, m)
      if roll < chance then return set_parry(res, met) end
    end
    chance = chance + m.base_glance_chance
    if roll < chance then
      res.outcome = OUT_GLANCE
      local t = skill_table(sp, m)
      res.damage = res.damage * (t.glance_multiplier + t.glance_spread * (2 * random() - 1))
      met.glances = met.glances + 1
      return
    end
    if front then
      chance = chance + m.defender_block
      if roll < chance then return set_block(sp, res, met, m) end
    end
    chance = chance + self:physical_crit_chance(sp)
    if roll < chance then return set_crit(self, sp, res, met) end
    return set_hit(res, met)
  elseif kind == "special" or (kind == "weapon_special" and not front) then
    return special(self, sp, res, met, m, front)
  elseif kind == "weapon_special" then
    local roll = random()
    local chance = miss_chance(sp, m, false)
    if roll < chance then return set_miss(res, met) end
    chance = chance + dodge_chance(sp, m)
    if roll < chance then return set_dodge(res, met) end
    chance = chance + parry_chance(sp, m)
    if roll < chance then return set_parry(res, met) end
    chance = chance + m.defender_block
    if roll < chance then return set_block(sp, res, met, m) end
    if not roll_crit(self, sp, res, met) then set_hit(res, met) end
  elseif kind == "special_hit" or kind == "special_hit_quiet" then
    local roll = random()
    local quiet = (kind == "special_hit_quiet") and { misses = 0, dodges = 0, parries = 0, hits = 0 } or met
    local chance = miss_chance(sp, m, false)
    if roll < chance then return set_miss(res, quiet) end
    chance = chance + dodge_chance(sp, m)
    if roll < chance then return set_dodge(res, quiet) end
    if front then
      chance = chance + parry_chance(sp, m)
      if roll < chance then return set_parry(res, quiet) end
    end
    return set_hit(res, quiet)
  elseif kind == "special_block_crit" then
    if front then
      local roll = random()
      if roll < m.defender_block then
        roll_crit(self, sp, res, met)
        return set_block(sp, res, met, m)
      end
    end
    if not roll_crit(self, sp, res, met) then set_hit(res, met) end
  elseif kind == "special_no_avoid" or kind == "ranged" then
    if random() < miss_chance(sp, m, false) then return set_miss(res, met) end
    if not roll_crit(self, sp, res, met) then set_hit(res, met) end
  elseif kind == "special_no_crit" or kind == "ranged_hit" then
    if random() < miss_chance(sp, m, false) then return set_miss(res, met) end
    return set_hit(res, met)
  elseif kind == "crit_only" then
    if not roll_crit(self, sp, res, met) then set_hit(res, met) end
  else
    error("unknown outcome table " .. tostring(kind))
  end
end

---------------------------------------------------------------------------
-- weapon damage
---------------------------------------------------------------------------
function Fight:melee_attack_power(U)
  U = U or self.P
  return U.stats.AttackPower + (U.melee.defender_bonus_attack_power or 0) + (U.mob_type_attack_power or 0)
end
function Fight:dot_attack_power(dot)
  if dot.ap_ranged then return self:ranged_attack_power() end
  return self:melee_attack_power(dot.sp.unit)
end

function Fight:ranged_attack_power()
  local P = self.P
  return (P.stats.RangedAttackPower or 0) + ((P.melee.ranged_state and P.melee.ranged_state.defender_bonus_ranged_attack_power) or P.melee.defender_bonus_ranged_attack_power or 0) + (P.mob_type_attack_power or 0)
end

local function weapon_damage(w, ap)
  return w.base_damage_min + (w.base_damage_max - w.base_damage_min) * random() + w.swing_speed * ap / w.attack_power_per_dps
end
local function normalized_damage(w, ap)
  return w.base_damage_min + (w.base_damage_max - w.base_damage_min) * random()
    + w.normalized_swing_speed * ap / w.attack_power_per_dps
end
E.weapon_damage, E.normalized_damage = weapon_damage, normalized_damage

function Fight:mh_weapon_damage(ap) return weapon_damage(self.P.main_hand or self.P.melee.main_hand, ap or self:melee_attack_power()) end
function Fight:oh_weapon_damage(ap) return 0.5 * weapon_damage(self.P.melee.off_hand, ap or self:melee_attack_power()) end
function Fight:mh_normalized_damage(ap) return normalized_damage(self.P.main_hand or self.P.melee.main_hand, ap or self:melee_attack_power()) end
function Fight:oh_normalized_damage(ap) return 0.5 * normalized_damage(self.P.melee.off_hand, ap or self:melee_attack_power()) end
function Fight:ranged_weapon_damage(ap) return weapon_damage(self.P.melee.ranged, ap or self:ranged_attack_power()) end
function Fight:ranged_normalized_damage(ap) return normalized_damage(self.P.melee.ranged, ap or self:ranged_attack_power()) end

-- A whole-number roll around an average, as physical abilities roll their base damage.
function Fight:whole_roll(average, variance)
  if not variance or variance == 0 then return average end
  local side = math.abs(average) * variance / 2
  return floor(self:roll(average - side, average + side) + 0.5)
end

-- Damage of a weapon ability: the physical bonus, armor and the given hit table.
function Fight:calc_physical(sp, target, base, kind)
  if not sp.physical then return self:calc_damage(sp, target, base, kind) end
  local bonus = sp.bonus_base_damage + (sp.unit.stats.PhysicalDamage or 0)
  local coef = sp.bonus_coefficient
  if coef > 0 then base = base + coef * bonus else base = base + bonus end
  return self:calc_internal(sp, target, base, self:attacker_multiplier(sp, false), kind)
end

function Fight:physical_hit(sp, target, base, kind)
  local res = self:calc_physical(sp, target, base, kind)
  self:deal_damage(sp, res, false)
  return res
end

---------------------------------------------------------------------------
-- auto attacks
---------------------------------------------------------------------------
local function melee_haste(F, U)
  return U.attack_speed * U.melee_speed * (1 + U.haste_rating / 1000)
end
function Fight:ranged_haste()
  local P = self.P
  return P.attack_speed * P.ranged_speed * (1 + P.haste_rating / 1000)
end

local function set_speed(a, speed)
  a.speed = speed
  a.duration = floor(US * a.weapon.swing_speed / speed)
end

local function recompute_min(A)
  local t = INF
  local list = A.active
  for i = 1, #list do
    local s = list[i].swing_at
    if s < t then t = s end
  end
  A.owner.auto_min = t
end

-- Swaps the weapon the main hand swings with (a druid's paws for the staff and back).
function Fight:set_main_hand(weapon)
  local P = self.P
  P.main_hand = weapon
  local a = self.autos and self.autos.mh
  if a then
    a.weapon = weapon
    set_speed(a, a.speed)
  end
end

function Fight:stop_melee_until(ready_at)
  local A = self.autos
  if not A or not A.mh or not A.mh.enabled then return end
  A.mh.swing_at = ready_at + A.mh.duration
  if A.oh and A.oh.enabled then A.oh.swing_at = ready_at + A.oh.duration end
  recompute_min(A)
end

E.melee_internal = { set_speed = set_speed, melee_haste = melee_haste, recompute_min = recompute_min, weapon_in_range = nil }

function Fight:update_swing_timers()
  local A = self.autos
  if not A or #A.active == 0 then return end
  local now = self.now
  if A.ranged and A.ranged.enabled then set_speed(A.ranged, self:ranged_haste()) end
  local mh = A.mh
  if mh and mh.enabled then
    local haste = melee_haste(self, self.P)
    local old = mh.speed
    set_speed(mh, haste)
    local factor = old / mh.speed
    local remaining = mh.swing_at - now
    if remaining > 0 then mh.swing_at = now + floor(remaining * factor) end
    local oh = A.oh
    if oh and oh.enabled then
      set_speed(oh, haste)
      remaining = oh.swing_at - now
      if remaining > 0 then oh.swing_at = now + floor(remaining * factor) end
    end
  end
  recompute_min(A)
end

function Fight:multiply_melee_speed(amount)
  local P = self.P
  P.melee_speed = P.melee_speed * amount
  if self.pet_melee_speed then self:pet_melee_speed(amount) end
  self:update_swing_timers()
end

function Fight:multiply_attack_speed(amount)
  local P = self.P
  P.attack_speed = P.attack_speed * amount
  if self.pet_melee_speed then self:pet_melee_speed(amount) end
  self:update_swing_timers()
end

function Fight:multiply_ranged_speed(amount)
  local P = self.P
  P.ranged_speed = P.ranged_speed * amount
  self:update_swing_timers()
end

function Fight:melee_stats_changed() end

function Fight:reset_melee()
  local P, T = self.P, self.T
  T.armor_delta = 0
  update_armor(self)
  self.auto_min = INF
  local m = P.melee
  if not m then return end
  P.attack_speed = m.attack_speed_multiplier or 1
  P.melee_speed = m.melee_speed_multiplier or 1
  P.ranged_speed = (m.ranged_state and m.ranged_state.ranged_speed_multiplier) or m.ranged_speed_multiplier or 1
  P.haste_rating = self.data.player.stats.MeleeHasteRating or 0
  local A = self.autos
  A.active = {}
  P.main_hand = nil
  if A.mh then A.mh.weapon = m.main_hand end
  for _, a in ipairs(A.all) do
    a.enabled = false
    a.previous_swing = -INF
    a.swing_at = INF
    a.extra_attacks = 0
    a.cast_reset_at = 0
    a.natural_ready_at = 0
  end
  local haste = melee_haste(self, P)
  if A.mh then
    set_speed(A.mh, haste)
    A.mh.previous_swing = -A.mh.duration
    A.mh.swing_at = 0
    if A.oh then
      set_speed(A.oh, haste)
      A.oh.previous_swing = -A.oh.duration
      A.oh.swing_at = floor(US * A.oh.weapon.swing_speed / 2)
    end
  end
  if A.ranged then
    set_speed(A.ranged, self:ranged_haste())
    A.ranged.previous_swing = -A.ranged.duration
    A.ranged.swing_at = 0
  end
  -- energy
  if P.has_energy then
    local en = self.data.player.energy
    P.max_energy = max(en.max_energy, 10)
    P.energy = P.max_energy
    P.combo_points = 0
    P.energy_per_tick = en.energy_per_tick
    local start = 0
    local rot = self.rotation
    if rot and rot.prepull and rot.prepull[1] then start = rot.prepull[1].at end
    self.energy_next = start + floor(random() * en.tick_duration)
  end
end

local function weapon_in_range(w, d)
  if w.min_range and w.min_range ~= 0 and d < w.min_range then return false end
  if w.max_range and w.max_range ~= 0 and d > w.max_range then return false end
  return true
end

-- Encounter start: the weapons start swinging, a little late like a real player.
function Fight:start_melee()
  local A = self.autos
  if not A then return end
  local P = self.P
  if #A.active > 0 then return end
  local d = P.distance
  for _, a in ipairs({ A.oh or false, A.mh or false }) do
    if a and weapon_in_range(a.weapon, d) and a.weapon.swing_speed > 0 then
      a.enabled = true
      if a.swing_at == INF then a.swing_at = 0 end
      A.active[#A.active + 1] = a
    end
  end
  local r = A.ranged
  if r and weapon_in_range(r.weapon, d) and r.weapon.swing_speed > 0 then
    r.enabled = true
    if r.swing_at == INF then r.swing_at = 0 end
    A.active[#A.active + 1] = r
  end
  if A.mh and d <= 5 then
    local delay = floor(random() * (self.reaction / 1000)) * 1000
    if delay > 0 then
      A.mh.swing_at = A.mh.swing_at + delay
      if A.oh then A.oh.swing_at = A.oh.swing_at + delay end
    end
  end
  recompute_min(A)
end

-- The rotation walks to a spot at that many yards from the boss. Running speed is 7 yards a
-- second, times what the form or an aura adds. The swings start once the weapon reaches.
function Fight:move_to(range, faster, on_arrive)
  local P = self.P
  if P.moving or range == P.distance then return false end
  local mv = self.movement
  local mult = mv and mv.initial or 1
  if mv then
    for _, label in ipairs(mv.auras) do
      local a = P.auras[label]
      if a and a.active then mult = mv.fast end
    end
  end
  mult = mult * (faster or 1)
  local from = P.distance
  local speed = 7 * mult
  local t = floor(math.abs(range - from) / speed * 1000) * (US / 1000)
  P.moving = true
  P.stride = { from = from, to = range, start = self.now, speed = speed }
  -- weapons already swinging stop and start as the walk takes them out of and into reach
  local A = self.autos
  if A and #A.active > 0 then
    local marks = {}
    for _, a in ipairs({ A.mh or false, A.oh or false, A.ranged or false }) do
      if a then
        local far = a.weapon.max_range or 0
        if far == 0 and a ~= A.ranged then far = 5 end
        for _, edge in ipairs({ a.weapon.min_range or 0, far }) do
          if edge ~= 0 and (edge - from) * (edge - range) < 0 then marks[#marks + 1] = edge end
        end
      end
    end
    local step = range > from and 0.001 or -0.001
    for _, edge in ipairs(marks) do
      local at = floor(math.abs(edge - from) / speed * 1000) * (US / 1000)
      self:schedule(self.now + at, E.PRI_GCD, function(F) F:update_position() F:sync_autos(edge + step) end)
    end
  end
  self:schedule(self.now + t, E.PRI_GCD, function(F)
    P.distance = range
    P.moving = false
    P.stride = nil
    if on_arrive then on_arrive(F) end
    if F.autos and #F.autos.active > 0 then F:sync_autos(range) end
    F:start_melee()
    F:react_to_event()
  end)
  return true
end

-- Where the walk has got to by now: the rotation reads the distance on the way.
function Fight:update_position()
  local P = self.P
  local w = P.stride
  if not w then return end
  local gone = (self.now - w.start) / US * w.speed
  if w.to > w.from then
    P.distance = math.min(w.to, w.from + gone)
  else
    P.distance = math.max(w.to, w.from - gone)
  end
end

-- Switches each weapon's swings on or off by whether it reaches from that many yards.
function Fight:sync_autos(d)
  local A = self.autos
  if not A then return end
  local now = self.now
  for _, a in ipairs({ A.oh or false, A.mh or false, A.ranged or false }) do
    if a and a.weapon.swing_speed > 0 then
      local reach = weapon_in_range(a.weapon, d)
      if a ~= A.ranged and (a.weapon.max_range or 0) == 0 and d > 5 then reach = false end
      if reach and not a.enabled then
        a.enabled = true
        if a.swing_at < now then a.swing_at = now end
        -- a shot waits until the walk is over
        local w = self.P.stride
        if a == A.ranged and w then
          local arrive = w.start + floor(math.abs(w.to - w.from) / w.speed * 1000) * (US / 1000)
          if a.swing_at < arrive then a.swing_at = arrive end
        end
        A.active[#A.active + 1] = a
      elseif not reach and a.enabled then
        a.enabled = false
        for i = #A.active, 1, -1 do if A.active[i] == a then table.remove(A.active, i) end end
      end
    end
  end
  recompute_min(A)
end

-- Runs the rotation after something happened, and wakes it up soon if it was sleeping longer.
function Fight:react_to_event()
  self:do_next_action()
  local P = self.P
  local at = self.now + self.reaction
  if P.rotation_timer > at then self:set_rotation_timer(P, at) end
end

local function try_swing(F, a)
  local now = F.now
  if now < a.swing_at then return end
  local sp = a.sp
  -- when a class can replace the main hand swing, the rotation looks first, and again right after
  if a.react_first then
    F:do_next_action()
    local P = F.P
    local c = F.rotation and F.rotation.controlling
    if not (c and (c.kind == "wait" or c.kind == "waituntil")) and P.rotation_timer > now then
      F:set_rotation_timer(P, now)
    end
  end
  if a.before then sp = a.before(F, a) or sp end
  a.previous_swing = a.swing_at
  a.swing_at = now + a.duration
  if a.cast_reset_at > now then
    local t = a.cast_reset_at + a.duration
    if t > a.swing_at then a.swing_at = t end
  end
  if a.extra_attacks > 0 then
    a.extra_attacks = a.extra_attacks - 1
    a.swing_at = now
  end
  a.natural_ready_at = a.swing_at
  F:cast(sp, F.T)
  if a.unit == F.P then F:react_to_event() else F:pet_react(a.unit) end
end

function Fight:advance_autos()
  local A = self.autos
  local list = A.active
  self.auto_min = INF
  for i = 1, #list do
    local a = list[i]   -- a swing can end another attack, so the list may have shrunk
    if a and a.enabled then try_swing(self, a) end
  end
  recompute_min(A)
end

-- Extra main hand swings right now (Sword Specialization, Hand of Justice and the like).
function Fight:extra_mh_attacks(n)
  local mh = self.autos and self.autos.mh
  if not mh or not mh.enabled then return end
  mh.extra_attacks = mh.extra_attacks + n - 1
  mh.swing_at = self.now
  if self.auto_min > self.now then self.auto_min = self.now end
end

-- A cast holds the weapons until it ends (shaman spells, Slam).
function Fight:hold_melee_for_cast(cast_end)
  local A = self.autos
  if not A then return end
  local now = self.now
  for _, a in ipairs({ A.mh or false, A.oh or false }) do
    if a then
      if cast_end > a.cast_reset_at then a.cast_reset_at = cast_end end
      if a.swing_at > now + 1 then a.swing_at = cast_end + a.duration end
    end
  end
  recompute_min(A)
end

function Fight:stop_melee()
  local A = self.autos
  if not A then return end
  for _, a in ipairs({ A.mh or false, A.oh or false }) do
    if a and a.enabled then
      a.enabled = false
      for i = #A.active, 1, -1 do if A.active[i] == a then table.remove(A.active, i) end end
    end
  end
  recompute_min(A)
end

function Fight:resume_melee()
  local A = self.autos
  if not A then return end
  local now = self.now
  for _, a in ipairs({ A.oh or false, A.mh or false }) do
    if a and not a.enabled and a.weapon.swing_speed > 0 then
      a.enabled = true
      if a.swing_at < now then a.swing_at = now end
      A.active[#A.active + 1] = a
    end
  end
  recompute_min(A)
end

local function auto_apply(hand)
  if hand == "ranged" then
    return function(F, sp, target)
      local res = F:calc_physical(sp, target, F:ranged_weapon_damage(), "ranged")
      F:deal_damage_after_travel(sp, res)
    end
  end
  local off = (hand == "oh")
  return function(F, sp, target)
    local U = sp.unit
    local base = weapon_damage(off and U.melee.off_hand or U.main_hand or U.melee.main_hand, F:melee_attack_power(U))
    if off then base = base * 0.5 end
    F:deal_damage(sp, F:calc_physical(sp, target, base, "white"), false)
  end
end

function E.bind_melee(F)
  local P, T = F.P, F.T
  local m = F.data.melee
  T.armor0 = (m and m.defender_armor) or (T.data.stats and T.data.stats.Armor) or 0
  T.armor_delta = 0
  T.armor = T.armor0
  F.auto_min = INF
  F.energy_next = INF
  if not m then return end
  P.melee = m
  local A = { all = {}, active = {}, owner = F }
  F.autos = A
  local function attack(hand, weapon, key)
    local sp = F.spell_by_key[key]
    if not sp or not weapon or (weapon.swing_speed or 0) <= 0 then return nil end
    local a = { hand = hand, weapon = weapon, sp = sp, unit = P, swing_at = INF, previous_swing = -INF,
      natural_ready_at = 0, extra_attacks = 0, speed = 1, duration = 0, enabled = false, cast_reset_at = 0 }
    A.all[#A.all + 1] = a
    sp.apply = auto_apply(hand)
    sp.auto = a
    return a
  end
  if m.auto_swing_melee then
    A.mh = attack("mh", m.main_hand, "oOtherActionAttack:1")
    if A.mh and m.replace_main_hand_swing then A.mh.react_first = true end
    if m.dual_wielding then A.oh = attack("oh", m.off_hand, "oOtherActionAttack:2") end
  end
  if m.auto_swing_ranged then
    A.ranged = attack("ranged", m.ranged, "oOtherActionShoot")
    if A.ranged then A.ranged.sp.ranged = true end
  end
  for _, sp in ipairs(F.spells) do
    if sp.proc_mask.ProcMaskRangedAuto or sp.proc_mask.ProcMaskRangedSpecial then sp.ranged = true end
  end
  if F.data.player.energy then
    P.has_energy = true
    P.max_combo_points = F.data.player.energy.max_combo_points or 5
    F.energy_tick = F.data.player.energy.tick_duration
  end
end

E.melee_internal.auto_apply = auto_apply

---------------------------------------------------------------------------
-- rage
---------------------------------------------------------------------------
-- unscaled: the threat of this gain does not grow with the player's own threat factor
-- quiet: rage from swings, from being hit and from refunds makes no threat of its own
function Fight:add_rage(amount, unscaled, quiet)
  local P = self.P
  if not P.has_rage then return end
  local r = P.rage + amount
  if r > P.max_rage then r = P.max_rage end
  local T = self.tank
  if T and not quiet and T.threat_per_rage and r > P.rage then
    self:add_threat((r - P.rage) * T.threat_per_rage * (unscaled and 1 or self:threat_multiplier()))
  end
  P.rage = r
  self:react_to_event()
end

function Fight:spend_rage(amount)
  local P = self.P
  P.rage = P.rage - amount
end

-- White swings build rage: a fixed amount per landed swing of each hand, doubled on a crit.
-- How fast the character runs: its usual speed, and the speed while one of the named auras is up.
FX.player_movement = function(F, e)
  F.movement = { initial = e.initial_speed_multiplier or 1, fast = e.speed_multiplier or 1, auras = e.speed_auras or {} }
end

FX.rage_bar = function(F, e)
  local P = F.P
  if F.tank and e.threat_multiplied then F.tank.threat_per_rage = e.threat_per_rage end
  P.has_rage = true
  P.max_rage = e.max_rage
  P.rage = e.starting_rage or 0
  for _, sp in ipairs(F.spells) do
    local n, only = 0, nil
    for k in pairs(sp.proc_mask) do n = n + 1; only = k end
    if n == 1 then
      if only == "ProcMaskMeleeMHAuto" then sp.white_hand = "mh" elseif only == "ProcMaskMeleeOHAuto" then sp.white_hand = "oh" end
    end
  end
  F:hook("reset", function(F2)
    F2.P.rage = e.starting_rage or 0
    F2.rage_in_use = F2.druid == nil
  end)
  F:hook("hit_taken", function(F2, damage, crit, is_spell)
    if not F2.rage_in_use then return end
    local gain = damage * (e.damage_taken_rage_per_damage or 0)
    if is_spell then gain = gain * (e.spell_damage_taken_rage_multiplier or 1) end
    if gain > 0 then F2:add_rage(gain, nil, true) end
  end)
  F:hook("spell_hit", function(F2, sp, res)
    local hand = sp.white_hand
    if not hand or not F2.rage_in_use or sp.unit ~= F2.P or not landed(res) then return end
    local gain, crit = e.main_hand_rage, e.main_hand_crit_rage
    if hand == "oh" then gain, crit = e.off_hand_rage, e.off_hand_crit_rage end
    if res.outcome == E.OUT_CRIT then
      if e.crit_multiplies_swing then gain = gain * 2 else gain = gain + crit end
    end
    F2:add_rage(gain, nil, true)
  end)
end

-- A potion that fills a bar other than mana (Mighty Rage), with its buff.
FX.potion_resource = function(F, e)
  local sp = F.spell_by_key["i" .. e.item_id]
  if not sp then return end
  local aura = e.aura and F.P.auras[e.aura]
  sp.apply = function(F2)
    if aura then F2:activate(aura) end
    for _, g in ipairs(e.gains or {}) do
      local gain = (g.min + random() * g.spread) * (e.stone_multiplier or 1)
      if g.resource == "ResourceTypeRage" then
        if gain > 0 then F2:add_rage(gain / 10) end
      elseif g.resource == "ResourceTypeMana" then
        if gain > 0 and F2.P.has_mana then F2:add_mana(gain, sp.key) end
      end
    end
  end
  -- one that gives mana waits until the mana has room for it
  local mana = 0
  for _, g in ipairs(e.gains or {}) do
    if g.resource == "ResourceTypeMana" then mana = mana + (g.min + g.spread) * (e.stone_multiplier or 1) end
  end
  if mana > 0 then
    sp.should_activate = function(F2)
      return not F2.P.has_mana or E.mana_deficit_after(F2, e.regen_window_seconds or 5) >= mana
    end
  end
end

-- A chance on a landed melee hit to swing the main hand again at once.
FX.extra_attack_proc = function(F, e)
  local aura = F.P.auras[e.trigger_aura]
  -- a weapon's own proc lists a chance per spell (from its procs per minute)
  local chances
  if e.chances and #e.chances > 0 then
    chances = {}
    for _, c in ipairs(e.chances) do
      local sp = F.spells[c.spell + 1]
      if sp then chances[sp] = c.chance end
    end
  end
  F:hook("spell_hit", function(F2, sp, res)
    if sp.unit ~= F2.P or not landed(res) then return end
    local c = e.proc_chance
    if chances then
      c = chances[sp]
      if not c then return end
      c = c * (e.proc_chance or 1)
    else
      if sp.flags.SpellFlagProc then return end
      local pm = sp.proc_mask
      if not (pm.ProcMaskMeleeMHAuto or pm.ProcMaskMeleeOHAuto or pm.ProcMaskMeleeMHSpecial or pm.ProcMaskMeleeOHSpecial) then return end
    end
    if aura and not F2:icd_ready(aura) then return end
    if c ~= 1 and random() > c then return end
    if aura then F2:icd_use(aura) end
    F2:extra_mh_attacks(e.attacks)
  end)
end

-- Only one member of a category is up at a time (stances, shouts).
FX.exclusive_category = function(F, e)
  local unit = e.unit == "target" and F.T or F.P
  local members = {}
  for _, m in ipairs(e.members or {}) do
    local a = unit.auras[m.aura]
    if a then members[#members + 1] = a; a.exclusive_priority = m.priority end
  end
  -- the armor each stack of the one armor debuff leaves on the target
  if e.armor_by_stacks and members[1] and not F.armor_by_stacks then
    F.armor_by_stacks = e.armor_by_stacks
    F.armor_stack_aura = members[1]
    F:aura_hook(members[1], "on_stacks", function(F2) update_armor(F2) end)
    F:aura_hook(members[1], "on_expire", function(F2) update_armor(F2) end)
    F:hook("reset", function(F2) update_armor(F2) end)
  end
  if #members < 2 then return end
  F.exclusive = F.exclusive or {}
  F.exclusive[e.category] = members
  for _, a in ipairs(members) do
    F:aura_hook(a, "on_gain", function(F2)
      for _, other in ipairs(members) do
        if other ~= a and other.active then F2:deactivate(other) end
      end
    end)
  end
end

---------------------------------------------------------------------------
-- energy and combo points
---------------------------------------------------------------------------
-- Energy ticks are counted when the clock moves instead of costing an event each.
function Fight:sync_energy(t)
  local nxt = self.energy_next
  local dur = self.energy_tick
  local n = floor((t - nxt) / dur) + 1
  local P = self.P
  local e = P.energy + n * P.energy_per_tick * (P.energy_regen or 1)
  P.energy = e < P.max_energy and e or P.max_energy
  self.energy_next = nxt + n * dur
end

function Fight:time_to_next_energy_tick()
  local t = self.energy_next - self.now
  return t > 0 and t or 0
end

function Fight:add_energy(amount)
  local P = self.P
  if not P.has_energy then return end
  local e = P.energy + amount
  P.energy = e < P.max_energy and e or P.max_energy
end

function Fight:spend_energy(amount)
  local P = self.P
  P.energy = P.energy - amount
end

function Fight:add_combo_points(n)
  local P = self.P
  local c = P.combo_points + n
  P.combo_points = c < P.max_combo_points and c or P.max_combo_points
end

-- Gives back part of what an ability cost when it missed.
function Fight:refund(sp)
  local c = sp.cost
  if not c or c.refund == 0 then return end
  local amount = c.refund * sp.cur_cost
  if c.resource == "energy" then self:add_energy(amount)
  elseif c.resource == "rage" and self.add_rage then self:add_rage(amount, nil, true)
  elseif c.resource == "focus" and self.add_focus then self:add_focus(sp.unit, amount) end
end

---------------------------------------------------------------------------
-- shared effects
---------------------------------------------------------------------------
local function chance_map(F, list)
  local map = {}
  for _, c in ipairs(list or {}) do
    local sp = F.spells[c.spell + 1]
    if sp then map[sp] = c.chance end
  end
  return map
end

-- A raid buff that is up for a share of the fight.
FX.fixed_uptime_aura = function(F, e)
  local aura = F.P.auras[e.aura] or F.T.auras[e.aura]
  if not aura then return end
  local function up(F2)
    if e.uptime >= 1 or random() < e.uptime then
      aura.duration = INF
      F2:activate(aura)
    end
  end
  -- it goes up a moment before the pull, after any prepull casts
  F:hook("begin", function(F2, start)
    if start < -1 then F2:schedule(-1, E.PRI_GCD, up) else up(F2) end
  end)
end

-- The tanks' Sunder Armor going up at the start of the fight.
FX.sunder_armor_ramp = function(F, e)
  local aura = F.T.auras[e.aura]
  if not aura then return end
  F.armor_by_stacks = e.armor_by_stacks
  F.armor_stack_aura = aura
  F:aura_hook(aura, "on_stacks", function(F2) update_armor(F2) end)
  F:aura_hook(aura, "on_expire", function(F2) update_armor(F2) end)
  local function tick(F2, left)
    if not aura.active then F2:activate(aura) end
    F2:set_stacks(aura, aura.stacks + 1)
    update_armor(F2)
    if left > 1 then F2:schedule(F2.now + e.period, PRI_DOT, tick, left - 1) end
  end
  F:hook("reset", function(F2)
    update_armor(F2)
    F2:schedule(0, PRI_DOT, tick, e.ticks)
  end)
end

-- Enchant Weapon - Crusader: a chance on hit for 100 Strength, one buff per hand.
FX.crusader = function(F, e)
  local chances = chance_map(F, e.chances)
  local mh, oh = F.P.auras[e.mh_aura], F.P.auras[e.oh_aura]
  local function fire(F2, aura) F2:activate(aura) end
  F:hook("spell_hit", function(F2, sp, res)
    local c = chances[sp]
    if not c or not landed(res) then return end
    if random() >= c then return end
    local aura = (sp.proc_mask.ProcMaskMeleeOHAuto or sp.proc_mask.ProcMaskMeleeOHSpecial) and oh or mh
    if aura then F2:schedule(F2.now + E.BATCH, PRI_DOT, fire, aura) end
  end)
end

-- A weapon or trinket that sometimes turns on a stat buff when you hit.
FX.stat_proc = function(F, e)
  local chances = chance_map(F, e.chances)
  local aura = F.P.auras[e.aura]
  local trigger = F.P.auras[e.trigger_aura]
  if not aura then return end
  local function fire(F2)
    F2:activate(aura)
    if e.add_stack then F2:add_stack(aura) end
  end
  F:hook("spell_hit", function(F2, sp, res)
    local c = chances[sp]
    if not c or not landed(res) then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if random() >= c then return end
    if trigger then F2:icd_use(trigger) end
    F2:schedule(F2.now + (e.delay or E.BATCH), PRI_DOT, fire)
  end)
end

-- A weapon that sometimes throws a bolt of its own at what you hit.
FX.spell_data_damage_proc = function(F, e)
  local bolt = e.spell and F.spells[e.spell + 1]
  if not bolt then return end
  local chances = e.chances and chance_map(F, e.chances)
  local hears = (not chances) and E.index_set(F, e.trigger_spells or {})
  local kind = e.can_crit and "hitcrit" or "hit"
  -- some of these (Shadow Oil) cannot fire again for a while
  local trigger = e.trigger_aura and F.P.auras[e.trigger_aura]
  local icd = trigger and trigger.icd
  local ready = -E.INF
  if icd then F:hook("reset", function() ready = -E.INF end) end
  bolt.apply = function(F2, s, target)
    -- the damage is an average with a spread, or a roll between two numbers
    local base
    if e.roll then base = e.roll[1] + random() * (e.roll[2] - e.roll[1]) else base = F2:effect_roll(e.average, e.variance or 0) end
    local res = F2:calc_damage(s, target, base, kind)
    if s.missile_speed > 0 then F2:deal_damage_after_travel(s, res) else F2:deal_damage(s, res, false) end
  end
  F:hook("spell_hit", function(F2, sp, res)
    local c
    if chances then c = chances[sp] elseif hears[sp] then c = e.proc_chance end
    if not c then return end
    -- a rate per minute of casting: the chance follows the length of the cast that landed
    if e.cast_time_ppm then c = math.min(1, e.cast_time_ppm * math.max(sp.cur_cast_time or 0, 1500000) / 60000000) end
    if e.landed_only and not landed(res) then return end
    if e.require_damage and res.damage == 0 then return end
    if icd and F2.now < ready then return end
    if c ~= 1 and random() >= c then return end
    if icd then ready = F2.now + icd end
    F2:cast(bolt, res.target or F2.T)
  end)
end

-- Rumination: a white swing that misses can strike again at once with the same hand, behind
-- the aura's recovery time. The strike is the hand's weapon damage as a special attack.
FX.miss_strikes_again = function(F, e)
  local aura = F.P.auras[e.trigger_aura]
  if not aura then return end
  local by_swing = {}
  for _, pair in ipairs(e.strikes or {}) do
    local swing, strike = F.spells[pair.swing + 1], F.spells[pair.strike + 1]
    if swing and strike then
      by_swing[swing] = strike
      local off = pair.strike == e.off_hand_strike
      strike.apply = function(F2, sp, target)
        local ap = F2:melee_attack_power(sp.unit)
        local base = off and F2:oh_weapon_damage(ap) or F2:mh_weapon_damage(ap)
        F2:deal_damage(sp, F2:calc_physical(sp, target, base, "special"), false)
      end
    end
  end
  F:hook("spell_hit", function(F2, sp, res)
    local strike = by_swing[sp]
    if not strike or res.outcome ~= OUT_MISS or not aura.active then return end
    if not F2:icd_ready(aura) or random() > e.proc_chance then return end
    F2:icd_use(aura)
    F2:cast(strike, res.target or F2.T)
  end)
end

-- Armor set bonuses that give energy or mana back on a hit.
FX.energize_proc = function(F, e)
  local chances = chance_map(F, e.chances)
  local trigger = F.P.auras[e.trigger_aura]
  local function fire(F2)
    if e.energy then F2:add_energy(e.energy) end
    if e.mana and F2.P.has_mana then F2:add_mana(e.mana, "energize") end
    if e.rage and F2.add_rage then F2:add_rage(e.rage) end
  end
  F:hook("spell_hit", function(F2, sp, res)
    local c = chances[sp]
    if not c or not landed(res) then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if random() >= c then return end
    if trigger then F2:icd_use(trigger) end
    F2:schedule(F2.now + (e.delay or E.BATCH), PRI_DOT, fire)
  end)
end

FX.dragonbreath_chili = function(F, e)
  local set = E.index_set(F, e.trigger_spells)
  local trigger = F.P.auras[e.trigger_aura]
  local breath = F.spell_by_key["s" .. e.spell_id]
  if not breath then return end
  breath.apply = function(F2, sp, target)
    F2:deal_damage(sp, F2:calc_damage(sp, target, F2:roll(e.roll_min, e.roll_max), "hitcrit"), false)
  end
  local function fire(F2) F2:cast(breath, F2.T) end
  F:hook("spell_hit", function(F2, sp, res)
    if not set[sp] or not landed(res) then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if random() >= e.proc_chance then return end
    if trigger then F2:icd_use(trigger) end
    F2:schedule(F2.now + (e.delay or E.BATCH), PRI_DOT, fire)
  end)
end

-- Windfury Totem under Forever's rules: a chance on hit for one extra main hand strike with bonus attack power.
FX.windfury_totem = function(F, e)
  local trigger = F.P.auras[e.trigger_aura]
  local extra = e.extra_attack_spell and F.spells[e.extra_attack_spell + 1]
  if not extra or not e.strike_attack_power then return end
  local set = E.index_set(F, e.trigger_spells)
  local bonus = e.strike_attack_power
  extra.apply = function(F2, sp, target)
    local U = sp.unit
    local base = weapon_damage(U.main_hand or U.melee.main_hand, F2:melee_attack_power(U) + bonus)
    F2:deal_damage(sp, F2:calc_physical(sp, target, base, "special"), false)
  end
  F.windfury = { trigger = trigger, extra = extra, set = set }
  local chance = e.trigger_proc_chance
  local function try(F2, sp, res)
    if not set[sp] or not landed(res) then return end
    if e.trigger_require_damage and res.damage == 0 then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if chance ~= 1 and random() > chance then return end
    if trigger then F2:icd_use(trigger) end
    F2:cast(extra, res.target or F2.T)
  end
  F.windfury.try = try
  -- a cast that rolls the totem without being one of its usual swings (Execute)
  F.windfury.roll = function(F2, sp, res)
    if not landed(res) then return end
    if trigger and not F2:icd_ready(trigger) then return end
    if chance ~= 1 and random() > chance then return end
    if trigger then F2:icd_use(trigger) end
    F2:cast(extra, res.target or F2.T)
  end
  F:hook("spell_hit", try)
end

FX.conjured_energy = function(F, e)
  local sp = F.spell_by_key["i" .. e.item_id]
  if not sp then return end
  local g = e.gains[1]
  sp.apply = function(F2)
    local rolled = random() * g.spread
    F2:add_energy(g.min + (g.spread > 1 and rolled or g.spread))
  end
  sp.should_activate = function(F2)
    local P = F2.P
    if not P.has_energy then return false end
    return e.selected and P.max_energy - P.energy >= (g.min + g.spread) - (e.spill or 0)
  end
end

FX.goblin_sapper = function(F, e)
  local sp = F.spell_by_key["i" .. e.item_id]
  if not sp then return end
  sp.apply = function(F2, s, target)
    local base = F2:roll(e.min_damage, e.max_damage) * (e.aoe_cap_multiplier or 1)
    F2:deal_damage(s, F2:calc_damage(s, target, base, "hitcrit"), false)
    E.self_hit(F2, F2:roll(e.min_damage, e.max_damage)) -- the blast also hurts the player
  end
end

-- A buff that makes the next ability of a kind cheaper, and goes away when one is used.
function E.discount_aura(F, aura, class_spells, reduction)
  local set = {}
  for _, c in ipairs(class_spells or {}) do set[c] = true end
  local spells = F:spells_with_class(set)
  local mod = F:register_mod("power_cost_flat", -reduction, spells)
  local member = {}
  for _, sp in ipairs(spells) do member[sp] = true end
  F:aura_hook(aura, "on_gain", function(F2) F2:activate_mod(mod) end)
  F:aura_hook(aura, "on_expire", function(F2) F2:deactivate_mod(mod) end)
  F:hook("apply_effects", function(F2, sp)
    if aura.active and member[sp] then F2:deactivate(aura) end
  end)
end

-- The first ability of a fight costs less.
FX.poised = function(F, e)
  local aura = F.P.auras[e.aura]
  if not aura then return end
  E.discount_aura(F, aura, e.class_spells, e.cost_reduction)
  F:hook("reset", function(F2) F2:activate(aura) end)
end

-- When the next swing of a kind is due, for rotations that time casts around swings.
function Fight:auto_time_to_next(kind)
  local A = self.autos
  if not A then return 0 end
  local mh = A.mh and A.mh.swing_at or INF
  local oh = A.oh and A.oh.swing_at or INF
  local ranged = A.ranged and A.ranged.swing_at or INF
  local at
  if kind == "MainHandAuto" then at = mh
  elseif kind == "OffHandAuto" then at = oh
  elseif kind == "RangedAuto" then at = ranged
  elseif kind == "MeleeAuto" then at = mh < oh and mh or oh
  else at = math.min(mh, oh, ranged) end
  local left = at - self.now
  return left > 0 and left or 0
end

-- How long ago the last swing of a kind was.
function Fight:auto_time_since_last(kind)
  local A = self.autos
  if not A then return 0 end
  local now = self.now
  local function since(a) return a and (now - (a.previous_swing or -INF)) or INF end
  if kind == "MainHandAuto" then return since(A.mh) end
  if kind == "OffHandAuto" then return since(A.oh) end
  if kind == "RangedAuto" then return since(A.ranged) end
  local v = since(A.mh)
  if A.oh and A.oh.enabled then v = math.min(v, since(A.oh)) end
  if kind ~= "MeleeAuto" and A.ranged and A.ranged.enabled then v = math.min(v, since(A.ranged)) end
  return v
end
