-- TamaWOW: the pet itself. Pure Lua, no UI, so tests can drive it.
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
Sim.mods = {happyRate = 1}  -- set by the UI (the rubber duck slows boredom)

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
}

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
Sim.FOOD = {}
for _, f in ipairs(Sim.FOODS) do Sim.FOOD[f.key] = f end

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

function Sim.New(gen, blessed)
    return {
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
    Fire("HATCH", p)
end

local function chooseForm(p)
    local m = p.mistakes.phys + p.mistakes.ment
    if p.weight >= 32 then return "chubby" end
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
        if p.form == "oracle" then life = life + 6 * 3600 end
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
function Sim.Tick(p, dt, online, canDie, busy)
    if p.stage == "dead" then return end
    if p.stage == "egg" then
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
            p.asleep, p.sleepLeft = true, st.sleep * (Sim.IsElder(p) and 1.4 or 1)
            p.fake, p.refused = nil, nil
            Fire("SLEEP", p)
        end
    end

    -- Hunger and happiness drain.
    local slow = p.asleep and 0.35 or 1
    p.hunger = math.max(0, p.hunger - dt / st.hunger * slow)
    local bored = (p.sick > 0 and 1.5 or 1) * Sim.mods.happyRate
    p.happy = math.max(0, p.happy - dt / st.happy * slow * bored)
    p.snacks = math.max(0, p.snacks - dt / 600)

    -- Poop.
    if not p.asleep then
        p.poopIn = p.poopIn - dt
        if p.poopIn <= 0 then
            p.poopIn = between(st.poop)
            if #p.poops < (online and 4 or 2) then
                local x = 0.12 + rand() * 0.76
                table.insert(p.poops, {x = x})
                Fire("POOP", p, #p.poops)
            end
        end
    end
    if online and #p.poops > 0 then
        p.dirtyFor = p.dirtyFor + dt * #p.poops
        if p.dirtyFor >= 8 * 60 and p.sick == 0 then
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
    if food.kind == "meal" and p.hunger >= Sim.MAX - 0.05 then return false, "full" end
    p.hunger = math.min(Sim.MAX, p.hunger + (food.hunger or 0))
    p.happy = math.min(Sim.MAX, p.happy + (food.happy or 0))
    addWeight(p, food.weight or 0)
    p.poopIn = math.min(p.poopIn, 90 + rand() * 120)
    if food.kind == "snack" then
        p.snacks = p.snacks + 1
        if p.snacks >= 5 and p.sick == 0 then
            p.sick, p.snacks = 1, 0
            Fire("SICK", p, "snacks")
            return true, "tummy"
        end
    end
    return true
end

function Sim.CanPlay(p)
    if not Sim.Awake(p) then return false, p.asleep and "asleep" or "none" end
    if p.fake then p.refused = true; return false, "refuse" end
    if p.sick > 0 then return false, "sick" end
    return true
end

function Sim.Played(p, won)
    if won then p.happy = math.min(Sim.MAX, p.happy + 1) end
    addWeight(p, -1)
end

function Sim.Clean(p)
    local n = #p.poops
    p.poops, p.dirtyFor = {}, 0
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
    return true
end

function Sim.Memorial(p)
    return {name = p.name or "?", form = Sim.Title(p),
            age = p.age, gen = p.gen, cause = p.cause, when = time and time() or 0}
end
