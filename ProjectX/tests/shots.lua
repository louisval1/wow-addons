-- Drives the real addon through a run and dumps every screen for tools/render.py.
--   lua5.1 tests/shots.lua OUTDIR [HERO]
local mock = dofile("tests/wowmock.lua")
local out = arg[1] or "/tmp"
local hero = arg[2] or "krugga"
local ns = mock.load(".")
local M, F, E, D = ns.Screens, ns.Fight, ns.Engine, ns.Data
local function shot(n) mock.dump(M.stage, out .. "/" .. n .. ".txt") end
local function settle() for _ = 1, 900 do mock.advance(0.05); if not F.Busy() then return end end error("never settles") end
SlashCmdList.PROJECTX("")
mock.advance(0.3); shot("01-help"); M.help:Hide()
shot("02-heroes")
M.hero = hero
local run = E.NewRun(4242, hero, 0); run.used = {}
run.roads[1].foes = {"goblin", "gnoll"}
ns.db.run = run
M.Refresh(); shot("03-road")
M.Go(1); settle(); mock.advance(1); shot("04-fight")
F.over = 2; F.Hover(); F.Look(1); mock.advance(0.6); shot("05-hover"); F.over = nil; F.Look(nil)
local function film(name) for i = 1, 6 do mock.advance(0.1, 0.05); shot(name .. "-" .. i) end settle() end
for i, id in ipairs(run.b.hand) do if D.CARDS[id].aim then F.PlaySlot(i); film("06-play"); break end end
F.EndTurn(); film("07-foes")

local turns, seen = 0, {}
local function best(b) -- the most damage that fits, guarding when it would hurt
    local hurt = 0
    for i, e in ipairs(b.e) do if e.hp > 0 and not e.stun then local m, n, t = E.Intent(b, i); if m.n then hurt = hurt + n * t end end end
    local pick
    for i, id in ipairs(b.hand) do
        if E.CanPlay(b, i) then
            if (hurt > b.h.guard + 3) == not D.CARDS[id].aim then return i end
            pick = pick or i
        end
    end
    return pick
end
local steps = 0
while run.state ~= "won" and run.state ~= "lost" do
    steps = steps + 1; assert(steps < 3000)
    if run.state == "fight" then
        turns = turns + 1
        local kind = run.roads[run.road].kind .. run.step
        if not seen[kind] then seen[kind] = true; mock.advance(2); shot(string.format("2%d-%s", run.step, kind)) end
        if kind:find("boss") then run.b.h.hp = run.b.h.max end -- the tour has to reach the end
        local s = best(run.b)
        if s then F.PlaySlot(s) else F.EndTurn() end
        settle()
        if turns % 23 == 0 and run.state == "fight" then shot(string.format("3%d-turn%03d", run.step, turns)) end
    elseif run.state == "loot" then
        mock.advance(0.3)
        local k = run.loot.cards and "cards" or "items"
        if not seen[k .. run.step] then seen[k .. run.step] = true; shot("4" .. run.step .. "-loot-" .. k) end
        M.Pick(k, 1)
    elseif run.state == "event" then
        shot("8" .. run.step .. "-event-" .. run.event.id); mock.click(M.event.options[1])
        mock.advance(0.2); if run.event and not run.event.done then mock.click(M.event.options[2]) end
        shot("8" .. run.step .. "-event-done"); mock.press("Move on")
    elseif run.state == "shop" then
        run.gold = run.gold + 60; M.Refresh(); shot("5" .. run.step .. "-shop")
        mock.press("Move on")
    else
        shot("6" .. run.step .. "-road")
        run.gold = run.gold + 15
        M.inCamp = true; M.Refresh()
        for _, slot in ipairs(D.SLOTS) do E.Forge(run, slot) end
        for _, id in ipairs(E.Known(run)) do E.Train(run, id) end
        if run.step == 2 or run.step == 7 or run.step == 10 then run.gold = run.gold + 40; M.Refresh(); mock.advance(0.2); shot("7" .. run.step .. "-camp") end
        mock.press(M.toSpend and "Choose your road" or "Back")
        local r = 1
        for i, x in ipairs(run.roads) do if x.kind == "merchant" and not seen.shop then r = i; seen.shop = true elseif x.kind == "event" then r = i end end
        for i, x in ipairs(run.roads) do if x.kind == "rest" and run.hp < run.max * 0.6 then r = i end end
        run.hp = math.max(run.hp, math.floor(run.max * 0.6))
        M.Go(r)
    end
end
mock.advance(0.5); shot("90-end")
M.Report(); shot("91-report"); M.report:Hide()
io.write("run ", run.state, ", ", turns, " moves, ", #ns.db.log, " log lines\n")
-- save and load in the middle of a fight
for _, id in ipairs({"krugga", "selwyn"}) do ns.db.stats.heroes[id] = ns.db.stats.heroes[id] or {runs = 1, wins = 1, best = D.STEPS} end -- so that an Epic hero is open
ns.db.run = nil; M.Refresh(); mock.press("Begin with " .. D.HEROES[hero].name); shot("92-start"); mock.click(M.event.options[1]); mock.press("Set out"); M.inCamp = nil; M.Go(1); settle(); F.PlaySlot(1); mock.advance(0.1)
mock.fire("PLAYER_LOGOUT")
local hp = ns.db.run.b.e[1].hp
M.window:Hide(); F.Close(); M.Toggle(); settle()
assert(ns.db.run.b.e[1].hp == hp and not F.Busy())
mock.fire("PLAYER_REGEN_DISABLED"); assert(not M.window:IsShown())
mock.fire("PLAYER_REGEN_ENABLED"); assert(M.window:IsShown())
io.write("save, reopen and combat hiding ok\n")
