-- SpecSim: reads the character sheet and lays those numbers over a build's standard character.
local _, NS = ...
NS = NS or _G.SpecSimNS

local Stats = {}
NS.Stats = Stats

-- Intellect needed for 1% spell crit at level 60, and mana per point of Intellect.
local INT_PER_CRIT = { MAGE = 59.5, PRIEST = 59.2, WARLOCK = 60.6, DRUID = 60, SHAMAN = 59.5, PALADIN = 54 }
local MANA_PER_INT = 15
-- Rating for 1% when the game cannot tell us.
local CRIT_RATING, HIT_RATING = 14, 10

local SCHOOLS = { -- game school index -> data key
  [2] = "HolyDamage", [3] = "FireDamage", [4] = "NatureDamage", [5] = "FrostDamage",
  [6] = "ShadowDamage", [7] = "ArcaneDamage",
}

-- The stats whose value is measured for casters. "step" is how much is added for the test.
Stats.Caster = {
  { key = "SpellDamage", label = "Spell power", step = 40, unit = "point" },
  { key = "SpellCritPercent", label = "Spell crit", step = 3, unit = "1%" },
  { key = "SpellHitPercent", label = "Spell hit", step = 2, unit = "1%" },
  { key = "Intellect", label = "Intellect", step = 100, unit = "point" },
  { key = "Spirit", label = "Spirit", step = 100, unit = "point" },
  { key = "MP5", label = "Mana per 5 sec", step = 50, unit = "point" },
}

function Stats.List(build)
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
  local base, casting = try(GetManaRegen)
  if type(base) == "number" and type(casting) == "number" then s.regen, s.regen_casting = base, casting end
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
function Stats.Describe(s)
  local parts = {}
  local function add(label, v, fmt)
    if type(v) == "number" then parts[#parts + 1] = label .. " " .. string.format(fmt or "%.0f", v) end
  end
  add("Spell power", s.SpellDamage)
  add("crit", s.SpellCritPercent, "%.1f%%")
  add("hit", s.SpellHitPercent, "%.1f%%")
  add("Intellect", s.Intellect)
  add("Spirit", s.Spirit)
  add("mana", s.Mana)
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
function Stats.Apply(data, sheet, delta, class)
  local P = data.player
  local st, mana = P.stats, P.mana
  local diff = {}
  local function set(key, value)
    if type(value) ~= "number" or st[key] == nil then return end
    diff[key] = (diff[key] or 0) + (value - st[key])
    st[key] = value
  end
  local spirit_rate = mana and st.Spirit and st.Spirit > 0 and (mana.spirit_regen_per_second or 0) / st.Spirit or 0
  if sheet then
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
          diff.SpiritManaRegenPerSecond = spirit_regen - mana.spirit_regen_per_second
          mana.spirit_regen_per_second = spirit_regen
          set("MP5", mp5)
          if sheet.Spirit and sheet.Spirit > 0 then spirit_rate = spirit_regen / sheet.Spirit end
        end
      end
    end
    set("Spirit", sheet.Spirit)
  end
  if delta then
    for key, amount in pairs(delta) do
      if key == "Intellect" then
        set("Intellect", st.Intellect + amount)
        set("SpellCritPercent", st.SpellCritPercent + amount / (INT_PER_CRIT[class] or 60))
        if mana and (mana.max or 0) > 0 then mana.max = mana.max + amount * MANA_PER_INT end
      elseif key == "Spirit" then
        set("Spirit", st.Spirit + amount)
        if mana and (mana.max or 0) > 0 then
          local gain = amount * spirit_rate
          mana.spirit_regen_per_second = mana.spirit_regen_per_second + gain
          diff.SpiritManaRegenPerSecond = (diff.SpiritManaRegenPerSecond or 0) + gain
        end
      else
        set(key, (st[key] or 0) + amount)
      end
    end
  end
  shift_combos(data, diff)
  return data
end
