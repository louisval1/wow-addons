-- SpecSim: the builds that can be simulated, and how closely each one was checked.
-- "checked" is the gap between this addon and the reference engine it was rebuilt from,
-- on the same character, over thousands of fights.
local _, NS = ...
NS = NS or _G.SpecSimNS

-- kind: "caster", "physical" (weapons or shots) or "hybrid" (both), which decides the stats read
-- from the character sheet and the stats that get a value.
NS.Builds = {
  { id = "arcane-mage", class = "MAGE", name = "Arcane", kind = "caster", checked = 0.2 },
  { id = "fire-mage", class = "MAGE", name = "Fire", kind = "caster", checked = 0.4 },
  { id = "frost-mage", class = "MAGE", name = "Frost", kind = "caster", checked = 0.2 },
  { id = "shadow-priest", class = "PRIEST", name = "Shadow", kind = "caster", checked = 0.2 },
  { id = "smite-priest", class = "PRIEST", name = "Smite", kind = "caster", checked = 0.2 },
  { id = "affliction-warlock", class = "WARLOCK", name = "Affliction", kind = "caster", checked = 0.2 },
  { id = "demonology-warlock", class = "WARLOCK", name = "Demonology", kind = "caster", checked = 0.2 },
  { id = "destruction-warlock", class = "WARLOCK", name = "Destruction", kind = "caster", checked = 0.2 },
  { id = "balance-druid", class = "DRUID", name = "Balance", kind = "caster", checked = 0.3 },
  { id = "feral-druid", class = "DRUID", name = "Feral", kind = "physical", no_weapon = true, checked = 0.2 },
  { id = "elemental-shaman", class = "SHAMAN", name = "Elemental", kind = "caster", checked = 0.2 },
  { id = "enhancement-shaman", class = "SHAMAN", name = "Enhancement", kind = "hybrid", checked = 0.2 },
  { id = "assassination-rogue", class = "ROGUE", name = "Assassination", kind = "physical", checked = 0.2 },
  { id = "combat-rogue", class = "ROGUE", name = "Combat", kind = "physical", checked = 0.2 },
  { id = "subtlety-rogue", class = "ROGUE", name = "Subtlety", kind = "physical", checked = 0.2 },
  { id = "arms-warrior", class = "WARRIOR", name = "Arms", kind = "physical", checked = 0.2 },
  { id = "fury-warrior", class = "WARRIOR", name = "Fury", kind = "physical", checked = 0.2 },
  { id = "bm-hunter", class = "HUNTER", name = "Beast Mastery", kind = "physical", ranged = true, checked = 0.2 },
  { id = "mm-hunter", class = "HUNTER", name = "Marksmanship", kind = "physical", ranged = true, checked = 0.2 },
  { id = "sv-hunter", class = "HUNTER", name = "Survival", kind = "physical", checked = 0.2 },
  { id = "ret-paladin", class = "PALADIN", name = "Retribution", kind = "hybrid", checked = 0.2 },
  { id = "prot-warrior", class = "WARRIOR", name = "Protection", kind = "physical", role = "tank", checked = 1 },
  { id = "prot-paladin", class = "PALADIN", name = "Protection", kind = "hybrid", role = "tank", checked = 2 },
  { id = "bear-druid", class = "DRUID", name = "Feral (Bear)", kind = "physical", role = "tank", no_weapon = true, no_shield = true, checked = 1 },
  { id = "holy-paladin", class = "PALADIN", name = "Holy", kind = "caster", role = "healer", checked = 1 },
  { id = "holy-priest", class = "PRIEST", name = "Holy", kind = "caster", role = "healer", checked = 1 },
  { id = "resto-druid", class = "DRUID", name = "Restoration", kind = "caster", role = "healer", checked = 2.5 },
  { id = "resto-shaman", class = "SHAMAN", name = "Restoration", kind = "caster", role = "healer", checked = 1 },
}

NS.ClassNames = {
  MAGE = "Mage", PRIEST = "Priest", WARLOCK = "Warlock", DRUID = "Druid", SHAMAN = "Shaman",
  ROGUE = "Rogue", WARRIOR = "Warrior", HUNTER = "Hunter", PALADIN = "Paladin",
}

-- Not built yet, said in the window so it is clear they are coming.
NS.Pending = { "Tanks and healers" }

function NS.FindBuild(id)
  for _, b in ipairs(NS.Builds) do
    if b.id == id then return b end
  end
end
