-- Random play: clicks, buttons, menus and time, checking invariants.
--   lua5.1 tests/fuzz.lua STEPS SEED
local steps, seed = tonumber(arg[1]) or 2000, tonumber(arg[2]) or 1
math.randomseed(seed)
local mock = dofile("tests/wowmock.lua")
local ns = mock.load(".")
local S, Sim, Device = ns.Screens.S, ns.Sim, ns.Device
local db = PocketMurlocDB
SlashCmdList.POCKETMURLOC("")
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
            "H^bad", "R^x", "M^", "", "E^coral", "E^bad", "C^5", "D^5", "Q^5^9", "Q^x^y", "E"}
        mock.fire("CHAT_MSG_ADDON", "PocketMurloc1", msgs[math.random(#msgs)], "WHISPER", "Gloop-Realm")
    elseif r < 0.755 then
        local ev = ({"QUEST_TURNED_IN", "ENCOUNTER_END", "ZONE_CHANGED_NEW_AREA", "PLAYER_LEVEL_UP"})[math.random(4)]
        mock.map = ({1436, 1434, 1439, 1446, 1426, 1413, 1429})[math.random(7)]
        mock.fire(ev, 1, "Boss", 1, 5, 1)
    elseif r < 0.757 then
        mock.combat = not mock.combat
    elseif r < 0.762 then
        local ev = math.random(7)
        if ev == 1 then mock.fire("PLAYER_TARGET_CHANGED")
        elseif ev == 2 then mock.fire("CHAT_MSG_LOOT", "You receive loot: |Hitem:6291::::|h[Raw]|h|r.")
        elseif ev == 3 then mock.fire("PLAYER_DEAD")
        elseif ev == 4 then DoEmote(({"DANCE", "HUG", "CRY", "WAVE", "BOW", "CHEER", "SLEEP"})[math.random(7)])
        elseif ev == 5 then mock.bags[0][math.random(4)] = {({6291, 6522, 4536, 2589})[math.random(4)], math.random(3)}
        elseif ev == 6 then mock.holdItem(({6291, 2589, 4536})[math.random(3)]); PocketMurlocFrame.scripts.OnReceiveDrag(PocketMurlocFrame)
        elseif math.random() < 0.5 then mock.fire("MAIL_SHOW")
        else mock.map = ({1426, 1431, 1437, nil})[math.random(4)] end
    elseif r < 0.765 then
        local pages = {"Diary", "Collection", "Quests", "Treasure", "Decorate", "Help"}
        ns.Screens.Status(ns.Screens.PageIndex(pages[math.random(#pages)]))
        if S.ov.custom and S.ov.custom.treasure and S.ov.custom.treasure.dig:IsVisible() then mock.click(S.ov.custom.treasure.dig) end
    elseif r < 0.77 and S.picker and S.picker:IsVisible() then
        mock.click(S.picker.eggs[math.random(#S.picker.eggs)])
    elseif r < 0.775 and S.ov.edit:IsVisible() then
        S.ov.edit:SetText(({"", "Blub", "|cffff0000x", "Averyveryverylongmurlocname"})[math.random(4)])
        ns.Screens.ConfirmName()
    elseif r < 0.785 then
        -- mini-games: start one, then poke at whatever is on screen in it
        if math.random() < 0.3 or not S.game then
            local g = ns.Games.LIST[math.random(#ns.Games.LIST)]
            if math.random() < 0.15 then ns.Games.Start("haul", {partner = "Gloop-Realm", id = math.random(99999)})
            else ns.Games.Start(g.key) end
        end
        for _ = 1, math.random(5, 40) do
            if not S.game then break end
            local c = math.random(3)
            if c == 1 then ns.Screens.Button(({"A", "B", "C"})[math.random(3)])
            elseif c == 2 then
                for _, w in ipairs(mock.all) do
                    if w.kind == "Button" and w.scripts.OnMouseDown and w:IsVisible() and math.random() < 0.2 then w.scripts.OnMouseDown(w) end
                end
            else S.actor.x = math.random(20, ns.Screens.W - 20) end
            mock.advance(math.random() * 0.6, 0.05)
        end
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
