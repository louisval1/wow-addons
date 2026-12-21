# Tidekin changelog

## 2.0.0-dev1 (rebuilt from scratch)

- New first launch: an egg that hatches after a wait (warm, sing or rock it to help), a hatching sequence (the egg rocks, shakes, the shell cap flies off) and a naming card.
- The beach scene is now a stage that clips everything inside it: the pet, props, the egg, speech bubbles and game cards can no longer cover the buttons or the name plaque. The pet stands on the message strip instead of behind it.
- Smooth animation: every pose change cross-fades, walking eases in and out with a step bob, and a squash-and-stretch spring handles breathing, hops and landings. Stat and XP bars glide instead of jumping. Tested at 60 fps: no jumps over 4 px per frame and no hard pose swaps.
- Navigation: no more paging through 23 pages with More and Back. Each tab shows its pages as chips at the bottom.
- Games: a game card on the stage shows the round (Echo symbols, lamps, the pearl pile, air and pearls, catches) while the pet steps aside to watch. Fishing gets faster with each catch. Pearl Race can now be lost even with perfect play; Deep Dive caves have eels. Energy is only checked when a round starts.
- Speech bubbles for the pet's own words (cuddles, wishes, level ups).
- Removed: the nursery, breeding and multiple pets (1.0.x saves keep the active pet).
- Code: ten small files sharing the addon namespace (Core, Pet, Anim, Games, World, Home, Hatch, Mini, UI, Main). Offline tests play every game loop through the real buttons, check the hatch flow, old-save migration, animation smoothness and a random-click fuzzer.

## 1.0.1-dev1

Review fixes on the Codex 1.0.0: fishing needle position, crash on older saves, energy lock in games, cuddle and egg-warm spam, cut-out plaque art, BLP textures.
