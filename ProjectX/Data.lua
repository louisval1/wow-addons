-- Project X: heroes, abilities, gear, monsters and the road of one run.
-- Abilities only change a fight through the Engine helpers, so the game and
-- the tests share the same rules.
local ADDON, ns = ...
local D = {}
local min, max, floor = math.min, math.max, math.floor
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

D.HERO_ORDER = {"krugga", "selwyn", "tazji", "orrun", "maelis", "dorrin", "fenna"} -- one without pictures yet does not show
D.FIRST_HEROES = 3 -- these share the first sheets of card pictures; later heroes each have their own
D.HEROES = {
    krugga = {name = "Krugga", title = "Orc Warrior", hp = 72,
        help = "Tough and direct. Cracks armor so every later hit lands harder, and spends Guard on heavier blows.",
        deck = {"swing", "swing", "swing", "brace", "brace", "brace", "crack", "roar"},
        pool = {"whirl", "skull", "bash", "rend", "unbroken", "blood", "last", "quake"},
        more = {"spikes", "cleave", "wall", "lust", "headsman", "charge", "allout", "digin", "stomp", "wind", "momentum", "dare"}, actions = {"blow", "iron"}, feats = {{"headsman", "hit", 40, "Deal 40 damage in one hit."}, {"lust", "scarred", 1, "Win a fight while below a third of your health."}, {"momentum", "boss", 1, "Beat the first boss."}, {"spikes", "guard", 30, "Have 30 Guard at once."}}, weapons = {"axe", "maul"}},
    selwyn = {name = "Selwyn", title = "Human Mage", hp = 72,
        help = "Fire burns monsters down over time. Frost chills them: chilled twice, most freeze and lose a turn.",
        deck = {"firebolt", "firebolt", "firebolt", "barrier", "barrier", "barrier", "shard", "ignite"},
        pool = {"blizzard", "lance", "insight", "wave", "shatter", "mirror", "kindle", "meteor"},
        more = {"echo", "spark", "sparks", "frostarmor", "living", "combust", "icicles", "icestorm", "snap", "stored", "phoenix", "runes"}, actions = {"inferno", "freeze"}, feats = {{"echo", "frozen", 2, "Freeze monsters twice in one fight."}, {"living", "burn", 12, "Have 12 Burn on one monster."}, {"stored", "boss", 1, "Beat the first boss."}, {"phoenix", "clean", 1, "End a fight with no less health than you began it."}}, weapons = {"staff", "orb"}},
    tazji = {name = "Tazji", title = "Troll Rogue", hp = 74,
        help = "Cheap, quick abilities. Poison works while Tazji dodges, and finishers reward long combos.",
        deck = {"stab", "stab", "stab", "slip", "slip", "slip", "venom", "knife"},
        pool = {"fan", "twin", "step", "ambush", "finish", "cloud", "smoke", "thousand"},
        more = {"vanish", "hidden", "sleeves", "coat", "rot", "flurry", "pocket", "quick", "patient", "hamstring", "dance", "heart"}, actions = {"storm", "shade"}, feats = {{"coat", "poison", 12, "Have 12 Poison on one monster."}, {"heart", "boss", 1, "Beat the first boss."}, {"pocket", "played", 6, "Use 6 abilities in one turn."}, {"patient", "dodged", 3, "Dodge 3 hits in one fight."}}, weapons = {"daggers", "claws"}},
    orrun = {name = "Orrun", title = "Storm Caller", hp = 80,
        help = "Plants idols that work every turn for the whole fight, and calls lightning down on many enemies at once.",
        deck = {"mace", "mace", "mace", "ward", "ward", "ward", "bolt", "ember"},
        pool = {"chain", "stone", "spring", "clap", "shock", "drum", "overload", "lava"},
        more = {"rain", "stormt", "rock", "fury", "static", "frost", "rift", "pack", "wolf", "rush", "thorn", "eye"}, actions = {"tempest", "drums"}, feats = {{"stormt", "idols", 3, "Have 3 idols standing at once."}, {"eye", "healed", 20, "Heal 20 health in one fight."}, {"fury", "boss", 1, "Beat the first boss."}, {"static", "slain", 2, "Slay two monsters in one turn."}}, weapons = {"totem", "sticks"}},
    maelis = {name = "Maelis", title = "Owl Archer", hp = 64, epic = true, unlock = "Win a run with two different heroes.",
        help = "Marks his prey so every arrow lands harder, bleeds it from afar, and his owl hunts beside him.",
        deck = {"shot", "shot", "shot", "side", "side", "side", "mark", "owl"},
        pool = {"opening", "volley", "barbed", "firearrow", "tumble", "screech", "pin", "arrows"},
        more = {"nocked", "night", "keen", "double", "kill", "camo", "quiver", "arrow", "rico", "snare", "steady", "cloak"}, actions = {"dive", "hail"}, feats = {{"night", "marked", 6, "Mark one monster for 6 or more."}, {"keen", "hit", 30, "Deal 30 damage in one hit."}, {"kill", "boss", 1, "Beat the first boss."}, {"snare", "swift", 1, "Win a fight within 3 turns."}}, weapons = {"longbow", "recurve"}},
    dorrin = {name = "Dorrin", title = "Dwarf Paladin", hp = 80,
        help = "Gathers Light with every blow, then spends it: on a burning verdict, or on closing wounds.",
        deck = {"dawn", "dawn", "dawn", "shieldup", "shieldup", "shieldup", "verdict", "hymn"},
        pool = {"hands", "daybreak", "door", "oath", "judge", "glare", "lastdoor", "sunfall"},
        more = {"mail", "wash", "blessing", "thrown", "breakday", "anvil", "lamp", "shelter", "burnish", "nostep", "pillar", "debt"}, actions = {"daylight", "wound"}, feats = {{"burnish", "light", 8, "Hold 8 Light at once."}, {"pillar", "boss", 1, "Beat the first boss."}, {"debt", "guard", 30, "Have 30 Guard at once."}, {"breakday", "healed", 20, "Heal 20 health in one fight."}}, weapons = {"sunhammer", "mattock"}},
    fenna = {name = "Fenna", title = "Wolf Druid", hp = 76,
        help = "Turns Wild to tear and bleed, turns Calm to mend and grow. Her Poison creeps on through both.",
        deck = {"rake", "rake", "rake", "bark", "bark", "bark", "letgo", "seed"},
        pool = {"breathe", "roots", "coldmoon", "burr", "leap", "moss", "sap", "tooth"},
        more = {"bloom", "fur", "scent", "dandelion", "oak", "muzzle", "instinct", "creep", "hunter", "tear", "fullmoon", "well"}, actions = {"hunt", "grove"}, feats = {{"instinct", "turned", 4, "Turn Wild or Calm 4 times in one fight."}, {"creep", "poison", 12, "Have 12 Poison on one monster."}, {"bloom", "boss", 1, "Beat the first boss."}, {"tear", "bleed", 12, "Have 12 Bleed on one monster."}}, weapons = {"rootwood", "sickle"}},
}

-- v holds the numbers for rank 1, 2 and 3. In the text {1} is the first
-- number as it is, {d1} the same number as damage, with Power added.
D.MAX_RANK = 3
-- A living enemy picked by chance, other than the one at `but`.
local function other(E, b, but)
    local t = {}
    for i, e in ipairs(b.e) do if e.hp > 0 and i ~= but then t[#t + 1] = i end end
    if b.dry and #t > 1 then return end -- see E.Try
    return t[1] and t[E.Rand(b, #t)]
end
local function each(b, f) for i in ipairs(b.e) do f(i) end end
-- What Night Owl and Patient Eyes do, at once and then each turn.
local function owl(E, b, v)
    local best
    for i, e in ipairs(b.e) do if e.hp > 0 and (not best or e.hp < b.e[best].hp) then best = i end end
    if best then E.Hit(b, best, v[1], "phys") end
end
local function eyes(E, b, v) each(b, function(i) E.Sunder(b, i, v[1]) end) end
-- An idol is a lasting ability that stands on the field.
local function idols(b)
    local n = 0
    for _, x in ipairs(b.last) do if D.CARDS[x.id].idol then n = n + 1 end end
    return n
end
-- What a card can have besides its rules:
--   costs  what it costs at each rank, when that changes
--   many   hits more than once, so each hit gets only half the hero's Power
--   share  how many times Power counts, where that differs from D.Share below
--   x      spends all Energy; play gets how much that was
--   hold   stays in the hand between turns
--   once   used once per fight
--   last   stays in play for the fight: turn, hurt, land and used run when a
--          turn starts, a monster hits the hero, the hero hits, an ability is used
--   token  made during a fight, never part of the deck
--   action a special move of the hero, on its own button
D.CARDS = {
    -- Krugga
    swing = {name = "Heavy Swing", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6, 1}, {8, 2}, {11, 3}},
        text = "Deal {d1} damage, {2} more while you have Guard.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + (b.h.guard > 0 and v[2] or 0), "phys") end},
    brace = {name = "Brace", cost = 1, anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    crack = {name = "Split the Plate", cost = 1, aim = true, school = "phys", anim = "attack", v = {{4, 2}, {6, 3}, {8, 4}},
        text = "Deal {d1} damage. Every later hit on it does {2} more.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Sunder(b, t, v[2]) end},
    roar = {name = "Canyon Roar", cost = 1, anim = "cast", once = true, v = {{2}, {3}, {4}},
        text = "Gain {1} Power for this fight.", play = function(E, b, v) E.Power(b, v[1]) end},
    whirl = {name = "Wide Arc", cost = 1, school = "phys", anim = "attack", v = {{8}, {11}, {15}},
        text = "Deal {d1} damage to all enemies.", play = function(E, b, v) E.HitAll(b, v[1], "phys") end},
    skull = {name = "Crownbreaker", cost = 2, aim = true, school = "phys", anim = "attack", v = {{21}, {29}, {39}},
        text = "Deal {d1} damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    bash = {name = "Rim Strike", grow = {nil, "Guard spent"}, cost = 1, aim = true, school = "phys", anim = "attack", v = {{5, 5}, {7, 7}, {10, 10}},
        text = "Deal {d1} damage. Spends up to {2} Guard for 2 more damage each.",
        play = function(E, b, v, t) local n = min(b.h.guard, v[2]); b.h.guard = b.h.guard - n; E.Hit(b, t, v[1] + n * 2, "phys") end},
    rend = {name = "Ragged Cut", cost = 1, aim = true, school = "phys", anim = "attack", v = {{3, 4}, {4, 6}, {6, 8}},
        text = "Deal {d1} damage and apply {2} Bleed.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Dot(b, t, "bleed", v[2]) end},
    unbroken = {name = "Still Standing", cost = 2, anim = "cast", v = {{13, 6}, {17, 8}, {22, 11}},
        text = "Gain {1} Guard, {2} more while below half health.",
        play = function(E, b, v) E.Guard(b, v[1] + (b.h.hp * 2 < b.h.max and v[2] or 0)) end},
    blood = {name = "Borrowed Strength", cost = 0, anim = "cast", once = true, v = {{3}, {6}, {10}},
        text = "Gain 2 Energy and {1} Guard. Next turn you have 1 Energy less.",
        play = function(E, b, v) E.Guard(b, v[1]); E.Energy(b, 2); b.owe = (b.owe or 0) + 1 end},
    last = {name = "Back to the Wall", cost = 1, aim = true, school = "phys", anim = "attack", v = {{7}, {10}, {14}},
        text = "Deal {d1} damage. Double while below half health.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys", b.h.hp * 2 < b.h.max and 2 or 1) end},
    quake = {name = "Canyon Fall", cost = 3, school = "phys", anim = "attack", once = true, v = {{16}, {23}, {31}},
        text = "Deal {d1} damage to all enemies and stun them.",
        play = function(E, b, v) E.HitAll(b, v[1], "phys"); each(b, function(i) E.Stun(b, i) end) end},
    -- Selwyn
    firebolt = {name = "Cinder Dart", cost = 1, aim = true, school = "fire", anim = "cast", v = {{6, 1}, {9, 1}, {12, 2}},
        text = "Deal {d1} Fire damage and apply {2} Burn.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "fire"); E.Dot(b, t, "burn", v[2]) end},
    barrier = {name = "Rime Shell", cost = 1, anim = "cast", v = {{7}, {10}, {13}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    shard = {name = "Cold Needle", cost = 1, aim = true, school = "frost", anim = "cast", v = {{6}, {9}, {12}},
        text = "Deal {d1} Frost damage and apply 1 Chill.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "frost"); E.Chill(b, t, 1) end},
    ignite = {name = "Set Alight", cost = 1, aim = true, school = "fire", anim = "cast", v = {{5}, {7}, {9}},
        text = "Apply {1} Burn.", play = function(E, b, v, t) E.Dot(b, t, "burn", v[1]) end},
    blizzard = {name = "Whiteout", cost = 2, school = "frost", anim = "cast", v = {{9}, {13}, {18}},
        text = "Deal {d1} Frost damage and 1 Chill to all enemies.",
        play = function(E, b, v) E.HitAll(b, v[1], "frost"); each(b, function(i) E.Chill(b, i, 1) end) end},
    lance = {name = "Pyre Lance", cost = 2, aim = true, school = "fire", anim = "cast", v = {{21}, {29}, {39}},
        text = "Deal {d1} Fire damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "fire") end},
    insight = {name = "Margin Notes", cost = 1, anim = "cast", v = {{3}, {4}, {5}},
        text = "Draw {1} cards.", play = function(E, b, v) E.Draw(b, v[1]) end},
    wave = {name = "Brushfire", cost = 1, school = "fire", anim = "cast", v = {{5}, {7}, {10}},
        text = "Deal {d1} Fire damage and apply 1 Burn to all enemies.",
        play = function(E, b, v) E.HitAll(b, v[1], "fire"); each(b, function(i) E.Dot(b, i, "burn", 1) end) end},
    shatter = {name = "Break the Ice", cost = 1, aim = true, school = "frost", anim = "cast", v = {{7}, {10}, {13}},
        text = "Deal {d1} Frost damage. Double if it is Chilled or frozen.",
        play = function(E, b, v, t) local e = b.e[t]; E.Hit(b, t, v[1], "frost", (e.chill > 0 or e.stun) and 2 or 1) end},
    mirror = {name = "Layered Wards", cost = 2, anim = "cast", once = true, v = {{10, 1}, {13, 2}, {17, 3}},
        text = "Gain {1} Guard. This fight, +{2} Armor and resistances.",
        play = function(E, b, v) E.Guard(b, v[1]); E.Toughen(b, v[2]) end},
    kindle = {name = "Bellows", cost = 1, aim = true, school = "fire", anim = "cast", once = true, v = {{3, 2}, {5, 2}, {7, 3}},
        text = "Apply {1} Burn. Its Burn stops falling. Turns: {2}.",
        play = function(E, b, v, t) E.Dot(b, t, "burn", v[1]); E.Feed(b, t, v[2]) end},
    meteor = {name = "Little Sun", cost = 2, school = "fire", anim = "cast", once = true, v = {{22}, {31}, {42}},
        text = "Deal {d1} Fire damage to all enemies.", play = function(E, b, v) E.HitAll(b, v[1], "fire") end},
    -- Tazji
    stab = {name = "Quick Stab", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6, 2}, {9, 2}, {12, 3}},
        text = "Deal {d1} damage, {2} more if it isn't your first ability this turn.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + (b.played > 1 and v[2] or 0), "phys") end},
    slip = {name = "Slip Away", cost = 1, anim = "cast", v = {{7}, {10}, {13}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    venom = {name = "Toad Blade", cost = 1, aim = true, school = "nature", anim = "attack", v = {{3, 3}, {4, 5}, {6, 7}},
        text = "Deal {d1} Nature damage and apply {2} Poison.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "nature"); E.Dot(b, t, "poison", v[2]) end},
    knife = {name = "Thrown Knife", cost = 0, aim = true, school = "phys", anim = "attack", v = {{3}, {5}, {8}},
        text = "Deal {d1} damage.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end, share = 0.5},
    fan = {name = "Scatter Steel", cost = 1, school = "phys", anim = "attack", v = {{4}, {6}, {9}},
        text = "Deal {d1} damage to all enemies. Draw 1 card.",
        play = function(E, b, v) E.HitAll(b, v[1], "phys"); E.Draw(b, 1) end},
    twin = {name = "Left, Then Dark", grow = {"First", "Second"}, cost = 1, aim = true, school = "phys", anim = "attack", many = true, v = {{5, 5}, {7, 7}, {10, 9}},
        text = "Deal {d1} damage, then {s2} Shadow damage.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Hit(b, t, v[2], "shadow") end},
    step = {name = "Side Door", cost = 1, anim = "cast", v = {{5}, {7}, {10}},
        text = "Gain {1} Guard. Draw 1 card, 2 if you used two abilities before it.",
        play = function(E, b, v) E.Guard(b, v[1]); E.Draw(b, b.played > 2 and 2 or 1) end},
    ambush = {name = "Out of the Dark", cost = 2, aim = true, school = "shadow", anim = "attack", v = {{14}, {19}, {25}},
        text = "Deal {d1} Shadow damage. Double as your first ability this turn.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "shadow", b.played == 1 and 2 or 1) end, share = 1},
    finish = {name = "Last Word", cost = 1, aim = true, school = "phys", anim = "attack", v = {{4, 3}, {5, 4}, {7, 5}},
        text = "Deal {d1} damage, {2} more for each card your hand is short of five.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + v[2] * max(0, 5 - #b.hand), "phys") end},
    cloud = {name = "Swamp Breath", cost = 2, school = "nature", anim = "cast", v = {{7}, {10}, {14}},
        text = "Apply {1} Poison to all enemies.", play = function(E, b, v) each(b, function(i) E.Dot(b, i, "poison", v[1]) end) end},
    smoke = {name = "Pocket Smoke", cost = 1, anim = "cast", v = {{1, 3}, {2, 4}, {2, 9}},
        text = "Gain {2} Guard. Weaken all enemies. Turns: {1}.",
        play = function(E, b, v) E.Guard(b, v[2]); each(b, function(i) E.Weaken(b, i, v[1]) end) end},
    thousand = {name = "Count to Five", cost = 2, aim = true, school = "phys", anim = "attack", once = true, many = true, v = {{5}, {7}, {9}},
        text = "Deal {d1} damage five times.", play = function(E, b, v, t) for _ = 1, 5 do E.Hit(b, t, v[1], "phys") end end},

    -- The second dozen of each hero. Krugga
    spikes = {name = "Bristle Wall", grow = {nil, "Sent back"}, cost = 1, anim = "cast", v = {{6, 5}, {9, 7}, {12, 10}},
        text = "Gain {1} Guard. This turn, each hit it stops in full deals {2} back.",
        play = function(E, b, v) E.Guard(b, v[1]); E.Spikes(b, v[2]) end},
    cleave = {name = "Open Swing", cost = 1, aim = true, school = "phys", anim = "attack", v = {{11}, {15}, {20}},
        text = "Deal {d1} damage. Lose all your Guard.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); b.h.guard = 0 end},
    wall = {name = "Hold the Gate", grow = {"Guard", "Per enemy"}, cost = 2, anim = "cast", last = true, v = {{2, 2}, {4, 2}, {5, 4}},
        text = "Each turn, gain {1} Guard, and {2} more for each living enemy.",
        play = function(E, b, v) E.Guard(b, v[1] + v[2] * E.Living(b)) end, turn = function(E, b, v) E.Guard(b, v[1] + v[2] * E.Living(b)) end},
    lust = {name = "Long Grudge", cost = 1, anim = "cast", last = true, v = {{2}, {3}, {4}},
        text = "The first hit past your Guard each turn gives you {1} Power next turn.",
        play = function() end, hurt = function(E, b, v, i, n, through) if through > 0 and (b.grudge or n) == n then b.grudge = n; b.sore = (b.sore or 0) + v[1] end end,
        turn = function(E, b) if b.sore then E.Power(b, b.sore); b.sore = nil end end},
    headsman = {name = "Clean Break", cost = 1, aim = true, school = "phys", anim = "attack", v = {{8}, {11}, {15}},
        text = "Deal {d1} damage. If it dies, your next ability this turn costs nothing.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); if b.e[t].hp <= 0 then b.free = true end end},
    charge = {name = "Shoulder First", cost = 0, aim = true, school = "phys", anim = "attack", once = true, v = {{4, 1}, {7, 2}, {10, 2}},
        text = "Deal {d1} damage and weaken it. Turns: {2}.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Weaken(b, t, v[2]) end, share = 0.5},
    allout = {name = "Everything You Have", grow = {"Damage"}, cost = 1, x = true, aim = true, school = "phys", anim = "attack", v = {{8}, {11}, {15}},
        text = "Spend all Energy: {1} damage for each, plus Power twice. With 3 it stuns.",
        play = function(E, b, v, t, x) E.Hit(b, t, v[1] * x, "phys"); if x >= 3 then E.Stun(b, t) end end},
    digin = {name = "Planted Feet", cost = 1, anim = "cast", hold = true, v = {{7}, {10}, {14}},
        text = "Gain {1} Guard. Stays in hand until used.", play = function(E, b, v) E.Guard(b, v[1]) end},
    stomp = {name = "Heel Stamp", cost = 1, school = "phys", anim = "attack", v = {{3, 2}, {4, 3}, {6, 4}},
        text = "Deal {d1} damage to all enemies. Every later hit on them does {2} more.",
        play = function(E, b, v) E.HitAll(b, v[1], "phys"); each(b, function(i) E.Sunder(b, i, v[2]) end) end},
    wind = {name = "Bind the Wound", cost = 1, anim = "cast", once = true, v = {{6}, {9}, {13}},
        text = "Heal {1} health. Draw 1 card.", play = function(E, b, v) E.Heal(b, v[1]); E.Draw(b, 1) end},
    momentum = {name = "Warming Up", cost = 1, aim = true, school = "phys", anim = "attack", v = {{4, 2}, {6, 2}, {8, 3}},
        text = "Deal {d1} damage, {2} more for each turn before this one, six at most.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + v[2] * min(6, b.turn - 1), "phys") end},
    dare = {name = "Call Them Out", cost = 0, anim = "cast", once = true, v = {{2}, {3}, {4}},
        text = "Gain {1} Power, draw 1 card. Enemies gain 1 Power.",
        play = function(E, b, v) E.Power(b, v[1]); E.Draw(b, 1); each(b, function(i) E.FoePower(b, i, 1) end) end},
    -- Selwyn
    echo = {name = "Written Twice", cost = 1, anim = "cast", v = {{4}, {7}, {11}},
        text = "Gain {1} Guard. Your next ability is used again when your next turn starts.",
        play = function(E, b, v) E.Guard(b, v[1]); b.echo = (b.echo == true and 1 or b.echo or 0) + 1 end},
    spark = {name = "Spark", cost = 0, aim = true, school = "fire", anim = "cast", token = true, hold = true, v = {{3, 1}, {5, 1}, {7, 2}},
        text = "Deal {d1} Fire damage and apply {2} Burn. Gone after one use.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "fire"); E.Dot(b, t, "burn", v[2]) end, share = 0.5},
    sparks = {name = "Handful of Sparks", cost = 1, anim = "cast", v = {{2}, {3}, {4}},
        text = "Put {1} Sparks, which cost 0, in your hand.", play = function(E, b, v, t, x, n, rank) E.Make(b, "spark", v[1], rank) end},
    frostarmor = {name = "Hoar Coat", cost = 2, anim = "cast", last = true, v = {{3}, {4}, {6}},
        text = "Each turn, gain {1} Guard and chill the first monster that hits you.",
        play = function(E, b, v) E.Guard(b, v[1]) end, turn = function(E, b, v) E.Guard(b, v[1]) end,
        hurt = function(E, b, v, i, n) if n == 1 then E.Chill(b, i, 1) end end},
    living = {name = "Stray Embers", cost = 1, anim = "cast", last = true, v = {{2}, {3}, {4}},
        text = "Each Fire ability you use also applies {1} Burn to a random enemy.", play = function() end,
        used = function(E, b, v, id) local i = D.CARDS[id].school == "fire" and other(E, b); if i then E.Dot(b, i, "burn", v[1]) end end},
    combust = {name = "Burn It Out", cost = 1, aim = true, school = "fire", anim = "cast", v = {{4, 2}, {6, 3}, {8, 4}},
        text = "Deal {d1} Fire damage, {2} more per Burn. Uses up its Burn.",
        play = function(E, b, v, t) local e = b.e[t]; local n = e.burn; e.burn = 0; E.Hit(b, t, v[1] + v[2] * n, "fire") end},
    icicles = {name = "Three Icicles", cost = 1, aim = true, school = "frost", anim = "cast", many = true, v = {{3}, {4}, {6}},
        text = "Deal {d1} Frost damage three times.", play = function(E, b, v, t) for _ = 1, 3 do E.Hit(b, t, v[1], "frost") end end},
    icestorm = {name = "Empty the Cloud", grow = {"Damage"}, cost = 1, x = true, school = "frost", anim = "cast", v = {{8}, {11}, {15}},
        text = "Spend all Energy. All enemies take {1} Frost damage for each, and 1 Chill.",
        play = function(E, b, v, t, x) E.HitAll(b, v[1] * x, "frost"); each(b, function(i) E.Chill(b, i, 1) end) end},
    snap = {name = "Sudden Frost", cost = 0, aim = true, school = "frost", anim = "cast", once = true, v = {{1, 3}, {1, 6}, {2, 8}},
        text = "Gain {2} Guard. Apply {1} Chill.", play = function(E, b, v, t) E.Chill(b, t, v[1]); E.Guard(b, v[2]) end},
    stored = {name = "Saved for Later", cost = 0, anim = "cast", hold = true, once = true, v = {{1, 1}, {1, 2}, {1, 3}},
        text = "Gain {1} Energy, {2} more if you kept it a turn. Stays in hand until used.",
        play = function(E, b, v) local kept = b.held.stored or 0; b.held.stored = max(0, kept - 1); E.Energy(b, v[1] + (kept > 0 and v[2] or 0)) end},
    phoenix = {name = "Warm Ashes", cost = 2, aim = true, school = "fire", anim = "cast", once = true, v = {{12, 6}, {17, 9}, {23, 13}},
        text = "Deal {d1} Fire damage and heal {2} health.", play = function(E, b, v, t) E.Hit(b, t, v[1], "fire"); E.Heal(b, v[2]) end},
    runes = {name = "Circle of Runes", cost = 1, grow = {"Guard", "Each card"}, anim = "cast", v = {{2, 2}, {4, 2}, {7, 3}},
        text = "Gain {1} Guard, and {2} more for each other card in your hand.", play = function(E, b, v) E.Guard(b, v[1] + v[2] * #b.hand) end},
    -- Tazji
    vanish = {name = "Gone", grow = {"Hits"}, cost = 2, costs = {2, 1, 1}, anim = "cast", once = true, v = {{1}, {1}, {2}},
        text = "Until your next turn, hits on you miss. Number of hits: {1}.", play = function(E, b, v) E.Dodge(b, v[1]) end},
    hidden = {name = "Belt Knife", cost = 0, aim = true, school = "phys", anim = "attack", token = true, hold = true, v = {{3, 1}, {5, 1}, {7, 2}},
        text = "Deal {d1} damage and apply {2} Bleed. Gone after one use.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Dot(b, t, "bleed", v[2]) end, share = 0.5},
    sleeves = {name = "Loaded Belt", grow = {"Knives"}, cost = 1, anim = "cast", v = {{1}, {2}, {3}},
        text = "Take a Belt Knife for each living enemy, and {1} more. They cost 0.",
        play = function(E, b, v, t, x, n, rank) E.Make(b, "hidden", v[1] + E.Living(b), rank) end},
    coat = {name = "Tainted Edge", cost = 1, anim = "cast", last = true, v = {{3}, {4}, {6}},
        text = "The first hit you land each turn applies {1} Poison.", play = function() end,
        land = function(E, b, v, i, n) -- the first monster that is still standing; every copy counts on that hit
            if b.e[i].hp > 0 and (b.coated or n) == n then b.coated = n; E.Dot(b, i, "poison", v[1]) end end},
    rot = {name = "It Spreads", cost = 1, aim = true, school = "nature", anim = "cast", v = {{4}, {7}, {10}},
        text = "Apply {1} Poison, then spread its Poison to all other enemies.",
        play = function(E, b, v, t)
            E.Dot(b, t, "poison", v[1])
            local n = b.e[t].poison
            for i, e in ipairs(b.e) do if i ~= t and e.poison < n then E.Dot(b, i, "poison", n - e.poison, true) end end
        end},
    flurry = {name = "Everywhere at Once", cost = 1, x = true, school = "phys", anim = "attack", many = true, v = {{5}, {7}, {9}},
        text = "Spend all Energy. For each, hit random enemies twice for {d1}.",
        play = function(E, b, v, t, x) for _ = 1, x * 2 do local i = other(E, b); if i then E.Hit(b, i, v[1], "phys") end end end},
    pocket = {name = "Light Fingers", cost = 0, aim = true, school = "phys", anim = "attack", once = true, v = {{4, 6}, {6, 9}, {9, 14}},
        text = "Deal {d1} damage. Steal {2} gold if it is Poisoned or Weakened.",
        play = function(E, b, v, t) local e = b.e[t]; local open = e.poison > 0 or e.weak > 0; E.Hit(b, t, v[1], "phys"); if open then E.Steal(b, v[2]) end end},
    quick = {name = "Palm a Card", cost = 0, anim = "cast", once = true, v = {{2}, {3}, {4}},
        text = "Take the top {1} cards of your discard pile.", play = function(E, b, v) E.Retrieve(b, v[1]) end},
    patient = {name = "Wait for It", cost = 1, aim = true, school = "shadow", anim = "attack", hold = true, v = {{7}, {10}, {14}},
        text = "Deal {d1} Shadow damage, double if it isn't about to hit you. Stays in hand.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "shadow", E.Harmless(b, t) and 2 or 1) end},
    hamstring = {name = "Low Cut", cost = 1, aim = true, school = "phys", anim = "attack", v = {{5, 1}, {7, 2}, {10, 3}},
        text = "Deal {d1} damage and weaken it. Turns: {2}.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Weaken(b, t, v[2]) end},
    dance = {name = "Never Still", cost = 1, anim = "cast", last = true, v = {{6}, {9}, {13}},
        text = "The third ability you use each turn gives you {1} Guard.", play = function() end,
        used = function(E, b, v) if b.played == 3 then E.Guard(b, v[1]) end end},
    heart = {name = "Between the Ribs", cost = 2, aim = true, school = "phys", anim = "attack", v = {{17}, {24}, {32}},
        text = "Deal {d1} damage, and as much more as its Poison.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + b.e[t].poison, "phys") end},
    -- Special moves; the three steps are for the three lands
    blow = {name = "Mountain Blow", cost = 0, action = true, aim = true, school = "phys", anim = "attack", v = {{12, 1}, {17, 2}, {22, 3}},
        text = "Deal {d1} damage. Every later hit on it does {2} more.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Sunder(b, t, v[2]) end},
    iron = {name = "Nothing Hurts", grow = {"Guard", "Armor"}, cost = 0, action = true, anim = "cast", v = {{12, 1}, {16, 1}, {20, 2}},
        text = "Gain {1} Guard. This fight, +{2} Armor and resistances. Shake off Poison and Weaken.",
        play = function(E, b, v) b.h.poison, b.h.weak = 0, 0; E.Guard(b, v[1]); E.Toughen(b, v[2]) end},
    inferno = {name = "Open the Furnace", cost = 0, action = true, school = "fire", anim = "cast", v = {{9, 3}, {12, 4}, {16, 6}},
        text = "Deal {d1} Fire damage and apply {2} Burn to all enemies.",
        play = function(E, b, v) E.HitAll(b, v[1], "fire"); each(b, function(i) E.Dot(b, i, "burn", v[2]) end) end},
    freeze = {name = "Stillwater", stuns = true, cost = 0, action = true, aim = true, school = "frost", anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard and freeze an enemy. It loses its next move.",
        play = function(E, b, v, t) E.Guard(b, v[1]); E.Stun(b, t, "Frozen") end},
    storm = {name = "Steel Weather", cost = 0, action = true, school = "phys", anim = "attack", many = true, v = {{4}, {5}, {7}},
        text = "Deal {d1} damage to all enemies three times.",
        play = function(E, b, v) for _ = 1, 3 do E.HitAll(b, v[1], "phys") end end},
    shade = {name = "Not There", grow = {"Hits", "Cards"}, cost = 0, action = true, anim = "cast", v = {{2, 2}, {2, 3}, {3, 3}},
        text = "Until your next turn, {1} hits on you miss. Draw {2} cards.",
        play = function(E, b, v) E.Dodge(b, v[1]); E.Draw(b, v[2]) end},
    -- Orrun
    mace = {name = "Stone Mace", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6, 1}, {9, 1}, {12, 2}},
        text = "Deal {d1} damage, {2} more for each idol you have.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + v[2] * idols(b), "phys") end},
    ward = {name = "Drum Ward", cost = 1, anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    bolt = {name = "Skyfire Bolt", grow = {"Damage", "Second"}, cost = 1, aim = true, school = "nature", anim = "cast", v = {{6, 3}, {8, 5}, {11, 7}},
        text = "Deal {d1} Nature damage, and {d2} to one other enemy.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "nature"); local o = other(E, b, t); if o then E.Hit(b, o, v[2], "nature") end end},
    ember = {name = "Ember Idol", cost = 1, anim = "cast", last = true, idol = true, school = "fire", v = {{2}, {3}, {4}},
        text = "Each turn, deal {d1} Fire damage to all enemies.",
        play = function(E, b, v) E.HitAll(b, v[1], "fire") end, turn = function(E, b, v) E.HitAll(b, v[1], "fire") end},
    chain = {name = "Leaping Spark", grow = {"Damage", "Others"}, cost = 2, aim = true, school = "nature", anim = "cast", v = {{14, 8}, {19, 11}, {25, 15}},
        text = "Deal {d1} Nature damage, and {d2} to all other enemies.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "nature"); each(b, function(i) if i ~= t then E.Hit(b, i, v[2], "nature") end end) end},
    stone = {name = "Stone Idol", cost = 2, anim = "cast", last = true, idol = true, v = {{2, 1}, {4, 1}, {6, 1}},
        text = "Each turn, gain {1} Guard, {2} more for each idol you have.",
        play = function(E, b, v) E.Guard(b, v[1] + v[2] * idols(b)) end, turn = function(E, b, v) E.Guard(b, v[1] + v[2] * idols(b)) end},
    spring = {name = "Spring Idol", cost = 2, anim = "cast", last = true, idol = true, v = {{2}, {3}, {4}},
        text = "Each turn, heal {1} health.",
        play = function(E, b, v) E.Heal(b, v[1]) end, turn = function(E, b, v) E.Heal(b, v[1]) end},
    clap = {name = "Ground Thunder", cost = 1, school = "nature", anim = "attack", v = {{4, 1}, {6, 1}, {8, 2}},
        text = "Deal {d1} Nature damage to all enemies. Weaken them. Turns: {2}.",
        play = function(E, b, v) E.HitAll(b, v[1], "nature"); each(b, function(i) E.Weaken(b, i, v[2]) end) end},
    shock = {name = "Rising Fist", cost = 2, aim = true, school = "nature", anim = "cast", once = true, v = {{7}, {11}, {16}},
        text = "Deal {d1} Nature damage and stun it.", play = function(E, b, v, t) E.Hit(b, t, v[1], "nature"); E.Stun(b, t) end},
    drum = {name = "Drum Call", cost = 1, anim = "cast", v = {{4}, {6}, {9}},
        text = "Gain {1} Guard. Draw 1 card, 2 if you have an idol.",
        play = function(E, b, v) E.Guard(b, v[1]); E.Draw(b, idols(b) > 0 and 2 or 1) end},
    overload = {name = "Wake the Idols", cost = 1, x = true, school = "nature", anim = "cast", v = {{5}, {8}, {11}},
        text = "Spend all Energy. All enemies take {d1} Nature damage. Idols act once for each.",
        play = function(E, b, v, t, x) E.HitAll(b, v[1], "nature"); for _ = 1, x do E.Lasting(b, "turn", "idol") end end},
    lava = {name = "Ember Boulder", cost = 2, aim = true, school = "fire", anim = "cast", v = {{12, 4}, {15, 6}, {19, 8}},
        text = "Deal {d1} Fire damage and apply {2} Burn.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "fire"); E.Dot(b, t, "burn", v[2]) end},
    rain = {name = "Kind Rain", cost = 2, anim = "cast", once = true, v = {{7, 6}, {10, 8}, {13, 11}},
        text = "Heal {1} health. Gain {2} Guard.", play = function(E, b, v) E.Heal(b, v[1]); E.Guard(b, v[2]) end},
    stormt = {name = "Storm Idol", cost = 2, anim = "cast", last = true, idol = true, school = "nature", v = {{2}, {3}, {4}},
        text = "Your abilities also deal {d1} Nature damage to a random enemy.",
        play = function() end, used = function(E, b, v) local i = other(E, b); if i then E.Hit(b, i, v[1], "nature") end end,
        wake = function(E, b, v) local i = other(E, b); if i then E.Hit(b, i, v[1], "nature") end end},
    rock = {name = "Stonewrap", cost = 1, aim = true, school = "phys", anim = "attack", v = {{5, 4}, {7, 6}, {9, 9}},
        text = "Deal {d1} damage. Gain {2} Guard.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Guard(b, v[2]) end},
    fury = {name = "Idols' Anger", cost = 1, aim = true, school = "nature", anim = "cast", v = {{5, 4}, {7, 5}, {9, 7}},
        text = "Deal {d1} Nature damage, {2} more for each idol you have.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + v[2] * idols(b), "nature") end},
    static = {name = "Hair on End", grow = {"Energy"}, cost = 0, anim = "cast", once = true, v = {{1}, {2}, {3}},
        text = "Gain 1 Energy for each idol you have, up to {1}.", play = function(E, b, v) local n = min(v[1], idols(b)); if n > 0 then E.Energy(b, n) end end},
    frost = {name = "Cold Palm", cost = 1, aim = true, school = "frost", anim = "cast", v = {{5, 1}, {8, 1}, {11, 2}},
        text = "Deal {d1} Frost damage and apply {2} Chill.", play = function(E, b, v, t) E.Hit(b, t, v[1], "frost"); E.Chill(b, t, v[2]) end},
    rift = {name = "Splitting Earth", cost = 2, school = "phys", anim = "attack", once = true, v = {{13, 3}, {18, 4}, {24, 5}},
        text = "Deal {d1} damage to all enemies. Later hits on them do {2} more.",
        play = function(E, b, v) E.HitAll(b, v[1], "phys"); each(b, function(i) E.Sunder(b, i, v[2]) end) end},
    pack = {name = "Howl for Help", grow = {"Bites"}, cost = 1, anim = "cast", v = {{1}, {2}, {3}},
        text = "Take {1} Wolf Bites, plus one for each idol. They cost 0.",
        play = function(E, b, v, t, x, n, rank) E.Make(b, "wolf", v[1] + idols(b), rank) end},
    wolf = {name = "Wolf Bite", cost = 0, aim = true, school = "nature", anim = "cast", token = true, hold = true, v = {{5}, {7}, {10}},
        text = "Deal {d1} Nature damage. Gone after one use.", play = function(E, b, v, t) E.Hit(b, t, v[1], "nature") end, share = 0.5},
    rush = {name = "Tailwind Swing", cost = 1, aim = true, school = "phys", anim = "attack", hold = true, v = {{10}, {14}, {18}},
        text = "Deal {d1} damage. Stays in hand until used.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    thorn = {name = "Thorn Idol", cost = 1, anim = "cast", last = true, idol = true, school = "nature", v = {{3}, {5}, {7}},
        text = "When a monster hits you, it takes {d1} Nature damage.",
        play = function() end, hurt = function(E, b, v, i) E.Hit(b, i, v[1], "nature") end,
        wake = function(E, b, v) local i = other(E, b); if i then E.Hit(b, i, v[1], "nature") end end},
    eye = {name = "Calm Center", grow = {"Cards"}, cost = 2, costs = {2, 1, 1}, anim = "cast", last = true, v = {{1}, {1}, {2}},
        text = "After your first ability each turn, draw {1}.", play = function() end,
        used = function(E, b, v) if b.played == 1 then E.Draw(b, v[1]) end end},
    -- Maelis
    shot = {name = "Swift Arrow", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6, 2}, {9, 2}, {12, 3}},
        text = "Deal {d1} damage, {2} more if it is marked.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + (b.e[t].sunder > 0 and v[2] or 0), "phys") end},
    side = {name = "Sidestep", cost = 1, anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    mark = {name = "Prey Mark", cost = 0, aim = true, anim = "cast", v = {{1}, {2}, {3}},
        text = "Mark it: every later hit on it does {1} more.", play = function(E, b, v, t) E.Sunder(b, t, v[1]) end},
    owl = {name = "Owl Strike", cost = 1, aim = true, school = "phys", anim = "cast", v = {{5, 1}, {7, 1}, {9, 2}},
        text = "Deal {d1} damage and weaken it. Turns: {2}.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Weaken(b, t, v[2]) end},
    opening = {name = "First Arrow", cost = 1, aim = true, school = "phys", anim = "attack", v = {{8, 7}, {11, 10}, {15, 13}},
        text = "Deal {d1} damage, {2} more if it is at full health.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + (b.e[t].hp >= b.e[t].max and v[2] or 0), "phys") end},
    volley = {name = "Arrow Fan", cost = 1, school = "phys", anim = "attack", many = true, v = {{3}, {4}, {6}},
        text = "Deal {d1} damage to all enemies twice.", play = function(E, b, v) E.HitAll(b, v[1], "phys"); E.HitAll(b, v[1], "phys") end},
    barbed = {name = "Hooked Arrow", cost = 1, aim = true, school = "phys", anim = "attack", v = {{4, 4}, {5, 6}, {7, 8}},
        text = "Deal {d1} damage and apply {2} Bleed.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Dot(b, t, "bleed", v[2]) end},
    firearrow = {name = "Pitch Arrow", cost = 1, aim = true, school = "fire", anim = "attack", v = {{4, 3}, {6, 4}, {8, 6}},
        text = "Deal {d1} Fire damage and apply {2} Burn.", play = function(E, b, v, t) E.Hit(b, t, v[1], "fire"); E.Dot(b, t, "burn", v[2]) end},
    tumble = {name = "Roll Clear", cost = 1, anim = "cast", v = {{6}, {8}, {11}},
        text = "Gain {1} Guard. Draw 1 card if any enemy is marked.",
        play = function(E, b, v) E.Guard(b, v[1]); for _, e in ipairs(b.e) do if e.hp > 0 and e.sunder > 0 then E.Draw(b, 1); return end end end},
    screech = {name = "Owl Screech", cost = 1, school = "phys", anim = "cast", v = {{1, 3}, {2, 4}, {2, 8}},
        text = "Deal {d2} damage to all enemies and weaken them. Turns: {1}.",
        play = function(E, b, v) E.HitAll(b, v[2], "phys"); each(b, function(i) E.Weaken(b, i, v[1]) end) end},
    pin = {name = "Pin the Cloak", cost = 2, aim = true, school = "phys", anim = "attack", once = true, v = {{7}, {11}, {16}},
        text = "Deal {d1} damage and stun it.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Stun(b, t) end},
    arrows = {name = "Dark with Arrows", cost = 2, school = "phys", anim = "attack", once = true, many = true, v = {{5}, {7}, {10}},
        text = "Deal {d1} damage to all enemies three times.", play = function(E, b, v) for _ = 1, 3 do E.HitAll(b, v[1], "phys") end end},
    nocked = {name = "Nocked Arrow", cost = 1, aim = true, school = "phys", anim = "attack", hold = true, v = {{9}, {12}, {16}},
        text = "Deal {d1} damage. Stays in hand until used.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    night = {name = "Night Owl", cost = 2, anim = "cast", last = true, school = "phys", v = {{7}, {10}, {14}},
        text = "Each turn, the owl deals {d1} damage to the weakest enemy.",
        play = owl, turn = owl},
    keen = {name = "Patient Eyes", cost = 2, costs = {2, 1, 1}, anim = "cast", last = true, v = {{1}, {1}, {2}},
        text = "Each turn, later hits on all enemies do {1} more.",
        play = eyes, turn = eyes},
    double = {name = "Two Strings", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6}, {8}, {11}},
        text = "Deal {d1} damage. The second arrow does it again as your next turn starts.",
        play = function(E, b, v, t, x) E.Hit(b, t, v[1], "phys"); if x ~= "again" then b.later = b.later or {}; b.later[#b.later + 1] = {id = "double", t = t, x = "again"} end end},
    kill = {name = "Last Arrow", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6}, {8}, {11}},
        text = "Deal {d1} damage. Triple if it is below a third of its health.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys", b.e[t].hp * 3 < b.e[t].max and 3 or 1) end},
    camo = {name = "Leaf Cover", grow = {"Guard"}, cost = 2, anim = "cast", once = true, v = {{2, 1}, {5, 1}, {9, 1}},
        text = "Gain {1} Guard. The next hit on you before your next turn misses.", play = function(E, b, v) E.Guard(b, v[1]); E.Dodge(b, v[2]) end},
    quiver = {name = "Full Quiver", cost = 1, anim = "cast", v = {{5}, {6}, {7}},
        text = "Fill your hand up to {1} cards with Loose Arrows, which cost 0.",
        play = function(E, b, v, t, x, n, rank) E.Make(b, "arrow", max(0, v[1] - #b.hand), rank) end},
    arrow = {name = "Loose Arrow", cost = 0, aim = true, school = "phys", anim = "attack", token = true, hold = true, v = {{3}, {5}, {7}},
        text = "Deal {d1} damage. Gone after one use.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end, share = 0.5},
    rico = {name = "Off the Rocks", cost = 1, aim = true, school = "phys", anim = "attack", many = true, v = {{5}, {7}, {10}},
        text = "Deal {d1} damage, then again to a random enemy.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); local o = other(E, b); if o then E.Hit(b, o, v[1], "phys") end end},
    snare = {name = "Loop Snare", cost = 1, anim = "cast", last = true, school = "phys", v = {{3, 2}, {5, 3}, {7, 4}},
        text = "First monster to hit you each turn: {d1} damage, {2} Bleed.",
        play = function() end, hurt = function(E, b, v, i, n) if n == 1 then E.Hit(b, i, v[1], "phys"); E.Dot(b, i, "bleed", v[2]) end end},
    steady = {name = "Hold Your Breath", cost = 1, anim = "cast", once = true, v = {{2}, {3}, {4}},
        text = "Gain {1} Power for this fight. Draw 1 card.", play = function(E, b, v) E.Power(b, v[1]); E.Draw(b, 1) end},
    cloak = {name = "Feather Cloak", cost = 2, anim = "cast", once = true, v = {{10, 1}, {14, 1}, {18, 2}},
        text = "Gain {1} Guard. This fight, +{2} Armor and resistances.",
        play = function(E, b, v) E.Guard(b, v[1]); E.Toughen(b, v[2]) end},
    tempest = {name = "The Whole Sky", cost = 0, action = true, school = "nature", anim = "cast", many = true, v = {{6}, {8}, {10}},
        text = "Deal {d1} Nature damage to all enemies twice.", play = function(E, b, v) E.HitAll(b, v[1], "nature"); E.HitAll(b, v[1], "nature") end},
    drums = {name = "Ancestors' Drum", cost = 0, action = true, anim = "cast", v = {{8, 2}, {11, 2}, {14, 3}},
        text = "Heal {1} health. Gain {2} Power.", play = function(E, b, v) E.Heal(b, v[1]); E.Power(b, v[2]) end},
    dive = {name = "Owl Dive", stuns = true, cost = 0, action = true, aim = true, school = "phys", anim = "cast", v = {{10}, {14}, {18}},
        text = "Deal {d1} damage and stun it.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Stun(b, t) end},
    hail = {name = "Empty the Quiver", cost = 0, action = true, school = "phys", anim = "attack", v = {{6, 2}, {9, 2}, {12, 3}},
        text = "Deal {d1} damage to all enemies. Draw {2} cards.", play = function(E, b, v) E.HitAll(b, v[1], "phys"); E.Draw(b, v[2]) end},
    -- Dorrin. Light is kept until it is spent, up to E.LIGHT.
    dawn = {name = "Dawn Hammer", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6, 1}, {9, 1}, {12, 2}},
        text = "Deal {d1} damage. Gather {2} Light.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Light(b, v[2]) end},
    shieldup = {name = "Raise the Shield", cost = 1, anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end},
    verdict = {name = "Sunlit Verdict", cost = 1, aim = true, school = "fire", anim = "cast", v = {{4, 3}, {6, 4}, {8, 5}},
        text = "Spend all Light. Deal {d1} Fire damage, {2} more for each.",
        play = function(E, b, v, t) E.Hit(b, t, v[1] + v[2] * E.Shine(b), "fire") end},
    hymn = {name = "Low Hymn", cost = 1, anim = "cast", v = {{2, 4}, {3, 6}, {4, 8}},
        text = "Gather {1} Light. Gain {2} Guard.", play = function(E, b, v) E.Light(b, v[1]); E.Guard(b, v[2]) end},
    hands = {name = "Warm Hands", cost = 1, anim = "cast", once = true, v = {{4, 2}, {6, 3}, {9, 4}},
        text = "Spend all Light. Heal {1} health, {2} more for each.", play = function(E, b, v) E.Heal(b, v[1] + v[2] * E.Shine(b)) end},
    daybreak = {name = "Ring of Dawn", cost = 2, school = "fire", anim = "cast", v = {{9, 1}, {13, 2}, {18, 2}},
        text = "Deal {d1} Fire damage to all enemies. Gather {2} Light.", play = function(E, b, v) E.HitAll(b, v[1], "fire"); E.Light(b, v[2]) end},
    door = {name = "Door Slam", cost = 2, aim = true, school = "phys", anim = "attack", once = true, v = {{7}, {11}, {16}},
        text = "Deal {d1} damage and stun it.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Stun(b, t) end},
    oath = {name = "Stone Oath", cost = 1, anim = "cast", last = true, v = {{1, 2}, {1, 4}, {2, 5}},
        text = "Each turn, gather {1} Light and gain {2} Guard.",
        play = function(E, b, v) E.Light(b, v[1]); E.Guard(b, v[2]) end, turn = function(E, b, v) E.Light(b, v[1]); E.Guard(b, v[2]) end},
    judge = {name = "Weigh the Deed", cost = 1, aim = true, school = "phys", anim = "attack", v = {{7}, {10}, {13}},
        text = "Deal {d1} damage. Double if it is weakened.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys", b.e[t].weak > 0 and 2 or 1) end},
    glare = {name = "Noon Glare", cost = 1, school = "fire", anim = "cast", v = {{4, 1}, {6, 1}, {8, 2}},
        text = "Deal {d1} Fire damage to all enemies. Weaken them. Turns: {2}.",
        play = function(E, b, v) E.HitAll(b, v[1], "fire"); each(b, function(i) E.Weaken(b, i, v[2]) end) end},
    lastdoor = {name = "The Last Door", cost = 2, anim = "cast", v = {{12, 1}, {16, 1}, {20, 2}},
        text = "Gain {1} Guard, {2} more for each Light you hold.", play = function(E, b, v) E.Guard(b, v[1] + v[2] * b.h.light) end},
    sunfall = {name = "Falling Sun", cost = 2, aim = true, school = "fire", anim = "cast", v = {{15}, {21}, {28}},
        text = "Deal {d1} Fire damage. If you hold 4 Light, spend 4 to do it again.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "fire"); if b.h.light >= 4 and b.e[t].hp > 0 then E.Shine(b, 4); E.Hit(b, t, v[1], "fire") end end},
    mail = {name = "Bright Mail", cost = 1, anim = "cast", last = true, school = "fire", v = {{3}, {5}, {7}},
        text = "When a monster hits you, it takes {d1} Fire damage.", play = function() end, hurt = function(E, b, v, i) E.Hit(b, i, v[1], "fire") end},
    wash = {name = "Clean Water", cost = 1, anim = "cast", v = {{5}, {8}, {11}},
        text = "Gain {1} Guard. End your Poison and Weakness. Draw 1 card.",
        play = function(E, b, v) b.h.poison, b.h.weak = 0, 0; E.Guard(b, v[1]); E.Draw(b, 1) end},
    blessing = {name = "Father's Blessing", cost = 1, anim = "cast", once = true, v = {{2, 1}, {3, 1}, {4, 2}},
        text = "Gain {1} Power for this fight. Gather {2} Light.", play = function(E, b, v) E.Power(b, v[1]); E.Light(b, v[2]) end},
    thrown = {name = "Far Hammer", grow = {"Damage", "Second"}, cost = 1, aim = true, school = "phys", anim = "attack", v = {{7, 4}, {10, 6}, {13, 9}},
        text = "Deal {d1} damage, and {d2} to one other enemy.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); local o = other(E, b, t); if o then E.Hit(b, o, v[2], "phys") end end},
    breakday = {name = "Break of Day", cost = 1, x = true, anim = "cast", v = {{5}, {8}, {10}},
        text = "Spend all Energy. For each, gather 1 Light and gain {1} Guard.",
        play = function(E, b, v, t, x) E.Light(b, x); E.Guard(b, v[1] * x) end},
    anvil = {name = "Anvil Song", cost = 1, aim = true, school = "phys", anim = "attack", v = {{4, 2}, {6, 3}, {8, 4}},
        text = "Deal {d1} damage. Every later hit on it does {2} more.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Sunder(b, t, v[2]) end},
    lamp = {name = "Miner's Lamp", cost = 0, anim = "cast", once = true, v = {{1}, {2}, {4}},
        text = "Gather {1} Light. Draw 1 card.", play = function(E, b, v) E.Light(b, v[1]); E.Draw(b, 1) end},
    shelter = {name = "Under One Shield", cost = 1, anim = "cast", hold = true, v = {{8}, {11}, {15}},
        text = "Gain {1} Guard. Stays in hand until used.", play = function(E, b, v) E.Guard(b, v[1]) end},
    burnish = {name = "Burnish", cost = 1, anim = "cast", last = true, v = {{2}, {3}, {4}},
        text = "Whenever you gather Light, gain {1} Guard.", play = function() end, light = function(E, b, v) E.Guard(b, v[1]) end},
    nostep = {name = "Not One Step", cost = 2, anim = "cast", once = true, v = {{10, 1}, {14, 1}, {18, 2}},
        text = "Gain {1} Guard. This fight, +{2} Armor and resistances.", play = function(E, b, v) E.Guard(b, v[1]); E.Toughen(b, v[2]) end},
    pillar = {name = "Pillar of Noon", cost = 3, school = "fire", anim = "cast", once = true, v = {{15, 2}, {21, 3}, {28, 4}},
        text = "Deal {d1} Fire damage to all enemies, {2} more for each Light you hold.",
        play = function(E, b, v) E.HitAll(b, v[1] + v[2] * b.h.light, "fire") end},
    debt = {name = "Old Debt", grow = {"At most"}, cost = 1, aim = true, school = "phys", anim = "attack", v = {{10}, {15}, {22}},
        text = "Deal as much damage as you have Guard, up to {1}.",
        play = function(E, b, v, t) E.Hit(b, t, min(v[1], b.h.guard), "phys") end},
    daylight = {name = "Full Daylight", cost = 0, action = true, school = "fire", anim = "cast", v = {{8, 3}, {11, 4}, {14, 5}},
        text = "Deal {d1} Fire damage to all enemies. Gather {2} Light.",
        play = function(E, b, v) E.HitAll(b, v[1], "fire"); E.Light(b, v[2]) end},
    wound = {name = "Hand on the Wound", cost = 0, action = true, anim = "cast", v = {{7, 6}, {10, 8}, {13, 11}},
        text = "Heal {1} health. Gain {2} Guard.", play = function(E, b, v) E.Heal(b, v[1]); E.Guard(b, v[2]) end},
    -- Fenna. While she is Wild her hits do E.WILD more; what mends works better while she is Calm.
    rake = {name = "Raking Claw", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6, 2}, {9, 2}, {12, 3}},
        text = "Deal {d1} damage. While Wild, apply {2} Bleed.",
        play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); if b.h.wild > 0 then E.Dot(b, t, "bleed", v[2]) end end},
    bark = {name = "Rough Bark", cost = 1, anim = "cast", v = {{6, 1}, {9, 1}, {12, 2}},
        text = "Gain {1} Guard, {2} more while Calm.", play = function(E, b, v) E.Guard(b, v[1] + (b.h.wild > 0 and 0 or v[2])) end},
    letgo = {name = "Let Go", cost = 1, aim = true, school = "phys", anim = "attack", v = {{5}, {8}, {11}},
        text = "Turn Wild, then deal {d1} damage.", play = function(E, b, v, t) E.Wild(b, 1); E.Hit(b, t, v[1], "phys") end},
    seed = {name = "Sleeping Seed", cost = 1, aim = true, school = "nature", anim = "cast", v = {{3, 2}, {5, 3}, {7, 4}},
        text = "Deal {d1} Nature damage and apply {2} Poison.", play = function(E, b, v, t) E.Hit(b, t, v[1], "nature"); E.Dot(b, t, "poison", v[2]) end},
    breathe = {name = "Breathe Out", cost = 1, anim = "cast", v = {{8, 2}, {11, 3}, {14, 4}},
        text = "Gain {1} Guard. If you are Wild, turn Calm and heal {2}.",
        play = function(E, b, v) E.Guard(b, v[1]); if b.h.wild > 0 then E.Wild(b, 0); E.Heal(b, v[2]) end end},
    roots = {name = "Grabbing Roots", cost = 2, aim = true, school = "nature", anim = "cast", once = true, v = {{7}, {11}, {16}},
        text = "Deal {d1} Nature damage and stun it.", play = function(E, b, v, t) E.Hit(b, t, v[1], "nature"); E.Stun(b, t) end},
    coldmoon = {name = "Cold Moon", cost = 1, anim = "cast", last = true, v = {{2}, {3}, {4}},
        text = "Turn Wild. Being Wild adds {1} more to your hits.", play = function(E, b, v) b.h.moon = b.h.moon + v[1]; E.Wild(b, 1) end},
    burr = {name = "Burr Burst", cost = 1, school = "nature", anim = "cast", v = {{3, 1}, {4, 2}, {6, 3}},
        text = "Deal {d1} Nature damage and apply {2} Poison to all enemies.",
        play = function(E, b, v) E.HitAll(b, v[1], "nature"); each(b, function(i) E.Dot(b, i, "poison", v[2]) end) end},
    leap = {name = "Long Leap", cost = 2, aim = true, school = "phys", anim = "attack", v = {{17, 4}, {23, 6}, {31, 8}},
        text = "Deal {d1} damage, {2} more while Wild.", play = function(E, b, v, t) E.Hit(b, t, v[1] + (b.h.wild > 0 and v[2] or 0), "phys") end},
    moss = {name = "Moss Bed", cost = 2, anim = "cast", last = true, v = {{2, 3}, {3, 4}, {4, 5}},
        text = "Each turn, heal {1} if you are Calm, or gain {2} Guard if you are Wild.",
        play = function(E, b, v) if b.h.wild > 0 then E.Guard(b, v[2]) else E.Heal(b, v[1]) end end,
        turn = function(E, b, v) if b.h.wild > 0 then E.Guard(b, v[2]) else E.Heal(b, v[1]) end end},
    sap = {name = "Bitter Sap", cost = 1, aim = true, school = "nature", anim = "cast", v = {{4}, {6}, {8}},
        text = "Apply {1} Poison. Half as much again if it bleeds.",
        play = function(E, b, v, t) E.Dot(b, t, "poison", floor(v[1] * (b.e[t].bleed > 0 and 1.5 or 1))) end},
    tooth = {name = "Tooth and Nail", cost = 1, aim = true, school = "phys", anim = "attack", many = true, v = {{3}, {4}, {6}},
        text = "Deal {d1} damage three times.", play = function(E, b, v, t) for _ = 1, 3 do E.Hit(b, t, v[1], "phys") end end},
    bloom = {name = "Everything Blooms", cost = 2, school = "nature", anim = "cast", once = true, v = {{6}, {10}, {14}},
        text = "Deal {d1} Nature damage to all enemies. Their Poison doubles.",
        play = function(E, b, v) E.HitAll(b, v[1], "nature"); each(b, function(i) if b.e[i].poison > 0 then E.Dot(b, i, "poison", b.e[i].poison, true) end end) end},
    fur = {name = "Thick Fur", cost = 1, anim = "cast", v = {{6}, {9}, {12}},
        text = "Gain {1} Guard. Draw 1 card if you are Wild.", play = function(E, b, v) E.Guard(b, v[1]); if b.h.wild > 0 then E.Draw(b, 1) end end},
    scent = {name = "Blood Scent", cost = 1, aim = true, school = "phys", anim = "attack", v = {{6, 5}, {8, 7}, {11, 10}},
        text = "Deal {d1} damage, {2} more if it bleeds.", play = function(E, b, v, t) E.Hit(b, t, v[1] + (b.e[t].bleed > 0 and v[2] or 0), "phys") end},
    dandelion = {name = "Dandelion Storm", cost = 2, school = "nature", anim = "cast", v = {{9, 1}, {13, 1}, {17, 2}},
        text = "Deal {d1} Nature damage to all enemies. Weaken them. Turns: {2}.",
        play = function(E, b, v) E.HitAll(b, v[1], "nature"); each(b, function(i) E.Weaken(b, i, v[2]) end) end},
    oak = {name = "Old Oak", cost = 2, anim = "cast", last = true, v = {{4}, {6}, {8}},
        text = "Each turn, gain {1} Guard.", play = function(E, b, v) E.Guard(b, v[1]) end, turn = function(E, b, v) E.Guard(b, v[1]) end},
    muzzle = {name = "Red Muzzle", cost = 1, aim = true, school = "phys", anim = "attack", once = true, v = {{7, 4}, {10, 5}, {14, 7}},
        text = "Deal {d1} damage. Heal {2} health.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys"); E.Heal(b, v[2]) end},
    instinct = {name = "Instinct", cost = 1, anim = "cast", last = true, grow = {"Cards"}, v = {{1, 2}, {1, 4}, {2, 4}},
        text = "When you turn Wild or Calm, draw {1} and gain {2} Guard.", play = function() end, shift = function(E, b, v) E.Draw(b, v[1]); E.Guard(b, v[2]) end},
    creep = {name = "Strangler Vine", cost = 1, anim = "cast", last = true, school = "nature", v = {{1}, {2}, {3}},
        text = "Each turn, apply {1} Poison to all enemies.",
        play = function(E, b, v) each(b, function(i) E.Dot(b, i, "poison", v[1], true) end) end, turn = function(E, b, v) each(b, function(i) E.Dot(b, i, "poison", v[1], true) end) end},
    hunter = {name = "Patient Hunter", cost = 1, aim = true, school = "phys", anim = "attack", hold = true, v = {{9}, {12}, {16}},
        text = "Deal {d1} damage. Stays in hand until used.", play = function(E, b, v, t) E.Hit(b, t, v[1], "phys") end},
    tear = {name = "Tear Open", cost = 1, aim = true, school = "phys", anim = "attack", v = {{5}, {8}, {12}},
        text = "Deal {d1} damage, 1 more for each Bleed on it.", play = function(E, b, v, t) E.Hit(b, t, v[1] + b.e[t].bleed, "phys") end},
    fullmoon = {name = "Moon Over Water", cost = 1, anim = "cast", once = true, v = {{1}, {2}, {3}},
        text = "Turn Wild. Gain {1} Power for this fight.", play = function(E, b, v) E.Wild(b, 1); E.Power(b, v[1]) end},
    well = {name = "Still Well", cost = 1, anim = "cast", once = true, v = {{5, 3}, {8, 4}, {11, 6}},
        text = "Heal {1} health, {2} more while Calm. End your Poison and Weakness.",
        play = function(E, b, v) b.h.poison, b.h.weak = 0, 0; E.Heal(b, v[1] + (b.h.wild > 0 and 0 or v[2])) end},
    hunt = {name = "The Hunt Is On", cost = 0, action = true, school = "phys", anim = "attack", many = true, v = {{5}, {7}, {9}},
        text = "Turn Wild. Deal {d1} damage to all enemies twice.",
        play = function(E, b, v) E.Wild(b, 1); E.HitAll(b, v[1], "phys"); E.HitAll(b, v[1], "phys") end},
    grove = {name = "Hush of the Grove", cost = 0, action = true, anim = "cast", v = {{7, 8}, {10, 10}, {13, 13}},
        text = "Turn Calm. Heal {1} health. Gain {2} Guard.", play = function(E, b, v) E.Wild(b, 0); E.Heal(b, v[1]); E.Guard(b, v[2]) end},
}
-- How many times the hero's Power counts in one hit of this ability.
function D.Share(id)
    local c = D.CARDS[id]
    return c.share or c.many and 0.5 or c.aim and (c.x or c.cost >= 2) and 2 or 1
end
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
    sunhammer = {slot = "weapon", name = "Sunhead Hammer", s = {power = {1, 2, 3, 5}}, up = {power = 1}},
    mattock = {slot = "weapon", name = "Miner's Mattock", s = {power = {1, 1, 2, 3}, health = {2, 6, 10, 16}}, up = {power = 1, health = 2}},
    rootwood = {slot = "weapon", name = "Rootwood Staff", s = {power = {1, 2, 3, 5}}, up = {power = 1}},
    sickle = {slot = "weapon", name = "Moon Sickle", s = {power = {1, 1, 2, 3}, health = {2, 6, 10, 16}}, up = {power = 1, health = 2}},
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
    fang = {slot = "trinket", name = "Wolf Fang", s = {fang = {2, 4, 6, 9}}, up = {fang = 2}, text = "The first hit of your abilities each turn does {fang} more damage."},
    heart = {slot = "trinket", name = "Stone Heart", s = {heart = {7, 10, 14, 19}}, up = {heart = 3}, text = "Your special moves also give you {heart} Guard."},
    drum = {slot = "trinket", name = "War Drum", s = {drum = {1, 2, 3, 3}, health = {0, 5, 5, 12}}, up = {health = 4}, text = "The Special meter starts each fight {drum} fuller."},
    tooth = {slot = "trinket", name = "Blood Tooth", s = {tooth = {2, 3, 4, 6}}, up = {tooth = 1}, text = "Heal {tooth} whenever an enemy dies."},
    thorn = {slot = "trinket", name = "Thorn Ring", s = {thorn = {2, 3, 4, 6}}, up = {thorn = 1}, text = "Enemies that hit you take {thorn} damage."},
    feather = {slot = "trinket", name = "Crow Feather", s = {feather = {1, 1, 2, 3}}, up = {feather = 1}, text = "Your Burn, Bleed and Poison are {feather} stronger."},
}
D.ITEM_ORDER = {"axe", "maul", "staff", "orb", "daggers", "claws", "helm_fire", "helm_frost", "helm_nature", "helm_shadow", "chest_fire", "chest_frost",
    "chest_nature", "chest_shadow", "boots_iron", "boots_frost", "boots_nature", "boots_shadow", "fang", "heart", "drum", "tooth", "thorn", "feather", "totem", "sticks", "longbow", "recurve", "sunhammer", "mattock", "rootwood", "sickle"}

---------------------------------------------------------------------------
-- Monsters. They repeat their moves in order, starting anywhere.
-- weak takes half as much again from that school, tough a third less.
-- A boss with a loop keeps the moves after it for later: once it has lost half
-- its health it says so, and makes one of them after the move it is showing.
---------------------------------------------------------------------------
D.FOES = {
    gnoll = {name = "Gnoll Raider", hp = 23, weak = "fire", moves = {
        {name = "Bone Knife", n = 8, school = "phys"}, {name = "Frenzy", n = 4, times = 2, school = "phys"}, {name = "Howl", buff = 2}}},
    spinner = {name = "Venom Spinner", hp = 40, weak = "fire", tough = "nature", moves = {
        {name = "Venom Spit", n = 6, school = "nature", poison = 3}, {name = "Bite", n = 11, school = "nature"}, {name = "Harden", guard = 9}}},
    goblin = {name = "Goblin Bomber", hp = 19, weak = "frost", tough = "fire", moves = {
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
    hydra = {name = "Threejaw", hp = 200, boss = true, loop = 4, wounded = "All three heads turn to look at you", weak = "fire", moves = {
        {name = "Three Bites", n = 9, times = 3, school = "phys"}, {name = "Acid Spit", n = 16, school = "nature", poison = 4},
        {name = "Regrow", guard = 20, buff = 2}, {name = "Tidal Crush", n = 30, school = "frost"},
        {name = "Drag Under", n = 13, times = 2, school = "nature", poison = 5}}},
    gate = {name = "The Hungry Gate", hp = 146, boss = true, loop = 4, wounded = "The portcullis tears loose from its rails", weak = "fire", moves = {
        {name = "Slam Shut", n = 15, school = "phys"}, {name = "Red Dust", n = 12, school = "nature", weaken = 1},
        {name = "Wind the Winch", guard = 12, buff = 2}, {name = "Two Chains", n = 9, times = 2, school = "phys"},
        {name = "Swallow the Road", n = 23, school = "phys", buff = 2}}},
    kiln = {name = "The Kiln Widow", hp = 140, boss = true, loop = 5, wounded = "The kiln cracks and glows white", weak = "frost", moves = {
        {name = "Ash Rake", n = 16, school = "fire"}, {name = "Smoke Veil", guard = 10, weaken = 1}, {name = "Falling Pots", n = 6, times = 3, school = "phys"},
        {name = "Stoke the Fire", buff = 2}, {name = "Open Door", n = 20, school = "fire"},
        {name = "Shards Everywhere", n = 6, times = 4, school = "fire", buff = 1}}},
    heron = {name = "Old Stilts", hp = 205, boss = true, loop = 5, wounded = "Old Stilts spreads both wings", weak = "fire", moves = {
        {name = "Stands Very Still", wait = true}, {name = "Spear Beak", n = 38, school = "phys"}, {name = "Wing Gale", n = 12, times = 2, school = "frost"},
        {name = "Drowned Lantern", n = 16, school = "shadow", weaken = 2}, {name = "Shake the Moss", guard = 16, buff = 2},
        {name = "Storm of Feathers", n = 7, times = 4, school = "frost", weaken = 1}}},
    bell = {name = "Ossavel, the Bell Wyrm", short = "Ossavel", hp = 310, boss = true, loop = 6, wounded = "The bell in its ribs begins to swing", weak = "frost", tough = "shadow", moves = {
        {name = "Rib Rake", n = 12, times = 2, school = "phys"}, {name = "Toll", n = 22, school = "shadow"}, {name = "Bronze Coils", guard = 16, buff = 1},
        {name = "The Bell Swings Back", wait = true}, {name = "Last Toll", n = 42, school = "shadow"}, {name = "Grave Hum", n = 16, school = "frost", weaken = 2},
        {name = "Midnight Peal", n = 7, times = 4, school = "shadow", buff = 2}, {name = "Broken Clapper", n = 26, school = "phys", guard = 30},
        {name = "Call the Drowned Bells", n = 20, school = "frost", poison = 6}}},
}

D.STEPS = 16
D.PLACES = {"Red Canyon", "Red Canyon", "Red Canyon", "Red Canyon", "The Canyon Gate", "Rust Keep", "Rust Keep", "Rust Keep", "Rust Keep",
    "Rust Keep", "Sunken Wilds", "Sunken Wilds", "Sunken Wilds", "The Black Pool", "The Last Climb", "The Shattered Summit"}
-- 1 the canyon, 2 the keep, 3 the wilds and what follows
function D.Land(step) return step <= 5 and 1 or step <= 10 and 2 or 3 end
function D.Back(step) return step == D.STEPS and "bg_boss" or ({"bg_canyon", "bg_keep", "bg_wilds"})[D.Land(step)] end
D.GROUPS = {
    {{"gnoll", "gnoll"}, {"spinner"}, {"goblin", "gnoll"}, {"goblin", "goblin"}, {"wight"}, {"hexer"}},
    {{"wight", "hexer"}, {"goblin", "hexer"}, {"wight", "goblin"}, {"spinner", "hexer"}, {"gnoll", "gnoll", "goblin"},
        {"wight", "wight"}, {"gnoll", "hexer", "gnoll"}, {"spinner", "goblin"}},
    {{"stalker", "stalker"}, {"shaman", "stalker"}, {"shaman", "spinner"}, {"stalker", "hexer"}, {"shaman", "goblin", "goblin"},
        {"stalker", "gnoll", "gnoll"}, {"shaman", "shaman"}, {"wight", "stalker"}},
}
D.ELITES = {{"golem", "ogre"}, {"golem", "ogre"}, {"treant", "ogre", "treant"}}
-- who may wait at each boss stop; the map says which one it is
D.BOSSES = {[5] = {"gate", "kiln"}, [14] = {"hydra", "heron"}, [16] = {"bell"}}

---------------------------------------------------------------------------
-- Chance meetings on the road. Each choice does its work on the run through
-- the Engine and returns what happened. can = when it may be picked, need = the
-- health it costs, which the hero has to have.
---------------------------------------------------------------------------
D.EVENTS = {
    statue = {icon = "guard", name = "The Toppled Colossus", text = "A stone giant lies face down across the road. Two red gems still burn in its eyes, and rainwater has pooled in its open hand.", options = {
        {need = 8, "Pry out the gems", "Lose 8 health. Gain 45 gold.", function(E, run) E.Harm(run, 8); run.gold = run.gold + 45; return "The stone bites back, but the gems are yours. +45 gold." end},
        {"Drink from the hand", "Heal a quarter of your health.", function(E, run) return "The water is cold and clean. You heal " .. E.Mend(run, 0.25) .. " health." end}}},
    forge = {icon = "forge", name = "The Cold Forge", text = "Someone left this smithy in a hurry. The coals are still warm under the ash, and good tools hang on the wall.", options = {
        {"Work the coals", "Forge one piece you are wearing, for free.", function(E, run) return "Sparks fly. You now wear " .. E.FreeForge(run) .. "." end, can = function(E, run) return E.CanFreeForge(run) end},
        {"Sell the tools", "Gain 15 gold.", function(E, run) run.gold = run.gold + 15; return "A passing trader pays 15 gold for the lot." end}}},
    soldier = {icon = "phys", name = "The Old Soldier", text = "A grey veteran sits by a small fire and looks you over. \"You hold that weapon wrong,\" the stranger says. \"Come here.\"", options = {
        {need = 7, "Spar", "Lose 7 health. A random ability gains a rank.", function(E, run) E.Harm(run, 7); return "Bruised and wiser. " .. E.FreeTrain(run) end, can = function(E, run) return E.CanFreeTrain(run) end},
        {"Swap stories", "Learn a new ability.", function(E, run) return "One story is worth remembering. You learn " .. E.FreeLearn(run) .. "." end},
        {"Share the meal", "Heal 15% of your health.", function(E, run) return "Plain stew, good company. You heal " .. E.Mend(run, 0.15) .. " health." end}}},
    chest = {icon = "gold", name = "The Chained Chest", text = "A heavy chest hangs from a dead tree by four chains. Something inside is scratching at the lid.", options = {
        {need = 14, "Break it open", "Lose 14 health. Gain a Rare piece of gear.", function(E, run) E.Harm(run, 14); return "Claws, teeth, then silence. You take " .. E.FreeItem(run, 3) .. "." end},
        {"Shake it", "Gain an Uncommon piece of gear.", function(E, run) return "Something falls out through a crack: " .. E.FreeItem(run, 2) .. "." end}}},
    dice = {face = "face_goblin", name = "Three Goblins, Two Dice", text = "Three goblins are playing dice on a barrel lid. They make room for you before you have said a word.", options = {
        {"Play a round", "Stake 30 gold. Even odds to win 110.", function(E, run)
            run.gold = run.gold - 30
            if E.Rand(run, 2) == 1 then run.gold = run.gold + 110; return "Double sixes! You walk off with 110 gold before they can count." end
            return "The dice were never going to like you. Your 30 gold is gone."
        end, can = function(E, run) return run.gold >= 30 end},
        {"Watch their hands", "Gain 18 gold.", function(E, run) run.gold = run.gold + 18; return "You spot the loaded die. They pay you 18 gold to keep quiet." end}}},
    stone = {icon = "shadow", name = "The Whispering Stone", text = "A black stone stands alone on the plain. It knows your name, and it offers a trade.", options = {
        {"Give it a memory", "Forget one of your basic attacks. Heal 15% of your health.", function(E, run) return "You can't recall what you gave. You forget one " .. E.FreeForget(run) .. " and heal " .. E.Mend(run, 0.15) .. " health." end,
            can = function(E, run) return #run.deck > 7 and run.deck[1] == D.HEROES[run.hero].deck[1] end},
        {need = 9, "Listen", "Lose 9 health. A random ability gains a rank.", function(E, run) E.Harm(run, 9); return "It hurts to hear. " .. E.FreeTrain(run) end, can = function(E, run) return E.CanFreeTrain(run) end},
        {"Walk on", "Gain nothing, lose nothing.", function() return "The whispering fades behind you." end}}},
    courier = {icon = "health", name = "The Lost Courier", text = "A courier sits in the ditch with a twisted ankle and a sealed satchel. The next camp is an hour away, uphill.", options = {
        {need = 6, "Carry the courier", "Lose 6 health. Gain 25 gold and a piece of gear.", function(E, run) E.Harm(run, 6); run.gold = run.gold + 25; return "At the camp you are paid 25 gold and given " .. E.FreeItem(run, 1) .. "." end},
        {"Deliver the satchel", "Gain 28 gold.", function(E, run) run.gold = run.gold + 28; return "The letter was a love poem. You are paid 28 gold." end}}},
    rest = {icon = "health", name = "Make Camp", text = "The fire is lit and nothing is hunting you tonight. There is time for one thing before you sleep.", options = {
        {"Sleep until morning", "Heal.", function(E, run) return "You wake up rested. You heal " .. E.Sleep(run) .. " health." end, can = function(E, run) return run.hp < run.max or not E.CanFreeTrain(run) and #run.deck <= E.LEAST end},
        {"Practice", "Choose an ability. It gains a rank.", function(E, run, id) return E.Practice(run, id) end, pick = "train", can = function(E, run) return E.CanFreeTrain(run) end},
        {"Let something go", "Choose a card. Forget it.", function(E, run, id) return E.LetGo(run, id) end, pick = "forget", can = function(E, run) return #run.deck > E.LEAST end}}},
}
D.EVENT_ORDER = {"statue", "forge", "soldier", "chest", "dice", "stone", "courier"}

---------------------------------------------------------------------------
-- Before the first stop the hero picks one of three of these.
---------------------------------------------------------------------------
D.START = {name = "Before You Set Out", icon = "train", text = "The road to the Shattered Summit is long. You have time to prepare for one thing only."}
D.BOONS = {
    purse = {"Empty the war chest", "Gain 40 gold.", function(E, run) run.gold = run.gold + 40; return "You leave with a heavy purse. +40 gold." end},
    drill = {"Drill until dawn", "Your basic attack starts at Rank 2.", function(E, run) local id = D.HEROES[run.hero].deck[1]; run.ranks[id] = 2; return D.CARDS[id].name .. " is now Rank 2." end},
    books = {"Read the old books", "Learn two new abilities. Both start at Rank 2.", function(E, run) return "Two pages stay with you: " .. E.FreeLearn(run, 2) .. " and " .. E.FreeLearn(run, 2) .. "." end},
    keepsake = {"Take a keepsake", "Gain an Uncommon trinket.", function(E, run) return "You hang it from your belt: " .. E.FreeItem(run, 2, "trinket") .. "." end},
    feast = {"Eat like a giant", "+7 Health for this run.", function(E, run) E.Extra(run, "health", 7); return "You can barely stand, but nothing will knock you over. +7 Health." end},
    light = {"Travel light", "Forget one basic attack and one basic Guard ability.", function(E, run)
        local d = D.HEROES[run.hero].deck
        E.Drop(run, d[1]); E.Drop(run, d[4]); E.Lessen(run, d[1]); E.Lessen(run, d[4])
        return "Less to carry, less to think about. You forget one " .. D.CARDS[d[1]].name .. " and one " .. D.CARDS[d[4]].name .. "."
    end},
    smith = {"Call in a favor", "Forge your weapon and boots once.", function(E, run) return "The smith owed you. You now wear " .. E.FreeForge(run) .. " and " .. E.FreeForge(run) .. "." end},
    pact = {"Sign the blood pact", "+2 Power for this run, but 6 less Health.", function(E, run) E.Extra(run, "power", 2); E.Extra(run, "health", -6); return "The ink is red and the pen was sharp. +2 Power, -6 Health." end},
}
D.BOON_ORDER = {"purse", "drill", "books", "keepsake", "feast", "light", "smith", "pact"}

---------------------------------------------------------------------------
-- What sets one champion apart from the next.
---------------------------------------------------------------------------
D.TRAITS = {
    plated = {name = "Plated", text = "Gains Guard each time it acts.", tint = {0.8, 0.88, 1}},
    furious = {name = "Furious", text = "Hits for 1 more each time it acts.", tint = {1, 0.74, 0.7}},
    barbed = {name = "Barbed", text = "You lose 1 health each time you hit it.", tint = {0.95, 0.9, 0.66}},
    leeching = {name = "Leeching", text = "Heals for half the damage it deals.", tint = {0.9, 0.72, 1}},
    hulking = {name = "Hulking", text = "Has a fifth more health.", tint = {0.78, 1, 0.76}},
}
D.TRAIT_ORDER = {"plated", "furious", "barbed", "leeching", "hulking"}

-- Each War Rank adds its line to all those before it.
D.WAR = {"Champions always have a trait.", "The last two bosses have a trait.", "Resting heals a third less.", "You heal half as much on the way to a boss.", "From stop 6 on, one monster in every fight has a trait.",
    "The first boss has a trait too.", "Bosses change their plan earlier, at two thirds of their health.", "From stop 6 on, champions and bosses hit a tenth harder."}
