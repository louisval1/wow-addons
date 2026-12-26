#!/usr/bin/env python3
"""Compare SpecSim's talent records with the reference engine.

Usage: talentcheck.py <engine folder> <request folder> <work folder> <build> [fights] [mode]
mode "each" (default): every talent on its own, at rank 0 and at its highest rank.
mode "mix": 12 random sets with six talents changed at once.
Prints one line per talent string: reference DPS, SpecSim DPS and the gap.
"""
import copy, json, os, random, re, subprocess, sys

# what the build is measured by: METRIC=threat for tanks, METRIC=hps for healers
METRIC = __import__("os").environ.get("METRIC", "dps")

engine, requests, work, build = sys.argv[1:5]
fights = int(sys.argv[5]) if len(sys.argv) > 5 else 500
mode = sys.argv[6] if len(sys.argv) > 6 else "each"
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
text = open(os.path.join(root, "Talents", build + ".lua")).read()
trees = []
for part in re.search(r"trees=\{(.*)\}\} end", text).group(1).split("},{{"):
    trees.append([(m.group(2), int(m.group(3)), int(m.group(1)))
                  for m in re.finditer(r'max=(\d+),name="([^"]+)",std=(\d+)', part)])


def string_of(changes):
    return "-".join("".join(str(changes.get((t, k), have)) for k, (_, have, _) in enumerate(tree))
                    for t, tree in enumerate(trees))


cases = []
if mode == "each":
    for t, tree in enumerate(trees):
        for k, (name, have, top) in enumerate(tree):
            for rank in sorted({0, top} - {have}):
                cases.append(("%s %d" % (name, rank), string_of({(t, k): rank})))
else:
    rng = random.Random(7)
    spots = [(t, k) for t, tree in enumerate(trees) for k in range(len(tree))]
    for n in range(12):
        ch = {}
        for t, k in rng.sample(spots, 6):
            name, have, top = trees[t][k]
            ch[(t, k)] = rng.choice([r for r in range(top + 1) if r != have])
        cases.append(("mix %d" % (n + 1), string_of(ch)))

request = json.load(open(os.path.join(requests, build + ".json")))
request["simOptions"]["iterations"] = fights
out = subprocess.run(["lua5.1", os.path.join(root, "tests/talents.lua"), build, str(fights)] + [s for _, s in cases],
                     capture_output=True, text=True)
mine = {}
for line in out.stdout.splitlines():
    p = line.split()
    if p and p[0] == "TALENTS":
        mine[p[1]] = p[2:]
if out.returncode != 0:
    print(build, "FAILED", out.stderr[-400:])
for label, s in cases:
    r = copy.deepcopy(request)
    r["raid"]["parties"][0]["players"][0]["talentsString"] = s
    req, res = os.path.join(work, "tc-%s.req.json" % build), os.path.join(work, "tc-%s.out.json" % build)
    json.dump(r, open(req, "w"))
    done = subprocess.run([os.path.join(engine, "target/release/forever-engine"), "sim", "--request", req, "--outfile", res],
                          capture_output=True, cwd=engine)
    if done.returncode != 0:
        print("%-20s %-34s reference refused" % (build, label))
        continue
    ref = json.load(open(res))["result"]["raidMetrics"]["parties"][0]["players"][0][METRIC]["avg"]
    m = mine.get(s)
    if not m or m[0] == "ERROR":
        print("%-20s %-34s ref %8.1f  mine ERROR %s" % (build, label, ref, " ".join(m or [])[:160]))
        continue
    d = float(m[0])
    print("%-20s %-34s ref %8.1f  mine %8.1f  %+6.2f%%  %s" % (build, label, ref, d, (d / ref - 1) * 100,
                                                             m[2] if len(m) > 2 else ""))
