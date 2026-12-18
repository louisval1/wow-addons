# Lobby menu redesign: concept mockups (Codex)

Tsuda says the lobby menu (the screen you see before sitting at a table) looks
terrible. They want high-definition art, icons, and a better background, and
want to see a couple of examples first. These are concept mockups only; once
one is picked we cut it into textures.

Read the existing art first for style: art-source/table.png, room.png,
console_*.png, chip_*.png, back_*.png. Painted, rich, World of Warcraft-like
fantasy, original work (no Blizzard logos, no real WoW UI screenshots).

## What the lobby shows (every concept must have all of it)
Window, landscape, aspect 11:8 (the game window is 880x640).
- Title bar: "Hold'em" with a close X.
- Left panel "Host a table": 5 rows, each with an icon, a label and a number box:
  Starting chips 1000 (icon: chip stack), Small blind 10 (small coin),
  Big blind 20 (larger coin), Seats 6 (tavern chair), Turn timer 45 (hourglass).
  Then a big "Open table" button with an icon (crossed cards or a table).
- Right panel "Tables in your group" with a Refresh button (circular-arrow icon)
  and a list of 2 example tables, each row: host portrait circle, "Tsuda's table",
  "Blinds 10/20 · 3/6 seats" and a "Join" button.
- Footer note: "Everyone needs the Hold'em addon and must be in your party or raid.
  Chips are pretend: no gold ever changes hands."
- Text must be legible and spelled exactly as above.

## Concepts (one image each, PNG, highest resolution available)
1. lobby_a.png "Tavern noticeboard": the menu as a carved wooden board in a warm
   tavern; panels are pinned parchment sheets, wax-seal and brass details.
2. lobby_b.png "Royal card room": dark stone and polished gold filigree frame,
   deep green velvet panels, gem-studded buttons, soft candle glow.
3. lobby_c.png "Night elf moonwell": cool purple and teal, carved moonwood frame,
   silver leaf ornaments, glowing runes, starry background.

Deliver to Holdem/art-source/lobby_a.png, lobby_b.png, lobby_c.png on
branch codex/holdem-art. One `codex exec` per image, built-in image
generation, not code.
