-- SpecSim: pets (a warlock's demon, a hunter's beast): a second unit with its own stats, swings and spells.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local Fight, FX = E.Fight, E.effects
local US, INF = E.US, E.INF
local random = E.random
local floor, max = math.floor, math.max
local HEARTBEAT = 5250000

local function copy(t)
  local o = {}
  for k, v in pairs(t) do o[k] = v end
  return o
end

function E.bind_pets(F)
  F.pets = {}
  F.pet_by_label = {}
  local list = F.data.pets
  if not list or #list == 0 then return end
  local M = E.melee_internal
  if not F.autos then
    F.autos = { all = {}, active = {}, owner = F }
  end
  local A = F.autos
  for n, pd in ipairs(list) do
    local U = E.build_unit(F, pd, false)
    U.is_pet, U.label, U.pet_index = true, pd.label, n
    U.reaction = pd.reaction or 100000
    U.distance0 = pd.distance_yards or 0
    U.spells, U.spell_by_key = {}, {}
    for _, a in ipairs(U.aura_list) do
      if a.icd_timer then a.icd_timer = "pet" .. n .. ":" .. a.icd_timer end
    end
    for i, s in ipairs(pd.spells or {}) do
      local sp = E.build_spell(F, U, s, i)
      if sp.cd then sp.cd = "pet" .. n .. ":" .. sp.cd end
      if sp.shared_cd then sp.shared_cd = "pet" .. n .. ":" .. sp.shared_cd end
      U.spells[i] = sp
      if sp.key and not U.spell_by_key[sp.key] then U.spell_by_key[sp.key] = sp end
      F.all_spells[#F.all_spells + 1] = sp
      local b = sp.class_spell and E.behaviors[sp.class_spell]
      if b then
        sp.behavior = b
        sp.apply = b.apply
      end
    end
    local m = pd.melee
    U.melee = m
    U.attacks = {}
    if m and m.auto_swing_melee then
      local function attack(hand, weapon, key, off)
        local sp = U.spell_by_key[key]
        if not sp or not weapon or (weapon.swing_speed or 0) <= 0 then return end
        local a = { hand = hand, weapon = weapon, sp = sp, unit = U, swing_at = INF, previous_swing = -INF,
          natural_ready_at = 0, extra_attacks = 0, speed = 1, duration = 0, enabled = false, cast_reset_at = 0 }
        sp.apply = function(F2, s, target)
          local base = E.weapon_damage(weapon, F2:melee_attack_power(U))
          if off then base = base * 0.5 end
          F2:deal_damage(s, F2:calc_physical(s, target, base, "white"), false)
        end
        U.attacks[#U.attacks + 1] = a
        A.all[#A.all + 1] = a
        return a
      end
      U.mh = attack("mh", m.main_hand, "oOtherActionAttack:1", false)
      if m.dual_wielding then U.oh = attack("oh", m.off_hand, "oOtherActionAttack:2", true) end
    end
    F.pets[n] = U
    F.pet_by_label[pd.label] = U
    F.units[#F.units + 1] = U
  end

  F:hook("reset", function(F2)
    local start = 0
    local rot = F2.rotation
    if rot and rot.prepull and rot.prepull[1] then start = rot.prepull[1].at end
    for _, U in ipairs(F2.pets) do
      local pd = U.data
      E.reset_actor(F2, U, pd)
      U.stats = copy(pd.stats)
      local mana = pd.mana
      U.max_mana = mana and mana.max or 0
      U.mana = U.max_mana
      U.has_mana = U.max_mana > 0
      U.regen_casting = mana and mana.regen_per_second_casting or 0
      U.regen_not_casting = mana and mana.regen_per_second_not_casting or 0
      U.last_custom, U.in_rotation = nil, false
      U.inherit_pending = false
      local focus = pd.focus
      if focus then
        U.has_focus = true
        U.max_focus, U.focus = focus.max, focus.max
        U.focus_per_tick, U.focus_tick = focus.regen_per_tick, focus.tick_duration
        U.focus_next = start + floor(random() * focus.tick_duration)
      end
      local m = U.melee
      if m then
        U.attack_speed = m.attack_speed_multiplier or 1
        U.melee_speed = m.melee_speed_multiplier or 1
        U.haste_rating = pd.stats.MeleeHasteRating or 0
        local haste = M.melee_haste(F2, U)
        if U.mh then
          M.set_speed(U.mh, haste)
          U.mh.previous_swing = -U.mh.duration
          U.mh.swing_at = 0
        end
        if U.oh then
          M.set_speed(U.oh, haste)
          U.oh.previous_swing = -U.oh.duration
          U.oh.swing_at = floor(US * U.oh.weapon.swing_speed / 2)
        end
      end
    end
    F2.heartbeat_offset = start - HEARTBEAT + floor(HEARTBEAT * random())
  end)

  local function arrive(F2, U, walk)
    local A2 = F2.autos
    U.distance = walk.move_to
    for _, a in ipairs({ U.oh or false, U.mh or false }) do
      if a then
        a.enabled = true
        a.swing_at = F2.now
        A2.active[#A2.active + 1] = a
      end
    end
    M.recompute_min(A2)
    F2:pet_next_action(U)
  end

  local function mana_tick(F2)
    for _, U in ipairs(F2.pets) do
      if U.has_mana then
        local regen = (F2.now < U.fsr) and U.regen_casting or U.regen_not_casting
        if regen > 0 then
          local v = U.mana + regen * 2
          U.mana = v < U.max_mana and v or U.max_mana
        end
      end
    end
    F2:schedule(F2.now + 2 * US, E.PRI_REGEN, mana_tick)
  end

  F:hook("start", function(F2)
    local A2 = F2.autos
    for _, U in ipairs(F2.pets) do
      if U.mh and U.distance <= 5 then
        local delay = floor(random() * (U.reaction / 1000)) * 1000
        if delay > 0 then
          U.mh.swing_at = U.mh.swing_at + delay
          if U.oh then U.oh.swing_at = U.oh.swing_at + delay end
        end
      end
    end
    for _, U in ipairs(F2.pets) do
      local walk = U.walk
      if walk and U.distance > walk.melee_range then
        -- the pet runs in first, looking every moment whether it has arrived
        local speed = U.data.movement_speed or 8
        local steps = math.ceil((U.distance - walk.melee_range) / speed * US / U.reaction - 1e-9)
        F2:schedule(steps * U.reaction, E.PRI_GCD, arrive, U, walk)
        F2:set_rotation_timer(U, steps * U.reaction)
      else
        for _, a in ipairs({ U.oh or false, U.mh or false }) do
          if a then
            a.enabled = true
            if a.swing_at == INF then a.swing_at = 0 end
            A2.active[#A2.active + 1] = a
          end
        end
        F2:set_gcd_timer(U, 0)
      end
    end
    M.recompute_min(A2)
    local has_mana = false
    for _, U in ipairs(F2.pets) do has_mana = has_mana or U.has_mana end
    if has_mana then F2:schedule(F2.now + 2 * US, E.PRI_REGEN, mana_tick) end
  end)
end

-- The pet's turn: its own little rotation, once per moment.
function Fight:pet_next_action(U)
  local now = self.now
  if now < 0 or U.in_rotation or U.rotation_timer > now then return end
  U.in_rotation = true
  if U.last_custom ~= now then
    U.last_custom = now
    if U.ai then U.ai(self, U) end
  end
  U.in_rotation = false
  if U.rotation_timer <= now then
    local nxt = now + U.reaction
    if U.gcd > nxt then nxt = U.gcd end
    self:set_rotation_timer(U, nxt)
  end
end

function Fight:pet_react(U)
  self:pet_next_action(U)
  local at = self.now + U.reaction
  if U.rotation_timer > at then self:set_rotation_timer(U, at) end
end

-- Focus comes back in small ticks; it is brought up to date when it is looked at.
function Fight:update_focus(U)
  if not U.has_focus then return end
  local nxt = U.focus_next
  local now = self.now
  if now < nxt then return end
  local n = floor((now - nxt) / U.focus_tick) + 1
  local v = U.focus + n * U.focus_per_tick
  U.focus = v < U.max_focus and v or U.max_focus
  U.focus_next = nxt + n * U.focus_tick
end

function Fight:spend_focus(U, amount)
  self:update_focus(U)
  U.focus = U.focus - amount
end

-- A pet's swing timer follows a change of its attack speed.
function Fight:rescale_pet_swing(U)
  local mh = U.mh
  if not mh or not mh.enabled then return end
  local M = E.melee_internal
  local old = mh.speed
  M.set_speed(mh, M.melee_haste(self, U))
  local left = mh.swing_at - self.now
  if left > 0 then mh.swing_at = self.now + floor(left * old / mh.speed) end
  M.recompute_min(self.autos)
end

local function pet_speed(F, U, amount)
  U.melee_speed = U.melee_speed * amount
  F:rescale_pet_swing(U)
end

-- A pet that swings at its owner's speed takes a change at its next update.
function Fight:pet_melee_speed(amount)
  local pets = self.pets
  if not pets then return end
  for i = 1, #pets do
    local U = pets[i]
    if U.data.inherits_melee_speed then
      local off = self.heartbeat_offset or 0
      local beats = floor((self.now - off) / HEARTBEAT)
      self:schedule(HEARTBEAT * (beats + 1) + off, E.PRI_DOT, pet_speed, U, amount)
    end
  end
end

-- The owner's stats reach the pet a few seconds late, at the next pet update.
local function inherit(F, U)
  U.inherit_pending = false
  local base, own = F.data.player.stats, F.P.stats
  local pd = U.data
  local sums = {}
  for _, t in ipairs(pd.inheritance or {}) do
    sums[t.pet] = (sums[t.pet] or 0) + t.coefficient * ((own[t.owner] or 0) - (base[t.owner] or 0))
  end
  for stat, delta in pairs(sums) do
    U.stats[stat] = (pd.stats[stat] or 0) + delta
  end
end

function Fight:pets_owner_changed()
  local pets = self.pets
  if not pets then return end
  for i = 1, #pets do
    local U = pets[i]
    if U.data.dynamic_stats and not U.inherit_pending then
      U.inherit_pending = true
      local off = self.heartbeat_offset or 0
      local beats = floor((self.now - off) / HEARTBEAT)
      self:schedule(HEARTBEAT * (beats + 1) + off, E.PRI_DOT, inherit, U)
    end
  end
end
