-- Spells for the tests: made-up ids, lengths and cooldowns close to the game's.
local list = {
    { "Serpent Sting", dot = 15 }, { "Arcane Shot", base = 6 }, { "Multi-Shot", base = 10 }, { "Steady Shot", cast = 1.5 },
    { "Hunter's Mark" }, { "Rapid Fire", base = 300, gcd = 0, helpful = true }, { "Bestial Wrath", base = 120, gcd = 0, helpful = true },
    { "Aimed Shot", base = 6, cast = 2 }, { "Sniper Shot", base = 15, cast = 4 }, { "Summon Hawk", base = 60 },
    { "Strider Kick", base = 6 }, { "Immolation Trap", base = 15, dot = 15 }, { "Wing Clip" }, { "Mongoose Bite", base = 5 },
    { "Raptor Strike", base = 6, gcd = 0 }, { "Trueshot Aura", passive = true },
    { "Corruption", dot = 18, cast = 2 }, { "Immolate", dot = 15, cast = 2 }, { "Shadow Bolt", cast = 2.5 },
    { "Bane of Agony", dot = 24 }, { "Siphon Life", dot = 30 }, { "Curse of the Elements" }, { "Incinerate", cast = 2.5 },
    { "Amplify Curse", base = 180, gcd = 0, helpful = true }, { "Conflagrate", base = 10 },
    { "Wrack", channel = 3, text = "Causes 90 Shadow damage over 3 sec." },
    { "Shadow Word: Pain", dot = 24 }, { "Devouring Plague", dot = 24, base = 24 }, { "Mind Blast", base = 8, cast = 1.5 },
    { "Shadow Word: Death", base = 18 }, { "Mind Flay", channel = 3, text = "Causes 90 Shadow damage over 3 sec." },
    { "Smite", cast = 2 }, { "Holy Fire", dot = 10, cast = 3 }, { "Penance", base = 10, channel = 2 },
    { "Rend", dot = 21 }, { "Mortal Strike", base = 6 }, { "Slam", cast = 1.5 }, { "Execute" }, { "Overpower", base = 5 },
    { "Heroic Strike", gcd = 0 }, { "Bloodthirst", base = 6 }, { "Whirlwind", base = 10 }, { "Reckless Swings", base = 15 },
    { "Death Wish", base = 180, helpful = true }, { "Shield Slam", base = 6 }, { "Sunder Armor" }, { "Revenge", base = 5 },
    { "Shield Block", base = 5, gcd = 0, helpful = true }, { "Battle Stance", gcd = 0, helpful = true },
    { "Defensive Stance", gcd = 0, helpful = true }, { "Berserker Stance", gcd = 0, helpful = true },
    { "Holy Strike", base = 6 }, { "Consecration", base = 8, helpful = true, dot = 8 }, { "Judgement", base = 10, gcd = 0 },
    { "Hammer of Wrath", base = 6 }, { "Holy Shield", base = 10, helpful = true },
    { "Slice and Dice", gcd = 1, finisher = true, helpful = true }, { "Shank", gcd = 1, base = 10 },
    { "Eviscerate", gcd = 1, finisher = true }, { "Mutilate", gcd = 1 }, { "Sinister Strike", gcd = 1 }, { "Hemorrhage", gcd = 1 },
    { "Cold Blood", gcd = 0, base = 180, helpful = true }, { "Garrote", gcd = 1, dot = 18 }, { "Ambush", gcd = 1 },
    { "Ghostly Strike", gcd = 1, base = 20 }, { "Premeditation", gcd = 0, base = 120 }, { "Blade Flurry", gcd = 1, base = 120, helpful = true },
    { "Adrenaline Rush", gcd = 1, base = 300, helpful = true }, { "Stealth", gcd = 0, base = 10, helpful = true },
    { "Rupture", gcd = 1, finisher = true, dot = 16, text = "Finishing move. 1 point: 40 over 8 sec. 5 points: 200 over 16 sec." },
    { "Flame Shock", base = 6, dot = 12 }, { "Chain Lightning", base = 6, cast = 2 }, { "Lightning Bolt", cast = 2.5 },
    { "Earth Shock", base = 6 }, { "Stormstrike", base = 8 }, { "Lightning Mastery", base = 120, gcd = 0, helpful = true },
    { "Rage of the Farseer", base = 120, helpful = true },
    { "Arcane Wrath", base = 6, cast = 3 }, { "Arcane Blast", cast = 1.5 }, { "Arcane Power", base = 180, gcd = 0, helpful = true },
    { "Presence of Mind", base = 180, gcd = 0, helpful = true }, { "Scorch", cast = 1.5 }, { "Fire Blast", base = 8 },
    { "Fireball", cast = 3, text = "Hurls a fireball for 500 damage and 40 more over 4 sec." }, { "Combustion", base = 180, gcd = 0, helpful = true },
    { "Frostbolt", cast = 2.5 }, { "Ice Barrier", base = 60, helpful = true },
    { "Faerie Fire" }, { "Insect Swarm", dot = 12 }, { "Moonfire", dot = 12 }, { "Starfire", cast = 3 }, { "Wrath", cast = 1.5 },
    { "Cat Form", helpful = true }, { "Dire Bear Form", helpful = true }, { "Bear Form", helpful = true }, { "Moonkin Form", helpful = true },
    { "Rake", gcd = 1, dot = 9 }, { "Shred", gcd = 1 }, { "Tiger's Fury", gcd = 0, base = 30, helpful = true },
    { "Rip", gcd = 1, finisher = true, dot = 12, text = "Finishing move. Causes 200 damage over 12 sec." },
    { "Primal Bite", base = 6 }, { "Lacerate" }, { "Maul", gcd = 0 }, { "Demoralizing Roar" }, { "Shadowform", helpful = true },
}
local out = {}
for i, s in ipairs(list) do
    s.name = s[1]
    if s.dot and not s.text then s.text = "Causes 100 damage over " .. s.dot .. " sec." end
    out[100000 + i] = s
end
return out
