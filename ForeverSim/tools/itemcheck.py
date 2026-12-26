#!/usr/bin/env python3
"""Check item effects against the reference engine: put an item on the standard character, let the
reference prepare and simulate it, then run the same prepared character through SpecSim's engine.

Usage: itemcheck.py <engine dir> <requests dir> <work dir> <build> <item id | e<enchant id>> ... [-n fights]
An item replaces the standard piece of its kind (the second trinket or ring, the main hand, ...).
"""
import copy, json, os, subprocess, sys

ENGINE, REQ, WORK, BUILD = sys.argv[1:5]
args = sys.argv[5:]
N = 2000
if "-n" in args:
    i = args.index("-n"); N = int(args[i + 1]); del args[i:i + 2]
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ITEMS = {}
for line in open(os.path.join(ENGINE, "data/items.jsonl")):
    d = json.loads(line); ITEMS[d["id"]] = d
BIN = os.path.join(ENGINE, "target/release/forever-engine")
request = json.load(open(os.path.join(REQ, BUILD + ".json")))
request["simOptions"]["iterations"] = N


def slot_kind(item):
    if item.get("type") == "ItemTypeWeapon":
        return "weapon"
    return item.get("type")


def put(req, arg):
    gear = req["raid"]["parties"][0]["players"][0]["equipment"]["items"]
    if arg.startswith("e"):
        # an enchant goes on the first weapon
        for g in gear:
            if slot_kind(ITEMS.get(g["id"], {})) == "weapon":
                g["enchant"] = int(arg[1:]); return True
        return False
    item = ITEMS[int(arg)]
    same = [i for i, g in enumerate(gear) if slot_kind(ITEMS.get(g["id"], {})) == slot_kind(item)]
    if not same:
        gear.append({"id": int(arg)})  # an empty slot on the standard character
        return True
    at = same[-1] if slot_kind(item) != "weapon" else same[0]
    if item.get("hand_type") == "HandTypeOffHand" and len(same) > 1:
        at = same[1]
    gear[at] = {"id": int(arg)}
    return True


def run(tag, req):
    rq, prep, out = (os.path.join(WORK, "%s-%s.%s.json" % (BUILD, tag, x)) for x in ("req", "prep", "out"))
    json.dump(req, open(rq, "w"))
    for cmd, dst in (("prepare", prep), ("sim", out)):
        r = subprocess.run([BIN, cmd, "--request", rq, "--outfile", dst], capture_output=True, cwd=ENGINE)
        if r.returncode != 0:
            return None, None, r.stderr.decode()[-300:]
    res = json.load(open(out))["result"]
    ref = res["raidMetrics"]["parties"][0]["players"][0]["dps"]["avg"]
    name = "check-%s-%s" % (BUILD, tag)
    lua = os.path.join(ROOT, "Data", name + ".lua")
    subprocess.run([sys.executable, os.path.join(ROOT, "tools/convert.py"), name, prep, lua], check=True)
    try:
        r = subprocess.run(["lua5.1", os.path.join(ROOT, "tests/run.lua"), name, str(N)], capture_output=True, text=True)
    finally:
        os.remove(lua)
    mine, note = None, ""
    for line in r.stdout.splitlines():
        if line.startswith("DPS "):
            mine = float(line.split()[1])
        elif line.startswith("UNBOUND"):
            note = line
    if mine is None:
        note = (r.stderr or r.stdout)[-300:]
    for f in (rq, prep, out):
        os.remove(f)
    return ref, mine, note


base_ref, base_mine, note = run("base", request)
print("%-14s %-34s ref %8.1f  mine %8.1f  %+.2f%%  %s" % (BUILD, "standard", base_ref, base_mine, (base_mine / base_ref - 1) * 100, note))
for arg in args:
    req = copy.deepcopy(request)
    name = arg if arg.startswith("e") else (ITEMS.get(int(arg), {}).get("name") or arg)
    if not put(req, arg):
        print("%-14s %-34s no slot" % (BUILD, name)); continue
    ref, mine, note = run(arg, req)
    if ref is None or mine is None:
        print("%-14s %-34s FAILED %s" % (BUILD, name[:34], note)); continue
    print("%-14s %-34s ref %8.1f (%+6.1f)  mine %8.1f (%+6.1f)  %+.2f%%  %s" % (
        BUILD, name[:34], ref, ref - base_ref, mine, mine - base_mine, (mine / ref - 1) * 100, note))
