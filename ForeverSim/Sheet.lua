-- SpecSim: a number on each slot of the character sheet with what the item in it is worth,
-- from the stat values and item effects of the last run.
local _, NS = ...

local FRAMES = {
  [1] = "CharacterHeadSlot", [2] = "CharacterNeckSlot", [3] = "CharacterShoulderSlot", [5] = "CharacterChestSlot",
  [6] = "CharacterWaistSlot", [7] = "CharacterLegsSlot", [8] = "CharacterFeetSlot", [9] = "CharacterWristSlot",
  [10] = "CharacterHandsSlot", [11] = "CharacterFinger0Slot", [12] = "CharacterFinger1Slot",
  [13] = "CharacterTrinket0Slot", [14] = "CharacterTrinket1Slot", [15] = "CharacterBackSlot",
  [16] = "CharacterMainHandSlot", [17] = "CharacterSecondaryHandSlot", [18] = "CharacterRangedSlot",
}
local labels = {}

-- What each worn item is worth: { [slot] = value }, and the build it is for.
function NS.SheetValues()
  local db = NS.db
  local result = db and db.results and db.results[db.build]
  local build = db and NS.FindBuild(db.build)
  if not result or not result.mine or not result.weights or #result.weights == 0 then return nil end
  if not build or build.class ~= NS.player_class then return nil end
  local weights = {}
  for _, w in ipairs(result.weights) do weights[w.key] = w.value end
  local weapon_slot = build.kind ~= "caster" and not build.no_weapon and (build.ranged and 18 or 16) or nil
  local values = {}
  for slot in pairs(FRAMES) do
    local link = GetInventoryItemLink("player", slot)
    if link then
      local value = NS.ItemValue(link, weights, result.sheet, weapon_slot)
      local id = tonumber(link:match("item:(%d+)"))
      local e = id and result.effects and result.effects[id]
      if value then values[slot] = value + (e and e.value or 0) end
    end
  end
  return values, build
end

local function refresh()
  local db = NS.db
  local values = db and db.sheet_values and NS.SheetValues() or nil
  for slot, name in pairs(FRAMES) do
    local frame = _G[name]
    if frame and frame.CreateFontString then
      local label = labels[slot]
      if not label then
        label = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        label:SetPoint("BOTTOMRIGHT", -2, 2)
        label:SetTextColor(1, 0.82, 0.25)
        labels[slot] = label
      end
      local v = values and values[slot]
      if v and math.abs(v) >= 0.05 then
        label:SetText(string.format(math.abs(v) >= 100 and "%.0f" or "%.1f", v))
        label:Show()
      else
        label:Hide()
      end
    end
  end
end
local refresh_raw, sheet_broken = refresh, false
refresh = function()
  if sheet_broken then return end
  local ok, err = pcall(refresh_raw)
  if not ok then
    sheet_broken = true
    local chat = DEFAULT_CHAT_FRAME
    if chat and chat.AddMessage then
      chat:AddMessage("|cfff2d27aForever-Sim|r: the item values on the character sheet met an error and are off until you reload. Please report this line: " .. tostring(err))
    end
  end
end
NS.SheetRefresh = refresh

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
loader:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" and PaperDollFrame and PaperDollFrame.HookScript then
    PaperDollFrame:HookScript("OnShow", refresh)
  end
  if PaperDollFrame and PaperDollFrame.IsShown and PaperDollFrame:IsShown() then refresh() end
end)
