#!/usr/bin/env python3
"""Write Buffs.lua: what each raid buff, boss debuff and consumable of a build's standard character
adds, so the addon can leave a group out or add the ones the player does not have at the moment.

For every build the reference engine prepares the standard character once as it is and once
without each buff. The difference is that buff's share: stats, mana, changes on the target, and
the effects, spells and cooldowns that go with it. A short reference fight with and without it
tells which buff icons on the player belong to it.

Usage: tools/buffs.py <engine folder> <requests folder> > Buffs.lua
"""
import copy, json, os, re, subprocess, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import convert
import gear

ENGINE, REQUESTS = sys.argv[1], sys.argv[2]
gear.ENGINE = ENGINE
BIN = os.path.join(ENGINE, "target/release/forever-engine")
PAIRS = {"potId": ["potions"], "conjuredId": ["conjuredItems"]}
SKIP = {"potions", "conjuredItems"}
NAMES = {"potId": "Potion", "conjuredId": "Mana gem or rune", "flaskId": "Flask", "foodId": "Food",
         "alcoholId": "Alcohol", "battleElixirId": "Battle elixir", "guardianElixirId": "Guardian elixir",
         "defenseElixirId": "Defense elixir", "attackPowerBuffId": "Attack power buff (Juju or Firewater)",
         "strengthBuffId": "Strength buff (Juju or Elixir of Giants)", "agilityBuffId": "Agility elixir",
         "mhImbueId": "Main hand stone or oil", "ohImbueId": "Off hand stone or oil", "zanzaId": "Zanza potion",
         "schoolElixirId": "School power elixir", "spellPowerElixirId": "Spell power elixir",
         "miscConsumeId": "Other consumable", "shadowPowerBuffId": "Shadow power elixir",
         "firePowerBuffId": "Fire power elixir", "frostPowerBuffId": "Frost power elixir",
         "healthElixirId": "Health elixir", "manaRegenElixirId": "Mana regeneration elixir",
         "armorElixirId": "Armor elixir", "sapperExplosiveId": "Explosive", "fillerExplosiveId": "Explosive"}


def pretty(key):
    if key in NAMES:
        return NAMES[key]
    words = re.sub(r"([a-z])([A-Z])", r"\1 \2", key).split()
    small = {"Of", "The", "And"}
    return " ".join(w.lower() if w in small else w for w in (x[0].upper() + x[1:] for x in words))


def places(request):
    """(group, holder dict, key) for everything that can be taken off."""
    raid = request["raid"]
    party = raid["parties"][0]
    player = party["players"][0]
    out = []
    for group, holder in (("buffs", player.get("buffs")), ("buffs", raid.get("buffs")), ("buffs", party.get("buffs")),
                          ("debuffs", raid.get("debuffs")), ("consumables", player.get("consumables"))):
        for key in sorted(holder or {}):
            if key not in SKIP and holder[key] not in (None, False, 0, "", [], "TristateEffectMissing"):
                out.append((group, holder, key))
    return out


def aura_ids(request, tag):
    r = copy.deepcopy(request)
    r["simOptions"]["iterations"] = 3
    req, out = os.path.join(gear.work, tag + ".s.json"), os.path.join(gear.work, tag + ".o.json")
    json.dump(r, open(req, "w"))
    p = subprocess.run([BIN, "sim", "--request", req, "--outfile", out], capture_output=True, cwd=ENGINE)
    if p.returncode != 0:
        return set()
    player = json.load(open(out))["result"]["raidMetrics"]["parties"][0]["players"][0]
    return {a["id"]["spellId"] for a in player.get("auras", []) if a.get("id", {}).get("spellId")}


def numbers(x, path, out):
    if isinstance(x, dict):
        for k, v in x.items():
            numbers(v, path + [k], out)
    elif isinstance(x, (int, float)) and not isinstance(x, bool):
        out[".".join(path)] = x
    return out


def share(std, without):
    """What the standard character has over the one without the buff."""
    m = {}
    a, b = std["player"]["stats"], without["player"]["stats"]
    stats = {k: a[k] - b.get(k, 0) for k in a if isinstance(a[k], (int, float)) and abs(a[k] - b.get(k, 0)) > 1e-9}
    if stats:
        m["stats"] = stats
    a, b = std["player"].get("mana") or {}, without["player"].get("mana") or {}
    mana = {k: a[k] - b.get(k, 0) for k in ("max", "spirit_regen_per_second")
            if isinstance(a.get(k), (int, float)) and abs(a[k] - b.get(k, 0)) > 1e-9}
    if mana:
        m["mana"] = mana
    a = numbers(convert.conv({k: v for k, v in std["target"].items() if k != "auras"}), [], {})
    b = numbers(convert.conv({k: v for k, v in without["target"].items() if k != "auras"}), [], {})
    target = {k: a[k] - b.get(k, 0) for k in a if abs(a[k] - b.get(k, 0)) > 1e-9 and abs(a[k]) != float("inf")}
    if target:
        m["target"] = target
    strip = gear.strip_record(without, std)
    strip.pop("auras", None)
    # numbers inside effects both have (the armor a stack of Sunder leaves, a stat table)
    kept = [(i, e) for i, e in enumerate(std["effects"]) if (i + 1) not in set(strip.get("effects") or [])]
    if len(kept) == len(without["effects"]) and all(e["kind"] == w["kind"] for (_, e), w in zip(kept, without["effects"])):
        changes, sets = {}, {}
        kind_now = None

        def walk(p, q, path):
            if isinstance(p, dict) and isinstance(q, dict):
                for k in sorted(set(p) | set(q)):
                    walk(p.get(k), q.get(k), path + [k])
            elif isinstance(p, list) and isinstance(q, list) and len(p) == len(q):
                for n, (x, y) in enumerate(zip(p, q)):
                    walk(x, y, path + [n + 1])
            elif isinstance(p, (int, float)) and isinstance(q, (int, float)) and not isinstance(p, bool):
                if any(k in gear.INDEX_NAMES for k in path if isinstance(k, str)):
                    return  # a position in the spell list, not an amount
                d = p - q
                # a stat in a stat table moves with the stat itself, which the addon does on its own
                if "combos" in path and path[-1] in stats:
                    d -= stats[path[-1]]
                if "combos" in path and path[-1] == "SpiritManaRegenPerSecond":
                    d -= mana.get("spirit_regen_per_second", 0)
                if abs(d) > 1e-9 and abs(d) != float("inf") and abs(p) != float("inf") and abs(q) != float("inf"):
                    changes[".".join(str(k) for k in path)] = d
            elif isinstance(p, list) and isinstance(q, list):
                # a list that changes its length is taken whole (the armor per stack of the one debuff left)
                if not any(k in gear.INDEX_NAMES for k in path if isinstance(k, str)) and kind_now != "stat_auras":
                    sets[".".join(str(k) for k in path)] = q
            elif p != q and not str(path[-1]).endswith("_log") and all(x is None or isinstance(x, (bool, str)) for x in (p, q)):
                # a switch that turns with the buff (Sunder Armor is only blocked while the raid keeps its own up)
                sets[".".join(str(k) for k in path)] = False if q is None else q

        for (i, e), w in zip(kept, without["effects"]):
            kind_now = e["kind"]
            walk(convert.conv(e), convert.conv(w), [i + 1])
        if changes:
            m["effects"] = changes
        if sets:
            m["effect_sets"] = sets
    else:
        # an effect only the character without the buff has (the warrior's own Sunder Armor counts
        # once the raid's is gone); kept when it names no position in the spell list
        def sig(e):
            return json.dumps([e["kind"], e.get("category"), e.get("aura"), e.get("spell_id")])
        left = [sig(e) for _, e in kept]
        extra, sets = [], {}
        for w in without["effects"]:
            if sig(w) in left:
                left.remove(sig(w))
            elif not any(k in gear.INDEX_NAMES for k in numbers(w, [], {}) for k in k.split(".")):
                extra.append(convert.conv(w))
        for (i, e) in kept:
            w = next((w for w in without["effects"] if sig(w) == sig(e)), None)
            if w:
                for k in e:
                    if isinstance(e[k], bool) and isinstance(w.get(k), bool) and e[k] != w[k]:
                        sets["%d.%s" % (i + 1, k)] = w[k]
        if extra:
            m["effect_adds"] = extra
        if sets:
            m["effect_sets"] = sets
    have = {x["label"] for x in without["target"]["auras"]}
    gone = [x["label"] for x in std["target"]["auras"] if x["label"] not in have]
    if gone:
        m["target_auras"] = gone
    strip = {k: v for k, v in strip.items() if v}
    if strip:
        m["strip"] = strip
    return m


print("-- SpecSim: what each raid buff, boss debuff and consumable adds to a build's standard character.")
print("-- Generated by tools/buffs.py from the reference engine. Do not edit by hand.")
print("local _, NS = ...")
print("NS = NS or _G.SpecSimNS")
print("NS.Buffs = {}")
for name in sorted(os.listdir(REQUESTS)):
    if not name.endswith(".json"):
        continue
    build = name[:-5]
    request = json.load(open(os.path.join(REQUESTS, name)))
    std = gear.prepare(request, build + "-std")
    std_ids = aura_ids(request, build + "-std")
    members = []
    spots = places(request)
    for i, (group, holder, key) in enumerate(spots):
        r = copy.deepcopy(request)
        g2, h2, k2 = places(r)[i]
        del h2[k2]
        for other in PAIRS.get(key, []):
            h2.pop(other, None)
        without = gear.prepare(r, "%s-no-%s" % (build, key))
        if not without:
            sys.stderr.write("%s: cannot prepare without %s\n" % (build, key))
            continue
        whole = share(std, without)
        # one buff alone: only its stats, to add or take off by what the player has on
        m = {k: whole[k] for k in ("stats", "mana") if k in whole}
        # the rest of its share, for when this one alone is switched off
        off = {k: whole[k] for k in ("strip", "target", "target_auras", "effects", "effect_sets", "effect_adds")
               if k in whole}
        if off:
            m["off"] = off
        m["key"], m["group"], m["label"] = key, group, pretty(key)
        if group != "debuffs":
            ids = sorted(std_ids - aura_ids(r, "%s-no-%s" % (build, key)))
            if ids:
                m["ids"] = ids
        members.append(m)
    # a whole group off: taken as one step, because debuffs on armor do not simply add up
    groups = {}
    for group in ("buffs", "consumables", "debuffs"):
        r = copy.deepcopy(request)
        for g2, h2, k2 in places(r):
            if g2 == group:
                h2.pop(k2, None)
                for other in PAIRS.get(k2, []):
                    h2.pop(other, None)
        without = gear.prepare(r, "%s-no-%s" % (build, group))
        if without:
            groups[group] = share(std, without)
    members = {"members": members, "groups": groups}
    print("NS.Buffs[%s] = function() return %s end" % (json.dumps(build), gear.lua_table(members)))
    sys.stderr.write("%s %d members\n" % (build, len(members["members"])))
