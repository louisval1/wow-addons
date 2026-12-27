#!/usr/bin/env python3
"""Write Talents/<build>.lua: what each talent rank changes on a build's standard character.

Usage: talents.py <engine folder> <request folder> <out folder> [build ...]

For every talent of the class, and every rank other than the one the standard build has, the
reference's `prepare` runs once with only that talent changed. The difference to the standard
character is stored: numbers as an amount to add (or a factor, for multipliers), other values as
they are, spells and effects that come or go by their place in the standard lists. In the game
SpecSim reads the player's talents and lays the records of every talent that differs over the
standard character (Talents.lua).
"""
import copy, json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import convert
import gear

REQUESTS, OUT = sys.argv[2], sys.argv[3]
LOCAL = gear.LOCAL
NIL = "@nil"
SKIP_KEYS = {"gain_log", "expire_log", "dismiss_log", "summon_log", "dismissed_log", "metrics_actions", "talents",
             "rotation", "prepull_actions", "reference", "request_sha256", "unrepresented", "sim", "contract",
             "scenario_id", "schema_version", "encounter"}
TIMER = re.compile(r"^timer-\d+$")


def trees_of(request, std_string):
    """Each tree as [(name, standard rank, highest rank)], found by asking the reference."""
    def prep(s):
        r = copy.deepcopy(request)
        gear.player_of(r)["talentsString"] = s
        return gear.prepare(r, "probe")

    std = (std_string.split("-") + ["", "", ""])[:3]
    trees = []
    for t in range(3):
        tree, k = [], 0
        while True:
            parts = ["", "", ""]
            parts[t] = "0" * k + "1"
            p = prep("-".join(parts))
            if p is None:
                break
            names = [n for n, v in p["player"]["talents"].items() if v]
            name = names[0] if names else None
            top = 1
            for r in range(2, 6):
                parts[t] = "0" * k + str(r)
                if prep("-".join(parts)) is None:
                    break
                top = r
            have = int(std[t][k]) if k < len(std[t]) else 0
            tree.append((name, have, top))
            k += 1
        trees.append(tree)
    # some classes read one long string on into the next tree: cut each tree where the next begins
    for t in (0, 1):
        nxt = [n for n, _, _ in trees[t + 1]]
        if nxt and len(trees[t]) > len(nxt) and [n for n, _, _ in trees[t][-len(nxt):]] == nxt:
            trees[t] = trees[t][:-len(nxt)]
    return [[(n or "talent_%d_%d" % (t + 1, i + 1), have, top) for i, (n, have, top) in enumerate(tree)]
            for t, tree in enumerate(trees)]


def string_of(trees, change=None):
    parts = []
    for t, tree in enumerate(trees):
        parts.append("".join(str(change[1] if change and change[0] == (t, k) else have)
                             for k, (_, have, _) in enumerate(tree)))
    return "-".join(parts)


def timers_in(x, out, path=()):
    if isinstance(x, dict):
        for k, v in x.items():
            timers_in(v, out, path + (k,))
    elif isinstance(x, list):
        for i, v in enumerate(x):
            timers_in(v, out, path + (i,))
    elif isinstance(x, str) and TIMER.match(x):
        out[path] = x
    return out


def rename_timers(x, names, tag):
    if isinstance(x, dict):
        return {k: rename_timers(v, names, tag) for k, v in x.items()}
    if isinstance(x, list):
        return [rename_timers(v, names, tag) for v in x]
    if isinstance(x, str) and TIMER.match(x):
        return names.get(x) or "talent-%s-%s" % (tag, x[6:])
    return x


class Changes:
    """Differences between two tables: add (amount), mul (factor), set (value)."""

    def __init__(self):
        self.add, self.mul, self.set = {}, {}, {}

    def put(self, kind, path, value):
        getattr(self, kind)[".".join(str(p) for p in path)] = value

    def walk(self, a, b, path):
        if a == b:
            return
        if isinstance(a, dict) and isinstance(b, dict):
            for k in sorted(set(a) | set(b)):
                if k in SKIP_KEYS:
                    continue
                x, y = a.get(k), b.get(k)
                if x == y:
                    continue
                if k in gear.INDEX_NAMES or "." in str(k):
                    if "." in str(k):
                        continue
                    self.put("set", path + [k], NIL if y is None else y)
                elif y is None:
                    self.put("set", path + [k], NIL)
                elif x is None:
                    self.put("set", path + [k], y)
                else:
                    self.walk(x, y, path + [k])
        elif isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
            for n, (x, y) in enumerate(zip(a, b)):
                self.walk(x, y, path + [n + 1])
        elif (isinstance(a, (int, float)) and isinstance(b, (int, float))
              and not isinstance(a, bool) and not isinstance(b, bool)):
            if abs(a) == float("inf") or abs(b) == float("inf"):
                self.put("set", path, b)
            elif "multiplier" in str(path[-1]) and a != 0 and b != 0:
                self.put("mul", path, b / a)
            elif abs(b - a) > 1e-12:
                self.put("add", path, b - a)
        elif isinstance(b, str) and isinstance(a, str) and TIMER.match(a) and (TIMER.match(b) or b.startswith("talent-")):
            return
        else:
            self.put("set", path, b)

    def out(self):
        return {k: v for k, v in (("add", self.add), ("mul", self.mul), ("set", self.set)) if v}


def changes(a, b):
    c = Changes()
    c.walk(a, b, [])
    return c.out()


def by_label(items):
    return {a["label"]: a for a in items}


def record(std, var, tag):
    """What `var` (one talent changed) differs in from `std`, written against std's lists."""
    rec = {}
    s_spells, v_spells = std["player"]["spells"], var["player"]["spells"]
    s_keys, v_keys = gear.akeys(s_spells), gear.akeys(v_spells)
    s_pos = {k: i for i, k in enumerate(s_keys)}
    v_have = set(v_keys)
    # where each of var's spells sits in std's list, or among the ones this record brings
    place, new = [], []
    for k, sp in zip(v_keys, v_spells):
        if k in s_pos:
            place.append(s_pos[k])
        else:
            place.append(LOCAL - len(new))
            new.append(sp)
    remap = lambda i: place[i]
    count = len(v_spells)
    # timers are numbered by position: those of shared spells keep std's names
    names = {}
    for k, sp in zip(v_keys, v_spells):
        if k in s_pos:
            a, b = timers_in(s_spells[s_pos[k]], {}), timers_in(sp, {})
            for path, name in b.items():
                if path in a:
                    names.setdefault(name, a[path])

    for unit in ("player", "target"):
        a_auras = by_label(std[unit]["auras"])
        for x in var[unit]["auras"]:
            if x["label"] in a_auras:
                a, b = timers_in(a_auras[x["label"]], {}), timers_in(x, {})
                for path, name in b.items():
                    if path in a:
                        names.setdefault(name, a[path])

    def shaped(x):
        return rename_timers(convert.conv(gear.walk_indices(x, remap, count)), names, tag)

    def shaped_spell(sp):
        return convert.slim_spell(shaped(sp))

    if new:
        rec["spells_add"] = [shaped_spell(sp) for sp in new]
    gone = [i for i, k in enumerate(s_keys) if k not in v_have]
    if gone:
        rec["spells_gone"] = gone
    spell_changes = {}
    for k, sp in zip(v_keys, v_spells):
        if k in s_pos:
            a = convert.slim_spell(convert.conv(s_spells[s_pos[k]]))
            c = changes(a, shaped_spell(sp))
            if c:
                spell_changes[s_pos[k] + 1] = c
    if spell_changes:
        rec["spell"] = spell_changes
    # effects: equal ones pair off first, then the ones of the same kind that only changed
    s_norm = gear.normal(std["effects"], s_spells)
    v_norm = gear.normal(var["effects"], v_spells)
    left = {}
    for i, n in enumerate(s_norm):
        left.setdefault(n, []).append(i)
    v_free = []
    for j, n in enumerate(v_norm):
        if left.get(n):
            left[n].pop(0)
        else:
            v_free.append(j)
    s_free = sorted(i for idx in left.values() for i in idx)

    def sig(e):
        return (e["kind"], e.get("aura"), e.get("spell_id"), e.get("category"), e.get("label"))

    effect_changes, added = {}, []
    for j in v_free:
        e = var["effects"][j]
        match = next((i for i in s_free if sig(std["effects"][i]) == sig(e)), None)
        if match is None:
            match = next((i for i in s_free if std["effects"][i]["kind"] == e["kind"]
                          and sum(1 for x in s_free if std["effects"][x]["kind"] == e["kind"]) == 1
                          and sum(1 for x in v_free if var["effects"][x]["kind"] == e["kind"]) == 1), None)
        if match is None:
            added.append(shaped(e))
        else:
            s_free.remove(match)
            c = changes(convert.conv(std["effects"][match]), shaped(e))
            if e["kind"] == "stat_auras" and c.get("add"):
                # a stat in the table of buff combinations moves with the stat itself (Stats.Shift)
                moved = changes(std["player"]["stats"], var["player"]["stats"]).get("add", {})
                c["add"] = {k: v for k, v in c["add"].items()
                            if not (k.startswith("combos.") and abs(moved.get(k.split(".")[-1], 0) - v) < 1e-6)}
                c = {k: v for k, v in c.items() if v}
            if c:
                effect_changes[match + 1] = c
    if s_free:
        rec["effects_gone"] = [i + 1 for i in s_free]
    if added:
        rec["effects_add"] = added
    if effect_changes:
        rec["effect"] = effect_changes
    # auras
    for unit, name in (("player", "auras"), ("target", "target_auras")):
        a, b = by_label(std[unit]["auras"]), by_label(var[unit]["auras"])
        add = [shaped(x) for label, x in b.items() if label not in a]
        lost = [label for label in a if label not in b]
        changed = {}
        for label in a:
            if label in b:
                c = changes(convert.conv(a[label]), shaped(b[label]))
                if c:
                    changed[label] = c
        if add:
            rec[name + "_add"] = add
        if lost:
            rec[name + "_gone"] = lost
        if changed:
            rec[name[:-1]] = changed
    # the list of cooldowns the rotation fires by itself
    key = lambda c: json.dumps(c["action_id"], sort_keys=True)
    a = {key(c): c for c in std["player"]["major_cooldowns"]}
    b = {key(c): c for c in var["player"]["major_cooldowns"]}
    add = [shaped(c) for k, c in b.items() if k not in a]
    lost = [convert.conv(a[k]["action_id"]) for k in a if k not in b]
    if add:
        rec["cooldowns_add"] = add
    if lost:
        rec["cooldowns_gone"] = lost
    # the player's numbers
    c = changes(std["player"]["stats"], var["player"]["stats"])
    if c:
        rec["stats"] = c
    skip = {"spells", "auras", "major_cooldowns", "stats"}
    c = changes(convert.conv({k: v for k, v in std["player"].items() if k not in skip}),
                shaped({k: v for k, v in var["player"].items() if k not in skip}))
    if c:
        rec["player"] = c
    c = changes(convert.conv(std.get("melee") or {}), shaped(var.get("melee") or {}))
    if c:
        rec["melee"] = c
    c = changes(convert.conv({k: v for k, v in std["target"].items() if k != "auras"}),
                shaped({k: v for k, v in var["target"].items() if k != "auras"}))
    if c:
        rec["target"] = c
    # pets, by their label
    a, b = by_label(std.get("pets") or []), by_label(var.get("pets") or [])
    pets = {}
    for label in a:
        if label in b:
            c = changes(convert.conv(a[label]), convert.conv(b[label]))
            if c:
                pets[label] = c
        else:
            rec.setdefault("pets_gone", []).append(label)
    for label in b:
        if label not in a:
            rec.setdefault("pets_add", []).append(convert.conv(b[label]))
    if pets:
        rec["pet"] = pets
    return rec


def build(name):
    request = json.load(open(os.path.join(REQUESTS, name + ".json")))
    std_string = gear.player_of(request)["talentsString"]
    trees = trees_of(request, std_string)
    full = string_of(trees)
    r = copy.deepcopy(request)
    gear.player_of(r)["talentsString"] = full
    std = gear.prepare(r, "std")
    assert std is not None, "the standard talents were refused"
    out = {"trees": [[{"name": n, "std": have, "max": top} for n, have, top in tree] for tree in trees],
           "ranks": {}}
    count, size = 0, 0
    for t, tree in enumerate(trees):
        for k, (talent, have, top) in enumerate(tree):
            for rank in range(0, top + 1):
                if rank == have:
                    continue
                r = copy.deepcopy(request)
                gear.player_of(r)["talentsString"] = string_of(trees, ((t, k), rank))
                if talent == "lone_wolf" and rank > 0:
                    # Lone Wolf only works with no pet out, so a Hunter who takes it fights without one
                    opts = gear.player_of(r).get("hunter", {}).get("options", {}).get("classOptions")
                    if opts is not None:
                        opts["petType"] = "PetNone"
                var = gear.prepare(r, "var")
                if var is None:
                    sys.stderr.write("%s: %s rank %d refused\n" % (name, talent, rank))
                    continue
                rec = record(std, var, "%d%d%d" % (t + 1, k + 1, rank))
                if rec:
                    out["ranks"]["%d.%d.%d" % (t + 1, k + 1, rank)] = rec
                    count += 1
    path = os.path.join(OUT, name + ".lua")
    with open(path, "w") as f:
        f.write("-- Generated by tools/talents.py from MythicSim Forever engine data (MIT). Do not edit.\n")
        f.write("local NS = _G.SpecSimNS or select(2, ...)\nNS.TalentData = NS.TalentData or {}\n")
        f.write("NS.TalentData[%s] = function() return %s end\n" % (json.dumps(name), gear.lua_table(out)))
    sys.stderr.write("%s: %s  %d talents, %d records, %d KB\n" % (
        name, full, sum(len(t) for t in trees), count, os.path.getsize(path) // 1024))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    names = sys.argv[4:] or sorted(f[:-5] for f in os.listdir(REQUESTS) if f.endswith(".json"))
    for n in names:
        build(n)
