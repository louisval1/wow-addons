-- Pocket Murloc: mini-games. Each one plays on the screen with the pet, ends with
-- a result card, and pays happiness (on a win), weight loss and shells.
local ADDON, ns = ...
local Games = {}
ns.Games = Games
local Sim, Art, Screens = ns.Sim, ns.Art, ns.Screens
local rand = math.random

local G = {}   -- widgets
local cur      -- running game state

Games.LIST = {
    {key = "which", name = "Which Way?", blurb = "Guess where it will look. Win 3 of 5.",
     icon = function(t) Art.Fx(t, "right") end},
    {key = "bubbles", name = "Bubble Pop", blurb = "Pop 12 bubbles in 20 seconds.",
     icon = function(t) Art.Fx(t, "bubble") end},
    {key = "pearl", name = "Pearl Guess", blurb = "Higher or lower? Win 3 of 5.",
     icon = function(t) Art.Item(t, "shells") end},
    {key = "fish", name = "Fish Catch", blurb = "Catch 10 fish in 25 seconds. Dodge the boots!",
     icon = function(t) Art.Icon(t, "net") end},
    {key = "song", name = "Mrgl Song", blurb = "Repeat the pearl song. Reach 5 notes.",
     icon = function(t) Art.Icon(t, "song") end},
}
Games.NAME = {haul = "Net Haul"}
for _, g in ipairs(Games.LIST) do Games.NAME[g.key] = g.name end

local function S() return Screens.S end
local function W() return Screens.W end
local function H() return Screens.H end

local function build()
    local screen = S().screen
    local f = CreateFrame("Frame", nil, screen)
    f:SetAllPoints(screen)
    f:SetFrameLevel(screen:GetFrameLevel() + 12)
    G.f = f
    G.header = Screens.Text(f, 13, "OVERLAY", 1, 0.85, 0.35)
    G.header:SetPoint("TOP", f, "TOP", 0, -26)
    G.info = Screens.Text(f, 12, "OVERLAY")
    G.info:SetPoint("TOP", G.header, "BOTTOM", 0, -3)
    G.big = Screens.Text(f, 30, "OVERLAY", 1, 1, 1)
    G.big:SetPoint("CENTER", f, "CENTER", 0, 12)
    G.pearl = f:CreateTexture(nil, "ARTWORK")
    Art.Fx(G.pearl, "dot")
    G.pearl:SetVertexColor(0.95, 0.9, 1, 0.95)
    G.pearl:SetSize(58, 58)
    G.pearl:SetPoint("CENTER", G.big, "CENTER", 0, -1)
    G.dots = {}
    for i = 1, 5 do
        local d = f:CreateTexture(nil, "ARTWORK")
        Art.Fx(d, "dot")
        d:SetSize(10, 10)
        d:SetPoint("TOP", f, "TOP", (i - 3) * 14, -64)
        G.dots[i] = d
    end
    G.left = Screens.Pill(f, 96)
    G.left:SetPoint("LEFT", f, "LEFT", 14, 10)
    G.left:SetScript("OnClick", function() Games.Button("A") end)
    G.right = Screens.Pill(f, 96)
    G.right:SetPoint("RIGHT", f, "RIGHT", -14, 10)
    G.right:SetScript("OnClick", function() Games.Button("B") end)
    -- Fish Catch: falling things
    G.drops = {}
    for i = 1, 8 do
        local t = f:CreateTexture(nil, "OVERLAY")
        t:Hide()
        G.drops[i] = t
    end
    -- Mrgl Song: three singing pearls
    G.pearls = {}
    local tints = {{1, 0.55, 0.75}, {0.45, 0.95, 1}, {1, 0.85, 0.35}}
    for i = 1, 3 do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(54, 54)
        b:SetPoint("CENTER", f, "CENTER", (i - 2) * 78, 18)
        b.glow = b:CreateTexture(nil, "BACKGROUND")
        Art.Fx(b.glow, "glow")
        b.glow:SetBlendMode("ADD")
        b.glow:SetPoint("CENTER")
        b.glow:SetSize(96, 96)
        b.glow:SetVertexColor(tints[i][1], tints[i][2], tints[i][3], 1)
        b.glow:SetAlpha(0)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        Art.Fx(b.tex, "dot")
        b.tex:SetAllPoints(b)
        b.tex:SetVertexColor(tints[i][1] * 0.75, tints[i][2] * 0.75, tints[i][3] * 0.75, 1)
        b.label = Screens.Text(b, 12, "OVERLAY")
        b.label:SetPoint("TOP", b, "BOTTOM", 0, -2)
        b.label:SetText(({"A", "B", "C"})[i])
        b:SetScript("OnClick", function() Games.Button(({"A", "B", "C"})[i]) end)
        b:Hide()
        b.lit = 0
        G.pearls[i] = b
    end
    G.bubbles = {}
    for i = 1, 10 do
        local b = CreateFrame("Button", nil, f)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        Art.Fx(b.tex, "bubble")
        b.tex:SetAllPoints(b)
        b:SetScript("OnMouseDown", function(self) Games.Pop(self) end)
        b:Hide()
        G.bubbles[i] = b
    end
    -- Net haul: fish swimming across to scoop up
    G.fishes = {}
    for i = 1, 8 do
        local b = CreateFrame("Button", nil, f)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints(b)
        b:SetScript("OnMouseDown", function(self) Games.Scoop(self) end)
        b:Hide()
        G.fishes[i] = b
    end
    f:Hide()
end

local function show(header, info)
    G.header:SetText(header)
    G.info:SetText(info or "")
end

local function paintDots()
    for i, d in ipairs(G.dots) do
        local r = cur.results[i]
        if r == true then d:SetVertexColor(0.4, 1, 0.5, 1)
        elseif r == false then d:SetVertexColor(1, 0.35, 0.3, 1)
        else d:SetVertexColor(0.5, 0.55, 0.65, 0.8) end
        d:SetShown(cur.key == "which" or cur.key == "pearl")
    end
end

local function wins()
    local n = 0
    for _, r in ipairs(cur.results) do if r then n = n + 1 end end
    return n
end

local function finish(won, line)
    local p = ns.db.pet
    local key = cur.key
    cur = nil
    S().game = nil
    for _, b in ipairs(G.bubbles) do b:Hide() end
    for _, t in ipairs(G.drops) do t:Hide() end
    for _, b in ipairs(G.fishes) do b:Hide() end
    G.f:Hide()
    if key == "haul" then ns.Awards.Bump("coop") end
    local wished = Sim.Played(p, won, key)
    ns.Log("game", key, won and "won" or "lost")
    ns.Fire("GAME", key, won)
    local shells = (won and 8 or 2) + (Sim.Has(p, "sporty") and 3 or 0) + (wished and 10 or 0)
    ns.AddShells(shells)
    ns.db.stats.gamesPlayed = ns.db.stats.gamesPlayed + 1
    if won then ns.db.stats.gamesWon = ns.db.stats.gamesWon + 1 end
    local a = S().actor
    if won then Screens.Cheer(3); ns.Sound("win") else a:SetPose("sad"); ns.Sound("lose") end
    if wished then line = line .. "\nWish granted!" end
    Screens.Card(won and "You win!" or "So close!",
        line .. "\n" .. ((won or wished) and "+1 happy, " or "") .. "-1 oz, +" .. shells .. " shells",
        key == "haul" and {{"Done", function() Screens.CloseOverlay() end}} or
        {{"Again", function() Screens.CloseOverlay(); if Sim.CanPlay(p) then Games.Start(key) end end},
         {"Done", function() Screens.CloseOverlay() end}},
        function(t) Art.Icon(t, won and "heart" or "heartEmpty") end,
        function() S().actor:SetPose("idle") end)
end

---------------------------------------------------------------- Which Way?
local function whichRound()
    cur.round = cur.round + 1
    cur.wait = nil
    paintDots()
    show("Which Way?", "Round " .. cur.round .. " of 5: which way?")
    local a = S().actor
    a.facing = 1
    a:SetPose("idle")
    G.left:Show(); G.right:Show()
end

local function whichPick(dir)
    if cur.wait then return end
    local look = rand() < 0.5 and -1 or 1
    local ok = look == dir
    cur.results[cur.round] = ok
    cur.wait = 1.4
    G.left:Hide(); G.right:Hide()
    local a = S().actor
    a.facing = look
    a:SetPose(ok and "happy" or "sad")
    a:Do("hop", {hops = 1})
    if ok then
        S().fx:Burst("sparkle", a.x + look * 40, Screens.GROUND + 60, 6, {speed = 50, size = 12, add = true, life = 0.7, gravity = 0})
        ns.Sound("good")
    else
        ns.Sound("nope")
    end
    show("Which Way?", ok and "Right!" or "Nope!")
    paintDots()
end

---------------------------------------------------------------- Bubble Pop
local function spawnBubble()
    for _, b in ipairs(G.bubbles) do
        if not b:IsShown() then
            b.gold = rand() < 0.12
            b.size = b.gold and 30 or (24 + rand() * 14)
            b.x = 24 + rand() * (W() - 48)
            b.y = -20
            b.vy = 34 + rand() * 30 + cur.t * 1.5
            b.phase = rand() * 6
            b:SetSize(b.size, b.size)
            b.tex:SetVertexColor(b.gold and 1 or 0.85, b.gold and 0.85 or 0.95, b.gold and 0.35 or 1, 1)
            b:Show()
            return
        end
    end
end

function Games.Pop(b)
    if not cur or cur.key ~= "bubbles" or not b:IsShown() then return end
    b:Hide()
    local n = b.gold and 3 or 1
    cur.score = cur.score + n
    S().fx:Burst("drop", b.x, b.y, 6, {speed = 60, size = 8, life = 0.5, gravity = 80, color = {0.7, 0.9, 1}})
    ns.Sound("pop")
    local a = S().actor
    if a.mode ~= "hop" then a:SetPose("happy"); a:Do("hop", {hops = 1, done = function() a:SetPose("idle") end}) end
end

---------------------------------------------------------------- Pearl Guess
local function pearlRound()
    cur.round = cur.round + 1
    cur.wait = nil
    paintDots()
    cur.n = cur.next or rand(2, 8)
    G.big:SetText(cur.n)
    G.big:Show(); G.pearl:Show()
    show("Pearl Guess", "Round " .. cur.round .. " of 5: higher or lower?")
    G.left:Show(); G.right:Show()
end

local function pearlPick(higher)
    if cur.wait then return end
    local n = cur.n
    repeat cur.next = rand(1, 9) until cur.next ~= n
    local ok = (cur.next > n) == higher
    cur.results[cur.round] = ok
    cur.wait = 1.5
    G.left:Hide(); G.right:Hide()
    G.big:SetText(cur.next)
    local a = S().actor
    a:SetPose(ok and "happy" or "sad")
    a:Do("hop", {hops = 1})
    ns.Sound(ok and "good" or "nope")
    show("Pearl Guess", (ok and "Yes! " or "No! ") .. "It was " .. cur.next .. ".")
    paintDots()
    if cur.next == 1 or cur.next == 9 then cur.next = nil end
end

---------------------------------------------------------------- Fish Catch
local function dropThing()
    for _, t in ipairs(G.drops) do
        if not t:IsShown() then
            local r = math.random()
            t.what = r < 0.2 and "boot" or r < 0.3 and "gold" or "fish"
            if t.what == "boot" then Art.Icon(t, "boot") else Art.Item(t, 1) end
            if t.what == "gold" then t:SetVertexColor(1, 0.85, 0.3, 1) else t:SetVertexColor(1, 1, 1, 1) end
            t.x = 24 + rand() * (W() - 48)
            t.y = H() + 10
            t.vy = 70 + rand() * 40 + cur.t * 2
            t.spin = rand() * 6
            t:SetSize(30, 30)
            t:Show()
            return
        end
    end
end

local function fishMove(dir)
    local a = S().actor
    cur.target = ns.Clamp((cur.target or a.x) + dir * W() * 0.2, W() * 0.12, W() * 0.88)
    a:WalkTo(cur.target)
end

local function updateFish(dt)
    cur.left = cur.left - dt
    cur.spawn = cur.spawn - dt
    if cur.spawn <= 0 and cur.left > 1 then cur.spawn = 0.55 + rand() * 0.4; dropThing() end
    local a = S().actor
    local mouth = Screens.GROUND + Screens.PET_SIZE * 0.45 * a.scale
    for _, t in ipairs(G.drops) do
        if t:IsShown() then
            t.y = t.y - t.vy * dt
            t:ClearAllPoints()
            t:SetPoint("CENTER", G.f, "BOTTOMLEFT", t.x + math.sin(cur.t * 3 + t.spin) * 4, t.y)
            if t.y <= mouth and t.y > mouth - 30 and math.abs(t.x - a.x) < 34 then
                t:Hide()
                if t.what == "boot" then
                    cur.score = math.max(0, cur.score - 2)
                    a:SetPose("surprised")
                    S().tw:Add(0.5, function() end, function() if cur then a:SetPose("idle") end end)
                    ns.Sound("nope")
                else
                    cur.score = cur.score + (t.what == "gold" and 3 or 1)
                    a:SetPose("happy")
                    S().tw:Add(0.3, function() end, function() if cur then a:SetPose("idle") end end)
                    S().fx:Burst("drop", t.x, t.y, 5, {speed = 50, size = 8, life = 0.5, gravity = 120, color = {0.7, 0.9, 1}})
                    ns.Sound("chomp")
                end
            elseif t.y < -20 then
                t:Hide()
            end
        end
    end
    show("Fish Catch", string.format("Caught %d of 10   %ds left", cur.score, math.max(0, math.ceil(cur.left))))
    if cur.left <= 0 then finish(cur.score >= 10, "You caught " .. cur.score .. " fish.") end
end

---------------------------------------------------------------- Mrgl Song
local function songPlay()
    cur.song[#cur.song + 1] = rand(1, 3)
    if #cur.song == 1 then cur.song[2] = rand(1, 3) end
    cur.input, cur.step, cur.playT = 0, 0, -0.6
    cur.listening = false
    show("Mrgl Song", "Listen... (" .. #cur.song .. " notes)")
end

local function lightPearl(i)
    G.pearls[i].lit = 0.4
    ns.Sound("song" .. i)
end

local function songPress(i)
    if not cur.listening or not i then return end
    lightPearl(i)
    cur.input = cur.input + 1
    local a = S().actor
    if cur.song[cur.input] ~= i then
        local reached = #cur.song - 1
        cur.listening = false
        a:SetPose("surprised")
        cur.endT = 1
        cur.result = {reached >= 5, "You remembered " .. reached .. " notes."}
        ns.Sound("nope")
        return
    end
    if cur.input == #cur.song then
        cur.listening = false
        if #cur.song >= 5 then
            cur.endT = 0.8
            cur.result = {true, "You sang all " .. #cur.song .. " notes!"}
        else
            a:Do("dance", {dur = 0.7})
            cur.nextT = 1
        end
    end
end

local function updateSong(dt)
    for _, b in ipairs(G.pearls) do
        b.lit = math.max(0, b.lit - dt)
        b.glow:SetAlpha(b.lit > 0 and 0.9 or 0)
        local s = 54 * (1 + (b.lit > 0 and 0.12 or 0))
        b:SetSize(s, s)
    end
    if cur.endT then
        cur.endT = cur.endT - dt
        if cur.endT <= 0 then finish(cur.result[1], cur.result[2]) end
        return
    end
    if cur.nextT then
        cur.nextT = cur.nextT - dt
        if cur.nextT <= 0 then cur.nextT = nil; songPlay() end
        return
    end
    if not cur.listening then
        cur.playT = cur.playT + dt
        local idx = math.floor(cur.playT / 0.6) + 1
        if cur.playT >= 0 and idx > cur.step and idx <= #cur.song then
            cur.step = idx
            lightPearl(cur.song[idx])
        elseif cur.playT >= #cur.song * 0.6 then
            cur.listening = true
            show("Mrgl Song", "Your turn! Click the pearls in order.")
        end
    end
end

---------------------------------------------------------------- Net Haul (with a friend)
Games.HAUL_TARGET, Games.HAUL_TIME = 30, 30
local function spawnFish()
    for _, b in ipairs(G.fishes) do
        if not b:IsShown() then
            b.gold = rand() < 0.12
            b.dir = rand() < 0.5 and 1 or -1
            b.x = b.dir > 0 and -20 or W() + 20
            b.y = Screens.GROUND + 30 + rand() * (H() - Screens.GROUND - 100)
            b.vx = (55 + rand() * 45 + cur.t * 1.2) * b.dir
            b.phase = rand() * 6
            Art.Item2(b.tex, b.gold and "goldfish" or "fish")
            local l, r = b.dir > 0 and 0 or 1, b.dir > 0 and 1 or 0
            local col, row = (b.gold and 13 or 12) % 4, math.floor((b.gold and 13 or 12) / 4)
            if b.dir < 0 then b.tex:SetTexCoord((col + 1) / 4, col / 4, row / 4, (row + 1) / 4) end
            b:SetSize(34, 34)
            b:Show()
            return
        end
    end
end

function Games.Scoop(b)
    if not cur or cur.key ~= "haul" or not b:IsShown() then return end
    b:Hide()
    cur.score = cur.score + (b.gold and 3 or 1)
    S().fx:Burst("drop", b.x, b.y, 6, {speed = 60, size = 8, life = 0.5, gravity = 80, color = {0.7, 0.9, 1}})
    ns.Sound("pop")
    local a = S().actor
    if a.mode ~= "hop" then a:SetPose("happy"); a:Do("hop", {hops = 1, done = function() a:SetPose("idle") end}) end
end

function Games.PartnerScore(from, id, score)
    if not cur or cur.key ~= "haul" or cur.partner ~= from or cur.id ~= id then return end
    cur.theirs = math.max(cur.theirs or 0, score or 0)
end

local function updateHaul(dt)
    cur.left = cur.left - dt
    cur.spawn = cur.spawn - dt
    if cur.spawn <= 0 and cur.left > 0.5 then cur.spawn = 0.4 + rand() * 0.4; spawnFish() end
    for _, b in ipairs(G.fishes) do
        if b:IsShown() then
            b.x = b.x + b.vx * dt
            local y = b.y + math.sin(cur.t * 3 + b.phase) * 6
            b:ClearAllPoints()
            b:SetPoint("CENTER", G.f, "BOTTOMLEFT", b.x, y)
            if b.x < -30 or b.x > W() + 30 then b:Hide() end
        end
    end
    cur.sendT = (cur.sendT or 0) - dt
    if cur.sendT <= 0 then
        cur.sendT = 1
        ns.Net.HaulScore(cur.partner, cur.id, cur.score)
    end
    local total = cur.score + (cur.theirs or 0)
    show("Net Haul with " .. cur.partner, string.format("You %d + %s %d = %d of %d   %ds",
        cur.score, cur.partner, cur.theirs or 0, total, Games.HAUL_TARGET, math.max(0, math.ceil(cur.left))))
    if cur.left <= 0 then
        ns.Net.HaulScore(cur.partner, cur.id, cur.score)
        finish(total >= Games.HAUL_TARGET, "Together you caught " .. total .. " fish.")
    end
end

---------------------------------------------------------------- driver
function Games.Start(key, opts)
    if key == "haul" and not ns.Device.frame:IsShown() then ns.Device.Show() end
    if not G.f then build() end
    local p = ns.db.pet
    if not Sim.CanPlay(p) then return end
    if S().game then Games.Stop() end
    Screens.HideOverlay()
    cur = {key = key, round = 0, results = {}, t = 0, score = 0}
    if opts then cur.partner, cur.id = opts.partner, opts.id end
    S().game = cur
    G.f:Show()
    G.big:Hide(); G.pearl:Hide()
    G.left:Hide(); G.right:Hide()
    for _, t in ipairs(G.drops) do t:Hide() end
    for _, b in ipairs(G.pearls) do b:Hide() end
    local a = S().actor
    a:WalkTo(W() / 2)
    a:Do("idle")
    a.x = a.x
    if key == "which" then
        G.left.label:SetText("< Left"); G.right.label:SetText("Right >")
        whichRound()
    elseif key == "pearl" then
        G.left.label:SetText("Higher"); G.right.label:SetText("Lower")
        pearlRound()
    elseif key == "fish" then
        G.left.label:SetText("< Left"); G.right.label:SetText("Right >")
        G.left:Show(); G.right:Show()
        cur.spawn, cur.left, cur.target = 0.5, 25, W() / 2
        show("Fish Catch", "Catch 10! Gold fish count 3, boots take 2.")
    elseif key == "haul" then
        cur.spawn, cur.left, cur.theirs = 0, Games.HAUL_TIME, 0
        show("Net Haul", "Scoop the fish together!")
    elseif key == "song" then
        for _, b in ipairs(G.pearls) do b:Show() end
        cur.song = {}
        songPlay()
    else
        cur.spawn, cur.left = 0, 20
        show("Bubble Pop", "Pop 12! Gold bubbles count 3.")
    end
    paintDots()
    ns.Sound("start")
end

function Games.Stop()
    if not cur then return end
    cur = nil
    S().game = nil
    for _, b in ipairs(G.fishes or {}) do b:Hide() end
    for _, b in ipairs(G.bubbles) do b:Hide() end
    for _, t in ipairs(G.drops) do t:Hide() end
    G.f:Hide()
    S().actor:SetPose("idle")
end

function Games.Button(letter)
    if not cur then return end
    if cur.key == "song" then songPress(({A = 1, B = 2, C = 3})[letter]) return end
    if letter == "C" then Games.Stop() return end
    if cur.key == "fish" then fishMove(letter == "A" and -1 or 1) return end
    if cur.key == "which" then whichPick(letter == "A" and -1 or 1)
    elseif cur.key == "pearl" then pearlPick(letter == "A") end
end

function Games.Update(dt)
    if not cur then return end
    cur.t = cur.t + dt
    if cur.key == "fish" then updateFish(dt) return end
    if cur.key == "song" then updateSong(dt) return end
    if cur.key == "haul" then updateHaul(dt) return end
    local a = S().actor
    if cur.key == "bubbles" then
        cur.left = cur.left - dt
        cur.spawn = cur.spawn - dt
        if cur.spawn <= 0 and cur.left > 0.5 then cur.spawn = 0.45 + rand() * 0.35; spawnBubble() end
        for _, b in ipairs(G.bubbles) do
            if b:IsShown() then
                b.y = b.y + b.vy * dt
                local x = b.x + math.sin(cur.t * 2.5 + b.phase) * 8
                b:ClearAllPoints()
                b:SetPoint("CENTER", G.f, "BOTTOMLEFT", x, b.y)
                if b.y > H() + 20 then b:Hide() end
            end
        end
        show("Bubble Pop", string.format("Popped %d of 12   %ds left", cur.score, math.max(0, math.ceil(cur.left))))
        if cur.left <= 0 then
            finish(cur.score >= 12, "You popped " .. cur.score .. " bubbles.")
        end
        return
    end
    if cur.wait then
        cur.wait = cur.wait - dt
        if cur.wait <= 0 then
            cur.wait = nil
            if cur.round >= 5 then
                local n = wins()
                finish(n >= 3, n .. " of 5 right.")
            elseif cur.key == "which" then whichRound()
            else pearlRound() end
        end
    end
end
