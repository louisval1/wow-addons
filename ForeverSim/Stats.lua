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

-- Healers: what a stat adds to healing per second.
Stats.Healer = {
  { key = "HealingPower", label = "Healing power", step = 80, unit = "point" },
  { key = "SpellCritPercent", label = "Spell crit", step = 3, unit = "1%" },
  { key = "Intellect", label = "Intellect", step = 100, unit = "point" },
  { key = "Spirit", label = "Spirit", step = 100, unit = "point" },
  { key = "MP5", label = "Mana per 5 sec", step = 50, unit = "point" },
}
-- Tanks: the first rows move threat, the rest move the damage the boss does to you.
Stats.TankThreat = {
  { key = "AttackPower", label = "Attack power", step = 100, unit = "point" },
  { key = "PhysicalCritPercent", label = "Crit", step = 3, unit = "1%" },
  { key = "PhysicalHitPercent", label = "Hit", step = 2, unit = "1%" },
  { key = "Strength", label = "Strength", step = 100, unit = "point" },
  { key = "Agility", label = "Agility", step = 100, unit = "point" },
}
Stats.TankDefense = {
  { key = "Armor", label = "Armor", step = 600, unit = "point", defense = true },
  { key = "Defense", label = "Defense skill", step = 15, unit = "point", defense = true },
  { key = "DodgePercent", label = "Dodge", step = 3, unit = "1%", defense = true },
  { key = "ParryPercent", label = "Parry", step = 3, unit = "1%", defense = true, shield = true },
  { key = "BlockPercent", label = "Block chance", step = 5, unit = "1%", defense = true, shield = true },
  { key = "BlockValue", label = "Block value", step = 40, unit = "point", defense = true, shield = true },
}

local function try(fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, a, b, c = pcall(fn, ...)
  if ok then return a, b, c end
end

-- One damage per second on the weapon the build hits with (the ranged one for shot builds).
local WEAPON = { key = "WeaponDPS", label = "Weapon damage", step = 10, unit = "1 DPS" }
local with_weapon = {}

local tank_lists = {}
function Stats.List(build)
  local kind = build and build.kind or "caster"
  if build and build.role == "healer" then return Stats.Healer end
  if build and build.role == "tank" then
    if not tank_lists[build.id] then
      local t = {}
      if not build.no_weapon then t[1] = WEAPON end
      for _, row in ipairs(Stats.TankThreat) do t[#t + 1] = row end
      if kind == "hybrid" then t[#t + 1] = Stats.Caster[1] end
      for _, row in ipairs(Stats.TankDefense) do
        if not (row.shield and build.no_shield) then t[#t + 1] = row end
      end
      tank_lists[build.id] = t
    end
    return tank_lists[build.id]
  end
  if kind == "caster" then return Stats.Caster end
  local list = kind == "hybrid" and Stats.Hybrid or Stats.Physical
  if build.no_weapon then return list end
  if not with_weapon[list] then
    local t = { WEAPON }
    for _, row in ipairs(list) do t[#t + 1] = row end
    with_weapon[list] = t
  end
  return with_weapon[list]
end

-- Weapons ------------------------------------------------------------------------------
-- The damage and speed printed on a weapon's tooltip are what the fights need: the damage
-- before attack power, and the speed before haste. The line reads "104 - 186 Damage" on the
-- left and "Speed 2.90" on the right in every language, so only the numbers are looked for.
local scan_tip
local layout_of
local function tooltip_lines(slot, link)
  local lines = {}
  if C_TooltipInfo and (link and C_TooltipInfo.GetHyperlink or C_TooltipInfo.GetInventoryItem) then
    local ok, info
    if link then
      ok, info = pcall(C_TooltipInfo.GetHyperlink, link)
    else
      ok, info = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
    end
    if ok and type(info) == "table" and type(info.lines) == "table" then
      for _, line in ipairs(info.lines) do
        lines[#lines + 1] = { line.leftText, line.rightText }
      end
      if #lines > 0 then return lines end
    end
  end
  if not CreateFrame or not WorldFrame then return lines end
  if not scan_tip then
    local ok, tip = pcall(CreateFrame, "GameTooltip", "SpecSimScanTip", nil, "GameTooltipTemplate")
    if not ok or not tip then return lines end
    scan_tip = tip
  end
  local ok = pcall(function()
    scan_tip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scan_tip:ClearLines()
    if link then scan_tip:SetHyperlink(link) else scan_tip:SetInventoryItem("player", slot) end
  end)
  if not ok then return lines end
  for i = 1, (scan_tip:NumLines() or 0) do
    local left, right = _G["SpecSimScanTipTextLeft" .. i], _G["SpecSimScanTipTextRight" .. i]
    lines[#lines + 1] = { left and left:GetText(), right and right:GetText() }
  end
  return lines
end

local function number(text)
  return tonumber((tostring(text):gsub(",", ".")))
end

local function read_weapon(slot, other_link)
  local link = other_link or try(GetInventoryItemLink, "player", slot)
  if not link then return nil end
  local low, high, speed
  for _, line in ipairs(tooltip_lines(slot, other_link)) do
    local left, right = line[1], line[2]
    if type(left) == "string" and type(right) == "string" then
      local a, b = left:match("^(%d+[%.,]?%d*)%s*%-%s*(%d+[%.,]?%d*)")
      local sp = right:match("(%d+[%.,]%d+)")
      if a and b and sp then
        low, high, speed = number(a), number(b), number(sp)
        break
      end
    end
  end
  if not low or not high or not speed or speed <= 0 or high < low then return nil end
  local w = { min = low, max = high, speed = speed, normalized = 2.4 }
  local equip, class_id, subclass_id
  do
    local _, _, _, loc, _, class, subclass = NS.ItemInfoInstant(link)
    equip, class_id, subclass_id = loc, class, subclass
  end
  if slot == 18 then
    w.normalized = 2.8
  elseif equip == "INVTYPE_2HWEAPON" then
    w.normalized = 3.3
  elseif class_id == 2 and subclass_id == 15 then
    w.normalized = 1.7
  end
  w.two_hand = equip == "INVTYPE_2HWEAPON"
  return w
end

-- The weapon an item link would be in that slot (16, 17 or 18), for trying it before it is worn.
function Stats.ReadWeaponLink(link, slot) return read_weapon(slot, link) end

function Stats.ReadWeapons()
  return { main = read_weapon(16), off = read_weapon(17), ranged = read_weapon(18) }
end

-- Arrows and bullets: the damage per second each adds to the ranged weapon, as its tooltip says.
-- The list is the one WoWSims Forever generates from the game's items (MIT, see the licence file).
local AMMO = {
  [2512] = { 1.5, "Rough Arrow" },
  [2515] = { 3.5, "Sharp Arrow" },
  [2516] = { 1.5, "Light Shot" },
  [2519] = { 3.5, "Heavy Shot" },
  [3030] = { 7.5, "Razor Arrow" },
  [3033] = { 7.5, "Solid Shot" },
  [3464] = { 9.5, "Feathered Arrow" },
  [3465] = { 9.5, "Exploding Shot" },
  [4960] = { 2, "Flash Pellet" },
  [5568] = { 4, "Smooth Pebble" },
  [8067] = { 2, "Crafted Light Shot" },
  [8068] = { 4.5, "Crafted Heavy Shot" },
  [8069] = { 8.5, "Crafted Solid Shot" },
  [9399] = { 11.5, "Precision Arrow" },
  [10512] = { 12.5, "Hi-Impact Mithril Slugs" },
  [10513] = { 15, "Mithril Gyro-Shot" },
  [10579] = { 14.5, "Explosive Arrow" },
  [11284] = { 13, "Accurate Slugs" },
  [11285] = { 13, "Jagged Arrow" },
  [11630] = { 18, "Rockshard Pellets" },
  [12654] = { 20, "Doomshot" },
  [13377] = { 20.5, "Miniature Cannon Balls" },
  [15997] = { 17.5, "Thorium Shells" },
  [18042] = { 17.5, "Thorium Headed Arrow" },
  [19316] = { 16.5, "Ice Threaded Arrow" },
  [19317] = { 16.5, "Ice Threaded Bullet" },
  [274387] = { 24.5, "Swiftfeather Arrow" },
  [274388] = { 24.5, "Swiftstrike Shot" },
}
local STANDARD_AMMO = 17.5   -- Thorium Headed Arrows, what the standard characters shoot

-- The ammunition in the ammo slot. Returns its damage per second, its name, and whether it was
-- read; when the game gives none, the standard arrows are assumed and the window says so.
function Stats.ReadAmmo()
  local id = try(GetInventoryItemID, "player", 0)
  if type(id) == "number" and AMMO[id] then return AMMO[id][1], AMMO[id][2], true end
  if type(id) == "number" and id > 0 then
    -- ammunition the list does not know: its tooltip says "Adds 17.5 damage per second"
    for _, line in ipairs(tooltip_lines(0)) do
      local n = type(line[1]) == "string" and line[1]:match("(%d+[%.,]?%d*)")
      if n and number(n) and number(n) > 0 and number(n) < 60 and line[1]:find("%a") then
        return number(n), "your ammunition", true
      end
    end
  end
  return STANDARD_AMMO, "Thorium Headed Arrows", false
end

local function has_weapon(w) return type(w) == "table" and (w.swing_speed or 0) > 0 end

-- Which of the character's weapons can stand in for the build's. Returns the list to use and,
-- when they cannot, a reason for the window.
function Stats.WeaponPlan(data, weapons, build)
  if not weapons or not build or build.kind == "caster" or build.no_weapon then return nil end
  local m = data.melee
  if not m then return nil end
  local plan = {}
  if build.ranged then
    if not weapons.ranged then return nil, "no ranged weapon could be read" end
    plan.ranged = weapons.ranged
  end
  if has_weapon(m.main_hand) then
    if not weapons.main then
      if build.ranged then return plan end
      return nil, "no main hand weapon could be read"
    end
    local dual = m.dual_wielding and has_weapon(m.off_hand)
    if dual and not weapons.off then
      if build.ranged then return plan end
      return nil, "this build is simulated with two weapons and you hold one"
    end
    if not dual and weapons.off and not build.ranged then
      return nil, "this build is simulated with one weapon and you hold two"
    end
    plan.main = weapons.main
    if dual then plan.off = weapons.off end
  end
  return plan
end

-- Only which hands a build holds weapons in, kept so the window need not build the data again.
local layouts = {}
function layout_of(build)
  local l = layouts[build.id]
  if not l then
    local m = NS.Data[build.id]().melee or {}
    l = { melee = {
      dual_wielding = m.dual_wielding,
      main_hand = { swing_speed = m.main_hand and m.main_hand.swing_speed or 0 },
      off_hand = { swing_speed = m.off_hand and m.off_hand.swing_speed or 0 },
    } }
    layouts[build.id] = l
  end
  return l
end

-- Can these weapons stand in for the build's? Returns the plan, or nil and the reason.
function Stats.WeaponsFit(weapons, build)
  if not build or not NS.Data or not NS.Data[build.id] then return nil end
  return Stats.WeaponPlan(layout_of(build), weapons, build)
end

local function put_weapon(target, w, ammo)
  -- a shot does the weapon's damage and the ammunition's on top: its damage per second times the speed
  local more = (ammo or 0) * w.speed
  target.base_damage_min, target.base_damage_max = w.min + more, w.max + more
  target.swing_speed, target.normalized_swing_speed = w.speed, w.normalized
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
  local healing = try(GetSpellBonusHealing)
  if type(healing) == "number" then s.HealingPower = healing end
  local crit
  for index in pairs(SCHOOLS) do
    local v = try(GetSpellCritChance, index)
    if type(v) == "number" and (not crit or v < crit) then crit = v end
  end
  s.SpellCritPercent = crit
  -- Hit is what the character sheet shows: the part from hit rating plus the part from talents
  -- and "+1% hit" gear. The numbers 6, 7 and 8 are the game's own for melee, ranged and spell.
  local function hit_of(rating_id, modifier_fn)
    local rating, modifier = try(GetCombatRatingBonus, rating_id), try(modifier_fn)
    if type(rating) ~= "number" and type(modifier) ~= "number" then return nil end
    return (type(rating) == "number" and rating or 0) + (type(modifier) == "number" and modifier or 0)
  end
  s.SpellHitPercent = hit_of(CR_HIT_SPELL or 8, GetSpellHitModifier)
  local _, int = try(UnitStat, "player", 4)
  local _, spi = try(UnitStat, "player", 5)
  s.Intellect, s.Spirit = int, spi
  local _, str = try(UnitStat, "player", 1)
  local _, agi = try(UnitStat, "player", 2)
  s.Strength, s.Agility = str, agi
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
  s.PhysicalHitPercent = hit_of(CR_HIT_MELEE or 6, GetHitModifier)
  s.RangedHit = hit_of(CR_HIT_RANGED or 7, GetRangedHitModifier) or s.PhysicalHitPercent
  s.weapons = Stats.ReadWeapons()
  s.ammo, s.ammo_name, s.ammo_read = Stats.ReadAmmo()
  do
    local id = CR_CRIT_SPELL or 11
    local rating, bonus = try(GetCombatRating, id), try(GetCombatRatingBonus, id)
    if type(rating) == "number" and type(bonus) == "number" and rating > 0 and bonus > 0 then
      s.crit_rating_per_percent = rating / bonus
    end
  end
  do
    local id = CR_HIT_SPELL or 8
    local rating, bonus = try(GetCombatRating, id), try(GetCombatRatingBonus, id)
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
    add("hit", build.ranged and s.RangedHit or s.PhysicalHitPercent, "%.1f%%")
    if not build.no_weapon and NS.Data and NS.Data[build.id] then
      local plan, why = Stats.WeaponPlan(layout_of(build), s.weapons, build)
      local function weapon(label, w)
        if w then parts[#parts + 1] = string.format("%s %.0f-%.0f at %.2f", label, w.min, w.max, w.speed) end
      end
      if plan then
        weapon("ranged weapon", plan.ranged)
        if plan.ranged and s.ammo then
          parts[#parts + 1] = string.format("%s adding %.1f per second%s", s.ammo_name or "ammunition", s.ammo,
            s.ammo_read and "" or " (assumed: your ammo slot could not be read)")
        end
        weapon("main hand", plan.main)
        weapon("off hand", plan.off)
      end
      if why then parts[#parts + 1] = "standard weapons (" .. why .. ")" end
    end
  end
  if build and build.role == "healer" then
    add("Healing power", s.HealingPower)
    add("spell crit", s.SpellCritPercent, "%.1f%%")
    add("Intellect", s.Intellect)
    add("Spirit", s.Spirit)
    add("mana", s.Mana)
  elseif kind ~= "physical" then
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

-- The character built from what is worn, not from the sheet: the standard character, less what
-- its own gear and enchants give, plus what yours give. Buffs on you play no part in it. The
-- result stands in for the sheet: it has the weapons and the ammo, and `gear_delta` for Stats.Apply.
-- unread: how many worn pieces gave no stats (the game did not answer for them).
-- What the sets give in plain stats with these item ids worn (ids[id] = true), in the terms
-- of a gear change: attack power once, as the build uses it.
function Stats.SetPlain(build, ids)
  local out = {}
  for _, record in pairs(NS.SetStats and NS.SetStats[build.class] or {}) do
    local count, best = 0, nil
    for _, id in ipairs(record.items or {}) do if ids[id] then count = count + 1 end end
    if count >= 2 then
      for n in pairs(record) do
        if type(n) == "number" and n <= count and (not best or n > best) then best = n end
      end
      for k, v in pairs(best and record[best] or {}) do
        if k == "RangedAttackPower" then
          if build.ranged then out.AttackPower = (out.AttackPower or 0) + v end
        elseif k == "AttackPower" then
          if not build.ranged then out.AttackPower = (out.AttackPower or 0) + v end
        else
          out[k] = (out[k] or 0) + v
        end
      end
    end
  end
  return out
end

function Stats.Built(build)
  local std = NS.StdGear and NS.StdGear[build.id]
  if not std or not std.naked or type(GetInventoryItemLink) ~= "function" then return nil end
  local s = { built = true, schools = {}, weapons = Stats.ReadWeapons(), ammo = Stats.ReadAmmo(), unread = 0, pieces = 0 }
  local total = {}
  -- one piece or enchant.  "Ranged attack power" counts for shot builds only, and a Druid's
  -- "attack power in forms" for the builds that fight in a form; both as attack power
  local function add(t)
    local ap = t and t.AttackPower or 0
    if t and build.ranged then ap = math.max(ap, t.RangedAttackPower or 0) end
    if t and t.FeralAttackPower and build.class == "DRUID" and build.kind ~= "caster" then ap = ap + t.FeralAttackPower end
    for k, v in pairs(t or {}) do
      if type(v) == "number" and k ~= "AttackPower" and k ~= "RangedAttackPower" and k ~= "FeralAttackPower" then
        -- hit and crit for weapon swings only (some enchants): nothing for a build that shoots
        if k == "MeleeHitPercent" or k == "MeleeCritPercent" then
          k = (not build.ranged) and (k == "MeleeHitPercent" and "PhysicalHitPercent" or "PhysicalCritPercent") or nil
        end
        if k then total[k] = (total[k] or 0) + v end
      end
    end
    if ap ~= 0 then total.AttackPower = (total.AttackPower or 0) + ap end
  end
  for _, piece in ipairs(std.pieces or {}) do add(piece) end
  local std_total = total
  total = {}
  local worn_ids = {}
  for slot = 1, 18 do
    local ok, link = pcall(GetInventoryItemLink, "player", slot)
    if slot ~= 4 and ok and type(link) == "string" then
      local id, enchant = link:match("item:(%d+):(%d*)")
      id, enchant = tonumber(id), tonumber(enchant)
      if id then
        s.pieces = s.pieces + 1
        worn_ids[id] = true
        local known = NS.Armory and NS.Armory.Item and NS.Armory.Item(build.class, id)
        local got
        if known then
          got = known[5] or {}
        elseif NS.Compare and NS.Compare.Points then
          got = NS.Compare.Points(link, build, nil)
          if not next(got) and not (NS.ItemStats and NS.ItemStats(link)) then got = nil end
        end
        if got then add(got) else s.unread = s.unread + 1 end
        if enchant and NS.Enchants then add(NS.Enchants[enchant]) end
      end
    end
  end
  -- too little could be read to stand for the character: the sheet is used instead
  if s.pieces == 0 or s.unread > 2 then return nil end
  -- what the sets give in plain stats at the number of pieces worn
  local MAIN = { Strength = true, Agility = true, Intellect = true, Spirit = true, Stamina = true }
  s.set_stats = {}
  for _, record in pairs(NS.SetStats and NS.SetStats[build.class] or {}) do
    local count, best = 0, nil
    for _, id in ipairs(record.items or {}) do if worn_ids[id] then count = count + 1 end end
    for n in pairs(record) do
      if type(n) == "number" and n <= count and (not best or n > best) then best = n end
    end
    for k, v in pairs(best and record[best] or {}) do
      if MAIN[k] then total[k] = (total[k] or 0) + v else s.set_stats[k] = (s.set_stats[k] or 0) + v end
    end
  end
  s.gear_mine, s.gear_std, s.naked = total, std_total, std.naked
  return s
end

-- Your own buffs that are on you while the sheet is read (Aspect of the Hawk, for one) are in the
-- sheet's numbers, and the fight puts them on again. What each of them gives is taken off here,
-- from the build's own table of what its buffs do to the stats. Call it after the talents, which
-- can change what such a buff gives. Returns the names it found.
function Stats.OwnAuras(data, mine)
  local found = {}
  if not (mine and mine.names and data.player and data.player.stats) then return found end
  local diff = {}
  for _, e in ipairs(data.effects or {}) do
    if e.kind == "stat_auras" and e.combos and e.auras then
      local offset = 0
      local base = e.combos[1]
      for i, label in ipairs(e.auras) do
        local stacks = e.stacks and e.stacks[i] or 0
        local width = 1
        if stacks > 0 then
          width = 0
          local v = stacks
          while v > 0 do width = width + 1; v = math.floor(v / 2) end
        end
        if stacks == 0 and base and not label:find("(External)", 1, true) and mine.names[label] then
          local with = e.combos[2 ^ offset + 1]
          if with then
            for k, v in pairs(with) do
              if type(v) == "number" and type(base[k]) == "number" and v ~= base[k] then
                diff[k] = (diff[k] or 0) - (v - base[k])
              end
            end
            found[#found + 1] = label
          end
        end
        offset = offset + width
      end
    end
  end
  if next(diff) then
    local stats = data.player.stats
    for k, d in pairs(diff) do
      if type(stats[k]) == "number" then stats[k] = stats[k] + d end
    end
    Stats.Shift(data, diff)
  end
  return found
end

-- After the player's stats moved by `diff`: the stat tables of buffs move with them, and pets
-- take their share of the owner's stats when they are called.
function Stats.Shift(data, diff)
  if not next(diff) then return end
  shift_combos(data, diff)
  for _, pet in ipairs(data.pets or {}) do
    if type(pet.stats) == "table" then
      for _, t in ipairs(pet.inheritance or {}) do
        local d = diff[t.owner]
        if d and d ~= 0 and type(t.coefficient) == "number" then
          pet.stats[t.pet] = (pet.stats[t.pet] or 0) + t.coefficient * d
        end
      end
    end
  end
end

-- Tanks: the boss's swing tables were worked out for the standard character. A change of armor,
-- dodge, parry, block or defense skill is laid over every table. Tables with none of a kind
-- of avoidance (the tank cannot dodge while stunned, a Druid never parries) keep none.
local ARMOR_K = 400 + 85 * 63   -- a level 63 attacker
local function defend_rows(rows, diff)
  local skill = (diff.Defense or 0) * 0.0004
  local dodge = (diff.DodgePercent or 0) / 100 + skill
  local parry = (diff.ParryPercent or 0) / 100 + skill
  local block = (diff.BlockPercent or 0) / 100 + skill
  local function clamp(x) return x < 0 and 0 or (x > 1 and 1 or x) end
  for _, r in ipairs(rows) do
    if (r.dodge_chance or 0) > 0 then r.dodge_chance = clamp(r.dodge_chance + dodge) end
    if (r.parry_chance or 0) > 0 then r.parry_chance = clamp(r.parry_chance + parry) end
    if (r.block_chance or 0) > 0 then r.block_chance = clamp(r.block_chance + block) end
    if skill ~= 0 then
      r.miss_chance = clamp((r.miss_chance or 0) + skill)
      r.crit_chance = clamp((r.crit_chance or 0) - skill)
    end
    if diff.BlockValue and (r.block_reduction or 0) > 0 then
      local v = r.block_reduction + diff.BlockValue * (r.block_value_multiplier or 1)
      r.block_reduction = v < 0 and 0 or v
      if r.block_value then r.block_value = r.block_value + diff.BlockValue end
    end
    local m = r.armor_multiplier
    if diff.Armor and m and m > 0 and m < 1 then
      local armor = ARMOR_K * (1 - m) / m + diff.Armor
      if armor < 0 then armor = 0 end
      m = ARMOR_K / (armor + ARMOR_K)
      r.armor_multiplier = m < 0.25 and 0.25 or m
    end
  end
end
function Stats.Defend(enemy, diff)
  if not (diff.Defense or diff.DodgePercent or diff.ParryPercent or diff.BlockPercent
    or diff.BlockValue or diff.Armor) then return end
  if enemy.rolls then defend_rows(enemy.rolls, diff) end
  if enemy.reduced_avoidance_rolls then defend_rows(enemy.reduced_avoidance_rolls, diff) end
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
  local convert = build and NS.Convert and NS.Convert[build.id]
  -- Numbers inside effects that follow a stat (a talent that reads Intellect, the stat tables
  -- of buffs that multiply attack power): moved by what `points` gear points of the stat do.
  local function dependents(stat, points)
    local t = convert and convert[stat]
    if not t or points == 0 then return end
    for path, per in pairs(t) do
      if path:sub(1, 1) == "@" then
        local at, last = data.effects, nil
        for part in path:sub(2):gmatch("[^.]+") do
          if last ~= nil then at = type(at) == "table" and at[last] or nil end
          last = tonumber(part) or part
        end
        if type(at) == "table" and type(at[last]) == "number" then at[last] = at[last] + per * points end
      end
    end
  end
  -- A stat the sheet gives as a final value: how many gear points the change stands for.
  local function follow(stat, value)
    if type(value) ~= "number" or st[stat] == nil then return end
    local per = convert and convert[stat] and convert[stat][stat] or 1
    if per ~= 0 then dependents(stat, (value - st[stat]) / per) end
  end
  if sheet then
    if kind ~= "caster" then
      follow("AttackPower", sheet.AttackPower)
      if build.ranged then follow("RangedAttackPower", sheet.RangedAttackPower) end
    end
    if build and build.role == "healer" then
      follow("HealingPower", sheet.HealingPower)
      set("HealingPower", sheet.HealingPower)
    end
    if kind ~= "physical" then
      follow("SpellDamage", sheet.SpellDamage)
      follow("Intellect", sheet.Intellect)
    end
    if kind ~= "caster" then
      set("AttackPower", sheet.AttackPower)
      if build.ranged then
        set("RangedAttackPower", sheet.RangedAttackPower)
        set("PhysicalCritPercent", sheet.RangedCrit or sheet.PhysicalCritPercent)
        -- The sheet's ranged crit is the whole of it. The standard character keeps the gap between
        -- its melee and ranged crit in a number of its own (2% from its gear), which must not be
        -- taken off yours as well.
        if sheet.RangedCrit then set("RangedCritPercent", 0) end
      else
        set("PhysicalCritPercent", sheet.PhysicalCritPercent)
      end
      set("PhysicalHitPercent", build.ranged and sheet.RangedHit or sheet.PhysicalHitPercent)
      if build.ranged and sheet.RangedHit then set("RangedHitPercent", 0) end
      local plan = Stats.WeaponPlan(data, sheet.weapons, build)
      if plan then
        local m = data.melee
        local old_speed = m.main_hand and m.main_hand.swing_speed
        if plan.ranged then put_weapon(m.ranged, plan.ranged, sheet.ammo or STANDARD_AMMO) end
        if plan.main then put_weapon(m.main_hand, plan.main) end
        if plan.off then put_weapon(m.off_hand, plan.off) end
        -- effects that were worked out from the main hand's speed follow the new one
        if plan.main and old_speed then
          for _, e in ipairs(data.effects or {}) do
            if e.unit ~= "target" and e.swing_speed == old_speed then e.swing_speed = plan.main.speed end
          end
        end
      end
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
  local function apply_delta(delta)
    local function gear_points(key, amount)
      local turns_into = convert and convert[key]
      if turns_into then
        -- a point on gear: what it becomes on this build, talents and raid buffs counted
        dependents(key, amount)
        for path, per in pairs(turns_into) do
          if path:sub(1, 1) == "@" then
            -- done above
          elseif path == "mana.max" then
            if mana and (mana.max or 0) > 0 then mana.max = mana.max + per * amount end
          elseif path == "mana.spirit_regen_per_second" then
            add_spirit_regen(per * amount)
          elseif not path:find("^mana%.") then
            set(path, (st[path] or 0) + per * amount)
          end
        end
        return true
      end
    end
    for key, amount in pairs(delta) do
      if key == "AttackPower" then
        -- attack power on gear counts for weapons and shots alike
        if not gear_points("AttackPower", amount) then set("AttackPower", (st.AttackPower or 0) + amount) end
        if not gear_points("RangedAttackPower", amount) then
          set("RangedAttackPower", (st.RangedAttackPower or 0) + amount)
        end
      elseif key == "Defense" then
        diff.Defense = (diff.Defense or 0) + amount
      elseif gear_points(key, amount) then
        -- done
      elseif key == "WeaponDPS" then
        local m = data.melee
        local w = m and (build and build.ranged and m.ranged or m.main_hand)
        if has_weapon(w) then
          w.base_damage_min = w.base_damage_min + amount * w.swing_speed
          w.base_damage_max = w.base_damage_max + amount * w.swing_speed
        end
      else
        set(key, (st[key] or 0) + amount)
      end
    end
  end
  if sheet and sheet.built and sheet.naked then
    -- the standard gear comes off (its plain stats first, so that what follows a stat follows;
    -- then the stats are exactly the reference's own without gear), and yours goes on
    local off = {}
    for k, v in pairs(sheet.gear_std or {}) do off[k] = -v end
    apply_delta(off)
    for k, v in pairs(sheet.naked.stats or {}) do set(k, v) end
    if mana and (mana.max or 0) > 0 and sheet.naked.mana then
      mana.max = sheet.naked.mana
      if sheet.naked.spirit_regen then
        diff.SpiritManaRegenPerSecond = (diff.SpiritManaRegenPerSecond or 0) + sheet.naked.spirit_regen - (mana.spirit_regen_per_second or 0)
        mana.spirit_regen_per_second = sheet.naked.spirit_regen
      end
    end
    apply_delta(sheet.gear_mine or {})
    for k, v in pairs(sheet.set_stats or {}) do set(k, (st[k] or 0) + v) end
  end
  if delta then apply_delta(delta) end
  if data.enemy then Stats.Defend(data.enemy, diff) end
  Stats.Shift(data, diff)
  return data
end
