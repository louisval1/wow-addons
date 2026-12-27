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

-- Buffs and debuffs outside the build's standard set (Leader of the Pack, Curse of the Elements):
-- off until ticked (opts.extra[key]).
local extras_cache = {}
local function extras_of(build_id)
  if extras_cache[build_id] == nil then
    local make = NS.Extras and NS.Extras[build_id]
    extras_cache = {}
    extras_cache[build_id] = make and make() or false
  end
  return extras_cache[build_id] or {}
end

-- The single buffs of a group for a build, for the window: { { key =, label =, extra = }, ... }.
-- The ones with extra = true are not part of the standard set and come after it.
function Raid.Members(build_id, group)
  local all = members_of(build_id)
  local out = {}
  for _, m in ipairs(all and all.members or {}) do
    if m.group == group then out[#out + 1] = { key = m.key, label = m.label } end
  end
  table.sort(out, function(a, b) return a.label < b.label end)
  local more = {}
  for _, m in ipairs(extras_of(build_id)) do
    if m.group == group then more[#more + 1] = { key = m.key, label = m.label, extra = true } end
  end
  table.sort(more, function(a, b) return a.label < b.label end)
  for _, m in ipairs(more) do out[#out + 1] = m end
  return out
end

-- The kinds of consumables of a build and what each could be: { key, label, standard, options }.
local kinds_cache, named_cache = {}, {}
function Raid.Kinds(build_id)
  if kinds_cache[build_id] == nil then
    local make = NS.Consumables and NS.Consumables[build_id]
    local all = make and make() or {}
    -- Explosives are in the tables but not offered yet: the engine throws them far less often
    -- than the reference does (0.6 against 2 to 3 a fight), so their value would be wrong.
    local kinds = {}
    for _, k in ipairs(all.kinds or {}) do
      if k.key ~= "explosiveId" then kinds[#kinds + 1] = k end
    end
    kinds_cache[build_id] = kinds
    named_cache[build_id] = all.named or {}
  end
  return kinds_cache[build_id], named_cache[build_id]
end

-- The name of what a kind is set to: the choice, else the standard one. nil when it is none.
function Raid.ChoiceName(build_id, key, choice)
  for _, kind in ipairs(Raid.Kinds(build_id)) do
    if kind.key == key then
      local want = choice and choice[key] or kind.standard
      for _, o in ipairs(kind.options) do
        if o.id == want then return o.name, o end
      end
      return nil
    end
  end
end

local CONSUMABLE_WORDS = { "Flask", "Elixir", "Well Fed", "Juju", "Zanza", "Firewater", "Supreme Power", "Distilled Wisdom" }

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
    for _, word in ipairs(CONSUMABLE_WORDS) do
      if name:find(word, 1, true) then mine.consumables = true end
    end
  end
  if type(GetWeaponEnchantInfo) == "function" then
    local ok, main, _, _, _, off = pcall(GetWeaponEnchantInfo)
    if ok then mine.main_imbue, mine.off_imbue = main and true or false, off and true or false end
  end
  return mine
end

-- Whether you are an engineer: true, false, or nil when the game does not say.
-- 202 is the game's number for Engineering.
-- Engineering's own spells, Apprentice to Artisan: a second way to ask, for a client without the
-- profession calls.
local ENGINEERING = { 4036, 4037, 4038, 12656 }
local function knows_engineering()
  local ask = (C_SpellBook and C_SpellBook.IsSpellKnown) or rawget(_G, "IsPlayerSpell") or rawget(_G, "IsSpellKnown")
  if type(ask) ~= "function" then return nil end
  local answered = false
  for _, id in ipairs(ENGINEERING) do
    local ok, known = pcall(ask, id)
    if ok and known ~= nil then
      answered = true
      if known then return true end
    end
  end
  if answered then return false end
  return nil
end

function Raid.Engineer()
  if type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then return knows_engineering() end
  local ok, first, second = pcall(GetProfessions)
  if not ok then return nil end
  local answered = false
  for _, index in ipairs({ first or false, second or false }) do
    if index then
      local good, name, _, _, _, _, _, line = pcall(GetProfessionInfo, index)
      if good and name then
        answered = true
        if line == 202 or name == "Engineering" then return true end
      end
    end
  end
  -- no profession at all is a clear answer too, but only when the call itself worked
  if answered then return false end
  return knows_engineering()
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

-- opts: { buffs = bool, consumables = bool, debuffs = bool, off = { [member key] = true },
--         extra = { [key outside the standard set] = true }, choice = { [kind] = id } }
-- (nil means on).
-- mine: Raid.Mine() when the character's own stats are in use, nil for the standard character.
-- Returns { added = n, removed = n, off = { group = true } } for the window.
-- Buffs that raise the main stats by a share of what you have.
local PERCENT = { greaterBlessingOfKings = 0.10, blessingOfKings = 0.10 }
local PRIMARY = { "Strength", "Agility", "Intellect", "Spirit" }

function Raid.Apply(data, build, opts, mine, sheet)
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
  local share
  if mine then
    for _, m in ipairs(all.members or {}) do
      if m.stats or m.mana then
        local on = group_on[m.group] and not single[m.key]
        local present = on_me(m, mine)
        if on and not present then
          shift_stats(m, 1)
          if PERCENT[m.key] then share = { part = PERCENT[m.key], stats = m.stats } end
          report.added = report.added + 1
        elseif not on and present then
          shift_stats(m, -1)
          report.removed = report.removed + 1
        end
      end
    end
  end
  -- A buff that raises your stats by a share (Blessing of Kings) was measured on the standard
  -- character with every other buff on. The other buffs' own numbers already hold their part of
  -- it, so what is left for this one is the share of your own Strength, Agility, Intellect and
  -- Spirit. The difference is counted as the gear points that give it.
  if share and sheet and NS.Stats then
    local delta
    for _, k in ipairs(PRIMARY) do
      local yours, measured = sheet[k], share.stats and share.stats[k]
      if type(yours) == "number" and yours > 0 and measured then
        local points = (share.part * yours - measured) / (1 + share.part)
        if points ~= 0 then
          delta = delta or {}
          delta[k] = points
        end
      end
    end
    if delta then
      NS.Stats.Apply(data, nil, delta, build)
      report.share = delta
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
  -- another flask, food, elixir or potion in place of the standard one (opts.choice[kind] = id,
  -- 0 for none): the standard one goes as if unticked, the chosen one comes in
  local kinds = Raid.Kinds(build.id)
  local later = {}
  for _, kind in ipairs(kinds) do
    local want = opts.choice and opts.choice[kind.key]
    local m
    for _, x in ipairs(all.members or {}) do if x.key == kind.key then m = x end end
    local on = group_on.consumables and not single[kind.key]
    local chosen
    for _, o in ipairs(kind.options) do
      if o.id == want then chosen = o end
    end
    if on and want and want ~= (kind.standard or 0) and (chosen or want == 0) then
      if m then
        -- (single[key] is not set here, so the loop above left the standard one in)
        -- its stats are in by now, from your sheet or added above
        if m.stats or m.mana then shift_stats(m, -1) end
        if m.off then take_out(m.off) end
      end
      if chosen then
        if not (mine and on_me(chosen, mine)) then shift_stats(chosen, 1) end
        if chosen.bundle then later[#later + 1] = chosen.bundle end
      end
      report.chosen = (report.chosen or 0) + 1
    end
  end
  -- buffs and debuffs outside the standard set that were ticked
  local taken = {}
  for _, x in ipairs(extras_of(build.id)) do
    -- two that do not add up (Leader of the Pack and Moonkin Aura are one crit aura) count once
    local twice = x.one_of and taken[x.one_of]
    if opts.extra and opts.extra[x.key] and group_on[x.group] and not twice then
      if x.one_of then taken[x.one_of] = true end
      -- what is on you is in your sheet already; what it does in the fight is not
      if not (mine and on_me(x, mine)) then shift_stats(x, 1) end
      for path, d in pairs(x.effects or {}) do bump(data.effects, path, d) end
      for path, v in pairs(x.effect_sets or {}) do
        local t, last = data.effects, nil
        for key in path:gmatch("[^.]+") do
          if last ~= nil then t = t and t[last] end
          last = tonumber(key) or key
        end
        if type(t) == "table" then t[last] = v end
      end
      if data.target then
        for path, d in pairs(x.target or {}) do bump(data.target, path, d) end
      end
      if x.bundle then later[#later + 1] = x.bundle end
      report.extra = (report.extra or 0) + 1
    end
  end
  if next(gone) then
    local kept = {}
    for _, c in ipairs(P.major_cooldowns or {}) do
      if not gone[NS.Engine.key(c.action_id) or ""] then kept[#kept + 1] = c end
    end
    P.major_cooldowns = kept
  end
  for _, b in ipairs(later) do
    local _, missing = NS.Worn.Add(data, b)
    if missing then report.unknown = missing end
  end
  NS.Stats.Shift(data, diff)
  return report
end

-- The buffs on you that the simulation does not put on by itself: they are in the sheet's numbers
-- and stay in the result as they are. Raid buffs and consumables of the lists, and the build's own
-- buffs (which Stats.OwnAuras takes off again), are left out. Sorted names.
local own_labels = {}
function Raid.Others(build, mine)
  local out = {}
  if not (mine and mine.names and NS.Buffs and NS.Buffs[build]) then return out end
  local known = {}
  local function take(list)
    for _, m in ipairs(list or {}) do
      for _, id in ipairs(m.ids or {}) do
        local n = spell_name(id)
        if n then known[n] = true end
      end
      if m.label then known[m.label] = true end
    end
  end
  take(NS.Buffs[build]().members)
  if NS.Extras and NS.Extras[build] then
    local e = NS.Extras[build]()
    take(e.members or e)
  end
  if not own_labels[build] and NS.Data and NS.Data[build] then
    local labels = {}
    for _, a in ipairs((NS.Data[build]().player or {}).auras or {}) do
      if a.label then labels[(a.label:gsub(" %(External%)", ""))] = true end
    end
    own_labels[build] = labels
  end
  local own = own_labels[build] or {}
  for name in pairs(mine.names) do
    local skip = known[name] or own[name] or name:find("^Track ") or name:find("^Find ")
    if not skip then
      for _, word in ipairs(CONSUMABLE_WORDS) do
        if name:find(word, 1, true) then skip = true break end
      end
    end
    if not skip then out[#out + 1] = name end
  end
  table.sort(out)
  return out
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
  if (report.extra or 0) > 0 then parts[#parts + 1] = report.extra .. " more of your choice added" end
  if (report.chosen or 0) > 0 then parts[#parts + 1] = report.chosen .. " consumable" .. (report.chosen == 1 and "" or "s") .. " of your choice" end
  if mine and report.added > 0 then
    parts[#parts + 1] = report.added .. " buff" .. (report.added == 1 and "" or "s") .. " and consumables you do not have on were added"
  end
  if mine and report.removed > 0 then
    parts[#parts + 1] = report.removed .. " you have on " .. (report.removed == 1 and "was" or "were") .. " taken off"
  end
  if #parts == 0 then return nil end
  return table.concat(parts, "; ")
end
