-- SpecSim: the gear window. What you wear, slot by slot, and for each slot a list of the items
-- your class can wear there. Pick one and it is simulated in place of what you wear.
local _, NS = ...
NS = NS or _G.SpecSimNS

local Armory = {}
NS.Armory = Armory

local SLOTS = {
  { 1, "Head", { head = true } }, { 2, "Neck", { neck = true } }, { 3, "Shoulders", { shoulder = true } },
  { 15, "Back", { back = true } }, { 5, "Chest", { chest = true } }, { 9, "Wrists", { wrist = true } },
  { 10, "Hands", { hands = true } }, { 6, "Waist", { waist = true } }, { 7, "Legs", { legs = true } },
  { 8, "Feet", { feet = true } }, { 11, "Ring 1", { finger = true } }, { 12, "Ring 2", { finger = true } },
  { 13, "Trinket 1", { trinket = true } }, { 14, "Trinket 2", { trinket = true } },
  { 16, "Main hand", { one = true, main = true, two = true } }, { 17, "Off hand", { off = true } },
  { 18, "Ranged", { ranged = true } },
}
Armory.Slots = SLOTS
local DUAL_WIELD = { WARRIOR = true, ROGUE = true, HUNTER = true, SHAMAN = true }
-- the stats of an item that the simulation can change
local KEYS = {
  "Strength", "Agility", "Intellect", "Spirit", "SpellDamage", "HealingPower", "MP5", "AttackPower",
  "SpellCritPercent", "SpellHitPercent", "PhysicalCritPercent", "PhysicalHitPercent", "Armor", "Defense",
  "DodgePercent", "ParryPercent", "BlockPercent", "BlockValue", "ArcaneDamage", "FireDamage", "FrostDamage",
  "HolyDamage", "NatureDamage", "ShadowDamage",
}

-- Items ----------------------------------------------------------------------------------
local lists, by_id = {}, {}
function Armory.Items(class)
  if lists[class] == nil then
    if NS.Worn and NS.Worn.Load then NS.Worn.Load(class) end
    local make = NS.Items and NS.Items[class]
    lists[class] = make and make() or false
    by_id[class] = {}
    for _, item in ipairs(lists[class] or {}) do by_id[class][item[1]] = item end
  end
  return lists[class] or nil
end

function Armory.Item(class, id)
  Armory.Items(class)
  return by_id[class] and by_id[class][id] or nil
end

local function fits(item, slot, class)
  local kind = item[3]
  for _, s in ipairs(SLOTS) do
    if s[1] == slot then
      if s[3][kind] then return true end
      return slot == 17 and kind == "one" and DUAL_WIELD[class] == true
    end
  end
  return false
end

-- An item's stats as this build takes them.
local function stats_of(item, build)
  local out, s = {}, item[5] or {}
  for _, k in ipairs(KEYS) do
    if s[k] then out[k] = s[k] end
  end
  -- "ranged attack power" on a bow counts for shot builds only
  if build.ranged and s.RangedAttackPower then out.AttackPower = s.RangedAttackPower end
  return out
end

local function worn_in(slot)
  local link = type(GetInventoryItemLink) == "function" and GetInventoryItemLink("player", slot) or nil
  local id, enchant
  if type(link) == "string" then
    id, enchant = link:match("item:(%d+):(%d*)")
    id, enchant = tonumber(id), tonumber(enchant)
  end
  return id, enchant, link
end

-- The stats of what is worn in a slot now.
local function old_stats(slot, build, sheet)
  local id, _, link = worn_in(slot)
  local known = id and Armory.Item(build.class, id)
  if known then return stats_of(known, build) end
  if link and NS.Compare and NS.Compare.Points then return NS.Compare.Points(link, build, sheet) end
  return {}
end

-- What changes on the character when `item` goes in `slot`. `memo` (optional) keeps what the
-- worn pieces give between calls for the same slot.
function Armory.Delta(item, slot, build, sheet, memo)
  memo = memo or {}
  memo.old = memo.old or old_stats(slot, build, sheet)
  local delta = {}
  for k, v in pairs(stats_of(item, build)) do delta[k] = v end
  for k, v in pairs(memo.old) do delta[k] = (delta[k] or 0) - v end
  -- a two-hander pushes the off hand out
  if slot == 16 and item[3] == "two" then
    memo.off = memo.off or old_stats(17, build, sheet)
    for k, v in pairs(memo.off) do delta[k] = (delta[k] or 0) - v end
  end
  for k, v in pairs(delta) do if v == 0 then delta[k] = nil end end
  return delta
end

-- A quick guess from the stat values of the last run (no special effects, no weapon damage).
function Armory.Estimate(delta, weights)
  if not weights then return nil end
  local total = 0
  for k, v in pairs(delta) do
    if weights[k] then total = total + weights[k] * v end
  end
  return total
end

local function weights_of(build)
  local db = NS.db
  local result = db and db.results and db.results[build.id]
  if not result or not result.mine or not result.weights or #result.weights == 0 then return nil end
  local w = {}
  for _, x in ipairs(result.weights) do w[x.key] = x.value end
  return w
end

-- The reference list also holds items this game does not have: the game is asked, where it can say.
local function in_game(id)
  local fn = C_Item and C_Item.DoesItemExistByID
  if type(fn) ~= "function" then return true end
  local ok, there = pcall(fn, id)
  return not ok or there ~= false
end

-- The items for a slot, best guess first. filter: part of a name, or nil.
function Armory.Candidates(slot, build, filter)
  local items = Armory.Items(build.class)
  if not items then return nil end
  local weights = weights_of(build)
  local worn = worn_in(slot)
  local out, memo = {}, {}
  local mine = weights and weights.WeaponDPS and Armory.worn_weapon_dps(slot) or 0
  filter = filter and filter ~= "" and filter:lower() or nil
  for _, item in ipairs(items) do
    if item[1] ~= worn and fits(item, slot, build.class) and (not filter or item[2]:lower():find(filter, 1, true))
      and in_game(item[1]) then
      local row = { item = item }
      if weights then
        row.estimate = Armory.Estimate(Armory.Delta(item, slot, build, nil, memo), weights)
        -- the weapon's own damage, where the build hits with this slot
        local w = item[6]
        if w and weights.WeaponDPS and slot == (build.ranged and 18 or 16) and w.speed > 0 then
          row.estimate = row.estimate + weights.WeaponDPS * ((w.min + w.max) / 2 / w.speed - mine)
        end
      end
      row.effect = NS.Worn and NS.Worn.Has and NS.Worn.Has(build.id, item[1]) or false
      out[#out + 1] = row
    end
  end
  table.sort(out, function(a, b)
    if weights and a.estimate ~= b.estimate then return a.estimate > b.estimate end
    if a.item[4] ~= b.item[4] then return a.item[4] > b.item[4] end
    return a.item[2] < b.item[2]
  end)
  return out, weights ~= nil
end

function Armory.worn_weapon_dps(slot)
  local w = NS.Stats.ReadWeapons()
  local x = slot == 18 and w.ranged or (slot == 17 and w.off or w.main)
  if not x or not x.speed or x.speed <= 0 then return 0 end
  return (x.min + x.max) / 2 / x.speed
end

-- The run's description of `item` in `slot`: the same form Compare.lua makes from an item link.
local function variant(item, slot, build, opts)
  local id, enchant = worn_in(slot)
  local list = {}
  for _, w in ipairs(opts.worn or {}) do
    local gone = w.slot == slot or (slot == 16 and item[3] == "two" and w.slot == 17)
    if not gone then list[#list + 1] = w end
  end
  -- the enchant of the piece it replaces is kept, as you would put it on again
  list[#list + 1] = { id = item[1], enchant = enchant, role = NS.Worn.Role(slot), slot = slot }
  local v = {
    key = item[1], label = item[2], worn = list, delta = Armory.Delta(item, slot, build, opts.sheet),
    against = id or 0, slot = slot, item = item,
  }
  if slot >= 16 and build.kind ~= "caster" and not build.no_weapon and item[6] then
    local s = {}
    for k, x in pairs(opts.sheet) do s[k] = x end
    local have = opts.sheet.weapons or {}
    s.weapons = { main = have.main, off = have.off, ranged = have.ranged }
    if slot == 16 then
      s.weapons.main = item[6]
      if item[3] == "two" then s.weapons.off = nil end
    elseif slot == 17 then
      s.weapons.off = item[6]
    else
      s.weapons.ranged = item[6]
    end
    local plan, why = NS.Stats.WeaponsFit(s.weapons, build)
    if not plan and why then return nil, why end
    v.sheet = s
  end
  return v
end

Armory.results = {}   -- [build id][slot][item id] = { value =, err =, dtps = }

-- Simulate each of `items` in `slot` in place of what is worn. Returns true, or nil and why not.
function Armory.Simulate(items, slot)
  local db = NS.db
  local build = NS.FindBuild(db.build)
  if not build or build.class ~= NS.player_class then return nil, "Pick one of your own class's builds first." end
  if not db.my_stats then return nil, "Tick \"Use my character\" first: an item is compared with what you wear." end
  if NS.Runner.Job() then return nil, "A run is going. Try again when it is done." end
  local opts = NS.RunOptions(build)
  local variants, why = {}, nil
  for _, item in ipairs(items) do
    local v, reason = variant(item, slot, build, opts)
    if v then variants[#variants + 1] = v else why = reason end
  end
  if #variants == 0 then return nil, why and ("That cannot be simulated: " .. why .. ".") or "Nothing to simulate." end
  opts.weights, opts.measure_gear, opts.variants = false, false, variants
  opts.on_update = function() NS.Refresh() if Armory.Refresh then Armory.Refresh() end end
  opts.on_done = function(job)
    if job.error then
      NS.Print("the gear simulation stopped on an error: " .. job.error)
    else
      Armory.results[job.build] = Armory.results[job.build] or {}
      local store = Armory.results[job.build]
      store[slot] = store[slot] or {}
      local result = db.results[job.build]
      local best
      for _, c in ipairs(job.compared or {}) do
        store[slot][c.key] = { value = c.value, err = c.err, dtps = c.other and c.other.dtps }
        if result then
          result.compared = result.compared or {}
          result.compared[c.key] = { value = c.value, err = c.err, slot = slot, against = c.variant.against }
        end
        if not best or c.value > best.value then best = c end
      end
      if best then
        NS.Print(string.format("%s in your %s: %+.1f %s (give or take %.1f) against what you wear.%s",
          best.variant.label, Armory.SlotName(slot):lower(), best.value, NS.Unit(build), best.err * 2,
          #job.compared > 1 and (" It is the best of the " .. #job.compared .. " simulated.") or ""))
      end
    end
    NS.Refresh("Gear simulated.")
    if Armory.Refresh then Armory.Refresh() end
  end
  local job, problem = NS.Runner.Start(opts)
  if not job then return nil, problem end
  NS.Refresh()
  return true
end

-- The run's description of several picks at once: picks[slot] = item.
local function set_variant(picks, build, opts)
  local slots = {}
  for slot in pairs(picks) do slots[#slots + 1] = slot end
  table.sort(slots)
  if #slots == 0 then return nil, "pick at least one item first" end
  local replaced = {}
  for _, slot in ipairs(slots) do
    replaced[slot] = true
    if slot == 16 and picks[slot][3] == "two" then replaced[17] = true end
  end
  local list = {}
  for _, w in ipairs(opts.worn or {}) do
    if not replaced[w.slot] then list[#list + 1] = w end
  end
  local delta, names = {}, {}
  local s = {}
  for k, x in pairs(opts.sheet) do s[k] = x end
  local have = opts.sheet.weapons or {}
  s.weapons = { main = have.main, off = have.off, ranged = have.ranged }
  local weapons_changed = false
  for _, slot in ipairs(slots) do
    local item = picks[slot]
    local _, enchant = worn_in(slot)
    list[#list + 1] = { id = item[1], enchant = enchant, role = NS.Worn.Role(slot), slot = slot }
    for k, v in pairs(Armory.Delta(item, slot, build, opts.sheet)) do delta[k] = (delta[k] or 0) + v end
    names[#names + 1] = item[2]
    if slot >= 16 and build.kind ~= "caster" and not build.no_weapon and item[6] then
      weapons_changed = true
      if slot == 16 then
        s.weapons.main = item[6]
        if item[3] == "two" then s.weapons.off = nil end
      elseif slot == 17 then
        s.weapons.off = item[6]
      else
        s.weapons.ranged = item[6]
      end
    end
  end
  local v = { key = "set", label = #names == 1 and names[1] or (#names .. " picked items"), worn = list, delta = delta, slots = slots }
  if weapons_changed then
    local plan, why = NS.Stats.WeaponsFit(s.weapons, build)
    if not plan and why then return nil, why end
    v.sheet = s
  end
  return v
end

Armory.set_result = nil   -- { build =, value =, err =, dtps =, count = } of the last simulated picks

-- Simulate every pick together, in place of what is worn in those slots.
function Armory.SimulateSet(picks)
  local db = NS.db
  local build = NS.FindBuild(db.build)
  if not build or build.class ~= NS.player_class then return nil, "Pick one of your own class's builds first." end
  if not db.my_stats then return nil, "Tick \"Use my character\" first: the picks are compared with what you wear." end
  if NS.Runner.Job() then return nil, "A run is going. Try again when it is done." end
  local opts = NS.RunOptions(build)
  local v, why = set_variant(picks, build, opts)
  if not v then return nil, "That cannot be simulated: " .. tostring(why) .. "." end
  opts.weights, opts.measure_gear, opts.variants = false, false, { v }
  opts.on_update = function() NS.Refresh() if Armory.Refresh then Armory.Refresh() end end
  opts.on_done = function(job)
    if job.error then
      NS.Print("the gear simulation stopped on an error: " .. job.error)
    else
      local c = job.compared and job.compared[1]
      if c then
        Armory.set_result = { build = job.build, value = c.value, err = c.err, dtps = c.other and c.other.dtps, count = #v.slots }
        -- one pick alone is also that item's own result
        if #v.slots == 1 then
          local slot, item = v.slots[1], picks[v.slots[1]]
          Armory.results[job.build] = Armory.results[job.build] or {}
          Armory.results[job.build][slot] = Armory.results[job.build][slot] or {}
          Armory.results[job.build][slot][item[1]] = { value = c.value, err = c.err, dtps = c.other and c.other.dtps }
        end
        NS.Print(string.format("%s: %+.1f %s (give or take %.1f) against what you wear.", v.label, c.value, NS.Unit(build), c.err * 2))
      end
    end
    NS.Refresh("Gear simulated.")
    if Armory.Refresh then Armory.Refresh() end
  end
  local job, problem = NS.Runner.Start(opts)
  if not job then return nil, problem end
  NS.Refresh()
  return true
end

function Armory.SlotName(slot)
  for _, s in ipairs(SLOTS) do if s[1] == slot then return s[2] end end
  return "slot"
end

-- Window ---------------------------------------------------------------------------------
local ui
local ROWS, BEST = 17, 8
local state = { slot = 16, offset = 0, filter = "", list = {}, sorted = false, note = "", picks = {} }
Armory.state = state

local function pick_count()
  local n = 0
  for _ in pairs(state.picks) do n = n + 1 end
  return n
end

-- Click on a list item: it becomes the pick for the slot shown; a second click takes it back.
function Armory.Pick(item)
  local slot = state.slot
  if state.picks[slot] and state.picks[slot][1] == item[1] then
    state.picks[slot] = nil
  else
    state.picks[slot] = item
    -- a two-hander and an off hand cannot be picked together
    if slot == 16 and item[3] == "two" then state.picks[17] = nil end
    if slot == 17 and state.picks[16] and state.picks[16][3] == "two" then state.picks[16] = nil end
  end
  Armory.set_result, state.note = nil, ""
end

local function text(parent, font, r, g, b)
  local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  if r then t:SetTextColor(r, g, b) end
  t:SetJustifyH("LEFT")
  return t
end

local function icon_of(id)
  local fn = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  if type(fn) == "function" then
    local ok, tex = pcall(fn, id)
    if ok and tex then return tex end
  end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function quality_color(id)
  if type(GetItemInfo) == "function" then
    local ok, _, _, quality = pcall(GetItemInfo, id)
    if ok and type(quality) == "number" and type(GetItemQualityColor) == "function" then
      local r, g, b = GetItemQualityColor(quality)
      if r then return r, g, b end
    end
  end
  return 1, 1, 1
end

local function show_tip(owner, id)
  if not id then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. id)
  if ok then GameTooltip:Show() end
end

local function rebuild_list()
  local build = NS.FindBuild(NS.db.build)
  state.list, state.sorted = {}, false
  if build and build.class == NS.player_class then
    local list, sorted = Armory.Candidates(state.slot, build, state.filter)
    state.list, state.sorted = list or {}, sorted
    state.missing = list == nil
  end
  if state.offset > math.max(0, #state.list - ROWS) then state.offset = math.max(0, #state.list - ROWS) end
end

function Armory.Refresh()
  if not ui or not ui:IsShown() then return end
  local db = NS.db
  local build = NS.FindBuild(db.build)
  -- another build, or a new result with new stat values: the list is made again
  local seen = tostring(db.build) .. tostring(db.results and db.results[db.build])
  if seen ~= state.seen then
    state.seen = seen
    rebuild_list()
  end
  local own = build and build.class == NS.player_class
  ui.title2:SetText(build and (build.name .. " " .. (NS.ClassNames[build.class] or "")) or "")
  -- what you wear
  for i, s in ipairs(SLOTS) do
    local row = ui.slots[i]
    local id, _, link = worn_in(s[1])
    row.id = id
    local pick = state.picks[s[1]]
    local pushed_out = s[1] == 17 and state.picks[16] and state.picks[16][3] == "two"
    if pick then
      row.id = pick[1]
      row.icon:SetTexture(icon_of(pick[1]))
      row.name:SetText("> " .. pick[2])
      row.name:SetTextColor(0.45, 0.9, 0.45)
    else
      row.icon:SetTexture(id and icon_of(id) or "Interface\\PaperDoll\\UI-Backpack-EmptySlot")
      local name = link and link:match("%[(.-)%]") or (id and ("Item " .. id)) or "(empty)"
      row.name:SetText(pushed_out and "(two-hander picked)" or name)
      if id and not pushed_out then row.name:SetTextColor(quality_color(id)) else row.name:SetTextColor(0.5, 0.5, 0.5) end
    end
    row.fill:SetColorTexture(1, 0.82, 0.25, s[1] == state.slot and 0.3 or 0.05)
  end
  -- the list for the chosen slot
  ui.head:SetText(Armory.SlotName(state.slot) .. ": items you could wear")
  local store = build and Armory.results[build.id] and Armory.results[build.id][state.slot] or {}
  local unit = NS.Unit(build)
  for i = 1, ROWS do
    local row = ui.rows[i]
    local x = state.list[state.offset + i]
    if x then
      local item = x.item
      row.item = item
      row.icon:SetTexture(icon_of(item[1]))
      local picked = state.picks[state.slot] and state.picks[state.slot][1] == item[1]
      row.name:SetText((picked and "> " or "") .. item[2] .. (x.effect and " *" or ""))
      row.name:SetTextColor(quality_color(item[1]))
      row.mark:SetShown(picked and true or false)
      row.level:SetText(item[4])
      local r = store[item[1]]
      if r then
        local c = r.value > r.err * 2 and { 0.5, 0.83, 0.36 } or (r.value < -r.err * 2 and { 1, 0.42, 0.35 } or { 0.8, 0.8, 0.8 })
        row.value:SetTextColor(c[1], c[2], c[3])
        row.value:SetText(string.format("%+.1f %s", r.value, unit))
      elseif x.estimate then
        row.value:SetTextColor(0.62, 0.62, 0.62)
        row.value:SetText(string.format("about %+.1f", x.estimate))
      else
        row.value:SetText("")
      end
      row:Show()
    else
      row.item = nil
      row:Hide()
    end
  end
  local job = NS.Runner.Job()
  local note
  if not own then
    note = "Pick one of your own class's builds in the main window."
  elseif state.missing then
    note = "The item list for your class is not installed (the SpecSimGear folder of your class)."
  elseif job then
    note = string.format("Simulating: %d of %d fights.", job.done or 0, job.total or 0)
  elseif state.note ~= "" then
    note = state.note
  elseif not state.sorted then
    note = "Sorted by item level. Run a simulation with your character first, and the list is sorted by the gain each item should give."
  else
    note = "Click an item to pick it for the slot, in as many slots as you like, then press Simulate my picks. Grey numbers are quick guesses from your stat values; coloured ones were simulated. * has a special effect, which only a simulation counts."
  end
  ui.note:SetText(note)
  ui.count:SetText(#state.list == 0 and "No items" or string.format("%d to %d of %d", state.offset + 1,
    math.min(state.offset + ROWS, #state.list), #state.list))
  ui.best:SetText("Try the " .. math.min(BEST, math.max(1, #state.list)) .. " best")
  local n = pick_count()
  ui.run:SetText(n > 0 and ("Simulate my " .. n .. (n == 1 and " pick" or " picks")) or "Simulate my picks")
  if n > 0 and not job then ui.run:Enable() ui.clear:Enable() else ui.run:Disable() if n == 0 then ui.clear:Disable() end end
  local r = Armory.set_result
  if n == 0 then
    ui.set:SetTextColor(0.7, 0.7, 0.7)
    ui.set:SetText("Nothing picked. Click a slot, then an item, in as many slots as you like.")
  elseif r and build and r.build == build.id then
    local good = r.value > r.err * 2
    local bad = r.value < -r.err * 2
    ui.set:SetTextColor(good and 0.5 or (bad and 1 or 0.85), good and 0.83 or (bad and 0.42 or 0.85), good and 0.36 or (bad and 0.35 or 0.85))
    ui.set:SetText(string.format("Your %s together: %+.1f %s, give or take %.1f.%s", r.count == 1 and "pick" or (r.count .. " picks"),
      r.value, unit, r.err * 2, r.dtps and string.format(" Damage taken %+.1f per second.", r.dtps) or ""))
  else
    ui.set:SetTextColor(1, 0.82, 0.25)
    ui.set:SetText(n .. (n == 1 and " item picked" or " items picked") .. " (marked >). Press \"" .. ui.run:GetText() .. "\" to fight with them.")
  end
end

local function simulate(items)
  state.note = ""
  local ok, why = Armory.Simulate(items, state.slot)
  if not ok then state.note = why or "" end
  Armory.Refresh()
end

local function simulate_picks()
  state.note = ""
  local ok, why = Armory.SimulateSet(state.picks)
  if not ok then state.note = why or "" end
  Armory.Refresh()
end

local function build_window()
  ui = CreateFrame("Frame", "SpecSimGearFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  ui:SetSize(720, 540)
  ui:SetPoint("CENTER", 60, -20)
  ui:SetFrameStrata("DIALOG")
  ui:SetToplevel(true)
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
    ui:SetBackdropColor(0.05, 0.05, 0.07, 0.97)
    ui:SetBackdropBorderColor(0.6, 0.5, 0.25, 1)
  else
    local fill = ui:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.05, 0.05, 0.07, 0.97)
  end
  tinsert(UISpecialFrames, "SpecSimGearFrame")
  local title = text(ui, "GameFontNormalLarge", 1, 0.82, 0.25)
  title:SetPoint("TOPLEFT", 16, -14)
  title:SetText("SpecSim gear")
  ui.title2 = text(ui, "GameFontHighlightSmall", 0.7, 0.7, 0.7)
  ui.title2:SetPoint("LEFT", title, "RIGHT", 8, -1)
  local close = CreateFrame("Button", nil, ui, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)

  local worn = text(ui, "GameFontNormal", 1, 0.82, 0.25)
  worn:SetPoint("TOPLEFT", 16, -42)
  worn:SetText("What you wear")
  ui.slots = {}
  for i, s in ipairs(SLOTS) do
    local row = CreateFrame("Button", nil, ui)
    row:SetSize(250, 22)
    row:SetPoint("TOPLEFT", 14, -60 - (i - 1) * 24)
    row.fill = row:CreateTexture(nil, "BACKGROUND")
    row.fill:SetAllPoints()
    row.fill:SetColorTexture(1, 0.82, 0.25, 0.05)
    row.label = text(row, "GameFontDisableSmall")
    row.label:SetPoint("LEFT", 4, 0)
    row.label:SetWidth(58)
    row.label:SetText(s[2])
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(18, 18)
    row.icon:SetPoint("LEFT", 64, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = text(row)
    row.name:SetPoint("LEFT", 86, 0)
    row.name:SetWidth(160)
    row.name:SetWordWrap(false)
    row:SetScript("OnClick", function()
      state.slot, state.offset, state.note = s[1], 0, ""
      rebuild_list()
      Armory.Refresh()
    end)
    row:SetScript("OnEnter", function(self) show_tip(self, self.id) end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.slots[i] = row
  end

  local X = 280
  local divider = ui:CreateTexture(nil, "ARTWORK")
  divider:SetColorTexture(0.6, 0.5, 0.25, 0.35)
  divider:SetWidth(1)
  divider:SetPoint("TOPLEFT", X - 8, -40)
  divider:SetPoint("BOTTOMLEFT", X - 8, 12)
  ui.head = text(ui, "GameFontNormal", 1, 0.82, 0.25)
  ui.head:SetPoint("TOPLEFT", X, -42)
  local find = text(ui, "GameFontDisableSmall")
  find:SetPoint("TOPLEFT", X, -66)
  find:SetText("Find by name:")
  ui.search = CreateFrame("EditBox", nil, ui, "InputBoxTemplate")
  ui.search:SetSize(130, 20)
  ui.search:SetPoint("LEFT", find, "RIGHT", 10, 0)
  ui.search:SetAutoFocus(false)
  ui.search:SetScript("OnTextChanged", function(self)
    state.filter, state.offset = self:GetText() or "", 0
    rebuild_list()
    Armory.Refresh()
  end)
  ui.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  ui.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  ui.run = CreateFrame("Button", nil, ui, "UIPanelButtonTemplate")
  ui.run:SetSize(150, 22)
  ui.run:SetPoint("TOPRIGHT", -16, -62)
  ui.run:SetScript("OnClick", simulate_picks)
  ui.clear = CreateFrame("Button", nil, ui, "UIPanelButtonTemplate")
  ui.clear:SetSize(110, 20)
  ui.clear:SetPoint("TOPRIGHT", -16, -92 - ROWS * 20)
  ui.clear:SetText("Reset to worn")
  ui.clear:SetScript("OnClick", function()
    state.picks, Armory.set_result, state.note = {}, nil, ""
    Armory.Refresh()
  end)
  ui.best = CreateFrame("Button", nil, ui, "UIPanelButtonTemplate")
  ui.best:SetSize(100, 20)
  ui.best:SetPoint("RIGHT", ui.clear, "LEFT", -6, 0)
  ui.best:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Try the best one by one")
    GameTooltip:AddLine("Fights with each of the top items of this list on its own, and writes the real change beside each. Your picks stay as they are.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  ui.best:SetScript("OnLeave", function() GameTooltip:Hide() end)
  ui.best:SetScript("OnClick", function()
    local items = {}
    for i = 1, math.min(BEST, #state.list) do items[i] = state.list[i].item end
    simulate(items)
  end)

  ui.rows = {}
  local list = CreateFrame("Frame", nil, ui)
  list:SetPoint("TOPLEFT", X - 2, -90)
  list:SetSize(426, ROWS * 20)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, direction)
    local top = math.max(0, #state.list - ROWS)
    state.offset = math.max(0, math.min(top, state.offset - direction * 3))
    Armory.Refresh()
  end)
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, list)
    row:SetSize(426, 19)
    row:SetPoint("TOPLEFT", 0, -(i - 1) * 20)
    local fill = row:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0)
    local glow = row:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    glow:SetColorTexture(1, 0.82, 0.25, 0.15)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(16, 16)
    row.icon:SetPoint("LEFT", 2, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = text(row)
    row.name:SetPoint("LEFT", 22, 0)
    row.name:SetWidth(262)
    row.name:SetWordWrap(false)
    row.mark = row:CreateTexture(nil, "BORDER")
    row.mark:SetAllPoints()
    row.mark:SetColorTexture(0.3, 0.85, 0.3, 0.22)
    row.mark:Hide()
    row.level = text(row, "GameFontDisableSmall")
    row.level:SetPoint("LEFT", 290, 0)
    row.level:SetWidth(24)
    row.value = text(row)
    row.value:SetPoint("RIGHT", -4, 0)
    row.value:SetJustifyH("RIGHT")
    row:SetScript("OnClick", function(self)
      if self.item then
        Armory.Pick(self.item)
        Armory.Refresh()
      end
    end)
    row:SetScript("OnEnter", function(self) if self.item then show_tip(self, self.item[1]) end end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.rows[i] = row
  end
  ui.count = text(ui, "GameFontDisableSmall")
  ui.count:SetPoint("TOPLEFT", X, -94 - ROWS * 20)
  ui.note = text(ui, "GameFontHighlightSmall", 0.7, 0.7, 0.7)
  ui.set = text(ui, "GameFontHighlight")
  ui.set:SetPoint("TOPLEFT", X, -116 - ROWS * 20)
  ui.set:SetWidth(424)
  ui.set:SetHeight(28)
  ui.set:SetJustifyV("TOP")
  ui.note = text(ui, "GameFontHighlightSmall", 0.7, 0.7, 0.7)
  ui.note:SetPoint("TOPLEFT", X, -148 - ROWS * 20)
  ui.note:SetWidth(424)
  ui.note:SetHeight(40)
  ui.note:SetJustifyV("TOP")
  ui:Hide()
  ui:SetScript("OnShow", function()
    rebuild_list()
    Armory.Refresh()
  end)
  ui:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  ui:SetScript("OnEvent", function()
    if ui:IsShown() then
      rebuild_list()
      Armory.Refresh()
    end
  end)
end

function Armory.Toggle()
  if not ui then build_window() end
  if ui:IsShown() then ui:Hide() else ui:Show() end
end
