#!/usr/bin/env python3
"""Compare a SpecSim run with the reference engine's result for the same build.

Usage: compare.py <spec> [iterations]   (expects ~/simwork/out/<spec>.json from the reference)
"""
import json, os, subprocess, sys

spec = sys.argv[1]
n = sys.argv[2] if len(sys.argv) > 2 else "2000"
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ref = json.load(open(os.path.expanduser("~/simwork/out/%s.json" % spec)))["result"]
it = ref["iterationsDone"]
pl = ref["raidMetrics"]["parties"][0]["players"][0]


def key(i):
    if "spellId" in i: k = "s%d" % i["spellId"]
    elif "itemId" in i: k = "i%d" % i["itemId"]
    else: k = "o" + i.get("otherId", "?")
    if i.get("tag"): k += ":%d" % i["tag"]
    return k


refsp = {}
def acts(unit, pre=""):
    for a in unit.get("actions", []):
        t = {}
        for x in a.get("targets", []):
            for f, v in x.items():
                if isinstance(v, (int, float)): t[f] = t.get(f, 0) + v
        k = pre + key(a["id"])
        if k in refsp:
            for f, v in t.items(): refsp[k][f] = refsp[k].get(f, 0) + v
        else:
            refsp[k] = t
acts(pl)
for pet in pl.get("pets", []):
    acts(pet, "pet:")
out = subprocess.run(["lua5.1", os.path.join(root, "tests/run.lua"), spec, n], capture_output=True, text=True)
if out.returncode != 0:
    print(out.stdout[-2000:], out.stderr[-3000:]); sys.exit(1)
mine = {}
auras = {}
for line in out.stdout.splitlines():
    p = line.split()
    if p[0] == "DPS":
        dps = float(p[1]); print(line)
    elif p[0] == "SPELL":
        mine[p[1]] = {p[i]: p[i + 1] for i in range(2, len(p) - 1, 2)}
    elif p[0] == "AURA":
        auras[p[1]] = (float(p[3]), float(p[5]), " ".join(p[7:]))
    elif p[0] in ("UNBOUND", "APLUNKNOWN", "ITEMS"):
        print(line)
rd = pl["dps"]["avg"]
print("reference DPS %.1f   mine %.1f   diff %+.2f%%" % (rd, dps, (dps / rd - 1) * 100))
print("%-22s %8s %8s | %7s %7s | %7s %7s | %7s %7s | %9s %9s %7s" % ("spell", "casts", "ref", "hits", "ref", "crits", "ref", "ticks", "ref", "dmg", "ref", "diff"))
keys = sorted(set(mine) | set(k for k, v in refsp.items() if v.get("casts", 0) or v.get("damage", 0)))
for k in keys:
    m = mine.get(k, {})
    r = refsp.get(k, {})
    f = lambda x: float(m.get(x, 0))
    g = lambda x: r.get(x, 0) / it
    rdmg = g("damage"); mdmg = f("dmg")
    diff = (mdmg - rdmg) / (rd * ref["avgIterationDuration"]) * 100
    print("%-22s %8.2f %8.2f | %7.2f %7.2f | %7.2f %7.2f | %7.2f %7.2f | %9.0f %9.0f %+6.1f%% %s" % (
        k[:22], f("casts"), g("casts"), f("hits"), g("hits"), f("crits"), g("crits"), f("ticks"), g("ticks") + g("critTicks"),
        mdmg, rdmg, diff, m.get("class", "")))
if "-a" in sys.argv:
    ra = {key(a["id"]): a for a in pl.get("auras", [])}
    for k in sorted(set(auras) | set(ra)):
        a = auras.get(k, (0, 0, ""))
        r = ra.get(k, {})
        if a[0] or r.get("procsAvg", 0):
            print("AURA %-14s procs %7.2f ref %7.2f | uptime %7.2f ref %7.2f  %s" % (k, a[0], r.get("procsAvg", 0), a[1], r.get("uptimeSecondsAvg", 0), a[2]))
    for res in pl.get("resources", []):
        print("RES", key(res["id"]), res.get("type"), round(res.get("actualGain", 0) / it, 1), "events", round(res.get("events", 0) / it, 2))
    for line in out.stdout.splitlines():
        if line.startswith("GAIN"): print(line)
