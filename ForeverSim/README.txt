Forever-Sim 1.0.0-rc1 (release candidate)
=========================================

A damage simulator inside the game, for every damage spec of WoW Forever. It fights
thousands of boss fights in the background with your character and shows your damage per
second, where it comes from, what each stat is worth, and what a piece of gear would gain
or cost you. Its standard setup is the one WoWSims Forever uses for your spec.

Install
-------
Put every folder from the zip in World of Warcraft\_forever_\Interface\AddOns and restart
the game: ForeverSim itself, and the ForeverSimGear_... folders. Those hold the item, set
and talent tables of one class each; only your own class's is loaded, when it is needed.
If you had SpecSim or an older Forever-Sim test build, delete its folders first.

Quick start
-----------
1. Type /fsim, or click the gold infinity button on the minimap.
2. Press Run and wait for the bar (under a minute; it pauses while you are in combat).
3. Read the ring: your damage per second, give or take the luck of the fights.
4. Open Gear or Raid upgrades to see what would make it higher.

The window
----------
The window shows the spec your talent points are in, and follows you when you respec. It
drags from anywhere and remembers its place. The minus button shrinks it to a small bar.
Hover the ring for the longer account of the result, and the "Your character" box for what
was read from your character.

Your character
  Built from the gear, enchants and set bonuses you wear and from your talent points.
  Buffs that happen to be on you play no part, so the number is the same in town and in a
  raid. Only the raid buffs, consumables and boss debuffs chosen in the window count.
  A Hunter with Lone Wolf fights without a pet.
Raid buffs, Consumables, Boss debuffs
  Ticked: the fight has the group's standard set. Not ticked: the group is left out.
  "Choose" slides a panel out with every member of the group. Untick single ones, pick
  which flask, food, potion or elixir is used, and tick the ones that are "not in the
  standard set" if your raid has them.
  "From WoWSims" in that panel takes a WoWSims export (Export, then JSON): its raid buffs,
  boss debuffs, consumables and fight length.
Fight length
  Three minutes, as in WoWSims. Click it for about two minutes.
Damage by spell, What each stat is worth
  Filled by every run. A stat within the luck of the fights reads "no clear gain".

Gear (Gear button)
------------------
Left: what you wear. Click a slot to list what your class can wear there, best first by
the stat values of your last run. Type in "Find by name" to search. Click an item to pick
it; pick in as many slots as you like, then press "Simulate my picks" to fight with all of
them at once. The ring then shows the result with your picks and the gain. "Try the 8 best"
fights with each of the top items of the list alone. "Reset to worn" clears your picks.
Grey "about" numbers are estimates from stat values; the others were fought.
Your enchant on a slot is kept for the new item, and set bonuses lost or gained count.
"Item level up to" hides higher items (72 at first: higher ones are in the game's files but
not obtainable yet). Change the number, or empty the box to list everything.

Raid upgrades (Raid upgrades button)
------------------------------------
Pick Hyjal Summit, The Barrow Deeps or Onyxia's Lair and press "Find upgrades". The addon
fights with the likeliest drops of that raid, each alone against what you wear, and lists
the five best with the slot, the boss that drops it and the damage gained. Do a normal run
first: its stat values decide which drops are worth fighting with.

History (History button)
------------------------
Every run and every gear simulation adds a line: when, what, the result and the change
against your newest plain run. Click a line to compare the others with that one instead.
The last 60 lines per spec are kept between sessions.

On items
--------
Tooltip line          what the item is worth by the stat values of your last run
Shift + right-click   fights with the item in place of what you wear and prints the result
Character sheet       after a run, each worn item shows what it is worth

Commands
--------
/fsim              open the window (/foreversim also works)
/fsim run          open it and start a run
/fsim gear         open the gear panel
/fsim import       paste a WoWSims export
/fsim compare LINK fight with an item in place of what you wear
/fsim buffs        count the buffs that are on you (reads your character sheet), or not
/fsim minimap      show or hide the minimap button
/fsim fights N     fights per measurement (default 400; more is steadier and slower)
/fsim speed N      milliseconds of each frame the simulation may use (default 4)
/fsim tooltip      turn the line on item tooltips on or off
/fsim sheet        turn the item values on your character sheet on or off
/fsim click        turn Shift + right-click comparing on or off
/fsim rank         rank the damage builds of your class on your gear
/fsim debug        print what the game says about your talents, if they cannot be read

Specs
-----
Mage (Arcane, Fire, Frost), Priest (Shadow, Smite), Warlock (Affliction, Demonology,
Destruction), Druid (Balance, Feral cat), Shaman (Elemental, Enhancement), Rogue
(Assassination, Combat, Subtlety), Warrior (Arms, Fury), Hunter (Beast Mastery,
Marksmanship, Survival in melee), Paladin (Retribution).
Damage specs only: no tanks or healers.
Every build uses WoWSims' own rotation, raid buffs, boss debuffs, consumables and fight
length, except Smite Priest, for which WoWSims has no setup: it uses this addon's own
rotation with WoWSims' buffs, debuffs and consumables.

How close it is to WoWSims
--------------------------
Measured outside the game, on each build's standard character over thousands of fights:
  Mage builds: within 0.5% of WoWSims.
  Warlock builds: within 1.1%.
  Shadow, Retribution, Survival, Fury: 1 to 2.5% lower.
  Hunter (Beast Mastery, Marksmanship), Shaman, Rogue, Druid, Arms: 1 to 5% lower.
On two real characters with their own gear and talents: a Marksmanship Hunter 0.5% under
WoWSims, a Feral Druid 0.7% under.
In the game it has been run on a Marksmanship Hunter and a Feral Druid. The other specs
have been checked outside the game only.

Limits
------
- Your race's small stat differences are not counted yet.
- Your weapon's damage and speed are read from the game as they are when you press Run.
- The rotation is the standard one for your spec; you cannot edit it.
- Gear effects that only matter when you are hit, or only heal, are left out. A few items
  that call a pet or guardian are not simulated.
- Talents the addon reads but cannot follow are named in the window when you have them.
- One target, a level 63 raid boss. No movement beyond walking in.

Credits
-------
The combat rules follow the MythicSim Forever engine and WoWSims Forever, both MIT
licensed; see LICENSE-THIRD-PARTY.txt. The Lua code is new. Fonts: Hanken Grotesk and
Fredoka (SIL Open Font License, in Fonts). The idea of an in-game simulator comes from Xn's
Warlock Sim; none of its code, data or art is used.
