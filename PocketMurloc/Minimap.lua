-- Pocket Murloc: a minimap button. Left-click opens the device; drag it around
-- the minimap; the tooltip shows how your murloc is doing.
local ADDON, ns = ...
local MM = {}
ns.Minimap = MM
local Sim = ns.Sim

local function place(b)
    local a = math.rad(ns.db.settings.minimap.angle or 200)
    local r = (Minimap:GetWidth() / 2) + 6
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function hearts(v)
    local n = math.floor(v + 0.5)
    return string.rep("|cffff5566<3|r", n) .. string.rep("|cff555566<3|r", 4 - n)
end

function MM.Tooltip(owner)
    local p = ns.db.pet
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:AddLine("Pocket Murloc", 1, 0.85, 0.35)
    if p.stage == "egg" then
        GameTooltip:AddLine(p.picking and "New eggs to choose from!" or ("Egg, hatching in " .. ns.FormatTime(p.eggT)), 1, 1, 1)
    elseif p.stage == "dead" then
        GameTooltip:AddLine((p.name or "Your murloc") .. " has returned to the sea.", 0.8, 0.8, 0.9)
    else
        GameTooltip:AddLine((p.name or "?") .. " the " .. Sim.Variant(p).name .. " " .. Sim.Title(p), 1, 1, 1)
        GameTooltip:AddDoubleLine("Hunger", hearts(p.hunger))
        GameTooltip:AddDoubleLine("Happy", hearts(p.happy))
        local need = Sim.Calling(p)[1]
        if need then GameTooltip:AddLine((p.name or "It") .. " " .. Sim.CALLS[need].text .. "!", 1, 0.5, 0.4)
        elseif p.asleep then GameTooltip:AddLine("Sleeping... zzz", 0.7, 0.8, 1) end
    end
    GameTooltip:AddLine("Click: open  -  Drag: move  -  /murloc minimap: hide", 0.6, 0.6, 0.65)
    GameTooltip:Show()
end

function MM.Create()
    if MM.button or not Minimap then return end
    local b = CreateFrame("Button", "PocketMurlocMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("AnyUp")
    local icon = b:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 0)
    ns.Art.Item(icon, "egg")
    b.icon = icon
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    b:SetScript("OnClick", function() ns.Device.Toggle() end)
    b:SetScript("OnEnter", function(self) MM.Tooltip(self) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            ns.db.settings.minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            place(self)
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    MM.button = b
    MM.Refresh()
end

function MM.Refresh()
    local b = MM.button
    if not b then return end
    place(b)
    b:SetShown(not ns.db.settings.minimap.hide)
    local p = ns.db.pet
    -- the icon: your egg's colour, or a pulsing heart while it calls
    if p.stage ~= "egg" and p.stage ~= "dead" and #Sim.Calling(p) > 0 then ns.Art.Icon(b.icon, "attention")
    else ns.Art.Icon(b.icon, "shell") end
end
