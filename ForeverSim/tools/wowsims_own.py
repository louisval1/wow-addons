"""Builds that run WoWSims' own rotation in the addon's engine directly.

For most builds the reference engine runs WoWSims' rotation and the addon follows the reference. For
the builds in OWN the reference is behind WoWSims (it cannot ask what is being cast, reads no reaction
time and has other proc rules), so the rotation goes from WoWSims' preset straight into the Lua data,
and `wowsims_rules` turns on the WoWSims rules in Engine/ and Classes/. The character (stats, spells,
effects) still comes from the reference's prepared data. Check with tools/dev/cmpw.py, which runs
WoWSims itself.

convert.py calls apply() on the prepared JSON; request() adds the stats of consumables the reference
has no place for.
"""
import copy, json, os

OWN = ("arcane-mage", "fire-mage", "frost-mage")

# Consumables the reference has no place for: what they give, by the reference's stat places.
LOST_STATS = {250341: {"MP5": 20}, 277493: {"Intellect": 12}}
PLACES = {"Intellect": 3, "MP5": 34}

SECOND = 1000000000


def spell(action, **more):
    """A spell in the prepared data's form."""
    s = {"action_id": action, "bonus_base_damage": 0.0, "bonus_coefficient": 0.0, "cast_kind": "full",
         "cast_time_multiplier": 1.0, "cd_multiplier": 1.0, "crit_multiplier_pct": 1.0, "damage_multiplier": 1.0,
         "damage_multiplier_additive": 1.0,
         "default_cast": {"cast_time_ns": 0, "gcd_ns": 0, "gcd_min_ns": 0},
         "defense_type": "DefenseTypeMagic", "flags": ["SpellFlagAPL"], "proc_mask": [], "school": 0}
    s.update(more)
    return s


def mage(raw, preset):
    p = raw["player"]
    for a in p["auras"]:
        if (a.get("action_id") or {}).get("spell_id") == 44404:
            a["action_id"] = {"spell_id": 400589}   # Missile Barrage's id in WoWSims
    for s in p["spells"]:
        if (s.get("action_id") or {}).get("spell_id") == 1240047:
            s["bonus_coefficient"] = 0.115   # Ice Lance, as WoWSims measured it (the reference has 0.1)
        if s.get("class_spell") == "pyroblast":
            s["flags"] = s["flags"] + ["SpellFlagPiercingTicks"]   # its burn rolls spell piercing in full
    # each missile of Arcane Missiles rolls the item procs that follow cast time, as WoWSims counts them
    missiles = [i for i, s in enumerate(p["spells"]) if s.get("class_spell") == "arcane_missiles_tick"]
    for e in raw["effects"]:
        if e.get("cast_time_ppm") and e.get("trigger_spells"):
            e["trigger_spells"] = e["trigger_spells"] + [i for i in missiles if i not in e["trigger_spells"]]
    if (preset.get("consumables") or {}).get("explosiveId") == 277499:
        # Scroll of Greater Cryoblast: 400 +12 a level from 46 to 55, no share of spell power
        p["spells"].append(spell(
            {"item_id": 277499}, school=16, class_spell="scroll_blast", missile_speed=28.0, max_range=30.0,
            damage_effect={"average": 508.0, "variance": 0.29767441749572754},
            default_cast={"cast_time_ns": SECOND // 2, "gcd_ns": 0, "gcd_min_ns": 0},
            cd={"timer": "scroll-explosive", "duration_ns": 60 * SECOND},
            flags=["SpellFlagAPL", "SpellFlagMCD"]))
        p["major_cooldowns"].append({"action_id": {"item_id": 277499}, "priority": 0, "timings_ns": [], "type": ["dps", "explosive"]})
    if '"spellId": 1953' in json.dumps(preset.get("rotation")):
        p["auras"].append({"action_id": {"spell_id": 1953}, "label": "Blink", "duration_ns": SECOND, "max_stacks": 0, "active": False})
        p["spells"].append(spell(
            {"spell_id": 1953}, class_spell="blink", school=64, flags=["SpellFlagHelpful", "SpellFlagAPL"],
            cd={"timer": "blink", "duration_ns": 15 * SECOND},
            cost={"resource": "mana", "base_cost": 425, "flat_modifier": 0, "percent_modifier": 1.0, "additive_percent_modifier": 1.0},
            default_cast={"cast_time_ns": 0, "gcd_ns": 3 * SECOND // 2, "gcd_min_ns": 0}))
        raw["effects"].append({"kind": "blink", "aura": "Blink", "yards": 20})


CLASS = {"ClassMage": mage}


def apply(build, raw):
    """Puts WoWSims' rotation for the build into the prepared data, with what it needs."""
    if build not in OWN:
        return raw
    import wowsims
    preset = wowsims.P(wowsims.standard(build))
    p = raw["player"]
    p["rotation"] = copy.deepcopy(preset["rotation"])
    p["wowsims_rules"] = True
    for theirs, mine in (("reactionTimeMs", "reaction_ns"), ("reactionTimeMaxMs", "reaction_max_ns"),
                         ("channelClipDelayMs", "channel_clip_delay_ns"), ("channelClipDelayMaxMs", "channel_clip_delay_max_ns")):
        if theirs in preset:
            p[mine] = int(preset[theirs]) * 1000000
    CLASS.get(p["class"], lambda *_: None)(raw, preset)
    return raw


def request(build, preset, req):
    """Adds to a request the stats of the preset's consumables that the reference has no place for."""
    if build not in OWN:
        return []
    import wowsims
    p, c, notes = wowsims.P(req), preset.get("consumables") or {}, []
    stats = p.setdefault("bonusStats", {}).setdefault("stats", [0.0] * 41)
    for i in (c.get("elixirIds") or []) + (c.get("extraIds") or []):
        for name, v in LOST_STATS.get(i, {}).items():
            stats[PLACES[name]] += v
            notes.append("as bonus stats: %d" % i)
    return notes
