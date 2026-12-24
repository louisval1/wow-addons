#!/bin/sh
# Offline checks. Needs Lua 5.1. Run from the ProjectX folder: sh tests/run.sh
set -e
for f in *.lua; do luac5.1 -p "$f"; done
lua5.1 tests/sim.lua 200 & a=$!
mkdir -p /tmp/px-shots; lua5.1 tests/shots.lua /tmp/px-shots & b=$!
wait $a; wait $b
for s in 1 2 3 4; do lua5.1 tests/fuzz.lua $s 3 & p="$p $!"; done
for x in $p; do wait $x; done
