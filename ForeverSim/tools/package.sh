#!/bin/bash
# Build the installable zip: only the files the .toc loads, plus the readme and licence.
# Usage: tools/package.sh [output directory]
set -e
cd "$(dirname "$0")/.."
version=$(grep '^## Version:' ForeverSim.toc | sed 's/.*: *//' | tr -d '\r')
out=${1:-/mnt/project-files/addons/ForeverSim/}
stage=$(mktemp -d)
mkdir -p "$stage/ForeverSim"
cp ForeverSim.toc README.txt LICENSE-THIRD-PARTY.txt "$stage/ForeverSim/"
# the look: fonts and shapes
cp -r Fonts Media "$stage/ForeverSim/"
grep -E '\.lua[[:space:]]*$' ForeverSim.toc | tr -d '\r' | while IFS= read -r line; do
  file=${line//\\//}
  mkdir -p "$stage/ForeverSim/$(dirname "$file")"
  cp "$file" "$stage/ForeverSim/$file"
done
# one small load-on-demand addon per class with its builds' gear tables
folders="ForeverSim"
for class in $(grep -o 'class = "[A-Z]*"' Builds.lua | sed 's/.*"\(.*\)"/\1/' | sort -u); do
  dir="$stage/ForeverSimGear_$class"
  files=""
  for id in $(grep "class = \"$class\"" Builds.lua | grep -o 'id = "[a-z-]*"' | sed 's/.*"\(.*\)"/\1/'); do
    if [ -f "Gear/$id.lua" ]; then
      mkdir -p "$dir"
      cp "Gear/$id.lua" "$dir/$id.lua"
      files="$files$id.lua\n"
    fi
    if [ -f "Talents/$id.lua" ]; then
      mkdir -p "$dir"
      cp "Talents/$id.lua" "$dir/talents-$id.lua"
      files="${files}talents-$id.lua\n"
    fi
  done
  # the item list of the class, for the gear window
  if [ -n "$files" ] && [ -f "Items/$class.lua" ]; then
    cp "Items/$class.lua" "$dir/items.lua"
    files="${files}items.lua\n"
  fi
  if [ -n "$files" ]; then
    printf '## Interface: %s\n## Title: Forever-Sim gear and talent tables (%s)\n## Notes: Item, enchant, set and talent effects for Forever-Sim. Loads by itself when needed.\n## Version: %s\n## Dependencies: ForeverSim\n## LoadOnDemand: 1\n\n%b' \
      "$(grep '^## Interface:' ForeverSim.toc | sed 's/.*: *//' | tr -d '\r')" "$class" "$version" "$files" > "$dir/ForeverSimGear_$class.toc"
    cp LICENSE-THIRD-PARTY.txt "$dir/"
    folders="$folders ForeverSimGear_$class"
  fi
done
mkdir -p "$out"
rm -f "$stage/ForeverSim-$version.zip"
(cd "$stage" && zip -qr "ForeverSim-$version.zip" $folders)
cp "$stage/ForeverSim-$version.zip" "$out/ForeverSim-$version.zip"
echo "$stage"
