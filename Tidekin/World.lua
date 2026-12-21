-- Tidekin account-wide adventures. No network activity until the player
-- enables party signals and explicitly presses a greeting button.
local _, ns = ...
ns.World = {}
local W = ns.World
local prefix = "Tidekin1"
local frame, ready, nextSend, nextReceive
local greetings = {
    { "Wave", "wave", "A party hatchling waves hello!", "dance" },
    { "Splash", "splash", "A party hatchling splashes you!", "wash" },
    { "Hug", "hug", "A party hatchling sends a hug!", "cuddle" },
}
local festivals = {
    {"Frostwake", "Snow Pearl", "Frost Crown"},
    {"Bloomtide", "Lily Shell", "Petal Wreath"},
    {"Suncrest", "Sun Coral", "Golden Conch"},
    {"Emberfall", "Amber Leaf", "Ember Lantern"},
}
local function count(t)
    local n=0
    for _,v in pairs(t or {}) do if v then n=n+1 end end
    return n
end

local function refresh(db, now)
    local w=db.world
    local day=date("%Y-%m-%d",now)
    local season=math.floor(((tonumber(date("%m",now)) or 1)%12)/3)+1
    if w.day~=day then
        w.day=day
        w.today={zones={},quests=0,claimed={}}
    end
    if db.day==day then w.today.care=math.min(3,count(db.tasks)) end
    return w,w.today,season
end

local function secret(v)
    return issecretvalue and issecretvalue(v)
end

local function receive(w,prefixIn,payload,channel,sender)
    if not w.enabled or not ready or (InCombatLockdown and InCombatLockdown()) then return end
    if secret(prefixIn) or secret(payload) or secret(channel) or secret(sender) then return end
    if prefixIn~=prefix or channel~="PARTY" or not sender then return end
    local name,realm=UnitFullName("player")
    if secret(name) or secret(realm) or not name then return end
    if not realm or realm=="" then realm=GetNormalizedRealmName() end
    if secret(realm) or not realm then return end
    if sender==name or sender==name.."-"..realm then return end
    if GetTime()<nextReceive then return end
    for _,g in ipairs(greetings) do
        if g[2]==payload then
            nextReceive=GetTime()+5
            w.last=g[2]
            print("|cff57e3cfTidekin|r  "..g[3])
            return
        end
    end
end

local function listen(db)
    if not CreateFrame then return end
    frame=frame or CreateFrame("Frame")
    local function register(event)
        local ok,result=pcall(frame.RegisterEvent,frame,event)
        return ok and result~=false
    end
    register("QUEST_TURNED_IN")
    register("ZONE_CHANGED_NEW_AREA")
    register("PLAYER_LEVEL_UP")
    frame:SetScript("OnEvent",function(_,event,...)
        if event=="CHAT_MSG_ADDON" then
            receive(db.world,...)
            return
        end
        local w,d=refresh(db,time())
        if event=="QUEST_TURNED_IN" then
            w.quests=w.quests+1
            d.quests=math.min(2,d.quests+1)
        elseif event=="PLAYER_LEVEL_UP" then
            w.levels=w.levels+1
            db.shells=db.shells+5
            print("|cff57e3cfTidekin|r  Level up! Your companion found 5 shells.")
        elseif event=="ZONE_CHANGED_NEW_AREA" and C_Map and C_Map.GetBestMapForUnit then
            local ok,map=pcall(C_Map.GetBestMapForUnit,"player")
            if ok and not secret(map) and type(map)=="number" and not d.zones[map] then
                d.zones[map]=true
                w.trips=w.trips+1
            end
        end
    end)
end

local function enable()
    if ready then return true end
    if not frame or not C_ChatInfo or not C_ChatInfo.SendAddonMessage then return false end
    local ok,r=pcall(C_ChatInfo.RegisterAddonMessagePrefix,prefix)
    if not ok or secret(r) or r==false then return false end
    if C_ChatInfo.IsAddonMessagePrefixRegistered then
        local checked,registered=pcall(C_ChatInfo.IsAddonMessagePrefixRegistered,prefix)
        if not checked or secret(registered) or not registered then return false end
    end
    local success,result=pcall(frame.RegisterEvent,frame,"CHAT_MSG_ADDON")
    ready=success and result~=false
    return ready
end

function W.Init(db,now)
    db.world=db.world or {}
    local defaults={quests=0,trips=0,levels=0,tokens=0,claims=0,keepsakes={},honors={}}
    for k,v in pairs(defaults) do
        if db.world[k]==nil then db.world[k]=v end
    end
    nextSend,nextReceive=0,0
    refresh(db,now)
    listen(db)
    if db.world.enabled and not enable() then db.world.enabled=false end
end

local function action(label,icon,tip,run)
    return {label=label,icon=icon,tip=tip,run=run}
end

local function signals(w)
    local function toggle()
        if w.enabled then
            w.enabled,w.last=false,nil
            return "Party greetings off."
        end
        if not enable() then return "Party signals unavailable on this client." end
        w.enabled=true
        return "Party greetings on. Choose a greeting."
    end
    local list={action(w.enabled and "Disable" or "Enable",15,
        "Opt in to send and receive fixed greetings in a regular party. No pet data is sent.",toggle)}
    for i,g in ipairs(greetings) do
        list[i+1]=action(g[1],({8,9,13})[i],"Send one "..g[2].." to party members with Tidekin enabled.",function()
            if not w.enabled or not ready then return "Enable greetings first." end
            if InCombatLockdown() then return "Try again after combat." end
            if IsInRaid() or not IsInGroup() or (LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) then
                return "Join a regular party first."
            end
            if GetTime()<nextSend then return "Give your friend a moment." end
            nextSend=GetTime()+10
            local ok,r=pcall(C_ChatInfo.SendAddonMessage,prefix,g[2],"PARTY")
            local results=Enum and Enum.SendAddonMessageResult
            if not ok or secret(r) or r==false or (type(r)=="number" and r~=(results and results.Success or 0)) then
                return "Greeting unavailable. Try later."
            end
            return "Sent a "..g[2].." to your party!",g[4]
        end)
    end
    local info=w.enabled and ("Party signals on   /   Last: "..(w.last or "none")) or "Party greetings off by default"
    return {title="Friends",info=info,actions=list}
end

local goals={
    {"Quests",15,"Turn in two WoW quests.",function(d) return d.quests end,2},
    {"Travel",11,"Enter two different map areas in WoW.",function(d) return count(d.zones) end,2},
    {"Care",0,"Complete three different daily care tasks.",function(d) return d.care or 0 end,3},
    {"Bonus",13,"Claim two other bounties today.",function(d) return count(d.claimed) end,2},
}
local function voyages(db,w,d)
    local list={}
    for i,g in ipairs(goals) do
        local progress=math.min(g[4](d),g[5])
        local label=g[1].." "..(d.claimed[i] and "OK" or progress.."/"..g[5])
        list[i]=action(label,g[2],g[3].." Claim 4 shells and a festival token. Resets at local midnight.",function()
            local _,current=refresh(db,time())
            if current~=d then return "New day! Check today's bounties." end
            if d.claimed[i] then return "Already claimed today." end
            if g[4](d)<g[5] then return g[3] end
            d.claimed[i]=true
            w.claims,w.tokens=w.claims+1,w.tokens+1
            db.shells=db.shells+4
            return "+4 shells and a festival token!","dance"
        end)
    end
    return {title="Voyages",info="Daily bounties   /   "..count(d.claimed).." of 4 claimed",actions=list}
end

local function festival(db,w,season)
    local current=festivals[season]
    local list={}
    for i=1,2 do
        local name,cost=current[i+1],i*2
        list[i]=action(w.equippedName==name and "Take off" or w.keepsakes[name] and "Wear" or (name=="Ember Lantern" and "Lantern" or name),32+2*(season-1)+i-1,
            name.." is an album keepsake. Collect for "..cost.." tokens during "..current[1]..".",function()
                local id=(season-1)*2+i
                if w.equipped==id then
                    w.equipped,w.equippedName=nil,nil
                    return "Keepsake removed."
                end
                if w.keepsakes[name] then
                    w.equipped,w.equippedName=id,name
                    return "Wearing "..name..".","dance"
                end
                local _,_,s=refresh(db,time())
                if s~=season then return "A new festival has begun." end
                if w.tokens<cost then return "Need "..cost.." tokens. Claim Voyages bounties." end
                w.tokens=w.tokens-cost
                w.keepsakes[name]=true
                w.equipped,w.equippedName=id,name
                return name.." collected and equipped!","level"
            end)
    end
    list[3]=action("Album",15,"Review your keepsakes in chat.",function()
        print("Dec-Feb Frostwake / Mar-May Bloomtide / Jun-Aug Suncrest / Sep-Nov Emberfall")
        for _,f in ipairs(festivals) do
            local function entry(k) return (w.keepsakes[k] and "+ " or "- ")..k end
            print(f[1].."  "..entry(f[2]).."  /  "..entry(f[3]))
        end
        return count(w.keepsakes).."/8 keepsakes. Album shown in chat."
    end)
    list[4]=action("Cycle",11,"Wear the next collected keepsake or remove it. Includes past festivals.",function()
        for id=(w.equipped or 0)+1,8 do
            local name=festivals[math.ceil(id/2)][(id-1)%2+2]
            if w.keepsakes[name] then
                w.equipped,w.equippedName=id,name
                return "Wearing "..name..".","dance"
            end
        end
        w.equipped,w.equippedName=nil,nil
        return count(w.keepsakes)>0 and "Keepsake removed." or "Collect a keepsake with festival tokens."
    end)
    return {title="Festivals",info=current[1].."   /   "..w.tokens.." tokens   /   "..count(w.keepsakes).."/8",actions=list}
end

local function honors(db,w)
    local list={}
    local tracks={{"Angler",6,db.wins or 0,1,5,20},{"Scout",11,w.trips,2,10,30},
        {"Helper",15,w.quests,2,20,50},{"Keeper",14,w.claims,1,8,25}}
    local units={"fishing wins","map visits","WoW quest turn-ins","bounties claimed"}
    for i,g in ipairs(tracks) do
        local rank=w.honors[i] or 0
        local goal=g[4+rank]
        local info=goal and (g[3].."/"..goal.." "..units[i]..". Claim "..(5*(rank+1)).." shells.") or "All three medals earned."
        list[i]=action(g[1].." "..rank.."/3",g[2],info,function()
            if not goal or (w.honors[i] or 0)~=rank then return "Medal already claimed." end
            if g[3]<goal then return info end
            w.honors[i]=rank+1
            db.shells=db.shells+5*(rank+1)
            return g[1].." medal! +"..(5*(rank+1)).." shells","level"
        end)
    end
    local n=0
    for _,v in pairs(w.honors) do n=n+v end
    return {title="Honors",info=n.."/12 medals   /   "..w.levels.." WoW levels gained",actions=list}
end

function W.Pages(db)
    local w,d,s=refresh(db,time())
    return {voyages=voyages(db,w,d),festivals=festival(db,w,s),honors=honors(db,w),friends=signals(w)}
end
