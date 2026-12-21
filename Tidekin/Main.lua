-- Tidekin start-up, slash commands and display events.
local _, ns = ...

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event)
    if event ~= "PLAYER_LOGIN" then
        if ns.db then ns.UI.Place() end
        return
    end
    self:RegisterEvent("DISPLAY_SIZE_CHANGED")
    self:RegisterEvent("UI_SCALE_CHANGED")
    local now = time()
    local fresh = TidekinDB == nil or next(TidekinDB) == nil
    TidekinDB = ns.LoadDB(TidekinDB, now)
    local db = TidekinDB
    ns.db = db
    ns.Home.Init(db)
    ns.Games.Init(db, now)
    ns.Pet.Tick(db, now)
    ns.World.Init(db, now)
    ns.UI.Init(db)
    ns.Mini.Init(db, ns.UI.Frame(), function() ns.Pet.Tick(db, time()) end)

    SLASH_TIDEKIN1 = "/tide"
    SLASH_TIDEKIN2 = "/tidekin"
    SlashCmdList.TIDEKIN = function(arg)
        arg = (arg or ""):gsub("^%s+", ""):gsub("%s+$", "")
        local cmd, rest = arg:match("^(%S*)%s*(.-)$")
        cmd = cmd:lower()
        if cmd == "name" then
            if not db.hatched then print("|cff57e3cfTidekin|r  Hatch your egg first.") return end
            local name, problem = ns.CleanName(rest)
            if not name then print("|cff57e3cfTidekin|r  " .. problem) return end
            db.name = name
            ns.UI.Open()
        elseif cmd == "reset" then
            db.x, db.y, db.settings.zoom = nil, nil, 1
            ns.UI.Open()
            ns.UI.Place()
        elseif cmd == "mini" then
            ns.Mini.Toggle()
        elseif cmd == "photo" then
            ns.UI.Open()
            ns.UI.Portrait(true)
        elseif cmd == "settings" then
            ns.UI.Open(5, 5)
        elseif cmd == "help" then
            print("|cff57e3cfTidekin|r  /tide opens the window. /tide name Pebble, /tide reset, /tide settings, /tide mini, /tide photo. Scroll the window to change pages.")
        else
            local f = ns.UI.Frame()
            if f:IsShown() then f:Hide() else ns.UI.Open() end
        end
    end

    if fresh or not db.hatched then
        ns.UI.Open()
        ns.UI.Say("An egg washed up on the shore! Warm it, sing to it, or just wait.")
    else
        print("|cff57e3cfTidekin|r  Type /tide to visit " .. db.name .. ".")
    end
end)
