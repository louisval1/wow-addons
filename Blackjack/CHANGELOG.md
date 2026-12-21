# Blackjack changelog

## Unreleased

## 1.0.0-dev4 (2026-12-21)

- The status line, bet limits and soft-17 rule moved off the felt, stacked to the left of the dealer, all on plaques of one width. "BLACKJACK PAYS 3 TO 2" is no longer covered.
- Title bar cleared: Deal now and Pause (host only) moved just above the console on the right. Only Table style, sound and Close stay at the top.
- Console tidied: chips sit below the gold trim and show their value (10, not +10; dark text on the white chip), and both rows line up. Place bet is the wide main button.
- Sit out and Rebet automatically sit on a dark plaque, so they read on any room.

## 1.0.0-dev3 (2026-12-21)

- Fixed the 3D dealer's head being cut off. The dealer is now framed head to feet in a tall frame that runs down behind the table, so the head, shoulders and chest show above the rail and the rest is hidden by the table.
- /blackjack dealer up, down, bigger, smaller, a size such as 1.2, and reset adjust the dealer, and the setting is saved. /blackjack dealer alone still turns the dealer on or off.
- The lone "Dealer" label no longer floats on the felt before the dealer has cards.

## 1.0.0-dev2 (2026-12-21)

The table redesign, with new Codex art.

- A real blackjack table: royal blue felt with a marble rail, "Blackjack pays 3 to 2" printed on it, and the house's chips sitting in the chip tray at the top. Payouts fly out of the tray and lost bets fly back into it. The same table is used with every table style.
- Players now sit around the outside of the table instead of on it, each with a compact name plate, and their cards and bets go on the felt in front of them.
- A 3D dealer stands behind the rail. Each table style has its own innkeeper (Booty Bay goblin, Stormwind, Orgrimmar, Darnassus, Ironforge, Revantusk troll). The dealer waves or talks when bets open and at the deal, and reacts to the result: cheers on a dealer blackjack, bows after busting, laughs when the house wins, applauds when the players win. /blackjack dealer turns it off, /blackjack dealer 0.5 zooms it.
- New console: icon buttons for Hit, Stand, Double, Split, Surrender, Insurance, Rebet and Clear, round chip buttons for betting, and the event log in the console's panel.
- The table window is 60 px taller to make room for the dealer (the lobby keeps its size).
- The phase line, the bet limits and the soft-17 rule sit on the left of the felt during betting; the shoe check takes their place once the cards are out.

## 1.0.0-dev1 (2026-12-21)

First build.

- Blackjack against the house for 1 to 6 players in a party, raid or guild. The host's addon is the dealer and the host plays too. Pretend chips only.
- Host settings: starting chips, minimum and maximum bet, seats, turn timer, rebuys per player, dealer hits or stands on soft 17, surrender on or off.
- Rules: 6-deck shoe shuffled every round, blackjack pays 3 to 2, dealer peeks under an ace or ten, double on any two cards and after a split, split up to 4 hands, split aces get one card, insurance, late surrender.
- Betting with chip buttons, Rebet, Take back, and a "Rebet automatically" box. Betting closes 15 seconds after the first bet, or as soon as everyone has bet. The host can deal early or pause.
- Sealed shoe: every card dealt, the dealer's draws and every payout are checked against the shuffle after each round.
- Animated deal, hole card reveal and dealer draws, chips paid from and taken by the house tray, result banner, per-hand totals, turn timer, round history panel.
- Reuses the Hold'em art: the six table styles (shared by everyone seated), Royal hall lobby, cards, chips, buttons, sounds, minimap button. Resizable window.
