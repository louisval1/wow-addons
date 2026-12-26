# Forever-Sim: the chosen window design (2026-12-26)

Picture: /mnt/project-files/addons/ForeverSim/mockups/grove-colours/1-moon-violet.jpg
(drawn at 2x). Exact layout: `a2-window` and `SETS["1-moon-violet"]` in
mockup-tools/build.py. The numbers in the picture are samples. The logo is chosen too, see below.

## Decided by Tsuda
Moonlit grove background, damage ring in the left panel, moon violet colours, the game's
own icons for spells and items (never painted ones), no lines behind the text, item
search kept. The lettering "Clean" was not objected to, but not confirmed either.

## Sizes, in window units
- Main window 808 x 632, corner radius 10. Left panel 290 wide, content 518 wide.
- Slide-out panel 438 x 608, from x 794 (14 under the main window), 12 below its top.
- If the window has to be smaller, scale the whole frame rather than squeezing it.

## Left panel (290 x 632), top to bottom
- art/grove.png fills it, with a dark veil on top: #221b42 at 90% at the top edge, 60% at
  28% of the height, none from 45 to 74%, 80% at the bottom edge.
- art/wordmark.png centred, about 207 wide, middle at y 73.
- Ring: a 274 square at x 8, y 150. A dark disc (#130f29, 88%) of radius 122, then the
  coloured arcs, radius 97 to 110, on a #130f29 track, then art/ring.png (241 square, same centre: x 145, y 287) over it. Gaps of
  about 3 degrees between arcs, starting at 12 o'clock, clockwise, largest first.
  In the client the arcs need a rotated half-circle texture or a swipe, for example
  Cooldown frames with a ring texture as swipe texture; check that they draw while static.
- In the ring, centred: DPS 67 px, "damage per second" 15 px accent, "give or take N"
  14 px soft text.
- "Your character" box: x 22, y 440, 246 wide, #130f29 at 90%, radius 8.
- Run: art/button.png, 193 x 50 visible, 18 above the bottom edge. While a run is going,
  the progress line can sit between the box and the button.

## Content (starts at x 318, 462 wide)
- Spec in the class colour, class in text colour, 25 px, y 20.
- Gear, History, Rank builds at y 64; the open one is filled with the accent. Fight length
  to their right.
- Raid buffs, Consumables, Boss debuffs: three 148 wide boxes at y 118.
- Damage by spell at y 200, rows of 32, icon 26, bar 14 high in the colour of its arc.
- What each stat is worth at y 434, rows of 24.

## Gear panel
17 slots of 31 on the left; on the right the slot name, the search box, 8 or more items of
33 with item level and gain, the count, "Item level up to", the result of the picks,
Simulate, Reset to worn, Try the 8 best. History and the Choose lists use the same panel.

## Colours
| Use | Colour |
| --- | --- |
| Panels, top to bottom | #2d2653 to #1f1a3d |
| Boxes, fields, bar tracks | #130f29 |
| Field border | #4a4080 |
| Accent: headings, ticks, links, open tab, chosen slot | #f2d27a |
| Text on the accent | #221b42 |
| Text | #efe6d2 |
| Soft text | #bdb6da |
| Gain / loss | #aad372 / #ef8b78 |
| Arcs and bars, by rank | class colour, #9583f5, #4fd6d0, #f2d27a, #e08be0, #f07f5a |

The first arc uses the class colour. Classes whose colour is close to another arc
(Warlock, Rogue, Druid, Paladin, Mage) need that arc swapped for one that stays apart.

## Fonts (OFL, licences beside them)
Fredoka SemiBold for headings, numbers in the ring and buttons; Hanken Grotesk for the
rest: 14 px, 12 to 12.5 px for small text.

## Logo and minimap button: "Forever branch"
Picture: /mnt/project-files/addons/ForeverSim/mockups/logo-options/2-forever-branch.jpg
- art/logo.png (512): the large logo, for the options page and anywhere it is 64 px or more.
- art/minimap.png (128, transparent): the sign for the minimap button, on a #221b42 disc in
  a #b08045 ring, or inside the game's own minimap button border.
- art/icon.png (128, square): for IconTexture in the .toc and the addon menu.
- Options page header: art/grove.png or art-source/bg/2.png dimmed with #2d2653, with
  art/wordmark.png on it.
