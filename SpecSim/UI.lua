-- SpecSim: the window (/specsim), the slash command and the saved settings.
local ADDON, NS = ...

local WIDTH, HEIGHT = 464, 772
local GOLD, GREY, GREEN, RED = { 1, 0.82, 0.25 }, { 0.62, 0.62, 0.62 }, { 0.5, 0.83, 0.36 }, { 1, 0.42, 0.35 }
local SPELL_ROWS, STAT_ROWS = 9, 6
local ui, db
local player_class

local DEFAULTS = { fights = 400, budget = 4, my_stats = true, tooltip = true, results = {} }

local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffffd040SpecSim|r: " .. msg) end
NS.Print = Print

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
    if body then GameTooltip:AddLine(body, 1, 1, 1, true) end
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

local function UsesMyStats(build)
  return db.my_stats and build and build.class == player_class
end

local function ShowResult(result)
  local build = CurrentBuild()
  if not result then
    ui.dps:SetText("")
    ui.detail:SetText("Press Run to simulate this build.")
    ui.gear:SetText("")
    for _, row in ipairs(ui.spells) do row:Hide() end
    for _, row in ipairs(ui.stats) do row:Hide() end
    return
  end
  ui.dps:SetText(string.format("%.0f DPS", result.dps))
  ui.detail:SetText(string.format("Give or take %.1f, from %d fights of about two minutes on one raid boss%s.",
    (result.err or 0) * 2, result.fights or 0, result.mine and ", with your stats" or ", standard character"))
  if result.gear then
    ui.gear:SetText("Your gear: " .. result.gear .. ".")
  elseif result.mine then
    ui.gear:SetText("Your gear's special effects are not known for this build, so the standard ones were used.")
  else
    ui.gear:SetText("")
  end
  for i, row in ipairs(ui.spells) do
    local s = result.spells and result.spells[i]
    if s then
      local name, icon = SpellLabel(s)
      row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
      row.name:SetText(name)
      row.bar:SetWidth(math.max(1, 150 * s.share / math.max(result.spells[1].share, 0.0001)))
      row.value:SetText(string.format("%.1f%%", s.share * 100))
      row:Show()
    else
      row:Hide()
    end
  end
  local top = 0
  for _, w in ipairs(result.weights or {}) do
    if w.key == "SpellDamage" then top = w.value end
  end
  for i, row in ipairs(ui.stats) do
    local w = result.weights and result.weights[i]
    if w then
      row.name:SetText(w.label)
      local color = w.value > w.err * 2 and GREEN or GREY
      row.value:SetTextColor(color[1], color[2], color[3])
      row.value:SetText(string.format("%+.2f DPS per %s", w.value, w.unit))
      if top > 0 and w.unit == "point" then
        row.ratio:SetText(string.format("= %.2f spell power", w.value / top))
      elseif top > 0 then
        row.ratio:SetText(string.format("= %.0f spell power", w.value / top))
      else
        row.ratio:SetText("")
      end
      row:Show()
    else
      row:Hide()
    end
  end
end

local function Refresh()
  if not ui then return end
  local build = CurrentBuild()
  for _, b in ipairs(ui.builds) do
    local chosen = b.build.id == db.build
    b.fill:SetColorTexture(1, 0.82, 0.25, chosen and 0.35 or 0.08)
    local own = b.build.class == player_class
    b.label:SetTextColor(own and 1 or 0.75, own and 1 or 0.75, own and 1 or 0.75)
  end
  local own = build and build.class == player_class
  ui.mine:SetChecked(db.my_stats and own)
  if own then ui.mine:Enable() else ui.mine:Disable() end
  ui.mine.label:SetTextColor(own and 1 or 0.5, own and 1 or 0.5, own and 1 or 0.5)
  if UsesMyStats(build) then
    ui.sheet:SetText("Your stats now: " .. NS.Stats.Describe(NS.Stats.Read(), build) .. ".")
  elseif build then
    ui.sheet:SetText("Using the standard level 60 raid character for this build"
      .. (own and "." or ", because it is not your class."))
  else
    ui.sheet:SetText("")
  end
  local job = NS.Runner.Job()
  if job then
    ui.run:SetText("Stop")
    ui.progress:SetValue(job.done / math.max(1, job.total))
    if job.waiting then
      ui.status:SetText("Paused while you are in combat.")
    else
      ui.status:SetText(string.format("%s: %d of %d fights", job.stage, job.done, job.total))
    end
    if job.dps then ui.dps:SetText(string.format("%.0f DPS", job.dps)) end
  else
    ui.run:SetText("Run")
    ui.progress:SetValue(0)
    ShowResult(build and db.results[build.id])
  end
end
NS.Refresh = Refresh

local function Done(job)
  if job.error then
    Print("the simulation stopped on an error: " .. job.error)
    ui.status:SetText("Stopped on an error. See the chat window.")
    Refresh()
    return
  end
  if job.try_item then
    -- a single item was tried on top of the last run: keep that run, add this item's value
    local e = job.effects and job.effects[job.try_item]
    local result = db.results[job.build]
    if e and result then
      result.tried = result.tried or {}
      result.tried[job.try_item] = e
      Print(string.format("%s's special effect is worth %+.1f DPS (give or take %.1f) for %s. Its tooltip now counts it.",
        job.try_link or "that item", e.value, e.err * 2, (NS.FindBuild(job.build) or {}).name or job.build))
    end
    Refresh()
    ui.status:SetText("Item tried.")
    return
  end
  local weights = {}
  for _, w in ipairs(job.weights) do weights[#weights + 1] = w end
  db.results[job.build] = {
    dps = job.dps, err = job.err, fights = job.fights, spells = job.spells, weights = weights,
    mine = job.sheet ~= nil, sheet = job.sheet, seconds = job.elapsed, cpu = job.cpu,
    gear = job.gear and NS.Worn.Describe(job.gear) or nil, effects = job.effects or {},
  }
  Refresh()
  ui.status:SetText(string.format("Done in %.0f seconds (%.1f ms per fight).", job.elapsed, job.cpu / math.max(1, job.done)))
end

-- Measure the special effect of one item you do not wear, on top of your gear.
local function Try(link)
  local id = tonumber((link or ""):match("item:(%d+)"))
  local build = CurrentBuild()
  if not id then
    Print("type /specsim try, then shift-click an item so its link lands in the chat line, and press Enter.")
    return
  end
  if not build or build.class ~= player_class or not db.results[build.id] then
    Print("run the simulation for one of your own builds first.")
    return
  end
  if not NS.Worn.Has(build.id, id) then
    Print("that item has no special effect that changes damage for " .. build.name .. ". Its stats are all that count.")
    return
  end
  if NS.Runner.Job() then
    Print("a run is going. Try the item when it is done.")
    return
  end
  local sheet = UsesMyStats(build) and NS.Stats.Read() or nil
  local job, problem = NS.Runner.Start({
    build = build.id, fights = db.fights, budget = db.budget, sheet = sheet, weights = false,
    worn = sheet and NS.Worn.Read() or NS.Worn.Standard(build.id), try_item = id,
    on_update = Refresh, on_done = Done,
  })
  if not job then Print(problem) return end
  job.try_link = link:match("(|c.-|r)") or link
  Print("trying " .. job.try_link .. " in " .. db.fights * 2 .. " fights.")
  if ui then Refresh() end
end

local function Run()
  if NS.Runner.Job() then
    NS.Runner.Stop()
    ui.status:SetText("Stopped.")
    Refresh()
    return
  end
  local build = CurrentBuild()
  if not build then return end
  local sheet = UsesMyStats(build) and NS.Stats.Read() or nil
  local job, problem = NS.Runner.Start({
    build = build.id, fights = db.fights, budget = db.budget, sheet = sheet, weights = true,
    worn = sheet and NS.Worn.Read() or nil, measure_gear = true,
    on_update = Refresh, on_done = Done,
  })
  if not job then
    ui.status:SetText(problem)
    return
  end
  for _, row in ipairs(ui.spells) do row:Hide() end
  for _, row in ipairs(ui.stats) do row:Hide() end
  ui.detail:SetText("")
  Refresh()
end
NS.Run = Run

local function Build()
  ui = CreateFrame("Frame", "SpecSimFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  ui:SetSize(WIDTH, HEIGHT)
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

  -- builds, three to a row, your own class first
  ui.builds = {}
  local order = {}
  for _, b in ipairs(NS.Builds) do if b.class == player_class then order[#order + 1] = b end end
  for _, b in ipairs(NS.Builds) do if b.class ~= player_class then order[#order + 1] = b end end
  for i, build in ipairs(order) do
    local b = CreateFrame("Button", nil, ui)
    b:SetSize(105, 22)
    b:SetPoint("TOPLEFT", 16 + ((i - 1) % 4) * 109, -44 - math.floor((i - 1) / 4) * 25)
    b.fill = Fill(b, 1, 0.82, 0.25, 0.08)
    b.label = Text(b, "GameFontHighlightSmall")
    b.label:SetPoint("CENTER")
    b.label:SetText(build.name .. " " .. (NS.ClassNames[build.class] or build.class))
    b.build = build
    b:SetScript("OnClick", function()
      if NS.Runner.Job() then return end
      db.build = build.id
      ui.status:SetText("")
      Refresh()
    end)
    Tip(b, b.label:GetText(), "Matches the reference engine to within " .. build.checked .. "% on the same character.")
    ui.builds[i] = b
  end
  local y = -44 - math.ceil(#order / 4) * 25 - 4
  local pending = Text(ui, "GameFontDisableSmall")
  pending:SetPoint("TOPLEFT", 16, y)
  pending:SetWidth(WIDTH - 32)
  pending:SetText("Still to come: " .. table.concat(NS.Pending, ", ") .. ".")
  y = y - 30

  ui.mine = CreateFrame("CheckButton", nil, ui, "UICheckButtonTemplate")
  ui.mine:SetSize(24, 24)
  ui.mine:SetPoint("TOPLEFT", 12, y)
  ui.mine.label = Text(ui.mine, "GameFontHighlightSmall")
  ui.mine.label:SetPoint("LEFT", ui.mine, "RIGHT", 2, 0)
  ui.mine.label:SetText("Use my character's stats")
  ui.mine:SetScript("OnClick", function(self)
    db.my_stats = self:GetChecked() and true or false
    Refresh()
  end)
  Tip(ui.mine, "Use my character's stats",
    "On: the fights use the attack power or spell power, crit, hit, Intellect, Spirit and mana on your character sheet right now, buffs included. "
    .. "Weapon and shot builds also use the damage and speed of the weapons you hold. Talents, rotation and special gear effects are the standard ones for the build. Off: a standard raid-buffed level 60 character.")

  ui.run = CreateFrame("Button", nil, ui, "UIPanelButtonTemplate")
  ui.run:SetSize(90, 24)
  ui.run:SetPoint("TOPRIGHT", -16, y)
  ui.run:SetText("Run")
  ui.run:SetScript("OnClick", Run)
  y = y - 26

  ui.sheet = Text(ui, "GameFontDisableSmall")
  ui.sheet:SetPoint("TOPLEFT", 16, y)
  ui.sheet:SetWidth(WIDTH - 32)
  ui.sheet:SetHeight(36)
  ui.sheet:SetJustifyV("TOP")
  y = y - 40

  ui.progress = CreateFrame("StatusBar", nil, ui)
  ui.progress:SetSize(WIDTH - 32, 6)
  ui.progress:SetPoint("TOPLEFT", 16, y)
  ui.progress:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
  ui.progress:SetStatusBarColor(1, 0.82, 0.25, 0.9)
  ui.progress:SetMinMaxValues(0, 1)
  Fill(ui.progress, 1, 1, 1, 0.08)
  y = y - 10
  ui.status = Text(ui, "GameFontHighlightSmall", GREY)
  ui.status:SetPoint("TOPLEFT", 16, y)
  y = y - 20

  ui.dps = Text(ui, "GameFontNormalHuge", GOLD)
  ui.dps:SetPoint("TOPLEFT", 16, y)
  y = y - 28
  ui.detail = Text(ui, "GameFontHighlightSmall", GREY)
  ui.detail:SetPoint("TOPLEFT", 16, y)
  ui.detail:SetWidth(WIDTH - 32)
  y = y - 22
  ui.gear = Text(ui, "GameFontDisableSmall")
  ui.gear:SetPoint("TOPLEFT", 16, y)
  ui.gear:SetWidth(WIDTH - 32)
  ui.gear:SetHeight(24)
  ui.gear:SetJustifyV("TOP")
  ui.gear:SetJustifyH("LEFT")
  y = y - 28

  local head = Text(ui, "GameFontNormal", GOLD)
  head:SetPoint("TOPLEFT", 16, y)
  head:SetText("Damage by spell")
  y = y - 18
  ui.spells = {}
  for i = 1, SPELL_ROWS do
    local row = CreateFrame("Frame", nil, ui)
    row:SetSize(WIDTH - 32, 18)
    row:SetPoint("TOPLEFT", 16, y - (i - 1) * 19)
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

  local head2 = Text(ui, "GameFontNormal", GOLD)
  head2:SetPoint("TOPLEFT", 16, y)
  head2:SetText("What each stat is worth")
  y = y - 18
  ui.stats = {}
  for i = 1, STAT_ROWS do
    local row = CreateFrame("Frame", nil, ui)
    row:SetSize(WIDTH - 32, 16)
    row:SetPoint("TOPLEFT", 16, y - (i - 1) * 17)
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
  ui:SetScript("OnShow", Refresh)
end

local function Toggle()
  if not ui then Build() end
  if ui:IsShown() then ui:Hide() else ui:Show() end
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
  elseif cmd == "fights" and tonumber(arg) then
    db.fights = math.max(50, math.min(5000, math.floor(tonumber(arg))))
    Print("each run now uses " .. db.fights .. " fights per measurement.")
  elseif cmd == "speed" and tonumber(arg) then
    db.budget = math.max(1, math.min(12, tonumber(arg)))
    Print("the simulation may now use " .. db.budget .. " ms of each frame.")
  elseif cmd == "try" then
    if not ui then Build() end
    Try((msg or ""):match("^%S+%s+(.+)$"))
  elseif cmd == "tooltip" then
    db.tooltip = not db.tooltip
    Print("the DPS line on item tooltips is now " .. (db.tooltip and "on." or "off."))
  else
    Print("/specsim opens the window. /specsim run starts a run. /specsim fights 300 sets the fights per measurement "
      .. "(more is steadier and slower). /specsim speed 4 sets the milliseconds used per frame. /specsim tooltip turns the item line on or off. /specsim try [item link] measures the special effect of an item you do not wear.")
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
  NS.db = db
  player_class = select(2, UnitClass("player"))
  NS.player_class = player_class
  if not NS.FindBuild(db.build) then
    db.build = NS.Builds[1].id
    for _, b in ipairs(NS.Builds) do
      if b.class == player_class then db.build = b.id; break end
    end
  end
end)
