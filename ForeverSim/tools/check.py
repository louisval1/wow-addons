#!/usr/bin/env python3
"""The addon's engine against the reference engine on one standard request (against WoWSims itself for
the builds in wowsims_own.OWN).

Usage: check.py <engine folder> <request.json> <build> [fights]
Prints one line: the build, both results and the difference in percent. Tank and healer builds
are measured by other numbers (tools/raidcheck.py with METRIC), so they are only named here.
"""
import json, os, re, subprocess, sys, tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wowsims_own

engine, request, build = sys.argv[1:4]
fights = int(sys.argv[4]) if len(sys.argv) > 4 else 1500
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if build.startswith(("prot-", "holy-", "resto-")) or build == "bear-druid":
    print("%-22s not a damage build: not checked here" % build)
    sys.exit(0)
r = json.load(open(request))
r.setdefault("simOptions", {})["iterations"] = fights
ref, name = None, "reference"
if build in wowsims_own.OWN:
    # the reference cannot run this build's rotation: WoWSims itself is the measure
    import wowsims as W
    ws = W.standard(build)
    W.P(ws)["race"] = W.P(r)["race"]
    got = W.ws_run("check_" + build, ws, fights)
    if not got:
        print("%-22s WoWSims refused its own preset" % build)
        sys.exit(1)
    ref, name = got["dps"]["avg"], "WoWSims"
else:
    with tempfile.TemporaryDirectory() as tmp:
        json.dump(r, open(tmp + "/in.json", "w"))
        q = subprocess.run([engine + "/target/release/forever-engine", "sim", "--request", tmp + "/in.json",
                            "--outfile", tmp + "/out.json"], capture_output=True, text=True, cwd=engine)
        if q.returncode != 0:
            print("%-22s the reference refused the request: %s" % (build, (q.stderr or q.stdout)[-200:].strip()))
            sys.exit(1)
        ref = json.load(open(tmp + "/out.json"))["result"]["raidMetrics"]["parties"][0]["players"][0]["dps"]["avg"]
out = subprocess.run(["lua5.1", os.path.join(root, "tests/run.lua"), build, str(fights)], capture_output=True, text=True)
m = re.search(r"^DPS ([0-9.]+)", out.stdout, re.M)
if not m:
    print("%-22s the addon's engine failed: %s" % (build, (out.stderr or out.stdout)[-200:].strip()))
    sys.exit(1)
mine = float(m.group(1))
print("%-22s %s %.1f  addon %.1f  %+.2f%%" % (build, name, ref, mine, (mine / ref - 1) * 100))
