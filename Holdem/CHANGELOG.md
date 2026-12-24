# Hold'em changelog

## Unreleased (dev builds since 1.6.10)

### 1.6.11-dev1 (from the three-way review)
- Fixed (new in 1.6.10): a player who did /reload in the middle of a hand, at a table where everyone had 1.6.10, came back without their cards, played the rest of the hand blind, and the hand was not counted in their record. The same could happen after a long host lag.
- Fixed: Fold, Call and Raise ignore clicks for half a second after they appear. The Check/Fold, Check and Call any buttons sit in the same place, so a click meant for "Call any" could land on Raise as your turn started.
- Fixed: after closing a table and opening another, a turn timer left over from the old table could fold a player early or skip a computer player's turn.
- Fixed: a leaderboard message with numbers that are not numbers could scramble the guild top 10.

## 1.6.10 (production, 2026-12-22)

**New**

- **"Are you sure?" on Leave and Close table.** The game asks first when you would lose something: a hand you are in, your seat in a running tournament, or a table you host for others. It tells you what happens to your chips and the table. `/holdem leave` still leaves at once.
- **A Hold'em page in the game's options**, under AddOns, with buttons for the window, the settings and your record.
- **A record per character.** Lifetime stats and achievements are now kept for each character instead of shared by the account. The record you had goes to the first character you log in with, so log in on your main first. The guild top 10 shows each character's own record.
- **The lobby lists every open table.** Use the mouse wheel or the "more" button under the list to move through them four at a time.

**Smoother play**

- **Full tables no longer fall behind.** The host used to resend the whole table after every action, which at five or six players was more than the game lets through. Updates are now short, about 31 messages a hand at six players instead of about 80. This applies once everyone at the table has 1.6.10; a table with anyone on an older version works as before.
- **No pop-up in combat.** On your turn during a fight you get a chat line and a sound, and the window opens when combat ends if it is still your turn.
- **Raise box in big blinds.** With "amounts in big blinds" on, the raise box shows and takes big blinds too (12.5 means 12.5 BB).

**Fixes**

- A table could stop dealing: if two or more seated players could not play (sitting out, or out of chips) and others then joined, sat back in or bought back in, no hand started until the host pressed Deal.
- Achievements popped up as soon as a hand was decided, before the cards were shown, which could give the winner away. They now wait for the cards.
- After leaving one table and joining another, the new table's first hand could show the winner early, the old winner panel could stay on screen, and a ticked Check/Fold could carry over.
- A tampered addon could send a raise that was not a number and ruin every stack at the table. Such a bet is refused.
- After a host hand-over had settled, another player's addon could still claim the table. A claim now only counts in the first minute after the old host went.
- Omaha tables turn away players whose Hold'em is older than 1.6.9, with a message to update. They would have seen only two of their four cards.
- At a table hosted on 1.6.8 or older, the new emotes and throws now say that they don't work there instead of doing nothing, and such a table closes when its host leaves, as it always did.
- Guild leaderboard answers are spread over a few seconds, so a large guild doesn't answer all at once.
- The README was out of date (Omaha, practice mode, host hand-over).

## 1.6.9 (production, 2026-12-21)

**New ways to play**

- **Omaha.** Pick "Omaha" in the new Game row when you host. Everyone gets four cards, a hand is exactly two of them plus three table cards, and betting is pot-limit (the biggest raise is the size of the pot). Tournaments, practice, the winner reveal, win chances and the sealed-deck check all work with four cards. The table title and the lobby list say when a table is Omaha.
- **Practice mode.** Pick "Practice" next to Party and Guild in the lobby and open the table: computer players fill the other seats. Nothing is sent to anyone and practice hands don't count towards your record.
- **The table outlives its host.** If the host leaves, or drops out without a word, the next player in seat order takes the table over and play carries on with everyone's chips, the blinds, the rebuy rules and the tournament clock as they were. A hand that was cut off is called off and its bets are handed back. The host's button now reads "Leave table" when others are seated. Players still on 1.6.8 or older see the table close instead, so ask your friends to update.

**At the table**

- **All-in hands are played face up.** When no more betting is possible, every hand still in is turned over at once, each seat shows its chance to win, and the table cards then come street by street with the chances updating. Other players' face-up cards are drawn larger so they can be read across the table.
- **Side pots are shown properly.** When a player is all-in for less, the table shows "Main pot" and "Side pot" amounts with a second chip pile. A main pot and a side pot that go to different players are named separately instead of being called a split pot.
- **New emotes.** Sixteen repainted, animated reactions instead of eight (new: cool, thinking, hurry up, bluff?, cheers, good game, lucky, on fire). They pop up on the felt beside your seat instead of covering your portrait and name, and each one moves: tears run, steam puffs, foam splashes, flames flicker.
- **Throw things at other players.** Pick a tomato, snowball, rose, mug of ale, fish, cream pie, sack of gold or firework from the emote picker and click a player, or click a player's portrait first. It spins across the table and hits their portrait with its own effect and sound, and the log says who threw what at whom. Computer players throw back.
- The emote picker is one row with an arrow for more pages, placed so it covers no seat. A new setting, "Show emotes and things thrown", turns them all off.

**Your record**

- **Player record** (trophy button, or `/holdem record`). Lifetime hands played and won, showdowns, biggest pot, best hand, tournaments and knock-outs, kept between sessions.
- **8 achievements** with painted badges, shown in the player record, with a pop-up when one unlocks.
- **Guild top 10** in the player record, ranked by tournaments won, hands won or biggest pot. Each player's addon shares its own record with the guild.
- **Optional chat highlights.** When you host, a royal flush, straight flush, four of a kind or a pot of 100 big blinds or more can be announced in guild or group chat. Off by default, in Settings. At most one line a minute.

**Comfort options**

- Four-colour deck (blue diamonds, green clubs), in Settings or with `/holdem deck`.
- Chip amounts can be shown in big blinds, in Settings or with `/holdem bb`.

**Fixes**

- When a hand was checked through very quickly, the third flop card could turn over after the turn and river. Table cards now always turn in order.
- The winner panel sits a little lower so it no longer covers the top seat's WINNER tag.

## 1.6.8 (production, 2026-12-21)

- The winner reveal at a showdown now shows all seven cards: the winner's two cards and the five table cards, with the five that make the hand lit and the other two dimmed.
- Nothing names the winner before the cards are shown. At a showdown every hand is turned over and left for a couple of seconds first; only then do the winner panel, the WINNER tag, the chips, the chat line, the hand history and the standings change. This matters most in all-in hands, where the result used to show while the table cards were still being dealt. Tournament knock-out lines wait the same way.
- When only one player is left, the game celebrates them with a champion panel and the table closes by itself 30 seconds later, with a countdown everyone sees. This happens at the end of a tournament, and in a cash game when one player has all the chips and nobody else has a rebuy left (never with unlimited rebuys). Leave and Close table still work during the countdown.
- Tournaments no longer start by themselves. The host presses Start once everyone has sat down, so nobody is locked out by the first deal. The blind clock begins with that first hand. Cash games still deal automatically as before.

## 1.6.7 (production, 2026-12-21)

- New: version check. When a player joins with a different version of the addon, the host and that player are both told who needs to update.
- New: a player who runs out of time two turns in a row is sat out automatically, so the table isn't held up every hand. They untick "Sit out next hand" to come back.
- New: the host can set the pause between hands with `/holdem pace fast`, `normal` or `slow` (4, 7 or 10 seconds after a fold, 9, 14 or 20 after a showdown).
- New "Top up" button: brings a short stack back to the starting amount. It uses one of your rebuys and only happens between hands; pressed during a hand it waits for the next deal.
- New "Invite" button for the host (also `/holdem invite`): posts a line in party, raid or guild chat saying the table is open.
- New bet slider: drag the ruby knob between the smallest raise and all-in (it snaps to whole small blinds), or roll the mouse wheel over it. The Min, 1/2, Pot and All-in buttons and the amount box still work and follow each other.
- New keyboard shortcuts on your turn: F folds, C checks or calls, R raises the amount shown. Off until you turn them on in Settings (or `/holdem keys`), and never active in combat.
- New Settings window (gear button, or `/holdem settings`): sound, minimap button, table-opened notice, keyboard shortcuts, window size, and the pause between hands for the host.
- New emotes: eight painted faces (thumbs up, laughing, shocked, crying, angry, clapping, heart, skull) that pop up over your seat for everyone at the table.
- New Standings page in the side panel: who is up and who is down against what they bought in for, hands won and biggest pot. The host can post the standings to chat.
- New painted art for the side panel, its pull-tab, the checkboxes and the slider.
- New tournament mode: pick 3, 5 or 10 minute levels when you open a table. Everyone starts with the same chips, the blinds go up on the clock, there are no rebuys or top-ups, nobody can join once the first hand is dealt, and players get a finishing place as they go out. The last player standing is announced as the winner. Sitting out doesn't spare you the blinds in a tournament: you are dealt in and folded.
- New show or muck: after a hand you can press "Show my cards" to turn your cards over for the table (for example after winning without a showdown). In Settings, "Muck my losing hands" keeps your cards face down when you are beaten at a showdown, unless you were the one who got called.
- New: the host's table survives a /reload. The table comes back with everyone's chips as they stood after the last finished hand; a hand cut off by the reload is called off and its bets returned.
- New Watch button in the lobby: watch a table without taking a seat (also when it is full or a tournament has started), and take a seat from there if one is free. Watchers never see hole cards.
- New "?" button (also `/holdem hands`): a hand rankings sheet with an example of each hand.
- Fixed: a big all-in that lost to a shorter stack was announced as a "Split pot", because the unmatched chips coming back counted as a win. Uncalled bets now simply go back.
- Fixed: when everyone folded to a bet, the amount "won" included the winner's own uncalled bet (for example 520 instead of the 50 in blinds).
- Fixed: a player leaving in the moment between the shuffle being sealed and the cards being dealt could break the hand or cause a false "Deck check FAILED". The hand is now called off and a fresh one starts.
- Safer sealed deck: the host no longer adds a random number of its own after seeing the other players' numbers, so even a modified host addon can't steer the shuffle.
- Rules: an all-in smaller than a full raise no longer lets players who already acted raise again. They can call or fold.

## 1.6.6 (production, 2026-12-21)

- Fixed: an auto action (such as Check / Fold) picked in one hand could act on the first decision of the next hand and fold you straight away. It now only ever applies to the hand you picked it in.
- New "Sit out next hand" checkbox: you keep your seat and chips but aren't dealt in (no cards, no blinds) until you untick it. The hand you're in plays on as normal. Your seat shows SITTING OUT to everyone, and if too few players are left in, dealing waits until someone comes back.

## 1.6.5 (production, 2026-12-20)

- The window can be resized: drag its bottom-right corner. It keeps its shape and remembers its size and position.
- New hand history panel: click the tab on the window's right edge to slide it out or back. Each hand shows the winner and the pot, and after a showdown the winning hand and the winner's two cards. Hands won because everyone folded never show cards.
- Slower winner reveal: after a showdown the next hand waits 14 seconds (plus a second for each board card still to be turned after an all-in), and the winning hand stays up in the middle until the next deal. A "Next hand in ..." countdown shows between hands. Hands won by folds still move on after 7 seconds.

## 1.6.4 (production, 2026-12-20)

- Rebuys only work between hands. While a hand is running, the button reads "Rebuy after this hand".
- New host setting "Rebuys per player" when opening a table: Unlimited, Off, 1, 2, 3 or 5. The button shows how many rebuys you have left, and the table list shows each table's rule.
- New auto actions you can pick before your turn: Check / Fold (checks when free, folds to a bet, for the whole hand), Check (once, cancelled if someone bets) and Call any (once).
- Each table style now has its own matching room around the table: orc war tent, royal marble hall, Moonglade grove, dwarven forge hall and jungle hut. The tavern keeps its room.
- The event log now fits inside the log panel on every table style, instead of spilling onto the frame art.
- "You have: ..." now grows to the left of your seat, so long hand names never cover your portrait.
- Portraits are slightly bigger so they fill the gold ring evenly.
- Much smaller download: all art now uses WoW's own compressed texture format (BLP).
- New lobby background: a royal hall of white marble and gold with deep blue velvet panels.

## 1.6.3 (production, 2026-12-20)

- Pause and Leave moved to the top right of the title bar, away from the betting buttons.
- The bet amount box and the Min, 1/2 Pot, Pot and All-in buttons now sit inside the console frame.
- Rebuy now appears in the middle of the control bar when you run out of chips.
- Button icons no longer overlap the buttons' ruby end caps.

## 1.6.2

- Fixed chips being thrown into the pot again and again after a hand ended with everyone folding.
- Fixed chip throws piling up and landing late when players acted quickly.
- Table text is readable on every table style (dark plaques, bigger outlined names, chips and tags).
- Darker action buttons on coloured tables; dark backing behind the event log.
- New showdown showcase: the winner's cards and winning hand appear big in the middle. Hidden when everyone else folded.

## 1.6.1

- Guild members can join a guild table without being in the host's party or raid.
- Joining gives up after 10 seconds if the host doesn't answer.
