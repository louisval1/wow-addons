# Art order: Maelis (woman), Dorrin, Fenna

Approved designs: `look-maelis-f1.png`, `look-dorrin.png`, `look-fenna.png` (branch codex/project-x-gear).
All sheets 1536x1024. Same finish, scale, facing and layout as the sheets of the present Maelis, which are the pattern
for every file below (`anim-maelis.png`, `atk-maelis.png`, `wpn-maelis-a/b.png`, `gear-maelis-*`). Feet on y 470 of each
384x512 cell, flat #FF00FF behind, nothing touching a cell border. Gear and weapon sheets must match the bare sheets pose
for pose, pixel for pixel outside the changed piece, because the game cuts the pieces out by comparing them.

## Per hero (id = maelis, dorrin, fenna); Maelis's files replace the old ones
- `anim-<id>.png`: 4x2 cells: idle 1, idle 2 (breathes), idle 3, hurt; guard, gather (casting, low), release (casting, high), cheer.
- `atk-<id>.png`: painted at about 0.8 of that size: crouch, wind up, wind up further, start of the blow; the blow, hit held, follow through, back to standing.
  Maelis draws and shoots as now. Dorrin swings the hammer overhead and down. Fenna leaps in and rakes with her free claw (see the correction below: the staff stays in the far hand, in front of her).
- `wpn-<id>-a.png`, `-b.png`: the same two sheets with the second weapon. Maelis: the dark owl-feather bow. Dorrin: a heavy miner's mattock, two-ended, in the hammer's place (shield stays). Fenna: a silver crescent moon sickle on a short wooden handle in the staff's place.
- `gear-<id>-<kind>-c-a/b.png` (chest piece) and `gear-<id>-<kind>-hb-a/b.png` (helm and boots), kind = fire (dragonscale, iron boots), frost (winter fur), nature (thorn and bark, snakeskin boots), shadow (dusk horns and spikes). Dorrin's beard stays outside every helm and chest piece. Fenna's ears and muzzle stay free; her boots are leg wraps that leave the claws bare.

## Card pictures: 3x2 panels a sheet, in this order, same frame as `cards-h1.png`; no letters or numbers in the pictures
Maelis: repaint `cards-h1` to `cards-h4` and panel 4 of `actions-2.png` with the new Maelis, same motifs.

Dorrin
- `cards-p1`: hammer blow at sunrise; shield raised, sparks on it; hammer lifted, a beam of sunlight strikes down; singing low with eyes closed, motes of light; glowing hands over a wound; ring of golden fire spreading over the ground
- `cards-p2`: shield slammed into a monster like a door; a hand on a rune stone, oath; hammer weighed on the palm over a kneeling foe; blinding noon glare; shield planted in a broken gateway; a small sun falling from the sky
- `cards-p3`: armor shining, a claw recoils; washing face and beard in clear water; an old dwarf's ghostly hand on Dorrin's shoulder; hammer flying through the air; sun breaking over a mountain ridge; hammer on an anvil, ringing sparks
- `cards-p4`: a miner's lamp in the dark; sheltering a child under the shield; polishing the shield until it glows; feet set firm against a storm; pillar of golden light on monsters; shield edge cracking an axe
Fenna
- `cards-d1`: claw marks slashing; bark growing over her arm; eyes going wild, mouth open; a seed glowing in the soil; breathing out, mist and calm; roots grabbing a monster's legs
- `cards-d2`: cold full moon over firs, her outline; burrs bursting outward; long leap over a ravine; bed of moss, sleeping; dark sap dripping from a cut branch; teeth and claws, close up
- `cards-d3`: flowers bursting open over poisoned monsters; thick fur, arrows stuck harmlessly; nose raised, a red scent trail; storm of dandelion seeds; huge old oak shielding her; licking her muzzle, a faint red trace
- `cards-d4`: half her face calm, half wild; vine strangling a stone statue; waiting low in tall grass, eyes only; claws tearing plate open; moon mirrored in black water; still forest well, drinking
Special moves: `actions-2.png` panel 5 Dorrin in a burst of full daylight, panel 6 Dorrin's hand closing a glowing wound;
new `actions-3.png` (3x2, the last four panels empty like the unused ones of actions-2): panel 1 Fenna hunting with ghostly green wolves, panel 2 Fenna in a silent green grove.
Icons: `gear-3.png` panels 5 to 8: Dorrin's sun hammer, the mattock, Fenna's living staff, the moon sickle; panels 1 to 4 unchanged.

## Correction, Fenna's attack: count her arms
The person saw it at once: in the attack sheet she seems to have two left arms, and in the wind up (frame 2) three hands
are really painted (staff hand behind her, claw at her chest, claw in front). The staff changed hands between the standing
pose and the attack. Repaint `atk-fenna.png`, then `wpn-fenna-b.png` and all eight `gear-fenna-<kind>-c-b.png` and
`gear-fenna-<kind>-hb-b.png` on the new poses (matching pixel for pixel, as above).
- She faces right as in `anim-fenna.png`. The staff (or sickle) stays in her LEFT hand, the far arm, which comes out from
  behind her chest on the right of the picture, exactly as in the standing pose. It never goes behind her back.
- Her RIGHT arm, the near one on the left of the picture, is the claw. It is the only other arm.
- 1 crouch: staff planted in front, claw low by her hip. 2 wind up: claw drawn back behind the shoulder, staff in front.
  3 further: claw high behind her head. 4 leap: staff out ahead in the left fist, claw high, starting down.
  5 blow: near arm rakes forward across her body, staff arm bent close beside it. 6 held, claw low in front.
  7 follow through, straightening. 8 standing as now.
- The staff may be tilted so that everything stays inside the cell. Ears, hair, tail, robe, size and foot line stay as they are.
Check every frame of every sheet: exactly two arms, two hands, two legs, one tail, and each arm starts at its own shoulder.
