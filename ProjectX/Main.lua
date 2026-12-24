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
    t:SetTexture(ns.PATH .. "logo")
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
        s.scale = ns.Clamp(tonumber(arg), 0.35, 1.2)
        if M.window then M.window:SetScale(s.scale) end
        ns.Print("Window size " .. s.scale .. ".")
    elseif cmd == "reset" then
        if M.window then M.window:ClearAllPoints(); M.window:SetPoint("CENTER") end
        s.scale = 0.68
        if M.window then M.window:SetScale(s.scale) end
    elseif cmd == "minimap" then
        s.minimap.hide = not s.minimap.hide
        ns.PlaceMinimap()
    elseif cmd == "combat" then
        s.combatHide = not s.combatHide
        ns.Print("Hide during combat: " .. (s.combatHide and "on" or "off") .. ".")
    elseif cmd == "report" then
        M.Create()
        if not M.window:IsShown() then M.Toggle() end
        M.Report()
    else
        ns.Print("/px opens the game. Also: /px scale 0.5, /px reset, /px minimap, /px combat, /px report.")
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_LOGOUT")
local reopen
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        local db = ns.InitDB()
        -- a run saved by an older build may not fit the rules any more
        if db.run and db.run.version ~= ns.VERSION and db.version ~= ns.VERSION then db.run = nil end
        if db.version ~= ns.VERSION then db.helped, db.stats = nil, {runs = 0, wins = 0, best = 0} end
        db.version = ns.VERSION
        minimapButton()
        ns.Print("prototype " .. ns.VERSION .. " loaded. Type /px to play.")
    elseif not ns.db then return
    elseif event == "PLAYER_REGEN_DISABLED" then -- real combat comes first
        if ns.db.settings.combatHide and M.window and M.window:IsShown() then reopen = true; M.window:Hide() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if reopen then reopen = nil; if not M.window:IsShown() then M.window:Show() end end
    elseif event == "PLAYER_LOGOUT" then
        if ns.db.run and ns.db.run.b then ns.db.run.b.ev = {} end
    end
end)
