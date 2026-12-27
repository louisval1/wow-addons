#!/usr/bin/env python3
"""Write Items/<CLASS>.lua: the items each class can wear, for the gear window's lists.

From the reference engine's item list (data/items.jsonl): name, slot, item level, the stats in
the terms the simulation changes (percent for crit, hit, dodge, parry and block, at the
reference's rating rates) and a weapon's damage and speed. Items below item level 45 are left
out: the lists are for level 60 characters.

Usage: tools/itemdb.py <engine folder> <out folder>
"""
import json, os, sys

ENGINE, OUT = sys.argv[1], sys.argv[2]
MIN_ILVL = 45
# position in the reference's stat list -> (name here, divide by)
STATS = {0: ("Strength", 1), 1: ("Agility", 1), 3: ("Intellect", 1), 16: ("Spirit", 1), 4: ("HealingPower", 1),
         5: ("SpellDamage", 1), 12: ("SpellHitPercent", 10), 13: ("SpellCritPercent", 14), 17: ("AttackPower", 1),
         18: ("RangedAttackPower", 1), 20: ("PhysicalHitPercent", 10), 21: ("PhysicalCritPercent", 14),
         25: ("Defense", 1), 26: ("BlockPercent", 5), 27: ("BlockValue", 1), 28: ("DodgePercent", 12),
         29: ("ParryPercent", 15), 30: ("Armor", 1), 31: ("Armor", 1), 34: ("MP5", 1),
         6: ("ArcaneDamage", 1), 7: ("FireDamage", 1), 8: ("FrostDamage", 1), 9: ("HolyDamage", 1),
         10: ("NatureDamage", 1), 11: ("ShadowDamage", 1), 2: ("Stamina", 1), 19: ("FeralAttackPower", 1)}
SLOT = {"ItemTypeHead": "head", "ItemTypeNeck": "neck", "ItemTypeShoulder": "shoulder", "ItemTypeChest": "chest",
        "ItemTypeWaist": "waist", "ItemTypeLegs": "legs", "ItemTypeFeet": "feet", "ItemTypeWrist": "wrist",
        "ItemTypeHands": "hands", "ItemTypeFinger": "finger", "ItemTypeTrinket": "trinket", "ItemTypeBack": "back"}
ARMOR = {"ArmorTypeCloth": 1, "ArmorTypeLeather": 2, "ArmorTypeMail": 3, "ArmorTypePlate": 4}
CLASSES = {
    # class: (heaviest armor, melee weapon types, ranged types, shield, name in the reference)
    "WARRIOR": (4, "Mace Sword Axe Dagger Staff Polearm Fist", "Bow Gun Crossbow Thrown", True, "ClassWarrior"),
    "PALADIN": (4, "Mace Sword Axe Polearm", "Libram", True, "ClassPaladin"),
    "HUNTER": (3, "Sword Axe Dagger Staff Polearm Fist", "Bow Gun Crossbow Thrown", False, "ClassHunter"),
    "ROGUE": (2, "Mace Sword Dagger Fist", "Bow Gun Crossbow Thrown", False, "ClassRogue"),
    "PRIEST": (1, "Mace Dagger Staff", "Wand", False, "ClassPriest"),
    "SHAMAN": (3, "Mace Axe Dagger Staff Fist", "Totem", True, "ClassShaman"),
    "MAGE": (1, "Sword Dagger Staff", "Wand", False, "ClassMage"),
    "WARLOCK": (1, "Sword Dagger Staff", "Wand", False, "ClassWarlock"),
    "DRUID": (2, "Mace Dagger Staff Fist Polearm", "Idol", False, "ClassDruid"),
}
HAND = {"HandTypeOneHand": "one", "HandTypeMainHand": "main", "HandTypeOffHand": "off", "HandTypeTwoHand": "two"}


def lua(v):
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(v, float):
        return ("%.3f" % v).rstrip("0").rstrip(".")
    return str(v)


def fits(item, cls):
    heaviest, melee, ranged, shield, ref_name = CLASSES[cls]
    allow = item.get("class_allowlist")
    if allow and ref_name not in allow:
        return None
    kind = item.get("type")
    if kind in SLOT:
        armor = ARMOR.get(item.get("armor_type"))
        if armor and armor > heaviest:
            return None
        return SLOT[kind]
    if kind == "ItemTypeRanged":
        t = (item.get("ranged_weapon_type") or "").replace("RangedWeaponType", "")
        return "ranged" if t in ranged.split() else None
    if kind == "ItemTypeWeapon":
        t = (item.get("weapon_type") or "").replace("WeaponType", "")
        if t == "Shield":
            return "off" if shield else None
        if t == "OffHand":
            return "off"
        if t not in melee.split():
            return None
        return HAND.get(item.get("hand_type"))
    return None


# The raids of the current phase and what drops in them, from WoWSims Forever's database (MIT):
# item id -> (raid key, who drops it).  Needs WOWSIMS (the clone's folder); without it no item
# is marked.
RAIDS = {16597: "hyjal", 16871: "barrow", 2159: "onyxia"}
RAID_DROPS = {}
_db = os.path.join(os.environ.get("WOWSIMS", ""), "assets/database/db.json")
if os.path.exists(_db):
    _w = json.load(open(_db))
    _npc = {n["id"]: n["name"] for n in _w.get("npcs", [])}
    for _it in _w["items"]:
        for _s in _it.get("sources", []):
            _d = _s.get("drop") or {}
            if _d.get("zoneId") in RAIDS and _it["id"] not in RAID_DROPS:
                RAID_DROPS[_it["id"]] = (RAIDS[_d["zoneId"]], _npc.get(_d.get("npcId")) or _d.get("otherName") or "")
else:
    sys.stderr.write("no WoWSims database (set WOWSIMS): raid drops are not marked\n")


def rows_of(name):
    return [json.loads(line) for line in open(os.path.join(ENGINE, "data", name)) if line.strip()]


# The reference reads an item as Forever's live game has it where the game changed it
# (forever-live-items), and also knows the game's items its own list lacks (forever-client-items).
by_id = {}
for item in rows_of("forever-client-items.jsonl"):
    # an old id far above the level cap is a leftover in the game's files, not an item to wear
    # (Warglaive of Azzinoth, 18584, item level 100)
    if item["id"] < 200000 and item["scaling_options"]["0"].get("ilvl", 0) >= 80:
        continue
    by_id[item["id"]] = item
for item in rows_of("items.jsonl"):
    by_id[item["id"]] = item
for item in rows_of("forever-live-items.jsonl"):
    by_id[item["id"]] = item
items = list(by_id.values())
os.makedirs(OUT, exist_ok=True)
for cls in sorted(CLASSES):
    rows = []
    for item in items:
        option = (item.get("scaling_options") or {}).get("0") or {}
        if option.get("ilvl", 0) < MIN_ILVL:
            continue
        where = fits(item, cls)
        if not where:
            continue
        stats = {}
        for index, value in (option.get("stats") or {}).items():
            if int(index) in STATS and value:
                name, per = STATS[int(index)]
                stats[name] = stats.get(name, 0) + value / per
        # developer leftovers in the game's data, which no player can own: placeholder names
        # ("[TMP] ...", "[DNT] ...") and test items with an absurd stat (15% crit on a dagger)
        if item["name"].startswith("[") or any(
                "Percent" in k and v >= 5 and not k.startswith(("Block", "Dodge", "Parry")) for k, v in stats.items()):
            continue
        parts = ["%d" % item["id"], lua(item["name"]), lua(where), "%d" % option["ilvl"],
                 "{" + ",".join("%s=%s" % (k, lua(float(v))) for k, v in sorted(stats.items())) + "}"]
        if option.get("weapon_damage_max") and item.get("weapon_speed"):
            t = (item.get("weapon_type") or "").replace("WeaponType", "")
            normalized = 2.8 if where == "ranged" else 3.3 if where == "two" else 1.7 if t == "Dagger" else 2.4
            parts.append("{min=%s,max=%s,speed=%s,normalized=%s%s}" % (
                lua(float(option.get("weapon_damage_min", 0))), lua(float(option["weapon_damage_max"])),
                lua(float(item["weapon_speed"])), lua(normalized), ",two_hand=true" if where == "two" else ""))
        if item["id"] in RAID_DROPS:
            if len(parts) == 5:
                parts.append("false")
            parts.append("{%s,%s}" % (lua(RAID_DROPS[item["id"]][0]), lua(RAID_DROPS[item["id"]][1])))
        rows.append((-option["ilvl"], item["name"], "{" + ",".join(parts) + "}"))
    rows.sort()
    with open(os.path.join(OUT, cls + ".lua"), "w") as f:
        f.write("-- SpecSim: the items a %s can wear, for the gear window. Each row: id, name, slot,\n" % cls.capitalize())
        f.write("-- item level, stats, weapon (or false), {raid, who drops it}. Generated by tools/itemdb.py from the reference engine's item list.\n")
        f.write("local NS = _G.SpecSimNS\nif not NS then return end\nNS.Items = NS.Items or {}\n")
        f.write('NS.Items["%s"] = function() return {\n' % cls)
        for _, _, row in rows:
            f.write(row + ",\n")
        f.write("} end\n")
    sys.stderr.write("%s %d items\n" % (cls, len(rows)))
