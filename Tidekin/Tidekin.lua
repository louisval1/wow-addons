local _, ns = ...
local f=CreateFrame("Frame","TidekinHome",UIParent)
f:SetSize(561,701)
f:SetPoint("CENTER")
f:SetFrameStrata("DIALOG")
f:SetMovable(true)
f:SetClampedToScreen(true)
f:EnableMouse(true)
f:RegisterForDrag("LeftButton")
f:Hide()
table.insert(UISpecialFrames,"TidekinHome")
local pageNo,page,portrait,controls,grip,resize,lastPet=1,nil,false,{}
local db,tab,notice,untilTime,start,score,nextCuddle
local floor,min,max=math.floor,math.min,math.max
local art="Interface\\AddOns\\Tidekin\\"
-- Coordinates follow the 1122 x 1402 painted plate.
local function place(t,x,y,w,h)
    t:SetPoint("TOPLEFT",x/2,-y/2)
    t:SetSize(w/2,h/2)
    return t
end
local function texture(p,file,x,y,w,h,layer)
    local t=place(p:CreateTexture(nil,layer or "ARTWORK"),x,y,w,h)
    t:SetTexture(art..file)
    return t
end
local function label(p,x,y,w,h,size)
    local t=place(p:CreateFontString(nil,"OVERLAY","GameFontNormal"),x,y,w,h)
    t:SetFont(STANDARD_TEXT_FONT,size,"OUTLINE")
    t:SetTextColor(1,.87,.56)
    t:SetShadowOffset(1,-1)
    t:SetWordWrap(false)
    return t
end
local function button(x,y,w,h,fn)
    local b=place(CreateFrame("Button",nil,f),x,y,w,h)
    b:SetScript("OnClick",fn)
    if w<440 then b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square","ADD") end
    return b
end
local function cell(t,i,n,reverse)
    local u,v=(i%n)/n,floor(i/n)/n
    local a,b=u+.002,u+1/n-.002
    if reverse then a,b=b,a end
    t:SetTexCoord(a,b,v+.002,v+1/n-.002)
end
local function strip(x,y,w,h,r,g,b,parent)
    local t=place((parent or f):CreateTexture(nil,"ARTWORK"),x,y,w,h)
    t:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    t:SetVertexColor(r,g,b)
    return t
end
local panel=texture(f,"Panel",0,0,1122,1402,"BACKGROUND")
local props={}
local spots={{107,365,130},{861,451,118},{95,487,119},{846,262,209}}
for i,spot in ipairs(spots) do
    local t=texture(f,"Goods",spot[1],spot[2],spot[3],spot[3])
    cell(t,i+3,4)
    props[i]=t
end
local souvenir=texture(f,"Treasures",273,119,85,85)
local eggArt=texture(f,"Goods",725,340,184,184)
cell(eggArt,8,4)
local pet=button(340,140,440,440,function() end)

-- Keep the outgoing pose behind the new one for short transitions.
local previous=texture(pet,"PipCare",0,0,440,440,"BACKGROUND")
previous:ClearAllPoints()
previous:SetAllPoints(pet)
previous:Hide()
local belt=texture(pet,"Treasures",0,0,195,157,"OVERLAY")
local hat=texture(pet,"Goods",0,0,160,160,"OVERLAY")
local sprite=texture(pet,"PipCare",0,0,440,440)
sprite:ClearAllPoints()
sprite:SetAllPoints(pet)
button(1020,8,88,84,function() f:Hide() end)
local level=label(f,91,117,168,56,16)
local wallet=label(f,941,117,91,56,16)
local name=label(f,401,608,320,56,23)
local msg=label(f,350,660,422,40,13)
local xp=strip(222,728,677,28,.07,.92,.83)
local xpText=label(f,213,720,695,44,13)
local colors={{1,.64,.12},{1,.29,.4},{.17,.74,1},{.56,.95,.13}}
local bars,readouts={},{}
for i=1,4 do
    local x,y=i%2==1 and 282 or 782,i<=2 and 799 or 871
    bars[i]=strip(x,y,245,19,unpack(colors[i]))
    readouts[i]=label(f,x,y-10,245,38,12)
end
local foot=label(f,450,1244,280,61,14)
local tabs,buttons={},{}
-- Frames 0-15 live on PipCare, 16-31 on PipMotion.
local clips={
    dance={20,21,22,21,20,22}, level={20,21,22,21,23,23,23},
    feed={4,5,6,5,6,7}, wash={8,9,10,9,10,11},
    cuddle={28,29,29,28}, treat={30,31,6,7},
    sad={24,25,25}, wake={15,15,3}, yawn={12}
}
local reaction,beganAt,expiry,basePose=nil,0,0,0
local lastLevel,celebrate
local function react(key,duration)
    beganAt=GetTime()
    reaction,expiry=clips[key],beganAt+duration
end
local titles={"Care","Fishing","Shore","Coats","Journal"}
local totals={5,5,3,4,6}
local function extra()
    if pageNo==1 then return end
    if tab==1 then return ns.Life.Pages(db)[pageNo-1] end
    if tab==2 then return ns.Games.Pages(db)[pageNo-1] end
    if tab==3 then return ns.World.Pages(db)[pageNo-1] end
    if tab==4 then return ns.Home.Shop(db)[pageNo-1] end
    if pageNo<4 then return ns.World.Pages(db)[pageNo+1] end
    return ns.Home.Journal(db)[pageNo-3]
end
local banner,track,target,needle
local pages={"Care","Play","Explore","Shop","Journal"}
local items={"Sun coin","Moon pearl","Sea glass","Star coral","Fossil tooth","Siren scale"}
local paints={{1,1,1},{.75,.82,1},{1,.73,.78},{1,.93,.56}}
local skins={"Mint","Lagoon","Rose","Honey"}
local function say(s)
    notice,untilTime=s,GetTime()+4
end
local function change(i,n)
    db.stats[i]=max(0,min(100,db.stats[i]+n))
end
local function advance()
    local now=time()
    local previous=db.last
    local dt=min(12,max(0,now-db.last)/3600)
    db.last=now
    local sleep=db.sleep and min(dt,max(0,(db.sleep-previous)/3600)) or 0
    if db.home.away then dt=sleep db.life.last=now end
    if not db.home.away then
        change(1,-5*dt)
        change(2,-3*dt)
        change(3,-4*dt)
    end
    change(4,120*sleep-4*(dt-sleep))
    if db.sleep and now>=db.sleep then db.sleep=nil react("wake",1) end
    local day=date("%Y-%m-%d")
    if day~=db.day then
        db.day,db.tasks,db.gift=day,{},false
    end
    ns.Home.Day(db)
    ns.Life.Tick(db,now)
end
local function reward(k,x,s)
    db.tasks[k]=true
    ns.Life.Earn(db,k)
    ns.Home.Earn(db,k)
    db.xp=db.xp+x
    db.shells=db.shells+s
    react("dance",1.7)
end
local function count(t)
    local n=0
    for _ in pairs(t) do n=n+1 end
    return n
end
ns.Games.Win=function(data,xp,shells)
    if data~=db then return end
    change(2,20) change(4,-3)
    reward("Play",xp,shells)
end
local function position()
    return 1-math.abs((GetTime()-start)*1.45%2-1)
end
local offset,walkFrom,walkTo,began,nextWalk=0,0,0,0,0
local currentSheet,currentPose,currentFlip
local transition,blendTime
local function ease(t)
    return t*t*(3-2*t)
end
-- Distance from the top of each motion cell to the planted foot.
local PET_SIZE,PET_FLOOR=222,-266
local soles={242,236,244,239,239,239,237,240,234,232,233,234,234,234,234,234}
local function animate()
    local now=GetTime()
    local pose,hop,flip,sway=0,0,false,0
    if celebrate and now>=expiry and not db.sleep then
        celebrate=false
        react("level",2)
        say("Level "..lastLevel.."! Look how far we have come!")
    end
    if db.sleep or now<expiry or start or basePose~=0 or db.reduced then
        began=0
        nextWalk=now+3
        if db.sleep then
            pose=now<expiry and reaction==clips.yawn and 12 or 13+floor(now/2)%2
        elseif now<expiry then
            local phase=(now-beganAt)/(expiry-beganAt)*#reaction
            pose=reaction[min(#reaction,1+floor(phase))]
            local beat=phase%1
            if pose==21 then
                hop=4*beat*(1-beat)*17
            elseif reaction==clips.wash then
                sway=4*math.sin(phase*math.pi)
            elseif reaction==clips.cuddle then
                sway=5*math.sin(phase*math.pi/2)
            elseif reaction==clips.feed or reaction==clips.treat then
                hop=-3*math.sin(beat*math.pi)^2
            end
        elseif basePose==26 or basePose==24 then
            pose=basePose+floor(now/1.2)%2
        elseif basePose==12 then
            pose=now%5<1.5 and 12 or 24
        else pose=basePose end
    elseif began>0 then
        local fraction=min(1,(now-began)/1.85)
        local stride=ease(fraction)
        offset=walkFrom+(walkTo-walkFrom)*stride
        flip=walkTo<walkFrom
        local step=(fraction*.75+stride*.25)*8
        pose=16+floor(step)%4
        hop=3*math.sin(step*math.pi/2)^2
        if fraction>=1 then began=0 nextWalk=now+5 end
    elseif now>nextWalk then
        began,walkFrom=now,offset
        walkTo=math.abs(offset)>20 and 0 or (math.random(2)==1 and -68 or 68)
    else
        local cycle=now%4.6
        pose=cycle<.15 and 2 or cycle<.6 and 3 or cycle>4.1 and 1 or 0
    end
    if db.reduced then
        offset,sway,hop=0,0,0
        pose=db.sleep and 13 or now<expiry and reaction[1] or basePose
    end
    local sheet=pose<16 and "PipCare" or "PipMotion"
    if pose~=currentPose or flip~=currentFlip then
        if currentSheet and not db.reduced then
            previous:SetTexture(art..currentSheet)
            cell(previous,currentPose%16,4,currentFlip)
            previous:Show()
            transition=now
            blendTime=(pose==2 or currentPose==2) and .045 or (began>0 and .065 or .105)
        end
        if sheet~=currentSheet then sprite:SetTexture(art..sheet) currentSheet=sheet end
        cell(sprite,pose%16,4,flip)
        currentPose,currentFlip=pose,flip
    end
    if transition then
        local mix=ease(min(1,(now-transition)/blendTime))
        sprite:SetAlpha(mix)
        previous:SetAlpha(1-mix*mix)
        if mix>=1 then transition=nil previous:Hide() end
    end
    -- Pip stands on the message banner so the banner never hides the legs.
    -- Accessory offsets were measured for a 243 px pet; k rescales them.
    local size=PET_SIZE+min(6,floor(db.xp/50))
    local k=size/243
    local sole=soles[pose-15] or (pose>=13 and 238 or 242)
    local breath=math.sin(now*(db.sleep and 1.7 or 2.4))
    local rise=began>0 and 0 or breath*(db.sleep and 1.8 or 1.1)
    if db.reduced then rise=0 transition=nil previous:Hide() sprite:SetAlpha(1) end
    local dressed=db.home.belt and not db.sleep and not (pose>=8 and pose<=10)
    belt:SetShown(not not dressed)
    if dressed then
        local moving=pose>=16 and pose<=23
        local bx=moving and (flip and 7 or -7) or 0
        local by=moving and (pose==21 and 119 or 133) or 150
        belt:ClearAllPoints()
        belt:SetSize((moving and 74 or 96)*k,67*k)
        belt:SetPoint("TOPLEFT",size/2+(-(moving and 37 or 48)+bx)*k,-by*k)
    end
    local wear=db.hat and not db.sleep and pose~=10 and pose~=12 and pose~=15
    hat:SetShown(not not wear)
    if wear then
        local hx=pose>=16 and pose<=19 and (flip and -12 or 12) or 7
        local hy=pose>=24 and 6 or 1
        hat:ClearAllPoints()
        hat:SetSize(80*k,80*k)
        hat:SetPoint("TOPLEFT",size/2+(hx-40)*k,hy*k)
    end
    pet:SetSize(size,size)
    pet:ClearAllPoints()
    pet:SetPoint("BOTTOM",f,"TOP",offset+sway,PET_FLOOR+hop+rise+(sole-242)*size/252)
    if start then
        needle:ClearAllPoints()
        needle:SetPoint("TOPLEFT",f,"TOPLEFT",100+358*position(),-284)
    end
end
local function draw()
    advance()
    local s=db.stats
    local lv=1+floor(db.xp/50)
    if lastPet~=db.life.active then
        lastPet=db.life.active
        lastLevel,celebrate=nil,false
        offset,began=0,0
    end
    if lastLevel and lv>lastLevel then celebrate=true end
    lastLevel=lv
    local stage=lv>=8 and "Guardian" or lv>=4 and "Explorer" or "Hatchling"
    local low=1
    for i,v in ipairs(s) do
        if v<s[low] then low=i end
        readouts[i]:SetText(floor(v))
        bars[i]:SetWidth(max(.1,v*1.225))
    end
    local need=s[low]<30
    basePose=need and (low==1 and 26 or low==4 and 12 or 24) or 0
    local mood=need and ({"Hungry","Sad","Muddy","Tired"})[low] or s[2]>=90 and "Thrilled" or s[2]>=60 and "Happy" or "Quiet"
    if db.life.pets[lastPet].health<50 then mood="Sick" basePose=24 end
    if db.home.away then mood="Rested" end
    if db.sleep then mood="Sleeping" end
    msg:SetText(mood.." "..stage)
    level:SetText("Level "..lv)
    wallet:SetText(db.shells)
    name:SetFont(STANDARD_TEXT_FONT,#db.name>9 and 13 or #db.name>6 and 17 or 23,"OUTLINE")
    name:SetText(db.name)
    xp:SetWidth(max(.1,338.5*(db.xp%50)/50))
    xpText:SetFont(STANDARD_TEXT_FONT,13,"OUTLINE")
    xpText:SetText(db.xp%50 .." / 50 XP")
    local r,g,b=ns.Life.Tint(db,unpack(paints[db.skin]))
    sprite:SetVertexColor(r,g,b)
    previous:SetVertexColor(r,g,b)
    if db.hat then cell(hat,db.hat-1,4) end
    for i,t in ipairs(props) do t:SetShown(not not db.home.placed[i+4]) end
    local badge=db.world.equipped
    souvenir:SetShown(badge~=nil)
    if badge then
        cell(souvenir,badge-1,4)
    end
    if db.home.belt then cell(belt,db.home.belt-1,4) end
    page=extra()
    eggArt:SetShown(page~=nil and page.title=="Nursery" and db.life.egg~=nil and not portrait)
    local dark=db.sleep or tonumber(date("%H"))>=20 or tonumber(date("%H"))<6
    panel:SetVertexColor(dark and .85 or 1,dark and .89 or 1,1)
    for i,b in ipairs(tabs) do
        local x,w=i==tab and 74 or 276,i==tab and 206 or 187
        b.bg:SetTexCoord(x/1122,(x+w)/1122,926/1402,1002/1402)
    end
    local labels,tip
    if tab==1 then
        labels={"Feed","Wash",db.sleep and "Wake" or "Nap","Treat"}
        tip="Nap for 30 minutes. Treats cost 3 shells. More opens Family and Nursery."
    elseif tab==2 then
        labels={start and "Catch!" or "Fish","Stop","Score","Prize"}
        tip="Catch three in a row for 12 shells and 15 XP."
    elseif tab==3 then
        labels={"Beach","Lagoon","Reef","Map"}
        tip="Trips cost 5 food and 5, 10 or 15 energy."
    elseif tab==4 then
        labels={}
        for i,k in ipairs(skins) do labels[i]=k..(db.skin==i and " *" or db.owned[i] and "" or " "..i*10) end
        tip="Coats cost shells. Switch owned coats freely."
    else
        labels={"Finds","Daily","Badges","About"}
        tip="Age "..floor((time()-db.born)/86400).." days   /   "..count(db.found).."/6 finds   /   "..db.wins.." wins"
    end
    for i,b in ipairs(buttons) do
        local action=page and page.actions[i]
        local caption=action and action.label or labels[i]
        b.text:SetFont(STANDARD_TEXT_FONT,#caption>9 and 11 or #caption>7 and 13 or 15,"OUTLINE")
        b.text:SetText(caption)
        b.icon:SetTexture(art..(tab==4 and "PipCare" or "Icons"))
        if action then
            local icon=action.icon
            if page.title=="Festivals" and i<=2 then icon=32+2*floor(((tonumber(date("%m")) or 1)%12)/3)+i-1
            elseif page.title=="Nursery" and (i==1 or i==4) then icon=24
            elseif page.title=="Clinic" and i==2 then icon=25
            elseif page.title=="Kitchen" and i==1 then icon=26
            elseif tab==2 and caption=="Play" then icon=26+pageNo end
            b.icon:SetTexture(art..(icon>=32 and "Treasures" or icon>=16 and "Goods" or "Icons"))
            cell(b.icon,icon%16,4)
            b.icon:SetVertexColor(1,1,1)
        elseif tab==4 then cell(b.icon,0,4) b.icon:SetVertexColor(unpack(paints[i]))
        else
            cell(b.icon,((tab==5 and 4 or tab)-1)*4+i-1,4)
            b.icon:SetVertexColor(1,1,1)
        end
        b.tip=action and action.tip or tip
    end
    local heading=page and page.title or titles[tab]
    foot:SetText(heading.."  "..pageNo.."/"..totals[tab])
    foot:SetFont(STANDARD_TEXT_FONT,#heading>=10 and 11 or 13,"OUTLINE")
    local line=GetTime()<(untilTime or 0) and notice
    if page then
        if tab==2 and line then
            xpText:SetFont(STANDARD_TEXT_FONT,11,"OUTLINE")
            xpText:SetText(line)
        end
        if not line or tab==2 then line=page.info end
    elseif not line and tab==5 then line=tip
    elseif not line and db.home.away then line="Vacation active. Resume in Journal > Settings." end
    if start then line="Catch in the green zone!   "..score.." / 3"
    elseif not line and db.sleep then line="Napping for "..math.ceil((db.sleep-time())/60).." min"
    elseif not line and need then line=({"My tummy is rumbling!","A cuddle, please?","Can I have a bath?","Time for a nap?"})[low] end
    banner:SetShown(not portrait and not not line)
    banner.text:SetFont(STANDARD_TEXT_FONT,line and #line>50 and 10 or line and #line>42 and 11 or 13,"OUTLINE")
    banner.text:SetText(line or "")
    banner.text:ClearAllPoints()
    banner.text:SetPoint("TOPLEFT",15,start and 4 or -1)
    track:SetShown(start~=nil)
    target:SetShown(start~=nil)
    needle:SetShown(start~=nil)
    animate()
end
local function act(i)
    advance()
    local s=db.stats
    if page then
        local chosen=page.actions[i]
        -- Only starting a round costs energy; a round in progress can always finish.
        if tab==2 and s[4]<3 and chosen.label=="Play" then
            say("Need 3 energy. Try a nap or tea.")
            return
        end
        local result,key=chosen.run()
        if result then say(result) end
        if key and clips[key] then
            react(key,1.8)
            if tab==1 then ns.Home.Record(db,page.title.." / "..page.actions[i].label) end
        end
        return
    end
    if db.sleep and tab<=3 then
        if tab==1 and i==3 then db.sleep=nil react("wake",1) say("Good morning!") else say("Wake me from the Care tab first.") end
        return
    end
    if tab==1 then
        if i==3 then
            if s[4]>=99 then say("Still wide awake!") return end
            db.sleep=time()+1800
            react("yawn",1)
            say("Sweet dreams...")
        elseif i==4 then
            if db.shells<3 then say("Need 3 shells.") return end
            change(1,15) change(2,20)
            reward("Treat",0,-3)
            react("treat",2)
            say("A crunchy shrimp biscuit!")
        else
            local stat=i==1 and 1 or 3
            local useful=s[stat]<=90
            change(stat,35)
            if useful then reward(i==1 and "Feed" or "Wash",5,2) end
            react(i==1 and "feed" or "wash",2.6)
            say(i==1 and "Yum! Fresh silverfin." or "Squeaky clean!")
        end
    elseif tab==2 then
        if i==2 then start=nil say("Fishing stopped.") return end
        if i==3 then start=nil say(db.wins.." fishing games won.") return end
        if i==4 then start=nil say("Win 12 shells and 15 XP for three catches.") return end
        if not start then
            if s[4]<5 then say("Need 5 energy. Try a nap.") return end
            start,score=GetTime(),0
        elseif math.abs(position()-.5)>.1 then
            start=nil react("sad",2) say("It got away! Try again.")
        else
            react("feed",.6)
            score=score+1
            start=GetTime()
            if score==3 then
                start=nil
                change(2,35) change(4,-5) change(3,-6)
                db.wins=db.wins+1
                reward("Fish",15,12)
                say("Perfect catch! +12 shells, +15 XP")
            end
        end
    elseif tab==3 then
        if i==4 then say("Beach: 5   /   Lagoon: 10   /   Reef: 15 energy") return end
        if s[4]<5*i or s[1]<5 then say("Feed me or let me nap first.") return end
        change(4,-5*i) change(1,-5) change(3,-6) change(2,8)
        local k=i*2-math.random(0,1)
        local fresh=not db.found[k]
        db.found[k]=true
        reward("Explore",fresh and 12 or 4,i*3)
        say((fresh and "New! " or "Found ")..items[k].."   +"..(i*3).." shells")
    elseif tab==4 then
        if not db.owned[i] then
            if db.shells<i*10 then say("Earn more shells by fishing or exploring.") return end
            db.shells=db.shells-i*10
            db.owned[i]=true
        end
        db.skin=i react("dance",1) say(skins[i].." coat equipped.")
    elseif i==1 then
        local list={}
        for j,k in ipairs(items) do if db.found[j] then table.insert(list,k) end end
        print("Tidekin - "..(#list>0 and table.concat(list,", ") or "Explore to find treasures."))
        say("See your collection in chat.")
    elseif i==2 then
        if db.gift then say("Come back tomorrow for another gift.")
        elseif count(db.tasks)<3 then say("Do 3 different tasks. Try cuddling, fishing and exploring.")
        else
            react("dance",2) db.gift=true db.shells=db.shells+20 db.xp=db.xp+20
            say("Daily gift! +20 shells, +20 XP")
        end
    elseif i==3 then
        print("Tidekin badges - Angler "..min(5,db.wins).."/5 wins, Curator "..count(db.found).."/6 finds, Stylist "..count(db.owned).."/4 coats")
        say("See badge progress in chat.")
    else say("Rename with /tide name Pip   -   Center with /tide reset") end
end
local edges={74,278,463,657,847,1049}
for i,k in ipairs(pages) do
    local w=edges[i+1]-edges[i]
    local b=button(edges[i],926,w,76,function() tab=i pageNo=1 start=nil untilTime=0 draw() end)
    tabs[i]=b
    b.bg=texture(b,"Panel",0,0,w,76)
    label(b,0,0,w,76,16):SetText(k)
end
for i=1,4 do
    local b=button(96+(i-1)*238,1016,215,204,function() act(i) draw() end)
    buttons[i]=b
    b.icon=texture(b,"Icons",41,12,133,133)
    b.text=label(b,10,141,195,46,15)
    b:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText(self.tip,1,.9,.7,1,true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
banner=place(CreateFrame("Frame",nil,f),130,514,862,83)
banner:SetFrameLevel(pet:GetFrameLevel()+2)
-- Three slices from the empty level plaque. Keep both bevels at native scale.
local function plaque(x,w,left,right)
    -- Plaque.tga is the same plaque cut out with transparent corners.
    local t=texture(banner,"Plaque",x,8,w,67,"BACKGROUND")
    t:SetTexCoord((left-79)/194,(right-79)/194,0,1)
end
plaque(0,32,79,111)
plaque(32,798,111,241)
plaque(830,32,241,273)
banner.text=label(banner,30,2,802,75,13)
track=strip(200,572,720,9,.55,.42,.3,banner)
target=strip(488,572,144,9,.2,1,.35,banner)
needle=strip(200,568,5,18,1,1,1,banner)
track:ClearAllPoints()
target:ClearAllPoints()
track:SetPoint("TOPLEFT",f,"TOPLEFT",100,-287)
target:SetPoint("TOPLEFT",f,"TOPLEFT",244,-287)
local daily=button(367,1245,388,61,function()
    tab=5 pageNo=1 page=nil start=nil act(2) draw()
end)
daily:SetScript("OnEnter",function(self)
    GameTooltip:SetOwner(self,"ANCHOR_TOP")
    GameTooltip:SetText(db.gift and "Daily gift claimed" or "Daily gift  "..min(3,count(db.tasks)).."/3  -  Click to collect")
    GameTooltip:Show()
end)
daily:SetScript("OnLeave",function() GameTooltip:Hide() end)
local function turn(step)
    if portrait then return end
    pageNo=(pageNo-1+step)%totals[tab]+1
    start,untilTime=nil,0
    draw()
end
local function nav(x,step,title)
    local b=button(x,1245,185,61,function() turn(step) end)
    texture(b,"Plaque",0,0,185,61)
    label(b,0,0,185,61,13):SetText(title)
    return b
end
local back,forward=nav(164,-1,"< Back"),nav(774,1,"More >")
f:EnableMouseWheel(true)
f:SetScript("OnMouseWheel",function(_,delta) turn(delta>0 and -1 or 1) end)
pet:SetScript("OnClick",function()
    if portrait then ns.Home.Photo() return end
    advance()
    if db.sleep then say("Zzz...") else
        if not db.tasks.Cuddle then reward("Cuddle",5,1) elseif db.home.wish==2 then db.home.met=true end
        react("cuddle",2)
        -- Joy from cuddles is limited so clicking repeatedly cannot fill the bar.
        if GetTime()>=(nextCuddle or 0) then change(2,3) nextCuddle=GetTime()+30 end
        say("Prrrrrp! "..db.name.." snuggles closer.")
    end
    draw()
end)
f:SetScript("OnDragStart",function() if not resize then f:StartMoving() end end)
f:SetScript("OnDragStop",function()
    f:StopMovingOrSizing()
    local x,y=f:GetCenter()
    x,y=x*f:GetScale(),y*f:GetScale()
    db.x,db.y=x-UIParent:GetWidth()/2,y-UIParent:GetHeight()/2
end)
local function center()
    f:ClearAllPoints()
    local scale=min(db.home.zoom,UIParent:GetHeight()/720,UIParent:GetWidth()/580)
    local limitX=max(0,(UIParent:GetWidth()-561*scale)/2)
    local limitY=max(0,(UIParent:GetHeight()-(portrait and 357 or 701)*scale)/2)
    local x=min(limitX,max(-limitX,db.x or 0))
    local y=min(limitY,max(-limitY,db.y or 0))
    f:SetScale(scale)
    f:SetPoint("CENTER",UIParent,"CENTER",x/scale,y/scale)
end
-- Scale the complete painted layout, including hit areas, as a unit.
grip=button(1026,1315,74,70,function() end)
label(grip,0,0,74,70,16):SetText("//")
grip:SetScript("OnMouseDown",function(_,key)
    if key=="RightButton" then resize=nil db.home.zoom=1 center() return end
    if key~="LeftButton" then return end
    local x,y=GetCursorPosition()
    local cx,cy=f:GetCenter()
    local scale=f:GetScale()
    resize={x=x,y=y,zoom=scale,left=cx*scale-UIParent:GetWidth()/2-280.5*scale,top=cy*scale-UIParent:GetHeight()/2+350.5*scale}
end)
grip:SetScript("OnMouseUp",function() resize=nil end)
grip:SetScript("OnEnter",function(self)
    GameTooltip:SetOwner(self,"ANCHOR_TOP")
    GameTooltip:SetText("Drag to resize. Right-click for default size.")
    GameTooltip:Show()
end)
grip:SetScript("OnLeave",function() GameTooltip:Hide() end)
local function sizing()
    local x,y=GetCursorPosition()
    local delta=((x-resize.x)*561+(resize.y-y)*701)/(561^2+701^2)/UIParent:GetEffectiveScale()
    local z=min(1.7,UIParent:GetHeight()/720,UIParent:GetWidth()/580,max(.55,resize.zoom+delta))
    db.home.zoom=z
    db.x,db.y=resize.left+280.5*z,resize.top-350.5*z
    center()
end
controls={daily,back,forward,grip,foot,xp,xpText}
for _,list in ipairs({tabs,buttons,bars,readouts}) do
    for _,region in ipairs(list) do table.insert(controls,region) end
end
function ns.Home.Photo()
    portrait=not portrait
    for _,t in ipairs(controls) do t:SetShown(not portrait) end
    local h=portrait and 714 or 1402
    panel:SetTexCoord(0,1,0,h/1402)
    panel:SetSize(561,h/2)
    f:SetSize(561,h/2)
    if portrait then start=nil end
    center()
    draw()
end
local elapsed,refresh=0,0
f:SetScript("OnUpdate",function(_,dt)
    if resize then
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then resize=nil
        else sizing() end
    end
    elapsed,refresh=elapsed+dt,refresh+dt
    if refresh>=.5 then refresh,elapsed=0,0 draw()
    elseif elapsed>=1/60 then elapsed=elapsed%(1/60) animate() end
end)
f:SetScript("OnHide",function()
    start,resize=nil,nil
    if portrait then ns.Home.Photo() end
    ns.Mini.Sync()
end)
f:SetScript("OnShow",function()
    ns.Mini.Sync()
    began,transition,currentPose,currentSheet=0,nil,nil,nil
    previous:Hide()
    sprite:SetAlpha(1)
    nextWalk=GetTime()+5
    draw()
end)
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent",function(_,event)
    if event=="DISPLAY_SIZE_CHANGED" or event=="UI_SCALE_CHANGED" then
        resize=nil
        if db then center() end
        return
    end
    f:RegisterEvent("DISPLAY_SIZE_CHANGED")
    f:RegisterEvent("UI_SCALE_CHANGED")
    local first=not TidekinDB
    TidekinDB=TidekinDB or {}
    -- Fill anything missing so saves from older versions load cleanly.
    local defaults={name="Pip",born=time(),last=time(),stats={65,75,65,85},
        xp=0,shells=10,skin=1,owned={true},found={},wins=0,tasks={}}
    for k,v in pairs(defaults) do
        if TidekinDB[k]==nil then TidekinDB[k]=v end
    end
    for i=1,4 do
        local v=tonumber(TidekinDB.stats[i])
        TidekinDB.stats[i]=v and max(0,min(100,v)) or 50
    end
    if not paints[TidekinDB.skin] then TidekinDB.skin=1 end
    TidekinDB.owned[1]=true
    db,tab=TidekinDB,1
    ns.Home.Init(db)
    ns.Life.Init(db,time())
    ns.Games.Init(db,time())
    advance()
    ns.World.Init(db,time())
    ns.Mini.Init(db,f,advance)
    center()
    SLASH_TIDEKIN1="/tide"
    SLASH_TIDEKIN2="/tidekin"
    SlashCmdList.TIDEKIN=function(arg)
        local n=arg:match("^name%s+(.+)")
        if n then
            if #n>14 or not n:find("%S") or n:find("[|%c]") then print("Tidekin - Use a short name without formatting.") return end
            db.name=n f:Show() draw()
        elseif arg=="reset" then
            if portrait then ns.Home.Photo() end
            resize=nil db.x,db.y=nil,nil db.home.zoom=1 center() f:Show()
        elseif arg=="mini" then ns.Mini.Toggle()
        elseif arg=="photo" then f:Show() ns.Home.Photo()
        elseif arg=="settings" then
            if portrait then ns.Home.Photo() end
            tab,pageNo,untilTime,start=5,6,0,nil
            f:Show() draw()
        elseif arg=="help" then
            print("Tidekin: /tide, /tide name Pip, /tide reset, /tide settings, /tide mini, /tide photo. Scroll to change pages.")
        else f:SetShown(not f:IsShown()) end
    end
    
    if first then f:Show() say("Tap Pip to cuddle. More opens Family and Nursery.") draw() else print("Tidekin - Type /tide to visit "..db.name..".") end
end)
