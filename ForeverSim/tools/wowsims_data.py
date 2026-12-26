#!/usr/bin/env python3
"""Bring the reference engine's list of foods up to WoWSims Forever's.

The reference engine (MythicSim) compiles data/consumables.jsonl in. WoWSims' database
(assets/database/db.json, MIT) is newer: it has foods the reference lacks. This writes
the missing rows and corrects the differing ones, in the reference's own stat places, and prints what
it did. Run it, then rebuild the engine (cargo build --release) before any other generator.

Usage: wowsims_data.py            (ENGINE and WOWSIMS as in wowsims.py)
"""
import json, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wowsims as W

# Flasks are left alone: the reference has its own rule for the Hyjal flasks (encounter.inHyjal).
KINDS = {3: "ConsumableTypeFood"}
DURATION = {2: 7200, 3: 3600}
MIN_LEVEL = 45


def main():
    path = os.path.join(W.ENG, "data/consumables.jsonl")
    rows = [json.loads(l) for l in open(path) if l.strip()]
    by_id = {r["id"]: r for r in rows}
    added = changed = 0
    for c in W.WSDB["consumables"]:
        kind = KINDS.get(c.get("type"))
        if not kind:
            continue
        stats = W.ws_plain_stats(c["id"])
        if not any(stats):
            continue   # what it does is not a plain stat: left to the reference's own rules
        stats = [int(v) if float(v).is_integer() else v for v in stats]
        row = by_id.get(c["id"])
        if row is None and c.get("lvl", 60) < MIN_LEVEL:
            continue   # leveling food: nobody raids on it, and the list in the addon stays short
        if row is None:
            row = {"id": c["id"], "type": kind, "stats": stats, "name": c["name"], "buff_duration": DURATION[c["type"]]}
            if c["type"] == 2:
                row.update(category_cooldown_duration=3, category_id=2593)
            rows.append(row)
            by_id[c["id"]] = row
            added += 1
            print("added  ", c["id"], c["name"])
        elif row.get("type") == kind and [float(x) for x in row.get("stats", [])] != [float(x) for x in stats]:
            print("changed", c["id"], c["name"], [(i, a, b) for i, (a, b) in enumerate(zip(row["stats"], stats)) if a != b])
            row["stats"] = stats
            changed += 1
    rows.sort(key=lambda r: r["id"])
    with open(path, "w") as f:
        for r in rows:
            f.write(json.dumps(r, separators=(",", ":")) + "\n")
    print("%d added, %d changed, %d rows" % (added, changed, len(rows)))


if __name__ == "__main__":
    main()
