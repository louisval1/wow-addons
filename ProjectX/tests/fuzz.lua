-- Clicks through whole runs at random on the real screens, including clicks
-- while things are still moving.   lua5.1 tests/fuzz.lua SEED [RUNS]
local mock = dofile("tests/wowmock.lua")
local ns = mock.load(".")
local M, F, E, D = ns.Screens, ns.Fight, ns.Engine, ns.Data
math.randomseed(tonumber(arg[1]) or 1)
SlashCmdList.PROJECTX("")
local KEYS = {"1", "2", "5", "8", "9", "0", "TAB", "SPACE", "ESCAPE", "W"}
local ended = {won = 0, lost = 0}
local stop, steps = tonumber(arg[2]) or 3, 0
while ended.won + ended.lost < stop do
    steps = steps + 1
    assert(steps < 60000, "stuck")
    if M.shield:IsShown() then mock.advance(0.5, 0.05) end -- a walk on the map may end meanwhile
    local run = ns.db.run
    local st = run and run.state
    if M.box:IsShown() then mock.click(math.random(3) == 1 and M.box.stay or M.box.go)
    elseif M.picker:IsShown() then
        local c = M.picker.cards[math.random(10)]
        if c:IsShown() then c.scripts.OnEnter(c); mock.click(c) elseif math.random(3) == 1 then mock.press("Cancel") end
    elseif M.note:IsShown() then mock.press("Close")
    elseif st == "won" or st == "lost" then ended[st] = ended[st] + 1; mock.press("New run")
    elseif not run then
        local list = {}
        for _, id in ipairs(M.Heroes()) do if D.Unlocked(id, ns.db.stats) then list[#list + 1] = id end end
        M.hero = list[math.random(#list)]; M.war = 0; M.ShowHeroes()
        if math.random(2) == 1 then mock.click(M.heroes.feats); M.note:Hide() end
        mock.press("Begin with " .. D.HEROES[M.hero].name)
        ns.db.run.hp, ns.db.run.max = 72, 72
        ns.db.run.gold = 400 -- so that every upgrade gets used
    elseif st == "fight" then
        local r = math.random(14)
        if r <= 10 then F.over = math.random(8); F.Hover(); F.PlaySlot(F.over)
            if math.random(4) == 1 then local m = F.moves[math.random(2)]; m.scripts.OnEnter(m); m.scripts.OnClick(m); m.scripts.OnLeave(m) end
        elseif r <= 11 then F.Target(math.random(3)); F.Look(math.random(3))
        elseif r == 12 then F.EndTurn(); if math.random(2) == 1 then F.LookHero(); F.Rush() end
        elseif r == 14 then M.Key(M.window, KEYS[math.random(#KEYS)])
        elseif r == 13 and math.random(12) == 1 then M.Toggle(); M.Toggle()
        elseif math.random(30) == 1 then F.Close(); M.Refresh() end
    elseif M.inCamp then
        local r = math.random(4)
        if r == 1 then mock.click(M.camp.slots[D.SLOTS[math.random(5)]].forge)
        elseif r == 2 then local x = M.camp.rows[math.random(10)]; if x:IsShown() then mock.click(x.train) end
        elseif r == 3 then local x = M.camp.bag[math.random(8)]; x.scripts.OnEnter(x); mock.shift = math.random(2) == 1; x.scripts.OnClick(x, math.random(2) == 1 and "LeftButton" or "RightButton"); mock.shift = false
            if M.camp.buyback:IsShown() then mock.click(M.camp.buyback) end
        else mock.press(M.toSpend and "Choose your road" or "Back") end
    elseif st == "loot" then M.Pick(math.random(2) == 1 and "cards" or "items", math.random(0, 3))
    elseif st == "shop" then
        local r = math.random(5)
        if r == 1 then mock.click(M.shop.tags["i" .. math.random(3)])
        elseif r == 2 then mock.click(M.shop.tags["c" .. math.random(2)])
        elseif r == 3 then mock.click(M.shop.wares.heal.buy)
        elseif r == 4 then mock.click(M.shop.wares[math.random(2) == 1 and "oil" or "forget"].buy)
        else mock.press("Move on") end
    elseif st == "event" then mock.click(M.event.options[math.random(3)])
    elseif math.random(60) == 1 then mock.press("Give up")
    elseif math.random(3) == 1 then mock.press("Hero and gear")
    elseif math.random(2) == 1 then local c = M.road.nodes[math.random(D.STEPS)]; local b = c[math.random(#c)]; b.scripts.OnEnter(b); b.scripts.OnLeave(b); mock.click(b)
    else mock.click(M.road.nodes[run.step][run.roads[math.random(#run.roads)].i]) end
    mock.advance(math.random() < 0.3 and 0.05 or 0.5, 0.05)
    run = ns.db.run
    if run then
        assert(run.gold >= 0 and run.hp <= run.max and #run.bag <= E.BAG)
        if F.b and not F.Busy() and not F.b.over then
            assert(F.S.plate.hp.num.text == F.b.h.hp .. " / " .. F.b.h.max, "health bar out of step")
            for i, id in ipairs(F.b.hand) do assert(F.S.cards[i].id == id and F.S.cards[i]:IsShown(), "hand out of step") end
        end
    end
end
io.write("fuzz ok, seed ", arg[1] or 1, ": won ", ended.won, ", lost ", ended.lost, ", ", steps, " clicks\n")
