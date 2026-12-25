-- Plays many runs with three kinds of player and checks the rules hold.
--   lua5.1 tests/sim.lua [runs] [seed] [war] [tally]     HERO=selwyn HOW=good pick one,
--   FORCE=vanish,vanish puts abilities into the first deck
local ns = {}
for _, f in ipairs{"Data.lua", "Engine.lua"} do assert(loadfile(f))("ProjectX", ns) end
local E, D = ns.Engine, ns.Data
local N, seed0 = tonumber(arg[1]) or 100, tonumber(arg[2]) or 1

local function check(run, b)
    local h = b.h
    assert(h.hp >= 0 and h.hp <= h.max and h.guard >= 0 and h.energy >= 0 and #b.hand <= E.MAX_HAND)
    for _, e in ipairs(b.e) do assert(e.hp >= 0 and e.hp <= e.max and e.guard >= 0 and D.FOES[e.id].moves[e.move]) end
    local n = #b.draw + #b.discard + (b.gone or 0)
    for _, id in ipairs(b.hand) do if not D.CARDS[id].token then n = n + 1 end end
    assert(n == #run.deck, "cards went missing: " .. n .. " of " .. #run.deck)
end
local function clone(t) if type(t) ~= "table" then return t end local o = {}; for k, v in pairs(t) do if k ~= "ev" then o[k] = clone(v) end end return o end

local function incoming(b)
    local n = 0
    for i, e in ipairs(b.e) do
        if e.hp > 0 and not e.stun then local m, d, t = E.Intent(b, i); if m.n then n = n + d * t end end
    end
    return n
end
local function value(b)
    if b.over == "won" then return 1e5 + b.h.hp end
    if b.over == "lost" then return -1e5 end
    local through = E.Incoming(b)
    local s = -through * 2.2 - (through >= b.h.hp and 500 or 0) + b.h.power * 5 + b.h.hp * 2 + b.h.tough * 6 + #b.hand * 0.5 + b.h.charge * 1.5 + math.min(b.h.dodge, 3) * 6 + math.min(b.h.spikes, 9) + #b.last * 14 + b.h.light * 2.5 + b.h.wild * 6 + b.h.moon * 3
    for _, e in ipairs(b.e) do
        if e.hp > 0 then
            s = s - e.hp - 30 + e.sunder * 4 + e.chill * 3 + e.weak * 3 - e.guard * 0.6
            for _, k in ipairs(E.DOTS) do s = s + math.min(e.hp, e[k] * (e[k] + 1) / 2) * 0.8 end
        end
    end
    return s
end
local function options(b)
    local t, seen = {}, {}
    for i, id in ipairs(b.hand) do
        if E.CanPlay(b, i) and not seen[id] then
            seen[id] = true
            if D.CARDS[id].aim then for j, e in ipairs(b.e) do if e.hp > 0 then t[#t + 1] = {i, j} end end
            else t[#t + 1] = {i, 1} end
        end
    end
    if E.CanAct(b) then
        for k, id in ipairs(D.HEROES[b.hero].actions) do
            if D.CARDS[id].aim then for j, e in ipairs(b.e) do if e.hp > 0 then t[#t + 1] = {0, j, k} end end
            else t[#t + 1] = {0, 1, k} end
        end
    end
    return t
end
local tally = {}
local players = {
    random = {fight = function(b) local o = options(b); return #o > 0 and o[math.random(#o)] or nil end},
    good = {fight = function(b)
        local best, bv = nil, value(b)
        for _, o in ipairs(options(b)) do
            local c = clone(b); c.ev, c.quiet = {}, true
            if o[3] then E.Act(c, o[3], o[2]) else E.Play(c, o[1], o[2]) end
            local v = value(c)
            if v > bv then best, bv = o, v end
        end
        return best
    end, smart = true},
}
players.simple = {fight = function(b) -- guards when it would hurt, else hits the first enemy
    local o = options(b)
    local need = incoming(b) > b.h.guard + 4
    for _, x in ipairs(o) do if (not D.CARDS[x[3] and D.HEROES[b.hero].actions[x[3]] or b.hand[x[1]]].aim) == need then return x end end
    return o[1]
end, smart = true}

players.novice = {fight = players.simple.fight, idle = true} -- the same, but never spends any gold on upgrades

local ITEMW = {power = 6, armor = 4, health = 0.7, fire = 1.5, frost = 1.2, nature = 1, shadow = 1, fang = 2, heart = 0.8, drum = 1.5, tooth = 1.5, thorn = 2, feather = 2}
local function itemValue(it) local s = 0; for k, v in pairs(E.ItemStats(it)) do s = s + v * ITEMW[k] end return s end
local function camp(run, smart)
    if not smart then
        if math.random() < 0.5 then E.Train(run, run.deck[math.random(#run.deck)]) else E.Forge(run, D.SLOTS[math.random(5)]) end
        if #run.bag > 0 and math.random() < 0.5 then E.Equip(run, math.random(#run.bag)) end
        return
    end
    for i = #run.bag, 1, -1 do
        local g = run.gear[D.ITEMS[run.bag[i].id].slot]
        if itemValue(run.bag[i]) > itemValue(g) then E.Equip(run, i) end
        E.Sell(run, i)
    end
    local any = true
    while any do
        any = false
        local list, n = E.Known(run)
        table.sort(list, function(a, b) return n[a] * 100 + a:byte() > n[b] * 100 + b:byte() end)
        for k = 1, 2 do if E.Train(run, list[k]) then any = true; break end end
        if not any and E.Forge(run, "weapon") then any = true end
        if not any and run.gold > 60 then for _, s in ipairs(D.SLOTS) do if E.Forge(run, s) then any = true; break end end end
    end
end

local function play(hero, how, seed, war)
    local p = players[how]
    math.randomseed(seed)
    local shut
    if not p.all then shut = {}; for _, f in ipairs(D.HEROES[hero].feats) do shut[f[1]] = true end end
    local run = E.NewRun(seed, hero, war, seed % 2 == 0 and shut or nil)
    for s = 2, D.STEPS do -- every stop has a way in, and no path crosses another
        local into, last = {}, 0
        for _, node in ipairs(run.map[s - 1]) do
            assert(#node.to > 0 and node.to[1] >= last)
            for _, k in ipairs(node.to) do into[k] = true; last = math.max(last, k) end
        end
        for i in ipairs(run.map[s]) do assert(into[i], "a stop with no way in") end
    end
    E.Begin(run)
    for id in (os.getenv("FORCE") or ""):gmatch("%a+") do run.deck[#run.deck + 1] = id; run.ranks[id] = 1 end
    local guard = 0
    while run.state ~= "won" and run.state ~= "lost" do
        guard = guard + 1; assert(guard < 300, "stuck run")
        if run.state == "road" then
            if not p.idle then camp(run, p.smart) end
            local r = math.random(#run.roads)
            if p.smart then
                r = 1 + (#run.roads > 1 and run.step % 2 or 0)
                local tired, safe = run.hp < run.max * 0.6, nil
                for i, x in ipairs(run.roads) do
                    if x.kind ~= "elite" then safe = safe or i end
                    if x.kind == "rest" and tired then r = i end
                end
                if run.roads[r].kind == "elite" and tired then r = safe end
            end
            E.Take(run, r)
        elseif run.state == "fight" then
            local b = run.b
            local turns = 0
            while not b.over do
                local o = p.fight(b)
                b.quiet = true
                if o then
                    local id = o[3] and D.HEROES[hero].actions[o[3]] or b.hand[o[1]]
                    tally[id] = (tally[id] or 0) + 1
                    assert(o[3] and E.Act(b, o[3], o[2]) or not o[3] and E.Play(b, o[1], o[2]))
                elseif math.random(6) == 1 then -- now and then: the warning on the screen has to come true
                    local lost, _, dead = E.Foresee(b)
                    local hp = b.h.hp
                    b.peek = true; E.EndTurn(b); b.peek = nil
                    assert(math.max(0, hp - b.h.hp) == lost and dead == (b.over == "lost"), "the warning was wrong")
                    if not b.over then E.Opening(b) end
                else E.EndTurn(b) end
                check(run, b)
                turns = turns + 1; assert(turns < 3000, "endless fight")
            end
            E.EndFight(run)
        elseif run.state == "loot" then
            if run.loot.cards then E.Loot(run, "cards", (#run.deck > 17 and p.smart) and 0 or math.random(3))
            else
                local best = 1
                for i, it in ipairs(run.loot.items) do if itemValue(it) > itemValue(run.loot.items[best]) then best = i end end
                E.Loot(run, "items", p.smart and best or math.random(3))
            end
        elseif run.state == "event" then
            local k = math.random(3)
            if run.event.id == "rest" then k = run.hp < run.max * 0.7 and 1 or 2 end
            while true do
                local id
                if E.Pick(run, k) == "train" then
                    local list, n = E.Known(run)
                    for _, x in ipairs(list) do if run.ranks[x] < 3 and (not id or n[x] > n[id]) then id = x end end
                elseif E.Pick(run, k) then id = D.HEROES[hero].deck[1]; if not run.ranks[id] then id = run.deck[1] end end
                if E.Choose(run, k, id) then break end
                k = k % #E.Options(run) + 1
            end
            assert(type(run.event.done) == "string" and run.hp > 0)
            E.Leave(run)
        else
            if run.shop.items[1] then E.Buy(run, "item", 1) end
            E.Buy(run, "heal"); E.Buy(run, "oil", E.OILS[E.Rand(run, #E.OILS)]); E.Forget(run, run.deck[1])
            E.NextStep(run)
        end
        assert(run.gold >= 0 and run.hp <= run.max)
    end
    return run
end

for _, how in ipairs(os.getenv("HOW") and {os.getenv("HOW")} or {"random", "novice", "simple", "good"}) do
    for _, hero in ipairs(os.getenv("HERO") and {os.getenv("HERO")} or D.HERO_ORDER) do
        local n = how == "good" and (os.getenv("HOW") and N or math.ceil(N / 3)) or N
        local wins, turns, died, by = 0, 0, {}, {}
        for s = 1, n do
            local run = play(hero, how, seed0 * 1000 + s, tonumber(arg[3]))
            if run.state == "won" then wins = wins + 1; turns = turns + run.turns else died[run.step] = (died[run.step] or 0) + 1; local f = run.b.e[1].id; if D.FOES[f].boss then by[f] = (by[f] or 0) + 1 end end
        end
        local d = {}
        for i = 1, D.STEPS do d[i] = died[i] or 0 end
        local bosses = ""
        for _, s in ipairs({5, 14, 16}) do for _, f in ipairs(D.BOSSES[s]) do bosses = bosses .. "  " .. f .. " " .. (by[f] or 0) end end
        io.write(string.format("%-7s %-7s wins %3d%%  turns per win %5.1f  deaths by stop %s%s\n", how, hero, wins / n * 100 + 0.5, wins > 0 and turns / wins or 0, table.concat(d, " "), bosses))
    end
end

if arg[4] then -- how often each ability was used, most used first
    for _, hero in ipairs(D.HERO_ORDER) do
        local t, sum = {}, 0
        for id, c in pairs(D.CARDS) do if c.hero == hero then t[#t + 1] = id; sum = sum + (tally[id] or 0) end end
        table.sort(t, function(a, b) return (tally[a] or 0) > (tally[b] or 0) end)
        for i, id in ipairs(t) do t[i] = string.format("%s %.1f", id, (tally[id] or 0) / sum * 100) end
        io.write(hero, ": ", table.concat(t, ", "), "\n")
    end
end
