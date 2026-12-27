-- Pocket Murloc: the pet itself. Pure Lua, no UI, so tests can drive it.
-- All timers count "pet seconds": real seconds while you play, a share of
-- them while you are logged out (see settings.awayPace).
local ADDON, ns = ...
local Sim = {}
ns.Sim = Sim
local Clamp, Fire = ns.Clamp, ns.Fire
local rand = math.random

Sim.MAX = 4                 -- hearts
Sim.CALL_LIMIT = 10 * 60    -- an ignored call becomes a care mistake after this
Sim.EGG_TIME = 75
Sim.STARVE_LIMIT = 60 * 60  -- online minutes at zero hunger before it gives up
Sim.SICK_LIMIT = 45 * 60
-- Set by the UI: happyRate (rubber duck), rest (resting at an inn).
Sim.mods = {happyRate = 1, rest = false}

-- hunger/happy = seconds per heart lost; awake/sleep = nap cycle;
-- until_ = pet age at which the next stage starts.
Sim.STAGES = {
    baby  = {title = "Mrrglet", until_ = 12 * 60,  hunger = 5 * 60,  happy = 5 * 60,  awake = 8 * 60,  sleep = 2 * 60, weight = 5,  poop = {3 * 60, 6 * 60}},
    child = {title = "Fryling", until_ = 70 * 60,  hunger = 9 * 60,  happy = 8 * 60,  awake = 25 * 60, sleep = 4 * 60, weight = 10, poop = {7 * 60, 13 * 60}},
    teen  = {title = "Finling", until_ = 210 * 60, hunger = 13 * 60, happy = 11 * 60, awake = 40 * 60, sleep = 6 * 60, weight = 20, poop = {9 * 60, 16 * 60}},
    adult = {title = "Adult",                      hunger = 16 * 60, happy = 14 * 60, awake = 50 * 60, sleep = 8 * 60, weight = 30, poop = {11 * 60, 19 * 60}},
}
Sim.ORDER = {"egg", "baby", "child", "teen", "adult"}

Sim.FORMS = {
    oracle  = {name = "Tidecaller", weight = 26, blurb = "Wise and graceful. Raised with near-perfect care."},
    warrior = {name = "Mrgler",     weight = 30, blurb = "A proud little warrior. Solid, honest care."},
    chubby  = {name = "Gorgemaw",   weight = 45, blurb = "Round and content. Maybe a few too many snacks."},
    bog     = {name = "Bogfin",     weight = 22, blurb = "Scrappy and tough. Grew up hungry or sick too often."},
    rascal  = {name = "Grumblefin", weight = 28, blurb = "A cheeky troublemaker. Spoiled and undisciplined."},
    secret  = {name = "Pearlfin",   weight = 27, blurb = "A legend of the tides! Flawless care, perfect manners and plenty of tricks.", secret = true},
}
Sim.FORM_ORDER = {"oracle", "warrior", "chubby", "bog", "rascal", "secret"}
Sim.FORM_HINTS = {
    oracle = "Almost no care mistakes, lots of discipline.",
    warrior = "Solid, everyday care.",
    chubby = "Spoil it with snacks.",
    bog = "Let it go hungry or sick too often.",
    rascal = "Never discipline it.",
    secret = "Perfect care and three tricks, gen 2 or later.",
}

-- Family traits: every egg inherits one from each parent, or gets one at random.
Sim.TRAITS = {
    bigEater   = {name = "Big eater",   text = "Gets hungry 15% slower."},
    earlyRiser = {name = "Early riser", text = "Naps are 30% shorter."},
    sweetTooth = {name = "Sweet tooth", text = "Snacks give extra happiness."},
    sporty     = {name = "Sporty",      text = "Earns 3 extra shells per game."},
    tidy       = {name = "Tidy",        text = "Poops less often."},
    hardy      = {name = "Hardy",       text = "Rarely gets sick."},
    cheerful   = {name = "Cheerful",    text = "Gets bored 15% slower."},
    clever     = {name = "Clever",      text = "Learns tricks faster."},
}
Sim.TRAIT_ORDER = {"bigEater", "earlyRiser", "sweetTooth", "sporty", "tidy", "hardy", "cheerful", "clever"}

Sim.TRICKS = {
    {key = "wave",  name = "Wave",  pose = "wave"},
    {key = "dance", name = "Dance", pose = "danceA"},
    {key = "bow",   name = "Bow",   pose = "bow"},
}

Sim.WISH_TIME = 30 * 60

local function has(p, trait) return p.traits and (p.traits[1] == trait or p.traits[2] == trait) end
Sim.Has = has

-- kind: meal fills hunger, snack fills happy. cost nil = always available.
Sim.FOODS = {
    {key = "fish",    name = "Grilled Fish", kind = "meal",  hunger = 1, weight = 1, item = 1},
    {key = "berry",   name = "Seaberry",     kind = "snack", happy = 1,  weight = 2, item = 5},
    {key = "catch",   name = "Fresh Catch",  kind = "meal",  hunger = 2, happy = 1, weight = 1, item = 1, fished = true},
    {key = "chowder", name = "Clam Chowder", kind = "meal",  hunger = 2, happy = 0.5, weight = 2, item = 2, cost = 6},
    {key = "crawdad", name = "Crawdad Tail", kind = "meal",  hunger = 1, happy = 0.5, weight = 1, item = 3, cost = 4},
    {key = "kelp",    name = "Kelp Wrap",    kind = "meal",  hunger = 1, weight = -1, item = 4, cost = 5},
    {key = "snail",   name = "Honey Snail",  kind = "snack", happy = 2,  weight = 3, item = 6, cost = 6},
    {key = "candy",   name = "Coral Candy",  kind = "snack", happy = 1,  weight = 1, item = 7, cost = 3},
    {key = "fizz",    name = "Bubble Fizz",  kind = "snack", happy = 1,  hunger = 0.5, weight = 1, item = 8, cost = 4},
}
-- Holiday treats: on sale in the Feed menu only while the holiday runs.
Sim.HOLIDAY_FOODS = {
    {key = "pie",    name = "Pumpkin Pie",      kind = "snack", happy = 2, weight = 2, item2 = "pie",    holiday = "hallows"},
    {key = "apple",  name = "Candy Apple",      kind = "snack", happy = 1, hunger = 0.5, weight = 1, item2 = "apple", holiday = "hallows"},
    {key = "ginger", name = "Gingerbread Fish", kind = "snack", happy = 2, weight = 2, item2 = "gingerbread", holiday = "winterveil"},
    {key = "cocoa",  name = "Hot Cocoa",        kind = "meal",  hunger = 1, happy = 1, weight = 1, item2 = "cocoa", holiday = "winterveil"},
}
-- Real items fed from your bags (see Bags.lua).
Sim.REAL_FOODS = {
    {key = "realfish", name = "Raw fish",   kind = "meal", hunger = 1.5, happy = 0.5, weight = 1},
    {key = "rarefish", name = "Rare fish",  kind = "meal", hunger = 1.5, happy = 1.5, weight = 1},
    {key = "realfood", name = "Food",       kind = "meal", hunger = 1,   weight = 1},
}
-- Tastes: every murloc secretly loves one of these and hates another.
Sim.TASTE_FOODS = {"fish", "berry", "chowder", "crawdad", "kelp", "snail", "candy", "fizz"}

-- Bond: grows with good care, shrinks with care mistakes (0-100).
Sim.BOND_LEVELS = {
    {at = 0,  name = "Shy"},
    {at = 15, name = "Friendly"},   -- runs over and waves when you open the device
    {at = 40, name = "Buddy"},      -- new idle tricks (spins and happy hops)
    {at = 75, name = "Best friend"},-- hearts when you come back, follows your cursor
}
Sim.BOND_GAIN = {feed = 1, play = 1.5, clean = 0.5, medicine = 1.5, pat = 0.5, train = 0.75, scold = 0.5, treat = 0.5}
function Sim.BondLevel(p)
    local b, lvl = p.bond or 0, 1
    for i, l in ipairs(Sim.BOND_LEVELS) do if b >= l.at then lvl = i end end
    return lvl, Sim.BOND_LEVELS[lvl]
end
-- A care action: bond grows (more when the need was real) and others hear of it.
function Sim.Care(p, kind, needed)
    local before = Sim.BondLevel(p)
    local gain = (Sim.BOND_GAIN[kind] or 0.5) * (needed and 1.5 or 1)
    if p.stage == "baby" then gain = gain * 1.5 end
    p.bond = math.min(100, (p.bond or 0) + gain)
    local after = Sim.BondLevel(p)
    Fire("CARE", p, kind, needed)
    if after > before then Fire("BOND", p, after) end
end

Sim.FOOD = {}
for _, list in ipairs({Sim.FOODS, Sim.HOLIDAY_FOODS, Sim.REAL_FOODS}) do
    for _, f in ipairs(list) do Sim.FOOD[f.key] = f end
end

-- Call keys and which kind of care mistake ignoring them costs.
Sim.CALLS = {
    hungry  = {kind = "phys", text = "is hungry"},
    unhappy = {kind = "ment", text = "is bored and lonely"},
    sick    = {kind = "phys", text = "is sick"},
    lights  = {kind = "ment", text = "can't sleep with the lights on"},
    fake    = {kind = "ment", text = "is calling for attention"},
}
Sim.CALL_ORDER = {"sick", "hungry", "unhappy", "lights", "fake"}

local function between(r) return r[1] + rand() * (r[2] - r[1]) end

-- parents: list of trait lists from the parent(s); each passes one on.
-- Colour variants. Five starter eggs; pairing two murlocs of different
-- colours can give a special colour; any egg can hatch a rare one.
-- tint multiplies the greyscale skin layer (nil = the natural green).
Sim.VARIANTS = {
    reef     = {name = "Reef",     starter = true},
    coral    = {name = "Coral",    starter = true, tint = {1.00, 0.45, 0.42}, egg = 1},
    deepsea  = {name = "Deepsea",  starter = true, tint = {0.35, 0.55, 1.00}, egg = 2},
    sandy    = {name = "Sandy",    starter = true, tint = {1.00, 0.78, 0.38}, egg = 3},
    dusk     = {name = "Dusk",     starter = true, tint = {0.70, 0.45, 1.00}, egg = 4},
    -- specials, only from pairing two colours
    sunset   = {name = "Sunset",   tint = {1.00, 0.58, 0.22}, mark = {1.00, 0.92, 0.55, 0.55}, from = {"coral", "sandy"}},
    seafoam  = {name = "Seafoam",  tint = {0.45, 1.00, 0.85}, mark = {1.00, 1.00, 1.00, 0.45}, from = {"deepsea", "sandy"}},
    orchid   = {name = "Orchid",   tint = {1.00, 0.45, 0.90}, mark = {1.00, 0.85, 1.00, 0.5}, from = {"coral", "deepsea"}},
    midnight = {name = "Midnight", tint = {0.28, 0.32, 0.75}, mark = {0.75, 0.85, 1.00, 0.9, true}, from = {"deepsea", "dusk"}},
    pearl    = {name = "Pearl",    tint = {1.00, 0.97, 0.92}, mark = {1.00, 0.85, 0.95, 0.55, true, "_marks2"}, from = {"sandy", "dusk"}},
    -- very rare: pair two specials
    abyss    = {name = "Abyss",    tint = {0.32, 0.28, 0.42}, mark = {0.30, 1.00, 0.90, 0.85, true, "_marks2"}, rare = true},
}
Sim.VARIANT_ORDER = {"reef", "coral", "deepsea", "sandy", "dusk", "sunset", "seafoam", "orchid", "midnight",
                     "pearl", "abyss"}
Sim.STARTERS = {"reef", "coral", "deepsea", "sandy", "dusk"}
Sim.SHINY_CHANCE = 1 / 50     -- any egg: a sparkly "shiny" murloc
Sim.SPECIAL_CHANCE = 0.7
Sim.ABYSS_CHANCE = 0.5

function Sim.Variant(p) return Sim.VARIANTS[p and p.variant or "reef"] or Sim.VARIANTS.reef end
function Sim.Tint(key) local v = Sim.VARIANTS[key or "reef"]; return v and v.tint end
function Sim.Mark(key) local v = Sim.VARIANTS[key or "reef"]; return v and v.mark end

-- The special a pair of colours makes, if any.
function Sim.SpecialOf(a, b)
    for _, key in ipairs(Sim.VARIANT_ORDER) do
        local f = Sim.VARIANTS[key].from
        if f and ((f[1] == a and f[2] == b) or (f[1] == b and f[2] == a)) then return key end
    end
end

-- The colour of the next egg from its parents (b = the mate's colour).
-- Same + same keeps it; the listed pairs usually make their special; two
-- specials can make a very rare Abyss; otherwise one parent's colour.
function Sim.EggVariant(a, b, roll)
    roll = roll or rand()
    a = Sim.VARIANTS[a or ""] and a or "reef"
    if not b or not Sim.VARIANTS[b] then return a end
    if a == b then return a end
    local va, vb = Sim.VARIANTS[a], Sim.VARIANTS[b]
    if (va.from or va.rare) and (vb.from or vb.rare) and roll < Sim.ABYSS_CHANCE then return "abyss" end
    local special = Sim.SpecialOf(a, b)
    if special and roll < Sim.SPECIAL_CHANCE then return special end
    return (roll * 10) % 1 < 0.5 and a or b
end

-- At hatching, about 1 egg in 50 is a shiny: it sparkles all its life.
function Sim.RollShiny(p, roll)
    p.shiny = (roll or rand()) < Sim.SHINY_CHANCE or nil
    return p.shiny
end

function Sim.New(gen, blessed, parents, variant)
    local traits = {}
    for _, pt in ipairs(parents or {}) do
        if #pt > 0 and #traits < 2 then
            local t = pt[rand(#pt)]
            if t ~= traits[1] then traits[#traits + 1] = t end
        end
    end
    if #traits == 0 then traits[1] = Sim.TRAIT_ORDER[rand(#Sim.TRAIT_ORDER)] end
    return {
        traits = traits, tricks = {}, wishIn = 20 * 60, wishes = 0,
        variant = Sim.VARIANTS[variant or ""] and variant or "reef",
        stage = "egg", gen = gen or 1, eggT = Sim.EGG_TIME,
        age = 0, stageAge = 0,
        hunger = Sim.MAX, happy = Sim.MAX,
        discipline = blessed and 25 or 0, weight = 5,
        poops = {}, dirtyFor = 0, sick = 0, sickFor = 0, starve = 0, snacks = 0,
        asleep = false, awakeFor = 0, sleepLeft = 0, lights = true,
        calls = {}, missed = {}, mistakes = {phys = 0, ment = 0}, total = 0,
        poopIn = 200, fakeIn = 15 * 60, lastPat = -999,
    }
end

function Sim.Stage(p) return Sim.STAGES[p.stage] end

function Sim.Title(p)
    if p.stage == "dead" then return p.title or "" end
    if p.stage == "adult" then return Sim.FORMS[p.form].name end
    local st = Sim.STAGES[p.stage]
    return st and st.title or (p.stage == "egg" and "Egg" or "")
end

function Sim.BaseWeight(p)
    if p.stage == "adult" then return math.floor(Sim.FORMS[p.form].weight * 0.8) end
    local st = Sim.STAGES[p.stage]
    return st and st.weight or 5
end

local function addWeight(p, n)
    p.weight = math.min(99, math.max(Sim.BaseWeight(p), p.weight + n))
end

local function hatch(p)
    p.stage, p.stageAge, p.age = "baby", 0, 0
    p.weight = Sim.STAGES.baby.weight
    p.hunger, p.happy = 2, 2
    p.poopIn = between(Sim.STAGES.baby.poop)
    Sim.RollShiny(p)
    local likes = Sim.TASTE_FOODS[rand(#Sim.TASTE_FOODS)]
    local hates
    -- never the free basics, so the everyday meal is never a punishment
    repeat hates = Sim.TASTE_FOODS[rand(3, #Sim.TASTE_FOODS)] until hates ~= likes
    p.likes, p.hates, p.bond = likes, hates, p.bond or 0
    Fire("HATCH", p)
end

local function chooseForm(p)
    local m = p.mistakes.phys + p.mistakes.ment
    if p.weight >= 32 then return "chubby" end
    local learned = 0
    for _, t in ipairs(Sim.TRICKS) do if (p.tricks[t.key] or 0) >= 100 then learned = learned + 1 end end
    if m == 0 and p.discipline >= 100 and learned >= 3 and p.gen >= 2 then return "secret" end
    if m <= 1 and p.discipline >= 75 then return "oracle" end
    if m >= 5 and p.mistakes.phys >= p.mistakes.ment then return "bog" end
    if p.discipline < 50 or (m >= 3 and p.mistakes.ment > p.mistakes.phys) then return "rascal" end
    return "warrior"
end
Sim.ChooseForm = chooseForm

local function evolve(p)
    local from = p.stage
    local nextStage = from == "baby" and "child" or from == "child" and "teen" or "adult"
    local oldBase = Sim.BaseWeight(p)
    p.stage, p.stageAge = nextStage, 0
    if nextStage == "adult" then
        p.form = chooseForm(p)
        local m = p.mistakes.phys + p.mistakes.ment
        -- A well-kept murloc lives about a week and a half of normal play.
        local life = (30 + 5 * math.max(0, 6 - m)) * 3600
        if p.form == "oracle" or p.form == "secret" then life = life + 6 * 3600 end
        p.adultLife = life
        p.lifespan = p.age + life
    end
    p.weight = p.weight + (Sim.BaseWeight(p) - oldBase)
    p.awakeFor = math.min(p.awakeFor, Sim.STAGES[nextStage].awake * 0.5)
    Fire("EVOLVE", p, from, nextStage)
end

function Sim.IsElder(p)
    return p.stage == "adult" and p.lifespan and p.age >= p.lifespan - (p.adultLife or 0) * 0.2
end

local function die(p, cause)
    p.title = Sim.Title(p)
    p.lastSheet = p.stage == "adult" and p.form or p.stage
    p.stage, p.cause = "dead", cause
    p.calls, p.missed = {}, {}
    Fire("DIE", p, cause)
end
Sim.Die = die

-- Which needs are calling right now.
local function needs(p)
    return {
        hungry = p.hunger <= 0.01,
        unhappy = p.happy <= 0.01,
        sick = p.sick > 0,
        lights = p.asleep and p.lights,
        fake = p.fake and not p.asleep,
    }
end

-- online: the player is logged in. Offline time is gentler: no care
-- mistakes, no sickness, no death, at most two poops.
-- canDie: settings.canDie. busy: a mini-game or menu is open (no naps then).
-- safe: you are in combat, an instance or AFK: calls wait, nothing worsens
-- into a care mistake, sickness or death until you are free again.
-- hold: you're in a dungeon or raid, so hunger, happiness and messes wait
-- for you (it still ages and naps).
function Sim.Tick(p, dt, online, canDie, busy, safe, hold)
    if safe then online = false end
    p.tricks = p.tricks or {}
    p.traits = p.traits or {}
    if p.stage == "dead" then return end
    if p.stage == "egg" then
        if p.picking then return end -- waiting for you to choose an egg
        p.eggT = p.eggT - dt
        if p.eggT <= 0 then hatch(p) end
        return
    end
    if not p.name then return end -- waiting to be named
    p.age, p.stageAge = p.age + dt, p.stageAge + dt
    local st = Sim.STAGES[p.stage]

    -- Naps.
    if p.asleep then
        p.sleepLeft = p.sleepLeft - dt
        if p.sleepLeft <= 0 then
            p.asleep, p.awakeFor = false, 0
            p.lights = true
            Fire("WAKE", p)
        end
    else
        p.awakeFor = p.awakeFor + dt
        if p.awakeFor >= st.awake and not busy then
            p.asleep, p.sleepLeft = true, st.sleep * (Sim.IsElder(p) and 1.4 or 1) * (has(p, "earlyRiser") and 0.7 or 1)
            p.fake, p.refused = nil, nil
            Fire("SLEEP", p)
        end
    end

    -- Hunger and happiness drain (not while you're in a dungeon or raid).
    local slow = (hold and 0) or (p.asleep and 0.35 or 1)
    p.hunger = math.max(0, p.hunger - dt / st.hunger * slow * (has(p, "bigEater") and 0.85 or 1))
    local bored = (p.sick > 0 and 1.5 or 1) * Sim.mods.happyRate * (has(p, "cheerful") and 0.85 or 1)
        * (Sim.mods.rest and 0.5 or 1)
    p.happy = math.max(0, p.happy - dt / st.happy * slow * bored)
    p.snacks = math.max(0, p.snacks - dt / 600)

    -- Poop.
    if not p.asleep and not hold then
        p.poopIn = p.poopIn - dt
        if p.poopIn <= 0 then
            p.poopIn = between(st.poop) * (has(p, "tidy") and 1.4 or 1)
            if #p.poops < (online and 4 or 2) then
                local x = 0.12 + rand() * 0.76
                table.insert(p.poops, {x = x})
                Fire("POOP", p, #p.poops)
            end
        end
    end
    if online and #p.poops > 0 then
        p.dirtyFor = p.dirtyFor + dt * #p.poops
        if p.dirtyFor >= 8 * 60 * (has(p, "hardy") and 1.6 or 1) and p.sick == 0 then
            p.sick, p.dirtyFor = rand() < 0.5 and 1 or 2, 0
            Fire("SICK", p, "dirty")
        end
    end

    -- Discipline tests: it calls for no reason, or refuses things.
    if p.stage ~= "baby" and p.discipline < 100 and not p.asleep and not p.fake then
        p.fakeIn = p.fakeIn - dt
        if p.fakeIn <= 0 and online then
            p.fakeIn = (12 + rand() * 13) * 60
            p.fake = true
            Fire("FAKE", p)
        end
    end

    -- Wishes: teens and adults sometimes ask for something special.
    if (p.stage == "teen" or p.stage == "adult") and not p.asleep then
        if p.wish then
            if online then p.wish.left = p.wish.left - dt end
            if p.wish.left <= 0 then
                p.wish = nil
                Fire("WISH_END", p, false)
            end
        elseif online then
            p.wishIn = (p.wishIn or 0) - dt
            if p.wishIn <= 0 then
                p.wishIn = (35 + rand() * 40) * 60
                if rand() < 0.6 then
                    local list = {}
                    for _, f in ipairs(Sim.FOODS) do if not f.fished then list[#list + 1] = f.key end end
                    p.wish = {kind = "food", key = list[rand(#list)], left = Sim.WISH_TIME}
                else
                    p.wish = {kind = "game", key = Sim.GAME_KEYS[rand(#Sim.GAME_KEYS)], left = Sim.WISH_TIME}
                end
                Fire("WISH", p)
            end
        end
    end

    -- Attention calls and care mistakes.
    local now = needs(p)
    for _, k in ipairs(Sim.CALL_ORDER) do
        if now[k] then
            if not p.calls[k] then
                p.calls[k] = 0
                Fire("CALL", p, k)
            end
            if online then p.calls[k] = p.calls[k] + dt end
            if p.calls[k] >= Sim.CALL_LIMIT and not p.missed[k] then
                p.missed[k] = true
                local kind = Sim.CALLS[k].kind
                p.mistakes[kind] = p.mistakes[kind] + 1
                p.total = p.total + 1
                if k == "fake" then p.fake = nil end
                p.bond = math.max(0, (p.bond or 0) - 6)
                Fire("MISTAKE", p, k)
            end
        elseif p.calls[k] then
            p.calls[k], p.missed[k] = nil, nil
            Fire("CALL_END", p, k)
        end
    end

    -- Growing up.
    if st.until_ and p.age >= st.until_ then evolve(p) end
    if p.stage == "adult" and not p.elder and Sim.IsElder(p) then
        p.elder = true
        Fire("ELDER", p)
    end

    -- The end, only while you are there to see it.
    if online then
        if p.sick > 0 then p.sickFor = p.sickFor + dt else p.sickFor = 0 end
        if p.hunger <= 0.01 then p.starve = p.starve + dt else p.starve = 0 end
        if canDie then
            if p.sickFor >= Sim.SICK_LIMIT then return die(p, "illness") end
            if p.starve >= Sim.STARVE_LIMIT then return die(p, "hunger") end
        end
        if p.lifespan and p.age >= p.lifespan then return die(p, "old age") end
    end
end

-- Catches up time spent logged out, in chunks.
function Sim.CatchUp(p, secs, canDie)
    secs = math.min(secs, 72 * 3600)
    while secs > 0 and p.stage ~= "dead" do
        local step = math.min(15, secs)
        Sim.Tick(p, step, false, canDie)
        secs = secs - step
        if p.stage == "baby" and not p.name then break end
    end
end

function Sim.Calling(p)
    local list = {}
    for _, k in ipairs(Sim.CALL_ORDER) do
        if p.calls[k] then list[#list + 1] = k end
    end
    return list
end

function Sim.Awake(p) return p.stage ~= "egg" and p.stage ~= "dead" and p.name and not p.asleep end

-- Actions. Each returns ok, reason.
function Sim.Feed(p, key)
    if not Sim.Awake(p) then return false, p.asleep and "asleep" or "none" end
    local food = Sim.FOOD[key]
    if p.fake then p.refused = true; return false, "refuse" end
    local wanted = p.wish and p.wish.kind == "food" and p.wish.key == key
    if food.kind == "meal" and p.hunger >= Sim.MAX - 0.05 and not wanted then return false, "full" end
    local needed = (food.kind == "meal" and p.hunger < 2) or (food.kind == "snack" and p.happy < 2)
    p.hunger = math.min(Sim.MAX, p.hunger + (food.hunger or 0))
    p.happy = math.min(Sim.MAX, p.happy + (food.happy or 0))
    addWeight(p, food.weight or 0)
    p.poopIn = math.min(p.poopIn, 90 + rand() * 120)
    if food.kind == "snack" and has(p, "sweetTooth") then p.happy = math.min(Sim.MAX, p.happy + 0.5) end
    local wished = Sim.GrantWish(p, "food", key)
    -- secret tastes: a favourite cheers it up, a hated food spoils the mood
    if key == p.likes then
        p.happy = math.min(Sim.MAX, p.happy + 1)
        local first = not p.knowLikes
        p.knowLikes = true
        Fire("TASTE", p, "love", key, first)
    elseif key == p.hates then
        p.happy = math.max(0, p.happy - 0.5)
        local first = not p.knowHates
        p.knowHates = true
        Fire("TASTE", p, "hate", key, first)
    end
    Sim.Care(p, "feed", needed)
    if food.kind == "snack" then
        p.snacks = p.snacks + 1
        if p.snacks >= (has(p, "hardy") and 7 or 5) and p.sick == 0 then
            p.sick, p.snacks = 1, 0
            Fire("SICK", p, "snacks")
            return true, "tummy"
        end
    end
    return true, wished and "wish" or nil
end

Sim.GAME_KEYS = {"which", "bubbles", "pearl", "fish", "song"}

-- A wish come true: a heart and a treat of shells (paid by the UI).
function Sim.GrantWish(p, kind, key)
    local w = p.wish
    if not w or w.kind ~= kind or w.key ~= key then return false end
    p.wish = nil
    p.wishes = (p.wishes or 0) + 1
    p.happy = math.min(Sim.MAX, p.happy + 1)
    Fire("WISH_END", p, true)
    return true
end

-- Trick lessons: each one moves the trick along; 100 = learned.
function Sim.Train(p, key)
    if not Sim.Awake(p) then return false, p.asleep and "asleep" or "none" end
    if p.fake then p.refused = true; return false, "refuse" end
    if p.sick > 0 then return false, "sick" end
    if p.stage == "baby" then return false, "young" end
    p.tricks = p.tricks or {}
    local cur = p.tricks[key] or 0
    if cur >= 100 then return true, "known" end
    local gain = 15 + rand(0, 15) + (has(p, "clever") and 12 or 0)
    p.tricks[key] = math.min(100, cur + gain)
    p.happy = math.min(Sim.MAX, p.happy + 0.25)
    addWeight(p, -1)
    Sim.Care(p, "train")
    if p.tricks[key] >= 100 then Fire("TRICK", p, key) end
    return true, p.tricks[key] >= 100 and "learned" or "progress"
end

function Sim.Learned(p)
    local n = 0
    for _, t in ipairs(Sim.TRICKS) do if ((p.tricks or {})[t.key] or 0) >= 100 then n = n + 1 end end
    return n
end

function Sim.CanPlay(p)
    if not Sim.Awake(p) then return false, p.asleep and "asleep" or "none" end
    if p.fake then p.refused = true; return false, "refuse" end
    if p.sick > 0 then return false, "sick" end
    return true
end

function Sim.Played(p, won, game)
    Sim.Care(p, "play", p.happy < 2)
    if won then p.happy = math.min(Sim.MAX, p.happy + 1) end
    addWeight(p, -1)
    return game and Sim.GrantWish(p, "game", game) or false
end

function Sim.Clean(p)
    local n = #p.poops
    p.poops, p.dirtyFor = {}, 0
    if n > 0 and p.stage ~= "egg" and p.stage ~= "dead" then Sim.Care(p, "clean", n >= 2) end
    return n
end

function Sim.CleanOne(p, i)
    table.remove(p.poops, i)
    if #p.poops == 0 then p.dirtyFor = 0 end
end

function Sim.Medicine(p)
    if p.stage == "egg" or p.stage == "dead" then return false, "none" end
    if p.sick <= 0 then return false, "healthy" end
    p.sick = p.sick - 1
    Sim.Care(p, "medicine", true)
    if p.sick == 0 then p.sickFor = 0; return true, "cured" end
    return true, "more"
end

function Sim.Lights(p)
    p.lights = not p.lights
    return p.lights
end

function Sim.Scold(p)
    if not Sim.Awake(p) then return false, "none" end
    if p.fake or p.refused then
        p.fake, p.refused = nil, nil
        p.discipline = math.min(100, p.discipline + 25)
        Sim.Care(p, "scold")
        return true
    end
    p.happy = math.max(0, p.happy - 1)
    return false, "unfair"
end

function Sim.Pat(p)
    if not Sim.Awake(p) then return false end
    if p.age - p.lastPat < 60 then return false end
    p.lastPat = p.age
    p.happy = math.min(Sim.MAX, p.happy + 0.25)
    Sim.Care(p, "pat")
    return true
end

function Sim.Memorial(p)
    return {name = p.name or "?", form = Sim.Title(p),
            age = p.age, gen = p.gen, cause = p.cause, when = time and time() or 0,
            sheet = p.lastSheet, traits = p.traits, variant = p.variant, shiny = p.shiny,
            bond = math.floor(p.bond or 0), diary = p.diary and #p.diary or 0}
end
