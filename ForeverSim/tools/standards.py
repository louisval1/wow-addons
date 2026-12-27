#!/usr/bin/env python3
"""Write the standard request of every build, from WoWSims Forever's current defaults.

Usage: standards.py <out folder> [build ...]

tools/requests/base holds the addon's own standard characters (from the reference engine's
fixtures). For each build this writes the request the tables are generated from:
  - Hunter builds the reference can run whole: WoWSims' preset as it is (gear, talents, rotation,
    buffs, debuffs, consumables, fight), with the base character's race;
  - builds in wowsims_own.OWN (the mages): WoWSims' preset the same way; the reference's DPS on it is
    low, because their rotation runs only in the addon's engine (check.py compares those with WoWSims);
  - every other damage build: the base character and rotation with WoWSims' fight setup
    (wowsims.setup_only), until the reference can run that spec's WoWSims rotation;
  - tanks, healers and builds WoWSims has no preset for: the base request unchanged.
It prints, per build, the reference's DPS on the new request, WoWSims' own DPS on its preset, and
what had no place in the reference.
"""
import json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import wowsims as W
import wowsims_own

# Builds the reference runs with WoWSims' own rotation, within a few percent of WoWSims
WHOLE = tuple(os.environ.get("WHOLE", "").split()) or (
    "mm-hunter", "bm-hunter", "enhancement-shaman", "elemental-shaman", "feral-druid", "balance-druid",
    "combat-rogue", "assassination-rogue", "subtlety-rogue", "fury-warrior", "arms-warrior",
    "shadow-priest", "ret-paladin", "sv-hunter",
    "affliction-warlock", "demonology-warlock", "destruction-warlock",
    "arcane-mage", "fire-mage", "frost-mage")   # the mages' rotation runs in the addon's engine: wowsims_own.py
FIGHTS = int(os.environ.get("FIGHTS", "1500"))


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    base = os.path.join(HERE, "requests", "base")
    names = sys.argv[2:] or sorted(f[:-5] for f in os.listdir(base) if f.endswith(".json"))
    failed = 0
    for b in names:
        std = json.load(open(os.path.join(base, b + ".json")))
        r, notes, pl, theirs = std, ["no WoWSims preset: base request"], None, None
        try:
            if b in W.BUILDS:
                ws = W.standard(b)
                got = W.ws_run("ws_" + b, ws, FIGHTS)
                theirs = got and got.get("dps", {}).get("avg")
                if b in WHOLE:
                    # the Hunters' rotations walk and re-check while walking: they keep the cut-down form
                    W.LIGHT = b not in ("mm-hunter", "bm-hunter")
                    r, notes, pl = W.translate(ws, std, "std_" + b, FIGHTS)
                    if not pl:
                        raise RuntimeError("the reference refused WoWSims' preset: " + "; ".join(notes)[-300:])
                    notes += wowsims_own.request(b, W.P(ws), r)
                elif b == "sv-hunter":
                    pass   # WoWSims' Survival preset fights in melee, which the reference cannot walk to
                else:
                    r, notes, pl = W.setup_only(b, std, "std_" + b, FIGHTS)
                    if not pl:
                        raise RuntimeError("the reference refused the new setup")
        except Exception as e:   # one build must not stop the others: it keeps its base request
            failed += 1
            r, notes, pl = std, ["FAILED, base request kept: " + repr(e)[:300]], None
        json.dump(r, open(os.path.join(out, b + ".json"), "w"))
        mine = pl and pl["dps"]["avg"]
        print("%-22s reference %s  WoWSims %s | %s" % (
            b, "%.1f" % mine if mine else "-", "%.1f" % theirs if theirs else "-", "; ".join(notes)[:260]), flush=True)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
