-- Project X: the rules. Pure Lua with no game calls and only plain tables in
-- the state, so a fight can be saved, copied for the forecast, and tested.
--
-- Time is counted in beats. Each hero has a `ready` beat; the earliest acts,
-- and playing a card moves that hero later by its cost. On one beat the order
-- is: new spells begin, bombs go off, heroes act, spells land.
local ADDON, ns = ...
local E = {}
ns.Engine = E
local D = ns.Data

E.HAND = 3
E.WARD_BEATS = 6
E.WARD_MAX = 30
E.LIGHT_MAX = 30
E.DELAY_MAX = 4
E.MAX_FOES = 3

-- Random numbers kept in the state, so a saved run replays the same way.
function E.Random(s, n)
    s.rng = (s.rng * 48271) % 2147483647
    return s.rng % n + 1
end
local function shuffle(s, t)
    for i = #t, 2, -1 do
        local j = E.Random(s, i)
        t[i], t[j] = t[j], t[i]
    end
    return t
end
local function copy(v)
    if type(v) ~= "table" then return v end
    local r = {}
    for k, x in pairs(v) do r[k] = copy(x) end
    return r
end
E.Copy = copy

function E.Say(b, ev)
    ev.t = b.now
    if b.snap then ev.s = E.Snap(b) end -- the screen draws each step from this
    b.ev[#b.ev + 1] = ev
end

-- What the fight screen shows, frozen at one moment.
function E.Snap(b)
    local s = {now = b.now, active = b.active, h = {}, e = {}, bombs = {}}
    for i, h in ipairs(b.h) do
        s.h[i] = {hp = h.hp, ward = h.ward, light = h.light, dodge = h.dodge, ready = h.ready, threat = h.threat, edge = h.edge, power = h.power}
    end
    for i, e in ipairs(b.e) do
        local x = {id = e.id, uid = e.uid, hp = e.hp, max = e.max, ward = e.ward}
        if e.cast then
            local sp = E.Spell(e)
            x.cast = {name = sp.name, from = e.cast.from, land = e.cast.land, brk = e.cast.brk, full = sp.brk, late = e.cast.late,
                dmg = sp.dmg, aim = sp.aim, text = sp.text, who = E.Targets(b, i)}
        end
        s.e[i] = x
    end
    for i, x in ipairs(b.bombs) do s.bombs[i] = {uid = x.uid, at = x.at, t = x.t, n = x.n} end
    return s
end

---------------------------------------------------------------------------
-- A run
---------------------------------------------------------------------------
function E.NewRun(seed)
    local run = {rng = (seed or 1) % 2147483646 + 1, step = 1, state = "map", heroes = {}, path = {}, beats = 0, broken = 0}
    for _ = 1, 5 do E.Random(run, 2) end
    for i, id in ipairs(D.PARTY) do
        local h = D.HEROES[id]
        run.heroes[i] = {id = id, hp = h.hp, max = h.hp, deck = copy(h.deck)}
    end
    for i, stop in ipairs(D.PATH) do run.path[i] = E.Random(run, #stop.foes) end
    return run
end

function E.StartFight(run)
    local stop = D.PATH[run.step]
    local b = {now = 0, rng = E.Random(run, 2147483640), h = {}, e = {}, bombs = {}, ev = {}, broken = 0, serial = 0}
    run.b, run.state = b, "fight"
    for i, r in ipairs(run.heroes) do
        b.h[i] = {id = r.id, hp = r.hp, max = r.max, ward = 0, wardT = 0, light = 0, dodge = 0, ready = 0,
            threat = D.HEROES[r.id].threat, draw = shuffle(b, copy(r.deck)), hand = {}, gone = {}}
        E.Draw(b, i)
    end
    for i, id in ipairs(stop.foes[run.path[run.step]]) do E.AddFoe(b, id, i - 1) end
    E.Advance(b)
    return b
end

-- Call once the fight is over. Moves the run on to rewards, victory or defeat.
function E.EndFight(run)
    local b = run.b
    if not b or not b.over then return end
    run.beats, run.broken = run.beats + b.now, run.broken + b.broken
    for i, r in ipairs(run.heroes) do r.hp = math.max(0, b.h[i].hp) end
    run.b = nil
    if b.over == "lost" then run.state = "lost"; return end
    if run.step >= #D.PATH then run.state = "won"; return end
    for _, r in ipairs(run.heroes) do -- a rest at the wagon
        r.hp = math.min(r.max, math.max(r.hp, 0) + math.ceil(r.max * 0.2))
    end
    run.state, run.rewards, run.picked = "reward", {}, {}
    for i, r in ipairs(run.heroes) do
        run.rewards[i] = {}
        local pool = shuffle(run, copy(D.HEROES[r.id].pool))
        for k = 1, 3 do run.rewards[i][k] = pool[k] end
    end
end

-- One new card per hero (slot 1 to 3), or 0 to skip.
function E.PickReward(run, hero, slot)
    if run.state ~= "reward" or run.picked[hero] then return end
    run.picked[hero] = slot
    if slot > 0 then
        local deck = run.heroes[hero].deck
        deck[#deck + 1] = run.rewards[hero][slot]
    end
    for i in ipairs(run.heroes) do if not run.picked[i] then return end end
    run.step, run.state, run.rewards, run.picked = run.step + 1, "map", nil, nil
end

---------------------------------------------------------------------------
-- Cards in hand
---------------------------------------------------------------------------
function E.Draw(b, i)
    local h = b.h[i]
    while #h.hand < E.HAND do
        if #h.draw == 0 then
            if #h.gone == 0 then return end
            h.draw, h.gone = shuffle(b, h.gone), {}
        end
        h.hand[#h.hand + 1] = table.remove(h.draw)
    end
end

---------------------------------------------------------------------------
-- Monsters
---------------------------------------------------------------------------
local function alive(list)
    local n = 0
    for _, u in ipairs(list) do if u.hp > 0 then n = n + 1 end end
    return n
end
E.Alive = alive

function E.AddFoe(b, id, wait)
    local d = D.FOES[id]
    local slot = #b.e + 1
    for i, e in ipairs(b.e) do if e.hp <= 0 then slot = i; break end end
    if slot > E.MAX_FOES then return end
    b.serial = b.serial + 1
    b.e[slot] = {id = id, uid = b.serial, hp = d.hp, max = d.hp, ward = 0, next = b.now + (wait or 0), turn = E.Random(b, #d.spells) - 1}
    if d.boss then b.e[slot].turn = 0 end
    return slot
end

function E.Spell(e)
    local d = D.FOES[e.id]
    return e.cast and (e.cast.rage and d.rage or d.spells)[e.cast.i]
end

local function begin(b, i)
    local e = b.e[i]
    local d = D.FOES[e.id]
    local rage = d.rage and e.hp <= e.max / 2
    if rage and not e.rage then e.rage, e.turn = true, 0; E.Say(b, {k = "rage", e = i}) end
    local list = rage and d.rage or d.spells
    local k
    for _ = 1, #list do -- skip a summon when the field is full
        e.turn = e.turn + 1
        k = (e.turn - 1) % #list + 1
        if not (list[k].summon and alive(b.e) >= E.MAX_FOES) then break end
    end
    local s = list[k]
    e.cast = {i = k, rage = rage or nil, from = b.now, land = b.now + s.time, brk = s.brk, late = 0}
    e.next = nil
    E.Say(b, {k = "cast", e = i, name = s.name})
end

-- Who a spell will hit if it lands right now (hero indexes).
function E.Targets(b, i)
    local s = E.Spell(b.e[i])
    local out = {}
    if not s or s.aim == "self" then return out end
    local best
    for k, h in ipairs(b.h) do
        if h.hp > 0 then
            if s.aim == "all" then out[#out + 1] = k
            elseif not best then best = k
            elseif s.aim == "threat" and h.threat > b.h[best].threat then best = k
            elseif s.aim == "weak" and h.hp < b.h[best].hp then best = k end
        end
    end
    if s.aim ~= "all" then out[1] = best end
    return out
end

local function hurtHero(b, k, dmg)
    local h = b.h[k]
    if h.hp <= 0 then return end
    if h.dodge > 0 then
        h.dodge = h.dodge - 1
        E.Say(b, {k = "dodge", h = k})
        return
    end
    local stop = math.min(h.ward, dmg)
    h.ward = h.ward - stop
    h.hp = math.max(0, h.hp - (dmg - stop))
    E.Say(b, {k = "hurt", h = k, n = dmg - stop, stop = stop, hp = h.hp})
    if stop > 0 then
        for j, w in ipairs(b.h) do if w.id == "brakka" and w.hp > 0 then E.Light(b, j, stop) end end
    end
    if h.hp <= 0 then E.Say(b, {k = "down", h = k}) end
end

local function land(b, i)
    local e = b.e[i]
    local s = E.Spell(e)
    local who = E.Targets(b, i)
    E.Say(b, {k = "land", e = i, name = s.name, who = who})
    e.cast, e.next = nil, b.now + 1
    if s.eat then for _, h in ipairs(b.h) do h.light = 0 end end
    for _, k in ipairs(who) do
        if s.dmg then hurtHero(b, k, s.dmg) end
        if s.wait and b.h[k].hp > 0 then b.h[k].ready = b.h[k].ready + s.wait end
    end
    if s.ward then e.ward = e.ward + s.ward; E.Say(b, {k = "foeward", e = i, n = s.ward}) end
    if s.summon then
        local slot = E.AddFoe(b, s.summon, 1)
        if slot then E.Say(b, {k = "summon", e = slot}) end
    end
end

---------------------------------------------------------------------------
-- Helpers the cards use
---------------------------------------------------------------------------
local function hitFoe(b, i, dmg, mult)
    local e = b.e[i]
    if not e or e.hp <= 0 then return end
    local stop = math.min(e.ward, dmg)
    e.ward = e.ward - stop
    local n = math.min(e.hp, dmg - stop)
    e.hp = e.hp - n
    if e.cast then e.cast.brk = math.max(0, e.cast.brk - (dmg - stop) * (mult or 1)) end
    E.Say(b, {k = "hit", e = i, n = dmg - stop, stop = stop, hp = e.hp})
    if e.hp <= 0 then
        e.cast, e.next = nil, nil
        E.Say(b, {k = "slain", e = i})
        return
    end
    if e.cast then
        if e.cast.brk <= 0 then
            local name = E.Spell(e).name
            e.cast, e.next = nil, b.now + 2
            b.broken = b.broken + 1
            E.Say(b, {k = "break", e = i, name = name})
        end
    end
end

function E.Threat(b, h, n) b.h[h].threat = b.h[h].threat + n end
function E.DropThreat(b, h) b.h[h].threat = 0; E.Say(b, {k = "buff", h = h, text = "Threat gone"}) end
function E.Taunt(b, h)
    local top = 0
    for _, x in ipairs(b.h) do if x.hp > 0 then top = math.max(top, x.threat) end end
    b.h[h].threat = top + 5
    E.Say(b, {k = "buff", h = h, text = "Most threat"})
end

function E.Hit(b, h, t, n, mult)
    local me = b.h[h]
    if me.edgeOn then n = n * 2 end
    me.threat = me.threat + n / 2
    hitFoe(b, t, n, mult)
end
function E.HitAll(b, h, n) for i in ipairs(b.e) do if b.e[i].hp > 0 then E.Hit(b, h, i, n) end end end

function E.Ward(b, h, n)
    local x = b.h[h]
    if x.hp <= 0 then return end
    x.ward = math.min(E.WARD_MAX, x.ward + n)
    x.wardT = b.now + E.WARD_BEATS
    E.Say(b, {k = "ward", h = h, n = n})
end
function E.WardAll(b, n) for i in ipairs(b.h) do E.Ward(b, i, n) end end
function E.Dodge(b, h) b.h[h].dodge = b.h[h].dodge + 1; E.Say(b, {k = "buff", h = h, text = "Ready to dodge"}) end
function E.Light(b, h, n) b.h[h].light = math.min(E.LIGHT_MAX, b.h[h].light + n); E.Say(b, {k = "light", h = h, n = n}) end
function E.SpendLight(b, h) local l = b.h[h].light; b.h[h].light = 0; return l end

function E.Delay(b, t, n)
    local e = b.e[t]
    if not e or e.hp <= 0 or not e.cast then return end
    local d = math.min(n, E.DELAY_MAX - e.cast.late)
    if d <= 0 then E.Say(b, {k = "nodelay", e = t}); return end
    e.cast.land, e.cast.late = e.cast.land + d, e.cast.late + d
    E.Say(b, {k = "delay", e = t, n = d})
end
function E.Delayed(b, t) local e = b.e[t]; return e and e.cast and e.cast.late > 0 end
function E.Soon(b, t, n) local e = b.e[t]; return e and e.cast and e.cast.land - b.now <= n end

function E.RandomEnemy(b)
    local up = {}
    for i, e in ipairs(b.e) do if e.hp > 0 then up[#up + 1] = i end end
    return up[E.Random(b, #up)] or 1
end

-- A bomb on enemy t (0 = all of them). It follows the monster, not the slot.
function E.Bomb(b, h, t, wait, n)
    b.serial = b.serial + 1
    b.bombs[#b.bombs + 1] = {uid = b.serial, h = h, at = b.now + wait, n = n + (b.h[h].power or 0), t = t, foe = t > 0 and b.e[t].uid or nil}
    E.Say(b, {k = "plant", e = t, h = h, uid = b.serial})
end
function E.HurryBombs(b, h, n)
    for _, x in ipairs(b.bombs) do x.at = math.max(b.now, x.at - n) end
    E.Say(b, {k = "buff", h = h, text = "Tick tick tick"})
end
local function blow(b, x, extra)
    local n = x.n + (extra or 0)
    local t = x.t
    if t > 0 and (b.e[t].uid ~= x.foe or b.e[t].hp <= 0) then -- its monster is gone: roll to another
        if alive(b.e) == 0 then return end
        t = E.RandomEnemy(b)
    end
    E.Say(b, {k = "boom", e = t, uid = x.uid})
    b.h[x.h].threat = b.h[x.h].threat + n / 2
    if t == 0 then for i in ipairs(b.e) do hitFoe(b, i, n) end else hitFoe(b, t, n) end
end
function E.BlowAll(b, extra)
    local list = b.bombs
    b.bombs = {}
    for _, x in ipairs(list) do blow(b, x, extra) end
end

function E.Hasten(b, h, n)
    local best
    for i, x in ipairs(b.h) do
        if i ~= h and x.hp > 0 and (not best or x.ready > b.h[best].ready) then best = i end
    end
    if not best then return end
    b.h[best].ready = math.max(b.now, b.h[best].ready - n)
    E.Say(b, {k = "buff", h = best, text = n .. " beats sooner"})
end

---------------------------------------------------------------------------
-- The clock
---------------------------------------------------------------------------
local function finish(b)
    if b.over then return true end
    if alive(b.e) == 0 then b.over = "won" elseif alive(b.h) == 0 then b.over = "lost" end
    if b.over then b.active = nil; E.Say(b, {k = "over", won = b.over == "won"}) end
    return b.over ~= nil
end

-- Runs the timeline until a hero may act or the fight ends.
function E.Advance(b)
    b.active = nil
    while not finish(b) do
        local t, kind, idx, rank = math.huge
        local function look(at, r, k, i)
            if at < t or (at == t and r < rank) then t, rank, kind, idx = at, r, k, i end
        end
        for i, e in ipairs(b.e) do
            if e.hp > 0 then
                if e.cast then look(e.cast.land, 4, "land", i) else look(e.next, 1, "begin", i) end
            end
        end
        for i, x in ipairs(b.bombs) do look(x.at, 2, "bomb", i) end
        for i, h in ipairs(b.h) do if h.hp > 0 then look(h.ready, 3, "hero", i) end end
        b.now = math.max(b.now, t)
        for _, h in ipairs(b.h) do if h.ward > 0 and h.wardT < b.now then h.ward = 0 end end
        if kind == "begin" then begin(b, idx)
        elseif kind == "bomb" then blow(b, table.remove(b.bombs, idx))
        elseif kind == "land" then land(b, idx)
        else
            b.active = idx
            E.Say(b, {k = "turn", h = idx})
            return idx
        end
    end
end

-- Another hero who is ready on this same beat may go first.
function E.Choose(b, i)
    local h = b.h[i]
    if b.active and h and h.hp > 0 and h.ready <= b.now then b.active = i; return true end
end

function E.CanPlay(b, slot, t)
    local h = b.active and b.h[b.active]
    local c = h and D.CARDS[h.hand[slot]]
    if not c then return false end
    if c.aim == "enemy" then return b.e[t] ~= nil and b.e[t].hp > 0 end
    return true
end

local DAMAGE = {slam = 1, flare = 1, doorstop = 1, beam = 1, dawnbreak = 1, snag = 1, twin = 1, between = 1, cutcast = 1, thread = 1, flurry = 1, perfect = 1}

function E.Play(b, slot, t)
    if not E.CanPlay(b, slot, t) then return false end
    local i = b.active
    local h = b.h[i]
    local id = table.remove(h.hand, slot)
    local c = D.CARDS[id]
    E.Say(b, {k = "play", h = i, card = id, e = c.aim == "enemy" and t or nil})
    h.ready = b.now + c.cost
    h.edgeOn = h.edge and DAMAGE[id] and true or nil
    if b.snap then b.ev[#b.ev].s = E.Snap(b) end
    c.play(E, b, i, t)
    if h.edgeOn then h.edge, h.edgeOn = nil, nil end
    h.gone[#h.gone + 1] = id
    E.Draw(b, i)
    E.Advance(b)
    return true
end

-- Always available: one beat, a small ward and three new cards.
function E.Brace(b)
    local i = b.active
    if not i then return false end
    local h = b.h[i]
    E.Say(b, {k = "brace", h = i})
    for _, id in ipairs(h.hand) do h.gone[#h.gone + 1] = id end
    h.hand = {}
    h.ready = b.now + 1
    E.Ward(b, i, 3)
    E.Draw(b, i)
    E.Advance(b)
    return true
end

-- Plays the card on a copy and returns the copy, with everything that will
-- happen before the next choice in its event list. slot 0 = Brace.
function E.Forecast(b, slot, t)
    local ev = b.ev
    b.ev = {}
    local c = copy(b)
    b.ev, c.snap = ev, nil
    if slot == 0 then E.Brace(c) elseif not E.Play(c, slot, t) then return end
    return c
end
