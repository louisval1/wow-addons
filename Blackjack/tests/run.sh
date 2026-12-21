#!/bin/sh
# Offline tests. Needs Lua 5.1 and LuaBitOp (Ubuntu: apt install lua5.1 lua-bitop).
# Run from the Blackjack folder: sh tests/run.sh
set -e
lua5.1 tests/sha.lua
lua5.1 tests/engine.lua
lua5.1 tests/sim.lua 1 | grep "rounds:"
lua5.1 tests/sim.lua 2 afk | grep "rounds:"
lua5.1 tests/sim.lua 3 cheat | grep -q "verify fail" && echo "cheat detected ok"
lua5.1 tests/sim.lua 4 guild | grep "rounds:"
lua5.1 tests/addon_load.lua > /tmp/blackjack_load.txt && grep "ADDON LOAD TEST OK" /tmp/blackjack_load.txt
