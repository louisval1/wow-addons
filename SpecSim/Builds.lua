-- SpecSim: the builds that can be simulated, and how closely each one was checked.
-- "checked" is the gap between this addon and the reference engine it was rebuilt from,
-- on the same character, over thousands of fights.
local _, NS = ...
NS = NS or _G.SpecSimNS

-- kind: "caster", "physical" (weapons or shots) or "hybrid" (both), which decides the stats read
-- from the character sheet and the stats that get a value. "tree" is the talent tree a build
-- belongs to (1 to 3, in the order of the talent tables), to show only the player's own spec.
NS.Builds = {
  { id = "arcane-mage", tree = 1, class = "MAGE", name = "Arcane", kind = "caster", checked = 0.2 },
  { id = "fire-mage", tree = 2, class = "MAGE", name = "Fire", kind = "caster", checked = 0.4 },
  { id = "frost-mage", tree = 3, class = "MAGE", name = "Frost", kind = "caster", checked = 0.2 },
  { id = "shadow-priest", tree = 3, class = "PRIEST", name = "Shadow", kind = "caster", checked = 0.2 },
  { id = "smite-priest", tree = 2, class = "PRIEST", name = "Smite", kind = "caster", checked = 0.2 },
  { id = "affliction-warlock", tree = 1, class = "WARLOCK", name = "Affliction", kind = "caster", checked = 0.2 },
  { id = "demonology-warlock", tree = 2, class = "WARLOCK", name = "Demonology", kind = "caster", checked = 0.2 },
  { id = "destruction-warlock", tree = 3, class = "WARLOCK", name = "Destruction", kind = "caster", checked = 0.2 },
  { id = "balance-druid", tree = 1, class = "DRUID", name = "Balance", kind = "caster", checked = 0.3 },
  { id = "feral-druid", tree = 2, class = "DRUID", name = "Feral", kind = "physical", no_weapon = true, checked = 0.2 },
  { id = "elemental-shaman", tree = 1, class = "SHAMAN", name = "Elemental", kind = "caster", checked = 0.2 },
  { id = "enhancement-shaman", tree = 2, class = "SHAMAN", name = "Enhancement", kind = "hybrid", checked = 0.2 },
  { id = "assassination-rogue", tree = 1, class = "ROGUE", name = "Assassination", kind = "physical", checked = 0.2 },
  { id = "combat-rogue", tree = 2, class = "ROGUE", name = "Combat", kind = "physical", checked = 0.2 },
  { id = "subtlety-rogue", tree = 3, class = "ROGUE", name = "Subtlety", kind = "physical", checked = 0.2 },
  { id = "arms-warrior", tree = 1, class = "WARRIOR", name = "Arms", kind = "physical", checked = 0.2 },
  { id = "fury-warrior", tree = 2, class = "WARRIOR", name = "Fury", kind = "physical", checked = 0.2 },
  { id = "bm-hunter", tree = 1, class = "HUNTER", name = "Beast Mastery", kind = "physical", ranged = true, checked = 0.2 },
  { id = "mm-hunter", tree = 2, class = "HUNTER", name = "Marksmanship", kind = "physical", ranged = true, checked = 0.2 },
  { id = "sv-hunter", tree = 3, class = "HUNTER", name = "Survival", kind = "physical", checked = 0.2 },
  { id = "ret-paladin", tree = 3, class = "PALADIN", name = "Retribution", kind = "hybrid", checked = 0.2 },
  { id = "prot-warrior", tree = 3, class = "WARRIOR", name = "Protection", kind = "physical", role = "tank", checked = 1 },
  { id = "prot-paladin", tree = 2, class = "PALADIN", name = "Protection", kind = "hybrid", role = "tank", checked = 2 },
  { id = "bear-druid", tree = 2, class = "DRUID", name = "Feral (Bear)", kind = "physical", role = "tank", no_weapon = true, no_shield = true, checked = 1 },
  { id = "holy-paladin", tree = 1, class = "PALADIN", name = "Holy", kind = "caster", role = "healer", checked = 1 },
  { id = "holy-priest", tree = 2, class = "PRIEST", name = "Holy", kind = "caster", role = "healer", checked = 1 },
  { id = "resto-druid", tree = 3, class = "DRUID", name = "Restoration", kind = "caster", role = "healer", checked = 2.5 },
  { id = "resto-shaman", tree = 3, class = "SHAMAN", name = "Restoration", kind = "caster", role = "healer", checked = 1 },
}

NS.ClassNames = {
  MAGE = "Mage", PRIEST = "Priest", WARLOCK = "Warlock", DRUID = "Druid", SHAMAN = "Shaman",
  ROGUE = "Rogue", WARRIOR = "Warrior", HUNTER = "Hunter", PALADIN = "Paladin",
}


function NS.FindBuild(id)
  for _, b in ipairs(NS.Builds) do
    if b.id == id then return b end
  end
end

-- Item calls. Forever is built on a modern client, where these live in C_Item and the old global
-- names may be gone, so every file asks through here and a missing call gives nil, not an error.
local function item_call(name, ...)
  local fn = (C_Item and C_Item[name]) or _G[name]
  if type(fn) ~= "function" then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  return unpack(r, 2, 12)
end
function NS.ItemInfo(item) return item_call("GetItemInfo", item) end
function NS.ItemInfoInstant(item) return item_call("GetItemInfoInstant", item) end
function NS.ItemQualityColor(quality)
  local r, g, b = item_call("GetItemQualityColor", quality)
  if r then return r, g, b end
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
  if c then return c.r, c.g, c.b end
end
