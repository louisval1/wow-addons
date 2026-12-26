-- SpecSim: reads the character sheet and lays those numbers over a build's standard character.
local _, NS = ...
NS = NS or _G.SpecSimNS

local Stats = {}
NS.Stats = Stats

-- Rating for 1% when the game cannot tell us.
local CRIT_RATING, HIT_RATING = 14, 10

local SCHOOLS = { -- game school index -> data key
  [2] = "HolyDamage", [3] = "FireDamage", [4] = "NatureDamage", [5] = "FrostDamage",
  [6] = "ShadowDamage", [7] = "ArcaneDamage",
}

-- The stats whose value is measured. "step" is how much is added for the test; "unit" is what
-- the value is quoted per. Strength, Agility, Intellect and Spirit are points on gear: what a
-- point turns into for each build comes from Convert.lua.
Stats.Caster = {
  { key = "SpellDamage", label = "Spell power", step = 40, unit = "point" },
  { key = "SpellCritPercent", label = "Spell crit", step = 3, unit = "1%" },
  { key = "SpellHitPercent", label = "Spell hit", step = 2, unit = "1%" },
  { key = "Intellect", label = "Intellect", step = 100, unit = "point" },
  { key = "Spirit", label = "Spirit", step = 100, unit = "point" },
  { key = "MP5", label = "Mana per 5 sec", step = 50, unit = "point" },
}
Stats.Physical = {
  { key = "AttackPower", label = "Attack power", step = 100, unit = "point" },
  { key = "PhysicalCritPercent", label = "Crit", step = 3, unit = "1%" },
  { key = "PhysicalHitPercent", label = "Hit", step = 2, unit = "1%" },
  { key = "Strength", label = "Strength", step = 100, unit = "point" },
  { key = "Agility", label = "Agility", step = 100, unit = "point" },
}
-- Paladins and Enhancement Shamans hit with weapons and spells alike.
Stats.Hybrid = {
  { key = "AttackPower", label = "Attack power", step = 100, unit = "point" },
  { key = "PhysicalCritPercent", label = "Crit", step = 3, unit = "1%" },
  { key = "PhysicalHitPercent", label = "Hit", step = 2, unit = "1%" },
  { key = "Strength", label = "Strength", step = 100, unit = "point" },
  { key = "Agility", label = "Agility", step = 100, unit = "point" },
  { key = "SpellDamage", label = "Spell power", step = 40, unit = "point" },
  { key = "Intellect", label = "Intellect", step = 100, unit = "point" },
}

function Stats.List(build)
  if build and build.kind == "physical" then return Stats.Physical end
  if build and build.kind == "hybrid" then return Stats.Hybrid end
  return Stats.Caster
end

local function try(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c = pcall(fn, ...)
  if ok then return a, b, c end
end

-- What the character sheet says right now. Any number the game will not give stays nil, and
-- the build's standard value is then kept for it.
function Stats.Read()
  local s = { schools = {} }
  local low
  for index in pairs(SCHOOLS) do
    local v = try(GetSpellBonusDamage, index)
    if type(v) == "number" then
      s.schools[index] = v
      if not low or v < low then low = v end
    end
  end
  s.SpellDamage = low
  local crit
  for index in pairs(SCHOOLS) do
    local v = try(GetSpellCritChance, index)
    if type(v) == "number" and (not crit or v < crit) then crit = v end
  end
  s.SpellCritPercent = crit
  local hit
  if CR_HIT_SPELL then hit = try(GetCombatRatingBonus, CR_HIT_SPELL) end
  local modifier = try(GetSpellHitModifier)
  if type(modifier) == "number" and (type(hit) ~= "number" or hit == 0) then hit = modifier end
  if type(hit) == "number" then s.SpellHitPercent = hit end
  local _, int = try(UnitStat, "player", 4)
  local _, spi = try(UnitStat, "player", 5)
  s.Intellect, s.Spirit = int, spi
  local mana = try(UnitPowerMax, "player", 0)
  if type(mana) == "number" and mana > 0 then s.Mana = mana end
  local regen, casting = try(GetManaRegen)
  if type(regen) == "number" and type(casting) == "number" then s.regen, s.regen_casting = regen, casting end
  -- weapons and shots
  local base, plus, minus = try(UnitAttackPower, "player")
  if type(base) == "number" then s.AttackPower = base + (plus or 0) + (minus or 0) end
  base, plus, minus = try(UnitRangedAttackPower, "player")
  if type(base) == "number" then s.RangedAttackPower = base + (plus or 0) + (minus or 0) end
  local melee_crit, ranged_crit = try(GetCritChance), try(GetRangedCritChance)
  if type(melee_crit) == "number" then s.PhysicalCritPercent = melee_crit end
  if type(ranged_crit) == "number" then s.RangedCrit = ranged_crit end
  local melee_hit
  if CR_HIT_MELEE then melee_hit = try(GetCombatRatingBonus, CR_HIT_MELEE) end
  local hit_modifier = try(GetHitModifier)
  if type(hit_modifier) == "number" and (type(melee_hit) ~= "number" or melee_hit == 0) then melee_hit = hit_modifier end
  if type(melee_hit) == "number" then s.PhysicalHitPercent = melee_hit end
  if CR_CRIT_SPELL then
    local rating, bonus = try(GetCombatRating, CR_CRIT_SPELL), try(GetCombatRatingBonus, CR_CRIT_SPELL)
    if type(rating) == "number" and type(bonus) == "number" and rating > 0 and bonus > 0 then
      s.crit_rating_per_percent = rating / bonus
    end
  end
  if CR_HIT_SPELL then
    local rating, bonus = try(GetCombatRating, CR_HIT_SPELL), try(GetCombatRatingBonus, CR_HIT_SPELL)
    if type(rating) == "number" and type(bonus) == "number" and rating > 0 and bonus > 0 then
      s.hit_rating_per_percent = rating / bonus
    end
  end
  return s
end

function Stats.RatingPerPercent(sheet)
  return (sheet and sheet.crit_rating_per_percent) or CRIT_RATING, (sheet and sheet.hit_rating_per_percent) or HIT_RATING
end

-- One line for the window, so the numbers can be compared with the character sheet.
function Stats.Describe(s, build)
  local parts = {}
  local function add(label, v, fmt)
    if type(v) == "number" then parts[#parts + 1] = label .. " " .. string.format(fmt or "%.0f", v) end
  end
  local kind = build and build.kind or "caster"
  if kind ~= "caster" then
    if build.ranged then
      add("Ranged attack power", s.RangedAttackPower)
      add("crit", s.RangedCrit or s.PhysicalCritPercent, "%.1f%%")
    else
      add("Attack power", s.AttackPower)
      add("crit", s.PhysicalCritPercent, "%.1f%%")
    end
    add("hit", s.PhysicalHitPercent, "%.1f%%")
  end
  if kind ~= "physical" then
    add(kind == "hybrid" and "spell power" or "Spell power", s.SpellDamage)
    add("spell crit", s.SpellCritPercent, "%.1f%%")
    add("spell hit", s.SpellHitPercent, "%.1f%%")
    add("Intellect", s.Intellect)
    if kind == "caster" then add("Spirit", s.Spirit) end
    add("mana", s.Mana)
  end
  return table.concat(parts, ", ")
end

local function shift_combos(data, diff)
  for _, e in ipairs(data.effects or {}) do
    if e.kind == "stat_auras" then
      for _, combo in ipairs(e.combos or {}) do
        for k, d in pairs(diff) do
          if combo[k] ~= nil then combo[k] = combo[k] + d end
        end
      end
    end
  end
end

-- Lay the sheet (may be nil) and then a test change (may be nil) over a build's data.
function Stats.Apply(data, sheet, delta, build)
  local P = data.player
  local st, mana = P.stats, P.mana
  local kind = build and build.kind or "caster"
  local diff = {}
  local function set(key, value)
    if type(value) ~= "number" or st[key] == nil then return end
    diff[key] = (diff[key] or 0) + (value - st[key])
    st[key] = value
  end
  local function add_spirit_regen(gain)
    if not mana or (mana.max or 0) <= 0 then return end
    mana.spirit_regen_per_second = (mana.spirit_regen_per_second or 0) + gain
    diff.SpiritManaRegenPerSecond = (diff.SpiritManaRegenPerSecond or 0) + gain
  end
  if sheet then
    if kind ~= "caster" then
      set("AttackPower", sheet.AttackPower)
      if build.ranged then
        set("RangedAttackPower", sheet.RangedAttackPower)
        set("PhysicalCritPercent", sheet.RangedCrit or sheet.PhysicalCritPercent)
      else
        set("PhysicalCritPercent", sheet.PhysicalCritPercent)
      end
      set("PhysicalHitPercent", sheet.PhysicalHitPercent)
    end
    if kind ~= "physical" then
      set("SpellDamage", sheet.SpellDamage)
      if sheet.SpellDamage then
        for index, key in pairs(SCHOOLS) do
          local v = sheet.schools[index]
          if v then set(key, v - sheet.SpellDamage) end
        end
      end
      set("SpellCritPercent", sheet.SpellCritPercent)
      set("SpellHitPercent", sheet.SpellHitPercent)
      set("Intellect", sheet.Intellect)
      if mana and (mana.max or 0) > 0 then
        if sheet.Mana then mana.max = sheet.Mana end
        if sheet.regen and sheet.regen_casting then
          local rate = (P.pseudo_stats and P.pseudo_stats.spirit_regen_rate_casting) or 0
          if rate < 0.999 then
            local spirit_regen = (sheet.regen - sheet.regen_casting) / (1 - rate)
            if spirit_regen < 0 then spirit_regen = 0 end
            local mp5 = (sheet.regen - spirit_regen) * 5
            if mp5 < 0 then mp5 = 0 end
            diff.SpiritManaRegenPerSecond = spirit_regen - (mana.spirit_regen_per_second or 0)
            mana.spirit_regen_per_second = spirit_regen
            set("MP5", mp5)
          end
        end
      end
      set("Spirit", sheet.Spirit)
    end
  end
  if delta then
    local convert = build and NS.Convert and NS.Convert[build.id]
    for key, amount in pairs(delta) do
      local turns_into = convert and convert[key]
      if turns_into then
        -- a point on gear: what it becomes on this build, talents and raid buffs counted
        for path, per in pairs(turns_into) do
          if path == "mana.max" then
            if mana and (mana.max or 0) > 0 then mana.max = mana.max + per * amount end
          elseif path == "mana.spirit_regen_per_second" then
            add_spirit_regen(per * amount)
          elseif not path:find("^mana%.") then
            set(path, (st[path] or 0) + per * amount)
          end
        end
      elseif key == "AttackPower" then
        -- attack power on gear counts for weapons and shots alike
        set("AttackPower", (st.AttackPower or 0) + amount)
        set("RangedAttackPower", (st.RangedAttackPower or 0) + amount)
      else
        set(key, (st[key] or 0) + amount)
      end
    end
  end
  shift_combos(data, diff)
  return data
end
