# TamaWOW

A murloc virtual pet for WoW: Forever (Classic, interface 16001), in the spirit of the 1996 Tamagotchi. Type `/tama`.

## The loops
- **Egg**: a murloc egg washes ashore and hatches after about a minute (click it to keep it warm). Then you name it.
- **Hunger and Happy hearts** (4 each) drain over time. Meals fill hunger, snacks fill happiness but add weight, and five snacks in a row give a tummy ache.
- **Poop** appears after eating. Wash it away with Clean (or click one to scoop it), or the mess makes your murloc sick.
- **Sickness**: give Medicine, one or two doses.
- **Naps**: it gets sleepy and falls asleep on its own. Turn the Lights off while it sleeps.
- **Discipline**: from the child stage it sometimes calls for no reason or refuses food. Scold it then (never when it really needs something).
- **Attention calls**: the conch icon glows, a speech bubble shows the need, and you get a chat alert. A call ignored for 10 minutes is a care mistake.
- **Growing up**: Mrrglet (baby), Fryling (child), Finling (teen), then one of five adults decided by your care: Tidecaller (near-perfect care and discipline), Mrgler (solid care), Gorgemaw (overfed), Bogfin (often hungry or sick), Grumblefin (spoiled, undisciplined).
- **Mini-games** (Which Way?, Bubble Pop, Pearl Guess): a win gives a happy heart, every game burns weight and pays shells.
- **Shop**: shells buy extra foods, a rubber duck (boredom drains slower) and new homes (Coral Cove, Moonlit Lagoon, Cosy Hut).
- **The end**: adults grow old and return to the sea (about a week and a half of normal play with good care). Neglect, hunger or illness for too long can end a life early. A memorial keeps every murloc you raised, and a new egg starts the next generation.
- **WoW touches**: your murloc cheers when you level up (+10 shells) and gets a Fresh Catch treat when you fish.

## Time
The pet lives while you play. While you are logged out time runs at a quarter speed (settings: quarter, paused or real time), and being away never causes care mistakes, sickness or death.

## Controls
Click the icons above and below the screen, or use the A/B/C buttons like the toy: A moves the selection, B uses it, C goes back. Drag the device to move it. With the device closed, a little pet bubble shows how it is doing (drag to move, right-click for settings).

`/tama` open or close, `/tama mini`, `/tama scale 0.8-1.4`, `/tama status`, `/tama reset`.

## Development
- `sh tests/run.sh` runs the offline checks (Lua 5.1): simulation, every loop through the UI, 60 fps animation smoothness, login catch-up and random play.
- `lua5.1 tests/loops.lua DIR && sh tools/shots.sh DIR` renders previews of every screen from the real UI code (the mock doesn't draw edit boxes or the standard close button).
- Art: Codex paints `art-source/` (see `art-source/REQUESTS.md`); `python3 tools/art.py`, `python3 tools/fx.py`, then `python3 tools/blp.py Media` and delete the TGAs. Sounds: `python3 tools/sounds.py`.
