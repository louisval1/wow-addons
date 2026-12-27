-- Pocket Murloc: the little pet bubble shown while the device is closed, and the
-- chat/sound alerts when the pet calls.
local ADDON, ns = ...
local Mini = {}
ns.Mini = Mini
local Sim, Art = ns.Sim, ns.Art

local SIZE = 92

function Mini.Create()
    local f = CreateFrame("Button", "PocketMurlocMini", UIParent)
    Mini.f = f
    f:SetSize(SIZE, SIZE + 14)
    f:SetPoint("RIGHT", UIParent, "RIGHT", -220, -40)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:SetScript("OnDragStart", function(self) self:StartMoving(); self.dragging = true end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self.dragging = false
        local p, _, rp, x, y = self:GetPoint()
        ns.db.settings.miniPos = {p, rp, x, y}
    end)
    f:SetScript("OnClick", function(_, button)
        if button == "RightButton" then ns.Screens.OpenSettings() else ns.Device.Show() end
    end)
    f:SetScript("OnEnter", function(self) Mini.Tooltip(self) end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    f.back = f:CreateTexture(nil, "BACKGROUND")
    f.back:SetTexture(ns.MEDIA .. "mini")
    f.back:SetSize(SIZE, SIZE)
    f.back:SetPoint("TOP")
    f.pet = f:CreateTexture(nil, "ARTWORK")
    -- the same colour layers as the big screen: tinted skin and markings
    f.skin = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.marks = f:CreateTexture(nil, "ARTWORK", nil, 2)
    f.skin:SetAllPoints(f.pet); f.marks:SetAllPoints(f.pet)
    f.alert = f:CreateTexture(nil, "OVERLAY")
    Art.Icon(f.alert, "attention")
    f.alert:SetSize(30, 30)
    f.alert:SetPoint("TOPRIGHT", 4, 4)
    f.bars = {}
    for i = 1, 2 do
        local bg = f:CreateTexture(nil, "BORDER")
        bg:SetColorTexture(0, 0, 0, 0.6)
        bg:SetSize(SIZE * 0.7, 5)
        bg:SetPoint("TOP", f.back, "BOTTOM", 0, -2 - (i - 1) * 7)
        local fill = f:CreateTexture(nil, "ARTWORK")
        fill:SetPoint("LEFT", bg, "LEFT")
        fill:SetHeight(5)
        if i == 1 then fill:SetColorTexture(1, 0.6, 0.25, 1) else fill:SetColorTexture(1, 0.35, 0.55, 1) end
        f.bars[i] = {bg = bg, fill = fill}
    end
    local pos = ns.db.settings.miniPos
    if pos then f:ClearAllPoints(); f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) end
    f.t = 0
    Mini.Refresh()
end

function Mini.Refresh()
    if not Mini.f then return end
    local show = ns.db.settings.mini and not ns.Device.frame:IsShown()
    Mini.f:SetShown(show)
end

function Mini.Tooltip(owner)
    local p = ns.db.pet
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    if p.stage == "egg" then
        GameTooltip:SetText("Pocket Murloc: Egg", 1, 0.85, 0.3)
        GameTooltip:AddLine("Hatching in " .. ns.FormatTime(p.eggT), 1, 1, 1)
    elseif p.stage == "dead" then
        GameTooltip:SetText("Pocket Murloc", 1, 0.85, 0.3)
        GameTooltip:AddLine((p.name or "Your murloc") .. " returned to the sea.", 1, 1, 1)
    else
        GameTooltip:SetText((p.name or "?") .. " the " .. Sim.Title(p), 1, 0.85, 0.3)
        GameTooltip:AddLine(string.format("Hunger %d/4   Happy %d/4", math.ceil(p.hunger - 0.01), math.ceil(p.happy - 0.01)), 1, 1, 1)
        if p.asleep then GameTooltip:AddLine("Sleeping", 0.7, 0.8, 1) end
        for _, k in ipairs(Sim.Calling(p)) do
            GameTooltip:AddLine((p.name or "It") .. " " .. Sim.CALLS[k].text .. "!", 1, 0.5, 0.4)
        end
    end
    GameTooltip:AddLine("Click: open   Right-click: settings   Drag: move", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

function Mini.Update(dt)
    local f = Mini.f
    if not f or not f:IsShown() then return end
    f.t = f.t + dt
    local p = ns.db.pet
    local s = SIZE * 0.78
    local bob = math.sin(f.t * 2.4)
    f.pet:ClearAllPoints()
    f.skin:Hide(); f.marks:Hide()
    if p.stage == "egg" then
        ns.Screens.DrawEgg(f.pet, f.skin, p.variant, 1)
        f.pet:SetSize(s * 0.8, s * 0.8)
        f.pet:SetPoint("CENTER", f.back, "CENTER", math.sin(f.t * 9) * (p.eggT < 20 and 2 or 0), -2)
    elseif p.stage == "dead" then
        Art.Item(f.pet, "grave")
        f.pet:SetSize(s * 0.8, s * 0.8)
        f.pet:SetPoint("CENTER", f.back, "CENTER", 0, -2)
    else
        local pose = p.asleep and "sleep" or p.sick > 0 and "sick" or (p.hunger < 1 or p.happy < 1) and "sad" or "idle"
        if pose == "idle" and (f.t % 4) < 0.13 then pose = "blink" end
        local sheet = Art.SheetFor(p)
        Art.Pet(f.pet, sheet, pose, false)
        local tint = sheet ~= "secret" and pose ~= "sick" and Sim.Tint(p.variant)
        if tint then
            Art.PetSkin(f.skin, sheet, pose, false)
            f.skin:SetVertexColor(tint[1], tint[2], tint[3], 1)
            f.skin:Show()
            local mark = Sim.Mark(p.variant)
            if mark then
                Art.Pet(f.marks, sheet, pose, false, mark[6] or "_marks")
                f.marks:SetVertexColor(mark[1], mark[2], mark[3], mark[4])
                f.marks:SetBlendMode(mark[5] and "ADD" or "BLEND")
                f.marks:Show()
            end
        end
        local amp = p.asleep and 0.02 or 0.03
        f.pet:SetSize(s * (1 - bob * amp * 0.6), s * (1 + bob * amp))
        f.pet:SetPoint("BOTTOM", f.back, "BOTTOM", 0, SIZE * 0.1 - s * Art.FOOT)
    end
    local calling = p.stage ~= "egg" and p.stage ~= "dead" and #Sim.Calling(p) > 0
    f.alert:SetShown(calling)
    if calling then f.alert:SetAlpha(0.6 + 0.4 * math.sin(f.t * 6)) end
    local alive = p.stage ~= "egg" and p.stage ~= "dead"
    for i, b in ipairs(f.bars) do
        local v = i == 1 and p.hunger or p.happy
        b.fill:SetWidth(math.max(0.5, SIZE * 0.7 * v / Sim.MAX))
        b.bg:SetShown(alive); b.fill:SetShown(alive)
    end
end

-- Calls ring out in chat and with a sound, once per call.
-- Reminder level: all calls, only important ones (sick, hungry), or none.
Mini.IMPORTANT = {sick = true, hungry = true}
function Mini.Wants(key)
    local a = ns.db.settings.alerts or "all"
    return a == "all" or (a == "important" and Mini.IMPORTANT[key])
end

function Mini.OnCall(p, key)
    if ns.catchingUp then return end
    if ns.Adventure.Busy() then ns.Adventure.Hold(key) return end
    if not Mini.Wants(key) then return end
    Mini.lastRemind = GetTime()
    if ns.db.settings.chatAlerts then
        ns.Print((p.name or "Your murloc") .. " " .. Sim.CALLS[key].text .. "! |cffaaaaaa(/murloc)|r")
    end
    ns.Sound("call")
    if ns.World then ns.World.Voice("call") end
end

-- Remind again every few minutes while a call is still unanswered and the
-- device is closed (settings.repeatMin, 0 = never).
function Mini.Remind()
    local db = ns.db
    local mins = db.settings.repeatMin or 0
    if mins <= 0 or ns.Device.frame:IsShown() or ns.Adventure.Busy() then return end
    local p = db.pet
    if p.stage == "egg" or p.stage == "dead" then return end
    local key = Sim.Calling(p)[1]
    if not key or not Mini.Wants(key) then return end
    local now = GetTime()
    Mini.lastRemind = Mini.lastRemind or now
    if now - Mini.lastRemind < mins * 60 then return end
    Mini.lastRemind = now
    if db.settings.chatAlerts then
        ns.Print("Reminder: " .. (p.name or "your murloc") .. " " .. Sim.CALLS[key].text .. ". |cffaaaaaa(/murloc)|r")
    end
    ns.Sound("call")
end
