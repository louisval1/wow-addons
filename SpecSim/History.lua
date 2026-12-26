-- SpecSim: the history of what you simulated, so that runs can be compared with each other.
-- Every finished run and every gear simulation adds a line; the panel lists them newest first.

local _, NS = ...
NS = NS or _G.SpecSimNS

local History = {}
NS.History = History

local KEEP = 60
local ROWS, ROW_H = 17, 24
local ui
local state = { offset = 0 }

local function list_of(build_id)
  local db = NS.db
  if not db or not build_id then return {} end
  db.history = type(db.history) == "table" and db.history or {}
  db.history[build_id] = db.history[build_id] or {}
  return db.history[build_id]
end

-- entry: { label =, value = (DPS, TPS or HPS), err =, kind = "run" | "gear", detail = }
function History.Add(build_id, entry)
  if not entry or type(entry.value) ~= "number" then return end
  local list = list_of(build_id)
  entry.at = time and time() or 0
  table.insert(list, 1, entry)
  -- the line everything is compared with moves along as lines are added above it
  local db = NS.db
  db.history_base = db.history_base or {}
  if db.history_base[build_id] then db.history_base[build_id] = db.history_base[build_id] + 1 end
  while #list > KEEP do
    list[#list] = nil
    if (db.history_base[build_id] or 0) > #list then db.history_base[build_id] = nil end
  end
  History.Refresh()
end

-- The line the others are measured against: the one you clicked, else your newest plain run.
local function base_of(build_id, list)
  local pinned = NS.db.history_base and NS.db.history_base[build_id]
  if pinned and list[pinned] then return pinned, true end
  for i, e in ipairs(list) do
    if e.kind == "run" then return i, false end
  end
  return nil, false
end

local function clock(at)
  if not at or at == 0 or type(date) ~= "function" then return "" end
  local today = date("%d %b") == date("%d %b", at)
  return today and date("%H:%M", at) or date("%d %b", at)
end

function History.Refresh()
  if not ui or not ui:IsVisible() then return end
  local W = NS.W
  local C = W.COLORS
  local build = NS.FindBuild(NS.db.build)
  local list = list_of(build and build.id)
  local unit = NS.Unit(build)
  local base, pinned = base_of(build and build.id, list)
  local from = base and list[base] or nil
  state.offset = math.max(0, math.min(state.offset, math.max(0, #list - ROWS)))
  for i = 1, ROWS do
    local row = ui.rows[i]
    local index = state.offset + i
    local e = list[index]
    if e then
      row.index = index
      row.entry = e
      row.when:SetText(clock(e.at))
      row.name:SetText(e.label or "")
      row.name:SetTextColor(unpack(e.kind == "run" and C.text or W.GOOD))
      row.value:SetText(string.format("%.0f", e.value))
      if index == base then
        row.gain:SetText(pinned and "compared" or "your gear")
        row.gain:SetTextColor(unpack(C.sub))
      elseif from then
        local d = e.value - from.value
        local noise = ((e.err or 0) + (from.err or 0)) * 2
        row.gain:SetText(string.format("%+.1f", d))
        row.gain:SetTextColor(unpack(d > noise and W.GOOD or (d < -noise and W.BAD or C.text)))
      else
        row.gain:SetText("")
      end
      row.is_base = index == base
      row.shape:SetColor(row.is_base and C.accent or C.hover, row.is_base and 0.18 or (row.hovered and 1 or 0))
      row:Show()
    else
      row.entry = nil
      row:Hide()
    end
  end
  ui.scroll:Set(state.offset, ROWS, #list)
  ui.empty:SetShown(#list == 0)
  ui.head_value:SetText(unit)
  ui.clear:Enable2(#list > 0)
end

function History.Build(parent, width, height)
  local W = NS.W
  local C = W.COLORS
  ui = CreateFrame("Frame", nil, parent)
  ui:SetAllPoints()
  local sub = W.Text(ui, 11, C.sub)
  sub:SetPoint("TOPLEFT", 0, -28)
  sub:SetText("Every run and gear simulation, newest first.")
  local sub2 = W.Text(ui, 11, C.sub)
  sub2:SetPoint("TOPLEFT", 0, -44)
  sub2:SetText("Click a line to compare all the others with it.")

  local top = 74
  local head = W.Text(ui, 10, C.sub, true)
  head:SetPoint("TOPLEFT", 8, -top)
  head:SetText("WHEN")
  local head2 = W.Text(ui, 10, C.sub, true)
  head2:SetPoint("TOPLEFT", 60, -top)
  head2:SetText("WHAT")
  ui.head_value = W.Text(ui, 10, C.sub, true)
  ui.head_value:SetPoint("TOPRIGHT", -96, -top)
  ui.head_value:SetJustifyH("RIGHT")
  local head4 = W.Text(ui, 10, C.sub, true)
  head4:SetPoint("TOPRIGHT", -20, -top)
  head4:SetJustifyH("RIGHT")
  head4:SetText("CHANGE")

  local list = CreateFrame("Frame", nil, ui)
  list:SetPoint("TOPLEFT", 0, -top - 18)
  list:SetSize(width, ROWS * ROW_H)
  list:EnableMouseWheel(true)
  local function scroll_to(at)
    state.offset = at
    History.Refresh()
  end
  list:SetScript("OnMouseWheel", function(_, direction) scroll_to(state.offset - direction * 3) end)
  ui.scroll = W.ScrollBar(list, ROWS * ROW_H, scroll_to)
  ui.scroll:SetPoint("TOPRIGHT", 0, 0)
  ui.rows = {}
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, list)
    row:SetSize(width - 12, ROW_H - 2)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    row.shape = W.Shape(row, "Round", C.hover, 0, 5)
    row.when = W.Text(row, 10, C.sub)
    row.when:SetPoint("LEFT", 8, 0)
    row.name = W.Text(row, 11)
    row.name:SetPoint("LEFT", 60, 0)
    row.name:SetWidth(width - 12 - 60 - 160)
    row.name:SetWordWrap(false)
    row.value = W.Text(row, 12, C.text, true)
    row.value:SetPoint("RIGHT", -84, 0)
    row.value:SetJustifyH("RIGHT")
    row.gain = W.Text(row, 11, C.sub, true)
    row.gain:SetPoint("RIGHT", -8, 0)
    row.gain:SetJustifyH("RIGHT")
    row:SetScript("OnClick", function(self)
      local build = NS.FindBuild(NS.db.build)
      if not build or not self.entry then return end
      NS.db.history_base = NS.db.history_base or {}
      -- a click on the line already compared with gives the choice back to your newest plain run
      NS.db.history_base[build.id] = (not self.is_base) and self.index or nil
      History.Refresh()
    end)
    row:SetScript("OnEnter", function(self)
      self.hovered = true
      if not self.is_base then self.shape:SetColor(C.hover, 1) end
      local e = self.entry
      if e then
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(e.label or "", 1, 1, 1)
        GameTooltip:AddLine(string.format("%.1f %s, give or take %.1f", e.value, NS.Unit(NS.FindBuild(NS.db.build)), (e.err or 0) * 2),
          0.75, 0.8, 0.86)
        if e.detail and e.detail ~= "" then GameTooltip:AddLine(e.detail, 0.75, 0.8, 0.86, true) end
        GameTooltip:Show()
      end
    end)
    row:SetScript("OnLeave", function(self)
      self.hovered = false
      if not self.is_base then self.shape:SetColor(C.hover, 0) end
      GameTooltip:Hide()
    end)
    row:Hide()
    ui.rows[i] = row
  end
  ui.empty = W.Text(ui, 11, C.sub)
  ui.empty:SetPoint("TOPLEFT", 8, -top - 26)
  ui.empty:SetText("Nothing yet. Press Run, or simulate gear picks.")

  ui.clear = W.Button(ui, "Clear history", 130, "plain", function()
    local build = NS.FindBuild(NS.db.build)
    if build then
      NS.db.history[build.id] = {}
      if NS.db.history_base then NS.db.history_base[build.id] = nil end
    end
    state.offset = 0
    History.Refresh()
  end)
  ui.clear:SetPoint("BOTTOMLEFT", 0, 0)
  ui:SetScript("OnShow", History.Refresh)
  return ui
end
