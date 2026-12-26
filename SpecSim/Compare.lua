-- SpecSim: simulate an item in place of what you wear, stats and special effect together.
-- Shift + right-click an item (bags, loot, a vendor, a chat link window), or /specsim compare [link].
local _, NS = ...

local Compare = {}
NS.Compare = Compare

local SLOT_NAMES = {
  [1] = "head", [2] = "neck", [3] = "shoulders", [5] = "chest", [6] = "waist", [7] = "legs", [8] = "feet",
  [9] = "wrists", [10] = "hands", [11] = "first ring", [12] = "second ring", [13] = "first trinket",
  [14] = "second trinket", [15] = "back", [16] = "main hand", [17] = "off hand", [18] = "ranged slot",
}
Compare.SlotNames = SLOT_NAMES

-- What an item's stats are in the terms the simulation changes (percent for crit and hit).
local function points(link, build, sheet)
  local out = {}
  local raw = link and NS.ItemStats(link)
  if not raw then return out end
  local crit_per, hit_per = NS.Stats.RatingPerPercent(sheet)
  local caster = build.kind == "caster"
  for name, amount in pairs(raw) do
    local key = NS.ItemStatMap[name]
    if key and type(amount) == "number" then
      local spell = caster or name:find("SPELL") ~= nil
      if key == "crit_rating" then
        key, amount = spell and "SpellCritPercent" or "PhysicalCritPercent", amount / crit_per
      elseif key == "hit_rating" then
        key, amount = spell and "SpellHitPercent" or "PhysicalHitPercent", amount / hit_per
      elseif NS.ItemRatings[key] then
        key, amount = NS.ItemRatings[key][1], amount / NS.ItemRatings[key][2]
      elseif key == "SpellDamage" and build.role == "healer" and name:find("SPELL_POWER") then
        out.HealingPower = (out.HealingPower or 0) + amount   -- plain spell power heals as well
      end
      -- a weapon's own damage is not a stat here: the weapon itself is swapped
      if key ~= "WeaponDPS" then out[key] = (out[key] or 0) + amount end
    end
  end
  return out
end

Compare.Points = points

-- The change one item makes in one slot: { key, label, worn, delta, sheet } or nil and a reason.
local function variant(link, id, slot, equip, build, sheet, worn)
  local current = GetInventoryItemLink("player", slot)
  local current_id = current and tonumber(current:match("item:(%d+)")) or 0
  local new, old = points(link, build, sheet), points(current, build, sheet)
  local delta = {}
  for k, v in pairs(new) do delta[k] = v end
  for k, v in pairs(old) do delta[k] = (delta[k] or 0) - v end
  for k, v in pairs(delta) do if v == 0 then delta[k] = nil end end
  local list = {}
  for _, w in ipairs(worn) do
    -- a two-hander takes the off hand's place too
    local gone = w.slot == slot or (slot == 16 and equip == "INVTYPE_2HWEAPON" and w.slot == 17)
    if not gone then list[#list + 1] = w end
  end
  local enchant = tonumber(link:match("item:%d+:(%d*)"))
  list[#list + 1] = { id = id, enchant = enchant, role = NS.Worn.Role(slot), slot = slot }
  local v = { key = slot, label = "With the item", worn = list, delta = delta, against = current_id, slot = slot }
  if slot >= 16 and build.kind ~= "caster" and not build.no_weapon then
    local weapon = NS.Stats.ReadWeaponLink(link, slot)
    if weapon then
      local s = {}
      for k, x in pairs(sheet) do s[k] = x end
      local have = sheet.weapons or {}
      s.weapons = { main = have.main, off = have.off, ranged = have.ranged }
      if slot == 16 then
        s.weapons.main = weapon
        if equip == "INVTYPE_2HWEAPON" then s.weapons.off = nil end
      elseif slot == 17 then
        s.weapons.off = weapon
      else
        s.weapons.ranged = weapon
      end
      local plan, why = NS.Stats.WeaponsFit(s.weapons, build)
      if not plan and why then return nil, why end
      v.sheet = s
    end
  end
  return v
end

local function done(job)
  local db = NS.db
  if job.error then
    NS.Print("the comparison stopped on an error: " .. job.error)
    NS.Refresh()
    return
  end
  local best
  for _, c in ipairs(job.compared or {}) do
    if not best or c.value > best.value then best = c end
  end
  local build = NS.FindBuild(job.build)
  if best and build then
    local result = db.results[job.build]
    if result then
      result.compared = result.compared or {}
      result.compared[job.compare_id] = {
        value = best.value, err = best.err, slot = best.variant.slot, against = best.variant.against,
      }
    end
    NS.History.Add(job.build, { label = (job.compare_link or "Item"):match("%[(.-)%]") or "Compared item",
      value = job.dps + best.value, err = best.err, kind = "gear",
      detail = string.format("%+.1f against what you wear, in your %s.", best.value, SLOT_NAMES[best.variant.slot] or "slot") })
    local taken = ""
    if build.role == "tank" and best.other and best.other.dtps then
      taken = string.format(" Damage taken: %+.1f per second.", best.other.dtps)
    end
    local where = SLOT_NAMES[best.variant.slot] or "that slot"
    local verdict = "about the same as"
    if best.value > best.err * 2 then verdict = "better than" elseif best.value < -best.err * 2 then verdict = "worse than" end
    NS.Print(string.format("%s is %s what you wear in your %s: %+.1f %s (give or take %.1f) for %s.%s",
      job.compare_link or "That item", verdict, where, best.value, NS.Unit(build), best.err * 2, build.name, taken))
  end
  NS.Refresh("Item compared.")
end

function Compare.Start(link)
  local db = NS.db
  local id = tonumber((link or ""):match("item:(%d+)"))
  if not id then
    NS.Print("hold Shift and right-click an item to compare it, or type /specsim compare and shift-click the item into the chat line.")
    return
  end
  local build = NS.FindBuild(db.build)
  if not build or build.class ~= NS.player_class then
    NS.Print("pick one of your own class's builds first.")
    return
  end
  if not db.my_stats then
    NS.Print("tick \"Use my character\" first: an item is compared with what you wear.")
    return
  end
  if NS.Runner.Job() then
    NS.Print("a run is going. Compare the item when it is done.")
    return
  end
  local slots, equip = NS.SlotsOf(link)
  if not slots then
    NS.Print("that item cannot be worn, or the game has not loaded it yet. Try again in a moment.")
    return
  end
  local opts = NS.RunOptions(build)
  local variants, why = {}, nil
  for _, slot in ipairs(slots) do
    local current = GetInventoryItemLink("player", slot)
    if current ~= link then
      local v, reason = variant(link, id, slot, equip, build, opts.sheet, opts.worn)
      if v then variants[#variants + 1] = v else why = reason end
    end
  end
  if #variants == 0 then
    NS.Print(why and ("that item cannot be compared: " .. why .. ".") or "you already wear that item.")
    return
  end
  opts.weights, opts.measure_gear, opts.variants = false, false, variants
  opts.on_update, opts.on_done = function() NS.Refresh() end, done
  local job, problem = NS.Runner.Start(opts)
  if not job then NS.Print(problem) return end
  job.compare_id = id
  job.compare_link = link:match("(|c.-|r)") or link
  NS.Print("comparing " .. job.compare_link .. " with what you wear, in " .. job.total .. " fights.")
  NS.Refresh()
end

-- Shift + right-click on an item. Two ways in, because bag addons and the game's own bags do not
-- share one path: the game's handler for modified clicks on an item, and the mouse itself with
-- the item whose tooltip is up at that moment. Whichever comes first within half a second wins.
Compare.seen = { hook = false, mouse = false, last = "nothing yet" }
local last_at = -10

local function try(link, from)
  local db = NS.db
  Compare.seen.last = from .. ": " .. tostring(link and (link:match("%[(.-)%]") or link) or "no item")
  if not db or not db.click or type(link) ~= "string" then return end
  if not NS.SlotsOf(link) then return end
  local now = GetTime and GetTime() or 0
  if now - last_at < 0.5 then return end
  last_at = now
  Compare.Start(link)
end

local function tooltip_link()
  if not GameTooltip or not GameTooltip:IsShown() then return nil end
  local link
  if TooltipUtil and TooltipUtil.GetDisplayedItem then
    local ok, _, l = pcall(TooltipUtil.GetDisplayedItem, GameTooltip)
    if ok then link = l end
  end
  if not link and GameTooltip.GetItem then
    local ok, _, l = pcall(GameTooltip.GetItem, GameTooltip)
    if ok then link = l end
  end
  return link
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event, button)
  if event == "GLOBAL_MOUSE_DOWN" then
    if button == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() then try(tooltip_link(), "mouse") end
    return
  end
  if pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") then Compare.seen.mouse = true end
  if type(hooksecurefunc) == "function" and type(HandleModifiedItemClick) == "function" then
    Compare.seen.hook = true
    hooksecurefunc("HandleModifiedItemClick", function(link)
      if not (IsShiftKeyDown and IsShiftKeyDown()) then return end
      if GetMouseButtonClicked and GetMouseButtonClicked() ~= "RightButton" then return end
      try(link, "item click")
    end)
  end
end)

-- For /specsim debug.
function Compare.Debug()
  NS.Print("Shift + right-click: item click hook " .. (Compare.seen.hook and "set" or "NOT available") .. ", mouse watch "
    .. (Compare.seen.mouse and "set" or "NOT available") .. ", switched " .. ((NS.db and NS.db.click) and "on" or "OFF")
    .. ". Last seen: " .. Compare.seen.last .. ".")
end
