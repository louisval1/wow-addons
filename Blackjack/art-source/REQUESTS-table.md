# Blackjack table and console concepts (Codex)

Tsuda wants the Blackjack addon to look like a real blackjack table, not the reused oval poker table, and wants a better action console. They will pick from mockups before anything is built, so this round is CONCEPTS ONLY. Everything goes in Blackjack/art-source/ of the wow-addons repo.

Look at these first:
- Blackjack/art-source/layout_reference.jpg: the current table screen (880 x 640 window). The dealer's cards are at the top centre, the shoe top right, the house chip tray top left, players sit in an arc along the bottom with their cards just above their portraits, and the console (log on the left, buttons on the right) runs along the bottom.
- Holdem/art-source/table_alliance.png, console_alliance.png, button_alliance.png: the "Royal human table" style Tsuda likes (white marble, polished gold, royal blue velvet). Match this quality and palette.

Use built-in image generation (painted high fantasy, rich detail, original work, no Blizzard logos). HARD RULES for all files:
- Table images: 2:1 aspect, at least 1774 x 887, PNG with a TRANSPARENT background around the table (the room art shows behind it).
- The only text allowed is the felt print described below. Check spelling.
- No cards, chips, people, hands, betting circles or UI on the table: the addon draws those. Keep the felt calm and fairly plain where cards go.

## 1. Three table concepts (Royal style)

A half-moon blackjack table seen from above at a slight angle: a straight edge along the TOP (the dealer's side, with a gold chip-rack rail or inlay along it, empty) and a wide curved edge along the BOTTOM where the players sit. The felt fills most of the image, wide enough for six players along the curve.

Felt print, in gold lettering following the curve, centred, roughly 35-45% down from the top:
"BLACKJACK PAYS 3 TO 2" and, smaller under it, "INSURANCE PAYS 2 TO 1".
Leave the felt plain in the top-centre (dealer cards), the top-left and top-right corners (chip tray, shoe) and in a band just inside the curved rail (player cards).

- bj_table_a.png: classic casino: royal-blue velvet felt, white marble and gold rail, gold print.
- bj_table_b.png: grand royal: deep crimson felt, gold rail with lion heads at the ends of the dealer edge, gold print.
- bj_table_c.png: Stormwind night: midnight-blue felt with a faint gold filigree border inside the rail, silver-and-gold rail, gold print.

## 2. Console concept (Royal style)

- bj_console.png: 2100 x 300, a bottom control bar in the same style as console_alliance.png. Left third: a dark recessed panel for the chat log. Right two thirds: a calm dark velvet area where buttons sit. No text, no buttons drawn in.
- bj_icons.png: 1024 x 512 sheet, a 4 x 2 grid of 256 x 256 icons on transparent background, gold and enamel style, readable small. In this order: 1 Hit (a card with a plus), 2 Stand (an open raised hand), 3 Double (two stacked chips with "x2"; this is the one allowed text), 4 Split (one card splitting into two), 5 Surrender (a small white flag), 6 Insurance (a gold shield), 7 Rebet (a circular arrow around a chip), 8 Clear (a chip with a cross).
- bj_chips.png: 1280 x 256 sheet, five 256 x 256 casino chips seen from straight above on transparent background, each with a plain round centre (the addon writes the amount there): white/blue, red, green, black/gold, purple/gold.

Check every file against the rules (transparent background on tables, no extra text, spelling, plain areas) and redo any that fail once. Commit them to a codex/blackjack-art branch, push it, and report the file names.
