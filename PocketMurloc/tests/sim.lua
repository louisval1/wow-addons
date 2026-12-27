-- Pet simulation checks without any UI.  lua5.1 tests/sim.lua
local ns = {}
_G.time = os.time
assert(loadfile("Core.lua"))("PocketMurloc", ns)
assert(loadfile("Sim.lua"))("PocketMurloc", ns)
local Sim = ns.Sim
math.randomseed(3)
local fired = {}
for _, e in ipairs({"HATCH", "EVOLVE", "DIE", "CALL", "MISTAKE", "SLEEP", "WAKE", "POOP", "SICK", "FAKE"}) do
    ns.On(e, function(...) fired[e] = (fired[e] or 0) + 1 end)
end
local function run(p, secs, online, canDie)
    for _ = 1, secs do Sim.Tick(p, 1, online ~= false, canDie ~= false) end
end
local function caretaker(p)
    -- A perfect owner: answers everything at once.
    if p.stage == "egg" or p.stage == "dead" then return end
    if p.calls.lights then Sim.Lights(p) end
    if p.fake then Sim.Scold(p) end
    if p.sick > 0 then Sim.Medicine(p) end
    if #p.poops > 0 then Sim.Clean(p) end
    if Sim.Awake(p) then
        if p.hunger < 2 then Sim.Feed(p, "fish") end
        if p.happy < 2 then Sim.Played(p, true) end
    end
end

-- Egg hatches, waits for a name, then lives.
local p = Sim.New(1)
run(p, Sim.EGG_TIME + 1)
assert(p.stage == "baby" and fired.HATCH == 1, "hatched")
local age = p.age
run(p, 30)
assert(p.age == age, "no ageing before it has a name")
p.name = "Blub"

-- Meals fill hunger, a full pet refuses, snacks add weight.
p.hunger = 1
assert(Sim.Feed(p, "fish"))
assert(p.hunger == 2)
p.hunger = 4
local ok, why = Sim.Feed(p, "fish")
assert(not ok and why == "full")
local w = p.weight
Sim.Feed(p, "berry")
assert(p.weight == w + 2)

-- Perfect care raises a Tidecaller.
local perfect = Sim.New(1); perfect.discipline = 0
run(perfect, Sim.EGG_TIME + 1); perfect.name = "Ace"
for _ = 1, 4 * 3600 do Sim.Tick(perfect, 1, true, true); caretaker(perfect) end
assert(perfect.stage == "adult", "grew up: " .. perfect.stage)
print("perfect care ->", perfect.form, "mistakes", perfect.total, "discipline", perfect.discipline, "weight", perfect.weight)
assert(perfect.form == "oracle", "perfect care gives a Tidecaller")
assert(perfect.lifespan > perfect.age)

-- Snack spoiling gives Gorgemaw.
local chub = Sim.New(1); run(chub, Sim.EGG_TIME + 1); chub.name = "Chub"
for i = 1, 4 * 3600 do
    Sim.Tick(chub, 1, true, true); caretaker(chub)
    if i % 300 == 0 and Sim.Awake(chub) and not chub.fake then Sim.Feed(chub, "snail") end
end
print("snacky ->", chub.form, "weight", chub.weight)
assert(chub.form == "chubby")

-- Ignoring calls makes care mistakes; neglect gives Bogfin or Grumblefin.
local sad = Sim.New(1); run(sad, Sim.EGG_TIME + 1); sad.name = "Sad"
for i = 1, 4 * 3600 do
    Sim.Tick(sad, 1, true, false)
    if i % 1800 == 0 and Sim.Awake(sad) then Sim.Feed(sad, "fish"); Sim.Feed(sad, "fish"); Sim.Played(sad, true) end
    if sad.sick > 0 and i % 2400 == 0 then Sim.Medicine(sad); Sim.Medicine(sad) end
end
print("neglect ->", sad.form, "mistakes", sad.mistakes.phys, sad.mistakes.ment)
assert(sad.total >= 3 and (sad.form == "bog" or sad.form == "rascal"))

-- Starving online with death enabled ends a life.
local doomed = Sim.New(1); run(doomed, Sim.EGG_TIME + 1); doomed.name = "Doom"
doomed.hunger = 0; doomed.poopIn = 1e9
run(doomed, Sim.STARVE_LIMIT + 5)
assert(doomed.stage == "dead" and doomed.cause == "hunger", "starved " .. doomed.stage .. " " .. tostring(doomed.cause) .. " " .. doomed.starve)

-- ...but never while logged out.
local away = Sim.New(1); run(away, Sim.EGG_TIME + 1); away.name = "Away"
Sim.CatchUp(away, 48 * 3600, true)
assert(away.stage ~= "dead", "offline never kills")
assert(away.total == 0, "offline makes no mistakes")
assert(#away.poops <= 2)
assert(away.sick == 0)

-- Death toggle off: nothing kills except old age.
local safe = Sim.New(1); run(safe, Sim.EGG_TIME + 1); safe.name = "Safe"
safe.hunger = 0; safe.sick = 2
run(safe, 2 * 3600, true, false)
assert(safe.stage ~= "dead")

-- Old age.
local old = Sim.New(1); run(old, Sim.EGG_TIME + 1); old.name = "Old"
for _ = 1, 120 * 3600 do Sim.Tick(old, 1, true, true); caretaker(old); if old.stage == "dead" then break end end
assert(old.stage == "dead" and old.cause == "old age", "old age: " .. tostring(old.cause))
print("lifespan", ns.FormatAge(old.age), old.form)

-- Scolding: fair raises discipline, unfair costs happiness.
local k = Sim.New(1); run(k, Sim.EGG_TIME + 1); k.name = "Kid"; k.stage = "child"
k.happy = 3
assert(not Sim.Scold(k)); assert(k.happy == 2)
k.fake = true
assert(not Sim.Feed(k, "fish"))
assert(Sim.Scold(k)); assert(k.discipline == 25 and not k.fake)

-- Sleep: a nap starts, lights left on is a call.
local s = Sim.New(1); run(s, Sim.EGG_TIME + 1); s.name = "Zz"
run(s, Sim.STAGES.baby.awake + 2)
assert(s.asleep and s.calls.lights ~= nil, "lights call while asleep")
Sim.Lights(s); run(s, 2)
assert(not s.calls.lights)
run(s, Sim.STAGES.baby.sleep + 2)
assert(not s.asleep and s.lights, "woke up with the lights on")

print("sim ok", fired.EVOLVE, "evolutions", fired.MISTAKE, "mistakes")

-- Colours: pairs, specials, abyss and shiny
do
    assert(Sim.EggVariant("coral", nil) == "coral")
    assert(Sim.EggVariant("coral", "coral", 0.1) == "coral")
    assert(Sim.EggVariant("coral", "sandy", 0.1) == "sunset")
    assert(Sim.EggVariant("sandy", "coral", 0.1) == "sunset")
    assert(Sim.EggVariant("deepsea", "dusk", 0.1) == "midnight")
    local r = Sim.EggVariant("coral", "sandy", 0.95)
    assert(r == "coral" or r == "sandy")
    assert(Sim.EggVariant("sunset", "orchid", 0.2) == "abyss")
    local q = Sim.EggVariant("reef", "coral", 0.3)
    assert(q == "reef" or q == "coral")
    local p = Sim.New(1, false, nil, "dusk")
    assert(p.variant == "dusk")
    assert(Sim.New(1).variant == "reef")
    assert(Sim.RollShiny(p, 0.001) and p.shiny)
    assert(not Sim.RollShiny(p, 0.5) and not p.shiny)
    for _, k in ipairs(Sim.VARIANT_ORDER) do assert(Sim.VARIANTS[k].name) end
    print("colours ok")
end

do
    local q = Sim.New(1); run(q, Sim.EGG_TIME + 1); q.name = "Dungeon"
    local h, j, n = q.hunger, q.happy, #q.poops
    for _ = 1, 3600 do Sim.Tick(q, 1, true, true, false, true, true) end
    assert(q.hunger == h and q.happy == j and #q.poops == n and q.total == 0, "frozen in instances")
    print("instance ok")
end
