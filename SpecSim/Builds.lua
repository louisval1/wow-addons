-- SpecSim: the builds that can be simulated, and how closely each one was checked.
-- "checked" is the gap between this addon and the reference engine it was rebuilt from,
-- on the same character, over thousands of fights.
local _, NS = ...
NS = NS or _G.SpecSimNS

NS.Builds = {
  { id = "frost-mage", class = "MAGE", name = "Frost", caster = true, checked = 0.1 },
  { id = "fire-mage", class = "MAGE", name = "Fire", caster = true, checked = 0.3 },
  { id = "arcane-mage", class = "MAGE", name = "Arcane", caster = true, checked = 0.1 },
  { id = "shadow-priest", class = "PRIEST", name = "Shadow", caster = true, checked = 0.4 },
  { id = "smite-priest", class = "PRIEST", name = "Smite", caster = true, checked = 0.4 },
  { id = "destruction-warlock", class = "WARLOCK", name = "Destruction", caster = true, checked = 0.1 },
  { id = "balance-druid", class = "DRUID", name = "Balance", caster = true, checked = 0.2 },
  { id = "elemental-shaman", class = "SHAMAN", name = "Elemental", caster = true, checked = 0.2 },
}

NS.ClassNames = {
  MAGE = "Mage", PRIEST = "Priest", WARLOCK = "Warlock", DRUID = "Druid", SHAMAN = "Shaman",
  ROGUE = "Rogue", WARRIOR = "Warrior", HUNTER = "Hunter", PALADIN = "Paladin",
}

-- Builds still being ported, shown greyed out so it is clear they are coming.
NS.Pending = {
  "Affliction and Demonology Warlock", "Feral Druid", "Enhancement Shaman", "Rogue", "Warrior",
  "Hunter", "Retribution Paladin",
}

function NS.FindBuild(id)
  for _, b in ipairs(NS.Builds) do
    if b.id == id then return b end
  end
end
