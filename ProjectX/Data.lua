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

D.HERO_ORDER = {"krugga", "selwyn", "tazji", "orrun", "maelis"}
D.FIRST_HEROES = 3 -- these share the first sheets of card pictures; later heroes each have their own
D.HEROES = {
    krugga = {name = "Krugga", title = "Orc Warrior", hp = 72,
        help = "Tough and direct. Cracks armor so every later hit lands harder, and turns Guard into damage.",
        deck = {"swing", "swing", "swing", "brace", "brace", "brace", "crack", "roar"},
        pool = {"whirl", "skull", "bash", "rend", "unbroken", "blood", "last", "quake"},
        more = {"spikes", "cleave", "wall", "lust", "headsman", "charge", "allout", "digin", "stomp", "wind", "momentum", "dare"}, actions = {"blow", "iron"}, weapons = {"axe", "maul"}},
    selwyn = {name = "Selwyn", title = "Human Mage", hp = 70,
        help = "Fire burns monsters down over time. Frost chills them: at 3 Chill they freeze and lose a turn.",
        deck = {"firebolt", "firebolt", "firebolt", "barrier", "barrier", "barrier", "shard", "ignite"},
        pool = {"blizzard", "lance", "insight", "wave", "shatter", "mirror", "kindle", "meteor"},
        more = {"echo", "spark", "sparks", "frostarmor", "living", "combust", "icicles", "icestorm", "snap", "stored", "phoenix", "runes"}, actions = {"inferno", "freeze"}, weapons = {"staff", "orb"}},
    tazji = {name = "Tazji", title = "Troll Rogue", hp = 64,
        help = "Cheap, quick abilities. Poison works while Tazji dodges, and finishers reward long combos.",
        deck = {"stab", "stab", "stab", "slip", "slip", "slip", "venom", "knife"},
        pool = {"fan", "twin", "step", "ambush", "finish", "cloud", "smoke", "thousand"},
        more = {"vanish", "hidden", "sleeves", "coat", "rot", "flurry", "pocket", "quick", "patient", "hamstring", "dance", "heart"}, actions = {"storm", "shade"}, weapons = {"daggers", "claws"}},
    orrun = {name = "Orrun", title = "Storm Caller", hp = 76,
        help = "Plants totems that work every turn for the whole fight, and calls lightning down on many enemies at once.",
        deck = {"mace", "mace", "mace", "ward", "ward", "ward", "bolt", "ember"},
        pool = {"chain", "stone", "spring", "clap", "shock", "drum", "overload", "lava"},
        more = {"rain", "stormt", "rock", "fury", "static", "frost", "rift", "pack", "wolf", "rush", "thorn", "eye"}, actions = {"tempest", "drums"}, weapons = {"totem", "sticks"}},
    maelis = {name = "Maelis", title = "Owl Archer", hp = 64, epic = true, unlock = "Win a run with two different heroes.",
        help = "Marks her prey so every arrow lands harder, bleeds it from afar, and her owl hunts beside her.",
        deck = {"shot", "shot", "shot", "side", "side", "side", "mark", "owl"},
        pool = {"opening", "volley", "barbed", "firearrow", "tumble", "screech", "pin", "arrows"},
        more = {"nocked", "night", "keen", "double", "kill", "camo", "quiver", "arrow", "rico", "snare", "steady", "cloak"}, actions = {"dive", "hail"}, weapons = {"longbow", "recurve"}},
}

-- v holds the numbers for rank 1, 2 and 3. In the text {1} is the first
-- number as it is, {d1} the same number as damage, with Power added.
D.MAX_RANK = 3
-- A living enemy picked by chance, other than the one at `but`.
local function other(E, b, but)
    local t = {}
    for i, e in ipairs(b.e) do if e.hp > 0 and i ~= but then t[#t + 1] = i end end
    return t[1] and t[E.Rand(b, #t)]
end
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
    barrier = {name = "Ice Barrier", cost = 1, anim = "cast", v = {{7}, {10}, {13}},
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
        text = "Deal {d1} Shadow damage. Double as your first ability this turn.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "shadow", b.played == 1 and 2 or 1) end},
    finish = {name = "Finisher", cost = 1, aim = true, school = "phys", anim = "attack", v = {{4, 3}, {5, 4}, {6, 6}},
        text = "Deal {d1} damage, {2} more per ability used before it this turn.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + v[2] * (b.played - 1), "phys") end},
    cloud = {name = "Toxic Cloud", cost = 2, school = "nature", anim = "cast", v = {{5}, {7}, {10}},
        text = "Apply {1} Poison to all enemies.", play = function(E, b, v) for i in ipairs(b.e) do E.Dot(b, i, "poison", v[1]) end end},
    smoke = {name = "Smoke Bomb", cost = 1, anim = "cast", v = {{1, 3}, {2, 4}, {2, 9}},
        text = "Gain {2} Guard. Weaken all enemies. Turns: {1}.",
        play = function(E, b, v) E.Guard(b, v[2]); for i in ipairs(b.e) do E.Weaken(b, i, v[1]) end end},
    thousand = {name = "Hundred Cuts", cost = 3, aim = true, school = "phys", anim = "attack", once = true, v = {{4}, {6}, {8}},
        text = "Deal {d1} damage five times.", play = function(E, b, v, t) for _ = 1, 5 do E.Hit(b, t, v[1], "phys") end end},

    -- The second dozen of each hero. More rules a card can have:
    --   x      spends all Energy; play gets how much that was
    --   hold   stays in the hand between turns
    --   last   stays in play for the fight: turn, hurt, land and used run when a
    --          turn starts, a monster hits the hero, the hero hits, an ability is used
    --   token  made during a fight, never part of the deck
    --   action a special move of the hero, on its own button
    -- Krugga
    spikes = {name = "Spiked Guard", cost = 1, anim = "cast", v = {{5, 4}, {7, 6}, {10, 9}},
        text = "Gain {1} Guard. This turn, each hit on you deals {2} damage back.",
        play = function(E, b, v) E.Guard(b, v[1]); E.Spikes(b, v[2]) end},
    cleave = {name = "Reckless Cleave", cost = 1, aim = true, school = "phys", anim = "attack", v = {{10}, {14}, {19}},
        text = "Deal {d1} damage. Lose 2 health.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Pay(b, 2) end},
    wall = {name = "Shield Wall", cost = 2, anim = "cast", last = true, v = {{4}, {6}, {9}},
        text = "Each turn, gain {1} Guard.",
        play = function(E, b, v) E.Guard(b, v[1]) end, turn = function(E, b, v) E.Guard(b, v[1]) end},
    lust = {name = "Bloodlust", cost = 2, anim = "cast", last = true, v = {{1}, {2}, {3}},
        text = "Each turn, gain {1} Power.",
        play = function(E, b, v) E.Power(b, v[1]) end, turn = function(E, b, v) E.Power(b, v[1]) end},
    headsman = {name = "Headsman", cost = 1, aim = true, school = "phys", anim = "attack", v = {{7}, {10}, {14}},
        text = "Deal {d1} damage. If it dies, gain 2 Energy and draw 1 card.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); if b.e[t].hp <= 0 then E.Energy(b, 2); E.Draw(b, 1) end end},
    charge = {name = "Charge", cost = 0, aim = true, school = "phys", anim = "attack", once = true, v = {{4, 1}, {7, 2}, {10, 2}},
        text = "Deal {d1} damage and weaken it. Turns: {2}.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Weaken(b, t, v[2]) end},
    allout = {name = "All Out", cost = 1, x = true, aim = true, school = "phys", anim = "attack", v = {{7}, {10}, {13}},
        text = "Spend all Energy. Deal {d1} damage for each.",
        play = function(E, b, v, t, x) for _ = 1, x do E.Hit(b, t, v[1], "phys") end end},
    digin = {name = "Dig In", cost = 1, anim = "cast", hold = true, v = {{8}, {11}, {15}},
        text = "Gain {1} Guard. Stays in hand until used.", play = function(E, b, v) E.Guard(b, v[1]) end},
    stomp = {name = "Crushing Stomp", cost = 1, school = "phys", anim = "attack", v = {{3, 2}, {4, 3}, {6, 4}},
        text = "Deal {d1} damage to all enemies. Every later hit on them does {2} more.",
        play = function(E, b, v) E.HitAll(b, v[1], "phys"); for i in ipairs(b.e) do E.Sunder(b, i, v[2]) end end},
    wind = {name = "Second Wind", cost = 1, anim = "cast", once = true, v = {{6}, {9}, {13}},
        text = "Heal {1} health. Draw 1 card.", play = function(E, b, v) E.Heal(b, v[1]); E.Draw(b, 1) end},
    momentum = {name = "Momentum", cost = 1, aim = true, school = "phys", anim = "attack", v = {{5, 3}, {7, 4}, {9, 6}},
        text = "Deal {d1} damage, and {2} more for each time you used it this fight.",
        play = function(E, b, v, t, x, n) E.Hit(b, t, v[1] + v[2] * n, "phys") end},
    dare = {name = "Daring Shout", cost = 0, anim = "cast", once = true, v = {{2}, {3}, {4}},
        text = "Gain {1} Power and draw 1 card. All enemies gain 1 Power.",
        play = function(E, b, v) E.Power(b, v[1]); E.Draw(b, 1); for i in ipairs(b.e) do E.FoePower(b, i, 1) end end},
    -- Selwyn
    echo = {name = "Echo Rune", cost = 1, anim = "cast", v = {{3}, {6}, {10}},
        text = "Gain {1} Guard. Your next ability this turn is used twice.",
        play = function(E, b, v) E.Guard(b, v[1]); b.echo = true end},
    spark = {name = "Spark", cost = 0, aim = true, school = "fire", anim = "cast", token = true, hold = true, v = {{3}, {5}, {7}},
        text = "Deal {d1} Fire damage. Gone after one use.", play = function(E, b, v, t) E.Hit(b, t, v[1], "fire") end},
    sparks = {name = "Spark Shower", cost = 1, anim = "cast", v = {{2}, {3}, {4}},
        text = "Put {1} Sparks, which cost 0, in your hand.", play = function(E, b, v, t, x, n, rank) E.Make(b, "spark", v[1], rank) end},
    frostarmor = {name = "Frost Armor", cost = 2, anim = "cast", last = true, v = {{2}, {3}, {5}},
        text = "Each turn, gain {1} Guard and chill the first monster that hits you.",
        play = function(E, b, v) E.Guard(b, v[1]) end, turn = function(E, b, v) E.Guard(b, v[1]) end,
        hurt = function(E, b, v, i, n) if n == 1 then E.Chill(b, i, 1) end end},
    living = {name = "Living Flame", cost = 2, anim = "cast", last = true, v = {{2}, {3}, {4}},
        text = "Each turn, apply {1} Burn to all enemies.",
        play = function(E, b, v) for i in ipairs(b.e) do E.Dot(b, i, "burn", v[1], true) end end,
        turn = function(E, b, v) for i in ipairs(b.e) do E.Dot(b, i, "burn", v[1], true) end end},
    combust = {name = "Combust", cost = 1, aim = true, school = "fire", anim = "cast", v = {{4, 2}, {6, 3}, {8, 4}},
        text = "Deal {d1} Fire damage, {2} more per Burn. Uses up its Burn.",
        play = function(E, b, v, t) local e = b.e[t]; local n = e.burn; e.burn = 0; E.Hit(b, t, v[1] + v[2] * n, "fire") end},
    icicles = {name = "Icicle Volley", cost = 1, aim = true, school = "frost", anim = "cast", v = {{2}, {3}, {5}},
        text = "Deal {d1} Frost damage three times.", play = function(E, b, v, t) for _ = 1, 3 do E.Hit(b, t, v[1], "frost") end end},
    icestorm = {name = "Ice Storm", cost = 1, x = true, school = "frost", anim = "cast", v = {{5}, {7}, {10}},
        text = "Spend all Energy. Deal {d1} Frost damage to all enemies for each.",
        play = function(E, b, v, t, x) for _ = 1, x do E.HitAll(b, v[1], "frost") end end},
    snap = {name = "Cold Snap", cost = 0, aim = true, school = "frost", anim = "cast", once = true, v = {{1}, {2}, {3}},
        text = "Apply {1} Chill. At 3 it freezes.", play = function(E, b, v, t) E.Chill(b, t, v[1]) end},
    stored = {name = "Stored Power", cost = 0, anim = "cast", hold = true, once = true, v = {{1}, {2}, {3}},
        text = "Gain {1} Energy. Stays in hand until used.", play = function(E, b, v) E.Energy(b, v[1]) end},
    phoenix = {name = "Phoenix Flame", cost = 2, aim = true, school = "fire", anim = "cast", once = true, v = {{12, 6}, {17, 9}, {23, 13}},
        text = "Deal {d1} Fire damage and heal {2} health.", play = function(E, b, v, t) E.Hit(b, t, v[1], "fire"); E.Heal(b, v[2]) end},
    runes = {name = "Circle of Runes", cost = 1, anim = "cast", v = {{2}, {3}, {4}},
        text = "Gain {1} Guard, and {1} more for each other card in your hand.", play = function(E, b, v) E.Guard(b, v[1] * (1 + #b.hand)) end},
    -- Tazji
    vanish = {name = "Vanish", cost = 1, anim = "cast", once = true, v = {{1}, {2}, {3}},
        text = "Dodge hits on you. Number of hits: {1}.", play = function(E, b, v) E.Dodge(b, v[1]) end},
    hidden = {name = "Hidden Blade", cost = 0, aim = true, school = "phys", anim = "attack", token = true, hold = true, v = {{3}, {5}, {7}},
        text = "Deal {d1} damage. Gone after one use.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    sleeves = {name = "Full Sleeves", cost = 1, anim = "cast", v = {{2}, {3}, {4}},
        text = "Put {1} Hidden Blades, which cost 0, in your hand.", play = function(E, b, v, t, x, n, rank) E.Make(b, "hidden", v[1], rank) end},
    coat = {name = "Venom Coat", cost = 2, anim = "cast", last = true, v = {{1}, {2}, {3}},
        text = "Each hit you land applies {1} Poison.", play = function() end,
        land = function(E, b, v, i) E.Dot(b, i, "poison", v[1], true) end},
    rot = {name = "Spreading Rot", cost = 1, aim = true, school = "nature", anim = "cast", v = {{3}, {5}, {7}},
        text = "Apply {1} Poison, then spread its Poison to all other enemies.",
        play = function(E, b, v, t)
            E.Dot(b, t, "poison", v[1])
            local n = b.e[t].poison
            for i, e in ipairs(b.e) do if i ~= t and e.poison < n then E.Dot(b, i, "poison", n - e.poison, true) end end
        end},
    flurry = {name = "Flurry", cost = 1, x = true, aim = true, school = "phys", anim = "attack", v = {{4}, {5}, {7}},
        text = "Spend all Energy. Deal {d1} damage twice for each.",
        play = function(E, b, v, t, x) for _ = 1, x * 2 do E.Hit(b, t, v[1], "phys") end end},
    pocket = {name = "Pickpocket", cost = 0, aim = true, school = "phys", anim = "attack", once = true, v = {{4, 10}, {6, 14}, {9, 20}},
        text = "Deal {d1} damage. If it dies, steal {2} gold.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); if b.e[t].hp <= 0 then E.Steal(b, v[2]) end end},
    quick = {name = "Quick Hands", cost = 0, anim = "cast", once = true, v = {{1}, {2}, {3}},
        text = "Discard your hand. Draw as many cards, plus {1}.", play = function(E, b, v) E.Cycle(b, v[1]) end},
    patient = {name = "Patient Strike", cost = 1, aim = true, school = "phys", anim = "attack", hold = true, v = {{6, 4}, {8, 6}, {11, 8}},
        text = "Deal {d1} damage, and {2} more for each turn you kept it in hand.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + v[2] * (b.held.patient or 0), "phys"); b.held.patient = nil end},
    hamstring = {name = "Hamstring", cost = 1, aim = true, school = "phys", anim = "attack", v = {{5, 1}, {7, 2}, {10, 3}},
        text = "Deal {d1} damage and weaken it. Turns: {2}.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Weaken(b, t, v[2]) end},
    dance = {name = "Dance of Knives", cost = 1, anim = "cast", last = true, v = {{1}, {2}, {3}},
        text = "Each ability you use gives you {1} Guard.", play = function() end,
        used = function(E, b, v) E.Guard(b, v[1]) end},
    heart = {name = "Heartseeker", cost = 2, aim = true, school = "phys", anim = "attack", v = {{11}, {15}, {20}},
        text = "Deal {d1} damage. Double if it is Poisoned.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys", b.e[t].poison > 0 and 2 or 1) end},
    -- Special moves; the three steps are for the three lands
    blow = {name = "Mountain Blow", cost = 0, action = true, aim = true, school = "phys", anim = "attack", v = {{12, 1}, {17, 2}, {22, 3}},
        text = "Deal {d1} damage. Every later hit on it does {2} more.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Sunder(b, t, v[2]) end},
    iron = {name = "Iron Skin", cost = 0, action = true, anim = "cast", v = {{12, 1}, {16, 1}, {20, 2}},
        text = "Gain {1} Guard. This fight, +{2} Armor and resistances. Shake off Poison and Weaken.",
        play = function(E, b, v) b.h.poison, b.h.weak = 0, 0; E.Guard(b, v[1]); E.Toughen(b, v[2]) end},
    inferno = {name = "Inferno", cost = 0, action = true, school = "fire", anim = "cast", v = {{9, 3}, {12, 4}, {16, 6}},
        text = "Deal {d1} Fire damage and apply {2} Burn to all enemies.",
        play = function(E, b, v) E.HitAll(b, v[1], "fire"); for i in ipairs(b.e) do E.Dot(b, i, "burn", v[2]) end end},
    freeze = {name = "Deep Freeze", cost = 0, action = true, aim = true, school = "frost", anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard and freeze an enemy. It loses its next move.",
        play = function(E, b, v, t) E.Guard(b, v[1]); E.Stun(b, t, "Frozen") end},
    storm = {name = "Blade Storm", cost = 0, action = true, school = "phys", anim = "attack", v = {{3}, {4}, {6}},
        text = "Deal {d1} damage to all enemies three times.",
        play = function(E, b, v) for _ = 1, 3 do E.HitAll(b, v[1], "phys") end end},
    shade = {name = "Shadow Walk", cost = 0, action = true, anim = "cast", v = {{2, 2}, {2, 3}, {3, 3}},
        text = "Dodge the next {1} hits on you. Draw {2} cards.",
        play = function(E, b, v) E.Dodge(b, v[1]); E.Draw(b, v[2]) end},
    -- Orrun. A totem is a lasting ability that stands on the field.
    mace = {name = "Stone Mace", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6}, {9}, {12}},
        text = "Deal {d1} damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    ward = {name = "Drum Ward", cost = 1, anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    bolt = {name = "Lightning Bolt", cost = 1, aim = true, school = "nature", anim = "cast", v = {{6, 3}, {8, 5}, {11, 7}},
        text = "Deal {d1} Nature damage, and {d2} to one other enemy.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "nature"); local o = other(E, b, t); if o then E.Hit(b, o, v[2], "nature") end end},
    ember = {name = "Ember Totem", cost = 1, anim = "cast", last = true, totem = true, v = {{2}, {3}, {4}},
        text = "Each turn, deal {d1} Fire damage to all enemies.",
        play = function(E, b, v) E.HitAll(b, v[1], "fire") end, turn = function(E, b, v) E.HitAll(b, v[1], "fire") end},
    chain = {name = "Chain Lightning", cost = 2, aim = true, school = "nature", anim = "cast", v = {{9, 5}, {12, 7}, {16, 10}},
        text = "Deal {d1} Nature damage, and {d2} to all other enemies.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "nature"); for i in ipairs(b.e) do if i ~= t then E.Hit(b, i, v[2], "nature") end end end},
    stone = {name = "Stone Totem", cost = 2, anim = "cast", last = true, totem = true, v = {{4}, {6}, {9}},
        text = "Each turn, gain {1} Guard.",
        play = function(E, b, v) E.Guard(b, v[1]) end, turn = function(E, b, v) E.Guard(b, v[1]) end},
    spring = {name = "Spring Totem", cost = 2, anim = "cast", last = true, totem = true, v = {{2}, {3}, {4}},
        text = "Each turn, heal {1} health.",
        play = function(E, b, v) E.Heal(b, v[1]) end, turn = function(E, b, v) E.Heal(b, v[1]) end},
    clap = {name = "Thunderclap", cost = 1, school = "nature", anim = "attack", v = {{4, 1}, {6, 1}, {8, 2}},
        text = "Deal {d1} Nature damage to all enemies and weaken them. Turns: {2}.",
        play = function(E, b, v) E.HitAll(b, v[1], "nature"); for i in ipairs(b.e) do E.Weaken(b, i, v[2]) end end},
    shock = {name = "Earth Shock", cost = 2, aim = true, school = "nature", anim = "cast", once = true, v = {{7}, {11}, {16}},
        text = "Deal {d1} Nature damage and stun it.", play = function(E, b, v, t) E.Hit(b, t, v[1], "nature"); E.Stun(b, t) end},
    drum = {name = "Drum Call", cost = 1, anim = "cast", v = {{3}, {5}, {8}},
        text = "Gain {1} Guard. Draw 2 cards.", play = function(E, b, v) E.Guard(b, v[1]); E.Draw(b, 2) end},
    overload = {name = "Overload", cost = 1, x = true, school = "nature", anim = "cast", v = {{4}, {6}, {8}},
        text = "Spend all Energy. Deal {d1} Nature damage to all enemies for each.",
        play = function(E, b, v, t, x) for _ = 1, x do E.HitAll(b, v[1], "nature") end end},
    lava = {name = "Lava Burst", cost = 2, aim = true, school = "fire", anim = "cast", v = {{9, 4}, {12, 6}, {16, 8}},
        text = "Deal {d1} Fire damage and apply {2} Burn.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "fire"); E.Dot(b, t, "burn", v[2]) end},
    rain = {name = "Healing Rain", cost = 2, anim = "cast", once = true, v = {{7, 6}, {10, 8}, {13, 11}},
        text = "Heal {1} health. Gain {2} Guard.", play = function(E, b, v) E.Heal(b, v[1]); E.Guard(b, v[2]) end},
    stormt = {name = "Storm Totem", cost = 2, anim = "cast", last = true, totem = true, v = {{2}, {3}, {4}},
        text = "Each time you use an ability, deal {d1} Nature damage to a random enemy.",
        play = function() end, used = function(E, b, v) local i = other(E, b); if i then E.Hit(b, i, v[1], "nature") end end},
    rock = {name = "Rockbiter", cost = 1, aim = true, school = "phys", anim = "attack", v = {{5, 4}, {7, 6}, {9, 9}},
        text = "Deal {d1} damage. Gain {2} Guard.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Guard(b, v[2]) end},
    fury = {name = "Totemic Fury", cost = 1, aim = true, school = "nature", anim = "cast", v = {{5, 4}, {7, 5}, {9, 7}},
        text = "Deal {d1} Nature damage, {2} more for each totem you have.",
        play = function(E, b, v, t)
            local n = 0
            for _, x in ipairs(b.last) do if D.CARDS[x.id].totem then n = n + 1 end end
            E.Hit(b, t, v[1] + v[2] * n, "nature")
        end},
    static = {name = "Static Charge", cost = 0, anim = "cast", once = true, v = {{1, 1}, {1, 2}, {2, 2}},
        text = "Gain {1} Energy. Draw {2}.", play = function(E, b, v) E.Energy(b, v[1]); E.Draw(b, v[2]) end},
    frost = {name = "Frost Shock", cost = 1, aim = true, school = "frost", anim = "cast", v = {{5, 1}, {8, 1}, {11, 2}},
        text = "Deal {d1} Frost damage and apply {2} Chill.", play = function(E, b, v, t) E.Hit(b, t, v[1], "frost"); E.Chill(b, t, v[2]) end},
    rift = {name = "Earthquake", cost = 3, school = "phys", anim = "attack", once = true, v = {{11, 2}, {15, 3}, {20, 4}},
        text = "Deal {d1} damage to all enemies. Every later hit on them does {2} more.",
        play = function(E, b, v) E.HitAll(b, v[1], "phys"); for i in ipairs(b.e) do E.Sunder(b, i, v[2]) end end},
    pack = {name = "Call the Pack", cost = 1, anim = "cast", v = {{2}, {2}, {3}},
        text = "Put {1} Wolf Bites, which cost 0, in your hand.", play = function(E, b, v, t, x, n, rank) E.Make(b, "wolf", v[1], rank) end},
    wolf = {name = "Wolf Bite", cost = 0, aim = true, school = "nature", anim = "cast", token = true, hold = true, v = {{4}, {6}, {8}},
        text = "Deal {d1} Nature damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "nature") end},
    rush = {name = "Wind Rush", cost = 1, aim = true, school = "phys", anim = "attack", hold = true, v = {{9}, {12}, {16}},
        text = "Deal {d1} damage. Stays in hand until used.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    thorn = {name = "Thorn Totem", cost = 1, anim = "cast", last = true, totem = true, v = {{3}, {5}, {7}},
        text = "When a monster hits you, it takes {d1} Nature damage.",
        play = function() end, hurt = function(E, b, v, i) E.Hit(b, i, v[1], "nature") end},
    eye = {name = "Eye of the Storm", cost = 2, anim = "cast", last = true, v = {{1}, {1}, {2}},
        text = "Each turn, draw {1} more.", play = function() end, turn = function(E, b, v) E.Draw(b, v[1]) end},
    -- Maelis
    shot = {name = "Quick Shot", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6}, {9}, {12}},
        text = "Deal {d1} damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    side = {name = "Sidestep", cost = 1, anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    mark = {name = "Hunter's Mark", cost = 0, aim = true, anim = "cast", v = {{1}, {2}, {3}},
        text = "Every later hit on it does {1} more.", play = function(E, b, v, t) E.Sunder(b, t, v[1]) end},
    owl = {name = "Owl Strike", cost = 1, aim = true, school = "phys", anim = "cast", v = {{5, 1}, {7, 1}, {9, 2}},
        text = "Deal {d1} damage and weaken it. Turns: {2}.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Weaken(b, t, v[2]) end},
    opening = {name = "Opening Shot", cost = 2, aim = true, school = "phys", anim = "attack", v = {{10, 8}, {14, 10}, {18, 14}},
        text = "Deal {d1} damage, {2} more if it is at full health.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + (b.e[t].hp >= b.e[t].max and v[2] or 0), "phys") end},
    volley = {name = "Volley", cost = 1, school = "phys", anim = "attack", v = {{2}, {3}, {5}},
        text = "Deal {d1} damage to all enemies twice.", play = function(E, b, v) E.HitAll(b, v[1], "phys"); E.HitAll(b, v[1], "phys") end},
    barbed = {name = "Barbed Arrow", cost = 1, aim = true, school = "phys", anim = "attack", v = {{4, 4}, {5, 6}, {7, 8}},
        text = "Deal {d1} damage and apply {2} Bleed.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Dot(b, t, "bleed", v[2]) end},
    firearrow = {name = "Fire Arrow", cost = 1, aim = true, school = "fire", anim = "attack", v = {{4, 3}, {6, 4}, {8, 6}},
        text = "Deal {d1} Fire damage and apply {2} Burn.", play = function(E, b, v, t) E.Hit(b, t, v[1], "fire"); E.Dot(b, t, "burn", v[2]) end},
    tumble = {name = "Tumble", cost = 1, anim = "cast", v = {{5}, {7}, {10}},
        text = "Gain {1} Guard. Draw 1 card.", play = function(E, b, v) E.Guard(b, v[1]); E.Draw(b, 1) end},
    screech = {name = "Owl Screech", cost = 1, school = "phys", anim = "cast", v = {{1, 3}, {2, 4}, {2, 8}},
        text = "Deal {d2} damage to all enemies and weaken them. Turns: {1}.",
        play = function(E, b, v) E.HitAll(b, v[2], "phys"); for i in ipairs(b.e) do E.Weaken(b, i, v[1]) end end},
    pin = {name = "Pinning Shot", cost = 2, aim = true, school = "phys", anim = "attack", once = true, v = {{7}, {11}, {16}},
        text = "Deal {d1} damage and stun it.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Stun(b, t) end},
    arrows = {name = "Rain of Arrows", cost = 3, school = "phys", anim = "attack", once = true, v = {{4}, {6}, {8}},
        text = "Deal {d1} damage to all enemies three times.", play = function(E, b, v) for _ = 1, 3 do E.HitAll(b, v[1], "phys") end end},
    nocked = {name = "Nocked Arrow", cost = 1, aim = true, school = "phys", anim = "attack", hold = true, v = {{9}, {12}, {16}},
        text = "Deal {d1} damage. Stays in hand until used.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    night = {name = "Night Hunter", cost = 2, anim = "cast", last = true, v = {{3}, {5}, {7}},
        text = "Each turn, the owl deals {d1} damage to the weakest enemy.",
        play = function() end, turn = function(E, b, v)
            local best
            for i, e in ipairs(b.e) do if e.hp > 0 and (not best or e.hp < b.e[best].hp) then best = i end end
            if best then E.Hit(b, best, v[1], "phys") end
        end},
    keen = {name = "Keen Eye", cost = 2, anim = "cast", last = true, v = {{1}, {1}, {2}},
        text = "Each turn, every later hit on all enemies does {1} more.",
        play = function() end, turn = function(E, b, v) for i in ipairs(b.e) do E.Sunder(b, i, v[1]) end end},
    double = {name = "Double Shot", cost = 1, aim = true, school = "phys", anim = "attack", v = {{4}, {5}, {7}},
        text = "Deal {d1} damage twice.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Hit(b, t, v[1], "phys") end},
    kill = {name = "Kill Shot", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6}, {8}, {11}},
        text = "Deal {d1} damage. Triple if it is below half health.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys", b.e[t].hp * 2 < b.e[t].max and 3 or 1) end},
    camo = {name = "Camouflage", cost = 1, anim = "cast", once = true, v = {{4, 1}, {7, 1}, {7, 2}},
        text = "Gain {1} Guard. Dodge hits on you. Number of hits: {2}.", play = function(E, b, v) E.Guard(b, v[1]); E.Dodge(b, v[2]) end},
    quiver = {name = "Full Quiver", cost = 1, anim = "cast", v = {{2}, {3}, {4}},
        text = "Put {1} Loose Arrows, which cost 0, in your hand.", play = function(E, b, v, t, x, n, rank) E.Make(b, "arrow", v[1], rank) end},
    arrow = {name = "Loose Arrow", cost = 0, aim = true, school = "phys", anim = "attack", token = true, hold = true, v = {{3}, {5}, {7}},
        text = "Deal {d1} damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    rico = {name = "Ricochet", cost = 1, aim = true, school = "phys", anim = "attack", v = {{5}, {7}, {10}},
        text = "Deal {d1} damage, then again to a random enemy.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); local o = other(E, b); if o then E.Hit(b, o, v[1], "phys") end end},
    snare = {name = "Snare Trap", cost = 1, anim = "cast", last = true, v = {{3, 2}, {5, 3}, {7, 4}},
        text = "Each turn, the first monster to hit you takes {d1} damage and {2} Bleed.",
        play = function() end, hurt = function(E, b, v, i, n) if n == 1 then E.Hit(b, i, v[1], "phys"); E.Dot(b, i, "bleed", v[2]) end end},
    steady = {name = "Steady Aim", cost = 1, anim = "cast", once = true, v = {{2}, {3}, {4}},
        text = "Gain {1} Power for this fight. Draw 1 card.", play = function(E, b, v) E.Power(b, v[1]); E.Draw(b, 1) end},
    cloak = {name = "Feather Cloak", cost = 2, anim = "cast", once = true, v = {{10, 1}, {14, 1}, {18, 2}},
        text = "Gain {1} Guard. This fight, +{2} Armor and resistances.",
        play = function(E, b, v) E.Guard(b, v[1]); E.Toughen(b, v[2]) end},
    tempest = {name = "Tempest", cost = 0, action = true, school = "nature", anim = "cast", v = {{5}, {7}, {9}},
        text = "Deal {d1} Nature damage to all enemies twice.", play = function(E, b, v) E.HitAll(b, v[1], "nature"); E.HitAll(b, v[1], "nature") end},
    drums = {name = "Ancestors' Drum", cost = 0, action = true, anim = "cast", v = {{8, 2}, {11, 2}, {14, 3}},
        text = "Heal {1} health. Gain {2} Power.", play = function(E, b, v) E.Heal(b, v[1]); E.Power(b, v[2]) end},
    dive = {name = "Owl Dive", cost = 0, action = true, aim = true, school = "phys", anim = "cast", v = {{10}, {14}, {18}},
        text = "Deal {d1} damage and stun it.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Stun(b, t) end},
    hail = {name = "Arrow Storm", cost = 0, action = true, school = "phys", anim = "attack", v = {{6, 2}, {9, 2}, {12, 3}},
        text = "Deal {d1} damage to all enemies. Draw {2} cards.", play = function(E, b, v) E.HitAll(b, v[1], "phys"); E.Draw(b, v[2]) end},
}
-- Epic heroes have to be earned. stats is the saved record of all runs.
function D.Unlocked(id, stats)
    if not D.HEROES[id].unlock then return true end
    local n = 0
    for _, r in pairs(stats.heroes) do if r.wins > 0 then n = n + 1 end end
    return n >= 2
end
for id in pairs(D.HEROES) do
    for _, l in ipairs({D.HEROES[id].deck, D.HEROES[id].pool, D.HEROES[id].more, D.HEROES[id].actions}) do for _, c in ipairs(l) do D.CARDS[c].hero = id end end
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
    totem = {slot = "weapon", name = "Carved Mace", s = {power = {1, 2, 3, 5}}, up = {power = 1}},
    sticks = {slot = "weapon", name = "Storm Drums", s = {power = {1, 1, 2, 3}, health = {2, 6, 10, 16}}, up = {power = 1, health = 2}},
    longbow = {slot = "weapon", name = "Pale Longbow", s = {power = {1, 2, 3, 5}}, up = {power = 1}},
    recurve = {slot = "weapon", name = "Owlfeather Bow", s = {power = {1, 1, 2, 3}, health = {2, 6, 10, 16}}, up = {power = 1, health = 2}},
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
    "chest_nature", "chest_shadow", "boots_iron", "boots_frost", "boots_nature", "boots_shadow", "fang", "heart", "drum", "tooth", "thorn", "feather", "totem", "sticks", "longbow", "recurve"}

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
    stalker = {name = "Mire Stalker", hp = 34, weak = "frost", tough = "nature", moves = {
        {name = "Hooked Spear", n = 9, school = "phys"}, {name = "Lie in Wait", guard = 8, buff = 1}, {name = "Death Roll", n = 5, times = 2, school = "phys"}}},
    shaman = {name = "Rot Shaman", hp = 30, weak = "fire", tough = "shadow", moves = {
        {name = "Spore Cloud", n = 5, school = "nature", poison = 3}, {name = "Bog Curse", n = 7, school = "shadow", weaken = 2}, {name = "Feed the Roots", buffall = 1}}},
    treant = {name = "Hollow Treant", hp = 92, elite = true, weak = "fire", tough = "nature", moves = {
        {name = "Trunk Slam", n = 14, school = "phys"}, {name = "Thick Bark", guard = 15, buff = 1}, {name = "Root Grasp", n = 9, school = "nature", poison = 4}}},
    hydra = {name = "Threejaw", hp = 215, boss = true, weak = "shadow", tough = "nature", moves = {
        {name = "Three Bites", n = 7, times = 3, school = "phys"}, {name = "Acid Spit", n = 12, school = "nature", poison = 4},
        {name = "Regrow", guard = 20, buff = 2}, {name = "Tidal Crush", n = 23, school = "frost"}}},
    skarn = {name = "Skarn Twinskull", hp = 128, boss = true, weak = "nature", tough = "frost", moves = {
        {name = "Cleaver", n = 14, school = "phys"}, {name = "Frost Totem", n = 11, school = "frost", weaken = 1},
        {name = "Argue", guard = 12, buff = 2}, {name = "Double Chop", n = 8, times = 2, school = "phys"}}},
    wyrm = {name = "Vornaxis, the Iron Wyrm", short = "Vornaxis", hp = 330, boss = true, weak = "frost", tough = "fire", moves = {
        {name = "Rend", n = 9, times = 2, school = "phys"}, {name = "Black Flame", n = 18, school = "fire"}, {name = "Iron Scales", guard = 16, buff = 1},
        {name = "Deep Breath", wait = true}, {name = "Cataclysm", n = 34, school = "fire"}, {name = "Dread Roar", n = 13, school = "shadow", weaken = 2}}},
}

D.STEPS = 16
D.PLACES = {"Red Canyon", "Red Canyon", "Red Canyon", "Red Canyon", "Skarn's Gate", "Iron Keep", "Iron Keep", "Iron Keep", "Iron Keep",
    "Iron Keep", "Sunken Wilds", "Sunken Wilds", "Sunken Wilds", "Threejaw's Pool", "The Last Climb", "The Shattered Summit"}
-- 1 the canyon, 2 the keep, 3 the wilds and what follows
function D.Land(step) return step <= 5 and 1 or step <= 10 and 2 or 3 end
function D.Back(step) return step == D.STEPS and "bg_boss" or ({"bg_canyon", "bg_keep", "bg_wilds"})[D.Land(step)] end
D.GROUPS = {
    {{"gnoll", "gnoll"}, {"spinner"}, {"goblin", "gnoll"}, {"goblin", "goblin"}},
    {{"wight", "hexer"}, {"goblin", "hexer"}, {"wight", "goblin"}, {"spinner", "hexer"}, {"gnoll", "gnoll", "goblin"},
        {"wight", "wight"}, {"gnoll", "hexer", "gnoll"}, {"spinner", "goblin"}},
    {{"stalker", "stalker"}, {"shaman", "stalker"}, {"shaman", "spinner"}, {"stalker", "hexer"}, {"shaman", "goblin", "goblin"},
        {"stalker", "gnoll", "gnoll"}, {"shaman", "shaman"}, {"wight", "stalker"}},
}
D.ELITES = {{"golem", "ogre"}, {"golem", "ogre"}, {"treant", "ogre", "treant"}}
D.BOSSES = {[5] = "skarn", [14] = "hydra", [16] = "wyrm"}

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
        E.Drop(run, d[1]); E.Drop(run, d[4])
        return "Less to carry, less to think about. You forget one " .. D.CARDS[d[1]].name .. " and one " .. D.CARDS[d[4]].name .. "."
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
