# Pocket Murloc changelog

## 1.0.1 (2026-12-27): bug fixes
- Fixed a Lua error when hovering over things in the world ("Secret values are only allowed during untainted execution"). The game now hides some tooltip details from addons; Pocket Murloc skips those and still adds the murloc line wherever it's allowed.
- The same protection for the murloc-target reaction, loot reactions and boss kills, so instances and protected chat can't raise that error either.
- The little pet bubble now shows your murloc in its real colour and markings, and its egg in the egg's colour.

## 1.0.0 (2026-12-22): first release
Hatch, raise and care for your own little murloc in a hand-painted seashell device, right inside WoW: Forever.

- Full virtual-pet care: hunger and happiness hearts, discipline, weight, naps and lights, messes, sickness and medicine, calls for attention and care mistakes.
- Six adult forms decided by your care (Tidecaller, Mrgler, Gorgemaw, Bogfin, Grumblefin and the secret Pearlfin), a life of about 30 to 66 hours of play, and new generations that inherit traits and colours.
- Eleven colours: five starter eggs, five special colours bred by pairing with painted markings, a rare Abyss and a 1 in 50 shiny.
- Six mini-games: Which Way?, Bubble Pop, Pearl Guess, Fish Catch, Mrgl Song and the co-op Net Haul.
- Friends in your guild and group: wave, visit, race, gifts, gift eggs, Net Haul and pairing; a leaderboard and murloc tooltips.
- Bond levels, secret food likes and dislikes, tricks, wishes, chatter with translations and a diary that writes itself.
- 16 hats, 16 furniture pieces, 19 homes (souvenirs from zones you visit, the inn and holidays) and 4 device skins.
- Daily gift and streak, three weekly quests, a weekly treasure hunt with picture clues, mailbox gifts, 27 achievements and a 66-entry collection book.
- Reacts to your game: real fish and food from your bags, level-ups, boss kills, other murlocs, holidays, night and zone weather.
- Plays fair: paused in dungeons, raids, battlegrounds and arenas, no care mistakes in combat or while AFK, slower while logged out, and never dies while you're away.
- /murloc to open (also /pocketmurloc and /tama), a minimap button, a mini pet bubble, and a home button on every screen.
- An icon in the addon list.

Coming from a TamaWOW test build: with the game closed, rename WTF\Account\<account>\SavedVariables\TamaWOW.lua to PocketMurloc.lua (and the same in a character's folder if you used a per-character murloc).

## 1.0.0-dev12 (2026-12-22): new name, Pocket Murloc
- The addon is now called Pocket Murloc, with Codex's new logo bent onto the device's gold plate (all four device skins).
- The addon folder is now PocketMurloc. Delete the old TamaWOW folder when you install this one.
- The command is now /murloc (or /pocketmurloc). /tama still works.
- Keeping your murloc from a TamaWOW build: with the game closed, go to WTF\Account\<account>\SavedVariables and rename TamaWOW.lua to PocketMurloc.lua. For a per-character murloc do the same in WTF\Account\<account>\<realm>\<character>\SavedVariables. Pocket Murloc picks the old data up by itself on the next login.
- Friends need this version too: murlocs only see friends on the same version, because the addon talks on a new channel name.

(Older entries below are from when it was called TamaWOW.)

## 1.0.0-dev11 (2026-12-22): the rest of the Codex art
- 16 painted furniture pieces for decorating your home: kelp rug, campfire, treasure chest, driftwood lantern, shell lamp, potted kelp, coral throne, fishbowl, sandcastle, barrel, murloc totem, coral sculpture, fish banner, driftwood bench, starfish chime and a hammock. The dev7 stand-ins stay for murlocs that already own them but are no longer sold.
- Treasure hunt: four painted clue cards (palm tree, shipwreck, sea cave, X on the beach) and a new chest that opens full of pearls and coins.
- Mailbox gifts are new (pink pearl, starfish, message in a bottle, gold coin, sea glass, crab shell, kelp bracelet, gold ring), and the gift pops up over your murloc's head.
- New menu icons for weekly quests, help, device skins, chatter, bigger text and the per-character murloc.
- Special colours wear Codex's painted markings: stars and stripes (Sunset, Seafoam, Orchid, Midnight), pearly swirls and glowing veins (Pearl, Abyss).

## 1.0.0-dev10 (2026-12-22)
- Battlegrounds and arenas now pause hunger, happiness and mess too, like dungeons and raids.

## 1.0.0-dev9 (2026-12-22): quality pass
- New home button (a little shell hut) on the bottom-left corner of every menu, card and mini-game: one click closes everything and goes back to your murloc.
- The Escape key no longer risks swallowing movement keys: keys pass through again as soon as Escape is let go, and whenever combat starts.
- Murloc tooltips use the newer tooltip hook where the client has it, so they can't throw an error on newer clients.
- Starting a Net Haul from a friend's card no longer bounces you back into the Friends page over the game.
- Dying in a dungeon or raid no longer makes your murloc sad (it was the last thing still draining there).
- Murlocs from before dev7 get their secret food likes and dislikes, and a grown-up one counts in the Collection.
- Long messages wrap to two lines instead of running off the screen.
- No pop-ups on the egg picker any more (they wait until you've picked), and the status window says "Pick an egg to look after" there.
- Info page: generation moved next to the stage, so the last row no longer sits on the frame.
- No snow or rain under the sea in Coral Cove.
- Murloc chatter uses the painted speech bubble.
- The weekly bonus egg is always a special colour (the starter colours are free anyway).
- Tests: random play now plays mini-games too, and a 40-day run with real logouts raised four generations without a problem.

## 1.0.0-dev8 (2026-12-22)
- In a dungeon or raid your murloc no longer gets hungry or bored and makes no mess: its hearts stay where they were until you come out. The status window says "Waiting for you outside".

## 1.0.0-dev7 (2026-12-22)
- Special colours have markings: Sunset, Seafoam and Orchid get soft stripes and speckles, Midnight gets stars, Pearl a sheen, Abyssal a glow.
- Bond level (Shy, Friendly, Buddy, Best friend) grows with care: friends run over and wave when you open the device, buddies show off little tricks, best friends bring hearts.
- Every murloc secretly loves one food and hates another; feeding finds out (Info page).
- Murloc diary: a scrapbook page that writes itself (hatching, name, growing up, tricks, tastes, gifts, treasure...).
- Murloc chatter: speech bubbles in murloc with an optional translation, about hunger, the weather, the zone you just left, holidays and your bond.
- Mailbox gifts: a teen or adult sometimes finds a gift when you open a mailbox (once a day).
- Murloc tooltips: hovering a player with TamaWOW shows their murloc.
- Weekly quests: three goals every Monday, +15 shells each, and a spare egg for finishing all three.
- Weekly treasure hunt: four clue cards, then your murloc digs up a chest (a hat, shells and an Open Chest decoration).
- Egg basket: spare eggs from pairing and quests; pick one as your next egg or gift it to a friend.
- Collection book: every adult form in every colour (66), with shells for full rows and columns.
- Decorate your home: furniture for three spots, and three device skins (Coral Pink, Deep Blue, Royal Gold).
- Six more souvenir homes: Elwynn Forest, Duskwood, Ashenvale, Durotar, Un'Goro Crater and the Wetlands.
- Net Haul: a co-op game with a friend (catch 30 fish together in 30 seconds).
- Menus fade in; Help page; bigger text option; a character can have its own murloc (Settings, then /reload).
- The game's own murloc sound is used when the client has it, otherwise the synthesized mrgl.
- `/tama log stats` prints calls, care mistakes, sickness and games per hour played for balancing.
- Colour layers are stored at half size, so the extra art costs less download.

## 1.0.0-dev6 (2026-12-22)
- Murloc colours: a new game starts with a choice of five eggs (Reef, Coral, Deepsea, Sandy, Dusk), and the murloc hatches in that colour in every pose and form.
- Pairing two murlocs of different colours can lay a special egg: Sunset, Seafoam, Orchid, Midnight or Pearl. Any pairing of special colours can give the rare Abyssal, and every hatch has a 1 in 50 chance to be shiny (sparkles).
- New status book pages: Tree (the evolution path), Colours (every colour, with hints for the ones you haven't hatched) and Leaders (oldest murloc, race wins and forms raised among guild and group keepers).
- Feed it real fish and food from your bags: they appear in the Feed menu, or drop an item on the device. Exactly one item is eaten per feed; rare fish give +5 shells.
- It reacts to the world: a murloc target, rare loot, your death, nerves in Duskwood, shivers in snowy zones, rain in wet ones, and evening by your own clock.
- WoW holidays (Hallow's End, Winter Veil, Lunar Festival, Love is in the Air): festive particles, free holiday treats, and Winter Veil and Hallow's End homes as keepsakes. Resting at an inn unlocks a Cosy Inn home.
- Daily login gift (+5 shells and a candy) with a visit streak; every 7 days in a row gives a hat.
- It answers your emotes (/dance, /wave, /bow, /hug, /kiss, /cheer, /cry).
- Little murloc voice (synthesized "mrgl"s) when it's happy, scared or calling.
- Minimap button with a status tooltip (drag to move, `/tama minimap` to hide).
- Gentler reminders: all calls, only sick and hungry, or none; optional repeat every 5, 10 or 20 minutes while closed.
- `/tama log` playtest log (the last 1,500 events in SavedVariables) for balancing.

## 1.0.0-dev5 (2026-12-21)
- Hats are smaller and sit snugly on the head, with the same size in every pose (they used to change size between frames and looked too big when standing still).

## 1.0.0-dev4 (2026-12-21)
- The name now wraps around the header's arch (letters lean with the curve) instead of only sagging.
- Codex-painted status window in the shell (the scrollwork around it is back); the line under the hearts takes turns between the mood and age, weight and discipline.

## 1.0.0-dev3 (2026-12-21)
- The TamaWOW name is painted onto the gold plate, bent to follow its arch and centred in it.
- The A/B/C buttons are gone; a status window in their place shows hunger and happy hearts, age, weight, discipline and what your murloc needs. Click it for the status book.
- Escape closes the open menu or quits the mini-game first, and only closes the device when nothing is open.

## 1.0.0-dev2 (2026-12-21)
- Smoother animation: new Codex walk, chew, wave, dance, bow and surprised frames for every stage and form.
- Tricks (Wave, Dance, Bow) taught from the Play menu; learned tricks are shown off on their own.
- Two new mini-games: Fish Catch and Mrgl Song.
- Wishes for teens and adults (a food or a game within 30 minutes; a wished meal is accepted even when full).
- Traits (8) and inheritance; pairing two adults with a friend mixes the next egg's traits.
- Secret sixth adult, Pearlfin.
- Hats: 16 in the wardrobe, worn in every pose (Santa in December, Pumpkin in October).
- Album with silhouettes and hints, 6 souvenir homes from Westfall, Stranglethorn, Darkshore, Tanaris, Dun Morogh and the Barrens, 20 achievements.
- Friends over guild/party/raid: wave visits, candy gifts, races, pairing.
- Adventure rewards for quests, bosses and new zones (40 shells a day), inn rest.
- Fair play: no care mistakes, sickness, deaths or alerts in combat, instances or AFK; one summary after.
- First-run tour; the status screens became a book with page arrows; Scold has its own murloc-hand icon.
- Life span 30-66 hours as an adult; age shown in murloc years.

## 1.0.0-dev1 (2026-12-21)
First build: egg and naming, hunger/happy hearts, meals and snacks with weight, poop and cleaning, sickness and medicine, naps and lights, discipline, attention calls and care mistakes, five adult forms, three mini-games, shells and shop, old age, memorial and generations, mini pet bubble, chat alerts, level-up and fishing bonuses. Codex art, synthesized sounds.
