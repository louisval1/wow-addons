-- Collections and account-wide milestones. Avoid storing closures in SavedVariables.
local _, ns = ...
ns.Home={}
local H=ns.Home
local min,max=math.min,math.max
local wishes={"Fish","Cuddle","Explore","Treat","Play"}
local goals={"Catch three fish","Give a cuddle","Search the shore","Serve a treat","Win an arcade game"}
function H.Record(db,text)
    local h=db.home
    table.insert(h.log,1,date("%d %b  %H:%M").."   "..text)
    if #h.log>30 then table.remove(h.log) end
    h.cursor=1
end
function H.Init(db)
    db.home=db.home or {}
    local defaults={log={},cursor=1,days=0,best=0,owned={},placed={},zoom=1}
    for k,v in pairs(defaults) do
        if db.home[k]==nil then db.home[k]=v end
    end
end
function H.Day(db)
    local h=db.home
    if h.day==db.day then return end
    local yesterday=date("%Y-%m-%d",time()-86400)
    h.days=(h.day==yesterday or h.away) and h.days+1 or 1
    h.best=max(h.best,h.days)
    h.day=db.day
    h.wish=1+(tonumber(date("%j")) or 1)%#wishes
    h.met,h.claimed=false,false
    H.Record(db,"Day "..h.days.." with "..db.name)
end
function H.Earn(db,k)
    local h=db.home
    if k==wishes[h.wish] then h.met=true end
    H.Record(db,db.name.."  /  "..k)
end
local function act(label,icon,tip,run)
    return {label=label,icon=icon,tip=tip,run=run}
end
local goods={"Crown","Pirate","Santa","Wizard","Lantern","Coral","Coins","Palm","Pirate","Sailor","Bloom","Mystic"}
local costs={12,18,25,40,10,15,20,30,25,30,35,40}
local function store(db,decor,belt)
    local h=db.home
    local list={}
    for i=1,4 do
        local id=i+(belt and 8 or decor and 4 or 0)
        local wearing=(decor and h.placed[id]) or db.hat==id or h.belt==id
        local cost=costs[id]
        local suffix=not h.owned[id] and (" "..cost) or wearing and " *" or ""
        list[i]=act(goods[id]..suffix,belt and 31+id or 15+id,h.owned[id] and "Click to equip or remove." or "Buy and equip for "..cost.." shells.",function()
            if not h.owned[id] then
                if db.shells<cost then return "Needs "..cost.." shells. Try fishing." end
                db.shells=db.shells-cost
                h.owned[id]=true
                H.Record(db,"Collected "..goods[id])
            end
            if belt then
                if h.belt==id then h.belt=nil else h.belt=id end
            elseif decor then h.placed[id]=not h.placed[id]
            elseif db.hat==id then db.hat=nil
            else db.hat=id end
            return goods[id]..(wearing and " put away." or " equipped."),"dance"
        end)
    end
    return {title=belt and "Belts" or decor and "Habitat" or "Hats",info="Prices in shells. Tap an owned item to toggle.",actions=list}
end
function H.Shop(db)
    return {store(db,false),store(db,true),store(db,false,true)}
end
function H.Journal(db)
    local h=db.home
    local function read(step)
        h.cursor=max(1,min(#h.log,h.cursor+step))
        return h.log[h.cursor] or "Your story begins today."
    end
    local wish=h.claimed and "Wish granted!" or h.met and "Collect your wish!" or goals[h.wish]
    return {
    {title="Wishes",info=wish.."   /   Streak "..h.days,actions={
    act("Wish",27,"Complete today's wish to unlock a reward.",function() return goals[h.wish] end),
    act("Collect",13,"Claim once daily. Streaks earn up to 7 extra shells.",function()
        if h.claimed then return "A fresh wish arrives tomorrow." end
        if not h.met then return goals[h.wish] end
        h.claimed=true
        local n=5+min(7,h.days)
        db.shells=db.shells+n
        H.Record(db,"Granted a wish! +"..n.." shells")
        return "Wish granted! +"..n.." shells","level"
    end),
    act("Best",45,"Longest stretch of visits.",function() return "Best streak: "..h.best.." days" end),
    act("Bond",15,"Active friend's bond and health.",function()
        local p=db.life.pets[db.life.active]
        return db.name.."   Bond "..p.bond.."   Health "..math.floor(p.health)
    end)}},
    {title="Diary",info=read(0),actions={
    act("Older",44,"Previous diary entry.",function() return read(1) end),
    act("Newer",15,"Next diary entry.",function() return read(-1) end),
    act("Latest",13,"Return to the latest memory.",function() return read(-30) end),
    act("First",24,"Earliest of the last 30 entries.",function() return read(30) end)}},
    {title="Settings",info="Drag the lower right corner to resize.",actions={
    act(h.away and "Resume" or "Vacation",47,"Pause hunger, energy, mood and health loss while away.",function()
        h.away=not h.away
        return h.away and "Vacation on. Needs are paused." or "Welcome back! The clock is running."
    end),
    act(db.miniEnabled and "Hide mini" or "Mini pet",24,"Show a draggable companion when the window closes.",function()
        return ns.Mini.Toggle() and "Close the window to see your mini pet." or "Mini pet hidden."
    end),
    act(db.reduced and "Animate" or "Still",28,"Reduce movement. Action poses still show.",function()
        db.reduced=not db.reduced
        return db.reduced and "Reduced motion on." or "Movement restored."
    end),
    act("Portrait",46,"Hide controls for a screenshot. Tap your pet to exit.",function()
        H.Photo()
    end)}}
    }
end
