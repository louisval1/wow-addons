#!/bin/sh
# Offline checks. Needs Lua 5.1 (Ubuntu: apt install lua5.1).
# Run from the Tidekin folder: sh tests/run.sh
set -e
for f in *.lua; do luac5.1 -p "$f"; done
for seed in 1 2 3 4 5 6 7 8; do lua5.1 tests/fuzz.lua 3000 $seed; done
lua5.1 tests/migrate.lua
lua5.1 tests/rules.lua
