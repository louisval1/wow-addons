# Lobby B "Royal card room": cut-out assets (Codex)

Tsuda picked concept B (art-source/lobby_b.png). Make the pieces so the addon
can rebuild it with live text. Match lobby_b.png's style exactly: dark stone
wall, gold filigree, ruby studs, candles, deep green velvet panels, crimson
gem-studded buttons. Original work, highest resolution available.

1. lobby_b_bg.png: the SAME composition as lobby_b.png, landscape 11:8, but
   EMPTY: keep the outer frame, candles, the title plaque with "Hold'em", the
   close-X corner box left empty (no X), the two velvet panels with their gold
   borders and the empty heading plaques, and the empty footer plaque.
   Remove ALL other text, icons, number boxes, buttons, portraits, rows and
   divider lines. Keep the panels in the same positions as lobby_b.png.
2. lobby_b_icons.png: transparent background, a 4 x 2 grid of separate
   icons, each centred in its own square cell with space between, same
   painted style as in lobby_b.png: (row 1) chip stack, small gold coin with
   spade, larger gold coin with spade, carved chair; (row 2) hourglass,
   two playing cards (ace of spades + ace of hearts), circular refresh
   arrows (gold), a gold X for a close button.
3. lobby_b_button.png: transparent background, ONE blank crimson
   gem-studded plaque button with gold rim and ruby ends, wide (about 4:1),
   no text, no icon.
4. lobby_b_input.png: transparent background, ONE blank number box: dark
   inset with thin gold border, about 2.4:1, no text.
5. lobby_b_ring.png: transparent background, ONE round gold portrait frame
   with a small ruby at top and bottom, empty transparent centre.
6. lobby_b_row.png: transparent background, ONE thin gold divider line with
   a small diamond in the middle, very wide (about 12:1).

Deliver to Holdem/art-source/ on branch codex/holdem-art. One `codex exec` per
image, built-in image generation, not code. Transparent means real alpha.
