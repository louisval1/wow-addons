local root = "."
_G.SpecSimNS = {}
local NS = _G.SpecSimNS
for _, f in ipairs({ "Engine/Core.lua", "Engine/APL.lua", "Engine/Common.lua", "Engine/Melee.lua", "Engine/Pets.lua", "Engine/Items.lua", "Engine/Tank.lua", "Engine/Heal.lua",
  "Classes/Mage.lua", "Classes/Warlock.lua", "Classes/Priest.lua", "Classes/Druid.lua", "Classes/Shaman.lua", "Classes/Rogue.lua",
  "Classes/Warrior.lua", "Classes/Hunter.lua", "Classes/Paladin.lua" }) do
  local fh = io.open(f); if fh then fh:close(); assert(loadfile(f))("SpecSim", NS) end
end
local spec = arg[1]
NS.Engine.seed(tonumber(arg[2]) or 7)
assert(loadfile("Data/" .. spec .. ".lua"))("SpecSim", NS)
local F = NS.Engine.new(NS.Data[spec]())
local want = {}
for k in (arg[3] or ""):gmatch("[^,]+") do want[k] = true end
local mt = getmetatable(F).__index
local old = mt.cast
mt.cast = function(self, sp, target)
  local r = old(self, sp, target)
  if r ~= false and (next(want) == nil or want[sp.key]) then
    print(string.format("%7.2f %-12s rage %5.1f", self.now / 1e6, sp.key, self.P.rage or -1))
  end
  return r
end
F:run_one()
