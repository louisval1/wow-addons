# Project X (prototype)

A single-player roguelike of ability cards, gear and boss fights, played in a window inside WoW Forever.
The game, its heroes, monsters, art and sounds are original.

## Play

Copy the `ProjectX` folder into `World of Warcraft\_forever_\Interface\AddOns`, restart the game and type `/px`.

- Pick Krugga (orc warrior), Selwyn (human mage), Tazji (troll rogue) or Orrun (storm caller). Maelis (owl archer) is an Epic hero: win a run with two different heroes to unlock her.
- Each turn you draw 5 ability cards and have 3 Energy. Click a card to use it on the targeted monster, then End turn.
- The symbol over a monster is its next move; the number is what each hit will really do to you.
- Win gold, abilities and gear. Between fights, open **Hero and gear** to train abilities (Rank 1 to 3), forge gear (up to +3) and swap pieces.
- A run is sixteen stops, with bosses at stops 5, 14 and 16. At half health a boss changes its plan. Winning unlocks a harder War Rank.
- Keys in a fight: 1 to 8 use a card, 9 and 0 the special moves, Tab aims at the next monster, Space ends the turn.

Power adds to every hit. Armor comes off each Physical hit, and Fire, Frost, Nature and Shadow Resistance off hits of
their kind, up to half the hit.

Commands: `/px`, `/px scale 0.5`, `/px reset`, `/px minimap`, `/px combat`, `/px keys`, `/px report`.
The window hides in real combat, and a small button brings it back afterwards. WoW saves your run when you log out or `/reload`.

## Files

| File | What it holds |
| --- | --- |
| `Data.lua` | Heroes, abilities, gear, monsters, the road |
| `Engine.lua` | All rules, with no WoW calls |
| `Fight.lua` | The fight screen: plays the Engine's events |
| `Screens.lua` | Window, hero choice, road, loot, gear, merchant, end, help |
| `Scenery.lua` | Moving backgrounds |
| `Widgets.lua` | Cards, gear pictures, bars, animated figures |

- `sh tests/run.sh` checks everything offline (Lua 5.1). `tests/sim.lua` prints win rates for three kinds of player.
- `python3 tools/art.py && python3 tools/blp.py Media && find Media -name '*.tga' ! -name icon.tga -delete` rebuilds the art from `art-source/grim`.
- `lua5.1 tests/shots.lua DIR` dumps every screen, and `python3 tools/render.py DIR/04-fight.txt out.jpg` draws one.
