-- Forever-Sim: take the fight setup from a WoWSims export (its Export button, the JSON kind):
-- raid buffs, boss debuffs, consumables and fight length. Gear, talents and stats are still read
-- from your character, and the rotation stays this addon's own.
local ADDON, NS = ...
local Import = {}
NS.Import = Import

-- A small JSON reader: enough for what WoWSims writes ------------------------------------------
local function reader(text)
  local at = 1
  local value
  local function skip()
    at = text:find("[^ \t\r\n]", at) or (#text + 1)
  end
  local function fail(what)
    error("not valid JSON near character " .. at .. " (" .. what .. ")", 0)
  end
  local function str()
    local out, from = {}, at + 1
    while true do
      local stop = text:find('["\\]', from)
      if not stop then fail("a text without an end") end
      out[#out + 1] = text:sub(from, stop - 1)
      if text:sub(stop, stop) == '"' then at = stop + 1 break end
      local c = text:sub(stop + 1, stop + 1)
      if c == "u" then
        out[#out + 1] = "?"
        from = stop + 6
      else
        out[#out + 1] = (c == "n" and "\n") or (c == "t" and "\t") or c
        from = stop + 2
      end
    end
    return table.concat(out)
  end
  function value(depth)
    if depth > 60 then fail("too deep") end
    skip()
    local c = text:sub(at, at)
    if c == "{" then
      local t = {}
      at = at + 1
      skip()
      if text:sub(at, at) == "}" then at = at + 1 return t end
      while true do
        skip()
        if text:sub(at, at) ~= '"' then fail("a name was expected") end
        local k = str()
        skip()
        if text:sub(at, at) ~= ":" then fail("a colon was expected") end
        at = at + 1
        t[k] = value(depth + 1)
        skip()
        local n = text:sub(at, at)
        at = at + 1
        if n == "}" then return t elseif n ~= "," then fail("a comma was expected") end
      end
    elseif c == "[" then
      local t = {}
      at = at + 1
      skip()
      if text:sub(at, at) == "]" then at = at + 1 return t end
      while true do
        t[#t + 1] = value(depth + 1)
        skip()
        local n = text:sub(at, at)
        at = at + 1
        if n == "]" then return t elseif n ~= "," then fail("a comma was expected") end
      end
    elseif c == '"' then
      return str()
    elseif text:sub(at, at + 3) == "true" then at = at + 4 return true
    elseif text:sub(at, at + 4) == "false" then at = at + 5 return false
    elseif text:sub(at, at + 3) == "null" then at = at + 4 return false
    end
    local num = text:match("^-?%d+%.?%d*[eE]?[-+]?%d*", at)
    if not num or num == "" then fail("a value was expected") end
    at = at + #num
    return tonumber(num)
  end
  return function() return value(0) end
end

function Import.Decode(text)
  local ok, got = pcall(reader(text))
  if ok then return got end
  return nil, got
end

-- WoWSims' name of a buff where it differs from the name in this addon's tables.
local THEIRS = {
  arcaneBrilliance = "arcaneIntellect", giftOfTheWild = "markOfTheWild", prayerOfFortitude = "powerWordFortitude",
}
-- What a WoWSims rotation casts itself, so its export does not list it.
local OWN = { huntersMark = true }
-- Yes-or-no consumables of this addon that the export lists as an item id.
local AS_ITEM = { goblinSapper = 10646 }

local function on(v)
  return v == true or (type(v) == "number" and v > 0) or (type(v) == "string" and v ~= "" and not v:find("Unknown") and not v:find("None"))
end

-- Reads the export and writes the choices into db (raid_off, raid_extra, raid_choice,
-- fight_seconds). Returns the lines to show, or nil and why not.
function Import.Apply(text, build, db)
  if not text or not text:find("%S") then return nil, "Paste the export first." end
  local doc, why = Import.Decode(text)
  if type(doc) ~= "table" then return nil, "This is not a WoWSims export: " .. tostring(why) end
  local player = type(doc.player) == "table" and doc.player or nil
  if not player and type(doc.raid) == "table" then
    local party = doc.raid.parties and doc.raid.parties[1]
    player = party and party.players and party.players[1]
    doc.raidBuffs = doc.raidBuffs or doc.raid.buffs
    doc.debuffs = doc.debuffs or doc.raid.debuffs
    doc.partyBuffs = doc.partyBuffs or (party and party.buffs)
  end
  if type(player) ~= "table" or (not doc.raidBuffs and not player.consumables) then
    return nil, "This text has no raid buffs or consumables in it. In WoWSims use Export, then JSON, and paste all of it. "
      .. "The short export of the game addon holds only gear and talents."
  end

  local buffs = {}
  for _, part in ipairs({ doc.raidBuffs or {}, doc.partyBuffs or {}, player.buffs or {} }) do
    for k, v in pairs(part) do if on(v) then buffs[k] = true end end
  end
  local debuffs = {}
  for k, v in pairs(doc.debuffs or {}) do if on(v) then debuffs[k] = true end end
  local cons = type(player.consumables) == "table" and player.consumables or {}
  local have, all_ids = {}, {}
  local function add(id)
    if type(id) == "number" and id > 0 then have[id] = true; all_ids[#all_ids + 1] = id end
  end
  for k, v in pairs(cons) do
    if type(v) == "table" then for _, id in ipairs(v) do add(id) end else add(v) end
  end

  local off, extra, choice = {}, {}, {}
  local counts = { buffs = 0, debuffs = 0, consumables = 0 }
  for _, group in ipairs({ "buffs", "debuffs" }) do
    local want = group == "buffs" and buffs or debuffs
    for _, m in ipairs(NS.Raid.Members(build.id, group)) do
      local is_on = want[THEIRS[m.key] or m.key] or (OWN[m.key] and not m.extra) or false
      if is_on then counts[group] = counts[group] + 1 end
      if m.extra then extra[m.key] = is_on or nil else off[m.key] = (not is_on) or nil end
    end
  end
  local used = {}
  local kinds = NS.Raid.Kinds(build.id)
  local kind_keys = {}
  for _, kind in ipairs(kinds) do
    kind_keys[kind.key] = true
    local found
    for _, o in ipairs(kind.options) do
      if have[o.id] then found = o.id break end
    end
    if found then
      used[found] = true
      counts.consumables = counts.consumables + 1
      if found ~= kind.standard then choice[kind.key] = found end
    elseif kind.standard then
      choice[kind.key] = 0
    end
  end
  for _, m in ipairs(NS.Raid.Members(build.id, "consumables")) do
    if not kind_keys[m.key] and not m.extra then
      -- a consumable without a choice of its own (a yes or no in the export)
      local is_on = on(cons[m.key]) or (AS_ITEM[m.key] and have[AS_ITEM[m.key]]) or false
      if type(cons[m.key]) == "number" then used[cons[m.key]] = true end
      if AS_ITEM[m.key] and have[AS_ITEM[m.key]] then used[AS_ITEM[m.key]] = true end
      off[m.key] = (not is_on) or nil
      if is_on then counts.consumables = counts.consumables + 1 end
    end
  end
  local unknown = 0
  for _, id in ipairs(all_ids) do if not used[id] then unknown = unknown + 1 end end

  local lines = {}
  local seconds = type(doc.encounter) == "table" and tonumber(doc.encounter.duration) or nil
  if build.role ~= "healer" and seconds then
    db.fight_seconds = seconds < 150 and 120 or nil
    local shown = seconds < 150 and 2 or 3
    if seconds == 120 or seconds == 180 then
      lines[#lines + 1] = "Fight length: " .. shown .. " minutes."
    else
      lines[#lines + 1] = string.format("Fight length: %d seconds in the export, %d minutes here (the nearest of the two lengths).", seconds, shown)
    end
  end
  db.raid_off, db.raid_extra, db.raid_choice = off, extra, choice
  table.insert(lines, 1, string.format("Taken from the export: %d raid buffs, %d boss debuffs, %d consumables.",
    counts.buffs, counts.debuffs, counts.consumables))
  if unknown > 0 then
    lines[#lines + 1] = string.format("%d consumable%s of the export %s no place in this build's lists and %s left out.",
      unknown, unknown == 1 and "" or "s", unknown == 1 and "has" or "have", unknown == 1 and "is" or "are")
  end
  lines[#lines + 1] = "Gear, talents and stats still come from your character, and the rotation is this addon's own."
  return lines
end
