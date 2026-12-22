#!/bin/sh
# Offline checks. Needs Lua 5.1 (Ubuntu: apt install lua5.1).
# Run from the Pocket Murloc folder: sh tests/run.sh
set -e
for f in *.lua; do luac5.1 -p "$f"; done
lua5.1 tests/sim.lua
lua5.1 tests/loops.lua
lua5.1 tests/anim.lua
lua5.1 tests/login.lua
lua5.1 tests/world.lua
lua5.1 tests/life.lua
for seed in 1 2 3 4 5 6; do lua5.1 tests/fuzz.lua 3000 $seed; done
