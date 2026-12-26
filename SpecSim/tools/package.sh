#!/bin/bash
# Build the installable zip: only the files the .toc loads, plus the readme and licence.
# Usage: tools/package.sh [output directory]
set -e
cd "$(dirname "$0")/.."
version=$(grep '^## Version:' SpecSim.toc | sed 's/.*: *//' | tr -d '\r')
out=${1:-/mnt/project-files/addons/SpecSim/}
stage=$(mktemp -d)
mkdir -p "$stage/SpecSim"
cp SpecSim.toc README.txt LICENSE-THIRD-PARTY.txt "$stage/SpecSim/"
grep -E '\.lua[[:space:]]*$' SpecSim.toc | tr -d '\r' | while IFS= read -r line; do
  file=${line//\\//}
  mkdir -p "$stage/SpecSim/$(dirname "$file")"
  cp "$file" "$stage/SpecSim/$file"
done
mkdir -p "$out"
rm -f "$stage/SpecSim-$version.zip"
(cd "$stage" && zip -qr "SpecSim-$version.zip" SpecSim)
cp "$stage/SpecSim-$version.zip" "$out/SpecSim-$version.zip"
echo "$stage"
