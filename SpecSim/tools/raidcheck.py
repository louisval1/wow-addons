#!/usr/bin/env python3
"""Check the raid buff, consumable and boss debuff choices against the reference engine.

Usage: raidcheck.py <engine dir> <requests dir> <work dir> <build> [fights]
"""
import copy, json, os, subprocess, sys

# what the build is measured by: METRIC=threat for tanks, METRIC=hps for healers
METRIC = __import__("os").environ.get("METRIC", "dps")

ENGINE, REQ, WORK, BUILD = sys.argv[1:5]
N = int(sys.argv[5]) if len(sys.argv) > 5 else 1000
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = os.path.join(ENGINE, "target/release/forever-engine")
request = json.load(open(os.path.join(REQ, BUILD + ".json")))
request["simOptions"]["iterations"] = max(N, 2000)


def without(groups):
    r = copy.deepcopy(request)
    raid = r["raid"]; party = raid["parties"][0]; player = party["players"][0]
    if "buffs" in groups:
        player["buffs"] = {}; raid["buffs"] = {}; party["buffs"] = {}
    if "consumables" in groups:
        player["consumables"] = {}
    if "debuffs" in groups:
        raid["debuffs"] = {}
    return r


def ref(tag, r):
    rq, out = os.path.join(WORK, "%s-%s.rq.json" % (BUILD, tag)), os.path.join(WORK, "%s-%s.out.json" % (BUILD, tag))
    json.dump(r, open(rq, "w"))
    p = subprocess.run([BIN, "sim", "--request", rq, "--outfile", out], capture_output=True, cwd=ENGINE)
    if p.returncode != 0:
        return None
    v = json.load(open(out))["result"]["raidMetrics"]["parties"][0]["players"][0][METRIC]["avg"]
    os.remove(rq); os.remove(out)
    return v


mine = {}
p = subprocess.run(["lua5.1", os.path.join(ROOT, "tests/raid.lua"), BUILD, str(N)], capture_output=True, text=True)
for line in p.stdout.splitlines():
    x = line.split()
    if x and x[0] == "RAID":
        mine[x[1]] = float(x[2])
if not mine:
    print(BUILD, "FAILED", (p.stderr or p.stdout)[-400:]); sys.exit(1)
for tag, groups in (("all", []), ("nobuffs", ["buffs"]), ("noconsumables", ["consumables"]), ("nodebuffs", ["debuffs"]),
                    ("none", ["buffs", "consumables", "debuffs"])):
    r = ref(tag, without(groups))
    m = mine.get(tag)
    if r is None or m is None:
        print("%-20s %-14s FAILED" % (BUILD, tag)); continue
    print("%-20s %-14s ref %8.1f  mine %8.1f  %+.2f%%" % (BUILD, tag, r, m, (m / r - 1) * 100))
