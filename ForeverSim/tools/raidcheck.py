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
if os.environ.get("SECONDS"):   # a fight of another length
    request["encounter"]["duration"] = int(os.environ["SECONDS"])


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


PAIRS = {"potId": ["potions"], "conjuredId": ["conjuredItems"]}


def without_keys(keys):
    r = copy.deepcopy(request)
    raid = r["raid"]; party = raid["parties"][0]; player = party["players"][0]
    for holder in (player.get("buffs"), raid.get("buffs"), party.get("buffs"), raid.get("debuffs"), player.get("consumables")):
        for key in keys:
            if holder and key in holder:
                del holder[key]
                for other in PAIRS.get(key, []):
                    holder.pop(other, None)
    return r


mine = {}
env = dict(os.environ)
p = subprocess.run(["lua5.1", os.path.join(ROOT, "tests/raid.lua"), BUILD, str(N)], capture_output=True, text=True, env=env)
for line in p.stdout.splitlines():
    x = line.split()
    if x and x[0] == "RAID":
        mine[x[1]] = float(x[2])
if not mine:
    print(BUILD, "FAILED", (p.stderr or p.stdout)[-400:]); sys.exit(1)
if os.environ.get("CHOICES"):
    # another consumable of a kind in place of the standard one, against the reference
    names = {json.loads(l)["id"]: json.loads(l)["name"] for l in open(os.path.join(ENGINE, "data/consumables.jsonl")) if l.strip()}
    for tag in mine:
        _, key, cid = tag.split(":")
        r = without_keys([key])
        if int(cid):
            c = r["raid"]["parties"][0]["players"][0].setdefault("consumables", {})
            c[key] = int(cid)
            if key == "potId":
                c["potions"] = [int(cid)]
        v = ref("c", r)
        label = key + ": " + (names.get(int(cid), "none"))
        if v is None:
            print("%-20s %-52s FAILED" % (BUILD, label)); continue
        print("%-20s %-52s ref %8.1f  mine %8.1f  %+.2f%%" % (BUILD, label, v, mine[tag], (mine[tag] / v - 1) * 100))
    sys.exit(0)
if os.environ.get("EXTRAS"):
    # a buff or debuff outside the standard set switched on, against the reference
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from extralist import EXTRAS, put
    for tag in mine:
        key = tag.split(":", 1)[1]
        r = copy.deepcopy(request)
        for group, where, k, value, label in EXTRAS:
            if k == key or (key == "all" and ("extra:" + k) in mine):
                put(r, where, k, value)
        v = ref("x", r)
        if v is None:
            print("%-20s %-40s FAILED" % (BUILD, tag)); continue
        print("%-20s %-40s ref %8.1f  mine %8.1f  %+.2f%%" % (BUILD, tag, v, mine[tag], (mine[tag] / v - 1) * 100))
    sys.exit(0)
if os.environ.get("SINGLES"):
    # one buff, consumable or debuff left out at a time (and two pairs), against the reference
    for tag in mine:
        keys = tag.split(":", 1)[1].split("+")
        r = ref("s", without_keys(keys))
        if r is None:
            print("%-20s %-40s FAILED" % (BUILD, tag)); continue
        print("%-20s %-40s ref %8.1f  mine %8.1f  %+.2f%%" % (BUILD, tag, r, mine[tag], (mine[tag] / r - 1) * 100))
    sys.exit(0)
for tag, groups in (("all", []), ("nobuffs", ["buffs"]), ("noconsumables", ["consumables"]), ("nodebuffs", ["debuffs"]),
                    ("none", ["buffs", "consumables", "debuffs"])):
    r = ref(tag, without(groups))
    m = mine.get(tag)
    if r is None or m is None:
        print("%-20s %-14s FAILED" % (BUILD, tag)); continue
    print("%-20s %-14s ref %8.1f  mine %8.1f  %+.2f%%" % (BUILD, tag, r, m, (m / r - 1) * 100))
