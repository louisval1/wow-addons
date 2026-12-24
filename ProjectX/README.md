# Project X (prototype)

A turn-based party roguelike for World of Warcraft Forever, played in its own window. "Project X" is a placeholder name.
It is an original game: its rules, heroes, monsters, art and sounds were made for it.

Type `/px` or click the lantern on the minimap.

- Cards cost **time**, not energy. The hero who is first on the timeline acts next.
- Every monster spell shows when it lands, who it hits and its **Break** number. Deal that much damage first and it fails.
- Most spells hit whoever has the most **threat**.
- Point at a card to see what happens before your next choice.
- Win five fights, choosing a new card for each hero after each one. The last fight is a boss.

The window hides when real combat starts and comes back after. The run is saved with your other addon settings at logout or `/reload`.

Commands: `/px`, `/px scale 0.5`, `/px reset`, `/px minimap`, `/px combat`, `/px report`

## Working on it

| File | What it does |
| --- | --- |
| Data.lua | Heroes, cards, monsters, the path of a run |
| Engine.lua | The rules. Pure Lua, no game calls |
| Fight.lua | The fight screen, which plays back the Engine's events |
| Screens.lua | Window, map, rewards, help, end of run |

- `sh tests/run.sh` simulates 600 runs and clicks through the real screens. Needs Lua 5.1.
- `python3 tools/art.py`, then `python3 tools/blp.py Media`, rebuilds Media from `art-source/`. Delete the leftover .tga files except `icon.tga`.
- `lua5.1 tests/shots.lua DIR`, then `python3 tools/render.py X.txt X.jpg`, draws the screens without the game.
