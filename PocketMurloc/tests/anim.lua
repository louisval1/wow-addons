-- Smoothness: at 60 fps nothing on the pet may jump between two frames,
-- and the pet always stays inside the screen, under the name strip.
local mock = dofile("tests/wowmock.lua")
math.randomseed(5)
local ns = mock.load(".")
local S = ns.Screens.S
SlashCmdList.POCKETMURLOC("")
mock.advance(1, 1 / 60)
ns.Screens.ChooseEgg("reef")
mock.advance(80, 1 / 60)
mock.press("Name it")
local p = PocketMurlocDB.pet
local a = S.actor
local W, H = ns.Screens.W, ns.Screens.H
local function check(label, secs)
    local px, py, psx, psy = a.x, a.y, a.sx, a.sy
    local maxdx, maxdy, maxds = 0, 0, 0
    for _ = 1, math.floor(secs * 60) do
        mock.advance(1 / 60, 1 / 60)
        maxdx = math.max(maxdx, math.abs(a.x - px))
        maxdy = math.max(maxdy, math.abs(a.y - py))
        maxds = math.max(maxds, math.abs(a.sx - psx), math.abs(a.sy - psy))
        px, py, psx, psy = a.x, a.y, a.sx, a.sy
        local s = a.size * a.scale
        local half = s * 0.375 * a.sx -- sprite art is 3/4 of the cell wide
        assert(a.x - half >= -2 and a.x + half <= W + 2, label .. ": pet off screen at x=" .. a.x)
        local top = ns.Screens.GROUND + a.y + s * a.sy * (1 - ns.Art.FOOT)
        assert(top <= H - 20 + 0.5 or p.stage == "baby", label .. ": pet under the name strip, top=" .. top)
    end
    assert(maxdx < 3, label .. " x jumps " .. maxdx)
    assert(maxdy < 6, label .. " y jumps " .. maxdy)
    assert(maxds < 0.05, label .. " scale jumps " .. maxds)
    io.write(string.format("%-10s max per frame: x %.2f  y %.2f  scale %.3f\n", label, maxdx, maxdy, maxds))
end
p.hunger, p.happy = 4, 4
check("baby idle", 20)
a:SetPose("happy"); a:Do("hop", {hops = 3})
check("baby hop", 2)
for _, st in ipairs({"child", "teen", "adult"}) do
    p.age = ns.Sim.STAGES[p.stage].until_ - 0.1
    mock.advance(3, 1 / 60)
    if S.ov:IsShown() then ns.Screens.Button("C") end
    p.hunger, p.happy = 4, 4
    check(st .. " walk", 25)
    a:SetPose("happy"); a:Do("hop", {hops = 3})
    check(st .. " hop", 2)
end
-- Every form fits too
for form in pairs(ns.Sim.FORMS) do
    p.form = form
    a:SetSheet(ns.Art.SheetFor(p))
    a:SetPose("happy"); a:Do("hop", {hops = 2})
    check(form, 1.2)
end
io.write("anim ok\n")
