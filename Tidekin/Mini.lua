-- Lightweight companion. Only the visible button runs an update script.
local _, ns = ...
ns.Mini={}
local M=ns.Mini
local path="Interface\\AddOns\\Tidekin\\"
local paints={{1,1,1},{.75,.82,1},{1,.73,.78},{1,.93,.56}}
local db,home,advance,button,sprite,hat
local dragging,combat,pose,worn,lastTick
local function cell(t,i)
    local x,y=(i%4)/4,math.floor(i/4)/4
    t:SetTexCoord(x+.002,x+.248,y+.002,y+.248)
end

local function update()
    local stamp=time()
    if advance and (stamp-lastTick>=60 or (db.sleep and db.sleep<=stamp)) then
        advance()
        lastTick=stamp
    end
    local now=GetTime()
    local sleeping=db.sleep and db.sleep>stamp
    local low=1
    for i=2,4 do
        if db.stats[i]<db.stats[low] then low=i end
    end
    local id=0
    if sleeping then
        id=13+math.floor(now/2)%2
    elseif db.stats[low]<30 then
        if low==4 then id=now%5<1.5 and 12 or 24
        else id=(low==1 and 26 or 24)+math.floor(now/1.2)%2 end
    elseif now%4.6<.17 then id=2
    elseif db.stats[2]>=90 and now%18<1 then id=28 end
    if db.reduced then id=sleeping and 13 or db.stats[low]<30 and (low==1 and 26 or 24) or 0 end
    if id~=pose then
        sprite:SetTexture(path..(id<16 and "PipCare" or "PipMotion"))
        cell(sprite,id%16)
        pose=id
    end
    local slot=db.hat
    if slot~=worn then
        if slot and slot>=1 and slot<=4 then
            cell(hat,slot-1)
            hat:Show()
        else hat:Hide() end
        worn=slot
    end
end

local function stop()
    if not dragging then return end
    dragging=false
    button:StopMovingOrSizing()
    local x,y=button:GetCenter()
    if x and y then
        db.miniX=x/UIParent:GetWidth()
        db.miniY=y/UIParent:GetHeight()
    end
end

function M.Sync()
    if not button then return end
    if not db.miniEnabled or combat or home:IsShown() or InCombatLockdown() then
        stop()
        button:Hide()
        return
    end
    sprite:SetVertexColor(ns.Life.Tint(db,unpack(paints[db.skin] or paints[1])))
    update()
    button:Show()
end

function M.Toggle()
    db.miniEnabled=not db.miniEnabled
    M.Sync()
    return db.miniEnabled
end

function M.Init(data,frame,tick)
    db,home,advance=data,frame,tick
    lastTick=time()
    combat=InCombatLockdown()
    button=CreateFrame("Button","TidekinCompanion",UIParent)
    button:Hide()
    button:SetSize(92,92)
    button:SetFrameStrata("LOW")
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:EnableMouse(true)
    button:RegisterForDrag("LeftButton")
    if db.miniX and db.miniY then
        button:SetPoint("CENTER",UIParent,"BOTTOMLEFT",db.miniX*UIParent:GetWidth(),db.miniY*UIParent:GetHeight())
    else button:SetPoint("RIGHT",UIParent,"RIGHT",-36,-100) end

    sprite=button:CreateTexture(nil,"ARTWORK")
    sprite:SetAllPoints(button)
    hat=button:CreateTexture(nil,"OVERLAY")
    hat:SetSize(37,33)
    hat:SetPoint("TOP",button,"TOP",1,6)
    hat:SetTexture(path.."Goods")
    hat:Hide()

    button:SetScript("OnDragStart",function()
        dragging=true
        button:StartMoving()
    end)
    button:SetScript("OnDragStop",stop)
    button:SetScript("OnClick",function()
        if not dragging and not InCombatLockdown() then home:Show() M.Sync() end
    end)
    button:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_LEFT")
        GameTooltip:SetText(db.name)
        GameTooltip:AddLine("Click to visit. Drag to move.",1,.87,.56)
        GameTooltip:Show()
    end)
    local function leave()
        if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
    end
    button:SetScript("OnLeave",leave)
    button:SetScript("OnHide",function() stop() leave() end)

    button:RegisterEvent("PLAYER_REGEN_DISABLED")
    button:RegisterEvent("PLAYER_REGEN_ENABLED")
    button:RegisterEvent("PLAYER_ENTERING_WORLD")
    button:SetScript("OnEvent",function(_,event)
        combat=event=="PLAYER_REGEN_DISABLED" or (event=="PLAYER_ENTERING_WORLD" and InCombatLockdown())
        M.Sync()
    end)
    local elapsed=0
    button:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed>=.125 then elapsed=elapsed%.125 update() end
    end)
    M.Sync()
end
