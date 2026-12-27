-- SpecSim rotation reader: turns a priority list (the "APL" format used by
-- wowsims and MythicSim) into Lua closures.
local _, NS = ...
NS = NS or _G.SpecSimNS
local E = NS.Engine
local APL = {}
NS.APL = APL

local US, INF = E.US, E.INF
local QUEUE_WINDOW = 400000
local max, min, floor = math.max, math.min, math.floor

local function parse_const(s)
  s = tostring(s)
  local c = { const = true }
  if s == "true" or s == "false" then
    c.t = "bool"
    c.num = s == "true" and 1 or 0
    c.dur = c.num
    c.bool = s == "true"
    return c
  end
  if s:sub(-1) == "%" then
    c.t = "float"
    c.num = tonumber(s:sub(1, -2)) / 100
    c.dur = c.num * US
  elseif s:match("ms$") then
    c.t = "dur"
    c.dur = tonumber(s:sub(1, -3)) * 1000
    c.num = c.dur / US
  elseif s:match("s$") then
    c.t = "dur"
    c.dur = floor(tonumber(s:sub(1, -2)) * US + 0.5)
    c.num = c.dur / US
  elseif s:match("m$") and tonumber(s:sub(1, -2)) then
    c.t = "dur"
    c.dur = tonumber(s:sub(1, -2)) * 60 * US
    c.num = c.dur / US
  else
    c.t = "float"
    c.num = tonumber(s) or 0
    c.dur = c.num * US
  end
  c.bool = c.num ~= 0
  return c
end
APL.parse_const = parse_const

local function K(v, t) return { t = t, f = function() return v end, const = true, num = v, dur = v, bool = v } end

-- returns a closure giving the node's value as type t
local function as(node, t)
  if node.const and node.num ~= nil and type(node.num) == "number" then
    local v
    if t == "dur" then v = node.dur elseif t == "bool" then v = node.bool else v = node.num end
    return function() return v end
  end
  local f = node.f
  local nt = node.t
  if nt == t or (nt ~= "dur" and nt ~= "bool" and t ~= "dur" and t ~= "bool") then return f end
  if t == "dur" then
    if nt == "bool" then return function(F) return f(F) and 1 or 0 end end
    return function(F) return f(F) * US end
  elseif t == "bool" then
    return function(F) local v = f(F) return v ~= 0 and v ~= false end
  else
    if nt == "bool" then return function(F) return f(F) and 1 or 0 end end
    return function(F) return f(F) / US end
  end
end

local CMP = {
  OpEq = function(a, b) return a == b end, OpNe = function(a, b) return a ~= b end,
  OpLt = function(a, b) return a < b end, OpLe = function(a, b) return a <= b end,
  OpGt = function(a, b) return a > b end, OpGe = function(a, b) return a >= b end,
}

local compile

local function find_aura(F, v)
  local id = v.auraId
  if not id then return nil end
  local k = E.key(id)
  local unit = v.sourceUnit and v.sourceUnit.type
  if unit == "CurrentTarget" or unit == "Target" then
    -- some of the player's own debuffs are kept with the player (Winter's Chill, Fire Vulnerability)
    return F.T.aura_by_key[k] or F.wowsims_rules and F.P.aura_by_key[k] or nil
  end
  if unit == "Pet" then
    local pet = F.pets and F.pets[1]
    return pet and pet.aura_by_key[k]
  end
  local a = F.P.aura_by_key[k]
  if not a and id.tag == nil then
    -- an aura stored with a tag still answers the untagged id
    for _, x in ipairs(F.P.aura_list) do
      if x.key and x.key:match("^" .. k .. ":") then return x end
    end
  end
  return a
end

local function find_spell(F, v)
  local id = v.spellId
  if not id then return nil end
  if id.otherId == "OtherActionPotion" then
    for _, x in ipairs(F.spells) do
      if x.flags.SpellFlagCombatPotion then return x end
    end
    return nil
  end
  local sp = F.spell_by_key[E.key(id)]
  if not sp and id.tag == nil then
    local k = E.key(id)
    for _, x in ipairs(F.spells) do
      if x.key and x.key:match("^" .. k .. ":") then return x end
    end
  end
  return sp
end
APL.find_spell = find_spell

-- The spell a cast action presses: when the named one is not a rotation spell, its rotation twin (same id, other tag).
local function find_cast_spell(F, v)
  local sp = find_spell(F, v)
  if sp and not sp.flags.SpellFlagAPL and v.spellId and v.spellId.otherId ~= "OtherActionPotion" then
    local base = E.key({ spellId = v.spellId.spellId, itemId = v.spellId.itemId, otherId = v.spellId.otherId })
    for _, x in ipairs(F.spells) do
      if x.flags.SpellFlagAPL and x.key and (x.key == base or x.key:match("^" .. base:gsub("%-", "%%-") .. ":")) then return x end
    end
  end
  return sp
end

local values = {}

function values.const(F, v) return parse_const(v.val) end

-- A value that cannot be built (a spell the build lacks, say) drops out of
-- "and" and "or"; with nothing left there is no value at all.
local function fold(F, v, deciding)
  local fs = {}
  for _, x in ipairs(v.vals or {}) do
    local n = compile(F, x)
    if n then fs[#fs + 1] = as(n, "bool") end
  end
  local n = #fs
  if n == 0 then return nil end
  if n == 1 then return { t = "bool", f = fs[1] } end
  return { t = "bool", f = function(F2)
    for i = 1, n do if fs[i](F2) == deciding then return deciding end end
    return not deciding
  end }
end
values["and"] = function(F, v) return fold(F, v, false) end
values["or"] = function(F, v) return fold(F, v, true) end

values["not"] = function(F, v)
  local n = compile(F, v.val)
  if not n then return nil end
  local f = as(n, "bool")
  return { t = "bool", f = function(F2) return not f(F2) end }
end

function values.cmp(F, v)
  local l, r = compile(F, v.lhs), compile(F, v.rhs)
  if not l or not r then return nil end
  local t = l.t
  if l.const and not r.const then t = r.t end
  if t == "int" then t = "float" end
  local lf, rf = as(l, t), as(r, t)
  local op = CMP[v.op]
  return { t = "bool", f = function(F2) return op(lf(F2), rf(F2)) end }
end

function values.math(F, v)
  local l, r = compile(F, v.lhs), compile(F, v.rhs)
  if not l or not r then return nil end
  local op = v.op
  local dur = (l.t == "dur" or r.t == "dur")
  if op == "OpAdd" or op == "OpSub" then
    local t = dur and "dur" or "float"
    local lf, rf = as(l, t), as(r, t)
    if op == "OpAdd" then return { t = t, f = function(F2) return lf(F2) + rf(F2) end } end
    return { t = t, f = function(F2) return lf(F2) - rf(F2) end }
  end
  if op == "OpMul" then
    if l.t == "dur" and r.t ~= "dur" then
      local lf, rf = as(l, "dur"), as(r, "float")
      return { t = "dur", f = function(F2) return lf(F2) * rf(F2) end }
    elseif r.t == "dur" and l.t ~= "dur" then
      local lf, rf = as(l, "float"), as(r, "dur")
      return { t = "dur", f = function(F2) return lf(F2) * rf(F2) end }
    end
    local lf, rf = as(l, "float"), as(r, "float")
    return { t = "float", f = function(F2) return lf(F2) * rf(F2) end }
  end
  -- division
  if l.t == "dur" and r.t ~= "dur" then
    local lf, rf = as(l, "dur"), as(r, "float")
    return { t = "dur", f = function(F2) return lf(F2) / rf(F2) end }
  end
  local lf, rf = as(l, "float"), as(r, "float")
  return { t = "float", f = function(F2) return lf(F2) / rf(F2) end }
end

local function minmax(pick)
  return function(F, v)
    local ns, t = {}, "float"
    for _, x in ipairs(v.vals or {}) do
      local n = compile(F, x)
      if not n then return nil end
      ns[#ns + 1] = n
      if n.t == "dur" then t = "dur" end
    end
    local fs = {}
    for i, n in ipairs(ns) do fs[i] = as(n, t) end
    return { t = t, f = function(F2)
      local best = fs[1](F2)
      for i = 2, #fs do best = pick(best, fs[i](F2)) end
      return best
    end }
  end
end
values.max = minmax(max)
values.min = minmax(min)

function values.numberTargets() return K(1, "float") end
function values.frontOfTarget(F) return { t = "bool", f = function(F2) return F2.in_front end } end
function values.unitIsMoving() return { t = "bool", f = function(F2) return F2.P.moving or false end } end
function values.unitDistance() return { t = "float", f = function(F2) return F2.P.distance end } end
function values.remainingTime() return { t = "dur", f = function(F2) return F2.duration - F2.now end } end
function values.remainingTimePercent() return { t = "float", f = function(F2) return (F2.duration - F2.now) / F2.duration end } end
function values.currentTime() return { t = "dur", f = function(F2) return F2.now end } end
function values.currentTimePercent() return { t = "float", f = function(F2) return F2.now / F2.duration end } end
function values.currentManaPercent() return { t = "float", f = function(F2) return F2.P.mana / F2.P.max_mana end } end
function values.currentMana() return { t = "float", f = function(F2) return F2.P.mana end } end
function values.maxMana() return { t = "float", f = function(F2) return F2.P.max_mana end } end
function values.currentEnergy() return { t = "float", f = function(F2) return F2.P.energy end } end
function values.maxEnergy() return { t = "float", f = function(F2) return F2.P.max_energy end } end
function values.currentRage() return { t = "float", f = function(F2) return F2.P.rage end } end
function values.currentComboPoints() return { t = "float", f = function(F2) return F2.P.combo_points end } end
function values.timeToNextEnergyTick() return { t = "dur", f = function(F2) return F2:time_to_next_energy_tick() end } end
function values.gcdTimeToReady() return { t = "dur", f = function(F2) return max(0, F2.P.gcd - F2.now) end } end
function values.gcdIsReady() return { t = "bool", f = function(F2) return F2.P.gcd - F2.now <= QUEUE_WINDOW end } end

function values.isExecutePhase(F, v)
  local threshold = tonumber((v.threshold or "E20"):match("%d+"))
  return { t = "bool", f = function(F2) return F2.execute_phase <= threshold end }
end

function values.auraIsKnown(F, v) return K(find_aura(F, v) ~= nil, "bool") end

function values.auraIsActive(F, v)
  local a = find_aura(F, v)
  if not a then return K(false, "bool") end
  if v.includeReactionTime and F.wowsims_rules then return values.auraIsActiveWithReactionTime(F, v) end
  return { t = "bool", f = function() return a.active end }
end

function values.auraIsActiveWithReactionTime(F, v)
  local a = find_aura(F, v)
  if not a then return K(false, "bool") end
  return { t = "bool", f = function(F2) return a.active and F2.now - a.start >= F2.reaction end }
end

function values.auraIsInactive(F, v)
  local a = find_aura(F, v)
  if not a then return K(true, "bool") end
  if F.wowsims_rules and not v.includeReactionTime then
    return { t = "bool", f = function() return not a.active end }
  end
  return { t = "bool", f = function(F2)
    if a.active then return false end
    local fade = a.fade
    return fade == nil or fade < 0 or F2.now - fade >= F2.reaction
  end }
end
values.auraIsInactiveWithReactionTime = values.auraIsInactive

function values.auraNumStacks(F, v)
  local a = find_aura(F, v)
  if not a then return K(0, "float") end
  if v.includeReactionTime and F.wowsims_rules then
    -- the stacks as they stood a reaction ago
    local at, before = -INF, 0
    F:aura_hook(a, "on_stacks", function(F2, _, old)
      if F2.now - at >= F2.reaction then before = old end
      at = F2.now
    end)
    F:hook("reset", function() at, before = -INF, 0 end)
    return { t = "float", f = function(F2) return F2.now - at >= F2.reaction and a.stacks or before end }
  end
  return { t = "float", f = function() return a.stacks end }
end

function values.auraDuration(F, v)
  local a = find_aura(F, v)
  if not a then return nil end
  return { t = "dur", f = function() return a.duration end }
end

-- Whether the spell is being cast now: at a cast's end too, while the rotation picks what follows it.
function values.spellIsCasting(F, v)
  local sp = find_spell(F, v)
  if not sp then return K(false, "bool") end
  return { t = "bool", f = function(F2)
    local P = F2.P
    return P.hardcast_spell == sp and (P.picking or P.hardcast_expires > F2.now) or false
  end }
end

function values.auraRemainingTime(F, v)
  local a = find_aura(F, v)
  if not a then return K(0, "dur") end
  return { t = "dur", f = function(F2)
    if not a.active then return 0 end
    return a.expires - F2.now
  end }
end

function values.auraShouldRefresh(F, v)
  local a = find_aura(F, v)
  if not a then return K(true, "bool") end
  local o = v.maxOverlap and compile(F, v.maxOverlap)
  local of = o and as(o, "dur") or function() return 0 end
  return { t = "bool", f = function(F2)
    if a.never_refresh then return false end
    if a.refresh_live and F2.exclusive then
      -- another debuff of the same kind, at least as strong, already holds the place
      for _, members in pairs(F2.exclusive) do
        local mine = false
        for i = 1, #members do if members[i] == a then mine = true end end
        if mine then
          for i = 1, #members do
            local o = members[i]
            if o ~= a and o.active and (o.exclusive_priority or 0) >= (a.exclusive_priority or 0) then return false end
          end
        end
      end
    end
    if not a.active then return true end
    return a.expires - F2.now <= of(F2)
  end }
end

function values.auraInternalCooldown(F, v)
  local a = find_aura(F, v)
  if not a or not a.icd_timer then return K(0, "dur") end
  return { t = "dur", f = function(F2) return max(0, (F2.timers[a.icd_timer] or -INF) - F2.now) end }
end

local function dot_of(F, v)
  local sp = find_spell(F, v)
  if sp and sp.dot then return sp.dot, sp end
  -- the dot may live on a companion spell that shares the id (for example Moonfire's)
  local id = v.spellId
  local k = id and E.key({ spell_id = id.spellId, item_id = id.itemId })
  if k then
    for _, x in ipairs(F.spells) do
      if x.dot and x.key and x.key:match("^" .. k .. ":") then return x.dot, x end
    end
  end
  return nil, sp
end

function values.dotIsActive(F, v)
  local d = dot_of(F, v)
  if not d then return K(false, "bool") end
  return { t = "bool", f = function() return d.aura.active end }
end

-- one boss: "on every target" is "on the target"
values.dotIsActiveOnAllTargets = values.dotIsActive

-- The length of the spell's cooldown as it stands now, running or not.
function values.spellFullCooldown(F, v)
  local sp = find_spell(F, v)
  if not sp then return K(0, "dur") end
  return { t = "dur", f = function() return floor((sp.cd_duration or 0) * (sp.cd_multiplier or 1)) end }
end

-- The spell's global cooldown as haste leaves it.
function values.spellGcdHastedDuration(F, v)
  local sp = find_spell(F, v)
  if not sp then return nil end
  return { t = "dur", f = function(F2)
    if sp.ignore_haste then return sp.gcd end
    local least = sp.gcd_min ~= 0 and sp.gcd_min or US
    local hasted = floor(floor(sp.gcd * (sp.unit or F2.P).cast_speed) / 1000 + 0.5) * 1000
    return max(least, hasted)
  end }
end

-- Whether casting the cooldown now keeps every use the fight has room for, lined up with the
-- base spell's buff when one is named.
function values.multipleCdUsages(F, v)
  local target = v.targetSpellId and find_spell(F, { spellId = v.targetSpellId })
  local buff = v.targetSpellId and find_aura(F, { auraId = v.targetSpellId })
  if not target or not buff then return nil end
  local base = v.baseSpellId and find_spell(F, { spellId = v.baseSpellId })
  local base_buff = v.baseSpellId and find_aura(F, { auraId = v.baseSpellId })
  if not (base and base_buff) then base, base_buff = nil, nil end
  local o = v.offset and compile(F, v.offset)
  local offset = o and as(o, "dur") or function() return 0 end
  local align = v.alignCdEnd
  return { t = "bool", f = function(F2)
    local total, remaining = F2.duration, F2.duration - F2.now
    local cd = max(0, floor((target.cd_duration or 0) * (target.cd_multiplier or 1)))
    local duration = buff.duration or 0
    local full_at_end = remaining <= duration
    local second_within = remaining >= cd + duration
    if not base then
      if align then return full_at_end or second_within end
      return true
    end
    local cast_offset = offset(F2)
    local max_uses = 1 + floor(total / cd)
    local base_ready = F2:time_to_ready(base) <= 0
    local active_and_should_cast = base_buff.active and F2.now >= cast_offset
    local will_lose_uses = base_ready and (max_uses - 1) * cd + duration + cast_offset > total
    local cast_and_can_again = (not base_ready) and second_within
    local base_duration = base_buff.duration or 0
    if align then
      if max_uses == 1 then
        local active_at_end = cast_offset + base_duration >= total
        local exceeds = base_duration >= remaining - duration
        return full_at_end or (active_and_should_cast and not (active_at_end and exceeds))
      end
      return full_at_end or active_and_should_cast or will_lose_uses or cast_and_can_again
    end
    return active_and_should_cast or cast_and_can_again or will_lose_uses or ((not base_ready) and F2:spell_ready(target))
  end }
end

-- The player's reaction time.
function values.inputDelay(F) return { t = "dur", f = function(F2) return F2.reaction end } end

-- Nothing in these fights hurts a damage dealer: health is always full.
function values.currentHealth() return { t = "float", f = function(F2) return F2.P.health or F2.P.max_health or 1e9 end } end
function values.currentHealthPercent() return K(1, "float") end

-- Which weapon set is worn. The standard characters carry no second set.
function values.activeItemSwapSet(F, v)
  local want = v.swapSet or "Main"
  return { t = "bool", f = function(F2) return (F2.swap_set or "Main") == want end }
end

function values.dotRemainingTime(F, v)
  local d = dot_of(F, v)
  if not d then return K(0, "dur") end
  return { t = "dur", f = function(F2)
    if not d.aura.active then return 0 end
    return d.aura.expires - F2.now
  end }
end

-- The length the dot has when nothing changes its ticks.
function values.dotBaseDuration(F, v)
  local d = dot_of(F, v)
  if not d then return nil end
  return { t = "dur", f = function()
    return floor(d.base_tick_count * d.base_tick_length * d.base_duration_multiplier) + d.base_duration_flat
  end }
end

-- How many ticks the running channel of this spell has done; 0 when it is not being channeled.
function values.spellChanneledTicks(F, v)
  local sp = find_spell(F, v)
  if not sp then return nil end
  return { t = "float", f = function(F2)
    local d = F2.P.channeled_dot
    return d and d.sp == sp and d.ticks_done or 0
  end }
end

function values.dotTickFrequency(F, v)
  local d = dot_of(F, v)
  if not d then return K(0, "dur") end
  return { t = "dur", f = function(F2)
    if d.aura.active then return d.tick_period end
    return F2:calc_tick_period(d)
  end }
end

function values.spellIsKnown(F, v) return K(find_spell(F, v) ~= nil, "bool") end

function values.spellIsReady(F, v)
  local sp = find_spell(F, v)
  if not sp then return nil end
  return { t = "bool", f = function(F2) return F2:time_to_ready(sp) <= QUEUE_WINDOW end }
end

function values.spellCanCast(F, v)
  local sp = find_spell(F, v)
  if not sp then return nil end
  return { t = "bool", f = function(F2) return F2:can_cast_or_queue(sp) end }
end

function values.spellTimeToReady(F, v)
  local sp = find_spell(F, v)
  if not sp then return nil end
  return { t = "dur", f = function(F2) return F2:time_to_ready(sp) end }
end

function values.spellCastTime(F, v)
  local sp = find_spell(F, v)
  if not sp then return nil end
  return { t = "dur", f = function(F2)
    local b = sp.behavior
    local t = b and b.cast_time and b.cast_time(F2, sp)
    if t then return t end
    return floor(sp.cast_time * sp.unit.cast_speed * sp.cast_time_multiplier)
  end }
end

function values.spellTravelTime(F, v)
  local sp = find_spell(F, v)
  if not sp then return nil end
  return { t = "dur", f = function(F2) return F2:travel_time(sp) end }
end

function values.spellInFlight(F, v)
  local sp = find_spell(F, v)
  if not sp then return nil end
  return { t = "bool", f = function() return sp.in_flight > 0 end }
end

function values.spellCurrentCost(F, v)
  local sp = find_spell(F, v)
  if not sp then return nil end
  return { t = "float", f = function(F2) return F2:current_cost(sp) end }
end

function values.autoTimeToNext(F, v)
  local kind = v.autoType
  return { t = "dur", f = function(F2) return F2:auto_time_to_next(kind) end }
end

function values.autoTimeSinceLast(F, v)
  local kind = v.autoType
  return { t = "dur", f = function(F2) return F2:auto_time_since_last(kind) end }
end

function values.autoSwingTime(F, v)
  local kind = v.autoType
  return { t = "dur", f = function(F2) return F2:auto_swing_time(kind) end }
end

function values.totemRemainingTime(F, v)
  local totem = v.totemType
  return { t = "dur", f = function(F2)
    local t = F2.totem_expires and F2.totem_expires[totem] or 0
    return max(0, t - F2.now)
  end }
end

function values.sequenceIsComplete(F, v)
  local name = v.sequenceName
  return { t = "bool", f = function(F2)
    local s = F2.rotation.sequences[name]
    return s ~= nil and s.next > #s.steps
  end }
end

function values.sequenceIsReady(F, v)
  local name = v.sequenceName
  return { t = "bool", f = function(F2)
    local s = F2.rotation.sequences[name]
    if not s then return false end
    local step = s.steps[s.next]
    if not step then return false end
    F2.in_sequence = true
    local ok = F2.rotation.cast_ready(F2, step.sp)
    F2.in_sequence = false
    return ok
  end }
end

compile = function(F, v)
  if not v then return nil end
  for k, x in pairs(v) do
    local fn = values[k]
    if fn then
      return fn(F, x)
    end
    F.apl_unknown = F.apl_unknown or {}
    F.apl_unknown[k] = true
    return nil
  end
  return nil
end
APL.compile_value = compile
APL.values = values
APL.as = as

---------------------------------------------------------------------------
-- actions
---------------------------------------------------------------------------
local Rotation = {}
Rotation.__index = Rotation

-- A major cooldown on a rotation line of its own waits for the global cooldown.
local function major_cooldown_waits(F, sp)
  return sp.flags.SpellFlagMCD and not sp.flags.SpellFlagReactive and F.P.gcd > F.now and not F.in_sequence
end

local function cast_ready(F, sp)
  return F:can_cast_or_queue(sp) and not major_cooldown_waits(F, sp)
end

local function steps_of(F, actions)
  local steps = {}
  for _, a in ipairs(actions or {}) do
    if a.castSpell then
      local sp = find_cast_spell(F, a.castSpell)
      if not sp then return nil end
      local cond
      if a.condition then
        local n = compile(F, a.condition)
        if not n then return nil end
        cond = as(n, "bool")
      end
      steps[#steps + 1] = { sp = sp, cond = cond }
    else
      return nil
    end
  end
  return steps
end

function APL.compile(F, rotation)
  local R = setmetatable({ items = {}, prepull = {}, sequences = {}, cast_ready = cast_ready }, Rotation)
  if not rotation then return R end
  for _, it in ipairs(rotation.priorityList or {}) do
    local a = it.action
    local item
    local cond
    -- a line switched off in the rotation is not there
    local ok = not it.hide
    if ok and a.condition then
      local n = compile(F, a.condition)
      -- a condition with no value at all counts as no condition
      if n then cond = as(n, "bool") end
    end
    if ok then
      if a.castSpell then
        local sp = find_cast_spell(F, a.castSpell)
        if sp then item = { kind = "cast", sp = sp } end
      elseif a.channelSpell then
        local sp = find_cast_spell(F, a.channelSpell)
        local n = a.channelSpell.interruptIf and compile(F, a.channelSpell.interruptIf)
        if sp then
          item = { kind = "channel", sp = sp, interrupt = n and as(n, "bool"), recast = a.channelSpell.allowRecast }
        end
      elseif a.autocastOtherCooldowns then
        item = { kind = "autocast" }
      elseif a.itemSwap then
        item = { kind = "swap" }
      elseif a.cancelAura then
        local aura = find_aura(F, a.cancelAura)
        if aura then item = { kind = "cancel", aura = aura } end
      elseif a.multidot then
        local sp = find_spell(F, a.multidot)
        local dot = dot_of(F, a.multidot)   -- the dot may be a companion spell of the cast (Flame Shock)
        if sp and dot then
          local o = a.multidot.maxOverlap and compile(F, a.multidot.maxOverlap)
          item = { kind = "multidot", sp = sp, dot = dot, overlap = o and as(o, "dur") or function() return 0 end }
        end
      elseif a.sequence then
        local steps = steps_of(F, a.sequence.actions)
        if steps and #steps > 0 then
          item = { kind = "sequence", steps = steps, next = 1, name = a.sequence.name }
          R.sequences[a.sequence.name or #R.items] = item
        end
      elseif a.strictSequence then
        local steps = steps_of(F, a.strictSequence.actions)
        if steps and #steps > 0 then item = { kind = "strict", steps = steps, next = 1 } end
      elseif a.resetSequence then
        item = { kind = "reset", name = a.resetSequence.sequenceName }
      elseif a.waitUntil then
        local n = compile(F, a.waitUntil.condition)
        if n then item = { kind = "waituntil", until_ = as(n, "bool") } end
      elseif a.wait then
        local n = compile(F, a.wait.duration)
        if n then item = { kind = "wait", duration = as(n, "dur") } end
      elseif a.move then
        local n = compile(F, a.move.rangeFromTarget)
        item = { kind = "move", range = n and as(n, "float") or function() return 0 end }
        F.rotation_has_move = true
      end
    end
    if item then
      item.cond = cond
      R.items[#R.items + 1] = item
    end
  end
  for _, it in ipairs(rotation.prepullActions or {}) do
    local a = it.action
    local at = parse_const(it.doAtValue and it.doAtValue.const and it.doAtValue.const.val or "0s").dur
    -- a time worked out from the spells (their cast time, their flight) is read as the fight is set up
    local when = F.wowsims_rules and it.doAtValue and not it.doAtValue.const and compile(F, it.doAtValue)
    when = when and as(when, "dur")
    local count = #R.prepull
    if a.castSpell then
      local sp = find_cast_spell(F, a.castSpell)
      if sp then
        local node = a.condition and compile(F, a.condition)
        local cond = node and as(node, "bool")
        R.prepull[#R.prepull + 1] = { at = at, fn = function(F2)
          if cond and not cond(F2) then return end
          if F2.wowsims_rules then return F2:cast_or_queue(sp, F2.T) end
          F2:cast(sp, F2.T)
        end }
      end
    elseif a.activateAura then
      local aura = find_aura(F, a.activateAura)
      if aura then
        R.prepull[#R.prepull + 1] = { at = at, fn = function(F2) F2:activate(aura) end }
      end
    elseif a.activateAuraWithStacks then
      local aura = find_aura(F, a.activateAuraWithStacks)
      local n = tonumber(a.activateAuraWithStacks.numStacks) or 1
      if aura then
        R.prepull[#R.prepull + 1] = { at = at, fn = function(F2) F2:activate(aura); F2:set_stacks(aura, n) end }
      end
    end
    if when and R.prepull[count + 1] then
      R.prepull[count + 1].when, R.prepull[count + 1].order = when, count
      R.prepull_moves = true
    end
  end
  table.sort(R.prepull, function(x, y) return x.at < y.at end)
  return R
end

function Rotation:reset(F)
  self.controlling, self.channel = nil, nil
  for _, it in ipairs(self.items) do
    if it.next then it.next = 1 end
  end
  if self.prepull_moves then
    for _, p in ipairs(self.prepull) do
      if p.when then p.at = min(0, floor(p.when(F))) end
    end
    table.sort(self.prepull, function(x, y)
      if x.at ~= y.at then return x.at < y.at end
      return (x.order or 0) < (y.order or 0)
    end)
  end
end

-- Whether the first line that would run, with the channel over, casts the channel's spell again.
-- Casts are read without the queue window, so a queued spell does not end the channel early.
local function first_action_recasts(self, F, channeled)
  if self.controlling then return false end
  for _, it in ipairs(self.items) do
    if it.kind ~= "autocast" and (not it.cond or it.cond(F)) then
      local kind, sp = it.kind, it.sp
      local ready = false
      if kind == "cast" then
        ready = F:can_cast(sp) and not major_cooldown_waits(F, sp)
      elseif kind == "channel" then
        ready = F:can_cast(sp)
      elseif kind == "multidot" then
        local aura = it.dot.aura
        ready = (not aura.active or aura.expires - F.now <= it.overlap(F)) and cast_ready(F, sp)
      elseif kind == "sequence" or kind == "strict" then
        local step = it.steps[it.next]
        if step and (not step.cond or step.cond(F)) then
          sp = step.sp
          ready = F:can_cast(sp)
        end
      elseif kind == "cancel" then
        ready = it.aura.active
      elseif kind == "waituntil" then
        ready = not it.until_(F)
      elseif kind == "wait" then
        ready = it.duration(F) > 0
      end
      if sp == channeled then return ready end
      if ready then return false end
    end
  end
  return false
end

-- Asked on every tick of a channel and when the global cooldown ends under it.
function Rotation:should_interrupt_channel(F, dot)
  local it = self.channel
  if not it or it.sp ~= dot.sp or dot.remaining_ticks == 0 or not it.interrupt(F) then return false end
  local P, aura = F.P, dot.aura
  P.channeled_dot, aura.active = nil, false
  local recasts = first_action_recasts(self, F, dot.sp)
  P.channeled_dot, aura.active = dot, true
  return not recasts or it.recast or false
end

-- A line that goes ahead of the spell picked at a cast's end.
local function major(it)
  if it.kind == "autocast" then return true end
  local sp = it.kind == "cast" and it.sp or it.kind == "strict" and it.steps[1].sp
    or it.kind == "sequence" and it.steps[it.next] and it.steps[it.next].sp
  return sp and sp.flags.SpellFlagMCD
end

-- Runs one ready action. Returns false when nothing is ready. majors: only lines that are major cooldowns.
function Rotation:step(F, majors)
  local c = self.controlling
  if c then
    F.look_line = nil
    if c.kind == "waituntil" then
      if c.until_(F) then self.controlling = nil else return false end
    elseif c.kind == "wait" then
      if F.now >= c.wait_end then self.controlling = nil else return false end
    else
      -- strict sequence
      local step = c.steps[c.next]
      F.in_sequence = true
      local q = F.P.queued
      if q and q.after_hardcast and q.line and not step.sp.flags.SpellFlagMCD then F:cancel_queued(F.P) end
      if (not step.cond or step.cond(F)) and cast_ready(F, step.sp) then
        local gcd_ready = F.P.gcd <= F.now
        local sp = step.sp
        if gcd_ready then
          c.next = c.next + 1
          if c.next > #c.steps then
            c.next = 1
            self.controlling = nil
            F.in_sequence = false
          end
        end
        F:cast_or_queue(sp, F.T)
        if self.controlling == nil then F.in_sequence = false end
        return true
      end
      q = F.P.queued
      if q and q.at == F.now then
        F:set_rotation_timer(F.P, q.fire_at + 1)
        return false
      elseif F.P.gcd - F.now <= QUEUE_WINDOW then
        c.next = 1
        self.controlling = nil
        F.in_sequence = false
      else
        return false
      end
    end
  end
  local items = self.items
  for i = 1, #items do
    local it = items[i]
    local kind = it.kind
    F.look_line = i
    if majors and not major(it) then
      kind = nil
    elseif kind == "cast" then
      local sp = it.sp
      if (not it.cond or it.cond(F)) and cast_ready(F, sp) then
        F:cast_or_queue(sp, F.T)
        return true
      end
    elseif majors and kind == "strict" and F.P.queued and i >= (F.P.queued.line or i) then
      -- a sequence below the line the pick came from waits for the pick
      kind = nil
    elseif not it.cond or it.cond(F) then
      if kind == "channel" and cast_ready(F, it.sp) then
        F:cast_or_queue(it.sp, F.T)
        self.channel = it.interrupt and it or nil
        return true
      end
      if kind == "autocast" then
        local cd = F:autocast_ready()
        if cd then
          F:autocast(cd)
          return true
        end
      elseif kind == "swap" then
        if F.item_swap then F:item_swap() end
      elseif kind == "cancel" then
        if it.aura.active then
          F:deactivate(it.aura)
          return true
        end
      elseif kind == "multidot" then
        local sp = it.sp
        local aura = it.dot.aura
        if (not aura.active or aura.expires - F.now <= it.overlap(F)) and cast_ready(F, sp) then
          F:cast_or_queue(sp, F.T)
          return true
        end
      elseif kind == "sequence" then
        local step = it.steps[it.next]
        if step then
          F.in_sequence = true
          local ok = (not step.cond or step.cond(F)) and cast_ready(F, step.sp)
          if ok then
            F:cast_or_queue(step.sp, F.T)
            local q = F.P.queued
            if not (q and q.at == F.now) then
              it.next = it.next + 1
            else
              it.pending = true
              q.on_fire = it
            end
            F.in_sequence = false
            return true
          end
          F.in_sequence = false
        end
      elseif kind == "strict" then
        local first = it.steps[1]
        F.in_sequence = true
        if F.P.gcd - F.now <= QUEUE_WINDOW and (not first.cond or first.cond(F)) and cast_ready(F, first.sp) then
          self.controlling = it
          it.next = 1
          return true
        end
        F.in_sequence = false
      elseif kind == "reset" then
        local s = self.sequences[it.name]
        if s and s.next ~= 1 then
          s.next = 1
          return true
        end
      elseif kind == "waituntil" then
        if not it.until_(F) then
          self.controlling = it
          return false
        end
      elseif kind == "wait" then
        local d = it.duration(F)
        if d > 0 then
          it.wait_end = F.now + d
          self.controlling = it
          F:wait_until(it.wait_end)
          return false
        end
      elseif kind == "move" then
        if F.move_to and F:move_to(it.range(F)) then return true end
      end
    end
  end
  return false
end
