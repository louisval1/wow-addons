-- Pocket Murloc: achievements, the collection album (forms raised) and counters.
local ADDON, ns = ...
local Awards = {}
ns.Awards = Awards
local Sim = ns.Sim

-- test(db) returns current, goal. reward = shells.
Awards.LIST = {
    {key = "hatch",    name = "First Hatch",     text = "Hatch your first egg.",                 reward = 10,  test = function(d) return d.stats.hatched or 0, 1 end},
    {key = "adult",    name = "All Grown Up",    text = "Raise a murloc to adulthood.",          reward = 25,  test = function(d) return d.stats.adults or 0, 1 end},
    {key = "oracle",   name = "Perfect Care",    text = "Raise a Tidecaller.",                   reward = 40,  test = function(d) return (d.album.oracle or 0) > 0 and 1 or 0, 1 end},
    {key = "forms3",   name = "Collector",       text = "Raise 3 different adult forms.",        reward = 40,  test = function(d) return Awards.FormsRaised(d), 3 end},
    {key = "forms6",   name = "Completionist",   text = "Raise all 6 adult forms.",              reward = 150, test = function(d) return Awards.FormsRaised(d), 6 end},
    {key = "elder",    name = "A Long Life",     text = "Care for a murloc until old age.",      reward = 40,  test = function(d) return d.stats.oldAge or 0, 1 end},
    {key = "gen5",     name = "Dynasty",         text = "Reach generation 5.",                   reward = 60,  test = function(d) return d.gen or 1, 5 end},
    {key = "games10",  name = "Game Night",      text = "Win 10 mini-games.",                    reward = 20,  test = function(d) return d.stats.gamesWon, 10 end},
    {key = "games50",  name = "Champion",        text = "Win 50 mini-games.",                    reward = 60,  test = function(d) return d.stats.gamesWon, 50 end},
    {key = "clean50",  name = "Squeaky Clean",   text = "Wash away 50 poops.",                   reward = 20,  test = function(d) return d.stats.cleaned or 0, 50 end},
    {key = "tricks3",  name = "Show-off",        text = "Teach one murloc all 3 tricks.",        reward = 30,  test = function(d) return d.pet and Sim.Learned(d.pet) or 0, 3 end},
    {key = "wish10",   name = "Wish Granter",    text = "Grant 10 wishes.",                      reward = 30,  test = function(d) return d.stats.wishes or 0, 10 end},
    {key = "zones3",   name = "Traveler",        text = "Collect 3 travel souvenirs.",           reward = 25,  test = function(d) return Awards.Souvenirs(d), 3 end},
    {key = "zones6",   name = "Globetrotter",    text = "Collect all 6 travel souvenirs.",       reward = 80,  test = function(d) return Awards.Souvenirs(d), 6 end},
    {key = "hats5",    name = "Fashionista",     text = "Own 5 hats.",                           reward = 25,  test = function(d) return Awards.Hats(d), 5 end},
    {key = "rich",     name = "Shell Hoarder",   text = "Have 300 shells at once.",              reward = 20,  test = function(d) return d.shells, 300 end},
    {key = "friend",   name = "Pen Pal",         text = "Wave at a friend's murloc.",            reward = 10,  test = function(d) return d.stats.waves or 0, 1 end},
    {key = "gift",     name = "Generous",        text = "Send a friend a gift.",                 reward = 10,  test = function(d) return d.stats.gifts or 0, 1 end},
    {key = "race",     name = "Fastest Fins",    text = "Win a race against a friend.",          reward = 20,  test = function(d) return d.stats.racesWon or 0, 1 end},
    {key = "mate",     name = "True Love",       text = "Pair your murloc with a friend's.",     reward = 30,  test = function(d) return d.stats.mates or 0, 1 end},
    {key = "colours5", name = "Colourful",       text = "Hatch murlocs in 5 colours.",           reward = 30,  test = function(d) return Awards.Colours(d), 5 end},
    {key = "special",  name = "Special Bond",    text = "Hatch a special colour from a pair.",   reward = 40,  test = function(d) return Awards.Specials(d), 1 end},
    {key = "abyss",    name = "Into the Abyss",  text = "Hatch an Abyss murloc.",                reward = 80,  test = function(d) return (d.colours and d.colours.abyss or 0) > 0 and 1 or 0, 1 end},
    {key = "shiny",    name = "Lucky Shine",     text = "Hatch a shiny murloc.",                 reward = 50,  test = function(d) return d.stats.shinies or 0, 1 end},
    {key = "fish10",   name = "Fresh Catch",     text = "Feed 10 real fish or foods from your bags.", reward = 25, test = function(d) return d.stats.realFood or 0, 10 end},
    {key = "streak7",  name = "Loyal Keeper",    text = "Visit your murloc 7 days in a row.",    reward = 40,  test = function(d) return d.streak and d.streak.best or 0, 7 end},
    {key = "holiday",  name = "Festive Fins",    text = "Celebrate a holiday with your murloc.", reward = 20,  test = function(d) return d.stats.holidays or 0, 1 end},
}

function Awards.Colours(d)
    local n = 0
    for _, k in ipairs(Sim.VARIANT_ORDER) do if d.colours and (d.colours[k] or 0) > 0 then n = n + 1 end end
    return n
end
function Awards.Specials(d)
    local n = 0
    for _, k in ipairs(Sim.VARIANT_ORDER) do
        local v = Sim.VARIANTS[k]
        if (v.from or v.rare) and d.colours and (d.colours[k] or 0) > 0 then n = n + 1 end
    end
    return n
end

function Awards.FormsRaised(d)
    local n = 0
    for _, f in ipairs(Sim.FORM_ORDER) do if (d.album[f] or 0) > 0 then n = n + 1 end end
    return n
end
function Awards.Souvenirs(d)
    local n = 0
    for _, bg in ipairs(ns.Art.BACKGROUNDS) do if bg.zone and d.owned[bg.key] then n = n + 1 end end
    return n
end
function Awards.Hats(d)
    local n = 0
    for _, h in ipairs(ns.Art.HATS) do if d.hats[h.key] then n = n + 1 end end
    return n
end

function Awards.Count(d)
    local n = 0
    for _, a in ipairs(Awards.LIST) do if d.awards[a.key] then n = n + 1 end end
    return n
end

-- Grants anything newly earned. Called after anything that can count.
function Awards.Check()
    local d = ns.db
    if not d then return end
    for _, a in ipairs(Awards.LIST) do
        if not d.awards[a.key] then
            local cur, goal = a.test(d)
            if cur >= goal then
                d.awards[a.key] = time()
                d.shells = d.shells + a.reward
                ns.Print("|cffffd060Achievement:|r " .. a.name .. " (+" .. a.reward .. " shells)")
                ns.Fire("AWARD", a)
            end
        end
    end
end

function Awards.Bump(stat, n)
    local s = ns.db.stats
    s[stat] = (s[stat] or 0) + (n or 1)
    Awards.Check()
    if ns.Quests then ns.Quests.Check() end
end

-- Album: count each adult form raised (on growing up).
ns.On("EVOLVE", function(p, from, to)
    if to ~= "adult" or not ns.db then return end
    ns.db.album[p.form] = (ns.db.album[p.form] or 0) + 1
    Awards.Bump("adults")
end)
ns.On("HATCH", function(p)
    if not ns.db then return end
    local d = ns.db
    d.colours = d.colours or {}
    local v = p and p.variant or "reef"
    d.colours[v] = (d.colours[v] or 0) + 1
    if p and p.shiny then d.stats.shinies = (d.stats.shinies or 0) + 1 end
    Awards.Bump("hatched")
end)
ns.On("DIE", function(p, cause) if ns.db and cause == "old age" then Awards.Bump("oldAge") end end)
ns.On("WISH_END", function(p, ok) if ns.db and ok then Awards.Bump("wishes") end end)
