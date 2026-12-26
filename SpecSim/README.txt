SpecSim 0.1.0-dev1 (test build)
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
Mage (Frost, Fire, Arcane), Priest (Shadow, Smite), Warlock (Destruction),
Druid (Balance), Shaman (Elemental).
Still to come: Affliction and Demonology Warlock, Feral Druid, Enhancement Shaman,
Rogue, Warrior, Hunter, Retribution Paladin. Tanks and healers after that.

What it simulates
-----------------
Fights of about two minutes against one level 63 raid boss, with the usual raid debuffs
on the boss. Each build uses a standard set of talents and a standard rotation.
With "Use my character's stats" ticked it takes spell power, crit, hit, Intellect, Spirit,
mana and mana regeneration from your character sheet as it is at that moment (so your
current buffs count). Special effects of your own gear (trinkets, set bonuses, procs) and
your own talent choices are not read yet.

Credits
-------
The combat rules follow the MythicSim Forever engine, which is derived from wowsims.
Both are MIT licensed; see LICENSE-THIRD-PARTY.txt. The Lua code is new.
