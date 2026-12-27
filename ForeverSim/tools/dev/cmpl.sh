#!/bin/sh
# cmpl.sh <build> [fights]: the reference engine against the addon's own engine, per spell.
# Run from the ForeverSim folder. Reads tools/dev/req/<build>.json (or $REQ/<build>.json).
b=$1; n=${2:-400}
ENGINE=${ENGINE:-$HOME/ref/mythicsim-forever-engine}
REQ=${REQ:-$(pwd)/tools/dev/req}
mkdir -p "$HOME/simwork/out" /tmp/fs-work
python3 - "$b" "$n" "$REQ" <<'P'
import json,sys
b,n,req=sys.argv[1],int(sys.argv[2]),sys.argv[3]; r=json.load(open('%s/%s.json'%(req,b))); r.setdefault('simOptions',{})['iterations']=n
json.dump(r,open('/tmp/fs-work/_in_%s.json'%b,'w'))
P
(cd "$ENGINE" && target/release/forever-engine sim --request /tmp/fs-work/_in_$b.json --outfile "$HOME/simwork/out/$b.json" >/dev/null)
python3 tools/compare.py "$b" "$n"
