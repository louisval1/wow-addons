-- SpecSim: raid buffs, consumables and boss debuffs as a choice.
-- Every build's standard character carries the usual ones. A group that is switched off is taken
-- out of the fight. A group that is on is added to your own stats where you do not have it on
-- you at the moment, so a run in town gives the number you would see in a raid.
local _, NS = ...
NS = NS or _G.SpecSimNS

local Raid = {}
NS.Raid = Raid

Raid.Groups = {
  { id = "buffs", label = "Raid buffs",
    tip = "Blessings, Mark of the Wild, Arcane Intellect, totems, Battle Shout and the like. On: any of them you do not have on you right now is added to your stats. Off: they are left out, and the ones you do have are taken off." },
  { id = "consumables", label = "Consumables",
    tip = "Flask, elixirs, food, weapon stone or oil, potions and mana gems. On: potions and the like are used in the fight, and the build's standard flask, elixirs and food are added to your stats unless you already have some on. Off: none are used, and the standard set is taken off your stats if you have consumables on." },
  { id = "debuffs", label = "Boss debuffs",
    tip = "Sunder Armor, Faerie Fire, the Warlock curses, Judgement of Wisdom and the like on the boss. Off: the boss has none of them." },
}

local cache = {}
local function members_of(build_id)
  if cache[build_id] == nil then
    local make = NS.Buffs and NS.Buffs[build_id]
    cache = {}
    cache[build_id] = make and make() or false
  end
  return cache[build_id] or nil
end

-- The single buffs of a group for a build, for the window: { { key =, label = }, ... }
function Raid.Members(build_id, group)
  local all = members_of(build_id)
  local out = {}
  for _, m in ipairs(all and all.members or {}) do
    if m.group == group then out[#out + 1] = { key = m.key, label = m.label } end
  end
  table.sort(out, function(a, b) return a.label < b.label end)
  return out
end

-- The buffs on the player now, by spell id and by name.
function Raid.Mine()
  local ids, names = {}, {}
  for i = 1, 60 do
    local name, id
    if C_UnitAuras and C_UnitAuras.GetBuffDataByIndex then
      local ok, a = pcall(C_UnitAuras.GetBuffDataByIndex, "player", i)
      if ok and type(a) == "table" then name, id = a.name, a.spellId end
    elseif type(UnitBuff) == "function" then
      local ok, n, _, _, _, _, _, _, _, _, spell = pcall(UnitBuff, "player", i)
      if ok then name, id = n, spell end
    elseif type(UnitAura) == "function" then
      local ok, n, _, _, _, _, _, _, _, _, spell = pcall(UnitAura, "player", i, "HELPFUL")
      if ok then name, id = n, spell end
    end
    if not name then break end
    names[name] = true
    if id then ids[id] = true end
  end
  local mine = { ids = ids, names = names }
  -- consumables carry no id the tables know, so their names are looked for (English clients)
  for name in pairs(names) do
    for _, word in ipairs({ "Flask", "Elixir", "Well Fed", "Juju", "Zanza", "Firewater", "Supreme Power", "Distilled Wisdom" }) do
      if name:find(word, 1, true) then mine.consumables = true end
    end
  end
  if type(GetWeaponEnchantInfo) == "function" then
    local ok, main, _, _, _, off = pcall(GetWeaponEnchantInfo)
    if ok then mine.main_imbue, mine.off_imbue = main and true or false, off and true or false end
  end
  return mine
end

local function spell_name(id)
  if C_Spell and C_Spell.GetSpellName then
    local ok, n = pcall(C_Spell.GetSpellName, id)
    if ok and n then return n end
  end
  if type(GetSpellInfo) == "function" then
    local ok, n = pcall(GetSpellInfo, id)
    if ok then return n end
  end
end

-- Other ranks carry another id and the same name, so the name counts too.
local function on_me(m, mine)
  if not mine then return false end
  if m.key == "mhImbueId" then return mine.main_imbue == true end
  if m.key == "ohImbueId" then return mine.off_imbue == true end
  if m.group == "consumables" then return mine.consumables == true end
  if not m.ids then return false end
  for _, id in ipairs(m.ids) do
    if mine.ids[id] then return true end
    local n = spell_name(id)
    if n and mine.names[n] then return true end
  end
  return false
end

local function bump(root, path, amount)
  local at, last = root, nil
  for part in path:gmatch("[^.]+") do
    if last ~= nil then at = type(at) == "table" and at[last] or nil end
    last = tonumber(part) or part
  end
  if type(at) == "table" and type(at[last]) == "number" then at[last] = at[last] + amount end
end

-- opts: { buffs = bool, consumables = bool, debuffs = bool, off = { [member key] = true } }
-- (nil means on).
-- mine: Raid.Mine() when the character's own stats are in use, nil for the standard character.
-- Returns { added = n, removed = n, off = { group = true } } for the window.
function Raid.Apply(data, build, opts, mine)
  local all = build and members_of(build.id)
  if not all then return nil end
  opts = opts or {}
  -- single buffs left out by name (opts.off[key]); a group with every one of them left out is
  -- simply off, which is the exact case
  local single = opts.off or {}
  local group_on = {}
  for _, g in ipairs(Raid.Groups) do
    group_on[g.id] = opts[g.id] ~= false
    if group_on[g.id] and next(single) then
      local any, kept = false, false
      for _, m in ipairs(all.members or {}) do
        if m.group == g.id then
          any = true
          if not single[m.key] then kept = true end
        end
      end
      if any and not kept then group_on[g.id] = false end
    end
  end
  local P = data.player
  local st, mana = P.stats, P.mana
  local diff = {}
  local report = { added = 0, removed = 0, off = {}, single = 0 }
  local function shift_stats(m, sign)
    for k, v in pairs(m.stats or {}) do
      if type(st[k]) == "number" then
        st[k] = st[k] + sign * v
        diff[k] = (diff[k] or 0) + sign * v
      end
    end
    if mana and (mana.max or 0) > 0 and m.mana then
      if m.mana.max then mana.max = mana.max + sign * m.mana.max end
      if m.mana.spirit_regen_per_second then
        mana.spirit_regen_per_second = (mana.spirit_regen_per_second or 0) + sign * m.mana.spirit_regen_per_second
        diff.SpiritManaRegenPerSecond = (diff.SpiritManaRegenPerSecond or 0) + sign * m.mana.spirit_regen_per_second
      end
    end
  end
  -- the stats: your sheet already holds what is on you, the standard character holds everything
  if mine then
    for _, m in ipairs(all.members or {}) do
      if m.stats or m.mana then
        local on = group_on[m.group] and not single[m.key]
        local present = on_me(m, mine)
        if on and not present then
          shift_stats(m, 1)
          report.added = report.added + 1
        elseif not on and present then
          shift_stats(m, -1)
          report.removed = report.removed + 1
        end
      end
    end
  end
  -- what a buff, or a whole group, does in the fight beyond its stats: taken out
  local gone = {}
  local function take_out(rec)
    local strip = rec.strip or {}
    for _, i in ipairs(strip.effects or {}) do
      if data.effects[i] then data.effects[i] = { kind = "removed" } end
    end
    for i = #(strip.patches or {}), 1, -1 do NS.Worn.Patch(data, strip.patches[i], true) end
    for _, id in ipairs(strip.cooldowns or {}) do gone[NS.Engine.key(id) or "?"] = true end
    for _, i in ipairs(strip.spells or {}) do
      local sp = P.spells[i + 1]
      if sp then
        gone[NS.Engine.key(sp.action_id) or "?"] = true
        sp.action_id = { other_id = "RemovedBuff" .. i }
        sp.flags = {}
      end
    end
    for path, d in pairs(rec.effects or {}) do bump(data.effects, path, -d) end
    for _, e in ipairs(rec.effect_adds or {}) do
      -- With Expose Armor gone the raid's Sunder Armor stacks up instead: the armor each stack
      -- leaves goes on the effect that already stacks it. A player's own Sunder Armor stacks
      -- beside it without moving the armor, in place of the two taking turns.
      if e.armor_by_stacks then
        for _, have in ipairs(data.effects) do
          if have.kind == "sunder_armor_ramp" then have.armor_by_stacks = e.armor_by_stacks end
        end
      else
        data.effects[#data.effects + 1] = e
      end
    end
    for path, v in pairs(rec.effect_sets or {}) do
      local t, last = data.effects, nil
      for key in path:gmatch("[^.]+") do
        if last ~= nil then t = t and t[last] end
        last = tonumber(key) or key
      end
      if type(t) == "table" then t[last] = v end
    end
    if data.target then
      for path, d in pairs(rec.target or {}) do bump(data.target, path, -d) end
      -- the rotation asks whether these are known at all, so they go entirely
      local drop = {}
      for _, label in ipairs(rec.target_auras or {}) do drop[label] = true end
      if next(drop) then
        local keep = {}
        for _, a in ipairs(data.target.auras or {}) do
          if not drop[a.label] then keep[#keep + 1] = a end
        end
        data.target.auras = keep
      end
    end
  end
  for _, g in ipairs(Raid.Groups) do
    local rec = all.groups and all.groups[g.id]
    if not group_on[g.id] and rec then
      -- a whole group goes in one step, because debuffs on armor do not simply add up
      report.off[g.id] = true
      if not mine then shift_stats(rec, -1) end
      take_out(rec)
    end
  end
  for _, m in ipairs(all.members or {}) do
    if group_on[m.group] and single[m.key] then
      report.single = report.single + 1
      if not mine then shift_stats(m, -1) end
      if m.off then take_out(m.off) end
    end
  end
  if next(gone) then
    local kept = {}
    for _, c in ipairs(P.major_cooldowns or {}) do
      if not gone[NS.Engine.key(c.action_id) or ""] then kept[#kept + 1] = c end
    end
    P.major_cooldowns = kept
  end
  NS.Stats.Shift(data, diff)
  return report
end

function Raid.Describe(report, mine)
  if not report then return nil end
  local parts = {}
  local off = {}
  for _, g in ipairs(Raid.Groups) do
    if report.off[g.id] then off[#off + 1] = g.label:lower() end
  end
  if #off > 0 then parts[#parts + 1] = "without " .. table.concat(off, ", ") end
  if (report.single or 0) > 0 then parts[#parts + 1] = report.single .. " left out one by one" end
  if mine and report.added > 0 then
    parts[#parts + 1] = report.added .. " buff" .. (report.added == 1 and "" or "s") .. " and consumables you do not have on were added"
  end
  if mine and report.removed > 0 then
    parts[#parts + 1] = report.removed .. " you have on " .. (report.removed == 1 and "was" or "were") .. " taken off"
  end
  if #parts == 0 then return nil end
  return table.concat(parts, "; ")
end
