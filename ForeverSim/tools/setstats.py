#!/usr/bin/env python3
"""What a set gives in plain stats beyond its pieces (a set's "+2% hit", "+40 attack power").

Usage: setstats.py <engine folder> <requests folder> <work folder> [class ...] > SetStats.lua

One build per class is measured with the reference: the stats with the first n pieces on, less
what each piece gives alone.  A main stat (Strength, Agility, Intellect, Spirit, Stamina) is
written as the points on the gear, so that the addon lets it turn into what it turns into on
the build at hand; every other stat as it ends up.  Bonuses that work through a buff or a proc
are not here: tools/gear.py has those.
"""
import json, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

ENGINE, REQUESTS, WORK = sys.argv[1], sys.argv[2], sys.argv[3]
ONLY = set(sys.argv[4:])
os.makedirs(WORK, exist_ok=True)
MAIN = ("Strength", "Agility", "Intellect", "Spirit", "Stamina")
KEEP = ("AttackPower", "RangedAttackPower", "FeralAttackPower", "PhysicalCritPercent", "PhysicalHitPercent",
        "SpellCritPercent", "SpellHitPercent", "SpellDamage", "HealingPower", "MP5", "ArcaneDamage",
        "FireDamage", "FrostDamage", "HolyDamage", "NatureDamage", "ShadowDamage", "ExpertisePercent",
        "MeleeHastePercent", "SpellHastePercent", "ArmorPenetration", "SpellPenetration", "RangedCritPercent",
        "RangedHitPercent")
WHOLE = {"AttackPower", "RangedAttackPower", "FeralAttackPower", "SpellDamage", "HealingPower", "MP5",
         "ArcaneDamage", "FireDamage", "FrostDamage", "HolyDamage", "NatureDamage", "ShadowDamage",
         "ArmorPenetration", "SpellPenetration"}

ITEMS = {}
for name in ("items.jsonl", "forever-client-items.jsonl", "forever-live-items.jsonl"):
    path = os.path.join(ENGINE, "data", name)
    if os.path.exists(path):
        for line in open(path):
            if line.strip():
                d = json.loads(line)
                if d["id"] in ITEMS:
                    ITEMS[d["id"]].update(d)
                else:
                    ITEMS[d["id"]] = d


def stats_with(request, ids, tag):
    q = json.loads(json.dumps(request))
    p = q["raid"]["parties"][0]["players"][0]
    p["equipment"] = {"items": [{"id": i} for i in ids]}
    p.pop("itemSwap", None)
    req, out = os.path.join(WORK, tag + ".req.json"), os.path.join(WORK, tag + ".json")
    json.dump(q, open(req, "w"))
    r = subprocess.run([os.path.join(ENGINE, "target/release/forever-engine"), "prepare", "--request", req,
                        "--outfile", out], capture_output=True, cwd=ENGINE)
    if r.returncode != 0:
        return None
    d = json.load(open(out))
    os.remove(req)
    os.remove(out)
    return (d.get("player") or d)["stats"]


def lua(v):
    if isinstance(v, dict):
        return "{" + ",".join(("[%d]=%s" % (k, lua(x))) if isinstance(k, int) else ("%s=%s" % (k, lua(x)))
                              for k, x in sorted(v.items(), key=lambda kv: str(kv[0]))) + "}"
    if isinstance(v, list):
        return "{" + ",".join(lua(x) for x in v) + "}"
    return ("%.2f" % v).rstrip("0").rstrip(".")


def one_set(job):
    cls, request, bare, rates, set_id, members = job
    pieces, seen = [], set()
    for item in sorted(members, key=lambda x: x["id"]):
        if item.get("type") not in seen:
            seen.add(item.get("type"))
            pieces.append(item["id"])
    tag = "%s-%d" % (cls, set_id)
    alone, total, record = {}, None, {}
    for n, item_id in enumerate(pieces, 1):
        one = stats_with(request, [item_id], tag + "-a%d" % n)
        if n == 1:
            total = one
        else:
            total = stats_with(request, pieces[:n], tag + "-n%d" % n)
        if not one or not total:
            break
        alone[item_id] = one
        if n < 2:
            continue
        extra = {}
        for k in MAIN + KEEP:
            v = total.get(k, 0) - bare.get(k, 0) - sum(alone[i].get(k, 0) - bare.get(k, 0) for i in pieces[:n])
            if abs(v) > 1e-6:
                extra[k] = v
        out = {}
        for k in MAIN:
            rate = (rates.get(k) or {}).get(k) or (rates.get("Strength") or {}).get("Strength") or 1.0
            points = round(extra.get(k, 0) / rate)
            if points >= 5:    # smaller ones are rounding
                out[k] = points
                for path, per in (rates.get(k) or {}).items():
                    if path in extra and path != k:
                        extra[path] -= per * points
        for k in KEEP:
            v = extra.get(k, 0)
            if k in WHOLE:
                v = round(v)
                if v >= 3:
                    out[k] = v
            elif v >= 0.3:
                out[k] = round(v * 2) / 2.0
        if out:
            record[n] = out
    if record:
        record["items"] = sorted(m["id"] for m in members)
    return set_id, record


def rates_of(build):
    code = ('SpecSimNS={} loadfile(arg[1])("x",SpecSimNS) local c=SpecSimNS.Convert[arg[2]] or {} local t={} '
            'for k,m in pairs(c) do for p,v in pairs(m) do t[#t+1]=k.." "..p.." "..v end end io.write(table.concat(t,"\\n"))')
    script = os.path.join(WORK, "rates.lua")
    open(script, "w").write(code)
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    x = subprocess.run(["lua5.1", script, os.path.join(here, "Convert.lua"), build], capture_output=True, text=True)
    out = {}
    for line in x.stdout.splitlines():
        k, p, v = line.split(" ")
        out.setdefault(k, {})[p] = float(v)
    return out


chosen = {}
for f in sorted(os.listdir(REQUESTS)):
    if f.endswith(".json"):
        r = json.load(open(os.path.join(REQUESTS, f)))
        cls = r["raid"]["parties"][0]["players"][0]["class"]
        chosen.setdefault(cls, (f[:-5], r))

print("-- Generated by tools/setstats.py from the reference engine's data (MIT, see LICENSE-THIRD-PARTY.txt).")
print("-- Per class and set: what n pieces give in plain stats beyond the pieces themselves.")
print("local _, NS = ...")
print("NS.SetStats = {")
for cls, (build, request) in sorted(chosen.items()):
    short = cls.replace("Class", "").upper()
    if ONLY and short not in ONLY:
        continue
    bare, rates = stats_with(request, [], short + "-bare"), rates_of(build)
    sets = {}
    for item in ITEMS.values():
        if item.get("set_id") and item.get("type") and (not item.get("class_allowlist") or cls in item["class_allowlist"]):
            sets.setdefault(item["set_id"], []).append(item)
    jobs = [(short, request, bare, rates, sid, members) for sid, members in sorted(sets.items()) if len(members) <= 12]
    with ThreadPoolExecutor(max_workers=int(os.environ.get("JOBS", "4"))) as pool:
        found = {sid: rec for sid, rec in pool.map(one_set, jobs) if rec}
    sys.stderr.write("%s (%s): %d sets, %d with plain stats\n" % (short, build, len(jobs), len(found)))
    print("  %s=%s," % (short, lua(found)))
print("}")
