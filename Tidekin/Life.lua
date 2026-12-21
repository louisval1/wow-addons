-- Account nursery. Only the companion at the beach needs the core care clock.
local _, ns = ...
ns.Life = {}
local L = ns.Life
local floor, min, max, roll = math.floor, math.min, math.max, math.random
local traits = {"Playful", "Curious", "Snuggly", "Neat"}
local favorites = {"Fish", "Explore", "Cuddle", "Wash"}
local genes = {"Mint", "Lagoon", "Rose", "Honey"}
local colors = {{1,1,1},{.74,.94,1},{1,.74,.88},{1,.91,.65}}
local names = {"Pip","Coral","Pebble","Wisp","Kelp","Bubbles","Finn","Ripple","Taffy","Splash","Nori","Glimmer"}
local function clock(seconds)
    seconds=floor(seconds)
    return string.format("%d:%02d",floor(seconds/60),seconds%60)
end
local function newborn(index, egg)
    local pet = {
        name=names[index], health=100, bond=0, trait=roll(4), gene=genes[roll(4)],
        shiny=roll(32)==1, generation=1, stats={75,85,90,90}, xp=0, skin=1
    }
    if egg and egg.a then
        pet.a,pet.b=egg.a,egg.b
        pet.generation=egg.generation
        if roll(8)>1 then
            pet.gene=egg.genes[roll(2)]
        else
            local variants={}
            for _,gene in ipairs(genes) do
                if gene~=egg.genes[1] and gene~=egg.genes[2] then variants[#variants+1]=gene end
            end
            pet.gene=variants[roll(#variants)]
            pet.mutation=true
        end
        if roll(2)==1 then pet.trait=egg.traits[roll(2)] end
        if egg.rare and roll(4)==1 then pet.shiny=true end
    end
    return pet
end

function L.Init(db,now)
    if db.life then return end
    local first=newborn(1)
    first.gene,first.shiny,first.trait="Mint",false,3
    -- Core fields stay authoritative until this companion is parked.
    first.stats=nil
    db.life={active=1,pets={first},last=now,egg={ready=now+120},
        fish=3,kelp=4,berry=3,partner=1}
end

local function active(db)
    local l=db.life
    return l.pets[l.active]
end

function L.Tint(db,r,g,b)
    local p=active(db)
    local c=colors[1]
    for i,gene in ipairs(genes) do if gene==p.gene then c=colors[i] end end
    if p.shiny then c={.78,1,.96} end
    return r*c[1],g*c[2],b*c[3]
end

local function boost(db,i,n)
    db.stats[i]=min(100,db.stats[i]+n)
end

function L.Tick(db,now)
    local l,p=db.life,active(db)
    local dt=min(12,max(0,now-l.last)/3600)
    l.last=now
    if db.stats[1]<20 or db.stats[3]<20 then
        p.health=max(10,p.health-dt*6)
    elseif db.stats[1]>=60 and db.stats[3]>=60 then
        p.health=min(100,p.health+dt*3)
    end
end

function L.Earn(db,kind)
    local l,p=db.life,active(db)
    if kind=="Fish" then l.fish=l.fish+2
    elseif kind=="Explore" then
        l.kelp=l.kelp+1
        l.berry=l.berry+1
    elseif kind=="Wash" then p.health=min(100,p.health+5) end
    local favorite=kind==favorites[p.trait]
    p.bond=min(100,p.bond+(favorite and 5 or 2))
    if favorite then boost(db,2,6) end
end

local fields={"name","born","stats","xp","skin"}
local function visit(db,step)
    local l,p=db.life,active(db)
    if #l.pets==1 then return "Warm your first egg in the Nursery." end
    if db.sleep then return "Wake your companion before switching." end
    for _,k in ipairs(fields) do p[k],db[k]=db[k],nil end
    l.active=(l.active-1+step)%#l.pets+1
    p=active(db)
    for _,k in ipairs(fields) do db[k],p[k]=p[k],nil end
    l.partner=l.active%#l.pets+1
    return "Welcome, "..db.name.."!", "cuddle"
end

local function related(l)
    local seen={}
    local function visitLine(i,line)
        if not i or seen[i]==line then return false end
        if seen[i] then return true end
        seen[i]=line
        return visitLine(l.pets[i].a,line) or visitLine(l.pets[i].b,line)
    end
    visitLine(l.active,1)
    return visitLine(l.partner,2)
end

local function lay(db,pair)
    local l,p=db.life,active(db)
    if l.egg then return "Hatch your current egg first." end
    if #l.pets>=#names then return "All twelve beds are occupied." end
    local cost=pair and 20 or 30
    local egg={ready=l.last+120}
    if pair then
        if db.sleep then return "Wake your companion first." end
        if l.partner==l.active then return "Hatch a second companion first." end
        local q=l.pets[l.partner]
        if related(l) then return "Choose a different family line." end
        if db.xp<50 or q.xp<50 then return "Both companions need level 2." end
        if p.health<50 or q.health<50 then return "Both companions need 50 health." end
        egg.a,egg.b=l.active,l.partner
        egg.genes={p.gene,q.gene}
        egg.traits={p.trait,q.trait}
        egg.rare=p.shiny or q.shiny
        egg.generation=1+max(p.generation,q.generation)
    end
    if db.shells<cost then return "You need "..cost.." shells." end
    db.shells=db.shells-cost
    l.egg=egg
    return "A new egg! Warm it in the Nursery.","dance"
end

local function hatch(db)
    local l=db.life
    if not l.egg then return "Adopt an egg or pair two companions." end
    if l.last<l.egg.ready then return "Still warming. Give it a little longer." end
    local i=#l.pets+1
    local child=newborn(i,l.egg)
    child.born=l.last
    l.pets[i]=child
    if l.partner==l.active then l.partner=i end
    l.egg=nil
    return (child.shiny and "Shiny! " or "")..child.name.." hatched! Visit Family.","level"
end

local function cook(db,f,k,b,stat,amount,anim)
    local l,p=db.life,active(db)
    if db.sleep then return "Let your companion wake up first." end
    if l.fish<f or l.kelp<k or l.berry<b then return "Fish and explore for ingredients." end
    if (stat==0 and p.health>=100) or (stat>0 and db.stats[stat]>=100) then
        return "Already full. Ingredients saved."
    end
    l.fish,l.kelp,l.berry=l.fish-f,l.kelp-k,l.berry-b
    if stat==0 then
        p.health=min(100,p.health+45)
        return "Soothing remedy. Health "..floor(p.health).."/100.",anim
    end
    boost(db,stat,amount)
    p.bond=min(100,p.bond+3)
    db.xp=db.xp+4
    db.tasks.Cook=true
    return "Delicious! +4 XP and +3 bond.",anim
end

local function action(label,icon,tip,run)
    return {label=label,icon=icon,tip=tip,run=run}
end

function L.Pages(db)
    local l,p=db.life,active(db)
    local partner=l.partner~=l.active and l.pets[l.partner] or nil
    local left=l.egg and max(0,l.egg.ready-l.last)
    local egg=left and (left==0 and "Ready!" or clock(left)) or "No egg"
    local condition=p.health<50 and "Sick" or p.health<80 and "Recovering" or "Healthy"
    local stock="Fish "..l.fish.."   Kelp "..l.kelp.."   Berries "..l.berry
    return {
        {title="Family",info=l.active.."/"..#l.pets.."   "..traits[p.trait].."   Bond "..p.bond.."/100",actions={
            action("Previous",11,"Visit the previous companion. Resting pets keep their stats.",function() return visit(db,-1) end),
            action("Next",8,"Visit the next companion.",function() return visit(db,1) end),
            action("Profile",15,"Favorite activities build bond faster and add 6 joy.",function()
                return traits[p.trait].."   Favorite: "..favorites[p.trait].."   Bond "..p.bond
            end),
            action("Lineage",14,"Coat genes can mutate. Shiny companions have a pearl tint.",function()
                local family=p.a and ("   Parents #"..p.a.." + #"..p.b) or "   Founder"
                return "Gen "..p.generation.."   "..(p.shiny and "Shiny " or "")..p.gene..(p.mutation and " mutant" or "")..family
            end)
        }},
        {title="Nursery",info=egg.."   Mate: "..(partner and partner.name or "None"),actions={
            action("Adopt",13,"30 shells for an unrelated egg. Room for 12 pets.",function() return lay(db,false) end),
            action("Mate",15,"Cycle possible mates. Pairing requires level 2 and 50 health each.",function()
                if #l.pets<2 then return "Hatch a companion first." end
                repeat l.partner=l.partner%#l.pets+1 until l.partner~=l.active
                local q=l.pets[l.partner]
                return q.name.."   Lv "..(1+floor(q.xp/50)).."   HP "..floor(q.health)
            end),
            action("Pair",12,"20 shells. Offspring can inherit traits and coat genes.",function() return lay(db,true) end),
            action(left==0 and "Hatch" or "Warm",2,"Eggs hatch after 2 minutes. Warming takes off 30 seconds, once every 20 seconds.",function()
                if l.egg and l.egg.ready>l.last then
                    -- One warming every 20 seconds, so the egg still takes a little while.
                    if (l.egg.warmed or 0)>l.last then
                        return "Still cozy. Warm again in "..(l.egg.warmed-l.last).."s."
                    end
                    l.egg.warmed=l.last+20
                    l.egg.ready=max(l.last,l.egg.ready-30)
                    if l.egg.ready>l.last then return "Warm and snug! "..clock(l.egg.ready-l.last).." left.","cuddle" end
                end
                return hatch(db)
            end)
        }},
        {title="Clinic",info=condition.."   Health "..floor(p.health).."/100",actions={
            action("Checkup",15,"Low food or cleanliness drains health. There is no permanent loss.",function()
                if min(db.stats[1],db.stats[3])<20 then return "Feed and wash soon. Health is dropping." end
                if min(db.stats[1],db.stats[3])>=60 then return "Good care! Restoring 3 health per hour." end
                return "Keep food and clean at 60+ to recover."
            end),
            action("Remedy",10,"2 kelp and 1 berry restore 45 health.",function() return cook(db,0,2,1,0,45,"treat") end),
            action("Doctor",14,"Pay 8 shells to restore all health.",function()
                if p.health>=100 then return "Already in perfect health." end
                if db.shells<8 then return "Doctor visits cost 8 shells." end
                db.shells=db.shells-8
                p.health=100
                return "All better! Health restored.","cuddle"
            end),
            action("Supplies",12,"Check the pantry.",function() return stock end)
        }},
        {title="Kitchen",info=stock,actions={
            action("Chowder",0,"2 fish and 1 kelp restore 50 food.",function() return cook(db,2,1,0,1,50,"feed") end),
            action("Tart",3,"2 berries restore 35 joy.",function() return cook(db,0,0,2,2,35,"treat") end),
            action("Tea",9,"1 kelp and 1 berry restore 25 energy.",function() return cook(db,0,1,1,4,25,"treat") end),
            action("Forage",8,"Buy a bundle for 5 shells, or gather by fishing and exploring.",function()
                if db.shells<5 then return "Fish or explore for free ingredients." end
                db.shells=db.shells-5
                l.fish,l.berry,l.kelp=l.fish+2,l.berry+2,l.kelp+2
                return "+2 fish, +2 kelp and +2 berries."
            end)
        }}
    }
end
