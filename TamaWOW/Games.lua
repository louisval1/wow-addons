-- TamaWOW: mini-games. Each one plays on the screen with the pet, ends with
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
}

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
        d:SetPoint("TOP", f, "TOP", (i - 3) * 14, -58)
        G.dots[i] = d
    end
    G.left = Screens.Pill(f, 96)
    G.left:SetPoint("LEFT", f, "LEFT", 14, 10)
    G.left:SetScript("OnClick", function() Games.Button("A") end)
    G.right = Screens.Pill(f, 96)
    G.right:SetPoint("RIGHT", f, "RIGHT", -14, 10)
    G.right:SetScript("OnClick", function() Games.Button("B") end)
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
        d:SetShown(cur.key ~= "bubbles")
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
    G.f:Hide()
    Sim.Played(p, won)
    local shells = won and 8 or 2
    ns.db.shells = ns.db.shells + shells
    ns.db.stats.gamesPlayed = ns.db.stats.gamesPlayed + 1
    if won then ns.db.stats.gamesWon = ns.db.stats.gamesWon + 1 end
    local a = S().actor
    if won then Screens.Cheer(3); ns.Sound("win") else a:SetPose("sad"); ns.Sound("lose") end
    Screens.Card(won and "You win!" or "So close!",
        line .. "\n" .. (won and "+1 happy, " or "") .. "-1 oz, +" .. shells .. " shells",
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

---------------------------------------------------------------- driver
function Games.Start(key)
    if not G.f then build() end
    local p = ns.db.pet
    if not Sim.CanPlay(p) then return end
    cur = {key = key, round = 0, results = {}, t = 0, score = 0}
    S().game = cur
    G.f:Show()
    G.big:Hide(); G.pearl:Hide()
    G.left:Hide(); G.right:Hide()
    local a = S().actor
    a:WalkTo(W() / 2)
    a:Do("idle")
    a.x = a.x
    if key == "which" then
        G.left.label:SetText("< Left (A)"); G.right.label:SetText("Right (B) >")
        whichRound()
    elseif key == "pearl" then
        G.left.label:SetText("Higher (A)"); G.right.label:SetText("Lower (B)")
        pearlRound()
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
    for _, b in ipairs(G.bubbles) do b:Hide() end
    G.f:Hide()
    S().actor:SetPose("idle")
end

function Games.Button(letter)
    if not cur then return end
    if letter == "C" then Games.Stop() return end
    if cur.key == "which" then whichPick(letter == "A" and -1 or 1)
    elseif cur.key == "pearl" then pearlPick(letter == "A") end
end

function Games.Update(dt)
    if not cur then return end
    cur.t = cur.t + dt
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
