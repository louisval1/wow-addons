-- Interactive pages use only four actions, so every game is also playable
-- without sound, color discrimination or a time limit.
local _, ns = ...
ns.Games = {}
local G = ns.Games
local random, min, max = math.random, math.min, math.max

function G.Init(db, now)
    db.arcade = db.arcade or {}
    for _, key in ipairs({"echo", "race", "lights", "dive"}) do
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
    G.Win(db, xp, shells)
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
        add("Play", 7, rules, function()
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
        "Take turns adding 1 to 3 pearls to a shared pile. Reach the target before the crab. Try leaving a multiple of four.",
        "Add 1-3. Beat the crab to the exact target.",
        function() return {total=0, target=random(4,5)*4+random(3), crab=0} end,
        function(r, add, finish, quit)
            for i=1,3 do
                add("+"..i, 9, "Add "..i.." to the shared pile.", function()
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
                add(i..(r.lamps[i] and " Lit" or " Dark"), r.lamps[i] and 8 or 2,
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
        "Gather at least 9 pearls. Shallows cost 1 air for 1-2 pearls. Caves cost 2 for 1-6. Surface before air hits zero.",
        "Collect 9+ pearls. Surface with air left.",
        function() return {air=9, pearls=0} end,
        function(r, add, finish, quit)
            local function collect(cost,limit)
                r.air=r.air-cost
                if r.air<=0 then return finish("Out of air! The pearls slipped away.") end
                local n=random(limit)
                r.pearls=r.pearls+n
                return "Found "..n.." pearls!"..(r.pearls>=9 and " You can surface." or "")
            end
            add("Shallows",9,"1 air for 1-2 pearls.",function() return collect(1,2) end)
            add("Cave",10,"2 air for 1-6 pearls.",function() return collect(2,6) end)
            add("Surface",12,"Bank 9 or more pearls. Extras earn bonus shells.",function()
                if r.pearls<9 then return "Need "..(9-r.pearls).." more. Dive or end." end
                return finish("Safe ashore!",10,r.pearls)
            end)
            add("End",5,"Leave without the pearls.",quit)
            return "Air "..r.air.."   /   Pearls "..r.pearls.." of 9   /   Keep 1 air"
        end)
end

function G.Pages(db)
    return {echo(db), race(db), lights(db), dive(db)}
end
