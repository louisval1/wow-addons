-- Offline check of the whole addon: loads the files in .toc order against a small stand-in
-- for the game's interface, opens the window, runs a job frame by frame and prints the result.
-- Usage: lua5.1 tests/addon.lua [class] [build] [fights] [ms per frame]
local root = arg[0]:match("^(.*)/tests/[^/]*$") or "."
local class = arg[1] or "MAGE"
local want_build = arg[2]
local fights = tonumber(arg[3]) or 100
local budget = tonumber(arg[4]) or 4

local M = dofile(root .. "/tests/frames.lua")
local frames = M.frames
function debugprofilestop() return os.clock() * 1000 end
function UnitClass() return class, class end
-- AURAS="Aspect of the Hawk;Trueshot Aura": the buffs on the player when the sheet is read
if os.getenv("AURAS") then
  local on = {}
  for name in os.getenv("AURAS"):gmatch("[^;]+") do on[#on + 1] = { name = name } end
  C_UnitAuras = { GetBuffDataByIndex = function(_, i) return on[i] end }
end
-- ITEMSTATS="1981:AGILITY=24,HIT_RATING=10": what the game answers for an item's stats
if os.getenv("ITEMSTATS") then
  local known = {}
  for id, list in os.getenv("ITEMSTATS"):gmatch("(%d+):(%S+)") do
    local t = {}
    for k, v in list:gmatch("([%u_]+)=([%d%.]+)") do t["ITEM_MOD_" .. k .. "_SHORT"] = tonumber(v) end
    known[id] = t
  end
  C_Item = C_Item or {}
  C_Item.GetItemStats = function(link) return known[tostring(link):match("item:(%d+)") or ""] end
end
-- NOPET=1: no pet is out
function UnitExists(unit) return not (unit == "pet" and os.getenv("NOPET")) end
function UnitAffectingCombat() return false end
function GetSpellInfo(id) return "Spell#" .. id, nil, 1 end
function GetItemInfo(id) return "Item#" .. tostring(id) end
-- a character sheet: leave these out (nil) to check that the standard values are kept
local sheet = os.getenv("SHEET")
if sheet == "1" then
  function GetSpellBonusDamage() return 400 end
  function GetSpellBonusHealing() return 700 end
  function GetSpellCritChance() return 12 end
  function GetSpellHitModifier() return 3 end
  -- MYSTATS="strength agility stamina intellect spirit", as the character sheet shows them
  local my_stats = {}
  for n in (os.getenv("MYSTATS") or ""):gmatch("%S+") do my_stats[#my_stats + 1] = tonumber(n) end
  function UnitStat(_, i) return 0, my_stats[i] or (i == 4 and 300 or 250) end
  function UnitPowerMax() return 6000 end
  function GetManaRegen() return 50, 30 end
  function UnitAttackPower() return 1500, 100, 0 end
  function UnitRangedAttackPower() return 1700, 100, 0 end
  function GetCritChance() return 30 end
  function GetRangedCritChance() return 27 end
  function GetHitModifier() return 3 end          -- the part from talents
  function GetRangedHitModifier() return 3 end
  function GetCombatRatingBonus(id)               -- the part from hit rating: melee 6, ranged 7, spell 8
    if id == 6 then return 5 elseif id == 7 then return 5.7 elseif id == 8 then return 2 end
    return 0
  end
  -- MYSHEET="1274 19.0 8.7 76 141 2.70": ranged attack power, crit, hit and the bow of a real character
  if os.getenv("MYSHEET") then
    local v = {}
    for n in os.getenv("MYSHEET"):gmatch("[%d%.]+") do v[#v + 1] = tonumber(n) end
    function UnitRangedAttackPower() return v[1], 0, 0 end
    function GetRangedCritChance() return v[2] end
    function GetRangedHitModifier() return 0 end
    local hit = v[3]
    function GetCombatRatingBonus(id) return id == 7 and hit or 0 end
    MYBOW = string.format("%d - %d Damage|Speed %.2f", v[4], v[5], v[6])
  end
  -- AMMO=18042: the item in the ammo slot (left out: the game gives none)
  if os.getenv("AMMO") then
    function GetInventoryItemID(_, slot) if slot == 0 then return tonumber(os.getenv("AMMO")) end end
  end
  -- weapons, as the tooltip prints them
  local held = {
    [16] = { "Test Blade", "150 - 250 Damage", "Speed 3,40", "INVTYPE_2HWEAPON", 1 },
    [17] = os.getenv("OFFHAND") and { "Test Dirk", "50 - 90 Damage", "Speed 1.70", "INVTYPE_WEAPON", 15 } or nil,
    [18] = { "Test Bow", "140 - 200 Damage", "Speed 2.90", "INVTYPE_RANGED", 2 },
  }
  if MYBOW then held[18][2], held[18][3] = MYBOW:match("^(.-)|(.*)$") end
  if os.getenv("OFFHAND") then held[16][4] = "INVTYPE_WEAPON" end
  -- WORN="16=11684:1900 17=18484:1900 13=11815": real item ids (and enchants) in slots
  local worn_ids = {}
  for slot, id, en in (os.getenv("WORN") or ""):gmatch("(%d+)=(%d+):?(%d*)") do
    worn_ids[tonumber(slot)] = "|cffa335ee|Hitem:" .. id .. ":" .. en .. ":0:0|h[Item " .. id .. "]|h|r"
  end
  local slot_of = {}
  function GetInventoryItemLink(_, slot)
    local link = worn_ids[slot] or (held[slot] and ("link" .. slot)) or nil
    if link then slot_of[link] = slot end
    return link
  end
  function GetItemInfoInstant(link)
    local h = held[slot_of[link] or tonumber(link:match("%d+"))]
    if not h then return 1, "Armor", "x", "INVTYPE_TRINKET", 1, 4, 0 end
    return 1, "Weapon", "x", h[4], 1, 2, h[5]
  end
  C_TooltipInfo = { GetInventoryItem = function(_, slot)
    local h = held[slot]
    return { lines = { { leftText = h[1] }, { leftText = "Two-Hand", rightText = "Sword" }, { leftText = h[2], rightText = h[3] },
      { leftText = "(58.8 damage per second)" } } }
  end }
end

-- TALENTS="30303213002000000-050530045122100231-000000000000000000": the character's talents
local talent_string = os.getenv("TALENTS")
if talent_string then
  local trees = {}
  for part in (talent_string .. "-"):gmatch("([^-]*)-") do trees[#trees + 1] = part end
  function GetNumTalentTabs() return #trees end
  function GetNumTalents(tab) return #trees[tab] end
  function GetTalentInfo(tab, i)
    -- handed out in a scrambled order, as the game may: tier and column say where each one sits
    local n = #trees[tab]
    local k = n - i + 1
    return "Talent " .. k, nil, math.floor((k - 1) / 4) + 1, (k - 1) % 4 + 1, tonumber(trees[tab]:sub(k, k)), 5
  end
  if os.getenv("TRAITS") then
    -- Forever: no talent calls at all, one trait tree with a group of nodes per talent tree. The
    -- groups come in another order than the tables know, with one extra talent, and the names are
    -- real ones (TRAITS=names file: one tree per line, names separated by commas).
    local names = {}
    for line in io.lines(os.getenv("TRAITS")) do
      local row = {}
      for name in line:gmatch("[^,]+") do row[#row + 1] = name end
      names[#names + 1] = row
    end
    GetNumTalentTabs, GetNumTalents, GetTalentInfo = nil, nil, nil
    local nodes, order = {}, { 3, 1, 2 }
    for place, t in ipairs(order) do
      for k = 1, #trees[t] do
        nodes[#nodes + 1] = { ID = #nodes + 1, group = 100 + place, name = names[t][k],
          rank = tonumber(trees[t]:sub(k, k)), posY = math.floor((k - 1) / 4) * 600, posX = ((k - 1) % 4) * 600 + place * 9000 }
      end
    end
    nodes[#nodes + 1] = { ID = #nodes + 1, group = 101, name = "Something New", rank = 1, posY = 9000, posX = 0 }
    C_SpecializationInfo = {
      GetTalentInfo = function() return nil end,
      GetActiveSpecGroup = function() return 1 end,
      GetCombatConfigIDForSpecGroup = function() return 77 end,
    }
    C_Traits = {
      GetConfigInfo = function(c) return c == 77 and { treeIDs = { 1485 } } or nil end,
      GetGroupDisplayInfoByTreeID = function()
        return { { groupID = 101, displayName = "Third" }, { groupID = 102, displayName = "First" }, { groupID = 103, displayName = "Second" } }
      end,
      GetTreeNodes = function() local ids = {} for i = #nodes, 1, -1 do ids[#ids + 1] = i end return ids end,
      GetNodeInfo = function(_, id)
        local n = nodes[id]
        return { ID = n.ID, posX = n.posX, posY = n.posY, isVisible = true, ranksPurchased = n.rank, activeRank = n.rank,
          maxRanks = 5, entryIDs = { 5000 + id }, groupIDs = { 1, n.group } }
      end,
      GetEntryInfo = function(_, entry) return { definitionID = entry + 1000 } end,
      GetDefinitionInfo = function(def) return { spellID = def + 1000 } end,
    }
    C_Spell = C_Spell or {}
    C_Spell.GetSpellName = function(spell) local n = nodes[spell - 7000] return n and n.name end
  elseif os.getenv("NEWAPI") then
    -- a client that only has the newer call, and no way to ask how many trees or talents
    local old = GetTalentInfo
    GetNumTalentTabs, GetNumTalents, GetTalentInfo = nil, nil, nil
    C_SpecializationInfo = { GetTalentInfo = function(q)
      local tree = trees[q.specializationIndex]
      if not tree or q.talentIndex > #tree then return nil end
      local name, _, tier, column, rank = old(q.specializationIndex, q.talentIndex)
      return { name = name, tier = tier, column = column, rank = rank, maxRank = 5 }
    end }
  end
end
function GetItemStats(link)
  if link:find("Tried") then return { ITEM_MOD_STRENGTH_SHORT = 25, ITEM_MOD_CRIT_RATING_SHORT = 14 } end
  return { ITEM_MOD_STRENGTH_SHORT = 10 }
end
function IsShiftKeyDown() return true end
function GetMouseButtonClicked() return "RightButton" end
function HandleModifiedItemClick() end
function hooksecurefunc(name, fn) local old = _G[name]; _G[name] = function(...) old(...) fn(...) end end

-- MODERN=1: a client that keeps the item calls in C_Item only, as modern ones do
if os.getenv("MODERN") then
  C_Item = C_Item or {}
  for _, name in ipairs({ "GetItemInfo", "GetItemInfoInstant", "GetItemQualityColor", "GetItemIcon", "GetItemStats" }) do
    C_Item[name] = C_Item[name] or _G[name]
    _G[name] = nil
  end
  GetSpellInfo = nil
end
-- SHOWCASE=<cache folder>: real names, qualities and icons for pictures of the window, asked of
-- Wowhead's tooltip service by id (curl) and kept in that folder. tools/paint.py draws "zam:" icons.
if os.getenv("SHOWCASE") then
  local dir, seen = os.getenv("SHOWCASE"), {}
  local function ask(kind, id)
    local key = kind .. "-" .. id
    if seen[key] == nil then
      local path = dir .. "/" .. key .. ".json"
      local f = io.open(path)
      if not f then
        os.execute(string.format("curl -s -m 20 -o '%s' 'https://nether.wowhead.com/forever/tooltip/%s/%d'", path, kind, id))
        f = io.open(path)
      end
      local text = f and f:read("*a") or ""
      if f then f:close() end
      local name, icon = text:match('"name":"(.-)"'), text:match('"icon":"(.-)"')
      seen[key] = name and { name = name:gsub("\\u2019", "'"):gsub('\\"', '"'), icon = icon and ("zam:" .. icon) or nil,
        quality = tonumber(text:match('"quality":(%d+)')) } or false
      if seen[key] then seen[key].name = seen[key].name:gsub("\\'", "'") end
    end
    return seen[key] or nil
  end
  C_Spell = C_Spell or {}
  C_Spell.GetSpellInfo = function(id) local x = ask("spell", id) return x and { name = x.name, iconID = x.icon } or nil end
  C_Item = C_Item or {}
  C_Item.GetItemIconByID = function(id) local x = ask("item", id) return x and x.icon or nil end
  C_Item.GetItemInfo = function(item)
    local id = tonumber(item) or tonumber(tostring(item):match("item:(%d+)"))
    local x = id and ask("item", id)
    if not x then return nil end
    return x.name, "item:" .. id, x.quality or 1, 60, 60, "Armor", "x", 1, "INVTYPE_TRINKET", x.icon
  end
  GetItemInfo = nil
  C_Item.GetItemQualityColor = function(q)
    local c = ({ [0] = { .62, .62, .62 }, { 1, 1, 1 }, { .12, 1, 0 }, { 0, .44, .87 }, { .64, .21, .93 }, { 1, .5, 0 } })[q] or { 1, 1, 1 }
    return c[1], c[2], c[3]
  end
  GetItemQualityColor = nil
  local link_of = GetInventoryItemLink
  if link_of then
    local hex = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000" }
    function GetInventoryItemLink(unit, slot)
      local link = link_of(unit, slot)
      local id = link and tonumber(tostring(link):match("item:(%d+)"))
      local x = id and ask("item", id)
      if x then
        link = link:gsub("%[.-%]", function() return "[" .. x.name .. "]" end):gsub("^|c%x%x%x%x%x%x%x%x", "|cff" .. (hex[x.quality or 1] or "ffffff"))
      end
      return link
    end
  end
  function GetInventoryItemTexture(_, slot)
    local link = link_of and link_of("player", slot)
    local id = link and tonumber(tostring(link):match("item:(%d+)"))
    local x = id and ask("item", id)
    return x and x.icon or nil
  end
end
local NS = {}
-- FINAL=1: the character after each step (standard, sheet, talents, raid, gear)
if os.getenv("FINAL") then
  NS.OnStage = function(name, data)
    local st, m = data.player.stats, data.melee or {}
    local r = m.ranged or {}
    print(string.format("FINAL %-8s rap %.0f ap %.0f crit %.2f rcrit %.2f hit %.2f rhit %.2f agi %.0f bow %.1f-%.1f at %.2f x%.3f",
      name, st.RangedAttackPower or 0, st.AttackPower or 0, st.PhysicalCritPercent or 0, st.RangedCritPercent or 0,
      st.PhysicalHitPercent or 0, st.RangedHitPercent or 0, st.Agility or 0,
      r.base_damage_min or 0, r.base_damage_max or 0, r.swing_speed or 0, m.ranged_speed_multiplier or 0))
    if os.getenv("FINAL") == "all" then
      local t = {}
      for k, v in pairs(st) do if type(v) == "number" and v ~= 0 then t[#t + 1] = string.format("%s=%.2f", k, v) end end
      table.sort(t)
      print("FINALALL " .. name .. " " .. table.concat(t, " "))
    end
  end
end
-- the load-on-demand gear addons: here, the Gear/ files of that class
function LoadAddOn(name)
  local cls = name:match("^ForeverSimGear_(%u+)$")
  for _, b in ipairs(NS.Builds or {}) do
    if b.class == cls then
      local f = loadfile(root .. "/Gear/" .. b.id .. ".lua")
      if f then f(name, {}) end
      f = loadfile(root .. "/Talents/" .. b.id .. ".lua")
      if f then f(name, {}) end
    end
  end
  local items = cls and loadfile(root .. "/Items/" .. cls .. ".lua")
  if items then items(name, {}) end
  print("LOADED " .. name)
  return true
end
for line in io.lines(root .. "/ForeverSim.toc") do
  local path = line:match("^([%w_\\%-]+%.lua)%s*$")
  if path then
    path = path:gsub("\\", "/")
    assert(loadfile(root .. "/" .. path))("SpecSim", NS)
  end
end
for _, f in ipairs(frames) do
  if f.events.ADDON_LOADED then f.scripts.OnEvent(f, "ADDON_LOADED", "SpecSim") end
end
for _, f in ipairs(frames) do
  if f.events.PLAYER_LOGIN then f.scripts.OnEvent(f, "PLAYER_LOGIN") end
end
if want_build then SpecSimDB.build = want_build end
-- BUILT=1: the character built from the worn gear (the addon's default); else the sheet is read
if not os.getenv("BUILT") then SpecSimDB.count_buffs = true end
-- OFF="battleShout,flaskId": single buffs left out, as unticked in the window's lists
for key in (os.getenv("OFF") or ""):gmatch("[^,]+") do SpecSimDB.raid_off[key] = true end
if os.getenv("SECONDS") then SpecSimDB.fight_seconds = tonumber(os.getenv("SECONDS")) end
-- EXTRA="leaderOfThePack,curseOfElements": buffs and debuffs outside the standard set, ticked
SpecSimDB.raid_extra = SpecSimDB.raid_extra or {}
for key in (os.getenv("EXTRA") or ""):gmatch("[^,]+") do SpecSimDB.raid_extra[key] = true end
SlashCmdList.SPECSIM("fights " .. fights)
SlashCmdList.SPECSIM("speed " .. budget)
if os.getenv("SHOT_EMPTY") then
  NS.Window():Show()
  M.Dump(os.getenv("SHOT_EMPTY"), "SpecSimFrame")
end
SlashCmdList.SPECSIM("run")
local job = assert(NS.Runner.Job(), "no job started")
local driver = { scripts = { OnUpdate = function(_, elapsed) M.Tick(elapsed) end } }
local slices, worst, t0 = 0, 0, os.clock()
while NS.Runner.Job() do
  local s = os.clock()
  driver.scripts.OnUpdate(driver, 0.016)
  local d = (os.clock() - s) * 1000
  if d > worst then worst = d end
  slices = slices + 1
end
local r = SpecSimDB.results[SpecSimDB.build]
assert(r, "no result saved: " .. tostring(job.error))
if os.getenv("SPELLS") then
  local function show(t, depth)
    for k, v in pairs(t) do
      if type(v) == "table" and depth < 2 then
        local line = {}
        for kk, vv in pairs(v) do if type(vv) ~= "table" then line[#line + 1] = tostring(kk) .. "=" .. tostring(vv) end end
        table.sort(line)
        print("SPELL", tostring(k), table.concat(line, " "))
        show(v, depth + 1)
      end
    end
  end
  show(r, 0)
end
print(string.format("BUILD %s dps %.1f err %.2f fights %d frames %d worst_frame_ms %.2f total_s %.1f", SpecSimDB.build, r.dps,
  r.err, r.fights, slices, worst, os.clock() - t0))
for i = 1, math.min(5, #r.spells) do
  local w = r.spells[i]
  print(string.format("  SPELL %s %.1f%% casts %.1f lands %.1f crits %.1f damage/fight %.0f", w.id, w.share * 100,
    w.casts or 0, w.hits or 0, w.crits or 0, w.damage or 0))
end
for _, w in ipairs(r.weights) do
  print(string.format("  STAT %-16s %+.3f +/- %.3f per %s%s", w.label, w.value, w.err * 2, w.unit,
    w.dtps and string.format("   damage taken %+.3f", w.dtps) or ""))
end
print("GEAR " .. tostring(r.gear))
for id, e in pairs(r.effects or {}) do print(string.format("  ITEM %d effect %+.1f +/- %.1f DPS", id, e.value, e.err * 2)) end
print("TALENTS " .. tostring(r.talents))
if os.getenv("TRAITS") then
  for _, line in ipairs(NS.Talents.Debug(want_build)) do print("DEBUG " .. line) end
end
print("RAID " .. tostring(r.raid))
if os.getenv("TRY") then
  HandleModifiedItemClick("|cffa335ee|Hitem:" .. os.getenv("TRY") .. ":0:0:0|h[Tried]|h|r")
  while NS.Runner.Job() do driver.scripts.OnUpdate(driver, 0.016) end
  for id, e in pairs(SpecSimDB.results[SpecSimDB.build].compared or {}) do
    print(string.format("  COMPARED %d %+.1f +/- %.1f in slot %d against %d", id, e.value, e.err * 2, e.slot, e.against))
  end
end
-- PICK=buffs: open that group's list, untick its first entry as a click would, tick all again.
-- For consumables also: open the options of the food, choose the second one, and run.
-- IMPORT=<file>: a WoWSims export pasted into the import panel
if os.getenv("IMPORT") then
  local f = assert(io.open(os.getenv("IMPORT")))
  local text = f:read("*a")
  f:close()
  local lines, why = NS.Import.Apply(text, NS.FindBuild(SpecSimDB.build), SpecSimDB)
  for _, line in ipairs(lines or { "REFUSED " .. tostring(why) }) do print("IMPORT", line) end
  local t = {}
  for k in pairs(SpecSimDB.raid_off) do t[#t + 1] = "-" .. k end
  for k in pairs(SpecSimDB.raid_extra) do t[#t + 1] = "+" .. k end
  for k, v in pairs(SpecSimDB.raid_choice) do t[#t + 1] = k .. "=" .. v end
  table.sort(t)
  print("IMPORT", table.concat(t, " "), "seconds", tostring(SpecSimDB.fight_seconds))
  local bad = NS.Import.Apply("{\"class\":\"hunter\",\"gear\":{}}", NS.FindBuild(SpecSimDB.build), {})
  SlashCmdList.SPECSIM("import")
  print("IMPORT short export refused:", tostring(bad == nil), "garbage refused:", tostring(NS.Import.Apply("hello {", NS.FindBuild(SpecSimDB.build), {}) == nil))
end

if os.getenv("PICK") then
  local group = os.getenv("PICK")
  local pick = NS.ShowPick(group)
  for i = 1, 30 do M.Tick(0.016) end
  local function rows() local n = 0 for _, line in ipairs(pick.rows) do if line.row then n = n + 1 end end return n end
  local function click(button) button:GetScript("OnClick")(button) end
  local first = pick.rows[1]
  click(first.check)
  print("PICK", group, rows(), "rows; unticked", first.row.key, SpecSimDB.raid_off[first.row.key])
  click(pick.all)
  print("PICK after tick all", SpecSimDB.raid_off[first.row.key])
  if group == "consumables" then
    for _, line in ipairs(pick.rows) do
      if line.row then print("  ROW", line.row.text, "|", line.row.note or "") end
    end
    for _, line in ipairs(pick.rows) do
      if line.row and line.row.key == "foodId" then click(line.change) break end
    end
    print("PICK options", rows(), pick.rows[3].row.text)
    if os.getenv("SHOT_OPTIONS") then M.Dump(os.getenv("SHOT_OPTIONS"), "SpecSimFrame") end
    click(pick.rows[3].check)
    print("PICK chose foodId", SpecSimDB.raid_choice.foodId, "rows back", rows())
    SlashCmdList.SPECSIM("run")
    while NS.Runner.Job() do driver.scripts.OnUpdate(driver, 0.016) end
    local r = SpecSimDB.results[SpecSimDB.build]
    print("PICK run", r and string.format("%.1f", r.dps or r.value or 0), r and r.raid or "")
  end
end
-- ARMORY=16: the gear window's list for that slot, then its best three simulated
if os.getenv("ARMORY") then
  local slot = tonumber(os.getenv("ARMORY"))
  local build = NS.FindBuild(SpecSimDB.build)
  local list, sorted = NS.Armory.Candidates(slot, build, os.getenv("FIND"))
  print(string.format("ARMORY slot %d: %d items, %s", slot, #list, sorted and "sorted by estimate" or "sorted by item level"))
  local three = {}
  for i = 1, math.min(3, #list) do
    three[i] = list[i].item
    print(string.format("  CANDIDATE %-40s ilvl %d est %s%s", list[i].item[2], list[i].item[4],
      list[i].estimate and string.format("%+.1f", list[i].estimate) or "-", list[i].effect and " *" or ""))
  end
  print("ARMORY simulate", NS.Armory.Simulate(three, slot))
  while NS.Runner.Job() do driver.scripts.OnUpdate(driver, 0.016) end
  local store = NS.Armory.results[build.id] and NS.Armory.results[build.id][slot] or {}
  for _, item in ipairs(three) do
    local r = store[item[1]]
    print(string.format("  SIMULATED %-40s %s", item[2], r and string.format("%+.1f +/- %.1f", r.value, r.err * 2) or "none"))
  end
  NS.Armory.Toggle()
  NS.Armory.Refresh()
  -- picks in two slots, simulated together through the window's own state
  local st = NS.Armory.state
  st.slot = slot
  NS.Armory.Pick(three[1])
  local other = slot == 13 and 1 or 13
  local l2 = NS.Armory.Candidates(other, build, nil)
  st.slot = other
  NS.Armory.Pick(l2[1].item)
  NS.Armory.Refresh()
  print("PICKS simulate", NS.Armory.SimulateSet(st.picks))
  while NS.Runner.Job() do driver.scripts.OnUpdate(driver, 0.016) end
  local r = NS.Armory.set_result
  print(string.format("  SET %s + %s: %s", three[1][2], l2[1].item[2], r and string.format("%+.1f +/- %.1f (%d picks)", r.value, r.err * 2, r.count) or "none"))
  -- the list is made again for the slot shown (a click on the slot does that in the game)
  if os.getenv("SHOWCASE") then st.slot = slot end
  st.seen = nil
  NS.Armory.Refresh()
  if not os.getenv("SHOT") then
    NS.Armory.Pick(l2[1].item)
    NS.Armory.Refresh()
  end
end
-- RAIDUP=hyjal: the Raid upgrades panel for that raid
if os.getenv("RAIDUP") then
  NS.OpenDrawer("raid")
  local ok, why = NS.Armory.SimulateRaid(os.getenv("RAIDUP"))
  print("RAIDUP", tostring(ok), tostring(why))
  while NS.Runner.Job() do driver.scripts.OnUpdate(driver, 0.016) end
  local found = (NS.Armory.raid_results[SpecSimDB.build] or {})[os.getenv("RAIDUP")]
  for i, r in ipairs(found and found.rows or {}) do
    print(string.format("  RAIDUP %d %-34s ilvl %d slot %2d %+.1f +/- %.1f  %s", i, r.item[2], r.item[4], r.slot, r.value, r.err * 2, r.who))
  end
  if found then print("  RAIDUP tried", found.tried, "of", found.of) end
end
if os.getenv("RANK") then
  SlashCmdList.SPECSIM("rank")
  while NS.Runner.Job() do driver.scripts.OnUpdate(driver, 0.016) end
  for _, row in ipairs(SpecSimDB.ranking and SpecSimDB.ranking.rows or {}) do print(string.format("  RANK %-22s %.1f", row.build, row.dps)) end
end
if NS.SheetValues then
  local values = NS.SheetValues() or {}
  local parts = {}
  for slot, v in pairs(values) do parts[#parts + 1] = slot .. "=" .. string.format("%.1f", v) end
  table.sort(parts)
  print("SHEETVALUES " .. table.concat(parts, " "))
end
print("SHEET " .. NS.Stats.Describe(NS.Stats.Read(), NS.FindBuild(SpecSimDB.build)))
print("STATUS " .. tostring(SpecSimFrame == nil and "window ok" or "window global set"))
-- HISTORY=1: open the history panel
if os.getenv("HISTORY") then
  NS.Window():Show()
  NS.OpenDrawer("history")
  for _, e in ipairs(SpecSimDB.history[SpecSimDB.build] or {}) do print(string.format("  HISTORY %-44s %.1f", e.label, e.value)) end
end
-- SHOT=/tmp/x.txt: what the window shows now, for tools/paint.py to draw
if os.getenv("SHOT") then
  for i = 1, 40 do M.Tick(0.016) end
  M.Dump(os.getenv("SHOT"), "SpecSimFrame")
end
-- UITEST=1: press everything in the window once, as a player would, so that a misspelt call
-- in a click handler fails here.
if os.getenv("UITEST") then
  local pressed = 0
  local function press_all(round)
    for i = 1, #M.frames do
      local f = M.frames[i]
      if f.ftype == "Button" and M.Visible(f) and f.scripts.OnClick and f.enabled ~= false then
        local top = f
        while top.parent and top.parent ~= UIParent do top = top.parent end
        if top.name == "SpecSimFrame" then
          if f.scripts.OnEnter then f.scripts.OnEnter(f) end
          f.scripts.OnClick(f, "LeftButton")
          if f.scripts.OnLeave then f.scripts.OnLeave(f) end
          pressed = pressed + 1
          for _ = 1, 20 do M.Tick(0.016) end
          while NS.Runner.Job() do M.Tick(0.016) end
          NS.Window():Show()
        end
      end
    end
  end
  NS.Window():Show()
  for round = 1, 3 do press_all(round) end
  SlashCmdList.SPECSIM("gear")
  for _ = 1, 20 do M.Tick(0.016) end
  for i = 1, #M.frames do
    local f = M.frames[i]
    if f.ftype == "EditBox" and M.Visible(f) then f:SetText("of the") f:SetText("") end
    if f.scripts.OnMouseWheel and M.Visible(f) then f.scripts.OnMouseWheel(f, -1) f.scripts.OnMouseWheel(f, 1) end
  end
  SlashCmdList.SPECSIM("ui")
  print("UITEST pressed " .. pressed .. " buttons without an error")
end
