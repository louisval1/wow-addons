-- Project X: start-up, slash commands, the minimap button and WoW events.
local ADDON, ns = ...
local M = ns.Screens

local function minimapButton()
    if not Minimap then return end
    local b = CreateFrame("Button", "ProjectXMinimapButton", Minimap)
    b:SetSize(32, 32)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("AnyUp")
    local t = b:CreateTexture(nil, "ARTWORK")
    ns.W.Pic(t, "logo")
    t:SetAllPoints(b)
    local function place()
        local a = math.rad(ns.db.settings.minimap.angle)
        local r = Minimap:GetWidth() / 2 + 6
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
        b:SetShown(not ns.db.settings.minimap.hide)
    end
    b:SetScript("OnClick", function() M.Toggle() end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Project X", 1, 0.85, 0.35)
        GameTooltip:AddLine("Click to play. Drag to move.", 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            ns.db.settings.minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    ns.PlaceMinimap = place
    place()
end

SLASH_PROJECTX1, SLASH_PROJECTX2 = "/px", "/projectx"
SlashCmdList.PROJECTX = function(msg)
    local cmd, arg = strtrim(msg or ""):lower():match("^(%S*)%s*(.-)$")
    local s = ns.db.settings
    if cmd == "" then M.Toggle()
    elseif cmd == "scale" and tonumber(arg) then
        s.scale = ns.Clamp(tonumber(arg), 0.35, 1.6)
        if M.window then M.FitWindow() end
        ns.Print("Window size " .. s.scale .. ".")
    elseif cmd == "reset" then
        s.scale, s.at = nil, nil
        if M.window then M.FitWindow(); M.Place(M.window) end
    elseif cmd == "minimap" then
        s.minimap.hide = not s.minimap.hide
        ns.PlaceMinimap()
    elseif cmd == "combat" then
        s.combatHide = not s.combatHide
        ns.Print("Hide during combat: " .. (s.combatHide and "on" or "off") .. ".")
    elseif cmd == "keys" then
        s.keys = s.keys == false
        M.Keys(true)
        ns.Print("Keys in a fight: " .. (s.keys and "on" or "off") .. ".")
    elseif cmd == "newrun" then -- the way out when a saved run can't go on; touches no page, which may be what fails
        ns.db.run, M.inCamp = nil, nil
        ReloadUI()
    elseif cmd == "wipe" then
        if arg ~= "yes" then
            ns.Print("This deletes everything: wins, unlocked heroes and abilities, War Rank, settings and the report. Type /px wipe yes to do it. To end only the current run, type /px newrun.")
        else
            ProjectXDB = nil
            ReloadUI()
        end
    elseif cmd == "report" then
        M.Create()
        if not M.window:IsShown() then M.Toggle() end
        M.Report()
    else
        ns.Print("/px opens the game. Also: /px scale 0.5, /px reset, /px minimap, /px combat, /px keys, /px report, /px newrun (ends the saved run), /px wipe (deletes everything).")
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        local db = ns.InitDB()
        -- 0.1 and 0.2 saves don't fit the rules any more; later ones carry on
        if db.run and not (db.version or ""):find("^0%.[3456]") then db.run = nil end
        if db.run and db.version ~= ns.VERSION then M.Repair(db.run) end
        if db.run and db.run.b then ns.Engine.Fill(db.run.b) end -- also a fight that an earlier build let through as it was
        db.version = ns.VERSION
        minimapButton()
        ns.Print("prototype " .. ns.VERSION .. " loaded. Type /px to play.")
    elseif not ns.db then return
    elseif event == "PLAYER_REGEN_DISABLED" then -- real combat comes first
        M.Keys(false)
        if M.report then M.report.box:ClearFocus() end
        if ns.db.settings.combatHide and M.window and M.window:IsShown() then M.reopen = true; M.window:Hide() end
        if M.back then M.back:Hide() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if M.reopen then M.Back() elseif M.window and M.window:IsShown() then M.Rest() end
        M.Keys(true)
    elseif event == "PLAYER_LOGOUT" then
        if ns.db.run and ns.db.run.b then ns.db.run.b.ev = {} end
    end
end)
