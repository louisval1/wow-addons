-- SpecSim: healing. A healer build casts its heals on itself for the whole fight, as the
-- reference does; what lands, less the usual overhealing of each spell, is its healing a second.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local Fight, FX = E.Fight, E.effects
local US = E.US
local random = E.random
local OUT_HIT, OUT_CRIT = E.OUT_HIT, E.OUT_CRIT

local PLAIN = { healing_dealt_multiplier = 1, healing_taken_multiplier = 1, table_healing_dealt_multiplier = 1 }
E.PLAIN_HEALING = PLAIN

function Fight:heal_crit_chance(sp)
  local c = (sp.unit.stats.SpellCritPercent + sp.bonus_crit_percent) / 100
  return c > 0 and c or 0
end

local function landed(F, sp, amount, periodic)
  local H = F.healing
  local id = sp.data and sp.data.action_id
  local fraction = id and (H.overheal[id.spell_id or 0] or H.overheal[-(id.item_id or 0)]) or 0
  local over = amount * fraction
  amount = amount - over
  local m = sp.metrics
  if F.now >= 0 or not H.prepull_waits then
    m.healing = (m.healing or 0) + amount
    m.overhealing = (m.overhealing or 0) + over
    H.done = H.done + amount
  end
  return amount
end

-- One direct heal: base plus the spell's share of healing power, the caster's and the target's
-- factors, then a crit roll. `unit` carries those factors (a class's own heal table gives them).
function Fight:heal(sp, base, unit, scale, crit_bonus)
  unit = unit or PLAIN
  local power = (sp.unit.stats.HealingPower or 0) + (unit.bonus_healing_taken or 0)
  if sp.bonus_coefficient > 0 then base = base + sp.bonus_coefficient * power end
  if scale then base = base * scale end
  local amount = base
  if not sp.flags.SpellFlagIgnoreAttackerModifiers then
    amount = amount * sp.damage_multiplier * sp.damage_multiplier_additive * (unit.healing_dealt_multiplier or 1)
  end
  if not sp.flags.SpellFlagIgnoreTargetModifiers then
    amount = amount * (unit.healing_taken_multiplier or 1) * (unit.table_healing_dealt_multiplier or 1)
  end
  local res = { outcome = OUT_HIT, target = self.P, heal = true }
  local m = sp.metrics
  if random() < self:heal_crit_chance(sp) + (crit_bonus or 0) then
    amount = amount * self:crit_multiplier(sp)
    res.outcome = OUT_CRIT
    m.crits = m.crits + 1
  else
    m.hits = m.hits + 1
  end
  if amount < 0 then amount = 0 end
  res.gross = amount
  res.damage = landed(self, sp, amount)
  local hooks = self.hooks.heal_dealt
  for i = 1, #hooks do hooks[i](self, sp, res) end
  return res
end

-- One tick of a heal over time. crit: whether ticks can crit.
function Fight:heal_tick(sp, amount, crit)
  local res = { outcome = OUT_HIT, target = self.P, heal = true, periodic = true }
  local m = sp.metrics
  if crit and random() < self:heal_crit_chance(sp) then
    amount = amount * self:crit_multiplier(sp)
    res.outcome = OUT_CRIT
    m.crit_ticks = m.crit_ticks + 1
  else
    m.ticks = m.ticks + 1
  end
  if amount < 0 then amount = 0 end
  res.gross = amount
  res.damage = landed(self, sp, amount, true)
  local hooks = self.hooks.heal_tick
  for i = 1, #hooks do hooks[i](self, sp, res) end
  return res
end

-- A heal of a fixed size (a proc, a share of another heal): no power, no crit.
function Fight:heal_flat(sp, amount)
  sp.metrics.hits = sp.metrics.hits + 1
  return landed(self, sp, amount)
end

-- Called while the fight is built, before the effects are bound.
function E.bind_heal(F, data)
  F.hooks.heal_dealt = F.hooks.heal_dealt or {}
  F.hooks.heal_tick = F.hooks.heal_tick or {}
  local H = { done = 0, overheal = {}, prepull_waits = data.player.prepull_casts_finish_on_pull }
  F.healing = H
  F.healer = data.role == "healer"
  for _, o in ipairs(data.player.overheal or {}) do
    if o.spell_id then H.overheal[o.spell_id] = o.fraction
    elseif o.item_id then H.overheal[-o.item_id] = o.fraction end
  end
  F:hook("reset", function(F2) F2.healing.done = 0 end)
end

local tank_measures = Fight.finish_measures
function Fight:finish_measures(dps, duration)
  if self.healer then
    self.measures = { hps = self.healing.done / (duration / US) }
    return self.measures.hps
  end
  if tank_measures then return tank_measures(self, dps, duration) end
end

-- An absorb shield counts as healing done, with no overhealing taken off.
function Fight:shield(sp, amount)
  local H = self.healing
  if amount <= 0 then return end
  local m = sp.metrics
  m.hits = m.hits + 1
  if self.now >= 0 or not H.prepull_waits then
    m.shielding = (m.shielding or 0) + amount
    H.done = H.done + amount
  end
end

-- The heal table most healers share: direct heals, heals over time, shields, heals that jump
-- to more of the party and Prayer of Mending.
local log, floor, min = math.log, math.floor, math.min

local function hot_tick(F, dot)
  local rec = dot.heal_rec
  local unit = rec.book.unit
  local n = dot.ticks_done
  local amount = (dot.heal_snapshot or 0) + ((dot.base_tick_count + 1) / 2 - n) * (dot.heal_drop or 0)
  amount = amount * (unit.healing_taken_multiplier or 1) * (unit.table_healing_dealt_multiplier or 1)
  for _ = 1, rec.tick_players do F:heal_tick(dot.sp, amount, rec.tick_can_crit) end
end

local function old_tick(F, sp, amount, players, crit)
  for _ = 1, players do F:heal_tick(sp, amount, crit) end
end

local function scale_tick(rec, dot, base)
  local unit = rec.book.unit
  local sp = rec.sp
  local caster = sp.flags.SpellFlagIgnoreAttackerModifiers and 1 or (unit.healing_dealt_multiplier or 1)
  return base * caster * (unit.periodic_healing_dealt_multiplier or 1) * dot.periodic_multiplier
end

local function apply_hot(F, rec, scale)
  local h, sp = rec.h, rec.sp
  local dot = sp.dot
  if not h.tick or not dot then return end
  local unit = rec.book.unit
  local aura = dot.aura
  -- cast again while it runs: what was left of the old one still lands (on someone else)
  if aura.active and not dot.channeled and dot.tick_next_at then
    local ends = min(aura.expires, F.duration or aura.expires)
    local taken = (unit.healing_taken_multiplier or 1) * (unit.table_healing_dealt_multiplier or 1)
    for i = 0, (dot.remaining_ticks or 0) - 1 do
      local at = dot.tick_next_at + i * dot.tick_period
      if at > ends then break end
      if at > F.now then
        local size = (dot.heal_snapshot or 0) + ((dot.base_tick_count + 1) / 2 - (dot.ticks_done + i + 1)) * (dot.heal_drop or 0)
        F:schedule(at, E.PRI_GCD, old_tick, sp, size * taken, rec.tick_players, rec.tick_can_crit)
      end
    end
  end
  local power = (sp.unit.stats.HealingPower or 0)
  local coef = dot.bonus_coefficient or 0
  local base = h.tick + (coef > 0 and coef * power or 0)
  local snapshot = scale_tick(rec, dot, base) * scale
  local drop = h.tick_base_drop and scale_tick(rec, dot, h.tick_base_drop) * scale or 0
  local copied = 0
  if h.copied_tick_coefficient then copied = scale_tick(rec, dot, (h.copied_tick_coefficient - coef) * power) * scale end
  F:apply_dot(dot)
  dot.heal_snapshot, dot.heal_drop, dot.heal_copied = snapshot, drop, copied
  if h.tick_on_application then hot_tick(F, dot) end
end

local function injured_others(F, party)
  local window = (party.injured_window or 0) / US
  local n = 0
  for i = 2, #party.hit_rates do
    if random() < 1 - math.exp(-party.hit_rates[i] * window) then n = n + 1 end
  end
  return n
end

-- scale: a factor on everything this cast does; first_crit: extra crit chance of its first heal
local function cast_heal(F, rec, scale, first_crit)
  local h, sp, book = rec.h, rec.sp, rec.book
  scale = scale or 1
  local unit = book.unit
  if h.direct then
    local share, first_bonus = scale, 1
    local hb = h.hot_bonus
    if hb then
      for _, id in ipairs(hb.spell_ids or {}) do
        local other = book.by_id[id]
        if other and other.sp.dot and other.sp.dot.aura.active then
          if hb.first_only then first_bonus = hb.multiplier else share = share * hb.multiplier end
          break
        end
      end
    end
    local targets = h.targets or 1
    if h.smart == "chain" and book.party then
      targets = 1 + min(injured_others(F, book.party), targets - 1)
    end
    for jump = 1, targets do
      local base = F:effect_roll(h.direct.average, h.direct.variance)
      local past = jump > 1 and (h.past_first_multiplier or 1) or first_bonus
      local res = F:heal(sp, base, unit, share * past, jump == 1 and first_crit or nil)
      if rec.after_heal then rec.after_heal(F, rec, res) end
      share = share * (h.jump_multiplier or 1)
    end
  end
  apply_hot(F, rec, scale)
  if h.absorb then
    local power = (sp.unit.stats.HealingPower or 0) + (unit.bonus_healing_taken or 0)
    local base = h.absorb + (sp.bonus_coefficient > 0 and sp.bonus_coefficient * power or 0)
    if not sp.flags.SpellFlagIgnoreAttackerModifiers then
      base = base * sp.damage_multiplier * sp.damage_multiplier_additive * (unit.healing_dealt_multiplier or 1)
    end
    F:shield(sp, base * scale)
  end
end
E.cast_heal = cast_heal

-- Prayer of Mending: it heals whoever holds it when they are next hit, then jumps on.
local function mending_wait(F, book, run)
  local rate = book.party.hit_rates[run.holder]
  local wait = -log(1 - random()) / rate * US
  if wait > run.duration then book.mending = nil return end
  book.mending = run
  run.ev = F:schedule(F.now + floor(wait), E.PRI_LOW, book.mending_hop, run)
end

FX.heals = function(F, e)
  if not F.healer then return end
  local book = { unit = e.player or PLAIN, by_id = {}, party = e.party, list = {} }
  book.unit.bonus_healing_taken = e.bonus_healing_taken or 0
  F.heal_book = book
  book.mending_hop = function(F2, run)
    if book.mending ~= run then return end
    book.mending = nil
    local rec = run.rec
    F2:heal(rec.sp, F2:effect_roll(rec.h.direct.average, rec.h.direct.variance), book.unit)
    run.charges = run.charges - 1
    if run.charges == 0 then return end
    local members = #book.party.hit_rates
    local pick = floor(random() * (members - 1))
    if pick > members - 2 then pick = members - 2 end
    if pick >= run.holder - 1 then pick = pick + 1 end
    run.holder = pick + 1
    mending_wait(F2, book, run)
  end
  F:hook("reset", function() book.mending = nil end)
  for _, h in ipairs(e.heals or {}) do
    local sp
    for _, s in ipairs(F.spells) do
      local id = s.data and s.data.action_id
      if s.unit == F.P and id and id.spell_id == h.spell_id and (id.tag or 0) == 0 then sp = s break end
    end
    if sp then
      local rec = { h = h, sp = sp, book = book, tick_can_crit = h.tick_can_crit,
        tick_players = (not h.direct) and (h.targets or 1) or 1 }
      book.by_id[h.spell_id] = rec
      book.list[#book.list + 1] = rec
      sp.heal_rec = rec
      if sp.dot then
        sp.dot.heal_rec = rec
        sp.dot.on_tick = hot_tick
      end
      local mending = type(h.smart) == "table" and h.smart.mending
      if mending and book.party then
        sp.apply = function(F2)
          book.mending = nil
          mending_wait(F2, book, { rec = rec, charges = mending.charges, duration = mending.duration, holder = 1 })
        end
      else
        sp.apply = function(F2) cast_heal(F2, rec, 1) end
      end
    end
  end
end

-- A cooldown someone else in the raid gives the player (a Mana Tide Totem in the group).
FX.external_cooldown = function(F, e)
  local sp
  for _, s in ipairs(F.spells) do
    local id = s.data and s.data.action_id
    if id and id.spell_id == e.spell_id and (id.tag or 0) == (e.spell_tag or 0) then sp = s break end
  end
  local aura = F.P.auras[e.aura]
  if not sp or not aura then return end
  local ready = -E.INF
  F:hook("reset", function() ready = -E.INF end)
  local act = e.activation or {}
  sp.extra_condition = function(F2) return F2.now >= ready and not aura.active end
  sp.should_activate = function(F2)
    if act.kind == "not_before" then return F2.now >= (act.time or 0) end
    if act.kind == "mana_at_most" then return F2.P.mana <= (act.threshold or 0) end
    return true
  end
  sp.apply = function(F2)
    F2:activate(aura)
    ready = F2.now + (e.cooldown or 0)
  end
end

-- A fixed heal that can crit (Bloom).
function Fight:heal_fixed(sp, amount)
  local m = sp.metrics
  if random() < self:heal_crit_chance(sp) then
    amount = amount * self:crit_multiplier(sp)
    m.crits = m.crits + 1
  else
    m.hits = m.hits + 1
  end
  return landed(self, sp, amount)
end

-- An aura that makes the next cast instant (Nature's Swiftness).
FX.instant_cast_aura = function(F, e)
  local sp, aura = F.spell_by_key["s" .. e.spell_id], F.P.auras[e.aura]
  if not sp or not aura then return end
  local mods, affected = {}, {}
  for _, c in ipairs(e.changes or {}) do
    local s = F.spells[c.spell + 1]
    if s and E.mod_apply[c.kind] then
      mods[#mods + 1] = F:register_mod(c.kind, c.value, { s })
      affected[s] = true
    end
  end
  sp.apply = function(F2) F2:activate(aura) end
  F:aura_hook(aura, "on_gain", function(F2) for i = 1, #mods do F2:activate_mod(mods[i]) end end)
  F:aura_hook(aura, "on_expire", function(F2) for i = 1, #mods do F2:deactivate_mod(mods[i]) end end)
  F:hook("cast_complete", function(F2, s)
    if aura.active and affected[s] then F2:deactivate(aura) end
  end)
end

FX.water_shield = FX.water_shield or function(F, e)
  local sp, aura = F.spell_by_key["s" .. e.spell_id], F.P.auras[e.aura]
  if not sp or not aura then return end
  local triggers = E.index_set(F, e.trigger_spells or {})
  local ready = -E.INF
  F:hook("reset", function() ready = -E.INF end)
  sp.apply = function(F2)
    F2:deactivate(aura)
    F2:activate(aura)
    F2:set_stacks(aura, e.globes)
  end
  local function on_crit(F2, s, res)
    if res.outcome ~= OUT_CRIT or not triggers[s] or not aura.active or aura.stacks == 0 or F2.now < ready then return end
    -- the shield stays up with no globes left, as in the reference: it is not cast again
    aura.stacks = aura.stacks - 1
    F2:add_mana(F2.P.max_mana * e.mana_percent / 100, "water_shield")
    ready = F2.now + (e.icd or 0)
  end
  F:hook("spell_hit", on_crit)
  if F.hooks.heal_dealt then F:hook("heal_dealt", on_crit) end
end
FX.mana_tide_totem = FX.mana_tide_totem or E.noop
