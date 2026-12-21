-- Random play: clicks, buttons, menus and time, checking invariants.
--   lua5.1 tests/fuzz.lua STEPS SEED
local steps, seed = tonumber(arg[1]) or 2000, tonumber(arg[2]) or 1
math.randomseed(seed)
local mock = dofile("tests/wowmock.lua")
local ns = mock.load(".")
local S, Sim, Device = ns.Screens.S, ns.Sim, ns.Device
local db = TamaWOWDB
SlashCmdList.TAMAWOW("")
db.settings.canDie = seed % 2 == 0
local icons = Device.ORDER
for i = 1, steps do
    local r = math.random()
    if r < 0.3 then
        mock.click(Device.icons[icons[math.random(#icons)]])
    elseif r < 0.5 then
        ns.Screens.Button(({"A", "B", "C"})[math.random(3)])
    elseif r < 0.6 and S.ov:IsShown() then
        local rows = {}
        for _, row in ipairs(S.ov.rows) do if row:IsVisible() then rows[#rows + 1] = row end end
        for _, b in ipairs(S.ov.btns) do if b:IsVisible() then rows[#rows + 1] = b end end
        for i = 1, 2 do if S.ov.pager[i]:IsVisible() then rows[#rows + 1] = S.ov.pager[i] end end
        if #rows > 0 then mock.click(rows[math.random(#rows)]) end
    elseif r < 0.65 then
        mock.click(S.patBtn)
    elseif r < 0.68 then
        for _, b in ipairs(S.poops) do if b:IsVisible() then mock.click(b) break end end
    elseif r < 0.7 then
        if Device.frame:IsShown() then Device.Hide() else Device.Show() end
    elseif r < 0.72 then
        mock.skip(math.random(60, 20000)) -- pretend a logout
        ns.Fire("NOOP")
    elseif r < 0.74 then
        ns.Screens.OpenSettings()
    elseif r < 0.75 then
        local msgs = {"H^1.0.0-dev2^Gloop^warrior^Mrgler^2^crown^30^28^3^sporty,hardy^0", "W", "G",
            "R^" .. math.random(1, 99999) .. "^30^3", "A^" .. math.random(1, 99999) .. "^28^3", "M^tidy", "K^clever", "N",
            "H^bad", "R^x", "M^", ""}
        mock.fire("CHAT_MSG_ADDON", "TamaWOW1", msgs[math.random(#msgs)], "WHISPER", "Gloop-Realm")
    elseif r < 0.755 then
        local ev = ({"QUEST_TURNED_IN", "ENCOUNTER_END", "ZONE_CHANGED_NEW_AREA", "PLAYER_LEVEL_UP"})[math.random(4)]
        mock.map = ({1436, 1434, 1439, 1446, 1426, 1413, 1429})[math.random(7)]
        mock.fire(ev, 1, "Boss", 1, 5, 1)
    elseif r < 0.757 then
        mock.combat = not mock.combat
    elseif r < 0.76 and S.ov.edit:IsVisible() then
        S.ov.edit:SetText(({"", "Blub", "|cffff0000x", "Averyveryverylongmurlocname"})[math.random(4)])
        ns.Screens.ConfirmName()
    else
        mock.advance(math.random() * (math.random() < 0.1 and 600 or 3), 0.1)
    end
    local p = db.pet
    assert(p.hunger >= 0 and p.hunger <= 4.0001, "hunger " .. p.hunger)
    assert(p.happy >= 0 and p.happy <= 4.0001, "happy " .. p.happy)
    assert(p.discipline >= 0 and p.discipline <= 100)
    assert(p.weight >= 1 and p.weight <= 99, "weight " .. p.weight)
    assert(#p.poops <= 4)
    assert(db.shells >= 0)
    assert(not p.name or (#p.name <= 16 and not p.name:find("|")), "bad name")
end
local p = db.pet
io.write(string.format("fuzz %d ok: gen %d %s, %d games, %d shells\n", seed, p.gen, Sim.Title(p), db.stats.gamesPlayed, db.shells))
