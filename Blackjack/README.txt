Blackjack 1.0.0-dev1 for World of Warcraft: Forever
===================================================

Blackjack against the house, with friends in your party, raid or guild.
Chips are pretend. No gold is ever moved, tracked or owed.

Install
-------
Copy the Blackjack folder into
  World of Warcraft\_forever_\Interface\AddOns\
Everyone who wants to play needs it. If you install over an older copy,
delete the old folder first and restart the game (WoW only finds new files
at launch).

Play
----
1. One person types /blackjack (or /bj), fills in "Host a table" (starting
   chips, minimum and maximum bet, seats 1-6, turn timer, rebuys, house
   rules), picks Party / Raid or Guild, and clicks Open table. The host's
   addon is the dealer, and the host plays at the table too. You can play
   alone against the house until friends join.
2. Everyone else types /blackjack and clicks Join next to the host's table
   (click Refresh if it isn't listed yet). Guild members with the addon get
   a chat notice when a guild table opens.
3. Place your bet: the chip buttons add to the amount, then click Place
   bet (or Rebet for the same bet as last round). Once someone has bet, the
   others have 15 seconds; when everyone has bet the cards come out at
   once. Tick "Rebet automatically" to keep betting the same amount, or
   "Sit out" to skip rounds without leaving.
4. On your turn: Hit, Stand, Double (one more card, bet doubled), Split (a
   pair becomes two hands), or Surrender (give up half your bet, first two
   cards only, if the table allows it). If the turn timer runs out you
   stand. When the dealer shows an ace you are offered insurance first.
5. The dealer turns the hole card and draws, the bets are paid, and the
   next round's betting opens a few seconds later.
6. Out of chips? Click Rebuy between rounds (if the host allows rebuys).

House rules
-----------
6-deck shoe, shuffled every round. Blackjack pays 3 to 2. Dealer stands on
soft 17 (or hits it, if the host chose that). The dealer peeks for
blackjack under an ace or a ten. Double on any two cards, also after a
split. Split any two cards of the same value, up to 4 hands; split aces get
one card each, and 21 after a split is not a blackjack. Insurance pays 2
to 1. Late surrender if the host allows it.

Commands: /blackjack (or /bj) opens the window, /blackjack leave leaves your
table (or closes it if you're the host), /blackjack find looks for tables,
/blackjack table changes the table style for everyone at the table,
/blackjack sound turns sounds on or off, /blackjack scale 0.9 resizes the
window (or drag the bottom-right corner), /blackjack minimap shows or hides
the minimap button, /blackjack notify turns the "table opened" notice on or
off, and /blackjack debug prints every addon message.

Guild tables: players don't need to be grouped. If a player goes offline
they leave the table (a bet already dealt is lost); if the host goes
offline the table closes.

The sealed shoe
---------------
When the bets are in, the host's addon locks in a secret and announces
only its SHA-256 fingerprint. Every player's addon then adds a random seed
of its own, and the order of the shoe is computed from the secret plus all
seeds. So the host can't stack the shoe, and nobody can predict it. After
the round the host reveals the secret and every addon rebuilds the shoe and
checks every card that was dealt, in order, plus the dealer's drawing and
every payout. The table shows "Shoe verified" (or a warning if anything
didn't match). One trade-off: the host's own addon knows the shoe order
once the seeds arrive, the same as the host knowing the deck in Hold'em.
The addon never shows it, but a host who changed the addon could peek.

Art, card faces, chips and sounds come from the Hold'em addon.
