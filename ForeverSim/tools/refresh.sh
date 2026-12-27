#!/bin/sh
# The whole refresh, start to finish, with nobody at the keys:
#   fetch and build the engines, read WoWSims' current defaults, write the standard requests,
#   regenerate every table, check the addon's engine against the reference, and package.
# Usage: tools/refresh.sh [engines folder] [work folder]      about 90 minutes
# Exit code 0: everything within the limit and a zip written. Otherwise nothing is packaged.
set -e
REF=${1:-$HOME/ref}
WORKDIR=${2:-/tmp/foreversim-refresh}
HERE=$(cd "$(dirname "$0")/.." && pwd)
LIMIT=${LIMIT:-2.5}          # percent the addon's engine may differ from the reference on a build
# requests of builds that were removed since the last run must not be rebuilt
rm -rf "$WORKDIR/requests"
mkdir -p "$WORKDIR/requests" "$WORKDIR/dumps" "$WORKDIR/work"
export ENGINE="$REF/mythicsim-forever-engine" WOWSIMS="$REF/wowsims-forever" DUMPS="$WORKDIR/dumps" WORK="$WORKDIR/work"

"$HERE/tools/setup.sh" "$REF"
(cd "$WOWSIMS" && git log -1 --format='WoWSims at %h, %cd' --date=short) | tee "$WORKDIR/report.txt"

# the spec defaults WoWSims keeps in TypeScript
cp "$HERE/tools/wowsims_dump.js" "$REF/wsdump/dump.js"
for spec in mage/dps warrior/dps rogue/dps warlock/dps druid/feralcat; do
  tag=$(echo "$spec" | tr / _)
  for file in spec presets; do
    src="$WOWSIMS/ui/specs/$spec/$file.ts"
    [ -f "$src" ] || continue
    name=$([ "$file" = spec ] && echo "spec_$tag" || echo "$tag")
    (cd "$REF/wsdump" && node dump.js "$src" "$DUMPS/$name.json") > /dev/null 2>> "$WORKDIR/dump.log" || echo "dump failed: $spec/$file" | tee -a "$WORKDIR/report.txt"
  done
done

cd "$HERE"
python3 tools/standards.py "$WORKDIR/requests" | tee -a "$WORKDIR/report.txt"
tools/rebuild.sh "$ENGINE" "$WORKDIR/requests" "$WORKDIR/tables"

# the addon's own engine against the reference, build by build
bad=0
for req in "$WORKDIR"/requests/*.json; do
  b=$(basename "$req" .json)
  line=$(python3 tools/check.py "$ENGINE" "$req" "$b" 1500 2>&1 | tail -1)
  echo "$line" | tee -a "$WORKDIR/report.txt"
  off=$(echo "$line" | sed -n 's/.* \([-+0-9.]*\)%.*/\1/p' | tr -d '+-')
  [ -n "$off" ] && [ "$(echo "$off > $LIMIT" | bc)" = 1 ] && bad=$((bad + 1))
done
if [ "$bad" -gt 0 ]; then
  echo "$bad builds differ by more than $LIMIT%: not packaged" | tee -a "$WORKDIR/report.txt"
  exit 1
fi
# which versions of the two engines these tables come from (the scheduled check reads this)
{
  echo "wowsims $(cd "$WOWSIMS" && git rev-parse HEAD) $(cd "$WOWSIMS" && git log -1 --format=%cd --date=short)"
  echo "reference $(cd "$ENGINE" && git rev-parse HEAD) $(cd "$ENGINE" && git log -1 --format=%cd --date=short)"
} > "$HERE/SOURCES.txt"
bash tools/package.sh | tee -a "$WORKDIR/report.txt"
