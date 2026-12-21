-- Smoothness: at 60 fps Pip never jumps, every pose change cross-fades,
-- and Pip never leaves the stage.
local mock = dofile("tests/wowmock.lua")
local ns = mock.load(".", {name = "Pip", born = 1766000000, last = 1767000000, stats = {80, 80, 80, 90}, xp = 0, shells = 50})
TidekinHome:Show()
local pet = ns.UI.Pet()
local stage = pet.frame:GetParent()
local lastX, lastPose, maxStep, swaps, hardSwaps = nil, nil, 0, 0, 0
local sl, st, sr, sb = mock.rect(stage)
local function sample()
    local l, t, r, b = mock.rect(pet.frame)
    local cx = (l + r) / 2
    if lastX then maxStep = math.max(maxStep, math.abs(cx - lastX)) end
    lastX = cx
    assert(l >= sl - 1 and r <= sr + 1 and b >= sb - 1, "Pip left the stage")
    if pet.pose ~= lastPose then
        swaps = swaps + 1
        if lastPose and not pet.fade:IsShown() and not (pet.pose >= 16 and pet.pose <= 19 and lastPose >= 16 and lastPose <= 19) then
            hardSwaps = hardSwaps + 1
        end
        lastPose = pet.pose
    end
end
for i = 1, 60 * 60 do
    mock.advance(1 / 60, 1 / 60)
    sample()
    if i % 600 == 0 then mock.press(({"Feed", "Wash", "Treat", "Feed", "Wash", "Treat"})[i / 600]) end
end
-- a game round moves Pip aside smoothly
mock.press("Play") mock.press("Echo Cove", true) mock.press("Play", true)
for i = 1, 180 do mock.advance(1 / 60, 1 / 60) sample() end
assert(math.abs(pet.x + 118) < 14, "Pip steps aside for the game card: " .. pet.x)
assert(maxStep < 4, "largest jump between frames " .. maxStep .. " px")
assert(hardSwaps == 0, hardSwaps .. " pose changes without a cross-fade")
io.write(string.format("ANIM OK  %d pose changes, max step %.2f px/frame\n", swaps, maxStep))
