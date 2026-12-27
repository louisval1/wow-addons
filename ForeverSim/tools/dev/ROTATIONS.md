# Forever-Sim: making a spec run WoWSims' own rotation (notes for whoever picks up a class)

Forever-Sim is a World of Warcraft addon (Lua 5.1, folder ForeverSim/, globals still named
SpecSimNS) that simulates fights in game. The person wants its default result to match WoWSims
Forever, and asked for WoWSims' own default rotation on every damage spec. Eleven specs are done
(tools/standards.py WHOLE). This file says how to do the rest.

## Setup on a fresh machine (about 15 to 20 minutes)
    cd ForeverSim && tools/setup.sh ~/ref
builds both engines into ~/ref (needs git, cargo, go, node, unzip; all are on github.com and the
usual package hosts). The tables in this branch were made with the versions in SOURCES.txt
(WoWSims a1e3125, reference cef14c1); setup.sh takes the newest of both, so numbers can move a
little. Then, from the ForeverSim folder, with
    export ENGINE=~/ref/mythicsim-forever-engine WOWSIMS=~/ref/wowsims-forever DUMPS=$(pwd)/tools/dev/dumps WORK=/tmp/fs-work; mkdir -p $WORK
- `N=300 TOP=20 python3 tools/dev/cmp.py <build>`: WoWSims' preset in WoWSims against its
  translation in the reference, per spell. Shows what the reference refuses or gets wrong.
- `tools/dev/cmpl.sh <build> [fights]`: the reference against the addon's Lua engine, per spell
  (standard requests of all 21 builds are in tools/dev/req/).
- `lua5.1 tools/dev/tr.lua <build> <seed> [spell keys]`: one Lua fight's casts with times.
- `lua5.1 tests/run.lua <build> <n>`: DPS, UNBOUND (effect kinds the Lua engine has no code for),
  APLUNKNOWN (rotation words it does not know), SPELL lines.
- Reference first-fight log: simOptions.debugFirstIteration=true puts result.logs in the outfile.
- tools/dev/dumps/ holds WoWSims' TypeScript presets read out as JSON (made by tools/refresh.sh).

## The two engines outside the addon 
- WoWSims Forever (the yardstick the person wants to match): ~/ref/wowsims-forever,
  `bin/wowsimcli sim --infile X.json --outfile Y.json` style (see tools/wowsims.py `ws_run`).
  Go sources under sim/, class code in sim/<class>/, rotation (APL) code in sim/core/apl*.go.
- "The reference" (MythicSim, a Rust port of WoWSims): ~/ref/mythicsim-forever-engine,
  `target/release/forever-engine prepare|sim --request X.json --outfile Y.json`.
  `prepare` turns a request into a flat description of the character (spells, auras, effects,
  rotation); `tools/convert.py <build> <prepared.json> Data/<build>.lua` turns that into the addon's
  data file. The addon's Lua engine (Engine/*.lua, Classes/*.lua) then runs it.

## How a build's standard is made
- tools/wowsims.py: `standard(build)` gives WoWSims' preset request for a build; `translate(ws, std,
  name, n)` rewrites it for the reference (adapt_rotation, light_prep, keep, channels, potions) and
  runs it. Env needed: ENGINE=~/ref/mythicsim-forever-engine WOWSIMS=~/ref/wowsims-forever
  DUMPS=/tmp/fsr/dumps WORK=<your own scratch folder>.
- tools/standards.py: WHOLE = builds whose standard is WoWSims' whole preset (gear, talents,
  rotation). The others are "setup only" (our old character and rotation + WoWSims' buffs).
- Eleven builds are already WHOLE and match. Read how it was done for them:
  `git show --stat de67b68` and the diff of tools/wowsims.py, tools/convert.py, Engine/APL.lua,
  Engine/Melee.lua, Classes/Warrior.lua, Classes/Shaman.lua in that commit.

## Your job
For each build you are given: make the addon's Lua engine run WoWSims' own default rotation on
WoWSims' preset character, so that its DPS and per-spell casts match WoWSims itself
(bin/wowsimcli), target within 2% of WoWSims' DPS at 400 fights.
The known problem is that the reference is behind WoWSims for these builds (details per build
below), so "match the reference" is not enough here. Two ways, use whichever works per rule:
1. Make translate() produce a request the reference prepares correctly (as was done for warriors).
2. Where the reference lacks a rule, keep WoWSims' rotation words in the data (convert.py can take
   rotation lines from the WoWSims request rather than the prepared file) and write the rule in
   Lua (Engine/APL.lua for rotation values and actions, Classes/<Class>.lua for effects), reading
   WoWSims' Go code for the exact behaviour. Then compare Lua with wowsimcli directly.
If a build gets there, add it to WHOLE in tools/standards.py and regenerate Data/<build>.lua.
If it cannot get within about 3%, leave that build as it is (do not add it to WHOLE, restore its
Data file) and say exactly what is missing.

## Rules
- Lua 5.1 only, no new dependencies. Code runs inside the game: no io/os in Engine or Classes.
- Do not change behaviour of other builds: `lua5.1 tests/run.lua <b> 200` gives the same DPS for
  the same seed when nothing changed; check feral-druid, fury-warrior, enhancement-shaman,
  mm-hunter before and after, and explain any changed number.
- `luac -p` every Lua file you touch.
- Regenerate only Data/<build>.lua for your builds (prepare + tools/convert.py). Leave the shared
  tables (Convert.lua, Buffs.lua, Extras.lua, Consumables.lua, Talents/, Gear/), ForeverSim.toc's
  version, README.txt and tools/package.sh alone: the engine thread regenerates and packages after
  merging. Engine/APL.lua, Engine/Core.lua and tools/wowsims.py are shared by every class, so keep
  changes there small and additive (new values, new branches), never reformat.
- Report per build: WoWSims DPS, addon-engine DPS, the per-spell rows that still differ, what
  changed (files, functions), and anything not done with its exact cause. Say plainly what was
  measured and what was not. Nothing here runs in the real game client.

## What is known per class (measured 2026-12-26, 200 to 400 fights)
- Mage (arcane-mage, fire-mage, frost-mage): WoWSims presets about 971, 1108, 1038 DPS; their
  translation in the reference lands 17 to 35% low. Found so far: the rotations cast Blink in the
  prepull (the reference has no such spell); they cast instants during a hardcast through the
  value `spellIsCasting` (adapt_rotation answers it as false); Arcane Explosion casts differ.
  Casting a second spell during a hardcast is new for the Lua engine: read sim/core/apl*.go and
  sim/core/cast.go first, and keep it off for classes whose rotation does not ask for it.
  Addon code: Classes/Mage.lua.
- Warlock (affliction-, demonology-, destruction-warlock): DONE, in WHOLE. WoWSims with our base
  race 1116, 1111, 1049 (1127, 1124, 1048 as the preset's Orc), reference 1128, 1100, 1055, addon
  engine 1127, 1098, 1055 (400 fights). What it took: no `curseOptions` in a preset means Curse of
  the Elements, `sacrificedDemon` became pactSacrifice / sacrificeSummon, elixirs and scrolls the
  reference has no place for count as bonus stats (wowsims.py warlock_options, translate). Lua: APL
  `channelSpell` with interruptIf (Rotation:should_interrupt_channel, Fight:interrupt_channel),
  dotBaseDuration, spellChanneledTicks; FX wrack (half points), siphon_life, incinerate;
  FX.low_target_crit is Blackthorne Boots' crit below 25% health, for any class.
  Left: WoWSims' Decimation damage bonus is always on, the reference's only below 35% (demonology
  1% low); WoWSims' affliction uses the offensive potion, the reference has one potion place.
  RACE=base makes cmp.py run WoWSims with our character's race.
- Shadow Priest: same casts as WoWSims but the reference does 15% MORE damage (about 1185 against
  1028). WoWSims has Spell Piercing (piercedHits in its output; sim/core/flags.go): Mind Blast
  normal hits average 1298, pierced 1466, crit x2.0; the reference gives every hit about 1476 and
  crit x2.5. Balance and Elemental match within 2 to 4%, so it is priest- or shadow-specific.
- Retribution: WoWSims' default is a "simple" rotation, not an APL; the reference refuses it.
- Survival: WoWSims' preset is melee and walks (`move` with recheckWhileMoving, refused by the
  reference in the light path; an empty action in group 2 item 18 is refused too). The Lua engine
  has walking now (Fight:move_to in Engine/Melee.lua).
- Smite Priest: no WoWSims preset mapped yet.
