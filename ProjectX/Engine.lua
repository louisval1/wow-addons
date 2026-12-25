-- Project X: the rules. No pictures and no WoW calls, so tests can run it.
-- A fight is plain tables. Every change is also written to b.ev, a list of
-- events with a snapshot each, which the fight screen plays back.
local ADDON, ns = ...
local E = {}
ns.Engine = E
local D = ns.Data
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
E.HAND, E.ENERGY, E.MAX_HAND, E.BAG = 5, 3, 8, 8

-- Own random numbers, saved with the run.
function E.Rand(r, n)
    r.rng = (r.rng * 16807) % 2147483647
    return r.rng % n + 1
end
local function shuffle(r, t)
    for i = #t, 2, -1 do local j = E.Rand(r, i); t[i], t[j] = t[j], t[i] end
    return t
end
local function copy(t) local o = {}; for k, v in pairs(t) do o[k] = v end return o end

---------------------------------------------------------------------------
-- Gear and stats
---------------------------------------------------------------------------
function E.ItemStats(it)
    local d, out = D.ITEMS[it.id], {}
    for k, v in pairs(d.s) do out[k] = v[it.q] end
    for k, v in pairs(d.up) do out[k] = (out[k] or 0) + v * it.up end
    return out
end
function E.ItemName(it)
    return D.QUALITY[it.q].word .. " " .. D.ITEMS[it.id].name .. (it.up > 0 and " +" .. it.up or "")
end
function E.Stats(run)
    local s = {power = 0, armor = 0, health = D.HEROES[run.hero].hp, fire = 0, frost = 0, nature = 0, shadow = 0,
        fang = 0, heart = 0, drum = 0, tooth = 0, thorn = 0, feather = 0}
    for _, it in pairs(run.gear) do for k, v in pairs(E.ItemStats(it)) do s[k] = s[k] + v end end
    for k, v in pairs(run.extra or {}) do s[k] = s[k] + v end
    return s
end
-- Changing gear keeps the health you are missing the same.
local function refit(run, change)
    local before, debt = E.Stats(run).health, run.debt or 0
    change()
    run.max = E.Stats(run).health
    local more = run.max - before
    if more > 0 then -- debt: what a swap could not take, so putting it back heals nothing
        local pay = min(debt, more)
        debt, more = debt - pay, more - pay
    end
    local hp = min(run.max, run.hp + more)
    if hp < 1 then debt, hp = debt + 1 - hp, 1 end
    run.hp, run.debt = hp, debt > 0 and debt or nil
end
function E.Extra(run, stat, n) -- lasts for the whole run
    refit(run, function() run.extra = run.extra or {}; run.extra[stat] = (run.extra[stat] or 0) + n end)
end
function E.Give(run, it)
    if not run.gear[D.ITEMS[it.id].slot] then
        refit(run, function() run.gear[D.ITEMS[it.id].slot] = it end)
    else
        run.bag[#run.bag + 1] = it
        while #run.bag > E.BAG do -- a full bag sells its plainest piece
            local low = 1
            for i, x in ipairs(run.bag) do if E.Worth(x) < E.Worth(run.bag[low]) then low = i end end
            run.over = run.bag[low] -- the page says so
            E.Sell(run, low)
        end
    end
end
-- Puts a new piece straight on; the old one goes in the bag.
function E.Wear(run, it)
    local slot = D.ITEMS[it.id].slot
    local old = run.gear[slot]
    refit(run, function() run.gear[slot] = it end)
    if old then E.Give(run, old) end
end
function E.Equip(run, i)
    local it = run.bag[i]
    if not it or run.state == "fight" then return end
    local slot = D.ITEMS[it.id].slot
    refit(run, function() run.bag[i] = run.gear[slot]; run.gear[slot] = it end)
    if not run.bag[i] then table.remove(run.bag, i) end
    return true
end
function E.Worth(it) return 5 + it.q * 7 + it.up * 10 end
function E.Sell(run, i)
    local it = run.bag[i]
    if not it then return end
    run.gold = run.gold + E.Worth(it)
    table.remove(run.bag, i)
    run.sold = run.sold or {}
    table.insert(run.sold, it)
    if #run.sold > E.BAG then table.remove(run.sold, 1) end
    return true
end
-- What was sold can be had back for what it brought, the last piece first.
function E.Sold(run) return run.sold and run.sold[#run.sold] end
function E.BuyBack(run)
    local it = E.Sold(run)
    if not it or run.gold < E.Worth(it) or #run.bag >= E.BAG or run.state == "fight" then return end
    run.gold = run.gold - E.Worth(it)
    table.remove(run.sold)
    run.bag[#run.bag + 1] = it
    return true
end
local FORGE, TRAIN = {25, 40, 60}, {35, 65}
function E.ForgeCost(it) return FORGE[it.up + 1] end
function E.Forge(run, slot)
    local it = run.gear[slot]
    local c = it and E.ForgeCost(it)
    if not c or run.gold < c or run.state == "fight" then return end
    run.gold = run.gold - c
    refit(run, function() it.up = it.up + 1 end)
    return true
end
function E.TrainCost(run, id) return TRAIN[run.ranks[id] or 1] end
function E.Train(run, id)
    local c = E.TrainCost(run, id)
    if not c or run.gold < c or run.state == "fight" then return end
    run.gold = run.gold - c
    run.ranks[id] = (run.ranks[id] or 1) + 1
    return true
end
-- Everything a hero can still learn; tokens only exist inside a fight. run.shut
-- holds the abilities whose feat has not been done yet.
function E.Pool(run)
    local h, t = D.HEROES[run.hero], {}
    for _, l in ipairs({h.pool, h.more}) do for _, id in ipairs(l) do if not D.CARDS[id].token and not (run.shut and run.shut[id]) then t[#t + 1] = id end end end
    return t
end
-- The rank an ability has once learned: from the first boss on, new ones come at Rank 2.
function E.NewRank(run, id) return max(run.ranks[id] or 1, run.step >= 5 and 2 or 1) end
-- A new ability pushes out a basic one, whichever there are more of, down to two of each.
E.KEEP = 2
function E.Pushed(run)
    local d, _, n = D.HEROES[run.hero].deck, E.Known(run)
    local function spare(id) return (n[id] or 0) - max(0, E.KEEP - (run.less and run.less[id] or 0)) end
    local a, g = spare(d[1]), spare(d[4])
    local id = a >= g and d[1] or d[4]
    return max(a, g) > 0 and n[id] and id or nil
end
function E.Learn(run, id)
    local out = E.Pushed(run)
    if out then E.Drop(run, out) end
    run.ranks[id] = E.NewRank(run, id)
    run.deck[#run.deck + 1] = id
end
-- One forgotten by choice stays forgotten: fewer of it are kept from then on.
function E.Lessen(run, id)
    run.less = run.less or {}
    run.less[id] = (run.less[id] or 0) + 1
end
-- The abilities in a deck, once each, in a steady order.
function E.Known(run)
    local n, list = {}, {}
    for _, id in ipairs(run.deck) do
        if not n[id] then n[id] = 0; list[#list + 1] = id end
        n[id] = n[id] + 1
    end
    return list, n
end

---------------------------------------------------------------------------
-- The run: roads, loot, merchant
---------------------------------------------------------------------------
function E.NewRun(seed, hero, war, shut)
    local h = D.HEROES[hero]
    local run = {rng = seed % 2147483646 + 1, hero = hero, war = war or 0, step = 1, state = "road", gold = 20,
        hp = h.hp, max = h.hp, deck = copy(h.deck), ranks = {}, gear = {}, bag = {}, turns = 0, slain = 0, charge = 0, shut = shut}
    for _ = 1, 5 do E.Rand(run, 9) end
    local extra = shuffle(run, E.Pool(run)) -- two abilities that differ each run
    run.deck[#run.deck + 1], run.deck[#run.deck + 2] = extra[1], extra[2]
    for _, id in ipairs(run.deck) do run.ranks[id] = 1 end
    E.Give(run, {id = h.weapons[1], q = 1, up = 0})
    E.Give(run, {id = "boots_iron", q = 1, up = 0})
    run.hp = run.max
    E.MakeMap(run)
    E.MakeRoads(run)
    return run
end

-- The choice before the first stop.
function E.Begin(run)
    local t = shuffle(run, copy(D.BOON_ORDER))
    run.state, run.event = "event", {id = "start", picks = {t[1], t[2], t[3]}}
end
function E.Event(run) return run.event.id == "start" and D.START or D.EVENTS[run.event.id] end
function E.Pick(run, i) return (E.Options(run)[i] or {}).pick end -- "train" or "forget": this choice also needs an ability
function E.Options(run)
    local ev = run.event
    if ev.id ~= "start" then return D.EVENTS[ev.id].options end
    local t = {}
    for i, id in ipairs(ev.picks) do t[i] = D.BOONS[id] end
    return t
end
function E.Leave(run) -- a chance meeting is over
    if run.event.id == "start" then run.event = nil; run.state = "road" else E.NextStep(run) end
end

local function pickSome(run, list, n)
    local t = shuffle(run, copy(list))
    for i = #t, n + 1, -1 do t[i] = nil end
    return t
end

E.BREATHER = 0.2 -- the share of health regained on the way to a boss

-- The map: sixteen columns of stops, joined by paths that never cross. Bosses
-- stand alone in theirs. node = {kind, foes, loot, trait, i = place in its
-- column, x, y = a small shift for the picture, to = {places in the next}}.
local COLUMNS = {
    {"fight", "fight", "fight"}, {"fight", "fight", "fight", "event/elite"}, {"fight", "fight", "event/elite", "merchant"}, {"rest", "elite", "fight"}, {"boss"},
    {"fight", "fight", "event"}, {"fight", "fight", "merchant/rest", "elite"}, {"fight", "fight", "event"}, {"rest", "elite", "merchant"},
    {"fight", "fight", "event"}, {"fight", "fight", "event/elite", "merchant"}, {"fight", "fight", "rest", "elite/event"}, {"rest", "elite", "merchant"}, {"boss"},
    {"rest", "merchant", "event"}, {"boss"}}
local function joinUp(run, from, to) -- no two paths cross, and no stop is left out
    local n, m = #from, #to
    -- Side by side, each stop goes on from where the one before it ended. That
    -- leaves m - 1 further ways on, which are dealt out evenly and by chance.
    local more, order = {}, {}
    for i = 1, n do more[i], order[i] = 0, i end
    local left = m - 1
    while left > 0 do
        for _, i in ipairs(shuffle(run, order)) do
            if left > 0 then more[i] = more[i] + 1; left = left - 1 end
        end
    end
    local at = 1
    for i, node in ipairs(from) do
        node.to = {}
        for k = at, at + more[i] do node.to[#node.to + 1] = k end
        at = at + more[i]
    end
end
local function fair(from, to) -- nobody is forced to meet a champion
    for _, node in ipairs(from) do
        local other = false
        for _, k in ipairs(node.to) do other = other or to[k].kind ~= "elite" end
        if not other then return false end
    end
    return true
end
function E.MakeMap(run)
    local map = {}
    local function trait() return D.TRAIT_ORDER[E.Rand(run, #D.TRAIT_ORDER)] end
    for s, kinds in ipairs(COLUMNS) do
        local col
        for _ = 1, 40 do
            col = {}
            for i, k in ipairs(shuffle(run, copy(kinds))) do
                local one, two = k:match("(%a+)/(%a+)")
                col[i] = {kind = one and (E.Rand(run, 2) == 1 and one or two) or k, i = i, x = E.Rand(run, 33) - 17, y = E.Rand(run, 49) - 25}
            end
            if s == 1 then break end
            joinUp(run, map[s - 1], col)
            if fair(map[s - 1], col) then break end
        end
        local gear = E.Rand(run, 2)
        for i, node in ipairs(col) do
            if node.kind == "boss" then
                node.foes, node.x, node.y = {D.BOSSES[s][E.Rand(run, #D.BOSSES[s])]}, 0, 0
                if run.war >= 2 and s > 5 or run.war >= 6 then node.trait = trait() end
                if s == 5 and node.trait == "furious" then node.trait = "hulking" end -- too much for a hero with four stops of gear
            elseif node.kind == "elite" then
                local list = D.ELITES[D.Land(s)]
                node.foes = {list[E.Rand(run, #list)]}
                if run.war >= 1 or s > 5 then node.trait = trait() end -- the first champions a new player meets are plain ones
            elseif node.kind == "fight" then
                gear = gear + 1
                node.loot = gear % 2 == 0 and "gear" or "ability"
                local met = {} -- not a group that a path to here has just been through
                for _, before in ipairs(s > 1 and map[s - 1] or {}) do
                    for _, k in ipairs(before.to) do if k == i and before.foes then met[table.concat(before.foes, "+")] = true end end
                end
                local list = {}
                for _, g in ipairs(D.GROUPS[D.Land(s)]) do if not met[table.concat(g, "+")] then list[#list + 1] = g end end
                node.foes = copy(list[E.Rand(run, #list)])
                if run.war >= 5 and s > 5 then node.trait = trait() end
            end
        end
        map[s] = col
    end
    run.map, run.path = map, {}
end
-- The stops that can be reached next.
function E.MakeRoads(run)
    local s = run.step
    run.state, run.roads = "road", {}
    if D.BOSSES[s] and run.rested ~= s then run.rested = s; run.hp = min(run.max, run.hp + ceil(run.max * E.BREATHER * (run.war < 4 and 1 or 0.5))) end
    local before = s > 1 and run.path[s - 1] and run.map[s - 1][run.path[s - 1]]
    if before then for _, k in ipairs(before.to) do run.roads[#run.roads + 1] = run.map[s][k] end
    else for i, node in ipairs(run.map[s]) do run.roads[i] = node end end
end
-- Every stop that can still be reached: open[column][place] = true.
function E.Open(run)
    local open = {}
    for s = run.step, D.STEPS do
        open[s] = {}
        if s == run.step then for _, node in ipairs(run.roads) do open[s][node.i] = true end
        else for i in pairs(open[s - 1]) do for _, k in ipairs(run.map[s - 1][i].to) do open[s][k] = true end end end
    end
    return open
end

local function rollItem(run, low, high, slotNot, only)
    local ids = {}
    for _, id in ipairs(D.ITEM_ORDER) do
        local d = D.ITEMS[id]
        local ok = d.slot ~= "weapon"
        for _, w in ipairs(D.HEROES[run.hero].weapons) do ok = ok or w == id end
        -- weapons count twice, since only two of six suit a hero
        if ok and not (slotNot and slotNot[d.slot]) and (not only or only == d.slot) then
            ids[#ids + 1] = id
            if d.slot == "weapon" then ids[#ids + 1] = id end
        end
    end
    local q = low
    while q < high and E.Rand(run, 100) <= 35 do q = q + 1 end
    return {id = ids[E.Rand(run, #ids)], q = q, up = 0}
end
local function rollItems(run, n, low, high)
    local t, used = {}, {}
    for i = 1, n do t[i] = rollItem(run, low, high, used); used[D.ITEMS[t[i].id].slot] = true end
    return t
end
local function rollCards(run, n)
    return pickSome(run, E.Pool(run), n)
end

function E.NextStep(run)
    run.loot, run.shop, run.b, run.road, run.event = nil, nil, nil, nil, nil
    run.step = run.step + 1
    E.MakeRoads(run)
end

E.OILS = {"fire", "frost", "nature", "shadow"}
function E.RestHeals(run) return min(run.max - run.hp, ceil(run.max * (run.war >= 3 and 0.3 or 0.45))) end
function E.Take(run, i)
    local road = run.roads[i]
    if run.state ~= "road" or not road then return end
    run.road = i
    run.path[run.step] = road.i
    if road.kind == "rest" then
        run.state, run.event = "event", {id = "rest"}
        return "rest"
    elseif road.kind == "merchant" then
        local q = max(2, D.Land(run.step))
        run.state = "shop"
        run.shop = {items = rollItems(run, 3, q, min(4, q + 2)), cards = rollCards(run, 2), forget = true, oil = true}
        for _, it in ipairs(run.shop.items) do it.price = 20 + it.q * 22 end
        return "merchant"
    elseif road.kind == "event" then
        run.met = run.met or {}
        local list = {}
        for _, id in ipairs(D.EVENT_ORDER) do if not run.met[id] then list[#list + 1] = id end end
        if #list == 0 then run.met = {}; for i, id in ipairs(D.EVENT_ORDER) do list[i] = id end end -- all seen: they may come again
        local id = list[E.Rand(run, #list)]
        run.met[id] = true
        run.state, run.event = "event", {id = id}
        return "event"
    end
    return "fight", E.StartFight(run, road)
end

-- What a chance meeting can do to a run. None of it can kill.
function E.Harm(run, n) run.hp = max(1, run.hp - n) end
function E.Mend(run, share)
    local n = min(run.max - run.hp, ceil(run.max * share))
    run.hp = run.hp + n
    return n
end
local function forgeable(run) -- the least forged piece, in the order of the slots
    local best
    for _, slot in ipairs(D.SLOTS) do
        local it = run.gear[slot]
        if it and it.up < D.MAX_FORGE and (not best or it.up < best.up) then best = it end
    end
    return best
end
function E.CanFreeForge(run) return forgeable(run) ~= nil end
function E.FreeForge(run)
    local it = forgeable(run)
    refit(run, function() it.up = it.up + 1 end)
    return E.ItemName(it)
end
local function trainable(run)
    local t = {}
    for _, id in ipairs((E.Known(run))) do if run.ranks[id] < D.MAX_RANK then t[#t + 1] = id end end
    return t
end
function E.CanFreeTrain(run) return #trainable(run) > 0 end
-- The three things a rest can be used for.
E.LEAST = 5 -- a deck never gets smaller than a hand
function E.Sleep(run) local n = E.RestHeals(run); run.hp = run.hp + n; return n end
function E.Practice(run, id)
    if not id or not run.ranks[id] or run.ranks[id] >= D.MAX_RANK then return end
    run.ranks[id] = run.ranks[id] + 1
    return "You go through the motions until they are yours. " .. D.CARDS[id].name .. " is now Rank " .. run.ranks[id] .. "."
end
function E.LetGo(run, id)
    if #run.deck <= E.LEAST or not E.Drop(run, id) then return end
    E.Lessen(run, id)
    return "By morning you no longer reach for it. You forget one " .. D.CARDS[id].name .. "."
end
function E.FreeTrain(run)
    local t = trainable(run)
    local id = t[E.Rand(run, #t)]
    run.ranks[id] = run.ranks[id] + 1
    return D.CARDS[id].name .. " is now Rank " .. run.ranks[id] .. "."
end
function E.FreeLearn(run, rank) -- one that is not in the deck yet, if there is any
    local _, have = E.Known(run)
    local list = {}
    for _, id in ipairs(E.Pool(run)) do if not have[id] then list[#list + 1] = id end end
    local id = pickSome(run, #list > 0 and list or E.Pool(run), 1)[1]
    E.Learn(run, id)
    run.ranks[id] = max(run.ranks[id], rank or 1)
    return D.CARDS[id].name
end
function E.FreeItem(run, q, slot) -- into the bag when the slot is taken, so nothing better comes off
    local it = rollItem(run, q, q, nil, slot)
    E.Give(run, it)
    return E.ItemName(it)
end
function E.Drop(run, id)
    for i, x in ipairs(run.deck) do if x == id then table.remove(run.deck, i); return true end end
end
function E.FreeForget(run) -- a basic attack, or the oldest ability once those are gone
    local id = D.HEROES[run.hero].deck[1]
    if not E.Drop(run, id) then id = table.remove(run.deck, 1) end
    E.Lessen(run, id)
    return D.CARDS[id].name
end
-- May this choice be picked? If not, why.
function E.Can(run, o)
    if o.need and run.hp <= o.need then return false, "You need more than " .. o.need .. " health." end
    if o.can and not o.can(E, run) then return false end
    return true
end
-- Picks a choice; the page then shows what happened until E.NextStep.
function E.Choose(run, i, id)
    local ev = run.event
    local o = run.state == "event" and not ev.done and E.Options(run)[i]
    if not o or not E.Can(run, o) then return end
    ev.done = o[3](E, run, id)
    return ev.done ~= nil
end
E.CARD_PRICE, E.FORGET_PRICE, E.HEAL_PRICE, E.OIL_PRICE = 35, 30, 25, 20
function E.Buy(run, kind, i)
    local s = run.shop
    if run.state ~= "shop" then return end
    if kind == "item" then
        local it = s.items[i]
        if not it or run.gold < it.price then return end
        run.gold = run.gold - it.price
        it.price = nil
        s.items[i] = false
        E.Wear(run, it)
    elseif kind == "card" then
        if not s.cards[i] or run.gold < E.CARD_PRICE then return end
        run.gold = run.gold - E.CARD_PRICE
        E.Learn(run, s.cards[i])
        s.cards[i] = false
    elseif kind == "heal" then
        if s.healed or run.gold < E.HEAL_PRICE or run.hp >= run.max then return end
        run.gold = run.gold - E.HEAL_PRICE
        run.hp = min(run.max, run.hp + ceil(run.max * 0.25))
        s.healed = true
    elseif kind == "oil" then
        if not s.oil or not i or run.gold < E.OIL_PRICE then return end
        run.gold = run.gold - E.OIL_PRICE
        run.oil, s.oil = i, nil
    end
    return true
end
-- Take one copy of an ability out of the deck, once per merchant.
function E.Forget(run, id)
    if run.state ~= "shop" or not run.shop.forget or run.gold < E.FORGET_PRICE or #run.deck <= E.LEAST then return end
    for i, x in ipairs(run.deck) do
        if x == id then
            table.remove(run.deck, i)
            run.gold = run.gold - E.FORGET_PRICE
            run.shop.forget = false
            E.Lessen(run, id)
            return true
        end
    end
end

-- The feats this won fight has done, as the abilities they open.
function E.FeatsDone(run)
    local b, t = run.b, {}
    if b.over ~= "won" or not b.feat then return t end
    local got = b.feat
    got.boss = D.BOSSES[run.step] and 1 or 0
    got.clean = b.h.hp >= (b.from or 1e9) and 1 or 0
    got.scarred = b.h.hp * 3 < b.h.max and 1 or 0
    got.swift = b.turn <= 3 and 1 or 0
    for _, f in ipairs(D.HEROES[run.hero].feats) do if (got[f[2]] or 0) >= f[3] then t[#t + 1] = f[1] end end
    return t
end
function E.EndFight(run)
    local b = run.b
    local road = run.roads[run.road]
    run.turns = run.turns + b.turn
    for _, e in ipairs(b.e) do if e.hp <= 0 then run.slain = run.slain + 1 end end
    run.hp = b.h.hp
    run.charge = min(E.CARRY, b.h.charge)
    run.oil = nil
    run.gold = run.gold + (b.stolen or 0)
    if b.over == "lost" then run.state = "lost"; return end
    if run.step == D.STEPS then run.state = "won"; return end
    run.hp = min(run.max, run.hp + ceil(run.max * (road.kind == "boss" and 0.6 or 0.1)))
    local late = run.step > 5
    local l = {gold = 16 + E.Rand(run, 9) + run.step * 2}
    if road.kind == "boss" then l.gold = l.gold + 35; l.cards = rollCards(run, 3); l.items = rollItems(run, 3, 3, 4)
    elseif road.kind == "elite" then l.gold = l.gold + 25; l.cards = rollCards(run, 3); l.items = rollItems(run, 3, late and 3 or 2, late and 4 or 3)
    elseif road.loot == "gear" then l.items = rollItems(run, 3, D.Land(run.step), late and 4 or 3)
    else l.gold = l.gold + 14; l.cards = rollCards(run, 3) end -- learning pays a little more, towards the training
    run.gold = run.gold + l.gold
    run.loot = l
    run.state = "loot"
end
function E.SkipPays(run, kind) -- never less than selling the best piece would bring
    if kind ~= "items" then return 10 end
    local pay = 15 + 5 * D.Land(run.step)
    for _, it in ipairs(run.loot.items or {}) do pay = max(pay, E.Worth(it)) end
    return pay
end
function E.Loot(run, kind, i)
    local l = run.loot
    if run.state ~= "loot" or not l[kind] then return end
    if i == 0 then run.gold = run.gold + E.SkipPays(run, kind)
    elseif not l[kind][i] then return
    elseif kind == "cards" then E.Learn(run, l.cards[i])
    else E.Wear(run, l.items[i]) end
    l[kind] = nil
    if not l.cards and not l.items then E.NextStep(run) end
    return true
end

---------------------------------------------------------------------------
-- A fight
---------------------------------------------------------------------------
local DOTS = {"bleed", "burn", "poison"}
E.DOTS = DOTS
E.DOT_SCHOOL = {bleed = "phys", burn = "fire", poison = "nature"}

function E.Snap(b)
    local s = {h = copy(b.h), e = {}, hand = copy(b.hand), draw = #b.draw, discard = #b.discard, turn = b.turn, mine = b.mine, last = copy(b.last)}
    for i, e in ipairs(b.e) do s.e[i] = copy(e) end
    return s
end
function E.Say(b, ev)
    if b.quiet then return end
    ev.s = E.Snap(b)
    b.ev[#b.ev + 1] = ev
end

function E.Plate(e) return floor(4 * e.k + 0.5) end
-- What every fight counts, starting at nothing. A fight saved by an older build gets what it doesn't know yet from here too,
-- so a new counter belongs in these lists and nowhere else.
local COUNTS = {"guard", "energy", "weak", "poison", "tough", "dodge", "spikes", "light", "wild", "moon", "charge"}
local FOE_COUNTS = {"guard", "power", "sunder", "bleed", "burn", "poison", "chill", "weak", "steady", "fed"}
local LISTS = {"feat", "later", "last", "held", "uses", "seen", "ev"}
function E.Fill(b)
    for _, k in ipairs(COUNTS) do b.h[k] = b.h[k] or 0 end
    for _, e in ipairs(b.e) do for _, k in ipairs(FOE_COUNTS) do e[k] = e[k] or 0 end end
    for _, k in ipairs(LISTS) do b[k] = b[k] or {} end
end
function E.StartFight(run, road)
    local st = E.Stats(run)
    local b = {rng = run.rng, st = st, ranks = copy(run.ranks), turn = 0, hand = {}, discard = {}, draw = {}, e = {}, played = 0, step = run.step, kind = road.kind,
        h = {hp = run.hp, max = run.max, power = st.power, charge = min(E.CHARGE, min(E.CARRY, run.charge or 0) + st.drum)}, oil = run.oil,
        hero = run.hero, early = run.war >= 7, from = run.hp}
    for _, id in ipairs(D.HEROES[run.hero].actions) do b.ranks[id] = D.Land(run.step) end
    local war = 1.23 + 0.037 * run.war
    local k = (road.kind == "boss" and 1 or 1 + 0.057 * (run.step - 1)) * war
    for i, id in ipairs(road.foes) do
        local d = D.FOES[id]
        local hp = floor(d.hp * k * (0.95 + E.Rand(b, 11) / 100) + 0.5)
        b.e[i] = {id = id, uid = i, hp = hp, max = hp, k = run.war >= 8 and road.kind ~= "fight" and run.step > 5 and k * 1.1 or k,
            move = d.boss and 1 or E.Rand(b, #d.moves), half = d.loop and d.loop + E.Rand(b, #d.moves - d.loop) or nil}
        if i == 1 and road.trait then
            local e = b.e[1]
            e.trait = road.trait
            if e.trait == "hulking" then e.max = floor(hp * 1.2 + 0.5); e.hp = e.max end
            if e.trait == "plated" then e.guard = E.Plate(e) end
        end
    end
    E.Fill(b)
    b.draw = shuffle(b, copy(run.deck))
    run.b, run.state = b, "fight"
    E.StartTurn(b)
    run.rng = b.rng
    return b
end

function E.Alive(b)
    for i, e in ipairs(b.e) do if e.hp > 0 then return i end end
end
local function finish(b)
    if b.over then return true end
    if b.h.hp <= 0 then b.over = "lost" elseif not E.Alive(b) then b.over = "won" end
    if b.over then b.mine = false; E.Say(b, {k = "over", won = b.over == "won"}) end
    return b.over ~= nil
end

function E.Draw(b, n)
    for _ = 1, n do
        if #b.hand >= E.MAX_HAND then break end
        if #b.draw == 0 then
            if #b.discard == 0 then break end
            b.draw, b.discard = shuffle(b, b.discard), {}
        end
        b.hand[#b.hand + 1] = table.remove(b.draw)
    end
    if b.mine then E.Say(b, {k = "draw", n = n}) end
end
local use
E.TIRE = 10 -- the turn from which monsters gain 2 Power a turn, so that no fight can go on for ever
function E.StartTurn(b)
    local h = b.h
    b.turn = b.turn + 1
    b.played, b.fang, b.coated, b.seen, b.hits, b.landed, b.kills = 0, false, nil, {}, 0, 0, 0
    b.free, b.grudge = nil, nil
    h.spikes = 0
    h.guard, h.dodge = 0, 0
    h.energy = max(0, E.ENERGY - (b.owe or 0))
    b.owe = (b.owe or 0) > E.ENERGY and b.owe - E.ENERGY or nil
    b.mine = false
    if h.poison > 0 then
        local n = E.Soak(b, h.poison, "nature")
        h.poison = h.poison - 1
        h.hp = max(0, h.hp - n)
        E.Say(b, {k = "hurt", n = n, stop = 0, school = "nature", dot = "Poison"})
        b.fromPoison = n
        if finish(b) then return end
    end
    if not b.peek then E.Opening(b) end -- peek: only a look ahead, see E.Foresee
end
-- The part of a turn the hero is awake for.
function E.Opening(b)
    if b.turn == E.TIRE - 2 then E.Say(b, {k = "warn", text = "The monsters grow restless: from turn " .. E.TIRE .. " they hit harder every turn"}) end
    if b.turn >= E.TIRE then
        for i in ipairs(b.e) do E.FoePower(b, i, 2) end
    end
    E.Draw(b, E.HAND)
    b.mine = true
    E.Lasting(b, "turn")
    local later = b.later
    b.later = {}
    for _, l in ipairs(later or {}) do -- what Written Twice kept for this turn
        if E.Alive(b) then
            E.Say(b, {k = "play", card = l.id, e = D.CARDS[l.id].aim and (b.e[l.t].hp > 0 and l.t or E.Alive(b)) or nil})
            if D.CARDS[l.id].last then b.last[#b.last + 1] = {id = l.id, rank = b.ranks[l.id] or 1} end
            use(b, l.id, l.t, l.x)
            if E.Alive(b) and l.x ~= "again" then E.Lasting(b, "used", l.id) end -- "again" is only the second half of Two Strings
        end
    end
    if not finish(b) then E.Say(b, {k = "turn"}) end
end

-- Armor or a resistance takes its number off a hit, but never more than half.
function E.Soak(b, n, school)
    return n - min(floor(n / 2), b.st[D.SCHOOLS[school].stat] + b.h.tough)
end
-- What a hit from the hero does, before the monster's Guard.
function E.Worked(b, t, base, school, mult, id)
    local h, e = b.h, t and b.e[t]
    local n = base + floor((h.power + (id and h.wild > 0 and E.WILD + h.moon or 0)) * (id and D.Share(id) or 1)) + (id and not b.fang and b.st.fang or 0) + (e and e.sunder or 0)
    n = n * (mult or 1)
    if h.weak > 0 then n = n * 0.75 end
    if e then
        local d = D.FOES[e.id]
        if d.weak == school then n = n * 1.5 elseif d.weak and d.weak == b.oil then n = n * 1.25 elseif d.tough == school then n = n * 0.67 end
    end
    return max(0, floor(n))
end
local function slain(b, i)
    local e = b.e[i]
    e.guard, e.bleed, e.burn, e.poison, e.stun = 0, 0, 0, 0, nil
    b.kills = (b.kills or 0) + 1
    E.Feat(b, "slain", b.kills)
    E.Say(b, {k = "slain", e = i})
    if b.st.tooth > 0 and b.h.hp > 0 and b.h.hp < b.h.max then
        local n = min(b.st.tooth, b.h.max - b.h.hp)
        b.h.hp = b.h.hp + n
        E.Say(b, {k = "heal", n = n})
    end
end
local function damage(b, i, n, school, dot)
    local e = b.e[i]
    local stop = min(e.guard, n)
    e.guard = e.guard - stop
    e.hp = max(0, e.hp - (n - stop))
    local d = D.FOES[e.id]
    E.Say(b, {k = "hit", e = i, n = n - stop, stop = stop, school = school, dot = dot, wide = b.wide, mark = (d.weak == school or not dot and d.weak and d.weak == b.oil) and 1 or d.tough == school and -1 or 0})
    if e.hp <= 0 then slain(b, i)
    elseif e.half and not e.woken and e.hp <= e.max * (b.early and 2 / 3 or 0.5) then
        e.woken = true
        E.Say(b, {k = "warn", text = d.wounded})
    end
end
function E.Hit(b, i, base, school, mult)
    local e = b.e[i]
    if not e or e.hp <= 0 then return end
    local n = E.Worked(b, i, base, school, mult, b.now)
    if b.now then b.fang = true end -- what works by itself leaves the fang alone
    E.Feat(b, "hit", n)
    damage(b, i, n, school)
    b.landed = (b.landed or 0) + 1
    E.Lasting(b, "land", i, b.landed)
    if e.trait == "barbed" and b.h.hp > 1 then E.Pay(b, 1) end
end
function E.HitAll(b, base, school)
    b.wide = true
    for i in ipairs(b.e) do E.Hit(b, i, base, school) end
    b.wide = nil
end
function E.Dot(b, i, kind, n, raw)
    local e = b.e[i]
    if e.hp <= 0 then return end
    n = n + (raw and 0 or b.st.feather)
    e[kind] = e[kind] + n
    E.Feat(b, kind, e[kind])
    E.Say(b, {k = "mark", e = i, text = kind:gsub("^%l", string.upper) .. " " .. n, school = E.DOT_SCHOOL[kind]})
end
function E.Sunder(b, i, n)
    local e = b.e[i]
    if e.hp <= 0 then return end
    e.sunder = e.sunder + n
    E.Feat(b, "marked", e.sunder)
    E.Say(b, {k = "mark", e = i, text = b.hero == "maelis" and "Marked" or "Armor cracked", school = "phys"})
end
-- Its Burn does not fall for n turns.
function E.Feed(b, i, n)
    local e = b.e[i]
    if e.hp <= 0 then return end
    e.fed = (e.fed or 0) + n
    E.Say(b, {k = "mark", e = i, text = "Burn holds", school = "fire"})
end
-- The best the hero did in this fight, for the feats that open new abilities.
function E.Feat(b, what, n) if b.feat and n > (b.feat[what] or 0) then b.feat[what] = n end end
function E.Living(b) local n = 0; for _, e in ipairs(b.e) do if e.hp > 0 then n = n + 1 end end return n end
-- Is this monster about to do something other than hit?
function E.Harmless(b, i) local e = b.e[i]; return e.stun ~= nil or not D.FOES[e.id].moves[e.move].n end
-- A stunned monster loses its next move, then can't be stunned for 2 turns.
function E.Steady(b, i) return b.e[i] and b.e[i].hp > 0 and b.e[i].steady > 0 end
function E.Stun(b, i, word)
    local e = b.e[i]
    if e.hp <= 0 or e.stun then return end
    if e.steady > 0 then E.Say(b, {k = "mark", e = i, text = "Resists", school = "phys"}); return end
    e.stun = word or "Stunned"
    if word == "Frozen" then b.frozen = (b.frozen or 0) + 1; E.Feat(b, "frozen", b.frozen) end
    E.Say(b, {k = "mark", e = i, text = e.stun .. "!", school = word and "frost" or "phys"})
end
-- Champions and bosses take one Chill more.
function E.Freezes(e) local d = D.FOES[e.id]; return (d.boss or d.elite) and 3 or 2 end
function E.Chill(b, i, n)
    local e = b.e[i]
    if e.hp <= 0 or e.stun then return end
    if e.steady > 0 then E.Say(b, {k = "mark", e = i, text = "Resists Chill", school = "frost"}); return end
    e.chill = e.chill + n
    if e.chill >= E.Freezes(e) then e.chill = 0; E.Stun(b, i, "Frozen") else E.Say(b, {k = "mark", e = i, text = "Chill " .. e.chill, school = "frost"}) end
end
function E.Weaken(b, i, n)
    local e = b.e[i]
    if e.hp <= 0 then return end
    e.weak = max(e.weak, n)
    E.Say(b, {k = "mark", e = i, text = "Weakened", school = "shadow"})
end
function E.Guard(b, n) b.h.guard = b.h.guard + n; E.Feat(b, "guard", b.h.guard); E.Say(b, {k = "guard", n = n}) end
function E.Power(b, n) b.h.power = b.h.power + n; E.Say(b, {k = "buff", text = "+" .. n .. " Power"}) end
function E.Toughen(b, n) b.h.tough = b.h.tough + n; E.Say(b, {k = "buff", text = "+" .. n .. " Armor and resistances"}) end
function E.Energy(b, n) b.h.energy = b.h.energy + n; E.Say(b, {k = "buff", text = "+" .. n .. " Energy"}) end
function E.Pay(b, n)
    n = min(n, b.h.hp - 1)
    b.h.hp = b.h.hp - n
    E.Say(b, {k = "hurt", n = n, stop = 0, school = "phys", own = true})
end

function E.Heal(b, n)
    n = min(n, b.h.max - b.h.hp)
    b.h.hp = b.h.hp + n
    b.healed = (b.healed or 0) + n
    E.Feat(b, "healed", b.healed)
    if n > 0 then E.Say(b, {k = "heal", n = n}) end
end
-- Dorrin's Light: gathered, held for the whole fight, and spent.
E.LIGHT = 10
function E.Light(b, n)
    b.h.light = min(E.LIGHT, b.h.light + n)
    E.Feat(b, "light", b.h.light)
    E.Say(b, {k = "buff", text = "+" .. n .. " Light"})
    E.Lasting(b, "light")
end
function E.Shine(b, n) -- spends it, all or n, and says how much that was
    n = min(n or b.h.light, b.h.light)
    b.h.light = b.h.light - n
    return n
end
-- Fenna is Wild (1) or Calm (0) until something turns her.
E.WILD = 2
function E.Wild(b, on)
    if b.h.wild == on then return end
    b.h.wild = on
    b.turned = (b.turned or 0) + 1
    E.Feat(b, "turned", b.turned)
    E.Say(b, {k = "buff", text = on == 1 and "Wild" or "Calm"})
    E.Lasting(b, "shift")
end
function E.Dodge(b, n) b.h.dodge = b.h.dodge + n; E.Say(b, {k = "buff", text = "Dodge " .. b.h.dodge}) end
function E.Spikes(b, n) b.h.spikes = b.h.spikes + n; E.Say(b, {k = "buff", text = "Spikes " .. b.h.spikes}) end
function E.Steal(b, n) b.stolen = (b.stolen or 0) + n; E.Say(b, {k = "buff", text = "+" .. n .. " gold"}) end
function E.FoePower(b, i, n)
    local e = b.e[i]
    if e.hp <= 0 then return end
    e.power = e.power + n
    E.Say(b, {k = "mark", e = i, text = "+" .. n .. " Power", school = "fire"})
end
function E.Make(b, id, n, rank) -- new cards straight into the hand
    b.ranks[id] = max(b.ranks[id] or 1, rank or 1)
    for _ = 1, n do if #b.hand < E.MAX_HAND then b.hand[#b.hand + 1] = id end end
    E.Say(b, {k = "draw", n = n})
end
local function drop(b, id) if not D.CARDS[id].token then b.discard[#b.discard + 1] = id end end
function E.Cycle(b, more)
    local n = #b.hand
    for _, id in ipairs(b.hand) do drop(b, id) end
    b.hand = {}
    E.Draw(b, n + more)
end
function E.Retrieve(b, n) -- the top of the discard pile back into the hand
    for _ = 1, n do
        if #b.discard == 0 or #b.hand >= E.MAX_HAND then break end
        b.hand[#b.hand + 1] = table.remove(b.discard)
    end
    E.Say(b, {k = "draw", n = n})
end
-- Runs what the abilities that last do at this moment: "turn", "hurt", "land" or
-- "used"; with only = "idol", just the idols.
function E.Lasting(b, when, ...)
    local now, only = b.now, when == "turn" and ... or nil
    b.now = nil -- the hero's Power counts in full for what they do
    for _, x in ipairs(b.last) do
        local c = D.CARDS[x.id]
        local f = c[when] or only and c.wake -- idols that have no turn of their own do something when woken
        if f and (not only or c[only]) then f(E, b, E.Values(x.id, x.rank), ...) end
    end
    b.now = now
end

function E.Values(id, rank) return D.CARDS[id].v[rank or 1] end
-- What it takes right now; an ability that spends everything needs at least 1.
function E.Price(id, rank) local c = D.CARDS[id]; return c.costs and c.costs[rank or 1] or c.cost end
function E.Cost(b, id)
    if D.CARDS[id].x then return b.free and 0 or max(1, b.h.energy) end
    return b.free and 0 or E.Price(id, b.ranks[id])
end
function E.CanPlay(b, slot)
    local id = b.hand[slot]
    return b.mine and not b.over and id and E.Cost(b, id) <= b.h.energy
end
function use(b, id, t, x)
    local c = D.CARDS[id]
    if c.aim and b.e[t].hp <= 0 then t = E.Alive(b) end -- the second of two uses finds a new target
    if t then
        local n, now = b.uses[id] or 0, b.now
        b.now = id
        c.play(E, b, E.Values(id, b.ranks[id]), t, x, n, b.ranks[id] or 1)
        b.now = now
        b.uses[id] = n + 1
    end
end
function E.Play(b, slot, t)
    if not E.CanPlay(b, slot) then return end
    local id = b.hand[slot]
    local c = D.CARDS[id]
    if c.aim and not (b.e[t] and b.e[t].hp > 0) then return end
    local x = E.Cost(b, id)
    if b.free and (c.x or E.Price(id, b.ranks[id]) > 0) then b.free = nil; if c.x then x = max(1, b.h.energy) end else b.h.energy = b.h.energy - x end
    table.remove(b.hand, slot)
    b.played = b.played + 1
    E.Feat(b, "played", b.played)
    if not b.seen[id] then b.seen[id] = true; b.h.charge = min(E.CHARGE, b.h.charge + 1) end
    local echo = b.echo == true and 1 or b.echo or 0 -- how many uses of Written Twice still wait
    local twice = echo > 0
    b.echo = max(0, echo - 1)
    E.Say(b, {k = "play", card = id, slot = slot, e = c.aim and t or nil})
    if c.last then b.last[#b.last + 1] = {id = id, rank = b.ranks[id] or 1} end
    if c.idol then
        local n = 0
        for _, l in ipairs(b.last) do if D.CARDS[l.id].idol then n = n + 1 end end
        E.Feat(b, "idols", n)
    end
    use(b, id, t or 1, x)
    if twice then b.later = b.later or {}; b.later[#b.later + 1] = {id = id, t = t or 1, x = x}; E.Say(b, {k = "buff", text = "Written down"}) end
    if E.Alive(b) then E.Lasting(b, "used", id) end
    if c.once or c.last then b.gone = (b.gone or 0) + 1 else drop(b, id) end
    if not finish(b) then E.Say(b, {k = "turn"}) end
    return true
end
-- The hero's two special moves share one meter. Each different ability used in a
-- turn fills it by one; a full meter pays for either move.
-- Up to half a meter is kept for the next fight.
E.CHARGE, E.CARRY = 8, 4
function E.CanAct(b) return b.mine and not b.over and b.h.charge >= E.CHARGE end
function E.Act(b, k, t)
    local id = D.HEROES[b.hero].actions[k]
    local c = D.CARDS[id]
    if not E.CanAct(b) or c.aim and not (b.e[t] and b.e[t].hp > 0) then return end
    b.h.charge = 0
    E.Say(b, {k = "play", card = id, e = c.aim and t or nil})
    use(b, id, t or 1, 0)
    if b.st.heart > 0 and E.Alive(b) then E.Guard(b, b.st.heart) end
    if not finish(b) then E.Say(b, {k = "turn"}) end
    return true
end

-- The move a monster shows: what one hit does after armor and resistance.
function E.Intent(b, i)
    local e = b.e[i]
    if e.hp <= 0 then return end
    local m = D.FOES[e.id].moves[e.move]
    if not m.n then return m end
    local n = floor(m.n * e.k + 0.5) + e.power
    if e.weak > 0 then n = floor(n * 0.75) end
    return m, E.Soak(b, n, m.school), m.times or 1, n
end

-- The move after the one a monster is showing.
function E.After(e)
    local d = D.FOES[e.id]
    if e.half and e.woken and (not e.halved or e.again and e.move == d.loop) then return e.half end -- from then on it ends every round
    return (e.back or e.move) % (d.loop or #d.moves) + 1
end
local function advance(e)
    local to = E.After(e)
    if to == e.half then e.back, e.halved, e.again = e.move, true, nil
    else e.back = nil; if to == 1 then e.again = true end end
    e.move = to
end

local function act(b, i)
    local e, h = b.e[i], b.h
    local d = D.FOES[e.id]
    e.guard = 0
    for _, k in ipairs(DOTS) do
        if e[k] > 0 and e.hp > 0 then
            local n, school = e[k], E.DOT_SCHOOL[k]
            if k == "bleed" and not E.Harmless(b, i) then n = floor(n * 1.5) end -- striking tears the wound open
            if d.weak == school then n = floor(n * 1.5) elseif d.tough == school then n = floor(n * 0.67) end
            if k == "burn" and (e.fed or 0) > 0 then e.fed = e.fed - 1 elseif not (k == "poison" and e.weak > 0) then e[k] = e[k] - 1 end
            damage(b, i, n, school, k)
        end
    end
    if e.hp <= 0 then return end
    if e.stun then
        E.Say(b, {k = "skip", e = i, text = e.stun})
        e.stun, e.steady = nil, 3
        advance(e)
    else
        local m, n, times, raw = E.Intent(b, i)
        E.Say(b, {k = "act", e = i, name = m.name, hits = m.n ~= nil, school = m.school})
        local touched = not m.n -- a move that is dodged in full brings no Poison or Weaken either
        for _ = 1, m.n and times or 0 do
            local missed = h.dodge > 0
            if missed then h.dodge = h.dodge - 1; b.dodged = (b.dodged or 0) + 1; E.Feat(b, "dodged", b.dodged); E.Say(b, {k = "dodge", e = i}) end
            touched = touched or not missed
            local n = missed and 0 or n
            local stop = min(h.guard, n)
            h.guard = h.guard - stop
            h.hp = max(0, h.hp - (n - stop))
            if not missed then
                E.Say(b, {k = "hurt", n = n - stop, stop = stop, soak = raw - n, school = m.school, e = i})
                if finish(b) then return end
                b.hits = b.hits + 1
                E.Lasting(b, "hurt", i, b.hits, n - stop)
                if e.hp <= 0 then return end -- a snare or an idol got it first
                if h.spikes > 0 and n > 0 and stop == n then
                    damage(b, i, h.spikes, "phys", "thorn")
                    if e.hp <= 0 then return end
                end
            end
            if e.trait == "leeching" and e.hp < e.max and n - stop > 1 then
                local heal = min(e.max - e.hp, floor((n - stop) / 2))
                e.hp = e.hp + heal
                E.Say(b, {k = "mark", e = i, text = "+" .. heal .. " health", school = "nature"})
            end
            if b.st.thorn > 0 and not missed then
                damage(b, i, b.st.thorn, "phys", "thorn")
                if e.hp <= 0 then return end
            end
        end
        if m.poison and touched then h.poison = h.poison + m.poison; E.Say(b, {k = "curse", text = "Poison " .. m.poison, school = "nature"}) end
        if m.weaken and touched then h.weak = max(h.weak, m.weaken + 1); E.Say(b, {k = "curse", text = "Weakened", school = "shadow"}) end
        if m.guard then e.guard = floor(m.guard * e.k + 0.5); E.Say(b, {k = "foeguard", e = i, n = e.guard}) end
        if m.buff then e.power = e.power + m.buff; E.Say(b, {k = "mark", e = i, text = "+" .. m.buff .. " Power", school = "fire"}) end
        if m.buffall then
            for j, x in ipairs(b.e) do if x.hp > 0 then x.power = x.power + m.buffall; E.Say(b, {k = "mark", e = j, text = "+" .. m.buffall .. " Power", school = "shadow"}) end end
        end
        if e.trait == "plated" then e.guard = e.guard + E.Plate(e); E.Say(b, {k = "foeguard", e = i, n = E.Plate(e)}) end
        if e.trait == "furious" then e.power = e.power + 1; E.Say(b, {k = "mark", e = i, text = "+1 Power", school = "fire"}) end
        advance(e)
    end
    if e.weak > 0 then e.weak = e.weak - 1 end
    if e.steady > 0 then e.steady = e.steady - 1 end
end

function E.EndTurn(b)
    if not b.mine or b.over then return end
    b.mine = false
    local keep = {}
    b.held = {} -- how many copies of an ability were kept for the next turn
    for _, id in ipairs(b.hand) do
        if D.CARDS[id].hold then keep[#keep + 1] = id; b.held[id] = (b.held[id] or 0) + 1 else b.discard[#b.discard + 1] = id end
    end
    b.hand = keep
    E.Say(b, {k = "foes"})
    for i, e in ipairs(b.e) do
        if e.hp > 0 then act(b, i); if finish(b) then return true end end
    end
    if b.h.weak > 0 then b.h.weak = b.h.weak - 1 end
    E.StartTurn(b)
    return true
end

---------------------------------------------------------------------------
-- Ability text, with the numbers as they are right now
---------------------------------------------------------------------------
-- b is a fight, or nil with the hero's Power in st.
function E.Text(id, rank, b, st, t)
    local c, v = D.CARDS[id], E.Values(id, rank)
    return (c.text:gsub("{([ds]?)(%d)}", function(dmg, i)
        local base = v[tonumber(i)]
        if dmg == "" then return tostring(base) end
        local n = b and E.Worked(b, t, base, dmg == "s" and "shadow" or c.school, nil, not c.last and id or nil) or base + floor((st and st.power or 0) * (c.last and 1 or D.Share(id)))
        if n == base then return tostring(n) end
        return (n > base and "|cff7dff5a" or "|cffff6a50") .. n .. "|r"
    end))
end
-- forged = also show what one more forging would add
function E.ItemText(it, forged)
    local d, s = D.ITEMS[it.id], E.ItemStats(it)
    local t = {}
    local function plus(k) return forged and it.up < D.MAX_FORGE and d.up[k] and " |cff7dff5a(+" .. d.up[k] .. ")|r" or "" end
    for _, k in ipairs({"power", "armor", "health", "fire", "frost", "nature", "shadow"}) do
        if (s[k] or 0) > 0 or plus(k) ~= "" then t[#t + 1] = "+" .. (s[k] or 0) .. " " .. D.STAT_NAMES[k] .. plus(k) end
    end
    if d.text then t[#t + 1] = (d.text:gsub("{(%w+)}", function(k) return s[k] .. plus(k) end)) end
    return t
end
-- What changes when one piece replaces another of its slot: {stat, change} pairs.
function E.Compare(it, old)
    local a, b, t = E.ItemStats(it), E.ItemStats(old), {}
    for _, k in ipairs({"power", "armor", "health", "fire", "frost", "nature", "shadow"}) do
        local n = (a[k] or 0) - (b[k] or 0)
        if n ~= 0 then t[#t + 1] = {k, n} end
    end
    return t
end
local function clone(x)
    if type(x) ~= "table" then return x end
    local o = {}
    for k, v in pairs(x) do if k ~= "ev" then o[k] = clone(v) end end
    return o
end
-- What a card would do to a fight if it were played now.
-- slot is a place in the hand, or the hero's special move act.
function E.Try(b, slot, t, act)
    local c = clone(b)
    c.ev, c.quiet, c.dry = {}, true, true -- dry: a hit on a monster picked by chance stays a secret
    if act then if E.Act(c, act, t) then return c end elseif E.Play(c, slot, t) then return c end
end
-- What the coming monster turn will cost: what gets through, the hits before
-- Guard and Dodge, and how much of it is Poison. Quick and close; E.Foresee is exact.
function E.Incoming(b)
    local total, dodge, poison, all = 0, b.h.dodge, b.h.poison, 0
    for i, e in ipairs(b.e) do
        if e.hp > 0 and not e.stun then
            local m, n, times = E.Intent(b, i)
            local touched = not m.n
            for _ = 1, m.n and times or 0 do
                all = all + n
                if dodge > 0 then dodge = dodge - 1 else total = total + n; touched = true end
            end
            if m.poison and touched then poison = poison + m.poison end
        end
    end
    poison = poison > 0 and E.Soak(b, poison, "nature") or 0
    return max(0, total - b.h.guard) + poison, all, poison
end
-- Plays the monster turn on a copy: the health lost, how much of it to Poison, and whether the hero falls.
function E.Foresee(b)
    local c = clone(b)
    c.ev, c.quiet, c.mine, c.peek, c.fromPoison = {}, true, true, true, nil
    E.EndTurn(c)
    return max(0, b.h.hp - c.h.hp), min(c.fromPoison or 0, b.h.hp), c.over == "lost"
end
-- What a rank adds, in words: {"Damage 8 to 11", ...}.
local WORDS = {more = "Extra", ["for"] = "Damage", ["less"] = "Less"}
function E.Grows(id, rank, st)
    local c, t = D.CARDS[id], {}
    local a, z = c.v[rank], c.v[rank + 1]
    if not z then return t end
    if E.Price(id, rank) ~= E.Price(id, rank + 1) then t[1] = "Cost " .. E.Price(id, rank) .. " to " .. E.Price(id, rank + 1) end
    for k in ipairs(a) do
        if a[k] ~= z[k] then
            local before, kind, after = c.text:match("(%a*):? ?{([ds]?)" .. k .. "}%%? ?(%a*)")
            local add = kind ~= "" and floor((st and st.power or 0) * (c.last and 1 or D.Share(id))) or 0
            local word = kind ~= "" and "Damage" or c.text:find("Turns: {" .. k .. "}", 1, true) and "Turns" or WORDS[after] or after
            word = c.grow and c.grow[k] or word
            t[#t + 1] = word:gsub("^%l", string.upper) .. " " .. a[k] + add .. " to " .. z[k] + add
        end
    end
    return t
end
