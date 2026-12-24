# Art for Hold'em 1.6.9

Made for the 1.6.9 features. All files are in this folder.

| File | Size | What it is |
|---|---|---|
| achievements.png | 2048x1024, 4x2 cells of 512 | Achievement badges, read left to right, top row first: 1 first tournament win (trophy), 2 royal flush, 3 four of a kind (four kings), 4 won with 7-2 (clover), 5 survived an all-in with less than 1 big blind (phoenix and one chip), 6 knocked out 3 players in one tournament (skulls), 7 100 hands played (chip tower and hourglass), 8 a pot over 10,000 (treasure chest). Transparent; each badge sits in x/y 24-488 of its cell. Readable at 48 px. |
| medals.png | 1536x512, 3 cells of 512 | Leaderboard medals: gold, silver, bronze, each on a crimson ribbon. Transparent; art in x 94-418, y 26-486 of each cell. Readable at 32 px. |
| cards_4color.png | 2048x1024, same layout as Media/cards.blp | Four-colour deck: diamonds blue, clubs green. Spades and hearts, the parchment, frames and face-card portraits are the same as cards.blp, pixel for pixel. Made by tools/fourcolor.py from Media/cards.blp. |

Portraits for practice-mode players: reuse the J, Q and K card art in this folder (J_h.png and the others), cropped to a circle around the face.

## Emotes (1.6.9-dev6)

| File | What it is |
|---|---|
| emotes2.png | 2048x1024, 8x4 cells of 256. Rows 1-2: reactions 1-16 (picture inside x/y 16-240). Row 3: throwables 17-24 in flight (inside 10-246). Row 4: their landings 25-32, same column (inside 8-248). Built by tools/emotes2.py from the three Codex sheets below. |
| emotes2_reactions.png, emotes2_throw_a.png, emotes2_throw_b.png | The Codex sources (4x4, 4x2 and 5x2 cells of 512). |

Reactions: 1 thumbs up, 2 laughing, 3 shocked, 4 crying, 5 angry, 6 clapping, 7 heart, 8 skull, 9 cool (sunglasses), 10 thinking, 11 sleepy (Zzz, hourglass: hurry up), 12 suspicious (side-eye: bluff?), 13 cheers (tankards), 14 GG (handshake), 15 lucky clover, 16 on fire.
Throwables: 17 tomato, 18 snowball, 19 rose, 20 mug of ale, 21 fish, 22 cream pie, 23 sack of gold, 24 firework rocket. Landings in the same order: splat, snow burst, petals and hearts, ale splash, dizzy fish, cream splat with cherry, coins and sparkles, firework burst. The in-flight art is upright: rotate or spin it in code.

## Animated reactions (emotes_anim.png)

1024x4096: row n is reaction n (same order as emotes2.png), 4 frames of 256 px left to right, made to loop at about 8 frames a second. Frame 1 of every row is pixel-identical to the still in emotes2.png. Codex edited only the moving part of each still, so the rest of the picture is identical in all 4 frames (no jitter). Art stays inside x/y 12-250 of each cell. Sources are in emotes_anim_src/, stacked by tools/emotes_anim.py.
