-- Forever-Sim: the window (/fsim), the minimap button, the slash command and the saved settings.
-- One window: the painted panel with the result in a ring on the left, the fight setup and the
-- tables beside it, and a panel that slides out of its right edge for the gear, the history and
-- the lists of buffs, consumables and debuffs.
local ADDON, NS = ...
local W = NS.W
local C = W.COLORS

local WIN_W, WIN_H, SIDE_W = 808, 632, 290
local SIDE_IN = 246                         -- the character box and the progress line
local MAIN_X, MAIN_W = 318, 462             -- where the page beside the painted panel starts, and its width
local DRAWER_W, TUCK = 540, 24              -- the slide-out panel, and how much of it stays under the window
local TABLES_TOP = 194                      -- where "Damage by spell" starts
local SPELL_ROWS, STAT_ROWS = 9, 13
local SPELL_H = 32
local RING_DOTS = 180                       -- the ring's arcs are drawn as a chain of round dots
local PICK_ROWS, PICK_H = 20, 22
local ui, db
local player_class
local view = "result"   -- or "rank": the ranking of your builds takes the place of the damage table
local ranking            -- a ranking in progress: { queue = { build, ... }, rows = {} }
local Refresh, ShowPick, OpenDrawer
local pick = { group = false, kind = false }   -- what the list in the panel shows

local DEFAULTS = {
  fights = 400, budget = 4, my_stats = true, my_talents = true, tooltip = true, sheet_values = true, click = true,
  results = {},
}

local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffa6d86eForever-Sim|r: " .. msg) end
NS.Print = Print

-- What a build's main number is called.
local UNITS = { damage = "DPS", tank = "TPS", healer = "HPS" }
function NS.Unit(build) return UNITS[build and build.role or "damage"] or "DPS" end

local function Pretty(text)
  text = tostring(text):gsub("_", " ")
  return (text:gsub("^%l", string.upper))
end

-- A picture for a line that has none of its own: never the game's question mark.
local QUESTION = 134400
local PLAIN = "Interface\\Icons\\INV_Misc_Gear_01"
local PET_ICON = "Interface\\Icons\\Ability_Hunter_BeastCall"
local function WeaponIcon(slot, spare)
  if type(GetInventoryItemTexture) == "function" then
    local ok, tex = pcall(GetInventoryItemTexture, "player", slot)
    if ok and tex and tex ~= QUESTION then return tex end
  end
  return spare
end

local function RawSpellLabel(row)
  local kind, id = row.id:match("^(%a)(.+)$")
  local number = tonumber(id)
  if kind == "s" and number then
    local name, icon
    if C_Spell and C_Spell.GetSpellInfo then
      local ok, info = pcall(C_Spell.GetSpellInfo, number)
      if ok and type(info) == "table" then name, icon = info.name, info.iconID end
    end
    if not name and GetSpellInfo then
      -- the old name can be left in the game as a call that fails, so it is tried, not trusted
      local ok, n, _, i = pcall(GetSpellInfo, number)
      if ok then name, icon = n, i end
    end
    if name then return name, icon end
  elseif kind == "i" and number then
    local name, _, _, _, _, _, _, _, _, icon = NS.ItemInfo(number)
    if name then return name, icon end
  elseif kind == "o" then
    if id == "OtherActionAttack" then return "Auto attack", WeaponIcon(16, "Interface\\Icons\\INV_Sword_04") end
    if id == "OtherActionShoot" then return "Auto Shot", WeaponIcon(18, "Interface\\Icons\\INV_Weapon_Bow_07") end
    return Pretty(id:gsub("^OtherAction", "")), nil
  elseif kind == "p" then
    return "Pet: " .. id, PET_ICON
  end
  if row.class_spell then return Pretty(row.class_spell), nil end
  return "Spell " .. tostring(id), nil
end

-- A name and icon for a line of the damage table.
local function SpellLabel(row)
  local name, icon = RawSpellLabel(row)
  if not icon or icon == QUESTION or icon == "" then icon = PLAIN end
  return name, icon
end

local function CurrentBuild() return NS.FindBuild(db.build) end
local function Own(build) return build ~= nil and build.class == player_class end
local function UsesMyStats(build) return db.my_stats and Own(build) end
local function UsesMyTalents(build) return db.my_talents and Own(build) end

-- Your character for a run. Built from your gear, enchants and talents, so that buffs on you
-- play no part; from the character sheet, buffs and all, when you ask for that (/fsim buffs).
function NS.Character(build)
  if not db.count_buffs and NS.Stats.Built then
    local built = NS.Stats.Built(build)
    if built then return built end
  end
  return NS.Stats.Read()
end

-- Everything a run of this build needs to know about the character and the choices made.
-- standard_talents: leave the player's talents out (for ranking builds against each other).
function NS.RunOptions(build, standard_talents)
  local o = {
    build = build.id, fights = db.fights, budget = db.budget,
    raid = { buffs = db.raid.buffs, consumables = db.raid.consumables, debuffs = db.raid.debuffs, off = {} },
  }
  for key, off in pairs(db.raid_off or {}) do
    if off then o.raid.off[key] = true end
  end
  -- Goblin Sapper Charge can only be used by an engineer
  if NS.Raid.Engineer() == false then o.raid.off.goblinSapper = true end
  if build.role ~= "healer" then o.fight_seconds = db.fight_seconds or 180 end
  o.raid.extra = {}
  for key, on in pairs(db.raid_extra or {}) do
    if on then o.raid.extra[key] = true end
  end
  o.raid.choice = {}
  for key, id in pairs(db.raid_choice or {}) do o.raid.choice[key] = id end
  if UsesMyStats(build) then
    o.sheet = NS.Character(build)
    o.worn = NS.Worn.Read()
    if not o.sheet.built then o.mine = NS.Raid.Mine() end
  end
  if UsesMyTalents(build) and not standard_talents then
    local plan, why = NS.Talents.Plan(build.id, NS.Talents.Read())
    o.talents, o.talent_problem = plan, why
  end
  return o
end

local function Notes(result, build)
  local lines = {}
  if result.mine and build and build.role == "tank" then
    lines[#lines + 1] = "Tank: armor, defense, dodge, parry and block are the standard character's, not yours."
  end
  if result.gear then
    lines[#lines + 1] = "Gear: " .. result.gear .. "."
  elseif result.mine then
    lines[#lines + 1] = "Gear: no table of special effects for this build, so the standard ones were used."
  end
  if result.talents then lines[#lines + 1] = "Talents: " .. result.talents .. "." end
  if result.raid then lines[#lines + 1] = "Raid: " .. result.raid .. "." end
  return table.concat(lines, "\n")
end

-- The two tables share the room under the fight setup: the stats get what they need, the spells
-- the rest. With many stats their rows are set closer.
local function PlaceCards(stat_rows, spell_count)
  local room = WIN_H - TABLES_TOP - 14 - 44 - 36
  stat_rows = math.max(1, math.min(STAT_ROWS, stat_rows or 6))
  local stat_h, spell_rows = 24, 0
  for _, h in ipairs({ 24, 20, 17 }) do
    stat_h = h
    spell_rows = math.floor((room - stat_rows * h) / SPELL_H)
    if spell_rows >= 4 then break end
  end
  spell_rows = math.max(3, math.min(SPELL_ROWS, spell_rows))
  local shown = math.max(2, math.min(spell_rows, spell_count or spell_rows))
  ui.card1:SetHeight(44 + shown * SPELL_H)
  ui.card2:ClearAllPoints()
  ui.card2:SetPoint("TOPLEFT", ui.card1, "BOTTOMLEFT", 0, 0)
  ui.card2:SetHeight(36 + stat_rows * stat_h)
  for i, row in ipairs(ui.stats) do
    row:SetHeight(stat_h)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -32 - (i - 1) * stat_h)
  end
  return spell_rows
end

local function ShowRows(list, header, limit)
  ui.head:SetText(header)
  for i, row in ipairs(ui.spells) do
    local s = i <= (limit or SPELL_ROWS) and list[i] or nil
    if s then
      row.icon:SetTexture((s.icon and s.icon ~= QUESTION) and s.icon or PLAIN)
      row.name:SetText(s.name)
      row.bar:SetWidth(math.max(14, row.track_w * math.min(1, s.share)))
      row.bar.shape:SetColor(s.color or W.RANKS[i] or W.REST)
      row.value:SetText(s.value)
      row:Show()
    else
      row:Hide()
    end
  end
  ui.empty:SetShown(#list == 0)
end

local function HideStats()
  for _, row in ipairs(ui.stats) do row:Hide() end
end

local function ShowRanking()
  local r = ranking or db.ranking
  local rows, top = {}, 0
  for _, x in ipairs(r and r.rows or {}) do if x.dps > top then top = x.dps end end
  for _, x in ipairs(r and r.rows or {}) do
    local b = NS.FindBuild(x.build)
    rows[#rows + 1] = {
      name = (b and b.name or x.build) .. (x.build == db.build and "  (yours)" or ""),
      icon = "Interface\\Icons\\INV_Misc_Dice_01", share = top > 0 and x.dps / top or 0,
      value = string.format("%.0f", x.dps),
    }
  end
  ui.card2:Hide()
  ui.card1:SetHeight(44 + math.max(3, #rows) * SPELL_H)
  ShowRows(rows, "Your damage builds, ranked by DPS on your gear")
  ui.empty:Hide()
  ui.dps:SetText("Ranking")
  ui.unit:SetText("")
  ui.spread:SetText(ranking and "one build after another" or "on your stats and gear")
  ui.ring:Set({})
  ui.detail:SetText(ranking and "Each build is simulated in turn."
    or "Each build with its own standard talents and rotation, on your stats and gear.")
  ui.notes:SetText("")
  HideStats()
end

local function ShowResult(result)
  local build = CurrentBuild()
  local unit = NS.Unit(build)
  ui.card2:Show()
  ui.head2:SetText("What each stat is worth")
  local spell_header = build and build.role == "healer" and "Healing by spell" or "Damage by spell"
  if not result then
    ui.dps:SetText("Ready")
    ui.unit:SetText("")
    ui.spread:SetText("press Run to simulate")
    ui.ring:Set({})
    ui.detail:SetText("Press Run to simulate your character in this spec.")
    ui.notes:SetText("")
    ShowRows({}, spell_header, PlaceCards(6, 2))
    ui.empty:SetText((build and build.role == "healer") and "Where the healing comes from shows here after a run."
      or "Where the damage comes from shows here after a run.")
    HideStats()
    ui.empty2:Show()
    return
  end
  ui.dps:SetText(string.format("%.0f", result.dps))
  ui.unit:SetText(unit)
  local more = ""
  local m = result.measures
  if m and build and build.role == "tank" then
    more = string.format(" Damage dealt %.0f, taken %.0f per second.", m.dps or 0, m.dtps or 0)
  elseif build and build.role == "healer" then
    more = " Overhealing is left out."
  end
  ui.detail:SetText(string.format("Give or take %.1f. %d fights of about %s minutes on one raid boss.%s",
    (result.err or 0) * 2, result.fights or 0,
    ((build and build.role == "healer") or result.fight_seconds ~= 120) and "three" or "two", more))
  ui.spread:SetText(string.format("give or take %.0f", (result.err or 0) * 2))
  -- gear picks that were simulated: the big number is the result with them on
  local set = NS.Armory and NS.Armory.Shown and NS.Armory.Shown(build)
  if set then
    ui.dps:SetText(string.format("%.0f", (set.base or result.dps) + set.value))
    ui.detail:SetText(string.format("With your %s: %+.1f %s against what you wear (%.0f). Give or take %.1f.",
      set.count == 1 and "gear pick" or (set.count .. " gear picks"), set.value, unit, set.base or result.dps, set.err * 2))
    ui.spread:SetText(string.format("%s: %+.0f", set.count == 1 and "with your gear pick" or ("with " .. set.count .. " gear picks"), set.value))
  end
  ui.notes:SetText(Notes(result, build))
  local rows = {}
  local first = result.spells and result.spells[1]
  for i, s in ipairs(result.spells or {}) do
    local name, icon = SpellLabel(s)
    rows[i] = { name = name, icon = icon, share = s.share / math.max(first.share, 0.0001), value = string.format("%.1f%%", s.share * 100) }
  end
  -- the ring: the largest six as arcs of their own, the rest as one
  local arcs, rest = {}, 0
  for i, sp in ipairs(result.spells or {}) do
    if i <= #W.RANKS then arcs[i] = { share = sp.share, color = W.RANKS[i] } else rest = rest + sp.share end
  end
  if rest > 0 then arcs[#arcs + 1] = { share = rest, color = W.REST } end
  ui.ring:Set(arcs)
  local tank = build and build.role == "tank"
  local weights = result.weights or {}
  ShowRows(rows, spell_header, PlaceCards(#weights, #rows))
  ui.empty2:SetShown(#weights == 0)
  local listed = NS.Stats.List(build)
  local top, top_name = 0, nil
  for _, w in ipairs(weights) do
    if w.key == "SpellDamage" or w.key == "HealingPower" then top, top_name = w.value, w.label:lower() end
  end
  if top == 0 then
    for _, w in ipairs(weights) do
      if w.key == "AttackPower" then top, top_name = w.value, "attack power" end
    end
  end
  for i, row in ipairs(ui.stats) do
    local w = weights[i]
    if w then
      row.name:SetText(w.label)
      local color = w.value > w.err * 2 and W.GOOD or C.sub
      row.value:SetTextColor(color[1], color[2], color[3])
      -- a value smaller than the run's own noise is not a gain or a loss: say so instead of a number
      local unclear = math.abs(w.value) <= w.err * 2
      row.value:SetText(unclear and "no clear gain" or string.format("%+.2f %s per %s", w.value, unit, w.unit))
      if tank and w.dtps and listed[i] and listed[i].key == w.key and listed[i].defense then
        -- a defensive stat: what counts is the damage it takes off the boss's swings
        local c = w.dtps < 0 and W.GOOD or C.sub
        row.value:SetTextColor(c[1], c[2], c[3])
        row.value:SetText(string.format("%+.2f damage taken per %s", w.dtps, w.unit))
        row.ratio:SetText("")
      elseif tank and w.dtps then
        row.ratio:SetText(string.format("%+.2f damage taken", w.dtps))
      elseif unclear then
        row.ratio:SetText("")
      elseif top > 0 and w.label:lower() ~= top_name then
        row.ratio:SetText(string.format(w.unit == "point" and "%.2f %s" or "%.0f %s", w.value / top, top_name))
      else
        row.ratio:SetText("")
      end
      row:Show()
    else
      row:Hide()
    end
  end
end

-- The talent tree most of your points are in (1 to 3), looked up again when the window opens or
-- the talents change.
local my_spec, my_spec_known
local function MySpec()
  if not my_spec_known then
    my_spec_known = true
    my_spec = nil
    for _, b in ipairs(NS.Builds) do
      if b.class == player_class then
        my_spec = NS.Talents.MainTree(b.id)
        break
      end
    end
  end
  return my_spec
end
local function ForgetSpec() my_spec_known = false end

-- The spec buttons: only the spec your talents are in (two where one tree has two builds, such as
-- Feral cat and bear); every build of your class while the talents cannot tell.
local function Layout()
  local tree = MySpec()
  local any = false
  for _, b in ipairs(ui.builds) do
    if Own(b.build) and b.build.tree == tree then any = true end
  end
  local shown = {}
  for _, b in ipairs(ui.builds) do
    if Own(b.build) and (not any or b.build.tree == tree) then shown[#shown + 1] = b else b:Hide() end
  end
  -- a character of a class with no build yet would see nothing: then every build is listed
  if #shown == 0 then
    for _, b in ipairs(ui.builds) do shown[#shown + 1] = b end
  end
  local count = math.min(4, #shown)
  local width = math.min(150, (MAIN_W - 44 - (count - 1) * 6) / math.max(1, count))
  for i, b in ipairs(shown) do
    b:SetSize(width, 30)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", MAIN_X + (i - 1) * (width + 6), -20)
    b:SetShown(i <= 4)
  end
  -- one spec needs no button: its name stands alone
  local single = #shown == 1
  if single then shown[1]:Hide() end
  ui.spec:SetShown(single)
  ui.class:SetShown(single)
end

function Refresh(status)
  if not ui then return end
  -- the chosen build follows your spec, unless a run is going
  local tree = MySpec()
  local now = CurrentBuild()
  if tree and not NS.Runner.Job() and not (Own(now) and now.tree == tree) then
    for _, b in ipairs(NS.Builds) do
      if b.class == player_class and b.tree == tree then
        db.build = b.id
        break
      end
    end
  end
  local build = CurrentBuild()
  for _, b in ipairs(ui.builds) do
    b.chosen = b.build.id == db.build
    b:Paint()
  end
  ui.spec:SetText(build and build.name or "")
  ui.class:SetText(build and (NS.ClassNames[build.class] or "") or "")
  Layout()
  local own = Own(build)
  for id, row in pairs(ui.raid) do
    row.check:SetOn(db.raid[id])
    -- how many of the group are left out or changed, and the button that opens their list
    local left_out, members = 0, build and NS.Raid.Members(build.id, id) or {}
    local added = 0
    for _, m in ipairs(members) do
      if m.extra then
        if db.raid_extra[m.key] then added = added + 1 end
      elseif db.raid_off[m.key] then
        left_out = left_out + 1
      end
    end
    local changed = 0
    if id == "consumables" then
      for _ in pairs(db.raid_choice) do changed = changed + 1 end
    end
    local standard = 0
    for _, m in ipairs(members) do if not m.extra then standard = standard + 1 end end
    local sub = (standard - left_out + added) .. " on"
    -- the box is narrow: a group that differs from the standard set shows its count in the
    -- accent colour, and the Choose panel says what differs
    local differs = changed > 0 or left_out > 0 or added > 0
    row.sub:SetTextColor(unpack((differs and db.raid[id]) and C.accent or C.sub))
    row.sub:SetText(db.raid[id] and sub or "off")
    row.choose:Enable2(db.raid[id] and #members > 0)
    row.choose:Paint()
  end
  local healer = build and build.role == "healer"
  ui.length.pick:SetLabel((healer or db.fight_seconds ~= 120) and "3 minutes" or "2 minutes")
  ui.length.pick:Enable2(not healer)
  ui.gear.kind = ui.drawer.mode == "gear" and "main" or "field"
  ui.history.kind = ui.drawer.mode == "history" and "main" or "field"
  ui.rank.kind = ui.drawer.mode == "raid" and "main" or "field"
  ui.history:Paint()
  ui.gear:Paint()
  ui.rank:Enable2(own and not NS.Runner.Job())
  ui.rank:Paint()
  -- the box holds the short of it, its tooltip the whole
  local lines, whole = {}, {}
  local character = UsesMyStats(build) and NS.Character(build) or nil
  if character and character.built then
    lines[#lines + 1] = "Built from your gear and enchants"
    lines[#lines + 1] = "Buffs on you are not counted"
    whole[#whole + 1] = "Your character is built from the gear and enchants you wear and from your talents. "
      .. "Buffs that are on you now play no part: only the raid buffs, consumables and debuffs chosen in this window count. "
      .. "Your race's own small stat differences are not counted yet. Type /fsim buffs to read your character sheet instead, buffs and all."
    if (character.unread or 0) > 0 then
      lines[#lines + 1] = character.unread .. " worn piece" .. (character.unread == 1 and "" or "s") .. " could not be read"
      whole[#whole + 1] = character.unread .. " of the pieces you wear gave no stats when asked (the game had not loaded them yet). Open the window again in a moment."
    end
  elseif UsesMyStats(build) then
    local all = NS.Stats.Describe(NS.Stats.Read(), build)
    whole[#whole + 1] = all .. "."
    local short, parts = all, 0
    for at in all:gmatch("(), ") do
      parts = parts + 1
      if parts == 3 then short = all:sub(1, at - 1) break end
    end
    lines[#lines + 1] = short
  elseif build then
    lines[#lines + 1] = "The standard level 60 character of this build, because it is not your class."
    whole[#whole + 1] = lines[#lines]
  end
  if UsesMyTalents(build) then
    local plan, why = NS.Talents.Plan(build.id, NS.Talents.Read())
    if plan then
      lines[#lines + 1] = plan.same and "Your talents are the standard ones" or "Your own talents are counted"
      whole[#whole + 1] = plan.same and "Your talents are this build's standard ones."
        or (#plan.keys .. " of your talents differ from the standard ones and are counted.")
    else
      lines[#lines + 1] = "Standard talents (yours could not be read)"
      whole[#whole + 1] = "Standard talents are used: " .. (why or "yours could not be read") .. "."
    end
  end
  if UsesMyStats(build) and NS.Raid.Others and not (character and character.built) then
    local others = NS.Raid.Others(build.id, NS.Raid.Mine())
    if #others > 0 then
      local few = {}
      for i = 1, math.min(2, #others) do few[i] = others[i] end
      lines[#lines + 1] = "Buffs on you are counted: " .. table.concat(few, ", ")
        .. (#others > 2 and (" and " .. (#others - 2) .. " more") or "")
      whole[#whole + 1] = "These buffs are on you now, so they are in your character's numbers and in the result: "
        .. table.concat(others, ", ") .. ". For your result without them, take them off (or wait until they end) and run again."
    end
  end
  ui.sheet:SetText(table.concat(lines, "\n"))
  ui.sheet_whole = table.concat(whole, "\n\n")
  local job = NS.Runner.Job()
  if job then
    ui.run:SetLabel("Stop")
    ui.bar:SetWidth(math.max(4, SIDE_IN * job.done / math.max(1, job.total)))
    ui.bar:Show()
    if job.waiting then
      ui.status:SetText("Paused while you are in combat.")
    elseif ranking then
      ui.status:SetText(string.format("Ranking, build %d of %d: %d of %d fights", #ranking.rows + 1,
        #ranking.rows + #ranking.queue + 1, job.done, job.total))
    else
      ui.status:SetText(string.format("Simulating: %d of %d fights", job.done, job.total))
    end
    if view == "rank" then
      ShowRanking()
    elseif job.dps and not job.variants then
      ui.dps:SetText(string.format("%.0f", job.dps))
      ui.unit:SetText(NS.Unit(build))
    end
  else
    ui.run:SetLabel("Run")
    ui.bar:Hide()
    if status then ui.status:SetText(status) end
    if view == "rank" and (db.ranking or ranking) then ShowRanking() else ShowResult(build and db.results[build.id]) end
  end
  if ui.drawer.mode == "pick" and pick.group then ShowPick(pick.group) end
  if NS.Armory then NS.Armory.Refresh() end
  if ui.drawer.mode == "history" then NS.History.Refresh() end
  if ui.drawer.mode == "raid" then NS.Raids.Refresh() end
end
-- An error while the window is drawn would leave it half drawn with nothing said (the game hides
-- addon errors unless asked): it is caught and shown in the chat window, once per message.
local raw_refresh, told = Refresh, {}
Refresh = function(status)
  local ok, err = xpcall(function() return raw_refresh(status) end, function(e)
    return tostring(e) .. " | " .. tostring(debugstack and debugstack(2, 3, 0) or ""):gsub("\n", " / ")
  end)
  if not ok and not told[err] then
    told[err] = true
    Print("the window hit an error while drawing. Please send me this line: " .. tostring(err):sub(1, 400))
  end
end
NS.Refresh = Refresh

local function Done(job)
  if job.error then
    Print("the simulation stopped on an error: " .. job.error)
    Refresh("Stopped on an error. See the chat window.")
    return
  end
  local weights = {}
  for _, w in ipairs(job.weights) do weights[#weights + 1] = w end
  local build = NS.FindBuild(job.build)
  local talents
  if job.talents then
    talents = NS.Talents.Describe(job.talent_report, job.talents)
  elseif job.talent_problem then
    talents = "standard ones, because " .. job.talent_problem
  end
  db.results[job.build] = {
    dps = job.dps, err = job.err, fights = job.fights, spells = job.spells, weights = weights,
    measures = job.measures, fight_seconds = job.fight_seconds,
    mine = job.sheet ~= nil, sheet = job.sheet, seconds = job.elapsed, cpu = job.cpu,
    gear = job.gear and NS.Worn.Describe(job.gear) or nil, effects = job.effects or {},
    talents = talents, raid = NS.Raid.Describe(job.raid_report, job.sheet ~= nil),
  }
  if #(job.unbound or {}) > 0 then
    Print("some effects of this character are not simulated yet: " .. table.concat(job.unbound, ", ") .. ".")
  end
  -- a run with another setup than the standard one says so, to tell the lines of the history apart
  local changed = 0
  for _, t in ipairs({ db.raid_off, db.raid_extra, db.raid_choice }) do
    for _ in pairs(t or {}) do changed = changed + 1 end
  end
  for _, g in ipairs(NS.Raid.Groups) do
    if db.raid[g.id] == false then changed = changed + 1 end
  end
  local label = "What you wear"
  if changed > 0 then label = label .. string.format(", %d setup change%s", changed, changed == 1 and "" or "s") end
  if (job.fight_seconds or 180) == 120 then label = label .. ", 2 minutes" end
  NS.History.Add(job.build, { label = label, value = job.dps, err = job.err, kind = "run",
    detail = (talents and ("Talents: " .. talents .. ". ") or "") .. "Raid: " .. tostring(db.results[job.build].raid) .. "." })
  view = "result"
  Refresh(string.format("Done in %.0f seconds (%.1f ms per fight).", job.elapsed, job.cpu / math.max(1, job.done)))
  if NS.SheetRefresh then NS.SheetRefresh() end
end

local function Run()
  if NS.Runner.Job() then
    NS.Runner.Stop()
    ranking = nil
    Refresh("Stopped.")
    return
  end
  local build = CurrentBuild()
  if not build then return end
  local opts = NS.RunOptions(build)
  opts.weights, opts.measure_gear = true, true
  opts.on_update, opts.on_done = function() Refresh() end, Done
  local job, problem = NS.Runner.Start(opts)
  if not job then
    ui.status:SetText(problem)
    return
  end
  job.talent_problem = opts.talent_problem
  view = "result"
  for _, row in ipairs(ui.spells) do row:Hide() end
  for _, row in ipairs(ui.stats) do row:Hide() end
  ui.detail:SetText("")
  ui.notes:SetText("")
  Refresh()
end
NS.Run = Run

-- Every damage build of your class in turn, each with its own standard talents, on your gear.
local function RankNext()
  local build = table.remove(ranking.queue, 1)
  if not build then
    table.sort(ranking.rows, function(a, b) return a.dps > b.dps end)
    db.ranking = { rows = ranking.rows, class = player_class }
    ranking = nil
    view = "rank"
    Refresh("Ranking done.")
    local best = db.ranking.rows[1]
    local b = best and NS.FindBuild(best.build)
    if b then Print(string.format("on your gear, %s comes out on top with %.0f DPS.", b.name, best.dps)) end
    return
  end
  local opts = NS.RunOptions(build, true)
  opts.weights, opts.measure_gear = false, false
  opts.on_update = function() Refresh() end
  opts.on_done = function(job)
    if not ranking then return end
    if job.error then
      Print("the ranking stopped on an error in " .. build.name .. ": " .. job.error)
      ranking = nil
      Refresh("Stopped on an error. See the chat window.")
      return
    end
    ranking.rows[#ranking.rows + 1] = { build = build.id, dps = job.dps, err = job.err }
    RankNext()
  end
  local job, problem = NS.Runner.Start(opts)
  if not job then
    Print(problem)
    ranking = nil
  end
  Refresh()
end

local function Rank()
  if NS.Runner.Job() then return end
  local queue = {}
  for _, b in ipairs(NS.Builds) do
    if Own(b) and (b.role or "damage") == "damage" then queue[#queue + 1] = b end
  end
  if #queue == 0 then return end
  ranking = { queue = queue, rows = {} }
  view = "rank"
  RankNext()
end
NS.Rank = Rank

-- The lists in the panel -------------------------------------------------------------------
-- One group's buffs, each with a tick box: unticked ones are left out of the fight. For the
-- consumables each kind names what is used, and Change lists the others of that kind.
local function PickRows(group, build)
  local rows = {}
  local members = build and NS.Raid.Members(build.id, group) or {}
  local kinds, named, kind_of = {}, {}, {}
  if group == "consumables" and build then
    kinds, named = NS.Raid.Kinds(build.id)
    for _, k in ipairs(kinds) do kind_of[k.key] = k end
  end
  local choice = db.raid_choice
  local title, hint
  if pick.kind and kind_of[pick.kind] then
    local kind = kind_of[pick.kind]
    title, hint = kind.label, "Click the one to use in the fight."
    local now = choice[kind.key] or kind.standard or 0
    rows[#rows + 1] = { text = "None", option = 0, on = now == 0 }
    for _, o in ipairs(kind.options) do
      rows[#rows + 1] = { text = o.name, note = (o.id == kind.standard and "standard" or "")
        .. ((o.id == kind.standard and o.note and o.note ~= "") and "  ·  " or "") .. (o.note or ""), option = o.id, on = now == o.id }
    end
  else
    pick.kind = false
    local seen = {}
    local seen_key = {}
    for _, m in ipairs(members) do seen_key[m.key] = true end
    for _, m in ipairs(members) do
      seen[m.key] = true
      local kind = kind_of[m.key]
      local row = { text = m.label, key = m.key, kind = kind, on = not db.raid_off[m.key] and not (kind and choice[m.key] == 0) }
      if m.extra then
        -- outside the build's standard set: off until ticked
        row.added, row.on, row.note = true, db.raid_extra[m.key] == true, "not in the standard set"
      elseif kind then
        row.text, row.note = NS.Raid.ChoiceName(build.id, m.key, choice) or "None", kind.label
        row.changed = choice[m.key] ~= nil
      elseif named and named[m.key] then
        row.text, row.note = named[m.key], m.label
      end
      -- Expose Armor and Sunder Armor are the same kind of debuff: only the stronger one counts
      if m.key == "exposeArmor" and seen_key.sunderArmor then
        row.note = "takes the place of Sunder Armor"
      elseif m.key == "sunderArmor" and seen_key.exposeArmor then
        row.note = "counts only while Expose Armor is off"
      elseif m.key == "goblinSapper" and NS.Raid.Engineer() == false then
        row.on, row.note = false, "needs Engineering, which you do not have"
      end
      rows[#rows + 1] = row
    end
    for _, kind in ipairs(kinds) do
      if not seen[kind.key] then
        local name = (choice[kind.key] or 0) ~= 0 and NS.Raid.ChoiceName(build.id, kind.key, choice) or nil
        rows[#rows + 1] = { text = name or "None", note = kind.label, key = kind.key, kind = kind, extra = true, on = name ~= nil, changed = name ~= nil }
      end
    end
    for _, g in ipairs(NS.Raid.Groups) do if g.id == group then title = g.label end end
    hint = group == "consumables" and "Ticked ones count in the fight. Change picks which flask, food, elixir or potion it is."
      or "Ticked ones count in the fight. Untick one to leave it out."
  end
  return rows, title or "", hint or ""
end

function ShowPick(group)
  local p = ui.drawer.pick
  local build = CurrentBuild()
  if pick.group ~= group then pick.kind = false end
  pick.group = group
  local rows, title, hint = PickRows(group, build)
  ui.drawer.title:SetText(title)
  p.hint:SetText(hint)
  -- a list longer than the panel scrolls; a list just opened starts where its ticked choice is
  local view = group .. "/" .. tostring(pick.kind)
  if pick.view ~= view then
    pick.view, pick.offset = view, 0
    if pick.kind then
      for i, r in ipairs(rows) do
        if r.on and i > PICK_ROWS then pick.offset = i - PICK_ROWS end
      end
    end
  end
  pick.offset = math.max(0, math.min(pick.offset or 0, #rows - PICK_ROWS))
  pick.total = #rows
  p.scroll:Set(pick.offset, PICK_ROWS, #rows)
  for i, line in ipairs(p.rows) do
    local r = rows[pick.offset + i]
    line.row = r or false
    if r then
      line.check:SetLabel(r.text)
      line.check:SetOn(r.on)
      line.note:SetText(r.note or "")
      line.note:SetTextColor(unpack(r.changed and C.accent or C.sub))
      line.change:SetShown(r.kind ~= nil)
      line:Show()
    else
      line:Hide()
    end
  end
  p.back:SetShown(pick.kind and true or false)
  p.all:SetShown(not pick.kind)
  p.none:SetShown(not pick.kind)
  p.standard:SetShown(not pick.kind and group == "consumables" and next(db.raid_choice) ~= nil)
end
NS.ShowPick = function(group) OpenDrawer("pick", group) return ui.drawer.pick end

local function PickClicked(line)
  local r = line.row
  if not r then return end
  local on = line.check.on
  if r.option then
    -- one of a kind's options: it becomes the choice, and the list of kinds comes back
    local build = CurrentBuild()
    for _, k in ipairs(build and NS.Raid.Kinds(build.id) or {}) do
      if k.key == pick.kind then
        db.raid_choice[k.key] = (r.option ~= (k.standard or 0)) and r.option or nil
        db.raid_off[k.key] = nil
      end
    end
    pick.kind = false
  elseif r.added then
    db.raid_extra[r.key] = on or nil
  elseif r.extra then
    -- a kind the standard set leaves empty: ticking opens its options, unticking empties it
    if on then pick.kind = r.key else db.raid_choice[r.key] = nil end
  elseif r.key then
    db.raid_off[r.key] = not on or nil
    if r.kind and db.raid_choice[r.key] == 0 then db.raid_choice[r.key] = nil end
  end
  Refresh()
end

local function BuildPick(parent, width)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints()
  p.hint = W.Text(p, 11, C.sub)
  p.hint:SetPoint("TOPLEFT", 0, -50)
  p.hint:SetWidth(width)
  p.rows = {}
  for i = 1, PICK_ROWS do
    local line = CreateFrame("Frame", nil, p)
    line:SetSize(width, PICK_H)
    line:SetPoint("TOPLEFT", 0, -84 - (i - 1) * PICK_H)
    line.check = W.Check(line, "", 250, function() PickClicked(line) end)
    line.check:SetPoint("LEFT")
    line.note = W.Text(line, 11, C.sub)
    line.note:SetPoint("LEFT", 256, 0)
    line.note:SetWidth(width - 256 - 82)
    line.note:SetWordWrap(false)
    line.change = W.Button(line, "Change", 62, "plain", function()
      if line.row and line.row.kind then
        pick.kind = line.row.key
        Refresh()
      end
    end)
    line.change:SetHeight(20)
    line.change:SetPoint("RIGHT", -12, 0)
    W.SetFont(line.change.label, 11, true)
    line:Hide()
    p.rows[i] = line
  end
  local function scroll_to(at)
    pick.offset = math.max(0, math.min(at, (pick.total or 0) - PICK_ROWS))
    if pick.group then ShowPick(pick.group) end
  end
  p.scroll = W.ScrollBar(p, PICK_ROWS * PICK_H, scroll_to)
  p.scroll:SetPoint("TOPRIGHT", 2, -84)
  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(_, delta) scroll_to((pick.offset or 0) - delta * 3) end)
  local function all(off)
    local b = CurrentBuild()
    for _, m in ipairs(b and NS.Raid.Members(b.id, pick.group) or {}) do
      -- "Tick all" is the standard set; the ones outside it stay as they are, "Untick all" drops them too
      if not m.extra then db.raid_off[m.key] = off elseif off then db.raid_extra[m.key] = nil end
    end
    Refresh()
  end
  p.all = W.Button(p, "Tick all", 100, "plain", function() all(nil) end)
  p.all:SetPoint("BOTTOMLEFT", 0, 0)
  p.none = W.Button(p, "Untick all", 100, "plain", function() all(true) end)
  p.none:SetPoint("LEFT", p.all, "RIGHT", 6, 0)
  p.standard = W.Button(p, "Back to the standard ones", 190, "quiet", function()
    for k in pairs(db.raid_choice) do db.raid_choice[k] = nil end
    Refresh()
  end)
  p.standard:SetPoint("BOTTOMRIGHT", 0, 0)
  p.back = W.Button(p, "Back", 100, "plain", function()
    pick.kind = false
    Refresh()
  end)
  p.back:SetPoint("BOTTOMLEFT", 0, 0)
  p.import = W.Button(p, "From WoWSims", 120, "quiet", function() OpenDrawer("import") end)
  p.import:SetPoint("TOPRIGHT", -30, 6)
  W.Tip(p.import, "Setup from WoWSims", "Paste a WoWSims export to take its raid buffs, boss debuffs, consumables and fight length.")
  return p
end

-- The panel that slides out of the right edge ------------------------------------------------
-- mode: "gear" or "pick" (with the group); the same call again closes it.
function OpenDrawer(mode, group)
  local d = ui.drawer
  local same = d.mode == mode and (mode ~= "pick" or pick.group == group)
  if same and d.target == 1 then mode = nil end
  if mode then
    d.mode, d.target = mode, 1
    W.RetouchSoon()
    d.gear:SetShown(mode == "gear")
    d.pick:SetShown(mode == "pick")
    d.history:SetShown(mode == "history")
    d.import:SetShown(mode == "import")
    d.raid:SetShown(mode == "raid")
    if mode == "pick" then
      pick.kind = pick.group == group and pick.kind or false
      pick.group = group
    else
      d.title:SetText((mode == "history" and "History") or (mode == "import" and "Setup from WoWSims")
        or (mode == "raid" and "Raid upgrades") or "Gear")
    end
    -- room on the screen: the window moves left by what the panel would stick out
    local right, screen = ui:GetRight(), UIParent:GetWidth()
    if right and screen and right + DRAWER_W - TUCK > screen then
      local left, top = ui:GetLeft(), ui:GetTop()
      ui:ClearAllPoints()
      ui:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", math.max(0, left - (right + DRAWER_W - TUCK - screen)), top)
    end
    d:Show()
  else
    d.target = 0
  end
  d:SetScript("OnUpdate", d.Slide)
  Refresh()
end
NS.OpenDrawer = function(mode, group) OpenDrawer(mode, group) end
NS.DrawerMode = function() return ui and ui.drawer.target == 1 and ui.drawer.mode or nil end

-- The panel that takes a WoWSims export: paste, press the button, read what was taken.
local function BuildImport(parent, width)
  local p = CreateFrame("Frame", nil, parent)
  p:SetAllPoints()
  p.hint = W.Text(p, 12, C.sub)
  p.hint:SetPoint("TOPLEFT", 0, -44)
  p.hint:SetWidth(width)
  p.hint:SetJustifyH("LEFT")
  p.hint:SetText("In WoWSims, press Export and choose JSON, copy all of it, click the box below and press Ctrl + V. "
    .. "Forever-Sim takes the raid buffs, boss debuffs, consumables and fight length from it. "
    .. "Your gear, talents and stats are still read from your character.")
  p.box = W.Field(p, width, 12)
  p.box:SetPoint("TOPLEFT", 0, -124)
  p.box:SetMaxLetters(0)
  p.count = W.Text(p, 11, C.sub)
  p.count:SetPoint("TOPLEFT", p.box, "BOTTOMLEFT", 2, -6)
  p.box:SetScript("OnTextChanged", function(self)
    local n = #(self:GetText() or "")
    p.count:SetText(n == 0 and "Nothing pasted yet." or (n .. " characters pasted."))
  end)
  p.count:SetText("Nothing pasted yet.")
  p.result = W.Text(p, 13, C.text)
  p.result:SetPoint("TOPLEFT", 0, -236)
  p.result:SetWidth(width)
  p.result:SetJustifyH("LEFT")
  p.use = W.Button(p, "Use this setup", 150, "main", function()
    local b = CurrentBuild()
    if not b then return end
    local lines, why = NS.Import.Apply(p.box:GetText(), b, db)
    if lines then
      db.raid.buffs, db.raid.debuffs, db.raid.consumables = true, true, true
      p.result:SetTextColor(unpack(C.text))
      p.result:SetText(table.concat(lines, "\n\n") .. "\n\nPress Run to simulate with it.")
      p.box:SetText("")
      p.box:ClearFocus()
    else
      p.result:SetTextColor(1, 0.55, 0.45)
      p.result:SetText(why)
    end
    Refresh()
  end)
  p.use:SetPoint("TOPLEFT", 0, -184)
  p.reset = W.Button(p, "Back to the standard setup", 200, "quiet", function()
    db.raid_off, db.raid_extra, db.raid_choice, db.fight_seconds = {}, {}, {}, nil
    p.result:SetTextColor(unpack(C.text))
    p.result:SetText("The standard setup is back: every choice of the three boxes and a 3 minute fight.")
    Refresh()
  end)
  p.reset:SetPoint("LEFT", p.use, "RIGHT", 10, 0)
  return p
end

local function BuildDrawer()
  local d = CreateFrame("Frame", nil, ui)
  d:SetSize(DRAWER_W, WIN_H - 24)
  d:SetFrameLevel(math.max(1, ui.main:GetFrameLevel() - 8))
  d:EnableMouse(true)
  W.Shape(d, "Shadow", { 0, 0, 0 }, 0.5, 32, "BACKGROUND", 16)
  W.Shape(d, "Round", C.side, 1, 14, "BORDER")
  d.at, d.target, d.mode = 0, 0, false
  d.inner = CreateFrame("Frame", nil, d)
  d.inner:SetPoint("TOPLEFT", TUCK + 18, -18)
  d.inner:SetPoint("BOTTOMRIGHT", -18, 18)
  d.title = W.Text(d.inner, 22, C.text, "head")
  d.title:SetPoint("TOPLEFT", 0, -2)
  d.close = W.IconButton(d.inner, "Close", 26, "Close this panel", function() OpenDrawer(d.mode, pick.group) end)
  d.close:SetPoint("TOPRIGHT", 4, 4)
  local width = DRAWER_W - TUCK - 36
  d.pick = BuildPick(d.inner, width)
  d.gear = NS.Armory.Build(d.inner, width, WIN_H - 24 - 36)
  d.history = NS.History.Build(d.inner, width, WIN_H - 24 - 36)
  d.history:Hide()
  d.import = BuildImport(d.inner, width)
  d.import:Hide()
  d.raid = NS.Raids.Build(d.inner, width, WIN_H - 24 - 36)
  d.raid:Hide()
  -- it comes out from under the window, quickly at first and then slowing
  local function place(self)
    local e = 1 - (1 - self.at) * (1 - self.at)
    self:ClearAllPoints()
    self:SetPoint("LEFT", ui, "RIGHT", -DRAWER_W + (DRAWER_W - TUCK) * e, 0)
    self.inner:SetAlpha(math.max(0, self.at * 1.6 - 0.6))
  end
  function d.Slide(self, elapsed)
    local step = (elapsed or 0.016) / 0.22
    if self.target > self.at then self.at = math.min(1, self.at + step) else self.at = math.max(0, self.at - step) end
    place(self)
    if self.at == self.target then
      self:SetScript("OnUpdate", nil)
      if self.target == 0 then
        self:Hide()
        self.mode = false
        Refresh()
      end
    end
  end
  place(d)
  d:Hide()
  return d
end

-- The window -----------------------------------------------------------------------------
local VEIL = { 0.133, 0.106, 0.259 }
local LONG_UNIT = { DPS = "damage per second", TPS = "threat per second", HPS = "healing per second" }

-- The ring: a dark disc, the arcs of where the damage comes from, and the painted rim on top.
-- An arc is a chain of round dots, so it needs no drawing the game cannot do.
local function BuildRing(side)
  local ring = CreateFrame("Frame", nil, side)
  ring:SetSize(274, 274)
  ring:SetPoint("TOPLEFT", 8, -150)
  ring:EnableMouse(true)
  local disc = ring:CreateTexture(nil, "BACKGROUND")
  disc:SetTexture(W.MEDIA .. "Disc")
  disc:SetSize(246, 246)
  disc:SetPoint("CENTER")
  disc:SetVertexColor(C.card[1], C.card[2], C.card[3], 0.88)
  ring.dots = {}
  for i = 1, RING_DOTS do
    local angle = (i - 0.5) / RING_DOTS * 2 * math.pi   -- from 12 o'clock, clockwise
    local t = ring:CreateTexture(nil, "ARTWORK")
    t:SetTexture(W.MEDIA .. "Dot")
    t:SetSize(13, 13)
    t:SetPoint("CENTER", ring, "CENTER", math.sin(angle) * 103.5, math.cos(angle) * 103.5)
    t:Hide()
    ring.dots[i] = t
  end
  local rim = ring:CreateTexture(nil, "OVERLAY")
  rim:SetTexture(W.MEDIA .. "RingFrame")
  rim:SetSize(241, 241)
  rim:SetPoint("CENTER")
  -- arcs = { { share = 0.47, color = { r, g, b } }, ... }, largest first
  function ring:Set(arcs)
    local plan, at = {}, 0
    for _, arc in ipairs(arcs) do
      local first = math.floor(at + 0.5) + 1
      at = at + math.max(0, arc.share) * RING_DOTS
      local last = math.min(RING_DOTS, math.floor(at + 0.5))
      -- the last dots of an arc are left out: that is the gap to the next one
      local gap = (last - first >= 8) and 4 or (last - first >= 4) and 3 or 0
      for i = first, last - gap do plan[i] = arc.color end
    end
    for i, t in ipairs(self.dots) do
      local c = plan[i]
      if c then t:SetVertexColor(c[1], c[2], c[3], 1) end
      t:SetShown(c ~= nil)
    end
  end
  return ring
end

local function BuildSide(side)
  -- the painting, cut to the window's rounded corners where the game can do that
  local mask
  if side.CreateMaskTexture then
    mask = side:CreateMaskTexture()
    mask:SetTexture(W.MEDIA .. "PanelMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(side)
  end
  local function cut(t) if mask and t.AddMaskTexture then t:AddMaskTexture(mask) end return t end
  local art = cut(side:CreateTexture(nil, "BACKGROUND"))
  art:SetTexture(W.MEDIA .. "Grove")
  art:SetAllPoints(side)
  -- a veil over it, so that the words at the top and the button at the bottom read well
  local function veil(from, to, top_alpha, bottom_alpha)
    local t = cut(side:CreateTexture(nil, "BORDER"))
    t:SetPoint("TOPLEFT", 0, -from * WIN_H)
    t:SetPoint("BOTTOMRIGHT", side, "TOPRIGHT", 0, -to * WIN_H)
    local faded = false
    if t.SetGradient and CreateColor then
      t:SetColorTexture(1, 1, 1, 1)
      faded = pcall(t.SetGradient, t, "VERTICAL", CreateColor(VEIL[1], VEIL[2], VEIL[3], bottom_alpha),
        CreateColor(VEIL[1], VEIL[2], VEIL[3], top_alpha))
    end
    if not faded then t:SetColorTexture(VEIL[1], VEIL[2], VEIL[3], (top_alpha + bottom_alpha) / 2) end
  end
  veil(0, 0.28, 0.90, 0.60)
  veil(0.28, 0.45, 0.60, 0)
  veil(0.74, 1, 0, 0.80)

  local brand = side:CreateTexture(nil, "ARTWORK")
  brand:SetTexture(W.MEDIA .. "Wordmark")
  brand:SetSize(208, 31)
  brand:SetPoint("CENTER", side, "TOP", 0, -73)
  local version = W.Text(side, 11, C.sub)
  version:SetPoint("TOP", brand, "BOTTOM", 0, -6)
  local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  version:SetText(meta and meta(ADDON, "Version") or "")

  -- the result, in the ring
  local ring = BuildRing(side)
  ui.ring = ring
  local number = W.Text(ring, 60, C.text, "head")
  number:SetPoint("CENTER", 0, 22)
  number:SetJustifyH("CENTER")
  -- the big number: smaller letters when there are more of them
  ui.dps = { text = number, SetText = function(self, value)
    value = tostring(value or "")
    local size = (#value <= 3 and 60) or (#value == 4 and 48) or (#value == 5 and 40) or 30
    W.SetFont(number, size, "head")
    number:SetText(value)
  end }
  local unit = W.Text(ring, 15, C.accent, "head")
  unit:SetPoint("CENTER", 0, -24)
  unit:SetJustifyH("CENTER")
  ui.unit = { text = unit, SetText = function(self, value) unit:SetText(LONG_UNIT[value] or value or "") end }
  ui.spread = W.Text(ring, 13, C.sub)
  ui.spread:SetPoint("CENTER", 0, -48)
  ui.spread:SetJustifyH("CENTER")
  ui.spread:SetWidth(170)
  -- the longer account of a result is on the ring's tooltip
  ui.detail = { text = "", SetText = function(self, value) self.text = value or "" end }
  ui.notes = { text = "", SetText = function(self, value) self.text = value or "" end }
  W.Tip(ring, "This result", function()
    local body = ui.detail.text
    if ui.notes.text ~= "" then body = body .. "\n\n" .. ui.notes.text end
    return body ~= "" and body or nil
  end)

  -- your character
  local box = W.Card(side, C.card, 8)
  box.shape:SetColor(C.card, 0.9)
  box:SetSize(SIDE_IN, 118)
  box:SetPoint("TOPLEFT", 22, -436)
  local head = W.Text(box, 13, C.accent, "head")
  head:SetPoint("TOPLEFT", 12, -9)
  head:SetText("Your character")
  ui.sheet = W.Text(box, 12, C.text)
  ui.sheet:SetPoint("TOPLEFT", 12, -28)
  ui.sheet:SetWidth(SIDE_IN - 24)
  ui.sheet:SetSpacing(2)
  box:EnableMouse(true)
  W.Tip(box, "Your character", function() return ui.sheet_whole end)

  -- progress: one line of words and a thin track that fills
  -- (inside the character box: over the painted background it could not be read)
  ui.status = W.Text(box, 12, C.text)
  ui.status:SetPoint("BOTTOM", box, "BOTTOM", 0, 9)
  ui.status:SetWidth(SIDE_IN - 16)
  ui.status:SetJustifyH("CENTER")
  ui.status:SetWordWrap(false)
  local track = CreateFrame("Frame", nil, side)
  track:SetSize(SIDE_IN, 4)
  track:SetPoint("TOPLEFT", 22, -562)
  ui.bar = CreateFrame("Frame", nil, track)
  ui.bar:SetSize(4, 4)
  ui.bar:SetPoint("LEFT")
  W.Shape(ui.bar, "Round", C.accent, 1, 2)
  ui.bar:Hide()

  -- Run: the painted button
  local run = CreateFrame("Button", nil, side)
  run:SetSize(204, 48)
  run:SetPoint("BOTTOM", 0, 14)
  run.art = run:CreateTexture(nil, "ARTWORK")
  run.art:SetTexture(W.MEDIA .. "RunButton")
  run.art:SetAllPoints(run)
  run.label = W.Text(run, 22, C.text, "head")
  run.label:SetPoint("CENTER", 0, 1)
  run.label:SetText("Run")
  function run:SetLabel(text) self.label:SetText(text) end
  local function paint(self, over) self.art:SetVertexColor(1, 1, 1, over and 1 or 0.9) end
  run:SetScript("OnEnter", function(self) paint(self, true) end)
  run:SetScript("OnLeave", function(self) paint(self, false) end)
  run:SetScript("OnClick", function() NS.Run() end)
  paint(run, false)
  ui.run = run
end

-- A button of the page whose label is in the accent colour and has no box until hovered.
local function Link(parent, label, width, onClick)
  local b = W.Button(parent, label, width, "quiet", onClick)
  local paint = b.Paint
  function b:Paint()
    paint(self)
    self.label:SetTextColor(unpack(C.accent))
  end
  b:Paint()
  return b
end

local function BuildMain(main)
  local x = MAIN_X
  -- your spec: its name alone, or a button per build where there is more than one
  ui.spec = W.Text(main, 25, C.class, "head")
  ui.spec:SetPoint("TOPLEFT", x, -18)
  ui.class = W.Text(main, 25, C.text, "head")
  ui.class:SetPoint("BOTTOMLEFT", ui.spec, "BOTTOMRIGHT", 8, 0)
  ui.builds = {}
  for i, build in ipairs(NS.Builds) do
    local b = W.Button(main, build.name, 96, "field", function()
      if NS.Runner.Job() then return end
      db.build = build.id
      view = "result"
      Refresh("")
      if NS.SheetRefresh then NS.SheetRefresh() end
    end)
    b.build = build
    local paint = b.Paint
    function b:Paint()
      self.kind = self.chosen and "main" or "field"
      paint(self)
    end
    W.Tip(b, build.name .. " " .. (NS.ClassNames[build.class] or build.class), function()
      return (build.note and (build.note .. " ") or "")
        .. string.format("Checked against the reference engine: %+.1f%%.", build.accuracy or 0)
    end)
    b:Hide()
    ui.builds[i] = b
  end
  local close = W.IconButton(main, "Close", 28, "Close", function() ui:Hide() end)
  close:SetPoint("TOPRIGHT", -12, -12)
  local small = W.IconButton(main, "Minus", 28, "Minimize to a small bar", function()
    ui:Hide()
    if ui.mini then ui.mini:Show() end
  end)
  small:SetPoint("RIGHT", close, "LEFT", -4, 0)

  -- the panels that slide out, and the ranking
  ui.gear = W.Button(main, "Gear", 70, "field", function() OpenDrawer("gear") end)
  ui.gear:SetHeight(34)
  ui.gear:SetPoint("TOPLEFT", x, -64)
  W.Tip(ui.gear, "Gear", "Slides out what you wear. Pick other items in as many slots as you like and simulate them "
    .. "together. Shift + right-click on any item simulates it in place of what you wear.")
  ui.history = W.Button(main, "History", 86, "field", function() OpenDrawer("history") end)
  ui.history:SetHeight(34)
  ui.history:SetPoint("LEFT", ui.gear, "RIGHT", 8, 0)
  W.Tip(ui.history, "History",
    "Slides out the list of what you simulated: every run and every set of gear picks, each with its result, to compare them.")
  ui.rank = W.Button(main, "Raid upgrades", 126, "field", function() OpenDrawer("raid") end)
  ui.rank:SetHeight(34)
  ui.rank:SetPoint("LEFT", ui.history, "RIGHT", 8, 0)
  W.Tip(ui.rank, "Raid upgrades",
    "Pick one of the raids. The likeliest of its drops are fought with one at a time, and the five that gain you most are listed.")
  -- how long the boss lives: three minutes as WoWSims has it, or two
  local len = CreateFrame("Frame", nil, main)
  len:SetSize(170, 34)
  len:SetPoint("LEFT", ui.rank, "RIGHT", 10, 0)
  len.label = W.Text(len, 13, C.sub)
  len.label:SetPoint("LEFT", 0, 0)
  len.label:SetText("Fight length")
  len.pick = Link(len, "3 minutes", 78, function()
    db.fight_seconds = db.fight_seconds ~= 120 and 120 or nil
    Refresh()
  end)
  len.pick:SetHeight(26)
  len.pick:SetPoint("LEFT", len.label, "RIGHT", 2, 0)
  W.Tip(len.pick, "Fight length", "Click to switch between a fight of about three minutes and one of about two. "
    .. "A longer fight costs more mana and gives cooldowns less weight. Healing builds always fight three minutes.")
  ui.length = len

  -- the fight setup: three boxes
  ui.raid = {}
  local box_w = (MAIN_W - 18) / 3
  for i, g in ipairs(NS.Raid.Groups) do
    local row = W.Card(main, C.card, 8)
    row:SetSize(box_w, 60)
    row:SetPoint("TOPLEFT", x + (i - 1) * (box_w + 9), -114)
    row.check = W.Check(row, g.label, box_w - 14, function(on)
      db.raid[g.id] = on
      Refresh()
    end)
    row.check:SetPoint("TOPLEFT", 8, -7)
    W.SetFont(row.check.label, 13, "head")
    W.Tip(row.check, g.label, g.tip)
    row.sub = W.Text(row, 12, C.sub)
    row.sub:SetPoint("BOTTOMLEFT", 12, 10)
    row.choose = Link(row, "Choose", 62, function() OpenDrawer("pick", g.id) end)
    row.choose:SetHeight(24)
    row.choose:SetPoint("BOTTOMRIGHT", -4, 4)
    W.Tip(row.choose, g.label, "Opens the list of this group, to leave single ones out"
      .. (g.id == "consumables" and " or to pick another flask, food, elixir or potion." or "."))
    ui.raid[g.id] = row
  end

  -- where the damage comes from
  ui.card1 = CreateFrame("Frame", nil, main)
  ui.card1:SetPoint("TOPLEFT", x, -TABLES_TOP)
  ui.card1:SetSize(MAIN_W, 44 + 6 * SPELL_H)
  ui.head = W.Head(ui.card1, 17)
  ui.head:SetPoint("TOPLEFT", 0, -6)
  ui.empty = W.Text(ui.card1, 13, C.sub)
  ui.empty:SetPoint("TOPLEFT", 0, -42)
  ui.empty:SetText("Where the damage comes from shows here after a run.")
  ui.spells = {}
  for i = 1, SPELL_ROWS do
    local row = CreateFrame("Frame", nil, ui.card1)
    row:SetSize(MAIN_W, SPELL_H)
    row:SetPoint("TOPLEFT", 0, -36 - (i - 1) * SPELL_H)
    row.icon = W.GameIcon(row, 26)
    row.icon:SetPoint("LEFT")
    row.name = W.Text(row, 14)
    row.name:SetPoint("LEFT", 36, 0)
    row.name:SetWidth(132)
    row.name:SetWordWrap(false)
    row.track_w = MAIN_W - 172 - 62
    local track = CreateFrame("Frame", nil, row)
    track:SetSize(row.track_w, 14)
    track:SetPoint("LEFT", 172, 0)
    W.Shape(track, "Round", C.field, 1, 7)
    row.bar = CreateFrame("Frame", nil, track)
    row.bar:SetSize(14, 14)
    row.bar:SetPoint("LEFT")
    row.bar.shape = W.Shape(row.bar, "Round", W.RANKS[i] or W.REST, 1, 7)
    row.value = W.Text(row, 14, C.text, true)
    row.value:SetPoint("RIGHT")
    row.value:SetJustifyH("RIGHT")
    row:Hide()
    ui.spells[i] = row
  end

  -- what each stat is worth
  ui.card2 = CreateFrame("Frame", nil, main)
  ui.card2:SetPoint("TOPLEFT", ui.card1, "BOTTOMLEFT", 0, 0)
  ui.card2:SetSize(MAIN_W, 36 + 6 * 24)
  ui.head2 = W.Head(ui.card2, 17)
  ui.head2:SetPoint("TOPLEFT", 0, -4)
  ui.empty2 = W.Text(ui.card2, 13, C.sub)
  ui.empty2:SetPoint("TOPLEFT", 0, -36)
  ui.empty2:SetText("What a point of each stat adds shows here after a run.")
  ui.stats = {}
  for i = 1, STAT_ROWS do
    local row = CreateFrame("Frame", nil, ui.card2)
    row:SetSize(MAIN_W, 24)
    row:SetPoint("TOPLEFT", 0, -32 - (i - 1) * 24)
    row.name = W.Text(row, 14)
    row.name:SetPoint("LEFT")
    row.value = W.Text(row, 13, C.sub, true)
    row.value:SetPoint("LEFT", 150, 0)
    row.ratio = W.Text(row, 13, C.sub)
    row.ratio:SetPoint("RIGHT")
    row.ratio:SetJustifyH("RIGHT")
    row:Hide()
    ui.stats[i] = row
  end
end

local function Build()
  W.UseClassColor()
  ui = CreateFrame("Frame", "SpecSimFrame", UIParent)
  ui:Hide()
  ui:SetSize(WIN_W, WIN_H)
  -- on a small screen the whole window is drawn smaller, never squeezed
  local tall = UIParent:GetHeight()
  if type(tall) == "number" and tall > 0 and tall < WIN_H + 24 then ui:SetScale(math.max(0.6, (tall - 24) / WIN_H)) end
  ui:SetFrameStrata("HIGH")
  ui:SetToplevel(true)
  ui:SetMovable(true)
  ui:SetClampedToScreen(true)
  ui:EnableMouse(true)
  ui:RegisterForDrag("LeftButton")
  -- where the window was left, kept between sessions
  local function Remember(frame, key)
    frame:StopMovingOrSizing()
    local point, _, rel, x, y = frame:GetPoint()
    if point then db[key] = { point, rel, x, y } end
  end
  local function Place(frame, key, point, x, y)
    frame:ClearAllPoints()
    local at = db[key]
    if type(at) == "table" and at[1] then
      frame:SetPoint(at[1], UIParent, at[2] or at[1], at[3] or 0, at[4] or 0)
    else
      frame:SetPoint(point, x, y)
    end
  end
  Place(ui, "window_at", "CENTER", -120, 0)
  ui:SetScript("OnDragStart", ui.StartMoving)
  ui:SetScript("OnDragStop", function(self) Remember(self, "window_at") end)
  table.insert(UISpecialFrames, "SpecSimFrame")

  -- minimized: a small bar with the name and the last number; a click brings the window back
  local mini = CreateFrame("Button", "SpecSimMini", UIParent)
  mini:Hide()
  mini:SetSize(210, 34)
  mini:SetFrameStrata("HIGH")
  mini:SetMovable(true)
  mini:SetClampedToScreen(true)
  mini:RegisterForDrag("LeftButton")
  mini:RegisterForClicks("LeftButtonUp")
  Place(mini, "mini_at", "TOP", 0, -120)
  mini:SetScript("OnDragStart", mini.StartMoving)
  mini:SetScript("OnDragStop", function(self) Remember(self, "mini_at") end)
  W.Shape(mini, "Shadow", { 0, 0, 0 }, 0.6, 32, "BACKGROUND", 14)
  W.Shape(mini, "Round", C.window, 1, 12, "BORDER")
  mini.label = W.Text(mini, 13, C.text, "head")
  mini.label:SetPoint("LEFT", 12, 0)
  mini.value = W.Text(mini, 13, C.accent, true)
  mini.value:SetPoint("RIGHT", -12, 0)
  mini:SetScript("OnClick", function(self) self:Hide() ui:Show() end)
  mini:SetScript("OnShow", function(self)
    self.label:SetText("Forever-Sim")
    local result = db.build and db.results[db.build]
    local build = NS.FindBuild(db.build)
    self.value:SetText(result and result.dps and string.format("%.0f %s", result.dps, NS.Unit(build)) or "open")
  end)
  W.Tip(mini, "Forever-Sim", "Click to open the window again. Drag to move this bar.")
  ui.mini = mini

  -- the window itself sits above the panel that slides out from under it
  local main = CreateFrame("Frame", nil, ui)
  main:SetAllPoints()
  main:SetFrameLevel(ui:GetFrameLevel() + 12)
  main:EnableMouse(true)
  -- this layer covers the whole window, so the drag starts here and moves the window
  main:RegisterForDrag("LeftButton")
  main:SetScript("OnDragStart", function() ui:StartMoving() end)
  main:SetScript("OnDragStop", function() Remember(ui, "window_at") end)
  ui.main = main
  W.Shape(main, "Shadow", { 0, 0, 0 }, 0.7, 32, "BACKGROUND", 22)
  W.Shape(main, "Round", C.window, 1, 12, "BORDER")
  local side = CreateFrame("Frame", nil, main)
  side:SetPoint("TOPLEFT")
  side:SetPoint("BOTTOMLEFT")
  side:SetWidth(SIDE_W)

  BuildSide(side)
  BuildMain(main)
  ui.drawer = BuildDrawer()

  ui:SetScript("OnShow", function() ForgetSpec() Refresh() W.RetouchSoon() end)
  -- talents changed: these events have had several names, so each is tried
  local watcher = CreateFrame("Frame")
  for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "CHARACTER_POINTS_CHANGED" }) do
    pcall(watcher.RegisterEvent, watcher, event)
  end
  watcher:SetScript("OnEvent", function()
    ForgetSpec()
    if ui:IsShown() then Refresh() end
  end)
end
NS.Window = function() if not ui then Build() end return ui end

local function Toggle()
  if not ui then Build() end
  if ui.mini and ui.mini:IsShown() then ui.mini:Hide() ui:Show() return end
  if ui:IsShown() then ui:Hide() else ui:Show() end
end
NS.Toggle = Toggle

-- The minimap button: the sign of the logo inside the game's own round border. A click opens
-- the window, dragging moves it around the minimap. Its picture is one file, easy to swap.
local MINIMAP_ART = W.MEDIA .. "Minimap"
local minimap_button
local function PlaceMinimapButton()
  local b = minimap_button
  if not b then return end
  local angle = math.rad(db.minimap_angle or 205)
  local radius = (Minimap:GetWidth() or 140) / 2 + 8
  b:ClearAllPoints()
  b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
  b:SetShown(not db.minimap_hidden)
end
local function BuildMinimapButton()
  if minimap_button or type(Minimap) ~= "table" then return end
  local b = CreateFrame("Button", "ForeverSimMinimapButton", Minimap)
  minimap_button = b
  b:SetSize(32, 32)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  local art = b:CreateTexture(nil, "ARTWORK")
  art:SetTexture(MINIMAP_ART)
  art:SetSize(22, 22)
  art:SetPoint("CENTER", 0, 0)
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(54, 54)
  border:SetPoint("TOPLEFT", 0, 0)
  pcall(b.SetHighlightTexture, b, "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local px, py = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale()
      if mx and px and scale and scale > 0 then
        db.minimap_angle = math.deg(math.atan2(py / scale - my, px / scale - mx))
        PlaceMinimapButton()
      end
    end)
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  b:SetScript("OnClick", function() NS.Toggle() end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Forever-Sim", 1, 1, 1)
    GameTooltip:AddLine("Click to open or close the window.", 0.75, 0.8, 0.86)
    GameTooltip:AddLine("Drag to move this button. /fsim minimap hides it.", 0.75, 0.8, 0.86)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  PlaceMinimapButton()
end

local function Flip(key, label)
  db[key] = not db[key]
  Print(label .. " now " .. (db[key] and "on." or "off."))
end

-- /fsim ui: what the game says about a few of the window's texts, for when one does not show.
local function TextReport()
  if not ui then Build() end
  ui:Show()
  local list = {
    { "tick label", ui.raid.buffs and ui.raid.buffs.check.label },
    { "choose", ui.raid.buffs and ui.raid.buffs.choose.label },
    { "spell name", ui.spells[1].name },
    { "spell value", ui.spells[1].value },
    { "character", ui.sheet },
    { "status", ui.status },
  }
  if NS.Armory.Texts then
    for _, x in ipairs(NS.Armory.Texts()) do list[#list + 1] = x end
  end
  local function n(v) return type(v) == "number" and string.format("%.1f", v) or tostring(v) end
  local function call(t, method, ...)
    local found, fn = pcall(function() return t[method] end)
    if not found or type(fn) ~= "function" then return "?" end
    local ok, a, b, c, d = pcall(fn, t, ...)
    if not ok then return "error" end
    return a, b, c, d
  end
  for _, x in ipairs(list) do
    local t = x[2]
    if t then
      local font, size = call(t, "GetFont")
      local r, g, b, a = call(t, "GetTextColor")
      local left, bottom, width, height = call(t, "GetRect")
      Print(string.format("%s: text [%s] shown %s visible %s alpha %s; size %s x %s, string %s x %s, lines %s, rect %s,%s %s x %s; font %s %s; colour %s %s %s %s; wrap %s",
        x[1], tostring(call(t, "GetText")):sub(1, 14), tostring(call(t, "IsShown")), tostring(call(t, "IsVisible")),
        n(call(t, "GetEffectiveAlpha")), n(call(t, "GetWidth")), n(call(t, "GetHeight")), n(call(t, "GetStringWidth")),
        n(call(t, "GetStringHeight")), n(call(t, "GetNumLines")), n(left), n(bottom), n(width), n(height),
        tostring(font):match("[^\\]*$") or "?", n(size), n(r), n(g), n(b), n(a), tostring(call(t, "CanWordWrap"))))
    else
      Print(x[1] .. ": not made")
    end
  end
end

SLASH_SPECSIM1 = "/foreversim"
SLASH_SPECSIM3 = "/specsim"
SLASH_SPECSIM4 = "/ssim"
SLASH_SPECSIM2 = "/fsim"
SlashCmdList.SPECSIM = function(msg)
  local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
  if cmd == "" then
    Toggle()
  elseif cmd == "run" then
    if not ui then Build() end
    ui:Show()
    if not NS.Runner.Job() then Run() end
  elseif cmd == "rank" then
    if not ui then Build() end
    ui:Show()
    Rank()
  elseif cmd == "fights" and tonumber(arg) then
    db.fights = math.max(50, math.min(5000, math.floor(tonumber(arg))))
    Print("each run now uses " .. db.fights .. " fights per measurement.")
  elseif cmd == "speed" and tonumber(arg) then
    db.budget = math.max(1, math.min(12, tonumber(arg)))
    Print("the simulation may now use " .. db.budget .. " ms of each frame.")
  elseif cmd == "compare" or cmd == "try" then
    if not ui then Build() end
    NS.Compare.Start((msg or ""):match("^%S+%s+(.+)$"))
  elseif cmd == "tooltip" then
    Flip("tooltip", "the line on item tooltips is")
  elseif cmd == "sheet" then
    Flip("sheet_values", "the item values on your character sheet are")
    if NS.SheetRefresh then NS.SheetRefresh() end
  elseif cmd == "gear" then
    if not ui then Build() end
    ui:Show()
    OpenDrawer("gear")
  elseif cmd == "import" or cmd == "wowsims" then
    if not ui then Build() end
    ui:Show()
    OpenDrawer("import")
  elseif cmd == "ui" then
    TextReport()
  elseif cmd == "debug" then
    Print("build " .. tostring(db.build) .. ", class " .. tostring(NS.player_class))
    for _, line in ipairs(NS.Talents.Debug(db.build)) do Print(line) end
    if NS.Compare and NS.Compare.Debug then NS.Compare.Debug() end
    local engineer = NS.Raid.Engineer()
    Print("engineering: " .. ((engineer == true and "yes") or (engineer == false and "no") or "the game did not say, so explosives stay as the build has them"))
  elseif cmd == "buffs" then
    db.count_buffs = not db.count_buffs or nil
    Print(db.count_buffs and "your character sheet is read as it is now, so buffs on you are counted."
      or "your character is built from your gear, enchants and talents, so buffs on you are not counted.")
    if ui and ui:IsShown() then Refresh() end
  elseif cmd == "minimap" then
    db.minimap_hidden = not db.minimap_hidden or nil
    PlaceMinimapButton()
    Print("the minimap button is now " .. (db.minimap_hidden and "hidden." or "shown."))
  elseif cmd == "click" then
    Flip("click", "comparing an item with Shift + right-click is")
  else
    Print("/fsim opens the window. /fsim run starts a run and /fsim rank ranks your builds. "
      .. "/fsim compare [item link] simulates an item in place of what you wear (so does Shift + right-click on an item). "
      .. "/fsim fights 400 sets the fights per measurement (more is steadier and slower). "
      .. "/fsim speed 4 sets the milliseconds used per frame. "
      .. "/fsim tooltip, /fsim sheet and /fsim click turn the tooltip line, the character sheet values and the click on or off. "
      .. "/fsim minimap shows or hides the minimap button. /fsim buffs switches between your character built from your gear (buffs on you not counted) and your character sheet as it is.")
  end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, _, name)
  if name ~= ADDON then return end
  SpecSimDB = SpecSimDB or {}
  db = SpecSimDB
  for k, v in pairs(DEFAULTS) do
    if db[k] == nil then db[k] = v end
  end
  if type(db.raid) ~= "table" then db.raid = {} end
  db.my_stats, db.my_talents = true, true
  if type(db.raid_off) ~= "table" then db.raid_off = {} end
  if type(db.raid_choice) ~= "table" then db.raid_choice = {} end
  if type(db.raid_extra) ~= "table" then db.raid_extra = {} end
  for _, g in ipairs(NS.Raid.Groups) do
    if db.raid[g.id] == nil then db.raid[g.id] = true end
  end
  NS.db = db
  player_class = select(2, UnitClass("player"))
  NS.player_class = player_class
  if db.ranking and db.ranking.class ~= player_class then db.ranking = nil end
  if not NS.FindBuild(db.build) then
    db.build = NS.Builds[1].id
    for _, b in ipairs(NS.Builds) do
      if b.class == player_class then db.build = b.id; break end
    end
  end
  local ok, err = pcall(BuildMinimapButton)
  if not ok then Print("the minimap button could not be made: " .. tostring(err)) end
end)
