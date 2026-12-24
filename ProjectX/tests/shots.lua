-- Drives the real addon through a run and dumps every screen for tools/render.py.
--   lua5.1 tests/shots.lua OUTDIR
local mock = dofile("tests/wowmock.lua")
local out = arg[1] or "/tmp"
local ns = mock.load(".")
local M, F, E = ns.Screens, ns.Fight, ns.Engine
local function shot(n) mock.dump(M.stage, out .. "/" .. n .. ".txt") end
local function settle() for _ = 1, 400 do mock.advance(0.05); if not F.Busy() then return end end error("never settles") end
SlashCmdList.PROJECTX("")
mock.advance(0.3); shot("01-help"); M.help:Hide()
shot("02-map")
local seed = 12345
ns.db.run = E.NewRun(seed); ns.db.run.used = {}
ns.db.run.path = {1, 1, 2, 2, 1}
M.Go(); settle(); mock.advance(1); shot("03-fight-start")
F.over = 1; F.Hover(); mock.advance(0.5); shot("04-hover"); F.over = nil
local frames = 0
local function play(slot, target, name)
    if target then F.Target(target) end
    F.PlaySlot(slot)
    for i = 1, 10 do mock.advance(0.12, 0.03); if name then shot(name .. "-" .. i) end end
    settle()
end
play(1, 1, "05-play")
local function best(b)
    local bs, bt, bv = 0, 1, -1e9
    for s = 0, 3 do for t = 1, #b.e do
        local c = E.Forecast(b, s, t)
        if c then
            local v = c.over == "won" and 1e6 or 0
            for _, h in ipairs(c.h) do v = v + h.hp * 3 + (h.hp <= 0 and -90 or 0) - (h.ready - c.now) * 3 end
            for _, e in ipairs(c.e) do v = v - e.hp * 2 - (e.cast and e.cast.brk * .3 or -4) end
            for _, x in ipairs(c.bombs) do v = v + x.n * 1.8 end
            if v > bv then bs, bt, bv = s, t, v end
        end
    end end
    return bs, bt
end
local run = ns.db.run
local turns = 0
while run.state ~= "won" and run.state ~= "lost" do
    if run.state == "fight" then
        turns = turns + 1
        local s, t = best(run.b)
        if run.b.e[t] and run.b.e[t].hp <= 0 then for i, e in ipairs(run.b.e) do if e.hp > 0 then t = i end end end
        F.Target(t); F.PlaySlot(s); settle(); mock.advance(0.4)
        if run.state == "fight" and turns % 9 == 0 then shot(string.format("1%d-fight%d-turn%02d", run.step, run.step, turns)) end
    elseif run.state == "reward" then
        mock.advance(0.5); shot("2" .. run.step .. "-reward")
        for _ = 1, 3 do M.Pick(1) end
        mock.advance(3); shot("3" .. run.step .. "-map")
    else M.Go(); settle(); mock.advance(1); shot("4" .. run.step .. "-start") end
end
mock.advance(3); shot("50-end")
M.Report(); shot("51-report"); M.report:Hide()
io.write(table.concat({"run " .. run.state, turns .. " turns", #ns.db.log .. " log lines"}, "  "), "\n")
-- save and load in the middle of a fight
ns.db.run = nil; M.Go(); settle(); F.PlaySlot(1); mock.advance(0.1)
mock.fire("PLAYER_LOGOUT")
local before = ns.db.run.b.now
M.window:Hide(); F.Close(); M.Toggle(); settle()
assert(ns.db.run.b.now == before and not F.Busy())
mock.fire("PLAYER_REGEN_DISABLED"); assert(not M.window:IsShown())
mock.fire("PLAYER_REGEN_ENABLED"); assert(M.window:IsShown())
io.write(table.concat({"save, reopen and combat hiding ok"}, "  "), "\n")
