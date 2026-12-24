-- Project X: the window, the map between fights, rewards, help and the end.
local ADDON, ns = ...
local W, E, D, F = ns.W, ns.Engine, ns.Data, ns.Fight
local M = {}
ns.Screens = M

local STOPS = {{309, 420}, {509, 690}, {735, 796}, {930, 700}, {1285, 190}} -- on the map painting
local HOURS = {8, 6, 4, 2, 0}

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
function M.Create()
    if M.window then return end
    local w = CreateFrame("Frame", "ProjectXFrame", UIParent)
    w:SetSize(W.WIDTH, W.HEIGHT)
    w:SetPoint("CENTER")
    w:SetScale(ns.db.settings.scale)
    w:SetFrameStrata("HIGH")
    w:SetMovable(true)
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    w:SetClipsChildren(false)
    M.window = w
    tinsert(UISpecialFrames, "ProjectXFrame") -- Escape closes it
    W.Solid(w, -8, -8, W.WIDTH + 16, W.HEIGHT + 16, 0.14, 0.08, 0.06, 1, "BACKGROUND")
    W.Solid(w, -5, -5, W.WIDTH + 10, W.HEIGHT + 10, 0.86, 0.64, 0.32, 1, "BORDER")
    W.Solid(w, -2, -2, W.WIDTH + 4, W.HEIGHT + 4, 0.1, 0.06, 0.09, 1, "ARTWORK")
    local stage = W.Frame(w, 0, 0, W.WIDTH, W.HEIGHT, 3)
    stage:SetClipsChildren(true)
    M.stage = stage

    F.Create(stage)
    F.AddHeroClicks()
    M.CreateMap(stage)
    M.CreateReward(stage)
    M.CreateHelp(stage)

    local drag = W.Frame(stage, 210, 0, 1130, 18, 90)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    drag:SetScript("OnDragStart", function() w:StartMoving() end)
    drag:SetScript("OnDragStop", function() w:StopMovingOrSizing() end)

    local bar = W.Frame(stage, 1344, 6, 190, 46, 91)
    local function small(label, x, tip, fn)
        local b = W.Button(bar, label, x, 0, 44, 44, fn, true)
        b.enter = function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            GameTooltip:AddLine(tip)
            GameTooltip:Show()
        end
        b.leave = function() GameTooltip:Hide() end
        return b
    end
    local s = ns.db.settings
    M.speedB = small("", 0, "Animation speed", function(b)
        s.speed = s.speed == 1 and 1.6 or s.speed == 1.6 and 2.5 or 1
        M.Labels()
    end)
    M.soundB = small("", 47, "Sound on or off", function() s.sound = not s.sound; M.Labels() end)
    small("?", 94, "How to play", function() M.help:SetShown(not M.help:IsShown()) end)
    small("X", 141, "Close. Your run is saved.", function() M.Toggle() end)
    M.Labels()

    w:SetScript("OnUpdate", function(_, dt)
        dt = math.min(dt, 0.1)
        F.Update(dt)
        M.Update(dt)
    end)
    w:Hide()
end

function M.Labels()
    local s = ns.db.settings
    M.speedB:Label(s.speed == 1 and "1x" or s.speed == 1.6 and "2x" or "3x")
    M.soundB:Label(s.sound and "|cffffd070S|r" or "|cff777777S|r")
end

function M.Toggle()
    M.Create()
    if M.window:IsShown() then M.window:Hide(); GameTooltip:Hide(); return end
    M.window:Show()
    ns.Sound("open")
    M.Refresh()
    if not ns.db.helped then ns.db.helped = true; M.help:Show() end
end

-- Shows whatever the saved run is in the middle of.
function M.Refresh()
    local run = ns.db.run
    M.map:Hide(); M.reward:Hide()
    if run and run.state == "fight" and run.b then
        if F.b ~= run.b then F.Open(run.b, D.PATH[run.step].name, D.PATH[run.step].boss) end
        F.frame:Show()
        return
    end
    F.Close()
    if run and run.state == "reward" then M.ShowReward() else M.ShowMap() end
end

---------------------------------------------------------------------------
-- The map
---------------------------------------------------------------------------
function M.CreateMap(stage)
    local m = W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 5)
    M.map = m
    W.Tex(m, "map_day", 0, 0, W.WIDTH, W.HEIGHT, "BACKGROUND")
    m.night = W.Tex(m, "map_night", 0, 0, W.WIDTH, W.HEIGHT, "BORDER")
    local top = W.Tex(m, "fade", 0, 0, W.WIDTH, 170, "ARTWORK")
    top:SetVertexColor(0.05, 0.03, 0.08)
    local low = W.Tex(m, "fade", 0, 700, W.WIDTH, 324, "ARTWORK")
    low:SetTexCoord(0, 1, 1, 0)
    low:SetVertexColor(0.05, 0.03, 0.08)
    m.title = W.Text(m, 44, W.GOLD, 24, 14, 800, 54, "LEFT")
    m.sub = W.Text(m, 21, W.CREAM, 26, 66, 900, 30, "LEFT")
    m.nodes = {}
    -- a dotted trail between the stops
    m.dots = {}
    for i = 1, #STOPS - 1 do
        local a, b = STOPS[i], STOPS[i + 1]
        local n = math.floor(math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) / 30)
        for k = 2, n - 2 do
            local t = W.Tex(m, "glow", 0, 0, 22, 22, "ARTWORK")
            W.Center(t, m, a[1] + (b[1] - a[1]) * k / n, a[2] + (b[2] - a[2]) * k / n + math.sin(k / n * math.pi) * 24)
            m.dots[#m.dots + 1] = {t = t, leg = i}
        end
    end
    for i, p in ipairs(STOPS) do
        local n = W.Frame(m, p[1] - 130, p[2] - 50, 260, 130, 8)
        n.glow = W.Tex(n, "glow", 30, -50, 200, 200, "BACKGROUND", true)
        n.glow:SetVertexColor(1, 0.7, 0.3)
        n.coin = W.Tex(n, "logo", 90, 10, 80, 80, "ARTWORK")
        n.name = W.Text(n, 20, W.CREAM, 0, 92, 260, 26)
        m.nodes[i] = n
    end
    m.party = {}
    for i, id in ipairs(D.PARTY) do
        local p = W.Frame(m, 40 + (i - 1) * 300, 884, 280, 120, 9)
        W.Tex(p, "panel", 0, 0, 280, 120, "BACKGROUND")
        W.Tex(p, "face_" .. id, 10, 14, 92, 92, "ARTWORK")
        W.Text(p, 22, W.GOLD, 112, 12, 160, 28, "LEFT"):SetText(D.HEROES[id].name)
        p.hp = W.Bar(p, 114, 46, 148, 20, {0.46, 0.7, 0.28})
        p.deck = W.Text(p, 16, W.CREAM, 112, 76, 160, 24, "LEFT", "")
        m.party[i] = p
    end
    m.go = W.Button(m, "", 1210, 912, 290, 74, function() M.Go() end)
    m.go:SetFrameLevel(12)
    m.quit = W.Button(m, "New run", 1010, 928, 170, 50, function(b)
        if not m.sure then m.sure = true; b:Label("Give up run?"); return end
        ns.db.run = nil
        M.ShowMap()
    end)
    m.quit:SetFrameLevel(12)
    -- the end of a run
    local r = W.Frame(m, 468, 230, 600, 420, 20)
    W.Tex(r, "panel_big", 0, 0, 600, 420, "BACKGROUND")
    r.title = W.Text(r, 40, W.GOLD, 20, 26, 560, 54)
    r.body = W.Text(r, 21, W.CREAM, 50, 92, 500, 200, "CENTER", "")
    r.again = W.Button(r, "New run", 70, 320, 220, 60, function() ns.db.run = nil; M.ShowMap() end)
    r.copy = W.Button(r, "Playtest report", 310, 320, 220, 60, function() M.Report() end)
    m.result = r
    m:Hide()
end

function M.ShowMap()
    local m = M.map
    local run = ns.db.run
    local ended = run and (run.state == "won" or run.state == "lost")
    m.want = run and (run.step - 1) / (#D.PATH - 1) or 0
    if run and run.state == "won" then m.want = 0 end -- dawn
    if not m.now then m.now = m.want end
    m.night:SetAlpha(m.now)
    m.title:SetText(run and "Candlewick Fen" or "Project X")
    m.sub:SetText(ended and "" or run and (HOURS[run.step] > 0 and HOURS[run.step] .. " hours of light left" or "Night has fallen")
        or "Three heroes, one lantern, five fights before dark")
    for i, n in ipairs(m.nodes) do
        local st = not run and i == 1 and "next" or run and (i < run.step or run.state == "won") and "done" or run and i == run.step and "next" or "later"
        n.state = st
        n.name:SetText(D.PATH[i].name)
        n.name:SetTextColor(unpack(st == "next" and W.GOLD or st == "done" and W.DIM or W.CREAM))
        n.coin:SetVertexColor(unpack(st == "done" and {0.45, 0.45, 0.5} or {1, 1, 1}))
        n.coin:SetTexture(ns.PATH .. (D.PATH[i].boss and "face_regent" or "logo"))
        n.glow:SetShown(st == "next" and not ended)
    end
    for _, d in ipairs(m.dots) do
        local walked = run and d.leg < run.step
        d.t:SetVertexColor(1, walked and 0.8 or 0.95, walked and 0.35 or 0.85, walked and 1 or 0.7)
    end
    for i, p in ipairs(m.party) do
        local id = D.PARTY[i]
        local h = run and run.heroes[i] or {hp = D.HEROES[id].hp, max = D.HEROES[id].hp, deck = D.HEROES[id].deck}
        p.hp:Set(h.hp / h.max, h.hp .. " / " .. h.max, true)
        p.deck:SetText(#h.deck .. " cards")
        p:SetShown(not ended)
    end
    m.go:Label(not run and "Set out" or "Fight")
    m.go:SetShown(not ended)
    m.sure = nil
    m.quit:Label("New run")
    m.quit:SetShown(run ~= nil and not ended)
    m.result:SetShown(ended and true or false)
    if ended then
        local r = m.result
        local won = run.state == "won"
        r.title:SetText(won and "Dawn breaks" or "The lantern goes dark")
        r.title:SetTextColor(unpack(won and W.GOLD or W.RED))
        r.body:SetText((won and "The Moth Regent has fallen, and the fen sees morning again."
            or "Your party fell at " .. D.PATH[run.step].name .. ".")
            .. "\n\nFights won: " .. (won and #D.PATH or run.step - 1) .. " of " .. #D.PATH
            .. "\nBeats fought: " .. run.beats .. "\nSpells broken: " .. run.broken
            .. "\n\nRuns: " .. ns.db.stats.runs .. "   Wins: " .. ns.db.stats.wins)
    end
    m:Show()
end

function M.Go()
    local run = ns.db.run
    if not run then
        run = E.NewRun(math.floor((time() * 97 + GetTime() * 1000) % 2147483646))
        run.used = {}
        ns.db.run = run
        ns.Log("run", run.rng)
    end
    if run.state ~= "map" then return end
    M.map:Hide()
    local b = E.StartFight(run)
    F.Open(b, D.PATH[run.step].name, D.PATH[run.step].boss)
end

-- Called by the fight screen once the last event has played.
function M.FightDone()
    local run = ns.db.run
    local b = run.b
    local hp = {}
    for i, h in ipairs(b.h) do hp[i] = h.hp end
    local foes = {}
    for i, e in ipairs(b.e) do foes[i] = e.id end
    ns.Log("fight " .. run.step, b.over, table.concat(foes, "+"), b.now .. " beats", "broken " .. b.broken, "hp " .. table.concat(hp, "/"))
    E.EndFight(run)
    if run.state == "won" or run.state == "lost" then
        local s = ns.db.stats
        s.runs = s.runs + 1
        if run.state == "won" then s.wins = s.wins + 1 end
        s.best = math.max(s.best, run.state == "won" and #D.PATH or run.step - 1)
        local t = {}
        for id, n in pairs(run.used or {}) do t[#t + 1] = id .. " " .. n end
        table.sort(t)
        ns.Log("run " .. run.state, "stop " .. run.step, run.beats .. " beats", "cards: " .. table.concat(t, ", "))
    end
    M.Refresh()
end

---------------------------------------------------------------------------
-- A new card for each hero
---------------------------------------------------------------------------
function M.CreateReward(stage)
    local r = W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 5)
    M.reward = r
    W.Tex(r, "stage", 0, 0, W.WIDTH, W.HEIGHT, "BACKGROUND"):SetVertexColor(0.42, 0.36, 0.5)
    r.title = W.Text(r, 42, W.GOLD, 268, 60, 1000, 56)
    r.sub = W.Text(r, 21, W.CREAM, 268, 118, 1000, 30)
    r.glow = W.Tex(r, "glow", 60, 330, 520, 560, "BORDER", true)
    r.glow:SetVertexColor(1, 0.7, 0.3, 0.6)
    r.fig = W.Figure(W.Frame(r, 0, 0, W.WIDTH, W.HEIGHT, 7))
    r.name = W.Text(r, 30, W.GOLD, 120, 850, 400, 40)
    r.cards = {}
    for k = 1, 3 do
        local c = W.Card(r)
        c:SetPoint("TOPLEFT", r, "TOPLEFT", 590 + (k - 1) * 285, -390)
        c:SetFrameLevel(12)
        c:SetScript("OnEnter", function(self) self.glow:Show() end)
        c:SetScript("OnLeave", function(self) self.glow:Hide() end)
        c:SetScript("OnClick", function() M.Pick(k) end)
        r.cards[k] = c
    end
    r.skip = W.Button(r, "Skip", 885, 720, 180, 54, function() M.Pick(0) end)
    r.skip:SetFrameLevel(12)
    r.deck = W.Text(r, 17, W.DIM, 590, 800, 810, 90, "CENTER", "")
    r:Hide()
end

local function turn(run) for i = 1, #D.PARTY do if not run.picked[i] then return i end end end

function M.ShowReward()
    local r, run = M.reward, ns.db.run
    local i = turn(run)
    local id = D.PARTY[i]
    r.title:SetText("Learn a new card")
    r.sub:SetText("The party rested at the wagon and healed a little.")
    r.name:SetText(D.HEROES[id].name)
    r.fig:Set(id, 320, 830, 1)
    r.fig:Show(true)
    for k, c in ipairs(r.cards) do c:Set(run.rewards[i][k]); c.glow:Hide() end
    local count, list = {}, {}
    for _, x in ipairs(run.heroes[i].deck) do
        if not count[x] then list[#list + 1] = x end
        count[x] = (count[x] or 0) + 1
    end
    for k, x in ipairs(list) do list[k] = D.CARDS[x].name .. (count[x] > 1 and " x" .. count[x] or "") end
    r.deck:SetText("In " .. D.HEROES[id].name .. "'s deck: " .. table.concat(list, ", "))
    r:Show()
end

function M.Pick(k)
    local run = ns.db.run
    if run.state ~= "reward" then return end
    local i = turn(run)
    ns.Log("pick", k > 0 and run.rewards[i][k] or "skip", "from " .. table.concat(run.rewards[i], ", "))
    ns.Sound("pick")
    E.PickReward(run, i, k)
    M.Refresh()
end

---------------------------------------------------------------------------
-- Help and the playtest report
---------------------------------------------------------------------------
local TIPS = {
    {"rail", "Cards cost time", "The number on a card is how many beats that hero waits before acting again. Whoever is first on the timeline acts next."},
    {"face_fogjaw", "You see every spell coming", "Red bars show when a monster's spell lands, who it will hit and for how much."},
    {"star", "Break it first", "Deal the Break number in damage before the spell lands and it fails. Pushing it back buys you time."},
    {"threat", "Mind the threat", "Most spells hit the hero with this mark. Brakka wants it. Ilvane and Zefti have ways to lose it."},
    {"ward", "Wards fade", "A ward soaks up damage, but it only lasts 6 beats. Blocked damage fills Brakka's lantern with Light."},
}
function M.CreateHelp(stage)
    local h = W.Frame(stage, 338, 160, 860, 700, 95)
    h:EnableMouse(true)
    M.help = h
    W.Tex(h, "panel_big", 0, 0, 860, 700, "BACKGROUND")
    W.Text(h, 36, W.GOLD, 30, 26, 800, 48):SetText("How to fight")
    for i, t in ipairs(TIPS) do
        local y = 92 + (i - 1) * 92
        if t[1] == "rail" then W.Tex(h, "cost", 48, y + 4, 62, 62, "ARTWORK"); local n = W.Text(h, 30, {0.2, 0.09, 0.03}, 48, y + 3, 62, 62, "CENTER", ""); n:SetText("2"); n:SetShadowColor(0, 0, 0, 0)
        else
            local x = W.Tex(h, t[1], 46, y + 2, 66, 66, "ARTWORK")
            if t[1] == "star" then x:SetVertexColor(1, 0.8, 0.35) end
        end
        W.Text(h, 22, W.GOLD, 138, y, 680, 28, "LEFT"):SetText(t[2])
        W.Text(h, 18, W.CREAM, 138, y + 28, 680, 50, "LEFT", ""):SetText(t[3])
    end
    local tip = W.Text(h, 17, W.DIM, 60, 556, 740, 46, "CENTER", "")
    tip:SetText("Click a monster to aim at it, then click a card. Point at a card to see exactly what happens before your next choice.")
    W.Button(h, "Got it", 330, 616, 200, 56, function() h:Hide() end)
    h:Hide()
end

function M.Report()
    if not M.report then
        local p = W.Frame(M.stage, 338, 200, 860, 600, 97)
        p:EnableMouse(true)
        W.Tex(p, "panel_big", 0, 0, 860, 600, "BACKGROUND")
        W.Text(p, 30, W.GOLD, 30, 22, 800, 40):SetText("Playtest report")
        W.Text(p, 18, W.CREAM, 30, 64, 800, 26, "CENTER", ""):SetText("Press Ctrl+C to copy it, then send it to Tsuda.")
        local box = CreateFrame("EditBox", nil, p)
        box:SetSize(790, 390)
        box:SetPoint("TOPLEFT", p, "TOPLEFT", 36, -104)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFont(STANDARD_TEXT_FONT, 14, "")
        box:SetClipsChildren(true)
        box:SetScript("OnEscapePressed", function() p:Hide() end)
        p.box = box
        W.Button(p, "Close", 330, 516, 200, 56, function() p:Hide() end)
        M.report = p
    end
    local log, t = ns.db.log, {"Project X " .. ns.VERSION}
    for i = math.max(1, #log - 24), #log do t[#t + 1] = log[i] end
    M.report:Show()
    M.report.box:SetText(table.concat(t, "\n"))
    M.report.box:SetFocus()
    M.report.box:HighlightText()
end

---------------------------------------------------------------------------
function M.Update(dt)
    M.clock = (M.clock or 0) + dt
    if M.map:IsShown() then
        local m = M.map
        if m.now ~= m.want then
            m.now = m.now + ns.Clamp(m.want - m.now, -dt * 0.35, dt * 0.35)
            m.night:SetAlpha(m.now)
        end
        for i, n in ipairs(m.nodes) do
            if n.state == "next" then n.glow:SetAlpha(0.65 + 0.35 * math.sin(M.clock * 3)) end
        end
    elseif M.reward:IsShown() then
        M.reward.fig:Tick(dt)
        M.reward.glow:SetAlpha(0.45 + 0.08 * math.sin(M.clock * 4))
    end
end
