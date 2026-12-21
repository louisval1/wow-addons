-- Clicks every visible control at random for many rounds, skipping time
-- now and then, and fails on the first Lua error.
--   lua5.1 tests/fuzz.lua [rounds] [seed]   (from the Tidekin folder)
local rounds, seed = tonumber(arg[1]) or 4000, tonumber(arg[2]) or 1
math.randomseed(seed)
local mock = dofile("tests/wowmock.lua")
mock.load(".", nil)
local home = TidekinHome
home:Show()
local clicked = {}
for n = 1, rounds do
    local buttons = {}
    for _, r in ipairs(mock.all) do
        if r.kind == "Button" and r:IsVisible() and r.scripts.OnClick then buttons[#buttons+1] = r end
    end
    local b = buttons[math.random(#buttons)]
    local ok, err = pcall(mock.click, b)
    if not ok then error("round " .. n .. ": " .. tostring(err)) end
    local roll = math.random(100)
    if roll <= 3 then mock.skip(math.random(3600 * 8))
    elseif roll <= 10 then mock.skip(math.random(200)) end
    if math.random(50) == 1 then mock.slash(({"", "", "reset", "mini", "photo", "settings", "name Wisp", "help"})[math.random(8)]) end
    if not home:IsShown() then home:Show() end
    local ok2, err2 = pcall(mock.advance, 0.3, 0.1)
    if not ok2 then error("update after round " .. n .. ": " .. tostring(err2)) end
end
local db = TidekinDB
io.write(string.format("FUZZ OK  rounds=%d seed=%d hatched=%d shells=%d xp=%d wins=%d", rounds, seed,
    db.hatched and 1 or 0, db.shells, db.xp, db.wins) .. "\n")
