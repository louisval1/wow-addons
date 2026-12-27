#!/bin/sh
# Rebuild every generated table from a folder of standard requests.
#   tools/rebuild.sh <engine folder> <requests folder> <work folder> [build ...]
# With builds named, only their data, talent and gear files are made anew; the shared tables
# (Convert, Buffs, Extras, Consumables) always cover every request in the folder.
set -e
ENGINE=$1; REQ=$2; WORKDIR=$3; shift 3
HERE=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$WORKDIR/prep" "$WORKDIR/raw"
BUILDS="$@"
[ -n "$BUILDS" ] || BUILDS=$(ls "$REQ" | sed -n 's/\.json$//p')
cd "$HERE"
for b in $BUILDS; do
  (cd "$ENGINE" && target/release/forever-engine prepare --request "$REQ/$b.json" --outfile "$WORKDIR/prep/$b.json" > /dev/null)
  role=$(sed -n "s/.*id = \"$b\".*role = \"\([a-z]*\)\".*/\1/p" Builds.lua)
  case "$role" in
    tank) SPECSIM_THREAT=1 python3 tools/convert.py "$b" "$WORKDIR/prep/$b.json" "Data/$b.lua" ;;
    healer) SPECSIM_ROLE=healer python3 tools/convert.py "$b" "$WORKDIR/prep/$b.json" "Data/$b.lua" ;;
    *) python3 tools/convert.py "$b" "$WORKDIR/prep/$b.json" "Data/$b.lua" ;;
  esac
done
python3 tools/conversions.py "$ENGINE" "$REQ" > "$WORKDIR/Convert.lua" && cp "$WORKDIR/Convert.lua" Convert.lua
# the standard gear piece by piece and the character without gear, and the sets' plain stats:
# for a character built from what is worn (Stats.Built)
python3 tools/stdgear.py "$ENGINE" "$REQ" "$WORKDIR/naked" > "$WORKDIR/StdGear.lua" 2> "$WORKDIR/stdgear.log" && cp "$WORKDIR/StdGear.lua" StdGear.lua
python3 tools/itemdb.py "$ENGINE" Items > "$WORKDIR/itemdb.log" 2>&1
python3 tools/setstats.py "$ENGINE" "$REQ" "$WORKDIR/sets" > "$WORKDIR/SetStats.lua" 2> "$WORKDIR/setstats.log" && cp "$WORKDIR/SetStats.lua" SetStats.lua
python3 tools/buffs.py "$ENGINE" "$REQ" > "$WORKDIR/Buffs.lua" 2> "$WORKDIR/buffs.log" && cp "$WORKDIR/Buffs.lua" Buffs.lua
python3 tools/extras.py "$ENGINE" "$REQ" > "$WORKDIR/Extras.lua" 2> "$WORKDIR/extras.log" && cp "$WORKDIR/Extras.lua" Extras.lua
python3 tools/consumables.py "$ENGINE" "$REQ" > "$WORKDIR/Consumables.lua" 2> "$WORKDIR/consumables.log" && cp "$WORKDIR/Consumables.lua" Consumables.lua
python3 tools/talents.py "$ENGINE" "$REQ" Talents $BUILDS > "$WORKDIR/talents.log" 2>&1
for b in $BUILDS; do
  GEAR_RAW="$WORKDIR/raw" python3 tools/gear.py "$ENGINE" "$REQ" "$b" "Gear/$b.lua" > "$WORKDIR/gear-$b.log" 2>&1
done
echo "rebuilt: $BUILDS"
