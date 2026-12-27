"""WoWSims itself against the addon's Lua engine, per spell: for builds where the reference engine is
behind WoWSims. Usage (from the ForeverSim folder): cmpw.py <build> [fights]
WoWSims runs its own preset with the race the addon's standard character has (RACE=own keeps WoWSims')."""
import sys, os, json, copy, subprocess
os.environ.setdefault("ENGINE", os.path.expanduser("~/ref/mythicsim-forever-engine"))
os.environ.setdefault("WOWSIMS", os.path.expanduser("~/ref/wowsims-forever"))
os.environ.setdefault("WORK", "/tmp/fs-work")
os.environ.setdefault("DUMPS", os.path.join(os.path.dirname(os.path.abspath(__file__)), "dumps"))
sys.path.insert(0, 'tools')
import wowsims as w

b, n = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 400
ws = w.standard(b)
if os.environ.get("RACE") != "own":
    w.P(ws)["race"] = w.P(json.load(open('tools/requests/base/%s.json' % b)))["race"]
theirs = w.ws_run('cmpw_' + b, copy.deepcopy(ws), n)

def key(i):
    k = "s%d" % i["spellId"] if "spellId" in i else "i%d" % i["itemId"] if "itemId" in i else "o" + i.get("otherId", "?")
    return k + (":%d" % i["tag"] if i.get("tag") else "")

A = {}
for a in theirs.get("actions", []):
    e = A.setdefault(key(a["id"]), {})
    for t in a.get("targets", []):
        for f, v in t.items():
            if isinstance(v, (int, float)): e[f] = e.get(f, 0) + v / n
out = subprocess.run(["lua5.1", "tests/run.lua", b, str(n)], capture_output=True, text=True)
if out.returncode: sys.exit(out.stdout[-1500:] + out.stderr[-3000:])
B, auras, gains, dps = {}, {}, [], 0
for line in out.stdout.splitlines():
    p = line.split()
    if p[0] == "DPS": dps = float(p[1])
    elif p[0] == "SPELL": B[p[1]] = {p[i]: float(p[i + 1]) for i in range(2, len(p) - 2, 2)}
    elif p[0] == "AURA": auras[p[1]] = (float(p[3]), float(p[5]), " ".join(p[7:]))
    elif p[0] == "GAIN": gains.append((p[1], float(p[2])))
    elif p[0] in ("UNBOUND", "APLUNKNOWN"): print(line)
x = theirs["dps"]["avg"]
dur = 180.0
print("%s: WoWSims %.1f  addon engine %.1f  (%+.2f%%), %d fights" % (b, x, dps, (dps / x - 1) * 100, n))
print("%-14s %15s %15s %15s %15s %15s %17s %7s" % ("spell", "casts ws/lua", "hits", "crits", "misses", "ticks", "dps", "diff"))
g = lambda d, *f: sum(d.get(q, 0) for q in f)
rows = []
for k in set(A) | set(B):
    a, m = A.get(k, {}), B.get(k, {})
    if not (g(a, "casts", "damage") or m): continue
    rows.append((k, [(g(a, "casts"), g(m, "casts")), (g(a, "hits"), g(m, "hits")), (g(a, "crits"), g(m, "crits")),
                     (g(a, "misses"), g(m, "misses")), (g(a, "ticks", "critTicks"), g(m, "ticks")), (g(a, "damage") / dur, g(m, "dmg") / dur)]))
for k, r in sorted(rows, key=lambda r: -max(r[1][5])):
    print("%-14s " % k + " ".join("%7.2f/%7.2f" % c for c in r[:5]) + " %8.1f/%8.1f %+7.1f" % (r[5] + (r[5][1] - r[5][0],)))
if "-a" in sys.argv:
    for a in theirs.get("auras", []):
        k = key(a["id"]); m = auras.pop(k, (0, 0, ""))
        if a.get("procsAvg", 0) or m[0]:
            print("AURA %-14s procs %6.2f/%6.2f uptime %6.1f/%6.1f %s" % (k, a.get("procsAvg", 0), m[0], a.get("uptimeSecondsAvg", 0), m[1], m[2]))
    for k, m in auras.items(): print("AURA %-14s only here: procs %.2f uptime %.1f %s" % (k, *m))
    for r in theirs.get("resources", []): print("RES", key(r["id"]), r.get("type"), "%.1f" % (r.get("actualGain", 0) / n), "events %.2f" % (r.get("events", 0) / n))
    for q in gains: print("GAIN", *q)
