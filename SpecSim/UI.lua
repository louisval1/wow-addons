-- SpecSim: the window (/specsim), the slash command and the saved settings.
local ADDON, NS = ...

local WIDTH = 772
local LEFT, LEFT_W, RIGHT, RIGHT_W = 16, 300, 334, 422
local GOLD, GREY, GREEN, RED = { 1, 0.82, 0.25 }, { 0.62, 0.62, 0.62 }, { 0.5, 0.83, 0.36 }, { 1, 0.42, 0.35 }
local SPELL_ROWS, STAT_ROWS = 9, 13
local TANK_SPELL_ROWS = 5   -- tanks have more stats to show, so fewer spells
local ui, db
local player_class
local view = "result"   -- or "rank": the ranking of your builds takes the place of the damage table
local ranking            -- a ranking in progress: { queue = { build, ... }, rows = {} }
local Refresh, ShowPick, pick_ui

local DEFAULTS = {
  fights = 400, budget = 4, my_stats = true, my_talents = true, tooltip = true, sheet_values = true, click = true,
  results = {},
}

local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffd040SpecSim|r: " .. msg) end
NS.Print = Print
NS.ShowPick = function(group) ShowPick(group) return pick_ui end

-- What a build's main number is called.
local UNITS = { damage = "DPS", tank = "TPS", healer = "HPS" }
local UNIT_WORDS = { damage = "damage per second", tank = "threat per second", healer = "healing per second" }
function NS.Unit(build) return UNITS[build and build.role or "damage"] or "DPS" end

local function Fill(frame, r, g, b, a, layer)
  local t = frame:CreateTexture(nil, layer or "BACKGROUND")
  t:SetAllPoints()
  t:SetColorTexture(r, g, b, a or 1)
  return t
end

local function Text(parent, font, color)
  local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
  if color then t:SetTextColor(color[1], color[2], color[3]) end
  t:SetJustifyH("LEFT")
  return t
end

local function Tip(frame, title, body)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(title)
    local text = type(body) == "function" and body() or body
    if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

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
      local info = C_Spell.GetSpellInfo(number)
      if info then name, icon = info.name, info.iconID end
    end
    if not name and GetSpellInfo then
      local n, _, i = GetSpellInfo(number)
      name, icon = n, i
    end
    if name then return name, icon end
  elseif kind == "i" and number then
    local name, _, _, _, _, _, _, _, _, icon = GetItemInfo(number)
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

local function ShowRows(list, header)
  ui.head:SetText(header)
  for i, row in ipairs(ui.spells) do
    local s = list[i]
    if s then
      row.icon:SetTexture(s.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
      row.name:SetText(s.name)
      row.bar:SetWidth(math.max(1, 150 * s.share))
      row.value:SetText(s.value)
      row:Show()
    else
      row:Hide()
    end
  end
end

-- Where the stat list starts: `fewer` spell rows higher than usual.
local function PlaceStats(fewer)
  local y = ui.stats_y + (fewer or 0) * 19
  ui.head2:ClearAllPoints()
  ui.head2:SetPoint("TOPLEFT", ui.stats_x, y)
  for i, row in ipairs(ui.stats) do
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", ui.stats_x, y - 18 - (i - 1) * 17)
  end
end

local function ShowRanking()
  local r = ranking or db.ranking
  local rows, top = {}, 0
  for _, x in ipairs(r and r.rows or {}) do if x.dps > top then top = x.dps end end
  for _, x in ipairs(r and r.rows or {}) do
    local b = NS.FindBuild(x.build)
    rows[#rows + 1] = {
      name = (b and b.name or x.build) .. (x.build == db.build and "  (chosen)" or ""),
      icon = "Interface\\Icons\\INV_Misc_Dice_01", share = top > 0 and x.dps / top or 0,
      value = string.format("%.0f DPS", x.dps),
    }
  end
  ShowRows(rows, "Your damage builds, ranked on your gear")
  ui.dps:SetText("")
  ui.detail:SetText(ranking and "Ranking: each build is simulated in turn."
    or "Each build with its own standard talents and rotation, on your stats and gear. Click a build to see it.")
  ui.notes:SetText("")
  for _, row in ipairs(ui.stats) do row:Hide() end
  ui.head2:SetText("")
end

local function ShowResult(result)
  local build = CurrentBuild()
  local unit = NS.Unit(build)
  ui.head2:SetText("What each stat is worth")
  if not result then
    ui.dps:SetText("")
    ui.detail:SetText("Press Run to simulate this build.")
    ui.notes:SetText("")
    ShowRows({}, "Damage by spell")
    for _, row in ipairs(ui.stats) do row:Hide() end
    return
  end
  ui.dps:SetText(string.format("%.0f %s", result.dps, unit))
  local more = ""
  local m = result.measures
  if m and build and build.role == "tank" then
    more = string.format(" Damage dealt %.0f, taken %.0f per second.", m.dps or 0, m.dtps or 0)
  elseif build and build.role == "healer" then
    more = " Overhealing is left out."
  end
  ui.detail:SetText(string.format("Give or take %.1f. %d fights of about %s minutes on one raid boss%s.%s",
    (result.err or 0) * 2, result.fights or 0, build and build.role == "healer" and "three" or "two",
    result.mine and ", with your stats" or ", standard character", more))
  ui.notes:SetText(Notes(result, build))
  local rows = {}
  local first = result.spells and result.spells[1]
  for i, s in ipairs(result.spells or {}) do
    local name, icon = SpellLabel(s)
    rows[i] = { name = name, icon = icon, share = s.share / math.max(first.share, 0.0001), value = string.format("%.1f%%", s.share * 100) }
  end
  local tank = build and build.role == "tank"
  if tank then
    for i = #rows, TANK_SPELL_ROWS + 1, -1 do rows[i] = nil end
  end
  PlaceStats(tank and SPELL_ROWS - TANK_SPELL_ROWS or 0)
  ShowRows(rows, build and build.role == "healer" and "Healing by spell" or "Damage by spell")
  local listed = NS.Stats.List(build)
  local top, top_name = 0, nil
  for _, w in ipairs(result.weights or {}) do
    if w.key == "SpellDamage" or w.key == "HealingPower" then top, top_name = w.value, w.label:lower() end
  end
  if top == 0 then
    for _, w in ipairs(result.weights or {}) do
      if w.key == "AttackPower" then top, top_name = w.value, "attack power" end
    end
  end
  for i, row in ipairs(ui.stats) do
    local w = result.weights and result.weights[i]
    if w then
      row.name:SetText(w.label)
      local color = w.value > w.err * 2 and GREEN or GREY
      row.value:SetTextColor(color[1], color[2], color[3])
      row.value:SetText(string.format("%+.2f %s per %s", w.value, unit, w.unit))
      if tank and w.dtps and listed[i] and listed[i].key == w.key and listed[i].defense then
        -- a defensive stat: what counts is the damage it takes off the boss's swings
        local better = w.dtps < 0
        local c = better and GREEN or GREY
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

local function Layout()
  -- builds: your own class first, the others only when asked for
  local shown = 0
  local function place(b, show)
    if show then
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", LEFT + (shown % 3) * 100, -44 - math.floor(shown / 3) * 25)
      b:Show()
      shown = shown + 1
    else
      b:Hide()
    end
  end
  -- only the spec your talents are in (two buttons where one tree has two builds, such as
  -- Feral cat and bear); every build of your class while the talents cannot tell
  local tree = MySpec()
  local any = false
  for _, b in ipairs(ui.builds) do
    if Own(b.build) and b.build.tree == tree then any = true end
  end
  for _, b in ipairs(ui.builds) do
    place(b, Own(b.build) and (not any or b.build.tree == tree))
  end
  -- a character of a class with no build yet would see nothing: then every build is listed
  if shown == 0 then
    for _, b in ipairs(ui.builds) do place(b, true) end
  end
  local y = -44 - math.ceil(shown / 3) * 25 - 2
  local function put(frame, height, x)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", x or (LEFT - 4), y)
    y = y - height
  end
  y = y - 4
  -- always your own character and talents: no boxes for them
  ui.mine:Hide()
  ui.talents:Hide()
  put(ui.raid.buffs, 22)
  put(ui.raid.consumables, 22)
  put(ui.raid.debuffs, 26)
  ui.run:ClearAllPoints()
  ui.run:SetPoint("TOPLEFT", LEFT, y)
  ui.rank:ClearAllPoints()
  ui.rank:SetPoint("LEFT", ui.run, "RIGHT", 8, 0)
  ui.gear:ClearAllPoints()
  ui.gear:SetPoint("LEFT", ui.rank, "RIGHT", 8, 0)
  y = y - 32
  put(ui.progress, 10, LEFT)
  put(ui.status, 18, LEFT)
  put(ui.sheet, 92, LEFT)
  put(ui.hint, 30, LEFT)
  ui:SetHeight(math.max(-y + 14, 500))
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
    local chosen = b.build.id == db.build
    b.fill:SetColorTexture(1, 0.82, 0.25, chosen and 0.35 or 0.08)
    local own = Own(b.build)
    b.label:SetTextColor(own and 1 or 0.75, own and 1 or 0.75, own and 1 or 0.75)
    -- another class's build says whose it is: "Holy (Priest)"
    b.label:SetText(own and b.build.name or (b.build.name .. " (" .. (NS.ClassNames[b.build.class] or "?") .. ")"))
  end
  Layout()
  local own = Own(build)
  ui.mine:SetChecked(db.my_stats and own)
  ui.talents:SetChecked(db.my_talents and own)
  for _, box in ipairs({ ui.mine, ui.talents }) do
    if own then box:Enable() else box:Disable() end
    box.label:SetTextColor(own and 1 or 0.5, own and 1 or 0.5, own and 1 or 0.5)
  end
  for id, box in pairs(ui.raid) do
    box:SetChecked(db.raid[id])
    -- how many of the group are left out one by one, and the button that opens their list
    local left_out, members = 0, build and NS.Raid.Members(build.id, id) or {}
    for _, m in ipairs(members) do
      if db.raid_off[m.key] then left_out = left_out + 1 end
    end
    box.label:SetText(box.plain_label .. (left_out > 0 and db.raid[id] and ("  (" .. left_out .. " left out)") or ""))
    if db.raid[id] and #members > 0 then box.choose:Show() else box.choose:Hide() end
  end
  if pick_ui and pick_ui:IsShown() then ShowPick(pick_ui.group) end
  if own then ui.rank:Enable() else ui.rank:Disable() end
  local lines = {}
  if UsesMyStats(build) then
    lines[#lines + 1] = "Your stats now: " .. NS.Stats.Describe(NS.Stats.Read(), build) .. "."
  elseif build then
    lines[#lines + 1] = "Using the standard level 60 character for this build" .. (own and "." or ", because it is not your class.")
  end
  if UsesMyTalents(build) then
    local plan, why = NS.Talents.Plan(build.id, NS.Talents.Read())
    if plan then
      lines[#lines + 1] = plan.same and "Your talents are this build's standard ones."
        or (#plan.keys .. " of your talents differ from this build's standard ones and will be counted.")
    else
      lines[#lines + 1] = "Standard talents are used: " .. (why or "yours could not be read") .. "."
    end
  end
  ui.sheet:SetText(table.concat(lines, "\n"))
  local job = NS.Runner.Job()
  if job then
    ui.run:SetText("Stop")
    ui.progress:SetValue(job.done / math.max(1, job.total))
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
      ui.dps:SetText(string.format("%.0f %s", job.dps, NS.Unit(build)))
    end
  else
    ui.run:SetText("Run")
    ui.progress:SetValue(0)
    if status then ui.status:SetText(status) end
    if view == "rank" and (db.ranking or ranking) then ShowRanking() else ShowResult(build and db.results[build.id]) end
  end
  if NS.Armory then NS.Armory.Refresh() end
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
    measures = job.measures,
    mine = job.sheet ~= nil, sheet = job.sheet, seconds = job.elapsed, cpu = job.cpu,
    gear = job.gear and NS.Worn.Describe(job.gear) or nil, effects = job.effects or {},
    talents = talents, raid = NS.Raid.Describe(job.raid_report, job.sheet ~= nil),
  }
  if #(job.unbound or {}) > 0 then
    Print("some effects of this character are not simulated yet: " .. table.concat(job.unbound, ", ") .. ".")
  end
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

-- The list of one group's buffs, each with a tick box: unticked ones are left out of the fight.
local PICK_ROWS = 24
function ShowPick(group)
  local build = CurrentBuild()
  local members = build and NS.Raid.Members(build.id, group) or {}
  local pick = pick_ui
  if not pick then
    pick = CreateFrame("Frame", "SpecSimPickFrame", ui, BackdropTemplateMixin and "BackdropTemplate" or nil)
    pick:SetFrameStrata("FULLSCREEN_DIALOG")
    pick:EnableMouse(true)
    if pick.SetBackdrop then
      pick:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 },
      })
      pick:SetBackdropColor(0.07, 0.07, 0.09, 0.98)
      pick:SetBackdropBorderColor(0.6, 0.5, 0.25, 1)
    else
      Fill(pick, 0.07, 0.07, 0.09, 0.98)
    end
    pick.title = Text(pick, "GameFontNormal", GOLD)
    pick.title:SetPoint("TOPLEFT", 12, -10)
    pick.hint = Text(pick, "GameFontDisableSmall")
    pick.hint:SetPoint("TOPLEFT", 12, -28)
    pick.hint:SetWidth(236)
    pick.hint:SetText("Ticked ones count in the fight. Untick one to leave it out.")
    local close = CreateFrame("Button", nil, pick, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    pick.rows = {}
    for i = 1, PICK_ROWS do
      local box = CreateFrame("CheckButton", nil, pick, "UICheckButtonTemplate")
      box:SetSize(22, 22)
      box:SetPoint("TOPLEFT", 10, -52 - (i - 1) * 20)
      box.label = Text(box, "GameFontHighlightSmall")
      box.label:SetPoint("LEFT", box, "RIGHT", 2, 0)
      box.label:SetWordWrap(false)
      box:SetScript("OnClick", function(self)
        local r = self.row
        if type(r) ~= "table" then return end
        if r.option then
          -- one of a kind's options: it becomes the choice, and the list of kinds comes back
          local build = CurrentBuild()
          local kind
          for _, k in ipairs(build and NS.Raid.Kinds(build.id) or {}) do if k.key == pick.kind then kind = k end end
          if kind then
            db.raid_choice[kind.key] = (r.option ~= (kind.standard or 0)) and r.option or nil
            db.raid_off[kind.key] = nil
          end
          pick.kind = false
        elseif r.extra then
          -- a kind the standard character does not use: ticking opens its options, unticking empties it
          if self:GetChecked() then pick.kind = r.key else db.raid_choice[r.key] = nil end
        elseif r.key then
          db.raid_off[r.key] = not self:GetChecked() or nil
          if r.kind and db.raid_choice[r.key] == 0 then db.raid_choice[r.key] = nil end
        end
        Refresh()
      end)
      box.change = CreateFrame("Button", nil, pick, "UIPanelButtonTemplate")
      box.change:SetSize(70, 18)
      box.change:SetText("Change")
      box.change:SetScript("OnClick", function()
        if type(box.row) == "table" and box.row.kind then
          pick.kind = box.row.key
          Refresh()
        end
      end)
      box.change:Hide()
      pick.rows[i] = box
    end
    pick.all = CreateFrame("Button", nil, pick, "UIPanelButtonTemplate")
    pick.all:SetSize(110, 20)
    pick.all:SetText("Tick all")
    pick.all:SetScript("OnClick", function()
      if pick.kind then
        pick.kind = false
        Refresh()
        return
      end
      local b = CurrentBuild()
      for _, m in ipairs(b and NS.Raid.Members(b.id, pick.group) or {}) do db.raid_off[m.key] = nil end
      Refresh()
    end)
    pick.none = CreateFrame("Button", nil, pick, "UIPanelButtonTemplate")
    pick.none:SetSize(110, 20)
    pick.none:SetText("Untick all")
    pick.none:SetScript("OnClick", function()
      local b = CurrentBuild()
      for _, m in ipairs(b and NS.Raid.Members(b.id, pick.group) or {}) do db.raid_off[m.key] = true end
      Refresh()
    end)
    pick_ui = pick
  end
  if pick.group ~= group then pick.kind = false end
  pick.group = group
  local label = group
  for _, g in ipairs(NS.Raid.Groups) do if g.id == group then label = g.label end end
  -- rows: the members of the group; for consumables each kind names what is used, and a kind the
  -- standard character leaves empty is listed too
  local rows = {}
  local kinds, kind_of = {}, {}
  local named = {}
  if group == "consumables" and build then
    kinds, named = NS.Raid.Kinds(build.id)
    for _, k in ipairs(kinds) do kind_of[k.key] = k end
  end
  local choice = db.raid_choice
  local wide = group == "consumables"
  if pick.kind and kind_of[pick.kind] then
    -- the options of one kind
    local kind = kind_of[pick.kind]
    label = kind.label
    local now = choice[kind.key] or kind.standard or 0
    rows[#rows + 1] = { text = "None", option = 0, on = now == 0 }
    for _, o in ipairs(kind.options) do
      local extra = (o.note and o.note ~= "") and ("  |cff9a9a9a" .. o.note .. "|r") or ""
      rows[#rows + 1] = { text = o.name .. (o.id == kind.standard and " |cffffd040(standard)|r" or "") .. extra, option = o.id, on = now == o.id }
    end
    pick.hint:SetText("Click the one to use in the fight.")
  else
    pick.kind = false
    local seen = {}
    for _, m in ipairs(members) do
      seen[m.key] = true
      local kind = kind_of[m.key]
      local text = m.label
      if kind then
        local name = NS.Raid.ChoiceName(build.id, m.key, choice)
        text = kind.label .. ": |cffffffff" .. (name or "none") .. "|r"
      elseif named and named[m.key] then
        text = m.label .. ": |cffffffff" .. named[m.key] .. "|r"
      end
      rows[#rows + 1] = { text = text, key = m.key, kind = kind, on = not db.raid_off[m.key] and not (kind and choice[m.key] == 0) }
    end
    for _, kind in ipairs(kinds) do
      if not seen[kind.key] then
        local name = (choice[kind.key] or 0) ~= 0 and NS.Raid.ChoiceName(build.id, kind.key, choice) or nil
        rows[#rows + 1] = { text = kind.label .. ": |cffffffff" .. (name or "none") .. "|r", key = kind.key, kind = kind, extra = true, on = name ~= nil }
      end
    end
    pick.hint:SetText(wide and "Ticked ones count in the fight. Change picks which flask, food or potion it is." or "Ticked ones count in the fight. Untick one to leave it out.")
  end
  pick.title:SetText(label)
  local shown = math.min(#rows, PICK_ROWS)
  local width = wide and 400 or 260
  for i, box in ipairs(pick.rows) do
    local r = rows[i]
    box.row = r
    if r then
      box.label:SetText(r.text)
      box.label:SetWidth(width - (r.kind and 118 or 46))
      box:SetChecked(r.on and true or false)
      if r.kind then
        box.change:ClearAllPoints()
        box.change:SetPoint("LEFT", box, "LEFT", width - 84, 0)
        box.change:Show()
      else
        box.change:Hide()
      end
      box:Show()
    else
      box.change:Hide()
      box:Hide()
    end
  end
  pick.hint:SetWidth(width - 24)
  pick:SetSize(width, 52 + shown * 20 + 36)
  pick:ClearAllPoints()
  pick:SetPoint("TOPLEFT", ui, "TOPLEFT", LEFT + LEFT_W + 6, -80)
  pick.all:ClearAllPoints()
  pick.all:SetPoint("BOTTOMLEFT", 12, 10)
  pick.none:ClearAllPoints()
  pick.none:SetPoint("LEFT", pick.all, "RIGHT", 8, 0)
  if pick.kind then
    pick.all:SetText("Back")
    pick.none:Hide()
  else
    pick.all:SetText("Tick all")
    pick.none:Show()
  end
  pick:Show()
end

local function Check(label, title, body, on_click)
  local box = CreateFrame("CheckButton", nil, ui, "UICheckButtonTemplate")
  box:SetSize(24, 24)
  box.label = Text(box, "GameFontHighlightSmall")
  box.label:SetPoint("LEFT", box, "RIGHT", 2, 0)
  box.label:SetText(label)
  box:SetScript("OnClick", function(self)
    on_click(self:GetChecked() and true or false)
    Refresh()
  end)
  Tip(box, title, body)
  return box
end

local function Build()
  ui = CreateFrame("Frame", "SpecSimFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  ui:SetSize(WIDTH, 540)
  ui:SetPoint("CENTER")
  ui:SetFrameStrata("DIALOG")
  ui:SetMovable(true)
  ui:EnableMouse(true)
  ui:RegisterForDrag("LeftButton")
  ui:SetScript("OnDragStart", ui.StartMoving)
  ui:SetScript("OnDragStop", ui.StopMovingOrSizing)
  ui:SetClampedToScreen(true)
  if ui.SetBackdrop then
    ui:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    ui:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
    ui:SetBackdropBorderColor(0.6, 0.5, 0.25, 1)
  else
    Fill(ui, 0.05, 0.05, 0.07, 0.95)
  end
  tinsert(UISpecialFrames, "SpecSimFrame")

  local title = Text(ui, "GameFontNormalLarge", GOLD)
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetText("SpecSim")
  local version = Text(ui, "GameFontDisableSmall")
  version:SetPoint("LEFT", title, "RIGHT", 8, -1)
  local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  version:SetText(meta and meta(ADDON, "Version") or "")
  local close = CreateFrame("Button", nil, ui, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  local divider = ui:CreateTexture(nil, "ARTWORK")
  divider:SetColorTexture(0.6, 0.5, 0.25, 0.35)
  divider:SetWidth(1)
  divider:SetPoint("TOPLEFT", RIGHT - 9, -40)
  divider:SetPoint("BOTTOMLEFT", RIGHT - 9, 12)

  -- left column: what to simulate ---------------------------------------------------------
  ui.builds = {}
  for i, build in ipairs(NS.Builds) do
    local b = CreateFrame("Button", nil, ui)
    b:SetSize(96, 22)
    b.fill = Fill(b, 1, 0.82, 0.25, 0.08)
    b.label = Text(b, "GameFontHighlightSmall")
    b.label:SetPoint("CENTER")
    b.label:SetWidth(94)
    b.label:SetJustifyH("CENTER")
    b.label:SetWordWrap(false)
    b.label:SetText(build.name)
    b.build = build
    b:SetScript("OnClick", function()
      if NS.Runner.Job() then return end
      db.build = build.id
      view = "result"
      Refresh("")
      if NS.SheetRefresh then NS.SheetRefresh() end
    end)
    Tip(b, build.name .. " " .. (NS.ClassNames[build.class] or build.class), function()
      return (build.note and (build.note .. " ") or "")
        .. "Matches the reference engine to within " .. build.checked .. "% on the same character."
    end)
    ui.builds[i] = b
  end
  ui.mine = Check("Use my character: stats, weapons and gear", "Use my character",
    "On: the fights use the attack power or spell power, crit, hit, Intellect, Spirit and mana on your character sheet right now, "
    .. "the damage and speed of the weapons you hold, and the procs, on-use effects, enchants and set bonuses of what you wear. "
    .. "Off: a standard level 60 character in raid gear.",
    function(on) db.my_stats = on end)
  ui.talents = Check("Use my talents", "Use my talents",
    "On: every talent of yours that differs from the build's standard talents is counted. The rotation stays the build's own, "
    .. "so pick the build closest to how you play. Off: the build's standard talents.",
    function(on) db.my_talents = on end)
  ui.raid = {}
  for _, g in ipairs(NS.Raid.Groups) do
    local box = Check(g.label, g.label, g.tip, function(on) db.raid[g.id] = on end)
    box.plain_label = g.label
    box.choose = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
    box.choose:SetSize(70, 20)
    box.choose:SetPoint("LEFT", box, "LEFT", LEFT_W - 74, 0)
    box.choose:SetText("Choose")
    box.choose:SetScript("OnClick", function()
      if pick_ui and pick_ui:IsShown() and pick_ui.group == g.id then pick_ui:Hide() else ShowPick(g.id) end
    end)
    Tip(box.choose, g.label, "Opens the list of this group, to leave single ones out of the fight.")
    ui.raid[g.id] = box
  end
  ui.run = CreateFrame("Button", nil, ui, "UIPanelButtonTemplate")
  ui.run:SetSize(76, 24)
  ui.run:SetText("Run")
  ui.run:SetScript("OnClick", Run)
  ui.rank = CreateFrame("Button", nil, ui, "UIPanelButtonTemplate")
  ui.rank:SetSize(124, 24)
  ui.rank:SetText("Rank my builds")
  ui.rank:SetScript("OnClick", Rank)
  Tip(ui.rank, "Rank my builds",
    "Simulates every damage build of your class on your stats and gear, each with its own standard talents and rotation, and lists them by DPS.")
  ui.gear = CreateFrame("Button", nil, ui, "UIPanelButtonTemplate")
  ui.gear:SetSize(84, 24)
  ui.gear:SetText("Gear")
  ui.gear:SetScript("OnClick", function() NS.Armory.Toggle() end)
  Tip(ui.gear, "Gear",
    "Opens a window with what you wear. Pick a slot, then an item from the list of everything your class can wear there, and it is simulated in place of your own.")
  ui.progress = CreateFrame("StatusBar", nil, ui)
  ui.progress:SetSize(LEFT_W, 6)
  ui.progress:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
  ui.progress:SetStatusBarColor(1, 0.82, 0.25, 0.9)
  ui.progress:SetMinMaxValues(0, 1)
  Fill(ui.progress, 1, 1, 1, 0.08)
  ui.status = Text(ui, "GameFontHighlightSmall", GREY)
  ui.status:SetWidth(LEFT_W)
  ui.status:SetWordWrap(false)
  ui.sheet = Text(ui, "GameFontDisableSmall")
  ui.sheet:SetWidth(LEFT_W)
  ui.sheet:SetHeight(88)
  ui.sheet:SetJustifyV("TOP")
  ui.hint = Text(ui, "GameFontDisableSmall")
  ui.hint:SetWidth(LEFT_W)
  ui.hint:SetJustifyV("TOP")
  ui.hint:SetText("Gear opens a list of items to try in each slot. Shift + right-click any item to simulate it in place of what you wear.")

  -- right column: the result ----------------------------------------------------------------
  local y = -42
  ui.dps = Text(ui, "GameFontNormalHuge", GOLD)
  ui.dps:SetPoint("TOPLEFT", RIGHT, y)
  y = y - 28
  ui.detail = Text(ui, "GameFontHighlightSmall", GREY)
  ui.detail:SetPoint("TOPLEFT", RIGHT, y)
  ui.detail:SetWidth(RIGHT_W)
  ui.detail:SetHeight(26)
  ui.detail:SetJustifyV("TOP")
  y = y - 30
  ui.notes = Text(ui, "GameFontDisableSmall")
  ui.notes:SetPoint("TOPLEFT", RIGHT, y)
  ui.notes:SetWidth(RIGHT_W)
  ui.notes:SetHeight(48)
  ui.notes:SetJustifyV("TOP")
  y = y - 52

  ui.head = Text(ui, "GameFontNormal", GOLD)
  ui.head:SetPoint("TOPLEFT", RIGHT, y)
  ui.head:SetText("Damage by spell")
  y = y - 18
  ui.spells = {}
  for i = 1, SPELL_ROWS do
    local row = CreateFrame("Frame", nil, ui)
    row:SetSize(RIGHT_W, 18)
    row:SetPoint("TOPLEFT", RIGHT, y - (i - 1) * 19)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT")
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = Text(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", 22, 0)
    row.name:SetWidth(150)
    row.name:SetWordWrap(false)
    row.bar = row:CreateTexture(nil, "ARTWORK")
    row.bar:SetColorTexture(1, 0.82, 0.25, 0.55)
    row.bar:SetHeight(10)
    row.bar:SetPoint("LEFT", 178, 0)
    row.value = Text(row, "GameFontHighlightSmall")
    row.value:SetPoint("RIGHT")
    row:Hide()
    ui.spells[i] = row
  end
  y = y - SPELL_ROWS * 19 - 8

  ui.head2 = Text(ui, "GameFontNormal", GOLD)
  ui.head2:SetPoint("TOPLEFT", RIGHT, y)
  ui.head2:SetText("What each stat is worth")
  ui.stats_x, ui.stats_y = RIGHT, y
  y = y - 18
  ui.stats = {}
  for i = 1, STAT_ROWS do
    local row = CreateFrame("Frame", nil, ui)
    row:SetSize(RIGHT_W, 16)
    row:SetPoint("TOPLEFT", RIGHT, y - (i - 1) * 17)
    row.name = Text(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT")
    row.value = Text(row, "GameFontHighlightSmall")
    row.value:SetPoint("LEFT", 120, 0)
    row.ratio = Text(row, "GameFontDisableSmall")
    row.ratio:SetPoint("RIGHT")
    row:Hide()
    ui.stats[i] = row
  end
  ui:Hide()
  ui:SetScript("OnShow", function() ForgetSpec() Refresh() end)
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

local function Toggle()
  if not ui then Build() end
  if ui:IsShown() then ui:Hide() else ui:Show() end
end

local function Flip(key, label)
  db[key] = not db[key]
  Print(label .. " now " .. (db[key] and "on." or "off."))
end

SLASH_SPECSIM1 = "/specsim"
SLASH_SPECSIM2 = "/ssim"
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
    NS.Armory.Toggle()
  elseif cmd == "debug" then
    Print("build " .. tostring(db.build) .. ", class " .. tostring(NS.player_class))
    for _, line in ipairs(NS.Talents.Debug(db.build)) do Print(line) end
    if NS.Compare and NS.Compare.Debug then NS.Compare.Debug() end
  elseif cmd == "click" then
    Flip("click", "comparing an item with Shift + right-click is")
  else
    Print("/specsim opens the window. /specsim run starts a run and /specsim rank ranks your builds. "
      .. "/specsim compare [item link] simulates an item in place of what you wear (so does Shift + right-click on an item). "
      .. "/specsim fights 400 sets the fights per measurement (more is steadier and slower). "
      .. "/specsim speed 4 sets the milliseconds used per frame. "
      .. "/specsim tooltip, /specsim sheet and /specsim click turn the tooltip line, the character sheet values and the click on or off.")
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
