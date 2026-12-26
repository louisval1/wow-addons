--[[ Dotkeeper - starter rotations for the damage and tank specs of every class.

  An entry is "Name" or { "Name", "used if you lack the first", cd =, mode =, channel = }.
  cd is only used when the tooltip doesn't give a length; fixed = true always uses it.
  Skills your character doesn't know are left out. ]]

local _, DK = ...

local function Any(name) return { name, mode = "any" } end
local function Once(name) return { name, mode = "once" } end
local function Filler(...) return { cd = 0, fixed = true, mode = "loop", ... } end
local function Finisher(name, cd) return { name, cd = cd, fixed = true, finisher = true } end

DK.PRESETS = {
    WARRIOR = {
        { name = "Arms", note = "Rend and Mortal Strike, with Slam in between. Stay in Battle Stance.", attack = true,
          skills = { { "Rend", cd = 21 }, "Mortal Strike", Filler("Slam", "Hamstring"),
            Any("Execute"), Any("Overpower"), Any("Heroic Strike") } },
        { name = "Fury", note = "Bloodthirst and Whirlwind, with Slam in between. Stay in Berserker Stance.", attack = true,
          skills = { "Bloodthirst", "Reckless Swings", "Whirlwind", Filler("Slam", "Hamstring"),
            Any("Execute"), Any("Death Wish"), Any("Heroic Strike") } },
        { name = "Protection", note = "Shield Slam and Sunder Armor, with Revenge when it lights up.", attack = true,
          skills = { "Shield Slam", Filler("Sunder Armor"), Any("Revenge"), Any("Shield Block"), Any("Heroic Strike") } },
    },
    PALADIN = {
        { name = "Retribution", note = "Holy Strike, Judgement and Consecration. Put up your seal yourself.", attack = true,
          skills = { "Holy Strike", { "Consecration", cd = 8 }, Any("Judgement"), Any("Hammer of Wrath") } },
        { name = "Protection", note = "Keeps Holy Shield rolling. Put up your seal yourself.", attack = true,
          skills = { "Holy Shield", "Holy Strike", { "Consecration", cd = 8 }, Any("Judgement") } },
    },
    HUNTER = {
        { name = "Beast Mastery", note = "Serpent Sting and shots, with your pet on the target.", pet = true,
          skills = { Once("Hunter's Mark"), { "Serpent Sting", cd = 15 }, { "Aimed Shot", "Multi-Shot" }, "Arcane Shot",
            Any("Bestial Wrath"), Any("Rapid Fire"), Any("Summon Hawk") } },
        { name = "Marksmanship", note = "Serpent Sting, then your hardest shots as they are ready.",
          skills = { Once("Hunter's Mark"), { "Serpent Sting", cd = 15 }, "Sniper Shot", { "Aimed Shot", "Multi-Shot" },
            "Arcane Shot", Any("Rapid Fire") } },
        { name = "Survival", note = "Melee: Strider Kick and traps, with Mongoose Bite when it lights up.", attack = true,
          skills = { Once("Hunter's Mark"), "Strider Kick", { "Immolation Trap", cd = 15 }, Filler("Wing Clip"),
            Any("Mongoose Bite"), Any("Raptor Strike"), Any("Rapid Fire") } },
    },
    ROGUE = {
        { name = "Assassination", note = "Mutilate to build, Slice and Dice kept up. Opens with Garrote from Stealth.", attack = true,
          skills = { Finisher("Slice and Dice", 18), "Shank", Finisher("Eviscerate", 10),
            Filler("Mutilate", "Backstab", "Sinister Strike"), Any("Cold Blood") },
          forms = { Stealth = { Filler("Garrote", "Cheap Shot") } } },
        { name = "Combat", note = "Sinister Strike to build, Slice and Dice kept up.", attack = true,
          skills = { Finisher("Slice and Dice", 18), "Shank", Finisher("Eviscerate", 10), Filler("Sinister Strike"),
            Any("Blade Flurry"), Any("Adrenaline Rush") },
          forms = { Stealth = { Filler("Garrote", "Cheap Shot") } } },
        { name = "Subtlety", note = "Hemorrhage to build, Slice and Dice and Rupture kept up. Opens with Ambush.", attack = true,
          skills = { Finisher("Slice and Dice", 18), Finisher("Rupture", 16), "Ghostly Strike", "Shank",
            Filler("Hemorrhage", "Sinister Strike") },
          forms = { Stealth = { Filler("Ambush", "Cheap Shot"), Any("Premeditation") } } },
    },
    PRIEST = {
        { name = "Shadow", note = "Shadow Word: Pain and Devouring Plague, then Mind Blast and Mind Flay.",
          skills = { { "Shadow Word: Pain", cd = 18 }, { "Devouring Plague", cd = 24 }, "Mind Blast", "Shadow Word: Death",
            { "Mind Flay", "Smite", cd = 0, fixed = true, channel = 3 } } },
        { name = "Smite", note = "Shadow Word: Pain and Holy Fire, then Penance and Smite.",
          skills = { { "Shadow Word: Pain", cd = 18 }, { "Holy Fire", cd = 10 }, "Penance", "Mind Blast", Filler("Smite") } },
    },
    SHAMAN = {
        { name = "Elemental", note = "Flame Shock, then Chain Lightning and Lightning Bolt.",
          skills = { { "Flame Shock", cd = 12 }, "Chain Lightning", Filler("Lightning Bolt"),
            Any("Lightning Mastery"), Any("Elemental Mastery") }, attack = false },
        { name = "Enhancement", note = "Stormstrike and shocks. Put up your weapon buffs and totems yourself.", attack = true,
          skills = { "Stormstrike", { "Flame Shock", cd = 12 }, "Earth Shock", Any("Rage of the Farseer") } },
    },
    MAGE = {
        { name = "Arcane", note = "Arcane Blast, with Arcane Wrath whenever it is ready.",
          skills = { "Arcane Wrath", Filler("Arcane Blast", "Arcane Missiles", "Fireball"),
            Any("Arcane Power"), Any("Presence of Mind") } },
        { name = "Fire", note = "Keeps Scorch's debuff up between Fireballs.",
          skills = { { "Scorch", cd = 25, fixed = true }, "Fire Blast", Filler("Fireball"), Any("Combustion") } },
        { name = "Frost", note = "Frostbolt, with Fire Blast when it is ready.",
          skills = { "Fire Blast", Filler("Frostbolt"), Any("Ice Barrier") } },
    },
    WARLOCK = {
        { name = "Affliction", note = "Three DoTs kept up, with Wrack in between.", pet = true,
          skills = { Once("Curse of the Elements"), { "Bane of Agony", "Curse of Agony", cd = 24 }, { "Corruption", cd = 18 },
            { "Siphon Life", cd = 30 }, Filler("Wrack", "Shadow Bolt"), Any("Amplify Curse") } },
        { name = "Demonology", note = "Corruption and Bane of Agony, with Shadow Bolt in between.", pet = true,
          skills = { Once("Curse of the Elements"), { "Corruption", cd = 18 }, { "Bane of Agony", "Curse of Agony", cd = 24 },
            Filler("Shadow Bolt") } },
        { name = "Destruction", note = "Immolate and Corruption, with Incinerate in between.", pet = true,
          skills = { Once("Curse of the Elements"), { "Immolate", cd = 15 }, { "Corruption", cd = 18 },
            Filler("Incinerate", "Shadow Bolt"), Any("Conflagrate") } },
    },
    DRUID = {
        { name = "Balance", note = "Insect Swarm and Moonfire, with Starfire in between.", attack = false,
          skills = { Once("Faerie Fire"), { "Insect Swarm", cd = 12 }, { "Moonfire", cd = 12 }, Filler("Starfire", "Wrath") } },
        { name = "Feral", note = "Cat: Rake, Rip and Shred. Bear: Primal Bite and Lacerate.", attack = true,
          skills = { { "Moonfire", cd = 12 }, Filler("Wrath") },
          forms = {
            ["Cat Form"] = { { "Rake", cd = 9 }, Finisher("Rip", 12), Filler("Shred", "Claw"), Any("Tiger's Fury") },
            ["Bear Form"] = { "Primal Bite", { "Demoralizing Roar", cd = 30 }, Filler("Lacerate", "Swipe"), Any("Maul") },
          } },
    },
}

local function MakeSkill(entry)
    if type(entry) == "string" then entry = { entry } end
    for _, name in ipairs(entry) do
        local skill = DK.NewSkill("spell", name)
        if skill then
            if entry.mode then
                skill.mode = entry.mode
            elseif entry.cd then
                skill.mode = "loop"
            end
            if entry.cd and (entry.fixed or skill.cd == 0) then skill.cd = entry.cd end
            -- a list entry's channel belongs to its first name only
            if entry.channel and name == entry[1] then skill.channel = skill.channel or entry.channel end
            if entry.finisher then skill.finisher = true end
            return skill
        end
    end
end

local function MakeList(entries)
    local list = {}
    for _, entry in ipairs(entries) do
        local skill = MakeSkill(entry)
        if skill and not DK.Find(list, skill) then list[#list + 1] = skill end
    end
    return list
end

function DK.ClassPresets()
    return DK.PRESETS[DK.Class()] or {}
end

-- { skills, forms, found = how many of its skills you know }
function DK.ReadPreset(preset)
    local out = { skills = MakeList(preset.skills), forms = {}, found = 0 }
    out.found = #out.skills
    for form, entries in pairs(preset.forms or {}) do
        out.forms[form] = MakeList(entries)
        out.found = out.found + #out.forms[form]
    end
    return out
end

-- Fills the rotation you are on if it is still empty, else makes a new one
function DK.UsePreset(preset)
    local read = DK.ReadPreset(preset)
    if read.found == 0 then return nil, "You don't know any of these skills yet." end
    local r = DK.Active()
    if #r.skills > 0 or next(r.forms) then
        r = DK.NewRotation()
        if not r then return nil, "You can have up to " .. DK.MAX_ROTATIONS .. " rotations. Delete one first." end
        DotkeeperDB.active = #DotkeeperDB.rotations
    end
    r.name, r.skills, r.forms = preset.name, read.skills, read.forms
    r.attack, r.pet = preset.attack or false, preset.pet or false
    DK.editForm = nil
    DK.Refresh()
    return r
end
