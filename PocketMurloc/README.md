# Pocket Murloc

A murloc virtual pet for WoW: Forever (Classic, interface 16001), a little handheld pet you raise from an egg. Type `/murloc`.

## The loops
- **Egg**: pick one of five coloured eggs (Reef, Coral, Deepsea, Sandy, Dusk); it hatches after about a minute (click it to keep it warm). Then you name it, and a short tour shows the buttons.
- **Hunger and Happy hearts** (4 each) drain over time. Meals fill hunger, snacks fill happiness but add weight, and five snacks in a row give a tummy ache.
- **Poop** appears after eating. Wash it away with Clean (or click one to scoop it), or the mess makes your murloc sick.
- **Sickness**: give Medicine, one or two doses.
- **Naps**: it gets sleepy and falls asleep on its own. Turn the Lights off while it sleeps.
- **Discipline**: from the child stage it sometimes calls for no reason or refuses food. Scold it then (never when it really needs something).
- **Attention calls**: the conch icon glows, a speech bubble shows the need, and you get a chat alert. A call ignored for 10 minutes is a care mistake.
- **Growing up**: Mrrglet (baby), Fryling (child), Finling (teen), then one of six adults decided by your care: Tidecaller (near-perfect care and discipline), Mrgler (solid care), Gorgemaw (overfed), Bogfin (often hungry or sick), Grumblefin (spoiled, undisciplined), and a secret one for the most devoted keepers of a later generation.
- **Mini-games** (Which Way?, Bubble Pop, Pearl Guess, Fish Catch, Mrgl Song): a win gives a happy heart, every game burns weight and pays shells.
- **Tricks**: teach Wave, Dance and Bow from the Play menu. A murloc that knows tricks shows them off on its own.
- **Wishes**: teens and adults sometimes wish for a food or a game. Grant it within 30 minutes for a bonus.
- **Traits**: every murloc has one or two traits (Big Eater, Early Riser, Sweet Tooth, Sporty, Tidy, Hardy, Cheerful, Clever) that change how it lives. Eggs inherit them.
- **Shop and wardrobe**: shells buy extra foods, a rubber duck, new homes and 16 hats (two of them seasonal).
- **Album and achievements**: every form you raise and every souvenir home you find fills the album; silhouettes and hints show what's missing. 20 achievements pay shells.
- **Friends**: guildmates and group members with Pocket Murloc show up in the Friends page. Wave (their murloc visits yours), send a candy gift, race your murlocs, or pair up two adults so your next eggs inherit traits from both.
- **Adventure**: quests (+3) and bosses (+6) earn shells (40 a day), new zones +2, and six zones unlock a souvenir home. Resting in an inn makes boredom drain at half speed.
- **Fair play**: in dungeons and raids hunger and happiness don't drain at all. In combat, in instances or while AFK nothing becomes a care mistake and no alerts interrupt you; one summary line comes when you're free.
- **The end**: adults grow old and return to the sea (30 to 66 hours of play as an adult, longer with good care). Neglect, hunger or illness for too long can end a life early. A memorial keeps every murloc you raised, and a new egg starts the next generation.
- **Colours**: your murloc keeps its egg's colour. Pairing two colours can lay a special egg (Sunset, Seafoam, Orchid, Midnight, Pearl), special pairs can give the rare Abyssal, and 1 hatch in 50 is shiny. The Colours page shows them all.
- **Life**: a bond that grows with care, a secret favourite and hated food, a diary that writes itself, murloc chatter, mailbox gifts and murloc tooltips on players.
- **Coming back**: weekly quests, a weekly treasure hunt, an egg basket (gift spare eggs to friends), a 66-slot colour collection, furniture and device skins, and Net Haul with a friend.
- **WoW touches**: your murloc cheers when you level up (+10 shells) and gets a Fresh Catch treat when you fish. It eats real raw fish and food from your bags (one item per feed), reacts to murloc targets, rare loot, your death, Duskwood, snow and rain, darkens in your evening, answers your emotes and celebrates WoW holidays. A daily gift and visit streak reward coming back.

## Time
The pet lives while you play. While you are logged out time runs at a quarter speed (settings: quarter, paused or real time), and being away never causes care mistakes, sickness or death.

## Controls
Click the icons above and below the screen. The status window at the bottom shows the hearts, age, weight, discipline and mood (click it for the full status book). Escape backs out of a menu or game, and closes the device when nothing is open. Drag the device to move it. With the device closed, a little pet bubble shows how it is doing (drag to move, right-click for settings).

`/murloc` open or close, `/murloc mini`, `/murloc minimap`, `/murloc scale 0.8-1.4`, `/murloc status`, `/murloc log` (`/murloc log stats`), `/murloc reset`. The minimap button opens it too.

## Development
- `sh tests/run.sh` runs the offline checks (Lua 5.1): simulation, every loop through the UI, 60 fps animation smoothness, login catch-up, bags/world/holidays/reminders and random play.
- `lua5.1 tests/loops.lua DIR && sh tools/shots.sh DIR` renders previews of every screen from the real UI code (the mock doesn't draw edit boxes or the standard close button).
- Art: Codex paints `art-source/` (see `art-source/REQUESTS.md`); `python3 tools/art.py`, `python3 tools/fx.py`, then `python3 tools/blp.py Media` and delete the TGAs. Sounds: `python3 tools/sounds.py`.
