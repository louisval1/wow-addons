-- SpecSim: the window (/fsim), the slash command and the saved settings.
-- One window: a sidebar with the fight setup, the result beside it, and a panel that slides out
-- of its right edge for the gear and for the lists of buffs, consumables and debuffs.
local ADDON, NS = ...
local W = NS.W
local C = W.COLORS

local WIN_W, WIN_H, SIDE_W, PAD = 720, 600, 236, 22
local SIDE_IN = SIDE_W - 32                 -- what fits between the sidebar's margins
local MAIN_W = WIN_W - SIDE_W - PAD * 2     -- the width of the result cards
local DRAWER_W, TUCK = 540, 24              -- the slide-out panel, and how much of it stays under the window
local CARDS_TOP, CARD_GAP = 162, 10
local SPELL_ROWS, STAT_ROWS = 9, 13
local SPELL_H, STAT_H = 20, 17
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

-- A name and icon for a line of the damage table.
local function SpellLabel(row)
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
    if id == "OtherActionAttack" then return "Auto attack", nil end
    if id == "OtherActionShoot" then return "Auto Shot", nil end
    return Pretty(id:gsub("^OtherAction", "")), nil
  elseif kind == "p" then
    return "Pet: " .. id, nil
  end
  if row.class_spell then return Pretty(row.class_spell), nil end
  return "Spell " .. tostring(id), nil
end

local function CurrentBuild() return NS.FindBuild(db.build) end
local function Own(build) return build ~= nil and build.class == player_class end
local function UsesMyStats(build) return db.my_stats and Own(build) end
local function UsesMyTalents(build) return db.my_talents and Own(build) end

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
    o.sheet = NS.Stats.Read()
    o.worn = NS.Worn.Read()
    o.mine = NS.Raid.Mine()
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

-- The two cards share the room under the headline: the stats get what they need, the spells the rest.
local function PlaceCards(stat_rows, spell_count)
  local room = WIN_H - CARDS_TOP - 36 - CARD_GAP
  stat_rows = math.max(1, math.min(STAT_ROWS, stat_rows or 6))
  local stats_h = 42 + stat_rows * STAT_H
  local spell_rows = math.max(3, math.min(SPELL_ROWS, math.floor((room - stats_h - 42) / SPELL_H)))
  -- the card is as tall as its rows, so no card has an empty half
  local spells_h = 46 + math.max(2, math.min(spell_rows, spell_count or spell_rows)) * SPELL_H
  ui.card1:SetHeight(spells_h)
  ui.card2:ClearAllPoints()
  ui.card2:SetPoint("TOPLEFT", ui.card1, "BOTTOMLEFT", 0, -CARD_GAP)
  ui.card2:SetHeight(stats_h)
  return spell_rows
end

local function ShowRows(list, header, limit)
  ui.head:SetText(header)
  for i, row in ipairs(ui.spells) do
    local s = i <= (limit or SPELL_ROWS) and list[i] or nil
    if s then
      row.icon:SetTexture(s.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
      row.name:SetText(s.name)
      row.bar:SetWidth(math.max(6, row.track_w * math.min(1, s.share)))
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
      value = string.format("%.0f DPS", x.dps),
    }
  end
  ui.card2:Hide()
  ui.card1:SetHeight(42 + math.max(3, #rows) * SPELL_H)
  ShowRows(rows, "Your damage builds, ranked on your gear")
  ui.empty:Hide()
  ui.dps:SetText("Ranking")
  ui.unit:SetText("")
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
    ui.dps:SetText("No result yet")
    ui.unit:SetText("")
    ui.detail:SetText("Press Run to simulate your character in this spec.")
    ui.notes:SetText("")
    ShowRows({}, spell_header, PlaceCards(6, 2))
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
  -- gear picks that were simulated: the big number is the result with them on
  local set = NS.Armory and NS.Armory.Shown and NS.Armory.Shown(build)
  if set then
    ui.dps:SetText(string.format("%.0f", (set.base or result.dps) + set.value))
    ui.detail:SetText(string.format("With your %s: %+.1f %s against what you wear (%.0f). Give or take %.1f.",
      set.count == 1 and "gear pick" or (set.count .. " gear picks"), set.value, unit, set.base or result.dps, set.err * 2))
  end
  ui.notes:SetText(Notes(result, build))
  local rows = {}
  local first = result.spells and result.spells[1]
  for i, s in ipairs(result.spells or {}) do
    local name, icon = SpellLabel(s)
    rows[i] = { name = name, icon = icon, share = s.share / math.max(first.share, 0.0001), value = string.format("%.1f%%", s.share * 100) }
  end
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
      row.value:SetText(string.format("%+.2f %s per %s", w.value, unit, w.unit))
      if tank and w.dtps and listed[i] and listed[i].key == w.key and listed[i].defense then
        -- a defensive stat: what counts is the damage it takes off the boss's swings
        local c = w.dtps < 0 and W.GOOD or C.sub
        row.value:SetTextColor(c[1], c[2], c[3])
        row.value:SetText(string.format("%+.2f damage taken per %s", w.dtps, w.unit))
        row.ratio:SetText("")
      elseif tank and w.dtps then
        row.ratio:SetText(string.format("%+.2f damage taken", w.dtps))
      elseif top > 0 and w.label:lower() ~= top_name then
        row.ratio:SetText(string.format(w.unit == "point" and "= %.2f %s" or "= %.0f %s", w.value / top, top_name))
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
  local per_row = math.min(2, #shown)
  local width = (SIDE_IN - (per_row - 1) * 4) / per_row
  for i, b in ipairs(shown) do
    b:SetSize(width, 26)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 16 + ((i - 1) % per_row) * (width + 4), -72 - math.floor((i - 1) / per_row) * 30)
    b:SetShown(i <= 6)
  end
  -- one spec needs no button: its name stands alone
  local single = #shown == 1
  if single then shown[1]:Hide() end
  ui.spec:SetShown(single)
  ui.setup:ClearAllPoints()
  ui.setup:SetPoint("TOPLEFT", 0, single and -84 or (-78 - math.min(3, math.ceil(#shown / per_row)) * 30))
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
    local sub = {}
    if left_out > 0 then sub[#sub + 1] = left_out .. " left out" end
    if added > 0 then sub[#sub + 1] = added .. " added" end
    if changed > 0 then sub[#sub + 1] = changed .. " changed" end
    row.sub:SetText(db.raid[id] and table.concat(sub, ", ") or "")
    row.choose:Enable2(db.raid[id] and #members > 0)
    row.choose.kind = (ui.drawer.mode == "pick" and pick.group == id) and "plain" or "quiet"
    row.choose:Paint()
  end
  local healer = build and build.role == "healer"
  ui.length.pick:SetLabel((healer or db.fight_seconds ~= 120) and "3 minutes" or "2 minutes")
  ui.length.pick:Enable2(not healer)
  ui.gear.kind = ui.drawer.mode == "gear" and "main" or "plain"
  ui.history.kind = ui.drawer.mode == "history" and "main" or "plain"
  ui.history:Paint()
  ui.gear:Paint()
  ui.rank:Enable2(own and not NS.Runner.Job())
  local lines = {}
  if UsesMyStats(build) then
    lines[#lines + 1] = NS.Stats.Describe(NS.Stats.Read(), build) .. "."
  elseif build then
    lines[#lines + 1] = "The standard level 60 character of this build, because it is not your class."
  end
  if UsesMyTalents(build) then
    local plan, why = NS.Talents.Plan(build.id, NS.Talents.Read())
    if plan then
      lines[#lines + 1] = plan.same and "Your talents are this build's standard ones."
        or (#plan.keys .. " of your talents differ from the standard ones and are counted.")
    else
      lines[#lines + 1] = "Standard talents are used: " .. (why or "yours could not be read") .. "."
    end
  end
  ui.sheet:SetText(table.concat(lines, "\n"))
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
  NS.History.Add(job.build, { label = "What you wear", value = job.dps, err = job.err, kind = "run",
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
  for i, line in ipairs(p.rows) do
    local r = rows[i]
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
    line.note:SetWidth(width - 256 - 70)
    line.note:SetWordWrap(false)
    line.change = W.Button(line, "Change", 62, "plain", function()
      if line.row and line.row.kind then
        pick.kind = line.row.key
        Refresh()
      end
    end)
    line.change:SetHeight(20)
    line.change:SetPoint("RIGHT")
    W.SetFont(line.change.label, 11, true)
    line:Hide()
    p.rows[i] = line
  end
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
    if mode == "pick" then
      pick.kind = pick.group == group and pick.kind or false
      pick.group = group
    else
      d.title:SetText(mode == "history" and "History" or "Gear")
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
  d.title = W.Text(d.inner, 17, C.text, true)
  d.title:SetPoint("TOPLEFT", 0, -2)
  d.close = W.IconButton(d.inner, "Close", 26, "Close this panel", function() OpenDrawer(d.mode, pick.group) end)
  d.close:SetPoint("TOPRIGHT", 4, 4)
  local width = DRAWER_W - TUCK - 36
  d.pick = BuildPick(d.inner, width)
  d.gear = NS.Armory.Build(d.inner, width, WIN_H - 24 - 36)
  d.history = NS.History.Build(d.inner, width, WIN_H - 24 - 36)
  d.history:Hide()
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
local function Header(parent, text)
  local t = W.Text(parent, 10, C.sub, true)
  t:SetText(text)
  return t
end

local function BuildSide(side)
  local brand = W.Text(side, 17, C.text, true)
  brand:SetPoint("TOPLEFT", 16, -18)
  brand:SetText("Forever-Sim")
  local version = W.Text(side, 10, C.sub)
  version:SetPoint("BOTTOMLEFT", brand, "BOTTOMRIGHT", 8, 2)
  local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  version:SetText(meta and meta(ADDON, "Version") or "")

  -- your spec: its name alone, or a button per build where there is more than one
  ui.spec = W.Text(side, 14, C.accent, true)
  ui.spec:SetPoint("TOPLEFT", 16, -50)
  ui.class = W.Text(side, 11, C.sub)
  ui.class:SetPoint("BOTTOMLEFT", ui.spec, "BOTTOMRIGHT", 6, 1)
  ui.builds = {}
  for i, build in ipairs(NS.Builds) do
    local b = W.Button(side, build.name, 96, "plain", function()
      if NS.Runner.Job() then return end
      db.build = build.id
      view = "result"
      Refresh("")
      if NS.SheetRefresh then NS.SheetRefresh() end
    end)
    b.build = build
    W.SetFont(b.label, 11, true)
    local paint = b.Paint
    function b:Paint()
      paint(self)
      if self.chosen then
        self.shape:SetColor(C.hover)
        self.label:SetTextColor(unpack(C.accent))
      end
    end
    W.Tip(b, build.name .. " " .. (NS.ClassNames[build.class] or build.class), function()
      return (build.note and (build.note .. " ") or "")
        .. string.format("Checked against the reference engine: %+.1f%%.", build.accuracy or 0)
    end)
    b:Hide()
    ui.builds[i] = b
  end

  -- everything below the spec moves as one block
  local setup = CreateFrame("Frame", nil, side)
  setup:SetSize(SIDE_W, 10)
  ui.setup = setup
  local head = Header(setup, "FIGHT SETUP")
  head:SetPoint("TOPLEFT", 16, -8)
  ui.raid = {}
  for i, g in ipairs(NS.Raid.Groups) do
    local row = CreateFrame("Frame", nil, setup)
    row:SetSize(SIDE_IN, 32)
    row:SetPoint("TOPLEFT", 16, -28 - (i - 1) * 34)
    row.check = W.Check(row, g.label, 130, function(on)
      db.raid[g.id] = on
      Refresh()
    end)
    row.check:SetPoint("TOPLEFT", 0, 0)
    W.Tip(row.check, g.label, g.tip)
    row.sub = W.Text(row, 10, C.accent)
    row.sub:SetPoint("TOPLEFT", 26, -21)
    row.choose = W.Button(row, "Choose", 66, "quiet", function() OpenDrawer("pick", g.id) end)
    row.choose:SetHeight(24)
    row.choose:SetPoint("TOPRIGHT", 0, 0)
    W.SetFont(row.choose.label, 11, true)
    W.Tip(row.choose, g.label, "Opens the list of this group, to leave single ones out"
      .. (g.id == "consumables" and " or to pick another flask, food, elixir or potion." or "."))
    ui.raid[g.id] = row
  end
  -- how long the boss lives: two minutes as the builds were checked, or three as WoWSims has it
  local len = CreateFrame("Frame", nil, setup)
  len:SetSize(SIDE_IN, 28)
  len:SetPoint("TOPLEFT", 16, -28 - #NS.Raid.Groups * 34)
  len.label = W.Text(len, 12, C.text)
  len.label:SetPoint("LEFT", 2, 0)
  len.label:SetText("Fight length")
  len.pick = W.Button(len, "2 minutes", 86, "quiet", function()
    db.fight_seconds = db.fight_seconds ~= 120 and 120 or nil
    Refresh()
  end)
  len.pick:SetHeight(24)
  len.pick:SetPoint("RIGHT", 0, 0)
  W.SetFont(len.pick.label, 11, true)
  W.Tip(len.pick, "Fight length", "Click to switch between a fight of about two minutes and one of about three. "
    .. "A longer fight costs more mana and gives cooldowns less weight. Healing builds always fight three minutes.")
  ui.length = len
  local y = -28 - #NS.Raid.Groups * 34 - 34 - 6
  ui.run = W.Button(setup, "Run", SIDE_IN, "main", function() NS.Run() end)
  ui.run:SetHeight(34)
  ui.run:SetPoint("TOPLEFT", 16, y)
  W.SetFont(ui.run.label, 13, true)
  y = y - 40
  local half = (SIDE_IN - 6) / 2
  ui.gear = W.Button(setup, "Gear", half, "plain", function() OpenDrawer("gear") end)
  ui.gear:SetPoint("TOPLEFT", 16, y)
  W.Tip(ui.gear, "Gear",
    "Slides out what you wear. Pick other items in as many slots as you like and simulate them together.")
  ui.history = W.Button(setup, "History", half, "plain", function() OpenDrawer("history") end)
  ui.history:SetPoint("LEFT", ui.gear, "RIGHT", 6, 0)
  W.Tip(ui.history, "History",
    "Slides out the list of what you simulated: every run and every set of gear picks, each with its result, to compare them.")
  y = y - 36
  ui.rank = W.Button(setup, "Rank builds", SIDE_IN, "plain", function() NS.Rank() end)
  ui.rank:SetPoint("TOPLEFT", 16, y)
  W.Tip(ui.rank, "Rank my builds",
    "Simulates every damage build of your class on your stats and gear, each with its own standard talents and rotation, and lists them by DPS.")
  y = y - 42
  -- progress: a thin track that fills
  local track = CreateFrame("Frame", nil, setup)
  track:SetSize(SIDE_IN, 4)
  track:SetPoint("TOPLEFT", 16, y)
  W.Shape(track, "Round", C.field, 1, 2)
  ui.bar = CreateFrame("Frame", nil, track)
  ui.bar:SetSize(4, 4)
  ui.bar:SetPoint("LEFT")
  W.Shape(ui.bar, "Round", C.accent, 1, 2)
  ui.bar:Hide()
  ui.status = W.Text(setup, 11, C.sub)
  ui.status:SetPoint("TOPLEFT", 16, y - 10)
  ui.status:SetWidth(SIDE_IN)
  ui.status:SetWordWrap(false)
  y = y - 40
  local head2 = Header(setup, "YOUR CHARACTER")
  head2:SetPoint("TOPLEFT", 16, y)
  ui.sheet = W.Text(setup, 11, C.sub)
  ui.sheet:SetPoint("TOPLEFT", 16, y - 16)
  ui.sheet:SetWidth(SIDE_IN)
  ui.sheet:SetSpacing(2)

  ui.hint = W.Text(side, 10, C.sub)
  ui.hint:SetPoint("BOTTOMLEFT", 16, 16)
  ui.hint:SetWidth(SIDE_IN)
  ui.hint:SetText("Shift + right-click any item to simulate it in place of what you wear.")
end

local function BuildMain(main)
  local x = SIDE_W + PAD
  ui.dps = W.Text(main, 32, C.text, true)
  ui.dps:SetPoint("TOPLEFT", x, -20)
  ui.unit = W.Text(main, 14, C.accent, true)
  ui.unit:SetPoint("BOTTOMLEFT", ui.dps, "BOTTOMRIGHT", 8, 5)
  ui.detail = W.Text(main, 11, C.sub)
  ui.detail:SetPoint("TOPLEFT", x, -64)
  ui.detail:SetWidth(MAIN_W)
  ui.notes = W.Text(main, 11, C.sub)
  ui.notes:SetPoint("TOPLEFT", ui.detail, "BOTTOMLEFT", 0, -8)
  ui.notes:SetWidth(MAIN_W)
  ui.notes:SetSpacing(2)
  local close = W.IconButton(main, "Close", 28, "Close", function() ui:Hide() end)
  close:SetPoint("TOPRIGHT", -12, -12)

  ui.card1 = W.Card(main)
  -- under the notes, however many lines those take
  ui.card1:SetPoint("TOPLEFT", ui.notes, "BOTTOMLEFT", 0, -14)
  ui.card1:SetSize(MAIN_W, 42 + SPELL_ROWS * SPELL_H)
  ui.head = W.Text(ui.card1, 12, C.text, true)
  ui.head:SetPoint("TOPLEFT", 14, -12)
  ui.empty = W.Text(ui.card1, 11, C.sub)
  ui.empty:SetPoint("TOPLEFT", 14, -38)
  ui.empty:SetText("Where the damage comes from shows here after a run.")
  local inner = MAIN_W - 28
  ui.spells = {}
  for i = 1, SPELL_ROWS do
    local row = CreateFrame("Frame", nil, ui.card1)
    row:SetSize(inner, SPELL_H)
    row:SetPoint("TOPLEFT", 14, -34 - (i - 1) * SPELL_H)
    row.icon = W.GameIcon(row, 16)
    row.icon:SetPoint("LEFT")
    row.name = W.Text(row, 12)
    row.name:SetPoint("LEFT", 24, 0)
    row.name:SetWidth(150)
    row.name:SetWordWrap(false)
    row.track_w = inner - 180 - 56
    local track = CreateFrame("Frame", nil, row)
    track:SetSize(row.track_w, 6)
    track:SetPoint("LEFT", 180, 0)
    W.Shape(track, "Round", C.field, 1, 3)
    row.bar = CreateFrame("Frame", nil, track)
    row.bar:SetSize(6, 6)
    row.bar:SetPoint("LEFT")
    W.Shape(row.bar, "Round", C.accent, 1, 3)
    row.value = W.Text(row, 12, C.text, true)
    row.value:SetPoint("RIGHT")
    row.value:SetJustifyH("RIGHT")
    row:Hide()
    ui.spells[i] = row
  end

  ui.card2 = W.Card(main)
  ui.card2:SetPoint("TOPLEFT", ui.card1, "BOTTOMLEFT", 0, -CARD_GAP)
  ui.card2:SetSize(MAIN_W, 42 + 6 * STAT_H)
  ui.head2 = W.Text(ui.card2, 12, C.text, true)
  ui.head2:SetPoint("TOPLEFT", 14, -12)
  ui.empty2 = W.Text(ui.card2, 11, C.sub)
  ui.empty2:SetPoint("TOPLEFT", 14, -38)
  ui.empty2:SetText("What a point of each stat adds shows here after a run.")
  ui.stats = {}
  for i = 1, STAT_ROWS do
    local row = CreateFrame("Frame", nil, ui.card2)
    row:SetSize(inner, STAT_H)
    row:SetPoint("TOPLEFT", 14, -34 - (i - 1) * STAT_H)
    row.name = W.Text(row, 12)
    row.name:SetPoint("LEFT")
    row.value = W.Text(row, 12, C.sub, true)
    row.value:SetPoint("LEFT", 124, 0)
    row.ratio = W.Text(row, 11, C.sub)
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
  ui:SetPoint("CENTER", -120, 0)
  ui:SetFrameStrata("HIGH")
  ui:SetToplevel(true)
  ui:SetMovable(true)
  ui:SetClampedToScreen(true)
  ui:EnableMouse(true)
  ui:RegisterForDrag("LeftButton")
  ui:SetScript("OnDragStart", ui.StartMoving)
  ui:SetScript("OnDragStop", ui.StopMovingOrSizing)
  table.insert(UISpecialFrames, "SpecSimFrame")

  -- the window itself sits above the panel that slides out from under it
  local main = CreateFrame("Frame", nil, ui)
  main:SetAllPoints()
  main:SetFrameLevel(ui:GetFrameLevel() + 12)
  main:EnableMouse(true)
  ui.main = main
  W.Shape(main, "Shadow", { 0, 0, 0 }, 0.7, 32, "BACKGROUND", 22)
  W.Shape(main, "Round", C.window, 1, 12, "BORDER")
  local side = CreateFrame("Frame", nil, main)
  side:SetPoint("TOPLEFT")
  side:SetPoint("BOTTOMLEFT")
  side:SetWidth(SIDE_W)
  W.Shape(side, "Round", C.side, 1, 12)
  -- square off the right-hand corners where the sidebar meets the page
  local join = side:CreateTexture(nil, "BACKGROUND")
  join:SetColorTexture(unpack(C.side))
  join:SetPoint("TOPRIGHT")
  join:SetPoint("BOTTOMRIGHT")
  join:SetWidth(12)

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
  if ui:IsShown() then ui:Hide() else ui:Show() end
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
    { "hint", ui.hint },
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
  elseif cmd == "ui" then
    TextReport()
  elseif cmd == "debug" then
    Print("build " .. tostring(db.build) .. ", class " .. tostring(NS.player_class))
    for _, line in ipairs(NS.Talents.Debug(db.build)) do Print(line) end
    if NS.Compare and NS.Compare.Debug then NS.Compare.Debug() end
  elseif cmd == "click" then
    Flip("click", "comparing an item with Shift + right-click is")
  else
    Print("/fsim opens the window. /fsim run starts a run and /fsim rank ranks your builds. "
      .. "/fsim compare [item link] simulates an item in place of what you wear (so does Shift + right-click on an item). "
      .. "/fsim fights 400 sets the fights per measurement (more is steadier and slower). "
      .. "/fsim speed 4 sets the milliseconds used per frame. "
      .. "/fsim tooltip, /fsim sheet and /fsim click turn the tooltip line, the character sheet values and the click on or off.")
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
end)
