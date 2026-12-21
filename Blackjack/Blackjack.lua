-- Blackjack: play against the house with friends in your party, raid or guild.
-- Chips are pretend. No gold is ever moved, tracked or owed.

local ADDON_NAME, ns = ...
local Net, Session, UI = ns.Net, ns.Session, ns.UI

local DEFAULTS = {
    stack = 1000, minBet = 10, maxBet = 500, maxSeats = 6, turnTime = 30, rebuys = -1,
    h17 = false, surrender = true, scope = "group", scale = 1, sound = true, notify = true,
    autoRebet = false, dealer3d = true, dealerSize = 1, dealerY = 0,
    sideBets = false, hints = true,
}

local function Print(msg)
    print("|cff33cc66Blackjack:|r " .. msg)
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
    BlackjackDB = BlackjackDB or {}
    for k, v in pairs(DEFAULTS) do
        if BlackjackDB[k] == nil then BlackjackDB[k] = v end
    end

    session = Session.New({
        net = Net,
        now = GetTime,
        after = function(sec, fn) C_Timer.After(sec, fn) end,
        random = RandomHex,
        onChange = function(s, what, data)
            if what == "table" or what == "state" then
                BlackjackDB.lastHost = (not s.isHost) and s.host or nil
                BlackjackDB.lastScope = s.scope
            end
            if what == "newtable" and data and BlackjackDB.notify then
                Print(("%s opened a %s blackjack table (bets %s-%s). Type |cffffd100/blackjack|r to join.")
                    :format(data.host, data.scope == "guild" and "guild" or "group", data.minBet or "?", data.maxBet or "?"))
                UI.Sound("notify")
            end
            if what == "state" then
                local v, seat = s.view, s:MySeat()
                local betting = v and seat and v.phase == ns.Engine.BETTING and not v.paused and not seat.away
                    and (seat.bet or 0) == 0 and (seat.chips >= v.minBet)
                if betting and s.betAsked ~= v.round then
                    s.betAsked = v.round
                    if BlackjackDB.autoRebet and s.lastBet then
                        -- Rebet automatically, even with the window closed.
                        s:Bet(math.max(v.minBet, math.min(v.maxBet, seat.chips, s.lastBet)))
                    elseif UI.frame and not UI.frame:IsShown() then
                        UI.frame:Show()      -- bets are open: pop the table up
                    end
                end
                -- Your turn (or an insurance question): pop the table up.
                if UI.frame and not UI.frame:IsShown() and (s:MyOptions() or s:MyInsurance()) then
                    UI.frame:Show()
                end
            end
            if what == "history" then UI.OnHistory() end
            UI.Refresh()
        end,
    })
    ns.session = session
    Net.Init(function(body, sender, isWhisper) session:OnMessage(body, sender, isWhisper) end)
    UI.Create(session, BlackjackDB)
    if GuildRoster then pcall(GuildRoster) elseif C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end

    -- After a /reload, ask to be seated again at the table we were at.
    if BlackjackDB.lastHost then
        local host, scope = BlackjackDB.lastHost, BlackjackDB.lastScope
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
    elseif session.host and not session:Reachable(session.host) then
        local guild = session.scope == "guild"
        session:ResetTable()
        session:Log(guild and "The host went offline, so the table closed." or "The host left your group, so the table closed.")
        BlackjackDB.lastHost = nil
        UI.Refresh()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        OnLoad()
    elseif event == "GUILD_ROSTER_UPDATE" then
        Net.RefreshGuild()
        RosterChanged()
    elseif event == "GROUP_ROSTER_UPDATE" then
        RosterChanged()
    end
end)

local HELP = {
    "|cffffd100/blackjack|r opens the window (also |cffffd100/bj|r).",
    "|cffffd100/blackjack leave|r leaves your table, or closes it if you're the host.",
    "|cffffd100/blackjack find|r looks for tables in your group and guild.",
    "|cffffd100/blackjack table|r changes the table style for everyone at your table.",
    "|cffffd100/blackjack sound|r turns the sound effects on or off.",
    "|cffffd100/blackjack scale 0.9|r sets the window size (0.5 to 1.6), or drag the bottom-right corner.",
    "|cffffd100/blackjack minimap|r shows or hides the minimap button.",
    "|cffffd100/blackjack notify|r turns the \"table opened\" chat notice on or off.",
    "|cffffd100/blackjack dealer|r shows or hides the 3D dealer. |cffffd100/blackjack dealer up|r, |cffffd100down|r, |cffffd100bigger|r, |cffffd100smaller|r, a size such as |cffffd1001.2|r, or |cffffd100reset|r adjusts it.",
    "|cffffd100/blackjack debug|r prints every addon message.",
}

SLASH_BLACKJACK1 = "/blackjack"
SLASH_BLACKJACK2 = "/bj"
SlashCmdList.BLACKJACK = function(msg)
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
        UI.SetSound(not BlackjackDB.sound)
        Print("Sound effects " .. (BlackjackDB.sound and "on." or "off."))
    elseif cmd == "scale" then
        local v = tonumber(arg)
        if v then
            UI.SetScale(v)
            Print(("Window scale %.2f."):format(BlackjackDB.scale))
        else
            Print(("Window scale is %.2f. Use /blackjack scale 0.9 to change it."):format(BlackjackDB.scale))
        end
    elseif cmd == "minimap" then
        BlackjackDB.minimapHidden = not BlackjackDB.minimapHidden
        UI.UpdateMinimapButton()
        Print("Minimap button " .. (BlackjackDB.minimapHidden and "hidden." or "shown."))
    elseif cmd == "notify" then
        BlackjackDB.notify = not BlackjackDB.notify
        Print("Table-opened notices " .. (BlackjackDB.notify and "on." or "off."))
    elseif cmd == "dealer" then
        local db = BlackjackDB
        if arg == "up" or arg == "down" then
            db.dealerY = (db.dealerY or 0) + (arg == "up" and 10 or -10)
            UI.PlaceDealer()
            Print(("Dealer moved %s (offset %d)."):format(arg, db.dealerY))
        elseif arg == "bigger" or arg == "smaller" then
            db.dealerSize = math.max(0.5, math.min(2.5, (db.dealerSize or 1) * (arg == "bigger" and 1.1 or 1 / 1.1)))
            UI.DealerCamera()
            Print(("Dealer size %.2f."):format(db.dealerSize))
        elseif tonumber(arg) then
            db.dealerSize = math.max(0.5, math.min(2.5, tonumber(arg)))
            UI.DealerCamera()
            Print(("Dealer size %.2f."):format(db.dealerSize))
        elseif arg == "reset" then
            db.dealerY, db.dealerSize = 0, 1
            UI.PlaceDealer()
            UI.DealerCamera()
            Print("Dealer back to the default size and place.")
        else
            db.dealer3d = not db.dealer3d
            if UI.dealer then UI.dealer:SetShown(db.dealer3d) end
            Print("3D dealer " .. (db.dealer3d and "on" or "off") ..
                ((db.dealer3d and not UI.dealer) and " after /reload." or "."))
        end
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
