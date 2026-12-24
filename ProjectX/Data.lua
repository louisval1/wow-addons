-- Project X: heroes, abilities, gear, monsters and the road of one run.
-- Abilities only change a fight through the Engine helpers, so the game and
-- the tests share the same rules.
local ADDON, ns = ...
local D = {}
ns.Data = D

D.SCHOOLS = {
    phys = {name = "Physical", stat = "armor", color = {0.93, 0.84, 0.68}},
    fire = {name = "Fire", stat = "fire", color = {1, 0.46, 0.2}},
    frost = {name = "Frost", stat = "frost", color = {0.45, 0.8, 1}},
    nature = {name = "Nature", stat = "nature", color = {0.5, 0.88, 0.3}},
    shadow = {name = "Shadow", stat = "shadow", color = {0.75, 0.48, 1}},
}
D.RESISTS = {"fire", "frost", "nature", "shadow"}
D.STAT_NAMES = {power = "Power", armor = "Armor", health = "Health", fire = "Fire Resistance", frost = "Frost Resistance",
    nature = "Nature Resistance", shadow = "Shadow Resistance"}

D.HERO_ORDER = {"krugga", "selwyn", "tazji"}
D.HEROES = {
    krugga = {name = "Krugga", title = "Orc Warrior", hp = 72,
        help = "Tough and direct. Cracks armor so every later hit lands harder, and turns Guard into damage.",
        deck = {"swing", "swing", "swing", "swing", "brace", "brace", "brace", "brace", "crack", "roar"},
        pool = {"whirl", "skull", "bash", "rend", "unbroken", "blood", "last", "quake"}, weapons = {"axe", "maul"}},
    selwyn = {name = "Selwyn", title = "Human Mage", hp = 70,
        help = "Fire burns monsters down over time. Frost chills them: at 3 Chill they freeze and lose a turn.",
        deck = {"firebolt", "firebolt", "firebolt", "firebolt", "barrier", "barrier", "barrier", "barrier", "shard", "ignite"},
        pool = {"blizzard", "lance", "insight", "wave", "shatter", "mirror", "kindle", "meteor"}, weapons = {"staff", "orb"}},
    tazji = {name = "Tazji", title = "Troll Rogue", hp = 64,
        help = "Cheap, quick abilities. Poison works while Tazji dodges, and finishers reward long combos.",
        deck = {"stab", "stab", "stab", "stab", "slip", "slip", "slip", "slip", "venom", "knife"},
        pool = {"fan", "twin", "step", "ambush", "finish", "cloud", "smoke", "thousand"}, weapons = {"daggers", "claws"}},
}

-- v holds the numbers for rank 1, 2 and 3. In the text {1} is the first
-- number as it is, {d1} the same number as damage, with Power added.
D.MAX_RANK = 3
D.CARDS = {
    -- Krugga
    swing = {name = "Heavy Swing", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6}, {9}, {12}},
        text = "Deal {d1} damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    brace = {name = "Brace", cost = 1, anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    crack = {name = "Crack Armor", cost = 1, aim = true, school = "phys", anim = "attack", v = {{4, 2}, {6, 3}, {8, 4}},
        text = "Deal {d1} damage. Every later hit on it does {2} more.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Sunder(b, t, v[2]) end},
    roar = {name = "Battle Roar", cost = 1, anim = "cast", once = true, v = {{2}, {3}, {4}},
        text = "Gain {1} Power for this fight.", play = function(E, b, v) E.Power(b, v[1]) end},
    whirl = {name = "Whirling Axe", cost = 1, school = "phys", anim = "attack", v = {{4}, {6}, {9}},
        text = "Deal {d1} damage to all enemies.", play = function(E, b, v) E.HitAll(b, v[1], "phys") end},
    skull = {name = "Skullsplitter", cost = 2, aim = true, school = "phys", anim = "attack", v = {{15}, {21}, {28}},
        text = "Deal {d1} damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    bash = {name = "Shield Bash", cost = 1, aim = true, school = "phys", anim = "attack", v = {{0}, {4}, {8}},
        text = "Deal {d1} damage, plus your Guard.", play = function(E, b, v, t) E.Hit(b, t, v[1] + b.h.guard, "phys") end},
    rend = {name = "Rend", cost = 1, aim = true, school = "phys", anim = "attack", v = {{3, 4}, {4, 6}, {6, 8}},
        text = "Deal {d1} damage and apply {2} Bleed.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Dot(b, t, "bleed", v[2]) end},
    unbroken = {name = "Unbroken", cost = 2, anim = "cast", v = {{14}, {19}, {25}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    blood = {name = "Blood Price", cost = 0, anim = "cast", v = {{4}, {3}, {1}},
        text = "Lose {1} health. Gain 2 Energy.", play = function(E, b, v) E.Pay(b, v[1]); E.Energy(b, 2) end},
    last = {name = "Last Stand", cost = 1, aim = true, school = "phys", anim = "attack", v = {{7}, {10}, {14}},
        text = "Deal {d1} damage. Double while below half health.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys", b.h.hp * 2 < b.h.max and 2 or 1) end},
    quake = {name = "Earthbreaker", cost = 3, school = "phys", anim = "attack", once = true, v = {{16}, {23}, {31}},
        text = "Deal {d1} damage to all enemies and stun them.",
        play = function(E, b, v) E.HitAll(b, v[1], "phys"); for i in ipairs(b.e) do E.Stun(b, i) end end},
    -- Selwyn
    firebolt = {name = "Firebolt", cost = 1, aim = true, school = "fire", anim = "cast", v = {{6}, {9}, {12}},
        text = "Deal {d1} Fire damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "fire") end},
    barrier = {name = "Ice Barrier", cost = 1, anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    shard = {name = "Frost Shard", cost = 1, aim = true, school = "frost", anim = "cast", v = {{4}, {7}, {10}},
        text = "Deal {d1} Frost damage and apply 1 Chill.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "frost"); E.Chill(b, t, 1) end},
    ignite = {name = "Ignite", cost = 1, aim = true, school = "fire", anim = "cast", v = {{4}, {6}, {8}},
        text = "Apply {1} Burn.", play = function(E, b, v, t) E.Dot(b, t, "burn", v[1]) end},
    blizzard = {name = "Blizzard", cost = 2, school = "frost", anim = "cast", v = {{7}, {10}, {14}},
        text = "Deal {d1} Frost damage and 1 Chill to all enemies.",
        play = function(E, b, v) E.HitAll(b, v[1], "frost"); for i in ipairs(b.e) do E.Chill(b, i, 1) end end},
    lance = {name = "Pyre Lance", cost = 2, aim = true, school = "fire", anim = "cast", v = {{15}, {21}, {28}},
        text = "Deal {d1} Fire damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "fire") end},
    insight = {name = "Rune Insight", cost = 1, anim = "cast", v = {{3}, {4}, {5}},
        text = "Draw {1} cards.", play = function(E, b, v) E.Draw(b, v[1]) end},
    wave = {name = "Flame Wave", cost = 1, school = "fire", anim = "cast", v = {{4}, {6}, {9}},
        text = "Deal {d1} Fire damage to all enemies.", play = function(E, b, v) E.HitAll(b, v[1], "fire") end},
    shatter = {name = "Shatter", cost = 1, aim = true, school = "frost", anim = "cast", v = {{7}, {10}, {13}},
        text = "Deal {d1} Frost damage. Double if it is Chilled or stunned.",
        play = function(E, b, v, t) local e = b.e[t]; E.Hit(b, t, v[1], "frost", (e.chill > 0 or e.stun) and 2 or 1) end},
    mirror = {name = "Mirror Ward", cost = 2, anim = "cast", once = true, v = {{12, 2}, {16, 3}, {21, 4}},
        text = "Gain {1} Guard. This fight, +{2} Armor and resistances.",
        play = function(E, b, v) E.Guard(b, v[1]); E.Toughen(b, v[2]) end},
    kindle = {name = "Kindle", cost = 1, aim = true, school = "fire", anim = "cast", v = {{2}, {5}, {9}},
        text = "Apply {1} Burn, then double its Burn.",
        play = function(E, b, v, t) E.Dot(b, t, "burn", v[1]); E.Dot(b, t, "burn", b.e[t].burn, true) end},
    meteor = {name = "Meteor", cost = 3, school = "fire", anim = "cast", once = true, v = {{22}, {31}, {42}},
        text = "Deal {d1} Fire damage to all enemies.", play = function(E, b, v) E.HitAll(b, v[1], "fire") end},
    -- Tazji
    stab = {name = "Quick Stab", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6}, {9}, {12}},
        text = "Deal {d1} damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    slip = {name = "Slip Away", cost = 1, anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    venom = {name = "Venom Blade", cost = 1, aim = true, school = "nature", anim = "attack", v = {{3, 3}, {4, 5}, {6, 7}},
        text = "Deal {d1} Nature damage and apply {2} Poison.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "nature"); E.Dot(b, t, "poison", v[2]) end},
    knife = {name = "Thrown Knife", cost = 0, aim = true, school = "phys", anim = "attack", v = {{3}, {5}, {8}},
        text = "Deal {d1} damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    fan = {name = "Fan of Blades", cost = 1, school = "phys", anim = "attack", v = {{3}, {5}, {8}},
        text = "Deal {d1} damage to all enemies. Draw 1 card.",
        play = function(E, b, v) E.HitAll(b, v[1], "phys"); E.Draw(b, 1) end},
    twin = {name = "Twin Daggers", cost = 1, aim = true, school = "phys", anim = "attack", v = {{4}, {5}, {7}},
        text = "Deal {d1} damage twice.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Hit(b, t, v[1], "phys") end},
    step = {name = "Shadow Step", cost = 1, anim = "cast", v = {{4}, {6}, {9}},
        text = "Gain {1} Guard. Draw 2 cards.", play = function(E, b, v) E.Guard(b, v[1]); E.Draw(b, 2) end},
    ambush = {name = "Ambush", cost = 2, aim = true, school = "shadow", anim = "attack", v = {{11}, {15}, {20}},
        text = "Deal {d1} Shadow damage. Double if it is your first ability this turn.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "shadow", b.played == 1 and 2 or 1) end},
    finish = {name = "Finisher", cost = 1, aim = true, school = "phys", anim = "attack", v = {{4, 3}, {5, 4}, {6, 6}},
        text = "Deal {d1} damage, plus {2} for each ability played before it this turn.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + v[2] * (b.played - 1), "phys") end},
    cloud = {name = "Toxic Cloud", cost = 2, school = "nature", anim = "cast", v = {{5}, {7}, {10}},
        text = "Apply {1} Poison to all enemies.", play = function(E, b, v) for i in ipairs(b.e) do E.Dot(b, i, "poison", v[1]) end end},
    smoke = {name = "Smoke Bomb", cost = 1, anim = "cast", v = {{1, 3}, {2, 4}, {2, 9}},
        text = "Gain {2} Guard. Weaken all enemies. Turns: {1}.",
        play = function(E, b, v) E.Guard(b, v[2]); for i in ipairs(b.e) do E.Weaken(b, i, v[1]) end end},
    thousand = {name = "Hundred Cuts", cost = 3, aim = true, school = "phys", anim = "attack", once = true, v = {{4}, {6}, {8}},
        text = "Deal {d1} damage five times.", play = function(E, b, v, t) for _ = 1, 5 do E.Hit(b, t, v[1], "phys") end end},
}
for _, id in ipairs(D.HERO_ORDER) do
    for _, l in ipairs({D.HEROES[id].deck, D.HEROES[id].pool}) do for _, c in ipairs(l) do D.CARDS[c].hero = id end end
end

---------------------------------------------------------------------------
-- Gear. s = stats for the four qualities, up = what one forging adds.
---------------------------------------------------------------------------
D.QUALITY = {
    {name = "Common", word = "Worn", color = {0.9, 0.9, 0.9}},
    {name = "Uncommon", word = "Sturdy", color = {0.12, 1, 0}},
    {name = "Rare", word = "Veteran's", color = {0.25, 0.6, 1}},
    {name = "Epic", word = "Warlord's", color = {0.72, 0.35, 1}},
}
D.SLOTS = {"weapon", "helm", "chest", "boots", "trinket"}
D.SLOT_NAMES = {weapon = "Weapon", helm = "Helm", chest = "Chest", boots = "Boots", trinket = "Trinket"}
D.MAX_FORGE = 3
D.ITEMS = {
    axe = {slot = "weapon", name = "Broadaxe", s = {power = {1, 2, 3, 5}}, up = {power = 1}},
    maul = {slot = "weapon", name = "Spiked Maul", s = {power = {1, 1, 2, 3}, health = {2, 6, 10, 16}}, up = {power = 1, health = 2}},
    staff = {slot = "weapon", name = "Rimestaff", s = {power = {1, 2, 3, 5}}, up = {power = 1}},
    orb = {slot = "weapon", name = "Cinder Orb", s = {power = {1, 1, 2, 3}, health = {2, 6, 10, 16}}, up = {power = 1, health = 2}},
    daggers = {slot = "weapon", name = "Curved Daggers", s = {power = {1, 2, 3, 5}}, up = {power = 1}},
    claws = {slot = "weapon", name = "Iron Claws", s = {power = {1, 1, 2, 3}, health = {2, 6, 10, 16}}, up = {power = 1, health = 2}},
    helm_fire = {slot = "helm", name = "Dragonscale Helm", s = {health = {4, 7, 10, 14}, fire = {1, 2, 3, 5}}, up = {health = 2, fire = 1}},
    helm_frost = {slot = "helm", name = "Winterfur Hood", s = {health = {4, 7, 10, 14}, frost = {1, 2, 3, 5}}, up = {health = 2, frost = 1}},
    helm_nature = {slot = "helm", name = "Thornbone Mask", s = {health = {4, 7, 10, 14}, nature = {1, 2, 3, 5}}, up = {health = 2, nature = 1}},
    helm_shadow = {slot = "helm", name = "Duskhorn Helm", s = {health = {4, 7, 10, 14}, shadow = {1, 2, 3, 5}}, up = {health = 2, shadow = 1}},
    chest_fire = {slot = "chest", name = "Dragonscale Chestplate", s = {armor = {1, 2, 3, 4}, fire = {1, 2, 3, 4}}, up = {armor = 1, fire = 1}},
    chest_frost = {slot = "chest", name = "Winterfur Chestplate", s = {armor = {1, 2, 3, 4}, frost = {1, 2, 3, 4}}, up = {armor = 1, frost = 1}},
    chest_nature = {slot = "chest", name = "Thornbark Jerkin", s = {armor = {1, 2, 3, 4}, nature = {1, 2, 3, 4}}, up = {armor = 1, nature = 1}},
    chest_shadow = {slot = "chest", name = "Duskspike Chestplate", s = {armor = {1, 2, 3, 4}, shadow = {1, 2, 3, 4}}, up = {armor = 1, shadow = 1}},
    boots_iron = {slot = "boots", name = "Iron Boots", s = {armor = {1, 2, 3, 4}}, up = {armor = 1}},
    boots_frost = {slot = "boots", name = "Winterfur Boots", s = {armor = {0, 1, 1, 2}, frost = {2, 2, 4, 5}}, up = {armor = 1, frost = 1}},
    boots_nature = {slot = "boots", name = "Snakeskin Boots", s = {armor = {0, 1, 1, 2}, nature = {2, 2, 4, 5}}, up = {armor = 1, nature = 1}},
    boots_shadow = {slot = "boots", name = "Duskwrap Boots", s = {armor = {0, 1, 1, 2}, shadow = {2, 2, 4, 5}}, up = {armor = 1, shadow = 1}},
    fang = {slot = "trinket", name = "Wolf Fang", s = {fang = {2, 4, 6, 9}}, up = {fang = 2}, text = "Your first damage ability each turn hits for {fang} more."},
    heart = {slot = "trinket", name = "Stone Heart", s = {heart = {5, 8, 12, 17}}, up = {heart = 3}, text = "Start each fight with {heart} Guard."},
    drum = {slot = "trinket", name = "War Drum", s = {drum = {1, 1, 2, 2}, health = {0, 5, 5, 12}}, up = {health = 4}, text = "Start each fight with {drum} extra Energy."},
    tooth = {slot = "trinket", name = "Blood Tooth", s = {tooth = {2, 3, 4, 6}}, up = {tooth = 1}, text = "Heal {tooth} whenever an enemy dies."},
    thorn = {slot = "trinket", name = "Thorn Ring", s = {thorn = {2, 3, 4, 6}}, up = {thorn = 1}, text = "Enemies that hit you take {thorn} damage."},
    feather = {slot = "trinket", name = "Crow Feather", s = {feather = {1, 1, 2, 3}}, up = {feather = 1}, text = "Your Burn, Bleed and Poison are {feather} stronger."},
}
D.ITEM_ORDER = {"axe", "maul", "staff", "orb", "daggers", "claws", "helm_fire", "helm_frost", "helm_nature", "helm_shadow", "chest_fire", "chest_frost",
    "chest_nature", "chest_shadow", "boots_iron", "boots_frost", "boots_nature", "boots_shadow", "fang", "heart", "drum", "tooth", "thorn", "feather"}

---------------------------------------------------------------------------
-- Monsters. They repeat their moves in order, starting anywhere.
-- weak takes half as much again from that school, tough a third less.
---------------------------------------------------------------------------
D.FOES = {
    gnoll = {name = "Gnoll Raider", hp = 23, weak = "fire", moves = {
        {name = "Bone Knife", n = 8, school = "phys"}, {name = "Frenzy", n = 4, times = 2, school = "phys"}, {name = "Howl", buff = 2}}},
    spinner = {name = "Venom Spinner", hp = 40, weak = "fire", tough = "nature", moves = {
        {name = "Venom Spit", n = 6, school = "nature", poison = 3}, {name = "Bite", n = 11, school = "nature"}, {name = "Harden", guard = 9}}},
    goblin = {name = "Goblin Bomber", hp = 19, weak = "shadow", tough = "fire", moves = {
        {name = "Light Fuse", wait = true}, {name = "Big Bomb", n = 15, school = "fire"}, {name = "Firecracker", n = 6, school = "fire"}}},
    wight = {name = "Frozen Wight", hp = 38, weak = "fire", tough = "frost", moves = {
        {name = "Rime Blade", n = 10, school = "frost"}, {name = "Numbing Cold", n = 5, school = "frost", weaken = 2}, {name = "Ice Shell", guard = 10}}},
    hexer = {name = "Hollow Hexer", hp = 30, weak = "phys", tough = "shadow", moves = {
        {name = "Shadow Lash", n = 11, school = "shadow"}, {name = "Dark Blessing", buffall = 2}, {name = "Hex", n = 5, school = "shadow", weaken = 2}}},
    golem = {name = "Iron Golem", hp = 76, elite = true, weak = "frost", tough = "phys", moves = {
        {name = "Hammer Fist", n = 15, school = "phys"}, {name = "Plate Up", guard = 14, buff = 1}, {name = "Steam Blast", n = 11, school = "fire"}}},
    ogre = {name = "Ogre Crusher", hp = 88, elite = true, weak = "nature", moves = {
        {name = "Slam", n = 13, school = "phys"}, {name = "Pound", n = 6, times = 3, school = "phys"}, {name = "Bellow", buff = 3}}},
    skarn = {name = "Skarn Twinskull", hp = 128, boss = true, weak = "nature", tough = "frost", moves = {
        {name = "Cleaver", n = 14, school = "phys"}, {name = "Frost Totem", n = 11, school = "frost", weaken = 1},
        {name = "Argue", guard = 12, buff = 2}, {name = "Double Chop", n = 8, times = 2, school = "phys"}}},
    wyrm = {name = "Vornaxis, the Iron Wyrm", short = "Vornaxis", hp = 245, boss = true, weak = "frost", tough = "fire", moves = {
        {name = "Rend", n = 7, times = 2, school = "phys"}, {name = "Black Flame", n = 14, school = "fire"}, {name = "Iron Scales", guard = 16, buff = 1},
        {name = "Deep Breath", wait = true}, {name = "Cataclysm", n = 26, school = "fire"}, {name = "Dread Roar", n = 10, school = "shadow", weaken = 2}}},
}

D.STEPS = 10
D.PLACES = {"Red Canyon", "Red Canyon", "Red Canyon", "Red Canyon", "Skarn's Gate", "Iron Keep", "Iron Keep", "Iron Keep", "Iron Keep", "The Shattered Summit"}
D.GROUPS = {
    {{"gnoll", "gnoll"}, {"spinner"}, {"goblin", "gnoll"}, {"goblin", "goblin"}},
    {{"wight", "hexer"}, {"goblin", "hexer"}, {"wight", "goblin"}, {"spinner", "hexer"}, {"gnoll", "gnoll", "goblin"},
        {"wight", "wight"}, {"gnoll", "hexer", "gnoll"}, {"spinner", "goblin"}},
}
D.ELITES = {"golem", "ogre"}
D.BOSSES = {[5] = "skarn", [10] = "wyrm"}

---------------------------------------------------------------------------
-- Chance meetings on the road. Each choice does its work on the run through
-- the Engine and returns what happened. can = when it may be picked.
---------------------------------------------------------------------------
D.EVENTS = {
    statue = {icon = "guard", name = "The Toppled Colossus", text = "A stone giant lies face down across the road. Two red gems still burn in its eyes, and rainwater has pooled in its open hand.", options = {
        {"Pry out the gems", "Lose 8 health. Gain 45 gold.", function(E, run) E.Harm(run, 8); run.gold = run.gold + 45; return "The stone bites back, but the gems are yours. +45 gold." end},
        {"Drink from the hand", "Heal a quarter of your health.", function(E, run) return "The water is cold and clean. You heal " .. E.Mend(run, 0.25) .. " health." end}}},
    forge = {icon = "forge", name = "The Cold Forge", text = "Someone left this smithy in a hurry. The coals are still warm under the ash, and good tools hang on the wall.", options = {
        {"Work the coals", "Forge one piece you are wearing, for free.", function(E, run) return "Sparks fly. You now wear " .. E.FreeForge(run) .. "." end, can = function(E, run) return E.CanFreeForge(run) end},
        {"Sell the tools", "Gain 30 gold.", function(E, run) run.gold = run.gold + 30; return "A passing trader pays 30 gold for the lot." end}}},
    soldier = {icon = "phys", name = "The Old Soldier", text = "A grey veteran sits by a small fire and looks you over. \"You hold that weapon wrong,\" the stranger says. \"Come here.\"", options = {
        {"Spar", "Lose 7 health. One ability gains a rank.", function(E, run) E.Harm(run, 7); return "Bruised and wiser. " .. E.FreeTrain(run) end, can = function(E, run) return E.CanFreeTrain(run) end},
        {"Swap stories", "Learn a new ability.", function(E, run) return "One story is worth remembering. You learn " .. E.FreeLearn(run) .. "." end},
        {"Share the meal", "Heal 15% of your health.", function(E, run) return "Plain stew, good company. You heal " .. E.Mend(run, 0.15) .. " health." end}}},
    chest = {icon = "gold", name = "The Chained Chest", text = "A heavy chest hangs from a dead tree by four chains. Something inside is scratching at the lid.", options = {
        {"Break it open", "Lose 14 health. Gain a Rare piece of gear.", function(E, run) E.Harm(run, 14); return "Claws, teeth, then silence. You take " .. E.FreeItem(run, 3) .. "." end},
        {"Shake it", "Gain an Uncommon piece of gear.", function(E, run) return "Something falls out through a crack: " .. E.FreeItem(run, 2) .. "." end}}},
    dice = {face = "face_goblin", name = "Three Goblins, Two Dice", text = "Three goblins are playing dice on a barrel lid. They make room for you before you have said a word.", options = {
        {"Play a round", "Stake 30 gold. Even odds to win 80.", function(E, run)
            run.gold = run.gold - 30
            if E.Rand(run, 2) == 1 then run.gold = run.gold + 80; return "Double sixes! You walk off with 80 gold before they can count." end
            return "The dice were never going to like you. Your 30 gold is gone."
        end, can = function(E, run) return run.gold >= 30 end},
        {"Watch their hands", "Gain 18 gold.", function(E, run) run.gold = run.gold + 18; return "You spot the loaded die. They pay you 18 gold to keep quiet." end}}},
    stone = {icon = "shadow", name = "The Whispering Stone", text = "A black stone stands alone on the plain. It knows your name, and it offers a trade.", options = {
        {"Give it a memory", "Forget one of your basic attacks. Heal 15% of your health.", function(E, run) return "You can't recall what you gave. You forget one " .. E.FreeForget(run) .. " and heal " .. E.Mend(run, 0.15) .. " health." end,
            can = function(E, run) return #run.deck > 7 and run.deck[1] == D.HEROES[run.hero].deck[1] end},
        {"Listen", "Lose 9 health. One ability gains a rank.", function(E, run) E.Harm(run, 9); return "It hurts to hear. " .. E.FreeTrain(run) end, can = function(E, run) return E.CanFreeTrain(run) end},
        {"Walk on", "Gain nothing, lose nothing.", function() return "The whispering fades behind you." end}}},
    courier = {icon = "health", name = "The Lost Courier", text = "A courier sits in the ditch with a twisted ankle and a sealed satchel. The next camp is an hour away, uphill.", options = {
        {"Carry the courier", "Lose 6 health. Gain 25 gold and a piece of gear.", function(E, run) E.Harm(run, 6); run.gold = run.gold + 25; return "At the camp you are paid 25 gold and given " .. E.FreeItem(run, 1) .. "." end},
        {"Deliver the satchel", "Gain 28 gold.", function(E, run) run.gold = run.gold + 28; return "The letter was a love poem. You are paid 28 gold." end}}},
}
D.EVENT_ORDER = {"statue", "forge", "soldier", "chest", "dice", "stone", "courier"}

---------------------------------------------------------------------------
-- Before the first stop the hero picks one of three of these.
---------------------------------------------------------------------------
D.START = {name = "Before You Set Out", icon = "train", text = "The road to the Shattered Summit is long. You have time to prepare for one thing only."}
D.BOONS = {
    purse = {"Empty the war chest", "Gain 55 gold.", function(E, run) run.gold = run.gold + 55; return "You leave with a heavy purse. +55 gold." end},
    drill = {"Drill until dawn", "Your basic attack starts at Rank 2.", function(E, run) local id = D.HEROES[run.hero].deck[1]; run.ranks[id] = 2; return D.CARDS[id].name .. " is now Rank 2." end},
    books = {"Read the old books", "Learn two new abilities.", function(E, run) return "Two pages stay with you: " .. E.FreeLearn(run) .. " and " .. E.FreeLearn(run) .. "." end},
    keepsake = {"Take a keepsake", "Gain an Uncommon trinket.", function(E, run) return "You hang it from your belt: " .. E.FreeItem(run, 2, "trinket") .. "." end},
    feast = {"Eat like a giant", "+10 Health for this run.", function(E, run) E.Extra(run, "health", 10); return "You can barely stand, but nothing will knock you over. +10 Health." end},
    light = {"Travel light", "Forget one basic attack and one basic Guard ability.", function(E, run)
        local d = D.HEROES[run.hero].deck
        E.Drop(run, d[1]); E.Drop(run, d[5])
        return "Less to carry, less to think about. You forget one " .. D.CARDS[d[1]].name .. " and one " .. D.CARDS[d[5]].name .. "."
    end},
    smith = {"Call in a favor", "Forge your weapon and boots once.", function(E, run) return "The smith owed you. You now wear " .. E.FreeForge(run) .. " and " .. E.FreeForge(run) .. "." end},
    pact = {"Sign the blood pact", "+2 Power for this run, but 10 less Health.", function(E, run) E.Extra(run, "power", 2); E.Extra(run, "health", -10); return "The ink is red and the pen was sharp. +2 Power, -10 Health." end},
}
D.BOON_ORDER = {"purse", "drill", "books", "keepsake", "feast", "light", "smith", "pact"}

---------------------------------------------------------------------------
-- What sets one champion apart from the next.
---------------------------------------------------------------------------
D.TRAITS = {
    plated = {name = "Plated", text = "Gains Guard every turn.", tint = {0.8, 0.88, 1}},
    furious = {name = "Furious", text = "Hits for 1 more every turn.", tint = {1, 0.74, 0.7}},
    barbed = {name = "Barbed", text = "You lose 1 health each time you hit it.", tint = {0.95, 0.9, 0.66}},
    leeching = {name = "Leeching", text = "Heals for half the damage it deals.", tint = {0.9, 0.72, 1}},
    hulking = {name = "Hulking", text = "Has a fifth more health.", tint = {0.78, 1, 0.76}},
}
D.TRAIT_ORDER = {"plated", "furious", "barbed", "leeching", "hulking"}

-- Each War Rank adds its line to all those before it.
D.WAR = {"Champions always have a trait.", "Bosses have a trait too.", "Resting heals a third less.", "You no longer heal on the way to a boss.", "One monster in every fight has a trait."}
