#!/usr/bin/env python3
"""Write StdGear.lua: what each build's standard gear and its enchants give, and what every enchant gives.

Usage: stdgear.py <engine folder> <requests folder> <work folder> > StdGear.lua
(the mages need WOWSIMS and DUMPS set, as tools/convert.py does)

The addon builds a player's character from the gear they wear instead of from the character
sheet (which holds whatever buffs are on them): the standard character, less what its own gear
gives (this table), plus what the player's gear gives. Stats are in the same terms as the item
lists of tools/itemdb.py (crit and hit as percent, at the reference's rating rates).
`pieces` are the standard gear's items and enchants, one by one, and `ids` its items.
`naked` is the standard character's stats with nothing worn, from the reference itself: it
also drops what the standard gear gives beyond its plain stats (a set's +2% hit).
"""
import copy, json, os, subprocess, sys

ENGINE, REQUESTS, WORK = sys.argv[1], sys.argv[2], sys.argv[3]
HERE = os.path.dirname(os.path.abspath(__file__))
os.makedirs(WORK, exist_ok=True)
STATS = {0: ("Strength", 1), 1: ("Agility", 1), 3: ("Intellect", 1), 16: ("Spirit", 1), 4: ("HealingPower", 1),
         5: ("SpellDamage", 1), 12: ("SpellHitPercent", 10), 13: ("SpellCritPercent", 14), 17: ("AttackPower", 1),
         18: ("RangedAttackPower", 1), 20: ("PhysicalHitPercent", 10), 21: ("PhysicalCritPercent", 14),
         25: ("Defense", 1), 26: ("BlockPercent", 5), 27: ("BlockValue", 1), 28: ("DodgePercent", 12),
         29: ("ParryPercent", 15), 30: ("Armor", 1), 31: ("Armor", 1), 34: ("MP5", 1),
         6: ("ArcaneDamage", 1), 7: ("FireDamage", 1), 8: ("FrostDamage", 1), 9: ("HolyDamage", 1),
         10: ("NatureDamage", 1), 11: ("ShadowDamage", 1), 19: ("FeralAttackPower", 1)}


def naked(build, request):
    """The standard character's stats and mana with no gear on, as the addon's data has them."""
    q = copy.deepcopy(request)
    p = q["raid"]["parties"][0]["players"][0]
    p["equipment"] = {"items": [{} for _ in p["equipment"]["items"]]}
    if "itemSwap" in p:
        p["itemSwap"] = {"items": [{} for _ in p["itemSwap"].get("items", [])]}
    req, prep, out = (os.path.join(WORK, build + e) for e in (".naked.json", ".naked.prep", ".naked.lua"))
    json.dump(q, open(req, "w"))
    x = subprocess.run([os.path.join(ENGINE, "target/release/forever-engine"), "prepare", "--request", req, "--outfile", prep],
                       capture_output=True, text=True, cwd=ENGINE)
    if x.returncode != 0:
        sys.stderr.write("%s: no gear refused: %s\n" % (build, (x.stderr or x.stdout)[-200:].strip()))
        return None
    x = subprocess.run([sys.executable, os.path.join(HERE, "convert.py"), build, prep, out], capture_output=True, text=True)
    if x.returncode != 0:
        sys.stderr.write("%s: convert failed: %s\n" % (build, (x.stderr or x.stdout)[-200:].strip()))
        return None
    code = ('SpecSimNS={} loadfile(arg[1])("x",SpecSimNS) local d=SpecSimNS.Data[arg[2]]() local t={} '
            'for k,v in pairs(d.player.stats) do if type(v)=="number" then t[#t+1]=k.."="..string.format("%.4f",v) end end '
            'table.sort(t) io.write("{stats={",table.concat(t,","),"}") '
            'if d.player.mana and d.player.mana.max then io.write(",mana=",string.format("%.2f",d.player.mana.max),'
            '",spirit_regen=",string.format("%.4f",d.player.mana.spirit_regen_per_second or 0)) end io.write("}")')
    script = os.path.join(WORK, "dump.lua")
    open(script, "w").write(code)
    x = subprocess.run(["lua5.1", script, out, build], capture_output=True, text=True)
    return x.stdout if x.returncode == 0 and x.stdout else None


def rows_of(name):
    return [json.loads(line) for line in open(os.path.join(ENGINE, "data", name)) if line.strip()]


def named(stats):
    out = {}
    pairs = stats.items() if isinstance(stats, dict) else enumerate(stats or [])
    for index, value in pairs:
        if int(index) in STATS and value:
            name, per = STATS[int(index)]
            out[name] = out.get(name, 0) + value / per
    return out


def lua(d):
    if isinstance(d, list):
        return "{" + ",".join(lua(x) for x in d) + "}"
    if isinstance(d, dict):
        return "{" + ",".join("%s=%s" % (k, lua(v)) for k, v in sorted(d.items())) + "}"
    return ("%.4f" % d).rstrip("0").rstrip(".")


items = {}
for name in ("forever-client-items.jsonl", "items.jsonl", "forever-live-items.jsonl"):
    for item in rows_of(name):
        items[item["id"]] = item
# an enchant's hit and crit that count for one kind of attack only (the reference's pseudo stats)
PSEUDO = {12: "MeleeHitPercent", 13: "SpellHitPercent", 14: "MeleeCritPercent", 15: "SpellCritPercent",
          24: "RangedHitPercent", 25: "RangedCritPercent"}


def enchant_stats(e):
    out = named(e.get("stats"))
    for i, v in enumerate(e.get("pseudo_stats") or []):
        if v and i in PSEUDO:
            out[PSEUDO[i]] = out.get(PSEUDO[i], 0) + v
    return out


enchants = {e["effect_id"]: enchant_stats(e) for e in rows_of("enchants.jsonl")}

print("-- Generated by tools/stdgear.py from MythicSim Forever engine data (MIT). Do not edit.")
print("local NS = _G.SpecSimNS or select(2, ...)")
print("NS.Enchants = {")
for eid in sorted(enchants):
    if enchants[eid]:
        print("  [%d]=%s," % (eid, lua(enchants[eid])))
print("}")
print("NS.StdGear = {")
for f in sorted(os.listdir(REQUESTS)):
    if not f.endswith(".json"):
        continue
    player = json.load(open(os.path.join(REQUESTS, f)))["raid"]["parties"][0]["players"][0]
    pieces, worn, missing = [], [], []
    for it in player.get("equipment", {}).get("items", []):
        if not it or not it.get("id"):
            continue
        item = items.get(it["id"])
        if not item:
            missing.append(it["id"])
            continue
        option = (item.get("scaling_options") or {}).get("0") or {}
        pieces.append(named(option.get("stats") or {}))
        if enchants.get(it.get("enchant") or 0):
            pieces.append(enchants[it["enchant"]])
        worn.append(it["id"])
    if missing:
        sys.stderr.write("%s: no data for items %s\n" % (f[:-5], missing))
    bare = naked(f[:-5], json.load(open(os.path.join(REQUESTS, f))))
    print('  ["%s"]={pieces=%s,ids=%s%s},' % (f[:-5], lua([q for q in pieces if q]), lua(worn), bare and (",naked=" + bare) or ""))
print("}")
