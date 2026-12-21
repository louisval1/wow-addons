# Tidekin 2.0.0-dev1

A tidepool companion for WoW Forever (interface 16001). Type /tide.

## Install

Extract the Tidekin folder into _forever_\Interface\AddOns, so the path is AddOns\Tidekin\Tidekin.toc. If an older Tidekin is installed, delete its folder first and restart the game. Progress is saved account-wide in TidekinDB, and companions from 1.0.x keep their name, stats and purchases.

## First launch

An egg washes up on the shore. It hatches by itself after three minutes. Warm it, sing to it or rock the nest to speed it up (once every few seconds). When it cracks open, give your hatchling a name.

## Playing

- Five tabs: Care, Play, Explore, Shop and Journal. The row of chips at the bottom opens any page of the tab directly. The mouse wheel also steps through them.
- Click your pet for a cuddle. Hover any button to see what it does and costs.
- Needs (food, joy, clean, energy) drop slowly, even while you are offline (up to 12 hours). Low food or clean slowly lowers health. Your pet never dies, and the Clinic heals.
- Play has five games: Fishing (press Catch! in the green zone three times; it gets faster), Echo Cove (remember the symbols), Pearl Race (land exactly on the target before the crab), Reef Lights (light all four lamps) and Deep Dive (gather 9 pearls before your air runs out; eels lurk in caves). During a round, a card on the beach shows the game while your pet watches.
- Explore: trips to the shore find treasures and ingredients. Voyages are daily bounties for WoW quests, travel and care. Festivals sell seasonal keepsakes for bounty tokens.
- Shop: coats, hats, habitat props and belts.
- Journal: the daily wish and gift, honors, a diary, party greetings (off by default; no pet data is sent) and settings (vacation, mini pet, still mode, portrait).

## Commands

/tide, /tide name Pebble, /tide reset, /tide settings, /tide mini, /tide photo, /tide help.

## For developers

sh tests/run.sh runs the offline tests (Lua 5.1). tests/wowmock.lua fakes the WoW API; tools/render.py draws screenshots from a layout dump (see tests/loops.lua and tests/hatch.lua with an output folder).
