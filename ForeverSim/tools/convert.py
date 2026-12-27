#!/usr/bin/env python3
"""Turn a MythicSim "prepared v2" JSON file into a SpecSim Lua data file.

Usage: convert.py <name> <prepared.json> <out.lua>
Times (keys ending in _ns) become whole microseconds with the suffix dropped.
"""
import json, os, re, sys

NEVER = 9223372036854775807
DROP = {"reference", "request_sha256", "unrepresented", "metrics_actions", "sim", "scenario_id",
        "contract", "schema_version", "threat_multiplier", "flat_threat_bonus", "pushback_resist",
        "professions", "race", "name", "index", "talents_string"}
if os.environ.get("SPECSIM_THREAT"):   # tank builds keep what each spell does to threat
    DROP = DROP - {"threat_multiplier", "flat_threat_bonus"}
IDENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
KEYWORDS = {"and", "or", "not", "end", "for", "if", "in", "do", "then", "else", "nil", "true", "false",
            "while", "repeat", "until", "function", "local", "return", "break", "elseif"}


def us(v):
    if isinstance(v, list):
        return [us(x) for x in v]
    if v is None:
        return None
    if v >= NEVER:
        return float("inf")
    if v <= -NEVER:
        return float("-inf")
    return int(v) // 1000 if v >= 0 else -((-int(v)) // 1000)


def conv(x):
    if isinstance(x, dict):
        out = {}
        for k, v in x.items():
            # a rotation sequence is looked up by its name; other names are labels
            if (k in DROP and not (k == "name" and "actions" in x)) or v is None:
                continue
            if k.endswith("_ns"):
                out[k[:-3]] = us(v)
            else:
                out[k] = conv(v)
        return out
    if isinstance(x, list):
        return [conv(v) for v in x]
    return x


def lua(x):
    if x is None:
        return "nil"
    if x is True:
        return "true"
    if x is False:
        return "false"
    if isinstance(x, (int, float)):
        if x == float("inf"):
            return "math.huge"
        if x == float("-inf"):
            return "-math.huge"
        if isinstance(x, float) and x == int(x) and abs(x) < 1e15:
            return str(int(x))
        return repr(x)
    if isinstance(x, str):
        return json.dumps(x)
    if isinstance(x, list):
        return "{" + ",".join(lua(v) for v in x) + "}"
    parts = []
    for k, v in x.items():
        key = k if IDENT.match(k) and k not in KEYWORDS else "[" + json.dumps(k) + "]"
        parts.append(key + "=" + lua(v))
    return "{" + ",".join(parts) + "}"


def slim_spell(s):
    zero = {"bonus_base_damage", "bonus_coefficient", "bonus_crit_percent", "bonus_expertise_percent",
            "bonus_hit_percent", "bonus_spell_damage", "direct_damage_multiplier_additive", "max_charges",
            "min_range", "missile_speed", "rank", "crit_multiplier_additive"}
    one = {"cast_time_multiplier", "cd_multiplier", "crit_multiplier_pct", "damage_multiplier",
           "damage_multiplier_additive"}
    out = {}
    for k, v in s.items():
        if k in zero and v == 0:
            continue
        if k in one and v == 1:
            continue
        if v is False:
            continue
        out[k] = v
    return out


def expand_groups(rot):
    """A line that names a group does the first thing in the group that can be done: the same as the
    group's lines written out in its place, each under the line's own condition as well."""
    groups = {g.get("name"): g.get("actions", []) for g in rot.get("groups", [])}
    if not groups:
        return rot

    def lines(items, depth=0):
        out = []
        for it in items:
            a = it.get("action", {})
            ref = a.get("groupReference")
            if not ref or depth > 4:
                out.append(it)
                continue
            for member in lines(groups.get(ref.get("groupName"), []), depth + 1):
                m = json.loads(json.dumps(member))
                ma = m.setdefault("action", {})
                conds = [c for c in (a.get("condition"), ma.get("condition")) if c]
                if len(conds) == 2:
                    ma["condition"] = {"and": {"vals": conds}}
                elif conds:
                    ma["condition"] = conds[0]
                if it.get("hide"):
                    m["hide"] = True
                out.append(m)
        return out

    rot = dict(rot)
    rot["priorityList"] = lines(rot.get("priorityList", []))
    rot.pop("groups", None)
    return rot


def main():
    name, src, dst = sys.argv[1:4]
    raw = json.load(open(src))
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import wowsims_own
    raw = wowsims_own.apply(name, raw)   # the builds that run WoWSims' own rotation in the addon's engine
    # a rotation may name a rank the character does not have: the reference reads it as the rank it has
    rot = raw["player"].get("rotation")
    if rot:
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import wowsims
        # an older rank the rotation names presses the rank the character has; a rank it lacks with
        # no such tie is not cast at all, as in the reference
        alias = {}
        for sp in raw["player"]["spells"]:
            for a in sp.get("rank_aliases") or []:
                if a.get("spell_id") and (sp.get("action_id") or {}).get("spell_id"):
                    alias[a["spell_id"]] = sp["action_id"]["spell_id"]

        def renamed(x):
            if isinstance(x, dict):
                if isinstance(x.get("spellId"), int) and x["spellId"] in alias:
                    x = dict(x, spellId=alias[x["spellId"]])
                    x.pop("rank", None)
                return {k: renamed(v) for k, v in x.items()}
            if isinstance(x, list):
                return [renamed(v) for v in x]
            return x
        raw["player"]["rotation"] = expand_groups(renamed(rot))
    d = conv(raw)
    p = d["player"]
    if os.environ.get("SPECSIM_ROLE"):   # "healer": the fight's number is healing, not damage
        d["role"] = os.environ["SPECSIM_ROLE"]
        if d["role"] == "healer":
            d["pets"] = []   # a healer's pet matters only for the mana it returns (Shadowfiend)
    p["spells"] = [slim_spell(s) for s in p["spells"]]
    # the boss's swing has a row per combination of the player's buffs, most of them alike
    enemy = d.get("enemy")
    if enemy:
        for table in ("rolls", "reduced_avoidance_rolls"):
            rows, index, seen = [], [], {}
            for r in enemy.get(table) or []:
                k = json.dumps(r, sort_keys=True)
                if k not in seen:
                    seen[k] = len(rows) + 1
                    rows.append(r)
                index.append(seen[k])
            if rows:
                enemy[table] = rows
                enemy[table + "_index"] = index
    for pet in p.get("pets", []) or []:
        if "spells" in pet:
            pet["spells"] = [slim_spell(s) for s in pet["spells"]]
    with open(dst, "w") as f:
        f.write("-- Generated by tools/convert.py from MythicSim Forever engine data (MIT). Do not edit.\n")
        f.write("local _, NS = ...\nNS = NS or _G.SpecSimNS\nNS.Data = NS.Data or {}\n")
        # A function, so the table is only built for the build that is simulated.
        f.write("NS.Data[%s] = function() return %s end\n" % (json.dumps(name), lua(d)))


if __name__ == "__main__":
    main()
