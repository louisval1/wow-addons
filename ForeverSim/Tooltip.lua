-- SpecSim: a line on item tooltips with the DPS an item would gain or cost, from the stat
-- values of the last run.
local _, NS = ...

-- item stat names the game reports -> the stat the simulation measured
local MAP = {
  ITEM_MOD_SPELL_POWER_SHORT = "SpellDamage", ITEM_MOD_SPELL_POWER = "SpellDamage",
  ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "SpellDamage", ITEM_MOD_SPELL_DAMAGE_DONE = "SpellDamage",
  ITEM_MOD_INTELLECT_SHORT = "Intellect", ITEM_MOD_SPIRIT_SHORT = "Spirit",
  ITEM_MOD_CRIT_SPELL_RATING_SHORT = "crit_rating", ITEM_MOD_CRIT_RATING_SHORT = "crit_rating",
  ITEM_MOD_HIT_SPELL_RATING_SHORT = "hit_rating", ITEM_MOD_HIT_RATING_SHORT = "hit_rating",
  ITEM_MOD_POWER_REGEN0_SHORT = "MP5", ITEM_MOD_MANA_REGENERATION_SHORT = "MP5",
  ITEM_MOD_MANA_REGENERATION = "MP5",
  ITEM_MOD_ATTACK_POWER_SHORT = "AttackPower", ITEM_MOD_ATTACK_POWER = "AttackPower",
  ITEM_MOD_MELEE_ATTACK_POWER_SHORT = "AttackPower", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "AttackPower",
  ITEM_MOD_STRENGTH_SHORT = "Strength", ITEM_MOD_AGILITY_SHORT = "Agility",
  ITEM_MOD_FERAL_ATTACK_POWER_SHORT = "FeralAttackPower",
  ITEM_MOD_CRIT_MELEE_RATING_SHORT = "crit_rating", ITEM_MOD_CRIT_RANGED_RATING_SHORT = "crit_rating",
  ITEM_MOD_HIT_MELEE_RATING_SHORT = "hit_rating", ITEM_MOD_HIT_RANGED_RATING_SHORT = "hit_rating",
  ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "WeaponDPS",
  -- healers
  ITEM_MOD_SPELL_HEALING_DONE_SHORT = "HealingPower", ITEM_MOD_SPELL_HEALING_DONE = "HealingPower",
  -- tanks
  RESISTANCE0_NAME = "Armor", ITEM_MOD_EXTRA_ARMOR_SHORT = "Armor",
  ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "Defense",
  ITEM_MOD_DODGE_RATING_SHORT = "dodge_rating", ITEM_MOD_PARRY_RATING_SHORT = "parry_rating",
  ITEM_MOD_BLOCK_RATING_SHORT = "block_rating", ITEM_MOD_BLOCK_VALUE_SHORT = "BlockValue",
}
-- rating on an item -> the percent the simulation changes, at the reference engine's rates
local RATINGS = {
  dodge_rating = { "DodgePercent", 12 }, parry_rating = { "ParryPercent", 15 }, block_rating = { "BlockPercent", 5 },
}
NS.ItemRatings = RATINGS

local SLOTS = {
  INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 },
  INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 },
  INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 },
  INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 },
  INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 },
  INVTYPE_SHIELD = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
  INVTYPE_RELIC = { 18 },
}

local function item_stats(link)
  local raw
  if C_Item and C_Item.GetItemStats then
    local ok, t = pcall(C_Item.GetItemStats, link)
    if ok then raw = t end
  end
  if not raw and GetItemStats then
    local ok, t = pcall(GetItemStats, link)
    if ok then raw = t end
  end
  return raw
end

NS.ItemStats, NS.ItemStatMap = item_stats, MAP
function NS.SlotsOf(link)
  local _, _, _, _, _, _, _, _, equip = NS.ItemInfo(link)
  if not equip or equip == "" then
    local _, _, _, loc = NS.ItemInfoInstant(link)
    if loc then equip = loc end
  end
  return equip and SLOTS[equip] or nil, equip
end

-- DPS value of an item under the measured stat values.
local function item_value(link, weights, sheet, weapon_slot)
  local raw = item_stats(link)
  if not raw then return nil end
  -- a weapon's own damage counts only for the weapon the build hits with
  local is_main_weapon = false
  if weapon_slot then
    local _, _, _, _, _, _, _, _, equip = NS.ItemInfo(link)
    local slots = equip and SLOTS[equip]
    is_main_weapon = slots ~= nil and slots[1] == weapon_slot
  end
  local crit_per, hit_per = NS.Stats.RatingPerPercent(sheet)
  local total, counted = 0, false
  for name, amount in pairs(raw) do
    local key = MAP[name]
    if key and type(amount) == "number" then
      if key == "crit_rating" then
        local w = weights.PhysicalCritPercent or weights.SpellCritPercent
        if w then total = total + w * amount / crit_per; counted = true end
      elseif key == "hit_rating" then
        local w = weights.PhysicalHitPercent or weights.SpellHitPercent
        if w then total = total + w * amount / hit_per; counted = true end
      elseif key == "WeaponDPS" then
        if is_main_weapon and weights.WeaponDPS then total = total + weights.WeaponDPS * amount; counted = true end
      elseif RATINGS[key] then
        local w = weights[RATINGS[key][1]]
        if w then total = total + w * amount / RATINGS[key][2]; counted = true end
      elseif key == "SpellDamage" and not weights.SpellDamage and weights.HealingPower and name:find("SPELL_POWER") then
        -- plain spell power heals as well
        total = total + weights.HealingPower * amount
        counted = true
      elseif weights[key] then
        total = total + weights[key] * amount
        counted = true
      end
    end
  end
  return total, counted
end
NS.ItemValue = item_value

local function on_item_raw(tip)
  local db = NS.db
  if not db or not db.tooltip then return end
  local result = db.results and db.results[db.build]
  if not result or not result.weights or #result.weights == 0 then return end
  local build = NS.FindBuild(db.build)
  if not build or build.class ~= NS.player_class then return end
  local link
  if type(tip.GetItem) == "function" then
    local ok, _, l = pcall(tip.GetItem, tip)
    if ok then link = l end
  end
  if not link and TooltipUtil and TooltipUtil.GetDisplayedItem then
    local ok, _, l = pcall(TooltipUtil.GetDisplayedItem, tip)
    if ok then link = l end
  end
  if not link then return end
  local _, _, _, _, _, _, _, _, equip = NS.ItemInfo(link)
  local slots = equip and SLOTS[equip]
  if not slots then return end
  local weights = {}
  for _, w in ipairs(result.weights) do weights[w.key] = w.value end
  local weapon_slot = build.kind ~= "caster" and not build.no_weapon and (build.ranged and 18 or 16) or nil
  local value, counted = item_value(link, weights, result.sheet, weapon_slot)
  if not value then return end
  -- procs, on-use effects and the like, where the last run or /fsim try measured them
  local function effect_of(item_link)
    local id = tonumber((item_link or ""):match("item:(%d+)"))
    if not id then return 0, true end
    local e = result.effects and result.effects[id]
    if e then return e.value, true end
    return 0, not (NS.Worn and NS.Worn.Has(build.id, id))
  end
  -- an item that was simulated in place of what is worn: that result stands, while the same
  -- item is still worn in that slot
  local link_id = tonumber(link:match("item:(%d+)"))
  local c = result.compared and link_id and result.compared[link_id]
  if c then
    local current = GetInventoryItemLink("player", c.slot)
    local current_id = current and tonumber(current:match("item:(%d+)")) or 0
    if current_id == (c.against or 0) then
      local r, g, b = 0.62, 0.62, 0.62
      if c.value > c.err * 2 then r, g, b = 0.5, 0.83, 0.36 elseif c.value < -c.err * 2 then r, g, b = 1, 0.42, 0.35 end
      tip:AddLine(string.format("Forever-Sim: %+.1f %s simulated in place of what you wear (%s)", c.value, NS.Unit(build), build.name), r, g, b)
      tip:Show()
      return
    end
  end
  local effect, known = effect_of(link)
  if effect ~= 0 then value, counted = value + effect, true end
  -- against what is worn now; with two slots, against the weaker of the two
  local worn
  for _, slot in ipairs(slots) do
    local current = GetInventoryItemLink("player", slot)
    if current == link then return end
    local v = current and item_value(current, weights, result.sheet, weapon_slot) or 0
    if current and v then v = v + effect_of(current) end
    if v and (not worn or v < worn) then worn = v end
  end
  local change = value - (worn or 0)
  if not counted and change == 0 and known then return end
  local r, g, b = 0.62, 0.62, 0.62
  if change > 0.05 then r, g, b = 0.5, 0.83, 0.36 elseif change < -0.05 then r, g, b = 1, 0.42, 0.35 end
  tip:AddLine(string.format("Forever-Sim: about %+.1f %s against what you wear (%s)", change, NS.Unit(build), build.name), r, g, b)
  if build.role == "tank" then
    -- the same sum with what each stat does to the damage the boss deals
    local taken = {}
    for _, w in ipairs(result.weights) do taken[w.key] = w.dtps end
    local mine = item_value(link, taken, result.sheet, weapon_slot) or 0
    local theirs
    for _, slot in ipairs(slots) do
      local current = GetInventoryItemLink("player", slot)
      local v = current and item_value(current, taken, result.sheet, weapon_slot) or 0
      if not theirs or v > theirs then theirs = v end
    end
    local d = mine - (theirs or 0)
    local r2, g2, b2 = 0.62, 0.62, 0.62
    if d < -0.05 then r2, g2, b2 = 0.5, 0.83, 0.36 elseif d > 0.05 then r2, g2, b2 = 1, 0.42, 0.35 end
    tip:AddLine(string.format("Forever-Sim: about %+.1f damage taken per second", d), r2, g2, b2)
  end
  if not known then
    tip:AddLine("Forever-Sim: its special effect is not in that number. Shift + right-click the item to simulate it.", 0.62, 0.62, 0.62)
  end
  tip:Show()
end

-- The game calls this on every item tooltip, so a fault here would repeat on every hover:
-- the first one is reported once in chat and the tooltip line is then left out until a reload.
local broken = false
local function on_item(tip)
  if broken then return end
  local ok, err = pcall(on_item_raw, tip)
  if not ok then
    broken = true
    local chat = DEFAULT_CHAT_FRAME
    if chat and chat.AddMessage then
      chat:AddMessage("|cfff2d27aForever-Sim|r: the tooltip line met an error and is off until you reload. Please report this line: " .. tostring(err))
    end
  end
end

local function hook(tip)
  if tip and tip.HookScript and tip:HasScript("OnTooltipSetItem") then
    tip:HookScript("OnTooltipSetItem", on_item)
    return true
  end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
  local hooked = hook(GameTooltip)
  hook(ItemRefTooltip)
  hook(ShoppingTooltip1)
  hook(ShoppingTooltip2)
  if not hooked and TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip)
      if tip == GameTooltip or tip == ItemRefTooltip then on_item(tip) end
    end)
  end
end)
