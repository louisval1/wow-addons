Hold'em 1.6.10-dev1 for World of Warcraft: Forever
============================================

No-Limit Texas Hold'em and pot-limit Omaha with friends in your party,
raid or guild, or against computer players for practice.
Chips are pretend. No gold is ever moved, tracked or owed.

Install
-------
Copy the Holdem folder into
  World of Warcraft\_forever_\Interface\AddOns\
Everyone who wants to play needs it.

Play
----
1. Get everyone into one party or raid, or just be in the same guild.
2. One person types /holdem, fills in "Host a table" (starting chips,
   blinds, seats 2-6, turn timer), picks Party / Raid or Guild, and clicks
   Open table. Guild members with the addon get a chat notice that a
   table opened.
3. Everyone else types /holdem and clicks Join next to the host's table
   (click Refresh if it isn't listed yet).
4. The first hand deals itself once a second player sits down. After that
   a new hand is dealt 7 seconds after a hand everyone folded, or about
   15 seconds after a showdown so everyone can see what won.
   The host can Pause, Resume, or Deal by hand.
5. When it's your turn the window pops up and plays a sound. Use Fold,
   Check/Call, or type an amount and press Raise to (Min, 1/2 pot, Pot and
   All-in fill the box for you). If the turn timer runs out you check if
   you can, otherwise you fold.
6. Out of chips? Click Rebuy between hands for a fresh stack (if the host allows rebuys).
   Short on chips? Top up brings you back to the starting amount for one rebuy.
   You can also drag the bet slider. Keyboard shortcuts (F fold, C check or
   call, R raise) can be turned on in Settings, the gear button at the top left.
   After a hand, Show my cards turns your cards over for the table if you want.
7. The "?" button at the top left shows which hand beats which. The host's
   Invite button tells your group or guild in chat that the table is open.

Tournament: set "Tournament" to 3, 5 or 10 minute levels before you open the
table, and press Start once everyone has joined. Blinds go up on the clock, there are no rebuys, and the last player
with chips wins. Watch (in the list of open tables) lets you follow a table
without a seat.

Commands: /holdem (or /poker) opens the window, /holdem leave leaves your
table (if you host it, the next player takes it over), /holdem find looks for tables,
/holdem table changes the table style, /holdem sound turns sounds on or off,
/holdem scale 0.9 resizes the window, /holdem minimap shows or hides the
minimap button, /holdem notify turns the "table opened" notice on or off, and
/holdem debug prints every addon message (handy if something doesn't connect).
The minimap button opens the window (left-click) or mutes it (right-click).

Guild tables: players don't need to be grouped. Portraits show the
character when they're in your group, otherwise their class crest. If a
player goes offline they leave the table; if the host goes offline the
next seated player takes the table over.

The sealed deck
---------------
Before each hand the host's addon locks in a secret and announces only
its SHA-256 fingerprint. Every player's addon then adds a random seed of
its own, and the deck order is computed from the secret plus all seeds.
So the host can't stack the deck, and nobody can predict it.
After the hand the host reveals the secret. Each addon rebuilds the deck
and checks its own cards, the board, and that the best shown hand was paid.
The table shows "Deck verified" in green, or a red warning if anything
doesn't match.

Limits worth knowing:
- The host's addon necessarily knows every card during the hand. Play
  with people you trust to host.
- After the reveal, every addon can work out all hands, including folded
  ones. The window only shows hands that reached showdown.
- If the host leaves or logs out, the next seated player becomes the host
  and the hand that was cut off is called off, bets returned. A host who
  reloads gets the table back. If a player reloads,
  they are dealt back into the current hand automatically.
- Play outside dungeons and raids: the game limits addon messages there.
- Trial accounts can't send addon messages, so they can't play.

Why chips only
--------------
Blizzard's EULA (section 1.C.iii) prohibits organizing or facilitating
wagering, and WoW Forever puts accounts with unusual gold movement on an
"economy hold". Keeping it to pretend chips avoids all of that.

Look
----
The lobby is a Codex-painted royal card room: green velvet panels in a
stone and gold frame, with icons for each setting and your friends'
character portraits next to their tables.

Table styles: click Table style (top left) or type /holdem table to cycle
Tavern, Orcish war table, Royal human table, Moonglade, Forge-hall and
Jungle voodoo. Each has its own table, control bar and buttons. At a table
the style is shared: whoever presses Change table changes it for everybody
seated. Away from a table it's your own setting, and a table you host opens
in your style.

A Codex-painted tavern table and room with each player's character portrait, colored action tags,
Codex-painted chips, and unhurried animations: the deck is riffled before
the deal, bets are wound up and tossed in with a chip clatter, checks knock
on the rail, folds are tossed to the muck, the flop is
slid out face down and turned one card at a time, and the pot is pushed to
the winner. The sound effects are original, made by tools/sounds.py.
Face cards show Night Elves (hearts), Dwarves (clubs), Orcs (spades) and
Trolls (diamonds); the card back shows your faction. The card art was made
with Codex; sources are in art-source/ and the build scripts in tools/
(run with ART_SRC=art-source). Neither folder is needed in game.

Tests (for developers)
----------------------
sh tests/run.sh  (needs Lua 5.1 and LuaBitOp). The tests folder isn't
needed in game and isn't in the zip.
