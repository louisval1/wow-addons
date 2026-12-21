-- Interactive pages use only four actions, so every game is also playable
-- without sound, color discrimination or a time limit.
local _, ns = ...
ns.Games = {}
local G = ns.Games
local random, min, max = math.random, math.min, math.max

-- Winning any game lifts joy and pays out; fishing also stocks the pantry.
function G.Win(db, task, xp, shells)
    ns.Pet.Change(db, 2, 20)
    ns.Pet.Change(db, 4, -3)
    if task == "Fish" then
        db.wins = db.wins + 1
        db.pantry.fish = db.pantry.fish + 2
    end
    ns.Pet.Reward(db, task, xp, shells)
end

function G.Init(db, now)
    db.arcade = db.arcade or {}
    for _, key in ipairs({"fish", "echo", "race", "lights", "dive"}) do
        local a = db.arcade
        a[key] = a[key] or {wins=0, streak=0, best=0}
    end
end

local function action(db, label, icon, tip, run)
    return {label=label, icon=icon, tip=tip, run=function()
        if db.sleep then return "Wake your companion to play." end
        return run()
    end}
end

local function result(db, game, message, xp, shells)
    game.round = nil
    if not xp then
        game.streak = 0
        return message, "sad"
    end
    game.wins = game.wins + 1
    game.streak = game.streak + 1
    game.best = max(game.best, game.streak)
    G.Win(db, game.task or "Play", xp, shells)
    return message.."  +"..xp.." XP, +"..shells.." shells", "dance"
end

local function page(db, key, title, rules, idle, begin, build)
    local game = db.arcade[key]
    local p = {title=title, actions={}}
    local r = game.round
    local function add(label, icon, tip, run)
        local revision = r and r.revision
        table.insert(p.actions, action(db, label, icon, tip, function()
            -- A redraw can replace a button between mouse down and up.
            if game.round ~= r or (r and r.revision ~= revision) then
                return "Pick your next move."
            end
            if r then r.revision = revision + 1 end
            return run()
        end))
    end
    local function finish(message, xp, shells)
        return result(db, game, message, xp, shells)
    end
    local function quit()
        return finish("Round ended. Try a fresh one!")
    end
    if r then
        p.info = build(r, add, finish, quit)
    else
        p.info = idle
        local icons = {fish=4, echo=28, race=29, lights=30, dive=31}
        add(key == "fish" and "Fish" or "Play", icons[key], rules, function()
            local need = key == "fish" and 5 or 3
            if db.stats[4] < need then return "Too tired to play. A nap or tea helps.", "sad" end
            game.round = begin(game)
            game.round.revision = 0
            return title.." begins!"
        end)
        add("Rules", 15, rules, function() return idle end)
        add("Wins", 14, "Rounds won in "..title, function()
            return title..": "..game.wins.." wins"
        end)
        add("Streak", 12, "Consecutive wins and personal best", function()
            return "Streak: "..game.streak.."   Best: "..game.best
        end)
    end
    return p
end

local symbols, icons = {"Fish", "Moon", "Star"}, {0, 2, 8}
local echoIcons = icons
local function echo(db)
    return page(db, "echo", "Echo Cove",
        "Study the order, hide it, then repeat. Longer streaks unlock longer sequences.",
        "Memorize the symbols, then repeat in order.",
        function(g)
            local r = {sequence={}, index=1}
            for i=1, min(7,4+g.streak) do r.sequence[i] = random(3) end
            return r
        end,
        function(r, add, finish, quit)
            local names = {}
            for i,v in ipairs(r.sequence) do names[i] = symbols[v] end
            for i=1,3 do
                add(symbols[i], icons[i], "Repeat this symbol.", function()
                    if not r.hidden then return "Press Hide when ready." end
                    if i ~= r.sequence[r.index] then
                        return finish("Order: "..table.concat(names," "))
                    end
                    if r.index == #names then
                        return finish("Perfect echo!", 4+#names, 2+#names)
                    end
                    r.index = r.index + 1
                    return "Correct! Keep going."
                end)
            end
            if r.hidden then
                add("End", 5, "End the round and reset the streak.", quit)
                return "Echo "..r.index.." of "..#names.."   /   "..table.concat(names," ",1,r.index-1)
            end
            add("Hide", 15, "Hide the order and begin.", function()
                r.hidden = true
                return "Your turn!"
            end)
            return table.concat(names,"  ")
        end)
end

local function race(db)
    return page(db, "race", "Pearl Race",
        "Take turns with the crab adding 1 to 3 pearls to a shared pile. Whoever lands exactly on the target wins. Hint: think in fours.",
        "Add 1-3 pearls. Land exactly on the target first.",
        function() return {total=0, target=random(16,23), crab=0} end,
        function(r, add, finish, quit)
            for i=1,3 do
                add("+"..i, 27, "Add "..i.." pearl"..(i>1 and "s" or "").." to the pile.", function()
                    local left = r.target-r.total-i
                    if left < 0 then return "Too many pearls. Choose fewer." end
                    if left == 0 then return finish("Pearl champion!", 10, 8) end
                    -- The crab always takes a winning move, but can miss a setup.
                    local move = left%4
                    if move==0 or (left>3 and random(4)==1) then move=random(3) end
                    r.total, r.crab = r.total+i+move, move
                    if r.total == r.target then return finish("Crab +"..move.." wins the pile!") end
                    return "You +"..i.."   Crab +"..move
                end)
            end
            add("End", 5, "Forfeit the race.", quit)
            return "Pile "..r.total.." / "..r.target.."   |   Crab +"..r.crab.."   |   Your turn"
        end)
end

-- Each move toggles all lamps except its opposite. The move matrix
-- is its own inverse over GF(2), so each scramble has a short solution.
local function toggle(r,i)
    for j=1,4 do
        if math.abs(i-j)~=2 then r.lamps[j]=not r.lamps[j] end
    end
end

local function lights(db)
    return page(db, "lights", "Reef Lights",
        "Light all four lamps. Tap one to flip it and its two neighbors. The first and last are neighbors. You have six moves.",
        "Light all 4. Flip one and its ring neighbors.",
        function()
            local r={lamps={true,true,true,true}, moves=6}
            local pool={1,2,3,4}
            for i=1,random(2,4) do toggle(r,table.remove(pool, random(#pool))) end
            return r
        end,
        function(r, add, finish)
            for i=1,4 do
                local opposite=(i+1)%4+1
                add(i..(r.lamps[i] and " Lit" or " Dark"), 30,
                    "Flip every lamp except "..opposite..".", function()
                        toggle(r,i)
                        r.moves=r.moves-1
                        local on=0
                        for _,v in ipairs(r.lamps) do if v then on=on+1 end end
                        if on==4 then return finish("Reef aglow!", 8+r.moves, 6+r.moves) end
                        if r.moves==0 then return finish("Out of moves. Try a new pattern!") end
                        return on.." of 4 lamps lit."
                    end)
            end
            return "Light all 4   /   "..r.moves.." moves left"
        end)
end

local function dive(db)
    return page(db, "dive", "Deep Dive",
        "Gather at least 9 pearls. Shallows cost 1 air for 1-2 pearls. Caves cost 2 air for 1-6, but eels may steal some. Surface before your air runs out.",
        "Collect 9+ pearls. Surface with air left.",
        function() return {air=9, pearls=0} end,
        function(r, add, finish, quit)
            local function collect(cost,limit,eels)
                r.air=r.air-cost
                if r.air<=0 then return finish("Out of air! The pearls slipped away.") end
                -- Caves are richer, but an eel sometimes steals from the bag.
                if eels and random(5)==1 and r.pearls>0 then
                    local lost=min(3,r.pearls)
                    r.pearls=r.pearls-lost
                    return "An eel! It snatched "..lost.." pearls.", "sad"
                end
                local n=random(limit)
                r.pearls=r.pearls+n
                return "Found "..n.." pearls!"..(r.pearls>=9 and " You can surface." or "")
            end
            add("Shallows",9,"1 air for 1-2 pearls.",function() return collect(1,2) end)
            add("Cave",10,"2 air for 1-6 pearls. Eels lurk: 1 in 5 dives loses up to 3 pearls.",function() return collect(2,6,true) end)
            add("Surface",12,"Bank 9 or more pearls. Extras earn bonus shells.",function()
                if r.pearls<9 then return "Need "..(9-r.pearls).." more. Dive or end." end
                return finish("Safe ashore!",10,r.pearls)
            end)
            add("End",5,"Leave without the pearls.",quit)
            return "Air "..r.air.."   /   Pearls "..r.pearls.." of 9   /   Keep 1 air"
        end)
end

-- Fishing is the one game played against the clock: press Catch while the
-- needle is in the green zone. Each catch makes the next one harder.
local function fishing(db)
    db.arcade.fish.task = "Fish"
    local p = page(db, "fish", "Fishing",
        "Press Catch while the needle is in the green zone. Three catches in a row win 12 shells and 15 XP.",
        "Catch 3 fish in a row. The needle speeds up.",
        function()
            return {catches=0, start=GetTime(), speed=0.65, zone=0.12}
        end,
        function(r, add, finish, quit)
            add("Catch!", 4, "Press when the needle is in the green zone.", function()
                local pos = G.Needle(r)
                if math.abs(pos-0.5) > r.zone then
                    return finish("It got away! "..r.catches.." of 3.")
                end
                r.catches = r.catches + 1
                if r.catches == 3 then return finish("Three in a row!", 15, 12) end
                r.start, r.speed, r.zone = GetTime(), r.speed*1.25, r.zone*0.8
                return "Caught one! "..r.catches.." of 3.", "feed"
            end)
            add("Stop", 5, "Reel in and end the round.", quit)
            add("Rules", 15, "Three catches in a row win. Each catch makes the needle faster and the green zone smaller.", function()
                return "Each catch speeds up the needle."
            end)
            add("Best", 12, "Fishing wins and your best streak.", function()
                local g = db.arcade.fish
                return db.wins.." fish wins. Best streak "..g.best.."."
            end)
            return "Catch in the green!   "..r.catches.." / 3"
        end)
    local r = db.arcade.fish.round
    if r then p.meter = function() return G.Needle(r), r.zone end end
    return p
end

-- Needle position from 0 (left) to 1 (right), sweeping back and forth.
function G.Needle(r)
    local t = (GetTime()-r.start)*r.speed
    return 1-math.abs(t%2-1)
end

-- What the game card on the stage shows while a round is running.
-- icons: {icon=, dim=, label=}; big: large text; text: small line.
local BOARDS = {
    fish = function(r)
        local icons = {}
        for i = 1, 3 do icons[i] = {icon=0, dim=i > r.catches} end
        return {title="Fishing", icons=icons, text="Press Catch! in the green"}
    end,
    echo = function(r)
        local icons = {}
        for i, v in ipairs(r.sequence) do
            if not r.hidden or i < r.index then
                icons[i] = {icon=echoIcons[v]}
            else
                icons[i] = {icon=27, dim=true, label="?"}
            end
        end
        return {title="Echo Cove", icons=icons,
            text=r.hidden and ("Symbol "..r.index.." of "..#r.sequence) or "Memorize, then press Hide"}
    end,
    race = function(r)
        return {title="Pearl Race", big=r.total.." / "..r.target,
            text=r.crab > 0 and ("The crab added "..r.crab..". Your turn!") or "You go first"}
    end,
    lights = function(r)
        local icons = {}
        for i = 1, 4 do icons[i] = {icon=30, dim=not r.lamps[i], label=tostring(i)} end
        return {title="Reef Lights", icons=icons, text=r.moves.." moves left"}
    end,
    dive = function(r)
        return {title="Deep Dive", big="Air "..r.air.."   Pearls "..r.pearls,
            text=r.pearls >= 9 and "Enough! Surface or risk it" or (9-r.pearls).." more pearls to surface"}
    end,
}

function G.Pages(db)
    local list = {fishing(db), echo(db), race(db), lights(db), dive(db)}
    for i, key in ipairs({"fish", "echo", "race", "lights", "dive"}) do
        local r = db.arcade[key].round
        if r then list[i].board = BOARDS[key](r) end
    end
    return list
end
