-- Clicks through whole runs at random on the real screens, including clicks
-- while things are still moving.   lua5.1 tests/fuzz.lua SEED [RUNS]
local mock = dofile("tests/wowmock.lua")
local ns = mock.load(".")
local M, F, E = ns.Screens, ns.Fight, ns.Engine
math.randomseed(tonumber(arg[1]) or 1)
SlashCmdList.PROJECTX(""); M.help:Hide()
local ended = {won = 0, lost = 0}
local stop = tonumber(arg[2]) or 3
local steps = 0
while ended.won + ended.lost < stop do
    steps = steps + 1
    assert(steps < 60000, "stuck")
    local run = ns.db.run
    local st = run and run.state or "none"
    if st == "won" or st == "lost" then
        ended[st] = ended[st] + 1
        mock.press("New run")
    elseif st == "fight" then
        local r = math.random(12)
        if r <= 7 then F.over = math.random(0, 3); F.Hover(); F.PlaySlot(F.over)
        elseif r <= 9 then F.Target(math.random(3))
        elseif r == 10 then F.ChooseHero(math.random(3))
        elseif r == 11 and math.random(12) == 1 then M.Toggle(); M.Toggle()
        elseif math.random(30) == 1 then F.Close(); M.Refresh() end
    elseif st == "reward" then M.Pick(math.random(0, 3))
    else M.Go() end
    mock.advance(math.random() < 0.3 and 0.05 or 0.6, 0.05)
    if F.b then
        for i, h in ipairs(F.b.h) do assert(#h.hand == 3) end
        if not F.Busy() and not F.b.over then
            for i, h in ipairs(F.b.h) do assert(F.S.plate[i].hp.num.text == h.hp .. " / " .. h.max, "health bar out of step") end
        end
    end
end
io.write(table.concat({"fuzz ok, seed " .. (arg[1] or 1) .. ": won " .. ended.won .. ", lost " .. ended.lost .. ", " .. steps .. " clicks"}, "  "), "\n")
