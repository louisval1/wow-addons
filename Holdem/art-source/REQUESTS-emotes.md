# Art for Hold'em emotes (1.6.9-dev6)

The person asked for "better emotes and emote action". The eight gold emoji faces in emotes.png are being replaced by a bigger, richer set, and players can now throw things at each other across the table. Codex image generation only, no code-drawn art. Same painted fantasy-tavern style as the cards, chips and achievement badges: warm light, gold trim, thick readable shapes, a dark outline so they read on any felt colour.

## emotes2.png

2048x1024, transparent, 8 columns x 4 rows of 256 px cells. Each picture centred in its cell, inside x/y 16-240, nothing touching the cell edge. Must read clearly at 40 px and look good at 72 px. No text except where noted.

Rows 1 and 2, reactions (shown over a player's own seat). Expressive, characterful, a little funny. Cells left to right:

Row 1: 1 thumbs up (a plate gauntlet giving a thumbs up), 2 laughing (a round gold coin-face crying with laughter), 3 shocked (coin-face, jaw dropped, eyes wide), 4 crying (coin-face, streams of tears), 5 angry (red-hot coin-face, steam from the ears), 6 clapping (two gauntlets clapping, motion sparks), 7 heart (a glowing ruby heart with gold trim), 8 skull (a grinning skull with a candle on top).

Row 2: 9 thinking (coin-face, one eyebrow up, hand on chin), 10 sleeping (coin-face in a nightcap with "Zzz"), 11 sweating (nervous coin-face, big sweat drop, wobbly smile), 12 smug (coin-face with a monocle and a sly grin), 13 "GG" (a small crimson banner with gold letters GG), 14 nice hand (a fan of two playing cards with a gold sparkle and a tiny thumbs up), 15 bluff (a carnival half-mask with a wink behind it), 16 rich (coin-face with gold coins for eyes, tongue out).

Row 3, things thrown at another player, drawn in flight, each angled about 30 degrees as if flying to the right: 17 ripe tomato, 18 snowball with a few flakes, 19 red rose with stem, 20 foaming mug of ale, 21 fish (a silly surprised fish), 22 cream pie, 23 small sack of gold coins with a ribbon, 24 firework rocket with a lit fuse.

Row 4, what each looks like when it lands, same column as its row-3 item: 25 tomato splat (red splat with seeds, dripping), 26 snow burst (white puff with flakes), 27 burst of rose petals and small hearts, 28 two mugs clinking with a splash of foam, 29 the fish flopping with stars around it, 30 cream splat with a cherry, 31 burst of gold coins and sparkles, 32 colourful firework burst.

Rows 3 and 4 may fill more of the cell (x/y 8-248): the landing pictures are shown at about 90 px over a player's portrait.

Deliver to Holdem/art-source/emotes2.png on branch codex/holdem-art. I cut it into Media/panel/emotes2.blp with tools/panel.py.
