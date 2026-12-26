#!/usr/bin/env python3
"""Print the reference engine's per-spell numbers for a build (per fight averages).
Usage: refshow.py <spec>"""
import json, os, sys
ref = json.load(open(os.path.expanduser("~/simwork/out/%s.json" % sys.argv[1])))["result"]
it = ref["iterationsDone"]
pl = ref["raidMetrics"]["parties"][0]["players"][0]
def key(i):
    if "spellId" in i: k = "s%d" % i["spellId"]
    elif "itemId" in i: k = "i%d" % i["itemId"]
    else: k = "o" + i.get("otherId", "?")
    if i.get("tag"): k += ":%d" % i["tag"]
    return k
def show(unit, pre=""):
    print(pre + "DPS %.1f" % unit["dps"]["avg"])
    for a in unit.get("actions", []):
        t = {}
        for x in a.get("targets", []):
            for f, v in x.items():
                if isinstance(v, (int, float)): t[f] = t.get(f, 0) + v
        if not any(t.values()): continue
        print("%-28s %s" % (pre + key(a["id"]), " ".join("%s=%.2f" % (f, v / it) for f, v in sorted(t.items()) if v and f not in ("threat", "castTimeMs"))))
    for r in unit.get("resources", []):
        if r.get("events"):
            print("  RES %-26s %s events=%.2f gain=%.1f actual=%.1f" % (pre + key(r["id"]), r.get("type", ""), r["events"] / it, r.get("gain", 0) / it, r.get("actualGain", 0) / it))
    for a in unit.get("auras", []):
        if a.get("procsAvg") or a.get("uptimeSecondsAvg"):
            print("  AURA %-26s procs=%.2f uptime=%.1f" % (pre + key(a["id"]), a.get("procsAvg", 0), a.get("uptimeSecondsAvg", 0)))
show(pl)
for pet in pl.get("pets", []):
    show(pet, "pet:")
