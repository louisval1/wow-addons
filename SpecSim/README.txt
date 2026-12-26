SpecSim 0.1.0-dev3 (test build)
================================

Simulates your damage inside the game, in the background, a few milliseconds per frame.
It shows your DPS, where the damage comes from, what each stat is worth, and on item
tooltips how much DPS an item would gain or cost you.

Install
-------
Put the SpecSim folder in World of Warcraft\_forever_\Interface\AddOns and restart the game.

Use
---
/specsim           open the window
/specsim run       open it and start a run
/specsim fights N  fights per measurement (default 400; more is steadier and slower)
/specsim speed N   milliseconds of each frame the simulation may use (default 4)
/specsim tooltip   turn the line on item tooltips on or off

Pick a build, press Run, wait for the bar. The run pauses while you are in combat.

Ready in this build
-------------------
Every damage build of all nine classes:
Mage (Arcane, Fire, Frost), Priest (Shadow, Smite), Warlock (Affliction, Demonology,
Destruction), Druid (Balance, Feral cat), Shaman (Elemental, Enhancement), Rogue
(Assassination, Combat, Subtlety), Warrior (Arms, Fury), Hunter (Beast Mastery,
Marksmanship, Survival in melee), Paladin (Retribution).
Still to come: tanks and healers.

How closely it was checked
--------------------------
Each build was run on the same standard character in this addon and in the reference
engine it was rebuilt from, over thousands of fights. The gap is at most 0.5% for every
build (hover a build in the window for its own number). That says the addon follows the
reference; it does not say the reference matches the live game.

What it simulates
-----------------
Fights of about two minutes against one level 63 raid boss, with the usual raid buffs on
you and debuffs on the boss. Each build uses a standard set of talents, a standard
rotation and standard gear.
With "Use my character's stats" ticked it takes these from your character sheet as it is
at that moment (so your current buffs count, and raid buffs you do not have are missing):
  casters: spell power, crit, hit, Intellect, Spirit, mana and mana regeneration
  weapon and shot builds: attack power (ranged for Hunters), crit and hit, and the damage
    and speed of the weapons you hold, read from their tooltips
  Retribution and Enhancement: both lists
The line under the tick box shows what was read, so you can compare it with your character
sheet and your weapons. If you hold one weapon where the build is simulated with two, or
the other way round, the build's standard weapons are used and the line says so. Feral
Druids fight with paws, so their weapon is not read; they should be in cat form when they
press Run.
Weapon builds also get a "Weapon damage" value: what one more damage per second on the
main weapon (the ranged one for Beast Mastery and Marksmanship) is worth. Item tooltips
count it for weapons that go in that slot.
Not read from your character yet: your talents, and special effects of your gear
(trinkets, set bonuses, weapon procs and enchants). Those are the standard build's.

Credits
-------
The combat rules follow the MythicSim Forever engine, which is derived from wowsims.
Both are MIT licensed; see LICENSE-THIRD-PARTY.txt. The Lua code is new.
