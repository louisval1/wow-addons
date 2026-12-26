SpecSim 0.1.0-dev6 (test build)
================================

Simulates your character inside the game, in the background, a few milliseconds per frame.
It shows your damage, threat or healing per second, where it comes from, what each stat is
worth, and what an item would gain or cost you.

Nothing in this build has been run in the real game yet. See "Please check" at the end.

Install
-------
Put every folder from the zip in World of Warcraft\_forever_\Interface\AddOns and restart
the game: SpecSim itself, and the SpecSimGear_... folders. Those hold the item, enchant, set
and talent tables of one class each, and only your own class's is loaded, when it is needed.
If you had an older test build, delete its folders first.

Use
---
/specsim              open the window
/specsim run          open it and start a run
/specsim rank         rank the damage builds of your class on your gear
/specsim compare LINK simulate an item in place of what you wear (type "/specsim compare ",
                      shift-click the item, press Enter). Shift + right-click on an item
                      does the same.
/specsim fights N     fights per measurement (default 400; more is steadier and slower)
/specsim speed N      milliseconds of each frame the simulation may use (default 4)
/specsim tooltip      turn the line on item tooltips on or off
/specsim sheet        turn the item values on your character sheet on or off
/specsim click        turn Shift + right-click comparing on or off

Pick a build, press Run, wait for the bar. The run pauses while you are in combat.

The tick boxes
--------------
Use my character      your stats, weapons and the special effects of your gear, in place of
                      the build's standard character
Use my talents        your own talent points, in place of the build's standard ones
Raid buffs, Consumables, Boss debuffs
                      ticked: the fight has the full usual set, whatever you have on you at
                      the moment. Not ticked: that group is left out.

Ready in this build
-------------------
Damage: Mage (Arcane, Fire, Frost), Priest (Shadow, Smite), Warlock (Affliction,
Demonology, Destruction), Druid (Balance, Feral cat), Shaman (Elemental, Enhancement), Rogue
(Assassination, Combat, Subtlety), Warrior (Arms, Fury), Hunter (Beast Mastery,
Marksmanship, Survival in melee), Paladin (Retribution).
Tanks: Protection Warrior, Protection Paladin, Feral (Bear) Druid. The main number is threat
per second; damage dealt and damage taken per second are shown beside it.
Healers: Holy Paladin, Holy Priest, Restoration Druid, Restoration Shaman. The main number
is healing per second.
Not built: Discipline Priest.

How closely it was checked
--------------------------
Each build was run on the same standard character in this addon and in the reference
engine it was rebuilt from, over thousands of fights. Hover a build in the window for its
own number. That says the addon follows the reference; it does not say the reference
matches the live game.
  Damage builds: within 0.5%.
  Tanks: threat within 1%, damage taken within 1%. Protection Paladin's damage dealt is
    2% high.
  Healers: Holy Paladin, Holy Priest and Restoration Shaman within 1%. Restoration Druid
    is 2.5% low.
  Stat values: 119 pairs of damage build and stat agree with the reference. For tanks,
    armor, Strength, Agility and block value were checked on Protection Warrior and agree.
    Healer stat values were not checked one by one.
  Items: about 45 pairs of build and item agree within 0.6%.
  Raid tick boxes: every damage build within about 1% with one group off; up to 1.7% with
    all three off (Survival Hunter 3%).
  Talents: for most damage builds every single talent was moved in the reference and in
    the addon and the two agree. Known gaps are listed under "Limits".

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
Your gear's special effects
---------------------------
With "Use my character's stats" ticked, the standard character's procs, on-use effects,
weapon enchants and set bonuses are taken out and the ones of the gear you wear are put in:
trinkets, weapon procs, enchants such as Crusader, and set bonuses by the number of pieces
you wear. The "Your gear" line under the DPS says how many were counted, and names any
effect the addon knows about but cannot simulate yet. On-use items are used when ready,
the way the reference engine does it.
Each run also measures what the effect of each such item you wear is worth, by fighting
again without it. Item tooltips add that to the item's stats. For an item you do not wear,
the tooltip says when it has an effect that is not counted, and /specsim try measures it.
A proc is a matter of luck, so these values wobble more than stat values; use more fights
for a steadier number.
Limits: a set bonus is part of your DPS but is not added to the tooltip of single pieces.
Effects that only matter when you are hit, or only heal, are left out. A few items that
call a pet or guardian are not simulated yet.

Not read from your character yet: your talents. Those are the standard build's.

Credits
-------
The combat rules follow the MythicSim Forever engine, which is derived from wowsims.
Both are MIT licensed; see LICENSE-THIRD-PARTY.txt. The Lua code is new.
