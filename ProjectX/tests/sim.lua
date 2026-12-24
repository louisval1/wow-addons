-- Plays many runs with three kinds of player and checks the rules hold.
--   lua5.1 tests/sim.lua [runs] [seed]
local ns = {}
for _, f in ipairs{"Data.lua", "Engine.lua"} do assert(loadfile(f))("ProjectX", ns) end
local E, D = ns.Engine, ns.Data
local N, seed0 = tonumber(arg[1]) or 300, tonumber(arg[2]) or 1

local function check(b)
    for _, h in ipairs(b.h) do
        assert(h.hp >= 0 and h.hp <= h.max and h.ward >= 0 and h.light >= 0)
        assert(#h.hand == 3, "hand size")
        assert(h.ready >= b.now or h.hp <= 0)
    end
    for i, e in ipairs(b.e) do
        assert(e.hp >= 0 and e.hp <= e.max)
        if e.hp > 0 then assert((e.cast ~= nil) ~= (e.next ~= nil), "foe " .. i .. " idle") end
        if e.cast then assert(e.cast.land >= b.now and e.cast.brk > 0 and e.cast.late <= E.DELAY_MAX) end
    end
    for _, x in ipairs(b.bombs) do assert(x.at >= b.now) end
end

-- What a position is worth to the "good" player: health, damage and danger.
local function value(b)
    if b.over == "won" then local s = 1e5; for _, h in ipairs(b.h) do s = s + h.hp * 3 end return s end
    if b.over == "lost" then return -1e5 end
    local s = 0
    for _, h in ipairs(b.h) do s = s + h.hp * 3 + (h.hp <= 0 and -80 or 0) + h.light * .8 + h.dodge * 6 + (h.power or 0) * 3 + (h.edge and 6 or 0) - (h.hp > 0 and (h.ready - b.now) * 2.2 or 0) end
    for i, e in ipairs(b.e) do
        if e.hp > 0 then
            s = s - e.hp * 1.6 - 14 - e.ward
            if e.cast then
                local sp = E.Spell(e)
                local close = 1 / (1 + (e.cast.land - b.now) * .35)
                for _, k in ipairs(E.Targets(b, i)) do
                    local h = b.h[k]
                    local through = h.dodge > 0 and 0 or math.max(0, (sp.dmg or 0) - (h.wardT >= e.cast.land and h.ward or 0))
                    s = s - close * 3 * through - (through >= h.hp and 40 * close or 0)
                end
                s = s - e.cast.brk * .25
            else s = s + 6 end
        end
    end
    for _, x in ipairs(b.bombs) do s = s + x.n * 1.35 end
    return s
end

local players = {
    random = function(b)
        local s = math.random(1, 3)
        local up = {}
        for i, e in ipairs(b.e) do if e.hp > 0 then up[#up + 1] = i end end
        return s, up[math.random(#up)]
    end,
    -- hits the first enemy with whatever is on the left
    simple = function(b) for i, e in ipairs(b.e) do if e.hp > 0 then return 1, i end end end,
    good = function(b)
        local bs, bt, bv = 0, nil, value(E.Forecast(b, 0)) - 3
        for s = 1, 3 do
            local aim = D.CARDS[b.h[b.active].hand[s]].aim
            for i = 1, aim and #b.e or 1 do
                if not aim or b.e[i].hp > 0 then
                    local v = value(E.Forecast(b, s, i))
                    if v > bv then bs, bt, bv = s, i, v end
                end
            end
        end
        return bs, bt
    end,
}

math.randomseed(seed0)
for _, who in ipairs{"random", "simple", "good"} do
    local won, died, turns, fights, beats, broken, casts, used = 0, {}, 0, 0, 0, 0, 0, {}
    for n = 1, N do
        local run = E.NewRun(seed0 * 7919 + n * 104729)
        while run.state ~= "won" and run.state ~= "lost" do
            if run.state == "map" then
                local b = E.StartFight(run)
                fights = fights + 1
                local guard = 0
                while not b.over do
                    check(b)
                    guard = guard + 1
                    assert(guard < 600, "fight never ends")
                    local s, t = players[who](b)
                    if s > 0 then local id = b.h[b.active].hand[s]; used[id] = (used[id] or 0) + 1 end
                    if s == 0 then assert(E.Brace(b)) else assert(E.Play(b, s, t)) end
                    turns = turns + 1
                    for _, ev in ipairs(b.ev) do if ev.k == "cast" then casts = casts + 1 end end
                    b.ev = {}
                end
                E.EndFight(run)
                if run.state == "lost" then died[run.step] = (died[run.step] or 0) + 1 end
            else
                for i = 1, 3 do E.PickReward(run, i, math.random(1, 3)) end
            end
        end
        if run.state == "won" then won = won + 1 end
        beats, broken = beats + run.beats, broken + run.broken
    end
    io.write(string.format("%-7s wins %3d%%  turns/fight %.1f  beats/fight %.1f  spells broken %d%%  lost at", who, won / N * 100, turns / fights, beats / fights, broken / casts * 100))
    for i = 1, #D.PATH do io.write(" ", died[i] or 0) end
    print()
    if who == "good" then
        local l = {}
        for id in pairs(D.CARDS) do l[#l + 1] = id .. " " .. (used[id] or 0) end
        table.sort(l); print("cards played: " .. table.concat(l, ", "))
    end
end
