-- Hold'em: Texas Hold'em with friends in your party, raid or guild.
-- Chips are pretend. No gold is ever moved, tracked or owed.

local ADDON_NAME, ns = ...
local Net, Session, UI = ns.Net, ns.Session, ns.UI

local DEFAULTS = {
    stack = 1000, sb = 10, bb = 20, maxSeats = 6, turnTime = 45, rebuys = -1,
    scope = "group", scale = 1, sound = true, notify = true, pace = "normal", keys = false,
    tourney = 0, muck = false, fourColor = false, showBB = false, highlights = false, emotes = true,
}

local function Print(msg)
    print("|cff33cc66Hold'em:|r " .. msg)
end
ns.Print = Print

-- Random hex from several entropy sources, mixed through SHA-256.
local counter = 0
local function RandomHex()
    counter = counter + 1
    local parts = { tostring(counter), tostring(GetTime()), tostring(time()) }
    if debugprofilestop then parts[#parts + 1] = tostring(debugprofilestop()) end
    for _ = 1, 4 do parts[#parts + 1] = tostring(math.random(0, 0x7fffffff)) end
    if GetCursorPosition then parts[#parts + 1] = table.concat({ GetCursorPosition() }, ",") end
    return ns.sha256(table.concat(parts, "|")):sub(1, 16)
end

local session

local function OnLoad()
    HoldemDB = HoldemDB or {}
    for k, v in pairs(DEFAULTS) do
        if HoldemDB[k] == nil then HoldemDB[k] = v end
    end

    -- the lifetime record belongs to this character
    local who = (UnitName and UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "")
    local life = ns.Life.ForCharacter(HoldemDB, who)
    HoldemDB.guildBoard = HoldemDB.guildBoard or {}
    ns.Life.Prune(HoldemDB.guildBoard, time())
    local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = meta and meta(ADDON_NAME, "Version") or nil
    ns.version = version

    session = Session.New({
        net = Net,
        version = version,
        clock = time,
        save = function(t) HoldemDB.hostSave = t end,
        now = GetTime,
        after = function(sec, fn) C_Timer.After(sec, fn) end,
        life = life,
        board = HoldemDB.guildBoard,
        highlights = function() return HoldemDB.highlights end,
        holdWinLog = true,      -- the table window says when "X wins" may be written
        random = RandomHex,
        onChange = function(s, what, data)
            if what == "table" or what == "state" then
                HoldemDB.lastHost = (not s.isHost and not s.spectating) and s.host or nil
                HoldemDB.lastScope = s.scope
            end
            if what == "newtable" and data and HoldemDB.notify then
                Print(("%s opened a %s table (blinds %s/%s). Type |cffffd100/holdem|r to join.")
                    :format(data.host, data.scope == "guild" and "guild" or "group", data.sb or "?", data.bb or "?"))
                UI.Sound("notify")
            end
            if what == "state" and s.view and s.view.toAct == s.me and UI.frame and not UI.frame:IsShown() then
                if InCombatLockdown and InCombatLockdown() then
                    -- Never over a fight: a chat line now, the window when combat ends.
                    local key = (s.view.handNo or 0) .. ":" .. (s.view.street or 0) .. ":" .. (s.view.currentBet or 0)
                    if ns.turnTold ~= key then
                        ns.turnTold = key
                        Print("It's your turn at the table. The window stays closed while you're in combat; |cffffd100/holdem|r opens it.")
                        UI.Sound("notify")
                    end
                else
                    UI.frame:Show()      -- it's your turn: pop the table up
                end
            end
            if what == "history" then UI.OnHistory() end
            if what == "notice" and data then Print(data) end
            if what == "emote" and data then UI.ShowEmote(data.name, data.id, data.target) end
            if what == "achievement" and data then UI.ShowAchievement(data) end
            if what == "board" then UI.RefreshProfile() end
            if what == "hand" then s:ShareLife() end
            UI.Refresh()
        end,
    })
    ns.session = session
    session.muckPref = HoldemDB.muck and true or false
    Net.Init(function(body, sender, isWhisper) session:OnMessage(body, sender, isWhisper) end)
    UI.Create(session, HoldemDB)
    if GuildRoster then pcall(GuildRoster) elseif C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end

    -- After a /reload the host's table comes back as it stood when the last
    -- finished hand ended (only within ten minutes, and only if the group or
    -- guild is still there to play with).
    local sv = HoldemDB.hostSave
    if type(sv) == "table" and type(sv.opts) == "table" and time() - (tonumber(sv.at) or 0) < 600 then
        C_Timer.After(3, function()
            local reach = sv.opts.scope == "guild" and Net.InGuild() or (sv.opts.scope ~= "guild" and Net.GroupChannel())
            if not session.host and reach and session:RestoreTable(sv) then
                session:CheckRoster()
                Print("Your table is back after the reload. |cffffd100/holdem leave|r closes it.")
                UI.frame:Show()
                UI.Refresh()
            else
                HoldemDB.hostSave = nil
            end
        end)
    else
        HoldemDB.hostSave = nil
    end

    -- After a /reload, ask to be dealt back in at the table we were sitting at.
    if HoldemDB.lastHost then
        local host, scope = HoldemDB.lastHost, HoldemDB.lastScope
        C_Timer.After(3, function()
            if not session.host and Net.Reachable(host, scope) then
                session.tables[host] = session.tables[host] or { host = host, scope = scope, seen = GetTime(), count = 0 }
                session:Join(host)
            end
        end)
    end
end

-- The roster changed: drop players who left (host), or leave a table whose
-- host we can no longer reach (player).
local function RosterChanged()
    if not session then return end
    if session.isHost then
        session:CheckRoster()
    elseif session.host and not session.migrating and not session:HostOnline(session.host) then
        -- the table carries on with the next player as host
        session:HostLost("roster")
        UI.Refresh()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:RegisterEvent("UNIT_CONNECTION")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        OnLoad()
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- out of combat: if it is still my turn, the table comes up now
        local s = ns.session
        if s and s.view and s.view.toAct == s.me and ns.UI.frame and not ns.UI.frame:IsShown() then
            ns.UI.frame:Show()
            ns.UI.Refresh()
        end
    elseif event == "GUILD_ROSTER_UPDATE" then
        Net.RefreshGuild()
        RosterChanged()
    elseif event == "GROUP_ROSTER_UPDATE" or event == "UNIT_CONNECTION" then
        RosterChanged()
    end
end)

local HELP = {
    "|cffffd100/holdem|r opens the window (also |cffffd100/poker|r).",
    "|cffffd100/holdem leave|r leaves your table. If you host it, the next player takes it over.",
    "|cffffd100/holdem find|r looks for tables in your group and guild.",
    "|cffffd100/holdem table|r changes the table style for everyone at your table.",
    "|cffffd100/holdem sound|r turns the sound effects on or off.",
    "|cffffd100/holdem scale 0.9|r sets the window size (0.5 to 1.6), or drag the bottom-right corner.",
    "|cffffd100/holdem settings|r opens the settings (sound, size, shortcuts, pause between hands).",
    "|cffffd100/holdem minimap|r shows or hides the minimap button.",
    "|cffffd100/holdem pace fast|r sets the pause between hands at your table (fast, normal or slow).",
    "|cffffd100/holdem invite|r tells your group or guild in chat that your table is open.",
    "|cffffd100/holdem hands|r shows the hand rankings.",
    "|cffffd100/holdem notify|r turns the \"table opened\" chat notice on or off.",
    "|cffffd100/holdem debug|r prints every addon message.",
}

SLASH_HOLDEM1 = "/holdem"
SLASH_HOLDEM2 = "/poker"
SlashCmdList.HOLDEM = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    if cmd == "" or cmd == "show" then
        UI.Toggle()
    elseif cmd == "leave" or cmd == "close" then
        session:Leave()
        UI.Refresh()
    elseif cmd == "table" or cmd == "theme" then
        UI.themeBtn:Click()
    elseif cmd == "sound" or cmd == "mute" then
        UI.SetSound(not HoldemDB.sound)
        Print("Sound effects " .. (HoldemDB.sound and "on." or "off."))
    elseif cmd == "scale" then
        local v = tonumber(arg)
        if v then
            UI.SetScale(v)
            Print(("Window scale %.2f."):format(HoldemDB.scale))
        else
            Print(("Window scale is %.2f. Use /holdem scale 0.9 to change it."):format(HoldemDB.scale))
        end
    elseif cmd == "settings" or cmd == "options" or cmd == "config" then
        UI.frame:Show()
        UI.ToggleSettings(true)
    elseif cmd == "record" or cmd == "stats" or cmd == "profile" then
        UI.frame:Show()
        UI.ToggleProfile(true)
    elseif cmd == "deck" then
        HoldemDB.fourColor = not HoldemDB.fourColor
        UI.RedrawCards()
        Print(HoldemDB.fourColor and "Four-colour deck: blue diamonds and green clubs." or "Classic two-colour deck.")
    elseif cmd == "bb" then
        HoldemDB.showBB = not HoldemDB.showBB
        UI.Refresh()
        Print("Chip amounts shown " .. (HoldemDB.showBB and "in big blinds." or "in chips."))
    elseif cmd == "keys" then
        HoldemDB.keys = not HoldemDB.keys
        UI.Refresh()
        Print("Keyboard shortcuts on your turn (F fold, C check or call, R raise) " .. (HoldemDB.keys and "on." or "off."))
    elseif cmd == "minimap" then
        HoldemDB.minimapHidden = not HoldemDB.minimapHidden
        UI.UpdateMinimapButton()
        Print("Minimap button " .. (HoldemDB.minimapHidden and "hidden." or "shown."))
    elseif cmd == "notify" then
        HoldemDB.notify = not HoldemDB.notify
        Print("Table-opened notices " .. (HoldemDB.notify and "on." or "off."))
    elseif cmd == "pace" then
        if Session.PACES[arg] then
            HoldemDB.pace = arg
            if session.isHost then session:SetPace(arg) end
            Print("Pause between hands: " .. arg .. (session.isHost and "." or " (used when you host a table)."))
        else
            Print("Pause between hands is " .. (HoldemDB.pace or "normal") .. ". Use /holdem pace fast, normal or slow.")
        end
    elseif cmd == "invite" then
        if session.isHost then session:Invite() UI.Refresh() else Print("Open a table first, then invite.") end
    elseif cmd == "hands" or cmd == "help" and arg == "hands" then
        UI.frame:Show()
        UI.ToggleCheatSheet(true)
    elseif cmd == "debug" then
        Net.debug = not Net.debug
        Print("Debug messages " .. (Net.debug and "on." or "off."))
    elseif cmd == "find" then
        session:FindTables()
        UI.frame:Show()
    else
        for _, line in ipairs(HELP) do Print(line) end
    end
end
