#!/bin/sh
# Saves runs in older builds (commits given, or the last test builds) and goes on with them in this one.
# Run from the ProjectX folder: sh tests/upgrade.sh [COMMIT...]
here=$(pwd); tmp=$(mktemp -d)
[ $# -gt 0 ] || set -- $(git log --format='%h %s' | grep -E '0\.6\.0-dev[0-9]+: ' | cut -d' ' -f1 | sed -n '1,7p')
for c in "$@"; do
    mkdir -p "$tmp/$c/saves"
    git archive "$c" $(git ls-tree --name-only "$c" | grep -E '\.(lua|toc)$|^tests$') | tar -x -C "$tmp/$c"
    for s in 1 2; do (cd "$tmp/$c" && lua5.1 "$here/tests/upgrade.lua" save saves $s > /dev/null) & done; wait
done
find "$tmp" -path '*/saves/*' -name '*.lua' | sort | xargs -P4 -I{} sh -c 'lua5.1 tests/upgrade.lua load {} > {}.log 2>&1 || { echo "FAILED {}"; grep -m1 -v "^stack" {}.log; }'
echo "$(find "$tmp" -path '*/saves/*.lua' | wc -l) saves of $# builds tried"
