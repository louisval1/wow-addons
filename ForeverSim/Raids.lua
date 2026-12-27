-- Forever-Sim: the "Raid upgrades" panel. Pick one of the raids, and the likeliest of its drops
-- are fought with one at a time; the five that gain most are listed.
local _, NS = ...
local Raids = {}
NS.Raids = Raids
local ui
local state = { raid = "hyjal", note = "" }

function Raids.Refresh()
  if not ui or not ui:IsVisible() then return end
  local W = NS.W
  local C = W.COLORS
  local Armory = NS.Armory
  local build = NS.FindBuild(NS.db.build)
  for _, b in ipairs(ui.raids) do
    b.kind = b.key == state.raid and "main" or "field"
    b:Paint()
  end
  local busy = NS.Runner.Job() ~= nil
  ui.go:Enable2(build ~= nil and not busy)
  local found = build and Armory.raid_results[build.id] and Armory.raid_results[build.id][state.raid]
  for i, row in ipairs(ui.rows) do
    local r = found and found.rows[i]
    row.entry = r
    if r then
      row.icon:SetTexture(Armory.IconOf(r.item[1]))
      row.name:SetText(r.item[2])
      row.name:SetTextColor(Armory.QualityColor(r.item[1]))
      row.where:SetText(Armory.SlotName(r.slot) .. (r.who ~= "" and (", " .. r.who) or ""))
      if math.abs(r.value) <= (r.err or 0) * 2 then
        row.gain:SetText("no clear gain")
        row.gain:SetTextColor(unpack(C.sub))
      else
        row.gain:SetText(string.format("%+.1f", r.value))
        if r.value > 0 then row.gain:SetTextColor(0.66, 0.84, 0.44) else row.gain:SetTextColor(unpack(C.bad)) end
      end
      row:Show()
    else
      row:Hide()
    end
  end
  local line
  if state.note ~= "" then
    line = state.note
  elseif busy then
    line = "Fighting with this raid's drops, one at a time..."
  elseif found and #found.rows > 0 then
    line = string.format("The best %d of the %d drops tried (%d fit your build). Change in %s against what you wear, each one alone.",
      #found.rows, found.tried, found.of, NS.Unit(build))
  else
    line = "Pick a raid and press Find upgrades. Items above the item level limit of the gear panel are left out."
  end
  ui.note:SetText(line)
end

function Raids.Build(parent, width, height)
  local W = NS.W
  local C = W.COLORS
  ui = CreateFrame("Frame", nil, parent)
  ui:SetAllPoints()
  local sub = W.Text(ui, 11, C.sub)
  sub:SetPoint("TOPLEFT", 0, -28)
  sub:SetText("Which drops of a raid would help you most.")
  ui.raids = {}
  local each = math.floor((width - 12 - 16) / 3)
  for i, raid in ipairs(NS.Armory.Raids) do
    local b = W.Button(ui, raid.name, each, "field", function()
      state.raid, state.note = raid.key, ""
      Raids.Refresh()
    end)
    b.key = raid.key
    b:SetHeight(32)
    b:SetPoint("TOPLEFT", (i - 1) * (each + 8), -52)
    ui.raids[i] = b
  end
  ui.go = W.Button(ui, "Find upgrades", 150, "main", function()
    state.note = ""
    local ok, why = NS.Armory.SimulateRaid(state.raid)
    if not ok then state.note = why or "" end
    Raids.Refresh()
  end)
  ui.go:SetHeight(34)
  ui.go:SetPoint("TOPLEFT", 0, -96)
  ui.note = W.Text(ui, 11, C.sub)
  ui.note:SetPoint("TOPLEFT", 0, -142)
  ui.note:SetWidth(width - 16)
  ui.note:SetJustifyH("LEFT")
  ui.note:SetSpacing(2)
  ui.rows = {}
  for i = 1, 5 do
    local row = CreateFrame("Button", nil, ui)
    row:SetSize(width - 12, 46)
    row:SetPoint("TOPLEFT", 0, -186 - (i - 1) * 50)
    row.shape = W.Shape(row, "Round", C.card, 0.9, 6)
    row.rank = W.Text(row, 13, C.sub, true)
    row.rank:SetPoint("LEFT", 10, 0)
    row.rank:SetText(tostring(i))
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(32, 32)
    row.icon:SetPoint("LEFT", 30, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.name = W.Text(row, 12)
    row.name:SetPoint("TOPLEFT", 72, -7)
    row.name:SetWidth(width - 12 - 72 - 110)
    row.name:SetWordWrap(false)
    row.name:SetJustifyH("LEFT")
    row.where = W.Text(row, 10, C.sub)
    row.where:SetPoint("TOPLEFT", 72, -25)
    row.where:SetWidth(width - 12 - 72 - 110)
    row.where:SetWordWrap(false)
    row.where:SetJustifyH("LEFT")
    row.gain = W.Text(row, 13, C.text, true)
    row.gain:SetPoint("RIGHT", -12, 0)
    row.gain:SetJustifyH("RIGHT")
    row:SetScript("OnEnter", function(self) if self.entry then NS.Armory.ShowTip(self, self.entry.item[1]) end end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:Hide()
    ui.rows[i] = row
  end
  ui:SetScript("OnShow", Raids.Refresh)
  return ui
end
