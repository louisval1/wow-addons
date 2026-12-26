#!/usr/bin/env python3
"""Write Gear/<build>.lua: what each item, enchant and set bonus adds to a build's fight data.

The reference engine prepares the build's standard character with and without a piece of gear;
whatever appears with it (spells, auras, effects, stat buffs, cooldowns, changes to spells) is
that piece's bundle. The same comparison on the standard gear says what to take out when the
player does not wear it.

Usage: tools/gear.py <engine folder> <requests folder> <build> <out.lua> [item ids to try...]
With no ids, the candidates are read from <requests folder>/../gear-candidates.json.
"""
import copy, json, os, re, subprocess, sys, tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import convert

ENGINE = sys.argv[1] if len(sys.argv) > 1 else "."
# effect fields that hold positions in the spell list (from the reference's contract types)
INDEX_NAMES = set("""affected_spells attack_spell auto_spells autocast_spells bear_trigger_spells bleed_spells
bounce_spell brand_spell cancel_spells cast_spells channel_spells consume_spells consuming_spells cost_spells
crit_spells damage_spells dot_spells energy_spells extra_attack_spell extra_spell fireball_spell
form_breaking_spells form_excluded_spells gcd_spells half_chance_spells hawk_spells hit_spell hit_spells
holy_light_spells immolation_spell main_hand_attack main_hand_spells main_hand_strike mana_spells modded_spells
off_hand_attack off_hand_strike proc_spell queue_spell related_dot_spell reset_spells school_spells
shadow_spells spell spells spend_spells spender_spells strike strike_spell swing tick_cancel_spells tick_spells
trigger_spells white_spells""".split())
LOCAL = -1000000000  # a spell the bundle brings itself: LOCAL - n is its nth spell (from 0)
SLOT_OF = {"ItemTypeHead": 1, "ItemTypeNeck": 2, "ItemTypeShoulder": 3, "ItemTypeBack": 15, "ItemTypeChest": 5,
           "ItemTypeWrist": 9, "ItemTypeHands": 10, "ItemTypeWaist": 6, "ItemTypeLegs": 7, "ItemTypeFeet": 8,
           "ItemTypeFinger": 11, "ItemTypeTrinket": 13, "ItemTypeRanged": 18}
work = tempfile.mkdtemp()
ITEMS = {}


def load_items():
    # as the reference reads them: the live game's own items first, then its list, then the rows the
    # game changed (the order tools/itemdb.py uses for the gear window)
    for name in ("forever-client-items.jsonl", "items.jsonl", "forever-live-items.jsonl"):
        path = os.path.join(ENGINE, "data", name)
        if not os.path.exists(path):
            continue
        for line in open(path):
            if line.strip():
                d = json.loads(line)
                if name.startswith("forever-client") and d["id"] < 200000 and d["scaling_options"]["0"].get("ilvl", 0) >= 80:
                    continue
                ITEMS[d["id"]] = d


def prepare(request, tag):
    req, out = os.path.join(work, tag + ".req.json"), os.path.join(work, tag + ".json")
    with open(req, "w") as f:
        json.dump(request, f)
    r = subprocess.run([os.path.join(ENGINE, "target/release/forever-engine"), "prepare", "--request", req,
                        "--outfile", out], capture_output=True, cwd=ENGINE)
    if r.returncode != 0:
        return None
    with open(out) as f:
        d = json.load(f)
    os.remove(req)
    os.remove(out)
    return d


def player_of(request):
    return request["raid"]["parties"][0]["players"][0]


def with_items(request, items):
    r = copy.deepcopy(request)
    player_of(r)["equipment"]["items"] = items
    return r


def akey(spell):
    return json.dumps(spell["action_id"], sort_keys=True)


def akeys(spells):
    """A key per spell. Two spells can share an action id (a cast and its hit): the second gets #1."""
    seen, out = {}, []
    for sp in spells:
        k = akey(sp)
        n = seen.get(k, 0)
        seen[k] = n + 1
        out.append(k if n == 0 else "%s#%d" % (k, n))
    return out


def walk_indices(x, fn, count):
    """A copy of an effect with every spell position passed through fn."""
    if isinstance(x, dict):
        out = {}
        for k, v in x.items():
            if k in INDEX_NAMES and isinstance(v, int) and not isinstance(v, bool):
                out[k] = fn(v) if 0 <= v < count else v
            elif k in INDEX_NAMES and isinstance(v, list) and v and all(isinstance(i, int) and not isinstance(i, bool) for i in v):
                out[k] = [fn(i) for i in v] if all(0 <= i < count for i in v) else v
            else:
                out[k] = walk_indices(v, fn, count)
        return out
    if isinstance(x, list):
        return [walk_indices(v, fn, count) for v in x]
    return x


TIMER = re.compile(r'"timer-\d+"')


def normal(effects, spells):
    """Effects in a form that compares equal whatever the spell positions and timer numbers are."""
    keys = akeys(spells)
    return [TIMER.sub('"timer"', json.dumps(walk_indices(e, lambda i: "@" + keys[i], len(keys)), sort_keys=True))
            for e in effects]


def own_timers(x, tag, top=True):
    """Timers are numbered by position, so a bundle's get names of their own. The cooldown that
    on-use items share keeps one name for all of them, so two trinkets still wait on each other."""
    if isinstance(x, dict):
        out = {}
        for k, v in x.items():
            if k == "shared_cd" and isinstance(v, dict) and "timer" in v:
                out[k] = dict(v, timer="gear-shared-%s" % v.get("duration"))
            else:
                out[k] = own_timers(v, tag, False)
        return out
    if isinstance(x, list):
        return [own_timers(v, tag, False) for v in x]
    if isinstance(x, str) and re.match(r"^timer-\d+$", x):
        return "gear-%s-%s" % (tag, x[6:])
    return x


def stat_auras(prepared):
    for e in prepared["effects"]:
        if e["kind"] == "stat_auras":
            return e
    return None


def stat_deltas(before, after):
    """What each stat aura that is only in `after` adds, from the reference's table of combinations."""
    e = stat_auras(after)
    if not e:
        return {}
    old = set((stat_auras(before) or {}).get("auras", []))
    out, offset = {}, 0
    stacks = e.get("stacks") or [0] * len(e["auras"])
    for label, st in zip(e["auras"], stacks):
        width = max(1, st.bit_length()) if st > 0 else 1
        if label not in old:
            none, one = e["combos"][0], e["combos"][1 << offset]
            d = {k: one[k] - none.get(k, 0) for k in one if abs(one[k] - none.get(k, 0)) > 1e-9}
            if d:
                if st > 0:
                    d["per_stack"] = True
                out[label] = d
        offset += width
    return out


def leaf_changes(a, b, path=()):
    """Changed values between two tables, as (path, old, new); two levels deep."""
    out = []
    for k in sorted(set(a) | set(b)):
        x, y = a.get(k), b.get(k)
        if x == y:
            continue
        if isinstance(x, dict) and isinstance(y, dict) and len(path) < 2:
            out += leaf_changes(x, y, path + (k,))
        else:
            out.append((list(path + (k,)), x, y))
    return out


WEAPON_KEYS = {"main_hand", "off_hand", "ranged", "dual_wielding"}


def diff(before, after, std):
    """What `after` has that `before` lacks, written against the standard character's spell list."""
    std_keys = akeys(std["player"]["spells"])
    std_pos = {k: i for i, k in enumerate(std_keys)}
    b_spells, a_spells = before["player"]["spells"], after["player"]["spells"]
    b_keys = dict(zip(akeys(b_spells), b_spells))
    new_spells, local = [], {}
    a_to_out = []
    a_keys = akeys(a_spells)
    for s, k in zip(a_spells, a_keys):
        if k in b_keys:
            a_to_out.append(std_pos.get(k, -1))
        else:
            local[k] = len(new_spells)
            a_to_out.append(LOCAL - len(new_spells))
            new_spells.append(s)
    remap = lambda i: a_to_out[i]
    bundle = {}
    if new_spells:
        bundle["spells"] = [convert.slim_spell(convert.conv(walk_indices(s, remap, len(a_spells)))) for s in new_spells]
    # changes to spells both have
    patches = []
    for s, k in zip(a_spells, a_keys):
        if k in b_keys and k in std_pos and s != b_keys[k]:
            x = convert.slim_spell(convert.conv(b_keys[k]))
            y = convert.slim_spell(convert.conv(s))
            for path, old, new in leaf_changes(x, y):
                if path[-1] in ("related_dot_spell", "timer"):
                    continue
                patches.append({"on": "spell", "spell": std_pos[k], "path": path, "old": old, "new": new})
    for part, where in (("pseudo_stats", "pseudo"),):
        x, y = convert.conv(before["player"].get(part) or {}), convert.conv(after["player"].get(part) or {})
        for path, old, new in leaf_changes(x, y):
            patches.append({"on": where, "path": path, "old": old, "new": new})
    x = {k: v for k, v in convert.conv(before.get("melee") or {}).items() if k not in WEAPON_KEYS}
    y = {k: v for k, v in convert.conv(after.get("melee") or {}).items() if k not in WEAPON_KEYS}
    for k in sorted(set(x) | set(y)):
        if x.get(k) != y.get(k):
            patches.append({"on": "melee", "path": [k], "old": x.get(k), "new": y.get(k)})
    if patches:
        bundle["patches"] = patches
    # auras
    for unit, name in (("player", "auras"), ("target", "target_auras")):
        have = {a["label"] for a in before[unit]["auras"]}
        added = [convert.conv(a) for a in after[unit]["auras"] if a["label"] not in have]
        if added:
            bundle[name] = added
    # effects
    b_norm = normal(before["effects"], b_spells)
    a_norm = normal(after["effects"], a_spells)
    b_set, a_set = set(b_norm), set(a_norm)
    gone_kinds = {}
    for e, n in zip(before["effects"], b_norm):
        if n not in a_set:
            gone_kinds[e["kind"]] = gone_kinds.get(e["kind"], 0) + 1
    added, changed = [], []
    for e, n in zip(after["effects"], a_norm):
        if n in b_set or e["kind"] == "stat_auras":
            continue
        if gone_kinds.get(e["kind"], 0) > 0:
            gone_kinds[e["kind"]] -= 1
            changed.append(e["kind"])
            continue
        e = {k: v for k, v in e.items() if k not in ("gain_log", "expire_log")}
        added.append(convert.conv(walk_indices(e, remap, len(a_spells))))
    if added:
        bundle["effects"] = added
    if changed:
        bundle["changed"] = sorted(set(changed))
    stats = stat_deltas(before, after)
    if stats:
        bundle["stats"] = stats
    have = {json.dumps(c["action_id"], sort_keys=True) for c in before["player"]["major_cooldowns"]}
    mcd = [convert.conv(c) for c in after["player"]["major_cooldowns"]
           if json.dumps(c["action_id"], sort_keys=True) not in have]
    if mcd:
        bundle["cooldowns"] = mcd
    return bundle


def strip_record(before, std):
    """What the standard character owes to its own gear: where it sits, so it can be taken out."""
    b = diff(before, std, std)
    out = {}
    b_set = set(normal(before["effects"], before["player"]["spells"]))
    s_norm = normal(std["effects"], std["player"]["spells"])
    # an effect that only changed (a trigger list that lost a spell) stays
    changed = dict((k, 1) for k in b.get("changed", []))
    drop = []
    for i, (e, n) in enumerate(zip(std["effects"], s_norm)):
        if n in b_set or e["kind"] == "stat_auras" or e["kind"] in changed:
            continue
        drop.append(i + 1)
    out["effects"] = drop
    out["patches"] = b.get("patches", [])
    out["cooldowns"] = [c["action_id"] for c in b.get("cooldowns", [])]
    spells = set(akeys(before["player"]["spells"]))
    out["spells"] = [i for i, k in enumerate(akeys(std["player"]["spells"])) if k not in spells]
    have = {a["label"] for a in before["player"]["auras"]}
    out["auras"] = [a["label"] for a in std["player"]["auras"] if a["label"] not in have]
    return out


def useful(bundle):
    return any(bundle.get(k) for k in ("spells", "patches", "auras", "target_auras", "effects", "stats", "cooldowns"))


RELICS = ("RangedWeaponTypeIdol", "RangedWeaponTypeLibram", "RangedWeaponTypeTotem")


def is_weapon(item):
    return item.get("type") == "ItemTypeWeapon" or (
        item.get("type") == "ItemTypeRanged" and item.get("ranged_weapon_type") not in RELICS)


def plain_weapon(item, other_speed=False):
    """A weapon of the same kind with nothing special about it, to stand in for a standard weapon.
    With other_speed, the one whose speed is furthest from the first choice."""
    same = [o for o in ITEMS.values()
            if o.get("type") == item.get("type") and o.get("weapon_type") == item.get("weapon_type")
            and o.get("hand_type") == item.get("hand_type")
            and o.get("ranged_weapon_type") == item.get("ranged_weapon_type")
            and not o.get("item_effects") and not o.get("set_id") and not o.get("class_allowlist")
            and o.get("weapon_speed")]
    if not same:
        return None
    first = min(same, key=lambda o: o["id"])
    if not other_speed:
        return first
    return max(same, key=lambda o: (abs(o["weapon_speed"] - first["weapon_speed"]), -o["id"]))


def role_of(item):
    if item.get("type") == "ItemTypeWeapon":
        return "off" if item.get("hand_type") == "HandTypeOffHand" else "main"
    if is_weapon(item):
        return "ranged"
    return None


def chance_numbers(x, out):
    if isinstance(x, dict):
        for k, v in sorted(x.items()):
            if k in ("chance", "proc_chance", "trigger_proc_chance") and isinstance(v, (int, float)):
                out.append(v)
            else:
                chance_numbers(v, out)
    elif isinstance(x, list):
        for v in x:
            chance_numbers(v, out)
    return out


class Build:
    def __init__(self, requests, name):
        self.name = name
        self.request = json.load(open(os.path.join(requests, name + ".json")))
        # empty slots are left out: the reference places an item by its kind, not by its place in the list
        self.gear = [e for e in player_of(self.request)["equipment"]["items"] if e and e.get("id")]
        self.std = prepare(self.request, name + "-std")
        # the bare character: plain weapons of the same kinds, nothing else worn. A second bare
        # character has plain weapons of other speeds, to see which chances follow weapon speed.
        self.bare_gear, self.alt_gear, self.roles = [], [], {}
        for entry in self.gear:
            if not entry or "id" not in entry:
                continue   # an empty slot
            item = ITEMS.get(entry["id"], {})
            if is_weapon(item):
                role = "ranged" if item.get("type") == "ItemTypeRanged" else ("off" if "main" in self.roles else "main")
                self.roles[role] = len(self.bare_gear)
                self.bare_gear.append({"id": (plain_weapon(item) or item)["id"]})
                self.alt_gear.append({"id": (plain_weapon(item, True) or item)["id"]})
        self.bare = prepare(with_items(self.request, self.bare_gear), name + "-bare")
        self.alt = prepare(with_items(self.request, self.alt_gear), name + "-alt")
        if not self.bare:
            raise SystemExit("the bare character of %s cannot be prepared" % name)

    def speeds(self):
        m = self.bare.get("melee") or {}
        return {"main": (m.get("main_hand") or {}).get("swing_speed", 0),
                "off": (m.get("off_hand") or {}).get("swing_speed", 0),
                "ranged": (m.get("ranged") or {}).get("swing_speed", 0)}

    def put(self, gear, entries):
        """Gear with pieces put on: a weapon takes the place of the plain one in its hand."""
        gear = list(gear)
        for entry in entries:
            entry = dict(entry)
            role = entry.pop("role", None) or role_of(ITEMS.get(entry.get("id"), {}))
            if "id" not in entry:
                # an enchant alone goes on whatever is in that hand
                entry["id"] = gear[self.roles[role]]["id"]
            if role in self.roles:
                gear[self.roles[role]] = entry
            else:
                gear.append(entry)
        return gear

    def bundle(self, entries, tag, before=None, alt_before=None):
        after = prepare(with_items(self.request, self.put(self.bare_gear, entries)), "%s-%s" % (self.name, tag))
        if not after:
            return None, None
        b = diff(before or self.bare, after, self.std)
        # chances that move with weapon speed are marked, so the fight can use the player's speed
        if b.get("effects") and self.alt and chance_numbers(b["effects"], []):
            # a weapon brings its own speed: only pieces that leave the plain weapons in place are checked
            if not any("id" in e and (e.get("role") or role_of(ITEMS.get(e["id"], {}))) in self.roles
                       for e in entries):
                after2 = prepare(with_items(self.request, self.put(self.alt_gear, entries)), "%s-%s-alt" % (self.name, tag))
                if after2:
                    b2 = diff(alt_before or self.alt, after2, self.std)
                    e1, e2 = b.get("effects", []), b2.get("effects", [])
                    if len(e1) == len(e2):
                        for x, y in zip(e1, e2):
                            if x["kind"] == y["kind"] and chance_numbers(x, []) != chance_numbers(y, []):
                                x["follows_weapon_speed"] = True
        return own_timers(b, tag), after

    def item_bundle(self, item_id):
        if item_id not in ITEMS:
            return None
        return self.bundle([{"id": item_id}], "i%d" % item_id)[0]

    def strip(self):
        return strip_record(self.bare, self.std)


BUILD = None


def one_item(item_id):
    try:
        main, off = BUILD.item_bundle(item_id), None
        item = ITEMS.get(item_id, {})
        # a one-hand weapon acts differently in the off hand (its procs follow that hand's swings)
        if "off" in BUILD.roles and item.get("type") == "ItemTypeWeapon" and item.get("hand_type") == "HandTypeOneHand":
            off = BUILD.bundle([{"id": item_id, "role": "off"}], "o%d" % item_id)[0]
        return item_id, main, off
    except Exception as err:  # one odd item must not stop the run
        return item_id, {"error": str(err)}, None


def allowed(item, cls):
    return not item.get("class_allowlist") or cls in item["class_allowlist"]


def plain_item(kind):
    best = None
    for other in ITEMS.values():
        if (other.get("type") == kind and not other.get("item_effects") and not other.get("set_id")
                and not other.get("class_allowlist")):
            if best is None or other["id"] < best["id"]:
                best = other
    return best


def enchant_bundles(build):
    """Enchants, tried on each weapon the build holds and on a plain piece of the armor they go on."""
    out = {}
    for line in open(os.path.join(ENGINE, "data/enchants.jsonl")):
        en = json.loads(line)
        kind = en.get("type")
        if kind == "ItemTypeWeapon":
            places = [r for r in ("main", "off") if r in build.roles]
        elif kind == "ItemTypeRanged":
            places = ["ranged"] if "ranged" in build.roles else []
        else:
            places = ["other"]
        for place in places:
            if place == "other":
                plain = plain_item(kind)
                if not plain:
                    continue
                host, tag = {"id": plain["id"]}, "h%d" % plain["id"]
                if tag not in build.__dict__.setdefault("hosts", {}):
                    build.hosts[tag] = (build.bundle([host], tag)[1],
                                        prepare(with_items(build.request, build.put(build.alt_gear, [host])), build.name + tag + "alt"))
                before, alt_before = build.hosts[tag]
                if not before:
                    continue
            else:
                host = {"role": place}
                before, alt_before = build.bare, build.alt
            entry = dict(host, enchant=en["effect_id"])
            b, _ = build.bundle([entry], "e%d%s" % (en["effect_id"], place), before=before, alt_before=alt_before)
            if b and useful(b):
                out["%d:%s" % (en["effect_id"], place)] = b
    return out


def set_bundles(build, cls, items):
    """Set bonuses: what the nth piece adds beyond what that piece does by itself."""
    sets = {}
    for item in ITEMS.values():
        if item.get("set_id") and allowed(item, cls) and item.get("type"):
            sets.setdefault(item["set_id"], []).append(item)
    out = {}
    for set_id, members in sorted(sets.items()):
        pieces, seen = [], set()
        for item in sorted(members, key=lambda x: x["id"]):
            g = role_of(item) or item.get("type")
            if g not in seen:
                seen.add(g)
                pieces.append(item)
        record, worn, before = {}, [], build.bare
        for n, item in enumerate(pieces, 1):
            worn.append({"id": item["id"]})
            b, after = build.bundle(worn, "s%d-%d" % (set_id, n), before=before)
            if not after:
                break
            before = after
            if n < 2 or not b:
                continue
            solo = items.get(item["id"]) or {}
            own_auras = {a["label"] for a in solo.get("auras", [])}
            own_kinds = {e["kind"] for e in solo.get("effects", [])}
            if own_auras or own_kinds or solo.get("spells"):
                b["auras"] = [a for a in b.get("auras", []) if a["label"] not in own_auras]
                b["effects"] = [e for e in b.get("effects", []) if e["kind"] not in own_kinds]
                if solo.get("spells"):
                    continue    # too entangled to tell apart; rare
                for k in list(solo.get("stats", {})):
                    b.get("stats", {}).pop(k, None)
            if useful(b):
                record[n] = b
        if record:
            record["items"] = sorted(m["id"] for m in members)
            record["name"] = members[0].get("set_name")
            out[set_id] = record
    return out


def main():
    global BUILD
    import multiprocessing
    requests, name, out = sys.argv[2], sys.argv[3], sys.argv[4]
    load_items()
    BUILD = build = Build(requests, name)
    cls = player_of(build.request)["class"]
    ids = [int(x) for x in sys.argv[5:]]
    full = not ids
    if full:
        ids = sorted(i for i, item in ITEMS.items() if item.get("type") and allowed(item, cls))
    standard, seen = [], set()
    for e in build.gear:
        item = ITEMS.get(e["id"], {})
        role = "other"
        if is_weapon(item):
            role = "ranged" if item.get("type") == "ItemTypeRanged" else ("off" if "main" in seen else "main")
            seen.add(role)
        standard.append(dict(e, role=role))
    result = {"strip": build.strip(), "items": {}, "off_items": {}, "standard": standard,
              "bare_speeds": build.speeds()}
    with multiprocessing.get_context("fork").Pool(int(os.environ.get("JOBS", "4"))) as pool:
        for item_id, bundle, off in pool.imap(one_item, ids, chunksize=50):
            if bundle and useful(bundle):
                result["items"][item_id] = bundle
            if off and useful(off):
                result["off_items"][item_id] = off
    if full or os.environ.get("ENCHANTS"):
        result["enchants"] = enchant_bundles(build)
    if full or os.environ.get("SETS"):
        result["sets"] = set_bundles(build, cls, result["items"])
    raw = os.environ.get("GEAR_RAW")
    if raw:
        os.makedirs(raw, exist_ok=True)
        with open(os.path.join(raw, name + ".json"), "w") as f:
            json.dump(result, f)
    emit(name, result, out)
    print(name, "items", len(result["items"]), "of", len(ids), "enchants", len(result.get("enchants", {})),
          "sets", len(result.get("sets", {})))


# Effects that cannot change damage dealt, and changes that only mirror plain stats: left out.
SKIP_KINDS = {"absorb_on_use", "heal_on_use", "health_regen_aura", "inert_listener", "spell_data_heal_proc",
              "player_movement"}
SKIP_PATCHES = {"reduced_crit_taken_percent"}


def trimmed(bundle):
    b = dict(bundle)
    b.pop("changed", None)
    b.pop("error", None)
    if "effects" in b:
        b["effects"] = [e for e in b["effects"] if e["kind"] not in SKIP_KINDS]
    if "patches" in b:
        # a value that vanished belongs to a spell that went with a change of weapon layout,
        # which the addon handles on its own (it keeps the standard weapons then)
        b["patches"] = [p for p in b["patches"] if p["path"][-1] not in SKIP_PATCHES
                        and not (p["on"] == "spell" and p.get("new") is None and p.get("old") is not None)]
    # an aura or spell nothing in the bundle uses any more is dead weight
    text = json.dumps([b.get("effects"), b.get("stats"), b.get("cooldowns")])
    if "auras" in b:
        b["auras"] = [a for a in b["auras"] if json.dumps(a["label"]) in text]
    if not b.get("effects") and not b.get("cooldowns") and not b.get("stats"):
        b.pop("spells", None)
        b.pop("target_auras", None)
        b.pop("auras", None)
    return {k: v for k, v in b.items() if v}


def emit(name, result, out):
    r = dict(result)
    for part in ("items", "off_items", "enchants"):
        kept = {}
        for k, v in (result.get(part) or {}).items():
            t = trimmed(v)
            if useful(t):
                kept[k if part == "enchants" else int(k)] = t
        r[part] = kept
    sets = {}
    for set_id, record in (result.get("sets") or {}).items():
        rec = {}
        for k, v in record.items():
            if str(k).isdigit():
                t = trimmed(v)
                if useful(t):
                    rec[int(k)] = t
            else:
                rec[k] = v
        if any(isinstance(k, int) for k in rec):
            sets[int(set_id)] = rec
    r["sets"] = sets
    with open(out, "w") as f:
        f.write("-- Generated by tools/gear.py from MythicSim Forever engine data (MIT). Do not edit.\n")
        f.write("local NS = _G.SpecSimNS or select(2, ...)\nNS.Gear = NS.Gear or {}\n")
        f.write("NS.Gear[%s] = function() return %s end\n" % (json.dumps(name), lua_table(r)))
    return r


def lua_table(x):
    """convert.lua, but whole-number keys stay numbers."""
    if isinstance(x, dict):
        parts = []
        for k, v in sorted(x.items(), key=lambda kv: (isinstance(kv[0], str), kv[0])):
            if isinstance(k, int):
                key = "[%d]" % k
            else:
                key = k if convert.IDENT.match(k) and k not in convert.KEYWORDS else "[" + json.dumps(k) + "]"
            parts.append(key + "=" + lua_table(v))
        return "{" + ",".join(parts) + "}"
    if isinstance(x, list):
        return "{" + ",".join(lua_table(v) for v in x) + "}"
    return convert.lua(x)


if __name__ == "__main__":
    if sys.argv[1] == "--emit":   # --emit <raw folder> <build> <out.lua>
        emit(sys.argv[3], json.load(open(os.path.join(sys.argv[2], sys.argv[3] + ".json"))), sys.argv[4])
    else:
        main()
