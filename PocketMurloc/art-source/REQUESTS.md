# TamaWOW art (Codex)

Tsuda wants TamaWOW: a murloc-themed Tamagotchi addon for WoW: Forever (Classic). The addon window is a painted handheld "virtual pet" device with a screen; the pet lives on the screen. Claude writes all the Lua and cuts/packs the art; Codex paints the source art. Everything goes in TamaWOW/art-source/ of the wow-addons repo.

Use built-in image generation: painted high-fantasy WoW style (bright, chunky, readable, like Blizzard's cartoony murlocs but ORIGINAL characters), no Blizzard logos, no text unless stated. HARD RULES for every file:
- PNG. Sprites, icons, items and the device: TRANSPARENT background (true alpha). If transparency fails, use a flat pure magenta #FF00FF background instead, never a scene, never a shadow on the background.
- Nothing touches or crosses the cell edges of a sheet; leave at least 24 px clear on every side of each cell.
- Exact canvas sizes as given. Grids are filled left to right, top to bottom.

## The murloc family (character bible, keep it consistent across ALL pet sheets)
One species, one colour scheme for every stage: sea-green/teal skin with darker speckles on the back, a pale cream belly, a big orange-red fin crest on the head (small on babies, tall on adults), huge round glossy black eyes with a white shine, a wide toothy grin, webbed hands and feet. Cute first, a little goofy. Seen from the front, turned slightly (about 15 degrees) to the viewer's RIGHT. Feet on the same baseline in every cell: the soles sit 40 px above the bottom of the cell. Same size and same pose framing across the 8 cells of a sheet, so the addon can swap poses without the pet jumping.

## 1. Pet sheets: 1536 x 1024 each, 4 x 2 grid of 384 x 512 cells
Pose order in every sheet:
1 idle (standing, relaxed, smiling, eyes open)
2 blink: EXACTLY the idle pose with the eyes closed (the addon flicks between 1 and 2, so nothing else may change)
3 happy (jumping cheer, both arms up, mouth open laughing)
4 eat (mouth wide open, leaning forward a little, eyes closed with joy)
5 sad (slumped, teary eyes, frown)
6 sick (greenish pale tint, dizzy spiral eyes, a small ice pack or bandage)
7 sleep (sitting/curled up, eyes closed, peaceful; no "Z" letters, the addon draws those)
8 angry (arms crossed, pouting, puffed cheeks, turned away a bit; used when it refuses food or is scolded)

Files:
- pet_baby.png: "Mrrglet", a tiny round tadpole-murloc blob with stubby arms, a little tail and a tiny crest. Very chibi (head is most of the body). Fills about 55% of the cell height.
- pet_child.png: "Fryling", small chubby murloc kid, big head, short legs, small crest. About 70% of the cell height.
- pet_teen.png: "Finling", lanky teen murloc, longer limbs, crest growing in, a little scruffy. About 85% of the cell height.
- Adults (about 90% of the cell height), five different grown-up forms that all still match the bible:
  - pet_adult_oracle.png: "Tidecaller", wise and graceful, a pearl circlet and a little kelp shawl, tall elegant crest (best care).
  - pet_adult_warrior.png: "Mrgler", the classic proud murloc warrior with a small wooden spear and a shell belt (normal care).
  - pet_adult_chubby.png: "Gorgemaw", round and very chubby, food crumbs, a bib (overfed).
  - pet_adult_bog.png: "Bogfin", skinny swamp murloc, duller olive-green skin, droopy crest, mud splashes (poorly cared for).
  - pet_adult_rascal.png: "Grumblefin", a cheeky troublemaker with a chipped tooth, eye scar and a slingshot (spoiled, undisciplined).

## 2. Device: device.png, 1024 x 1536
The handheld pet device seen straight on, flat, no perspective: an egg-shaped shell (wider at the bottom, like a big egg) made of polished teal enamel and mother-of-pearl, with gold trim, small fin ornaments on both sides, a little gold loop with a rope on top. Transparent outside the egg.
Layout (keep these areas exactly; the addon draws into them):
- SCREEN: a recessed rounded-rectangle screen window from x 132 to 892 and y 430 to 1000 (760 x 570), filled flat dark navy #0B1A2A. Thin gold bezel around it, OUTSIDE that rectangle.
- TOP ICON BAND: a smooth plain pearl strip from x 152 to 872 and y 290 to 410 (icons are drawn here by the addon). Nothing painted in it.
- BOTTOM ICON BAND: a smooth plain pearl strip from x 152 to 872 and y 1020 to 1140. Nothing painted in it.
- Three round pearl buttons (A, B, C, no letters) in a gentle arc below, centred at about (362, 1260), (512, 1290), (662, 1260), about 110 px across.
- Above the top band, between y 120 and 270, a plain curved gold nameplate (empty, the addon writes "TamaWOW" there).
Also deliver device_button_pressed.png, 256 x 256: one of those pearl buttons pressed in (darker, sunk), transparent background.

## 3. Screen backgrounds: 1536 x 1152 each (4:3), full painted scene, NO transparency
The pet walks along the bottom 28% of the image, so keep that band a fairly flat, calm ground (sand, rock shelf) with no big props in it. Leave the top 15% calm too (status icons go there). Props only on the left and right edges.
- bg_shore.png: sunny murloc beach: sand, gentle waves, a little reed-and-driftwood murloc hut on the right, palm/kelp on the left, blue sky.
- bg_reef.png: shallow coral cove underwater, soft light rays, colourful coral at the sides, sandy floor.
- bg_lagoon.png: moonlit lagoon at night, glowing mushrooms and fireflies, calm water, rock shelf floor.
- bg_hut.png: inside a cosy murloc hut: woven reed walls, net and shells hanging, a little seaweed bed on the left, wooden floor.

## 4. Icons: icons.png, 1024 x 1024, 4 x 4 grid of 256 x 256, transparent
Chunky enamel-and-gold game icons, readable at 40 px, bold silhouette, no text:
1 Feed (a fish on a plate) 2 Play (a striped beach ball made of a shell) 3 Lights (a hanging lantern) 4 Medicine (a round potion bottle with a red cross)
5 Clean (a wooden bucket splashing water) 6 Status (a scroll with a heart) 7 Scold (a stern raised finger with a small "!" speech bubble, the "!" is allowed) 8 Attention (a glowing conch horn)
9 Shop (a little pouch spilling shells) 10 Memorial (a small gravestone with a fish) 11 Settings (a gold gear with a pearl) 12 Shell coin (a single pink cowrie shell)
13 Full heart (red, glossy) 14 Empty heart (dark outline only) 15 Poop (a cartoon swirl, cute, brownish-green, with tiny stink lines) 16 Sickness (a green skull bubble)

## 5. Items: items.png, 1024 x 1024, 4 x 4 grid of 256 x 256, transparent
1 Grilled fish on a stick 2 Clam chowder in a wooden bowl 3 Crawdad tail 4 Kelp wrap (green, healthy)
5 Sweet seaberry (a glossy blue berry) 6 Honey-glazed snail 7 Coral candy (pink rock candy) 8 Fizzy bubble drink in a shell cup
9 Murloc egg (teal with dark speckles, cream band, intact) 10 Same egg with a few cracks 11 Same egg badly cracked, a little light shining out 12 Two broken empty eggshell halves
13 Ghost murloc (pale translucent blue, with a halo and little wings, smiling) 14 Gravestone with a fish carving and a little flower 15 Medicine potion (same bottle as icon 4) 16 Rubber duck toy (yellow, with a tiny crest like a murloc)

## 6. Logo: logo.png, 1536 x 512, transparent
The word "TamaWOW" (exactly that spelling: capital T, lower case "ama", capital "WOW") in chunky golden fantasy letters with a teal outline, a small murloc head peeking over the "T". Check the spelling.

Check every file against the rules (sizes, transparency, cells not touching, consistent character, spelling) and redo any that fail once. Commit them to a codex/tamawow-art branch, push it, and report the file names.
