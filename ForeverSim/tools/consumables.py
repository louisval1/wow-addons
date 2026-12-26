#!/usr/bin/env python3
"""Write Consumables.lua: the flasks, foods, elixirs and potions a build could use in place of
its standard ones.

For every kind of consumable (flask, food, potion, ...) the reference engine prepares the
standard character without that kind, and then once with each consumable of the kind. The
difference is what that consumable gives: stats and mana for most, and for potions the spell,
effects and cooldown that come with it. A short reference fight tells which buff icons belong
to it, so one the player already has on is not counted twice.

Usage: tools/consumables.py <engine folder> <requests folder> > Consumables.lua
"""
import copy, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
# the helpers of buffs.py, without its output
_src = open(os.path.join(HERE, "buffs.py")).read()
exec(_src[:_src.index('print("-- SpecSim: what each raid buff')])

KINDS = [("flaskId", "Flask", "Flask"), ("foodId", "Food", "Food"), ("potId", "Potion", "Potion"),
         ("battleElixirId", "BattleElixir", "Battle elixir"), ("guardianElixirId", "GuardianElixir", "Guardian elixir"),
         ("defenseElixirId", "DefenseElixir", "Defense elixir"), ("spellPowerElixirId", "SpellPowerElixir", "Spell power elixir"),
         ("schoolElixirId", "SchoolElixir", "School power elixir"), ("attackPowerBuffId", "AttackPowerBuff", "Attack power buff"),
         ("strengthBuffId", "StrengthBuff", "Strength buff"), ("zanzaId", "Zanza", "Zanza or Blasted Lands buff"),
         ("alcoholId", "Alcohol", "Alcohol"), ("explosiveId", "Explosive", "Explosive")]
# Foods of the live game that the reference's own list does not have yet: plain stats, taken from
# WoWSims Forever's database (MIT). Stat positions are the reference's (bonusStats).
NEW_FOODS = [(250072, "Swiftstrike Steak", {1: 20}), (250069, "Flank au Poivre", {1: 20}),
             (250070, "Bear Bruscitti", {0: 20}), (250071, "Steaming Stag Steak", {0: 20}),
             (250066, "Soaring Pamplona", {3: 20}), (250067, "Bat Hachee", {3: 20}),
             (250075, "Prehistoric Pulled Raptor", {3: 20}), (250068, "Savory Turtle Stew", {2: 20}),
             (250081, "Clam Linguine", {2: 20}), (249876, "Wicked Smoothie", {16: 20}), (249870, "Sage's Tea", {4: 44})]
# Explosives thrown on cooldown: none of the standard characters carries one in this place.
EXPLOSIVES = [(18588, "Ez-Thro Dynamite II"), (18641, "Dense Dynamite"), (15993, "Thorium Grenade"),
              (11566, "Crystal Charge"), (1269270, "EZ-Thro Grenade"), (1269282, "SAF-T Clever Dynamite"),
              (1269330, "EZ-Thro Thorium Grenade"), (1269334, "EZ-Thro Dark Bomb")]
CONSUMABLES = [json.loads(line) for line in open(os.path.join(ENGINE, "data/consumables.jsonl")) if line.strip()]
CONSUMABLES += [{"id": i, "name": n, "type": "ConsumableTypeExplosive"} for i, n in EXPLOSIVES]
BUNDLED = ("potId", "explosiveId")   # kinds that bring a spell into the fight
SINGLE_NAMES = {7676: "Thistle Tea", 12662: "Demonic Rune", 20749: "Brilliant Wizard Oil", 18262: "Elemental Sharpening Stone"}
NO_FIGHT_USE = ("Healing Potion", "Protection Potion", "Stoneshield", "Resistance Potion", "Mender's", "Dreamless")
MAIN = ["Strength", "Agility", "Stamina", "Intellect", "Spirit"]
SHOWN = MAIN + ["AttackPower", "RangedAttackPower", "SpellDamage", "HealingPower", "ArcaneDamage", "FireDamage", "FrostDamage",
                "HolyDamage", "NatureDamage", "ShadowDamage", "MP5", "PhysicalCritPercent", "SpellCritPercent",
                "PhysicalHitPercent", "SpellHitPercent", "Health", "Mana", "Armor"]
WORDS = {"AttackPower": "attack power", "RangedAttackPower": "ranged attack power", "SpellDamage": "spell damage",
         "HealingPower": "healing", "MP5": "mana per 5 s", "PhysicalCritPercent": "% crit", "SpellCritPercent": "% spell crit",
         "PhysicalHitPercent": "% hit", "SpellHitPercent": "% spell hit", "Health": "health", "Mana": "mana", "Armor": "armor",
         "ArcaneDamage": "arcane damage", "FireDamage": "fire damage", "FrostDamage": "frost damage", "HolyDamage": "holy damage",
         "NatureDamage": "nature damage", "ShadowDamage": "shadow damage"}
# what follows from a main stat is not listed beside it
FOLLOWS = {"AttackPower", "RangedAttackPower", "Health", "Mana", "Armor", "PhysicalCritPercent", "SpellCritPercent"}


# Where the reference's consumable rows keep the main stats.
RAW_MAIN = {0: "Strength", 1: "Agility", 2: "Stamina", 3: "Intellect", 16: "Spirit"}


def printed(row, stats):
    """The stats to print beside a consumable: the item's own numbers for the main stats.

    What is measured on the standard character has Blessing of Kings' tenth in it (20 Agility
    reads as 22), and the item's tooltip does not."""
    out = dict(stats)
    raw = row.get("stats") or []
    for index, name in RAW_MAIN.items():
        if index < len(raw) and raw[index] and name in out:
            out[name] = raw[index]
    return out


RAW_NAMES = {0: "strength", 1: "agility", 2: "stamina", 3: "intellect", 16: "spirit", 4: "healing", 5: "spell damage",
             17: "attack power", 18: "ranged attack power"}
RAW_ORDER = [0, 1, 2, 3, 16, 17, 18, 5, 4, 21]


def raw_note(row):
    """The note straight from the item's own stat row, as its tooltip reads, when every stat in
    it is one of the plain ones. None otherwise (flasks with a rule of their own, mana food)."""
    if "Flask" in (row.get("type") or ""):
        return None
    have = {i: v for i, v in enumerate(row.get("stats") or []) if v}
    if not have or not set(have) <= set(RAW_ORDER):
        return None
    if 17 in have and have.get(18) == have[17]:
        have.pop(18)
    return ", ".join("+%g%% crit" % round(have[i] / 14.0, 1) if i == 21 else "%+g %s" % (have[i], RAW_NAMES[i])
                     for i in RAW_ORDER if i in have)


def note(stats, measured=None, raw=None):
    """measured: the stats as measured, when `stats` holds the item's own numbers instead.
    raw: the item's own stat row, when known. Attack power that is not in it comes from a main
    stat (a Hunter's Intellect) and is not printed as if the item gave it."""
    measured = measured or stats
    if raw is not None and any(abs(stats.get(k, 0)) > 1e-9 for k in MAIN):
        own = lambda *places: any(len(raw) > i and raw[i] for i in places)
        follows = {"AttackPower": (17, 18), "RangedAttackPower": (17, 18), "SpellDamage": (5,), "HealingPower": (4,)}
        stats = {k: v for k, v in stats.items() if k not in follows or own(*follows[k])}
        if own(21):
            # crit rating on the item (14 a percent): print that, not the measured crit with the
            # main stat's share in it; it counts for spells too, so one number says it
            stats = {k: v for k, v in stats.items() if k != "SpellCritPercent"}
            stats["PhysicalCritPercent"] = round(raw[21] / 14.0, 1)
            stats["MeleeCritRating"] = raw[21]
    has_main = any(abs(stats.get(k, 0)) > 1e-9 for k in MAIN)
    rated = {"PhysicalCritPercent": "MeleeCritRating", "SpellCritPercent": "SpellCritRating"}
    parts = []
    for k in SHOWN:
        v = stats.get(k, 0)
        if abs(v) < 1e-9:
            continue
        if has_main and k in FOLLOWS and not (k in rated and abs(stats.get(rated[k], 0)) > 1e-9):
            # attack power beyond what the main stats give is its own bonus (Elixir of Ferocity)
            if not (k == "AttackPower" and v > sum(measured.get(m, 0) for m in ("Strength", "Agility")) * 2 + 1e-9):
                continue
        if k == "RangedAttackPower" and abs(stats.get("AttackPower", 0) - v) < 1e-9:
            continue
        word = WORDS.get(k, k.lower())
        num = ("%+.1f" % v).rstrip("0").rstrip(".") if abs(v - round(v)) > 1e-9 else "%+d" % round(v)
        parts.append(num + word if word.startswith("%") else num + " " + word)
    return ", ".join(parts[:4])


def without_kind(request, key):
    r = copy.deepcopy(request)
    c = r["raid"]["parties"][0]["players"][0].setdefault("consumables", {})
    std = c.pop(key, None)
    for other in PAIRS.get(key, []):
        c.pop(other, None)
    return r, std


def with_one(r0, key, cid):
    r = copy.deepcopy(r0)
    c = r["raid"]["parties"][0]["players"][0]["consumables"]
    c[key] = cid
    if key == "potId":
        c["potions"] = [cid]
    return r


print("-- SpecSim: the flasks, foods, elixirs and potions a build can use in place of its standard ones.")
print("-- Generated by tools/consumables.py from the reference engine. Do not edit by hand.")
print("local _, NS = ...")
print("NS = NS or _G.SpecSimNS")
print("NS.Consumables = {}")
for name in sorted(os.listdir(REQUESTS)):
    if not name.endswith(".json"):
        continue
    build = name[:-5]
    request = json.load(open(os.path.join(REQUESTS, name)))
    std = gear.prepare(request, build + "-std")
    kinds = []
    for key, typ, label in KINDS:
        r0, std_id = without_kind(request, key)
        without = gear.prepare(r0, build + "-wo")
        if not without:
            continue
        base_ids = None
        options = []
        for c in CONSUMABLES:
            if c.get("type") != "ConsumableType" + typ:
                continue
            # potions that only heal or protect change nothing these fights measure
            if key == "potId" and c["id"] != std_id and any(w in c["name"] for w in NO_FIGHT_USE):
                continue
            r = with_one(r0, key, c["id"])
            alt = gear.prepare(r, build + "-alt")
            if not alt:
                continue
            whole = share(alt, without)
            o = {"id": c["id"], "name": c["name"]}
            for k in ("stats", "mana"):
                if k in whole:
                    o[k] = whole[k]
            if key in BUNDLED:
                if c["id"] != std_id:
                    b = gear.diff(without, alt, std)
                    b.pop("changed", None)
                    if gear.useful(b):
                        o["bundle"] = b
                # a potion that changes nothing in this build's fight is not offered
                if not (o.get("bundle") or o.get("stats") or o.get("mana") or c["id"] == std_id or
                        any(whole.get(k) for k in ("strip", "effects", "target_auras"))):
                    continue
                if c["id"] != std_id and not o.get("bundle") and not o.get("stats"):
                    continue
            elif not (o.get("stats") or o.get("mana")) and c["id"] != std_id:
                continue   # gives this build nothing the fight reads
            o["note"] = raw_note(c) or note(printed(c, o.get("stats", {})), o.get("stats", {}), c.get("stats"))
            if key not in BUNDLED:
                if base_ids is None:
                    base_ids = aura_ids(r0, build + "-wo")
                ids = sorted(aura_ids(r, build + "-alt") - base_ids)
                if ids:
                    o["ids"] = ids
            options.append(o)
        if key == "foodId":
            for fid, fname, fstats in NEW_FOODS:
                if any(o["id"] == fid for o in options):
                    continue   # the reference's own list has it by now
                r = copy.deepcopy(r0)
                player = r["raid"]["parties"][0]["players"][0]
                values = list((player.get("bonusStats") or {}).get("stats") or [0.0] * 52)
                values += [0.0] * (52 - len(values))
                for index, amount in fstats.items():
                    values[index] += amount
                player["bonusStats"] = {"stats": values}
                alt = gear.prepare(r, build + "-alt")
                if not alt:
                    continue
                whole = share(alt, without)
                o = {"id": fid, "name": fname}
                for k in ("stats", "mana"):
                    if k in whole:
                        o[k] = whole[k]
                if not (o.get("stats") or o.get("mana")):
                    continue
                # numbers inside effects that follow the stat are moved by the addon's own stat step
                o["note"] = note(o.get("stats", {}))
                options.append(o)
        if options:
            kind = {"key": key, "label": label, "options": options}
            if std_id:
                kind["standard"] = std_id
            kinds.append(kind)
    # the real names of the single ones that have no list of their own
    named = {}
    for key, cid in (request["raid"]["parties"][0]["players"][0].get("consumables") or {}).items():
        if isinstance(cid, int) and not isinstance(cid, bool) and cid in SINGLE_NAMES and key not in [k for k, _, _ in KINDS]:
            named[key] = SINGLE_NAMES[cid]
    print("NS.Consumables[%s] = function() return %s end" % (json.dumps(build), gear.lua_table({"kinds": kinds, "named": named})))
    sys.stderr.write("%s %d kinds, %d options\n" % (build, len(kinds), sum(len(k["options"]) for k in kinds)))
sys.stderr.write("done\n")
