-- Drives the real addon through a run and dumps every screen for tools/render.py.
--   lua5.1 tests/shots.lua OUTDIR [HERO]
local mock = dofile("tests/wowmock.lua")
local out = arg[1] or "/tmp"
local hero = arg[2] or "krugga"
local ns = mock.load(".")
local M, F, E, D = ns.Screens, ns.Fight, ns.Engine, ns.Data
local function shot(n) mock.dump(M.stage, out .. "/" .. n .. ".txt") end
local function settle() for _ = 1, 900 do mock.advance(0.05); if not F.Busy() then mock.advance(0.6, 0.05); return end end error("never settles") end
SlashCmdList.PROJECTX("")
for _, b in ipairs({M.speedB, M.soundB, M.calmB}) do for _ = 1, 6 do b:GetScript("OnEnter")(b); mock.click(b) end; b:GetScript("OnLeave")(b) end -- every setting has its symbol and tip
mock.advance(0.6); M.help:Show(); shot("01-help"); M.help:Hide()
shot("02-heroes")
M.hero = hero
local run = E.NewRun(4242, hero, 0); run.used = {}
run.roads[1].foes = {"goblin", "gnoll"}
ns.db.run = run
M.Refresh(); shot("03-road")
M.Go(1); settle(); mock.advance(1); shot("04-fight")
for i = 2, 4 do F.Tip("next"); shot("04-tip" .. i) end
F.Tip("next"); assert(not F.S.tip:IsShown())
F.LookHero(); shot("05-hero"); F.Look(nil)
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
        run.b.h.hp = run.b.h.max -- the tour has to reach the end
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
        if M.picker:IsShown() then shot("8" .. run.step .. "-pick"); mock.click(M.picker.cards[1]); mock.click(M.box.go) end
        shot("8" .. run.step .. "-event-done"); mock.press("Move on")
    elseif run.state == "shop" then
        run.gold = run.gold + 60; M.Refresh(); assert(M.shield:IsShown()); shot("5" .. run.step .. "-shop")
        M.PickCard("forget", function() end); shot("5" .. run.step .. "-forget"); mock.click(M.picker.cards[1]); shot("5" .. run.step .. "-ask"); mock.click(M.box.go)
        mock.press("Move on"); if M.box:IsShown() then mock.click(M.box.go) end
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
if hero == "maelis" then -- an archer keeps the distance, and every hit is an arrow that lands before it hurts
    local done = ns.db.run
    local run = E.NewRun(5, hero, 0); run.used = {}; ns.db.run = run; M.inCamp = nil; M.Refresh()
    run.roads = {{kind = "fight", foes = {"gnoll", "goblin"}}}; M.Go(1); settle()
    for _, id in ipairs({"shot", "volley", "rico"}) do
        local b, far, seen, arrows = run.b, 0, {}, 0
        b.hand[1] = id; b.energy = 3; b.ranks[id] = b.ranks[id] or 1
        for _, e in ipairs(b.e) do e.hp, e.max = 200, 200 end
        F.frame:Hide(); F.b = nil; M.Refresh(); settle(); F.PlaySlot(1)
        for i = 1, 50 do
            mock.advance(0.04, 0.02)
            far = math.max(far, math.abs(F.S.hero.dx))
            for _, o in ipairs(F.S.bursts) do if o.t and o.lean and not seen[o.to] then seen[o.to] = true; arrows = arrows + 1 end end
            if i % 2 == 0 and i <= 24 then shot("arrow-" .. id .. "-" .. string.format("%02d", i)) end
        end
        settle()
        assert(far < 40, "the archer runs"); assert(arrows == (id == "shot" and 1 or id == "rico" and 2 or 4), id .. " arrows: " .. arrows)
    end
    ns.db.run = done; M.Refresh()
end
-- the menu: restart from any page
mock.click(M.menuB); shot("95-menu"); assert(M.menu:IsShown()); mock.click(M.again)
if M.box:IsShown() then mock.click(M.box.go) end
assert(ns.db.run.hero == hero and ns.db.run.step == 1 and not M.menu:IsShown())
mock.click(M.event.options[1]); mock.press("Set out"); M.inCamp = nil; M.Go(1); settle()
do
    local before = ns.db.run
    F.PlaySlot(1); mock.click(M.menuB); shot("96-menu-fight"); mock.click(M.again); assert(M.box:IsShown()); shot("97-restart"); mock.click(M.box.stay); assert(ns.db.run == before)
    mock.click(M.menuB); mock.click(M.again); mock.advance(1); mock.click(M.box.go)
    assert(ns.db.run ~= before and ns.db.run.hero == hero and ns.db.run.war == before.war and not F.frame:IsShown())
    mock.click(M.menuB); mock.click(M.other); mock.advance(1); mock.click(M.box.go); assert(not ns.db.run)
    mock.click(M.menuB); assert(not M.again.on); mock.click(M.again); assert(M.menu:IsShown() and not M.box:IsShown()); M.menu:Hide()
end
-- save and load in the middle of a fight
for _, id in ipairs({"krugga", "selwyn"}) do ns.db.stats.heroes[id] = ns.db.stats.heroes[id] or {runs = 1, wins = 1, best = D.STEPS} end -- so that an Epic hero is open
ns.db.run = nil; M.Refresh(); mock.press("Begin with " .. D.HEROES[hero].name); shot("92-start"); mock.click(M.event.options[1]); mock.press("Set out"); M.inCamp = nil; M.Go(1); settle(); F.PlaySlot(1); mock.advance(0.1)
mock.fire("PLAYER_LOGOUT")
local hp = ns.db.run.b.e[1].hp
M.window:Hide(); F.Close(); M.Toggle(); settle()
assert(ns.db.run.b.e[1].hp == hp and not F.Busy())
mock.fire("PLAYER_REGEN_DISABLED"); assert(not M.window:IsShown())
mock.fire("PLAYER_REGEN_ENABLED"); assert(not M.window:IsShown() and M.back:IsShown())
mock.click(M.back); assert(M.window:IsShown() and not M.back:IsShown() and not M.rest:IsShown()); settle(); mock.advance(0.6, 0.05)
ns.db.settings.combatHide = false
mock.fire("PLAYER_REGEN_DISABLED"); assert(M.window:IsShown()); mock.fire("PLAYER_REGEN_ENABLED")
ns.db.settings.combatHide = true
do -- keys still pressed for the character do nothing here until the player clicks
    local b, on = ns.db.run.b, M.rest:IsShown()
    local n, turn = b.played, b.turn
    assert(on, "no pause after combat"); shot("94-rest")
    for _ = 1, 8 do mock.advance(0.2, 0.05); M.Key(M.window, "1"); M.Key(M.window, "SPACE") end
    assert(b.played == n and b.turn == turn, "a key from the real fight played a card")
    M.rest:GetScript("OnMouseUp")(M.rest); assert(not M.rest:IsShown()); settle(); mock.advance(0.6, 0.05)
end
io.write("save, reopen and combat hiding ok\n")
-- hammering the space bar plays one monster turn out, never the next turn as well; an idle turn asks first
do
    local b = ns.db.run.b
    b.played = 0; local turn = b.turn
    F.EndTurn(); assert(b.turn == turn and F.sure, "an idle turn has to ask"); mock.advance(0.7, 0.05); F.EndTurn()
    assert(b.turn == turn + 1)
    for _ = 1, 40 do mock.advance(0.25, 0.05); M.Key(M.window, "SPACE") end
    assert(b.turn == turn + 1 and not F.Busy(), "hurrying ended another turn")
    mock.advance(1, 0.05); M.Key(M.window, "1"); assert(b.played == 1 or not E.CanPlay(b, 1)); settle()
end
-- a second card picked while the first still plays goes next; a double-click does not count
do
    local b = ns.db.run.b
    local function round(gap)
        b.hand, b.h.energy, b.played, b.over = {}, 3, 0, nil
        for i = 1, 3 do b.hand[i] = D.HEROES[hero].deck[i == 2 and 4 or 1] end
        for _, e in ipairs(b.e) do if e.hp > 0 then e.hp, e.max = 500, 500 end end
        b.h.hp = b.h.max; F.frame:Hide(); F.b = nil; M.Refresh(); settle()
        F.PlaySlot(1); mock.advance(gap, 0.05); F.PlaySlot(1); settle()
        return b.played
    end
    for speed = 1, 3 do ns.db.settings.speed = speed; if b.mine then for _, gap in ipairs({0.1, 0.15, 0.25}) do assert(round(gap) == 1, "a double-click played two cards") end end end
    ns.db.settings.speed = 1
    if b.mine then assert(round(0.1) == 1, "a double-click played two cards"); assert(round(0.45) == 1, "a slow double-click played two cards"); assert(round(0.6) == 2, "the second card was lost") end
    b.hand, b.h.energy = {}, 3
    for i = 1, 3 do b.hand[i] = D.HEROES[hero].deck[i == 2 and 4 or 1] end
    if b.mine then
        local n = b.played; F.frame:Hide(); F.b = nil; M.Refresh(); settle()
        M.Key(M.window, "1"); mock.advance(0.1, 0.05); M.Key(M.window, "2"); settle(); assert(b.played == n + 2, "two keys in a row are two cards")
        for speed = 1, 3 do -- 1 and then 2 are the first two cards, however long the player takes and however fast the game runs
            ns.db.settings.speed = speed
            for gap = 0.1, 1, 0.15 do
                local first, second = D.HEROES[hero].deck[1], D.HEROES[hero].deck[4]
                b.hand, b.h.energy, b.played, b.h.hp, b.uses = {first, second, first, second, first}, 3, 0, b.h.max, {}
                for _, e in ipairs(b.e) do if e.hp > 0 then e.hp, e.max = 500, 500 end end
                F.frame:Hide(); F.b = nil; M.Refresh(); settle(); mock.advance(0.5, 0.05)
                local got, was = {}, E.Play
                E.Play = function(b, i, ...) got[#got + 1] = b.hand[i]; return was(b, i, ...) end
                M.Key(M.window, "1"); mock.advance(gap, 0.05); M.Key(M.window, "2"); settle(); E.Play = was
                assert(got[1] == first and got[2] == second, "2 was not the second card")
                mock.advance(1.5, 0.05); for i = 1, #b.hand do assert(F.S.cards[i].num == i, "at rest the keys count from the left") end
            end
        end
        ns.db.settings.speed = 1
        if #b.e > 1 and b.e[1].hp > 0 and b.e[2].hp > 0 then -- aiming anew does not turn what was chosen before
            local id = D.HEROES[hero].deck[1]
            b.hand, b.h.energy, b.played, b.e[1].guard, b.e[2].guard = {id, id, id}, 3, 0, 0, 0
            F.frame:Hide(); F.b = nil; M.Refresh(); settle(); mock.advance(0.5, 0.05); F.Target(1)
            local h2 = b.e[2].hp
            M.Key(M.window, "1"); mock.advance(0.1, 0.05); M.Key(M.window, "2"); M.Key(M.window, "TAB"); settle()
            assert(b.played == 2 and b.e[2].hp == h2, "the waiting card changed its aim")
        end
        b.hand, b.h.energy, b.played = {}, 3, 0
        for i = 1, 4 do b.hand[i] = D.HEROES[hero].deck[i == 2 and 4 or 1] end
        F.frame:Hide(); F.b = nil; M.Refresh(); settle(); mock.advance(0.5, 0.05)
        local turn = b.turn; for i, key in ipairs({"1", "2", "3", "SPACE"}) do if i > 1 then mock.advance(0.1, 0.05) end; M.Key(M.window, key) end
        settle(); assert(b.turn == turn + 1 or F.sure, "a quick turn lost a key"); if b.turn == turn then assert(b.played == 3, "a quick turn lost a card") end
        b.mine = b.mine and not b.over
        if b.mine then F.queue = {}; b.h.hp, b.h.energy, b.played = b.h.max, 3, 1; mock.advance(1, 0.05); turn = b.turn; F.Unsure() end
        b.hand = {}; for i = 1, 3 do b.hand[i] = D.HEROES[hero].deck[i == 2 and 4 or 1] end
        F.frame:Hide(); F.b = nil; M.Refresh(); settle()
        turn = b.turn; F.PlaySlot(1); mock.advance(0.35, 0.05); F.EndTurn(); settle(); assert(b.turn == turn + 1, "End turn was lost")
    end
end
-- the fullest screens: a champion with every effect, eight cards, and a turn that would kill
run = ns.db.run
F.Close(); run.b = nil; run.step, run.path = 7, {}
E.MakeRoads(run); run.gear = {weapon = {id = D.HEROES[hero].weapons[1], q = 2, up = 1}}
run.roads[1] = {kind = "elite", foes = {"ogre"}, trait = "furious", i = 1, to = {1}}
for _, id in ipairs(E.Pool(run)) do if #run.deck < 20 then E.Learn(run, id) end end
M.Refresh(); M.Go(1); settle(); mock.advance(1)
local b, e = run.b, run.b.e[1]
e.poison, e.burn, e.bleed, e.sunder, e.weak, e.power, e.guard, e.chill, e.steady = 12, 9, 4, 6, 2, 5, 14, 1, 1
b.h.poison, b.h.weak, b.h.dodge, b.h.spikes, b.h.guard, b.h.hp, b.h.tough = 7, 2, 0, 5, 4, 9, 2
E.Draw(b, 3); b.ev = {}; F.frame:Hide(); F.b = nil; M.Refresh(); settle(); mock.advance(0.5); shot("95-full")
F.Look(1); shot("95-look"); F.LookHero(); shot("95-hero"); F.Look(nil)
if F.deadly then
    F.EndTurn(); assert(b.turn == 1, "a deadly turn has to ask"); F.EndTurn(); assert(b.turn == 1, "a double-click must not count"); shot("95-deadly")
    for _, gap in ipairs({0.1, 0.25, 0.4}) do for _ = 1, 12 do mock.advance(gap, 0.05); M.Key(M.window, "SPACE") end end
    assert(b.turn == 1 and not b.over, "hammering confirmed a deadly turn")
    F.S.cards[1].scripts.OnEnter(F.S.cards[1]); assert(F.S.finish.label.text == "End turn"); F.EndTurn()
    mock.advance(0.8); F.EndTurn(); assert(b.over == "lost"); settle()
end
run.state, run.b, run.gold = "road", nil, 90; run.hp = 20; M.inCamp = true; M.Refresh(); shot("96-camp")
M.PickCard("train", function() end); shot("97-pick"); M.picker:Hide()
for _, key in ipairs({"ESCAPE", "1", "TAB", "SPACE"}) do M.Key(M.window, key) end
io.write("full screens ok\n")
