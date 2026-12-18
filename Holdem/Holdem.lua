-- Hold'em: Texas Hold'em with friends in your party or raid.
-- Chips are pretend. No gold is ever moved, tracked or owed.

local ADDON_NAME, ns = ...
local Net, Session, UI = ns.Net, ns.Session, ns.UI

local DEFAULTS = { stack = 1000, sb = 10, bb = 20, maxSeats = 6, turnTime = 45 }

local function Print(msg)
    print("|cff33cc66Hold'em:|r " .. msg)
end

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

    session = Session.New({
        net = Net,
        now = GetTime,
        after = function(sec, fn) C_Timer.After(sec, fn) end,
        random = RandomHex,
        onChange = function(s, what)
            if what == "table" or what == "state" then
                HoldemDB.lastHost = (not s.isHost) and s.host or nil
            end
            if what == "state" and s.view and s.view.toAct == s.me and UI.frame and not UI.frame:IsShown() then
                UI.frame:Show()      -- it's your turn: pop the table up
            end
            UI.Refresh()
        end,
    })
    ns.session = session
    Net.Init(function(body, sender, isWhisper) session:OnMessage(body, sender, isWhisper) end)
    UI.Create(session, HoldemDB)

    -- After a /reload, ask to be dealt back in at the table we were sitting at.
    if HoldemDB.lastHost then
        local host = HoldemDB.lastHost
        C_Timer.After(3, function()
            if not session.host and Net.InGroupWith(host) then session:Join(host) end
        end)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        OnLoad()
    elseif event == "GROUP_ROSTER_UPDATE" and session then
        if session.isHost then
            session:CheckRoster()
        elseif session.host and not session.isHost and not Net.InGroupWith(session.host) then
            session:ResetTable()
            session:Log("The host left your group, so the table closed.")
            HoldemDB.lastHost = nil
            UI.Refresh()
        end
    end
end)

SLASH_HOLDEM1 = "/holdem"
SLASH_HOLDEM2 = "/poker"
SlashCmdList.HOLDEM = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "" or msg == "show" then
        UI.Toggle()
    elseif msg == "leave" or msg == "close" then
        session:Leave()
        UI.Refresh()
    elseif msg == "table" or msg == "theme" then
        UI.themeBtn:Click()
    elseif msg == "debug" then
        Net.debug = not Net.debug
        Print("Debug messages " .. (Net.debug and "on." or "off."))
    elseif msg == "find" then
        session:FindTables()
        UI.frame:Show()
    else
        Print("/holdem opens the table window. /holdem leave leaves (or closes) your table. /holdem find looks for tables in your group. /holdem table changes the table style. /holdem debug shows addon messages.")
    end
end
