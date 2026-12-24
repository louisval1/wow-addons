#!/bin/sh
# Offline tests. Needs Lua 5.1 and LuaBitOp (Ubuntu: apt install lua5.1 lua-bitop).
# Run from the Holdem folder: sh tests/run.sh
set -e
lua5.1 tests/sha.lua
lua5.1 tests/sha_nobit.lua
lua5.1 tests/cards.lua
lua5.1 tests/engine.lua
lua5.1 tests/life.lua | tail -1
lua5.1 tests/features.lua | tail -1
lua5.1 tests/sim.lua 1 | head -1
lua5.1 tests/sim.lua 2 afk | head -1
lua5.1 tests/sim.lua 3 cheat | head -1
lua5.1 tests/sim.lua 4 guild | grep "hands:"
lua5.1 tests/anim_check.lua 3 | grep "ANIM CHECK OK"
GAME=omaha lua5.1 tests/anim_check.lua 3 | grep "ANIM CHECK OK"
lua5.1 tests/addon_load.lua > /tmp/holdem_load.txt && grep "ADDON LOAD TEST OK" /tmp/holdem_load.txt
