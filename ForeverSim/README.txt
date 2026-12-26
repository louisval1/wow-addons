Forever-Sim 0.1.0-dev25 (test build)
================================

Simulates your character inside the game, in the background, a few milliseconds per frame.
It shows your damage, threat or healing per second, where it comes from, what each stat is
worth, and what an item would gain or cost you.

Nothing in this build has been run in the real game yet. See "Please check" at the end.

Install
-------
Put every folder from the zip in World of Warcraft\_forever_\Interface\AddOns and restart
the game: ForeverSim itself, and the ForeverSimGear_... folders. Those hold the item, enchant, set
and talent tables of one class each, and only your own class's is loaded, when it is needed.
If you had an older test build, delete its folders first.

Use
---
/fsim              open the window
/fsim run          open it and start a run
/fsim rank         rank the damage builds of your class on your gear
/fsim compare LINK simulate an item in place of what you wear (type "/fsim compare ",
                      shift-click the item, press Enter). Shift + right-click on an item
                      does the same.
/fsim ui           print what the game says about a few of the window's texts (for a
                      text that does not show)
/fsim gear         slide the gear panel out of the window (also the Gear button)
/fsim fights N     fights per measurement (default 400; more is steadier and slower)
/fsim speed N      milliseconds of each frame the simulation may use (default 4)
/fsim tooltip      turn the line on item tooltips on or off
/fsim sheet        turn the item values on your character sheet on or off
/fsim click        turn Shift + right-click comparing on or off
/fsim import       paste a WoWSims export (Export, then JSON) to take its raid buffs,
                      boss debuffs, consumables and fight length. Also reached with
                      "From WoWSims" in each Choose panel. Gear, talents and stats still
                      come from your character, and the rotation stays this addon's own.
/fsim minimap      show or hide the minimap button (a click on it opens the window,
                      dragging moves it around the minimap)
/fsim debug        print what the game says about your talents, to send along when
                      the window says they could not be read

The standard setup of every build (raid buffs, boss debuffs, consumables, fight length) is
the one WoWSims Forever uses for that spec. Marksmanship and Beast Mastery also use WoWSims'
rotation; the other specs use the reference engine's rotation until WoWSims' can be run.
The big number is in the ring; hover the ring for the longer account of the result, and the
"Your character" box for everything that was read from your character.

Press Run and wait for the bar. The run pauses while you are in combat.
The window shows the spec your talent points are in, and follows it when you respec.

The choices
-----------
The fights always use your own character: the stats on your character sheet, your weapons,
the special effects of your gear and your talent points.
Raid buffs, Consumables, Boss debuffs
                      ticked: the fight has the full usual set, whatever you have on you at
                      the moment. Not ticked: that group is left out.
Choose                beside each of those three: slides a panel out of the right side of
                      the window with the list of what is in the group. Untick
                      single buffs, consumables or debuffs to leave only those out.
                      In the Consumables list every kind names what is used (which flask,
                      which food, which potion, each elixir). "Change" lists the others of
                      that kind with what they give; click one to use it, or None. Kinds the
                      standard set leaves empty are listed as "none" and can be filled.
                      At the end of the Raid buffs and Boss debuffs lists come the ones
                      that are "not in the standard set" (Leader of the Pack, Curse of the
                      Elements, Gift of Arthas and others, by build). They are off until
                      you tick them, for matching another simulator's setup.
Fight length          click "3 minutes" to switch to a fight of about two minutes and
                      back. Three minutes is what WoWSims uses, and the default. Healing
                      builds always fight three minutes.
                      The choices are kept between sessions.

The gear panel (Gear button, or /fsim gear)
----------------------------------------------
There is one window. Gear and the three lists slide out of its right side as a panel, and the
same button, or the X on the panel, slides it back in.
Left: what you wear in each slot. Click a slot to list the items your class can use there
(item level 45 and up), best first by the stat values of your last run. Type in the search
box to find one by name. Click an item to pick it for that slot (click it again to take it
back); the pick shows on the left in green, with a dot. Pick in as many slots as you like, then press
"Simulate my picks": one run fights with all of them in place of what you wear. The big
number of the window then shows the result with your picks on, with the gain over what you
wear beside it, until you reset or change the picks. "Reset to worn" puts every slot back to what you wear. "Try the 8 best" fights with
each of the top items of the list on its own and writes the real change beside each.
Grey numbers are estimates from stat values, which leave out special effects (those items
are marked with *). Your enchant on a slot is kept for the new item. The item list follows
the reference engine's copy of the live game; items the game says it does not have are
hidden.
Do a normal run first, or the list is ordered by item level only.
"Item level up to": the game's data also holds items of raids that are not open yet, and
nothing in the game says which. Type the highest item level you can get now and higher items
are left out of every list. Empty lists everything.

History (History button)
------------------------
Every finished run and every gear simulation (picks, "Try the 8 best", Shift + right-click)
adds a line: when, what, the result, and the change against your newest plain run ("your
gear"). Click a line to compare all the others with that one instead; click it again to go
back. The last 60 lines per spec are kept between sessions. "Clear history" empties it.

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
  Gear tables: for every build, taking the standard gear's effects out and putting them
    back gives the same result (within 0.6% for the two shield tanks).
  Talents: for every build, each talent was set to none and to full in the reference and
    in the addon, one at a time. Nearly all agree within 1.5%; the widest single-talent
    gaps are 2 to 3% (Arcane without Pyroblast, Enhancement without Stormstrike,
    Restoration Druid without Wild Growth). Then 12 random builds per spec with six talents
    changed at once: 327 of 336 agree within 3%. The other nine: four Restoration Druid
    mixes (3 to 5% low), and five unusual mixes, the worst an Arcane build that runs out of
    mana (18% low), Demonology with Demonic Sacrifice but without Demonic Pact (11% low)
    and a Retribution mix (6% high).

What it simulates
-----------------
Fights of about two minutes (three for healers) against one level 63 raid boss. Each build
has a standard character: talents, rotation, gear, raid buffs, consumables and the debuffs
a raid keeps on the boss. The tick boxes replace parts of it with your own.

Your stats
  Taken from your character sheet as it is when you press Run.
  casters: spell power, crit, hit, Intellect, Spirit, mana and mana regeneration
  weapon and shot builds: attack power (ranged for Hunters), crit and hit, and the damage
    and speed of the weapons you hold, read from their tooltips
  Retribution, Enhancement and Protection Paladin: both lists
  healers: healing power, spell crit, Intellect, Spirit, mana and mana regeneration
  tanks: attack power, crit, hit and weapon. Armor, defense, dodge, parry and block are the
    standard character's, not yours. The window still says what one more point of each is
    worth in damage taken.
The line under the tick boxes shows what was read, so you can compare it with your
character sheet and your weapons. If you hold one weapon where the build is simulated with
two, or the other way round, the build's standard weapons are used and the line says so.
Feral Druids fight with paws, so their weapon is not read; be in cat or bear form when you
press Run.
With the raid boxes ticked, buffs and consumables you do not have on you at that moment
are added to what was read, so you get a raid number while standing in town.

Your gear's special effects
  The standard character's procs, on-use effects, weapon enchants and set bonuses are taken
  out and the ones of the gear you wear are put in. The "Gear" line under the result says
  how many were counted, and names any effect the addon knows about but cannot simulate.
  Each run also measures what the effect of each such item is worth, by fighting again
  without it. A proc is a matter of luck, so these values wobble more than stat values.

Your talents
  Your talent points are read and every talent that differs from the standard build is
  changed. The "Talents" line says how many differ and names any the addon cannot follow.
  The rotation stays the standard one for the build, so pick the build closest to how you
  play: a build that lacks the main talent of its rotation gives a poor number.

Items
-----
Tooltip line          from the stat values of your last run: quick, and without the item's
                      special effect unless it was measured
Shift + right-click   fights again with the item in place of what you wear, stats, effect
                      and weapon together. This is the number to trust. The result is
                      printed in chat and then shown on that item's tooltip.
Character sheet       after a run with your character, each worn item shows what it is worth
Tanks get two numbers: threat, and damage taken per second.

Rank my builds
--------------
Runs every damage build of your class on your stats and gear, each with its own standard
talents and rotation, and lists them. Tank and healer builds are not ranked: their numbers
are not comparable with damage.

Limits
------
- A set bonus is part of your result but is not added to the tooltip of single pieces.
- Gear effects that only matter when you are hit, or only heal, are left out. A few items
  that call a pet or guardian are not simulated.
- Healers heal one target that always needs healing. Heals that would land on a full health
  bar are cut by a fixed share per spell, the same one the reference engine uses. Mana
  matters over the three minutes. Discipline Priest is not built.
- Tanks: see above for what is read. Protection Paladin deals 2% too much damage, and
  Restoration Druid heals 2.5% too little, against the reference.
- Talents the addon reads but cannot follow yet are named in the window when you have them.
  Each talent is laid over the standard build on its own, so two talents that change the
  same thing can add up wrongly in rare mixes (see the checks above).
- Fire Mage is 0.3% low, Survival Hunter is up to 3% high with raid buffs off.

Please check in the game (nothing here has run in the real client)
-------------------------------------------------------------------
1. The window opens with /fsim and fits your screen.
2. The line with what was read matches your character sheet and your weapons.
3. The "Talents" line: the number of differing talents looks right for your build.
4. The "Raid" line: it names buffs as missing only when you really do not have them.
5. Shift + right-click on an item in your bags starts a comparison (if not, use
   /fsim compare and tell me).
6. Values appear beside the slots of your character sheet after a run.
7. The game stays smooth during a run. If not, /fsim speed 2.

Credits
-------
The combat rules follow the MythicSim Forever engine, which is derived from wowsims.
Both are MIT licensed; see LICENSE-THIRD-PARTY.txt. The Lua code is new.
The idea of an in-game simulator comes from Xn's Warlock Sim; none of its code, data or art
is used.
