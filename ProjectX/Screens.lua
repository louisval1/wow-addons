-- Project X: the window and everything between fights: choosing a hero, the
-- road, loot, the hero and gear page, the merchant, help and the end.
local ADDON, ns = ...
local W, E, D, F = ns.W, ns.Engine, ns.Data, ns.Fight
local M = {}
ns.Screens = M

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
-- The size the player chose, or nearly the full height of the screen.
function M.FitWindow()
    local most = math.min(UIParent:GetWidth() / W.WIDTH, UIParent:GetHeight() / W.HEIGHT)
    M.window:SetScale(math.min(ns.db.settings.scale or most * 0.9, most * 0.98))
end

-- Where the window was left, in the screen's own units.
function M.Place(w)
    local at = ns.db.settings.at
    w:ClearAllPoints()
    if at then local k = w:GetScale(); w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at[1] / k, at[2] / k) else w:SetPoint("CENTER") end
end
local function remember(w)
    local k = w:GetScale()
    if w:GetLeft() then ns.db.settings.at = {w:GetLeft() * k, w:GetTop() * k} end
end
-- Drag the corner to resize; the top left corner stays where it is.
local function grip(w, stage)
    local g = W.Frame(stage, W.WIDTH - 34, W.HEIGHT - 34, 34, 34, 92)
    g:EnableMouse(true)
    for i = 1, 3 do
        for k = 1, i do W.Solid(g, 34 - k * 9, 34 - (4 - i) * 9, 5, 5, 1, 1, 1, 0.75, "OVERLAY") end
    end
    local function drag()
        local x = GetCursorPosition() / UIParent:GetEffectiveScale()
        ns.db.settings.scale = ns.Clamp((x - g.left) / W.WIDTH, 0.35, 1.6)
        M.FitWindow()
        local s = w:GetScale()
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", g.left / s, g.top / s)
    end
    local function stop() g:SetScript("OnUpdate", nil) end
    g:SetScript("OnMouseDown", function()
        local s = w:GetScale()
        g.left, g.top = w:GetLeft() * s, w:GetTop() * s
        g:SetScript("OnUpdate", drag)
    end)
    g:SetScript("OnMouseUp", function() stop(); remember(w) end)
    g:SetScript("OnHide", stop)
    g:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Drag to change the window size")
        GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function M.Create()
    if M.window then return end
    local w = CreateFrame("Frame", "ProjectXFrame", UIParent)
    w:SetSize(W.WIDTH, W.HEIGHT)
    w:SetFrameStrata("HIGH")
    w:SetMovable(true)
    w:SetClampedToScreen(true)
    w:EnableMouse(true)
    w:SetClipsChildren(false)
    M.window = w
    M.FitWindow()
    M.Place(w)
    tinsert(UISpecialFrames, "ProjectXFrame") -- Escape closes it
    W.Solid(w, -8, -8, W.WIDTH + 16, W.HEIGHT + 16, 0.06, 0.05, 0.05, 1, "BACKGROUND")
    W.Solid(w, -5, -5, W.WIDTH + 10, W.HEIGHT + 10, 0.6, 0.48, 0.28, 1, "BORDER")
    W.Solid(w, -2, -2, W.WIDTH + 4, W.HEIGHT + 4, 0.06, 0.05, 0.05, 1, "ARTWORK")
    local stage = W.Frame(w, 0, 0, W.WIDTH, W.HEIGHT, 3)
    stage:SetClipsChildren(true)
    M.stage = stage

    F.Create(stage)
    M.CreateHeroes(stage)
    M.CreateRoad(stage)
    M.CreateLoot(stage)
    M.CreateCamp(stage)
    M.CreateShop(stage)
    M.CreateEvent(stage)
    M.CreateEnd(stage)
    M.CreateHelp(stage)
    M.CreateBoxes(stage)
    M.CreateMenu(stage)
    w:SetScript("OnKeyDown", M.Key)
    w:EnableKeyboard(false) -- when first opened in combat it has to start without
    M.Keys(true)

    local drag = W.Frame(stage, 210, 0, 1030, 18, 90)
    drag:EnableMouse(true)
    drag:RegisterForDrag("LeftButton")
    local held = W.Solid(drag, 0, 0, 1030, 8, 0.9, 0.75, 0.4, 0.5); held:Hide()
    drag:SetScript("OnEnter", function(self)
        held:Show()
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR"); GameTooltip:AddLine("Drag to move the window"); GameTooltip:Show()
    end)
    drag:SetScript("OnLeave", function() held:Hide(); GameTooltip:Hide() end)
    drag:SetScript("OnDragStart", function() w:StartMoving() end)
    drag:SetScript("OnDragStop", function() w:StopMovingOrSizing(); remember(w) end)

    grip(w, stage)

    local bar = W.Frame(stage, 1250, 6, 284, 46, 98)
    -- a symbol; pointing at it tells its name, how it is set and what a click does
    local function small(sign, x, tip, fn)
        local b = W.Button(bar, "", x, 0, 44, 44, fn, true)
        b.sign = W.Tex(b, "signs", 4, 4, 36, 36, "ARTWORK")
        W.SetSign(b.sign, sign)
        b.enter = function(self)
            local name, more = tip()
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
            GameTooltip:AddLine(name)
            GameTooltip:AddLine(more, 1, 1, 1, true)
            GameTooltip:Show()
        end
        b.leave = function() GameTooltip:Hide() end
        return b
    end
    local s = ns.db.settings
    M.menuB = small("menu", 0, function() return "Menu", "Restart, choose another hero, or close the game." end, function() M.ShowMenu(not M.menu:IsShown()) end)
    M.speedB = small("speed1", 47, function() return "Fight speed: " .. s.speed .. "x", "Click for " .. s.speed % 3 + 1 .. "x." end, function(b)
        s.speed = s.speed % 3 + 1
        M.Labels(); b:enter()
    end)
    M.soundB = small("sound", 94, function() return "Sound: " .. (s.sound and "on" or "off"), "Click to turn it " .. (s.sound and "off." or "on.") end, function(b)
        s.sound = not s.sound
        M.Labels(); b:enter()
    end)
    M.calmB = small("motion", 141, function()
        if s.calm then return "Motion: reduced", "Less motion and no flashes. Click for full motion." end
        return "Motion: full", "Click for less motion and no flashes."
    end, function(b)
        s.calm = not s.calm
        M.Labels(); b:enter()
    end)
    small("help", 188, function() return "How to play", "Click to open or close the help page." end, function() M.help:SetShown(not M.help:IsShown()) end)
    small("close", 235, function() return "Close", "Your run is kept; WoW saves it when you log out." end, function() M.Toggle() end)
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
    W.SetSign(M.speedB.sign, "speed" .. s.speed)
    W.SetSign(M.soundB.sign, s.sound and "sound" or "mute")
    W.SetSign(M.calmB.sign, s.calm and "still" or "motion")
end

function M.Toggle()
    M.Create()
    M.reopen = nil -- opened or closed by hand: the end of combat changes nothing any more
    if M.window:IsShown() then M.window:Hide(); GameTooltip:Hide(); return end
    if M.back then M.back:Hide() end
    M.rest:Hide(); M.Keys(true)
    if not ns.db.helped and ns.db.stats.runs == 0 and not ns.db.run then M.help:Show() end
    ns.db.helped = true
    M.window:Show()
    ns.Sound("open")
    M.Refresh()
end

-- A run saved by an older build: what no longer fits the rules is made anew.
function M.Repair(run)
    local ok = run.map and #run.map == D.STEPS
    for _, col in ipairs(run.map or {}) do
        for _, node in ipairs(col) do for _, id in ipairs(node.foes or {}) do ok = ok and D.FOES[id] ~= nil end end
    end
    if run.sold and run.sold.id then run.sold = {run.sold} end
    if run.state == "fight" and not (ok and run.b and run.b.later and run.b.feat) then run.state, run.b = "road", nil end -- back to the road before it
    if run.b then E.Fill(run.b) end
    if not ok then E.MakeMap(run) end
    if run.state == "road" then E.MakeRoads(run) end
end

-- Shows whatever the saved run is in the middle of.
local PAGES = {}
M.scenic = {} -- pages with a living background
local function page(name, f) PAGES[name] = f; M[name] = f; f:Hide(); return f end
function M.Refresh()
    local run = ns.db.run
    M.Hold(0.4)
    M.box:Hide(); M.picker:Hide(); M.menu:Hide()
    M.BagFull()
    for _, p in pairs(PAGES) do p:Hide() end
    if run and run.state == "fight" and run.b then
        if F.b ~= run.b then F.Open(run.b, run.step) end
        F.frame:Show()
        return
    end
    F.Close()
    if not run then M.ShowHeroes()
    elseif run.state == "won" or run.state == "lost" then M.ShowEnd()
    elseif M.inCamp then M.ShowCamp()
    elseif run.state == "loot" then M.ShowLoot()
    elseif run.state == "shop" then M.ShowShop()
    elseif run.state == "event" then M.ShowEvent()
    else M.ShowRoad() end
end

-- Clicks do nothing for a moment after a page changes, so that the second half of
-- a double-click never lands on something new.
-- quiet: how long without a click or key it takes before the page listens
function M.Hold(t, quiet) M.held, M.quiet = t, quiet or 0.35; M.shield:Show() end
-- A question in its own box: the safe answer first, the other one only after a moment.
function M.Ask(title, text, stay, go, fn)
    local b = M.box
    b.title:SetText(title); b.text:SetText(text)
    b.stay:Label(stay); b.go:Label(go)
    b.fn = fn
    b:Show()
    M.Hold(0.4)
end
-- Shows the abilities of a deck as whole cards to choose one from.
-- kind = "train" or "forget"; fn(id) runs once the choice is confirmed.
function M.PickCard(kind, fn, cost)
    local p, run = M.picker, ns.db.run
    p.kind, p.fn, p.cost, p.page = kind, fn, cost, p:IsShown() and p.page or 0
    local list, n = E.Known(run)
    local st = E.Stats(run)
    if kind == "train" then
        local t = {}
        for _, id in ipairs(list) do if run.ranks[id] < D.MAX_RANK then t[#t + 1] = id end end
        list = t
    end
    local pages = math.max(1, math.ceil(#list / 10))
    p.page = p.page % pages
    p.title:SetText(kind == "train" and "Which ability gains a rank?" or "Which card do you forget?")
    p.sub:SetText(kind == "train" and "Every copy in your deck gets stronger." or "Only one copy leaves your deck. A smaller deck brings the rest around sooner.")
    p.more:SetShown(pages > 1); p.more:Label("More (" .. p.page + 1 .. " of " .. pages .. ") >")
    for i, c in ipairs(p.cards) do
        local id = list[p.page * 10 + i]
        c:SetShown(id ~= nil); c.under:SetText("")
        if id then
            local rank = run.ranks[id]
            c:Set(id, rank, E.Text(id, rank, nil, st))
            c:Hot(false)
            c.under:SetText(kind == "train" and table.concat(E.Grows(id, rank, st), "\n") or n[id] == 1 and "Your only one" or "You have " .. n[id])
        end
    end
    p:Show()
end
-- Darkens the page and keeps clicks off it.
local function veil(stage, level)
    local f = W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, level)
    f:EnableMouse(true)
    W.Solid(f, 0, 0, W.WIDTH, W.HEIGHT, 0, 0, 0, 0.62)
    f:Hide()
    return f
end
function M.CreateBoxes(stage)
    local shield = W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 97)
    shield:EnableMouse(true)
    shield:SetScript("OnMouseDown", function() M.held = math.max(M.held, M.quiet) end) -- whoever is still hammering has not read the page yet
    shield:Hide()
    M.shield = shield
    -- after real combat the game waits for a click: whoever is still pressing keys means the character
    local rest = veil(stage, 95)
    M.rest = rest
    W.Title(rest, 44, W.GOLD, 268, 420, 1000, 60):SetText("Your real fight is over")
    W.Text(rest, 24, W.CREAM, 268, 490, 1000, 40):SetText("Click to go on with the game")
    rest:SetScript("OnMouseUp", function() rest:Hide(); M.Hold(0.4); M.Keys(true) end)
    local p = veil(stage, 80)
    M.picker = p
    local r = W.Frame(p, 148, 90, 1240, 850, 81)
    W.Panel(r, 34)
    p.title = W.Title(r, 40, W.GOLD, 40, 26, 1160, 54)
    p.sub = W.Text(r, 19, W.CREAM, 40, 82, 1160, 30, "CENTER", "")
    p.cards = {}
    for i = 1, 10 do
        local c = W.Card(r)
        c:SetFrameLevel(84)
        c:SetPoint("TOPLEFT", r, "TOPLEFT", 65 + (i - 1) % 5 * 228, -(136 + math.floor((i - 1) / 5) * 326))
        c.under = W.Text(r, 14, W.GREEN, 50 + (i - 1) % 5 * 228, 422 + math.floor((i - 1) / 5) * 326, 228, 36, "CENTER", "")
        c:SetScript("OnEnter", function(self) self:Hot(true); W.Explain(self) end)
        c:SetScript("OnLeave", function(self) self:Hot(false); GameTooltip:Hide() end)
        c:SetScript("OnClick", function(self)
            ns.Sound("click")
            local id, fn = self.id, p.fn
            local name = D.CARDS[id].name
            M.Ask(name, p.kind == "train" and "Train " .. name .. " to Rank " .. ns.db.run.ranks[id] + 1 .. "?" or "Forget one " .. name .. (p.cost and " for " .. p.cost .. " gold" or "") .. "? It leaves your deck for this run.",
                "Go back", p.kind == "train" and "Train" or "Forget", function() p:Hide(); fn(id) end)
        end)
        p.cards[i] = c
    end
    p.more = W.Button(r, "", 60, 784, 220, 48, function() p.page = p.page + 1; M.PickCard(p.kind, p.fn, p.cost) end)
    W.Button(r, "Cancel", 510, 780, 220, 54, function() p:Hide() end)

    local b = veil(stage, 90)
    M.box = b
    local q = W.Frame(b, 468, 350, 600, 300, 91)
    W.Panel(q, 32)
    b.title = W.Title(q, 36, W.GOLD, 30, 26, 540, 50)
    b.text = W.Text(q, 21, W.CREAM, 40, 84, 520, 100, "CENTER", "")
    b.stay = W.Button(q, "", 50, 204, 230, 64, function() b:Hide() end)
    b.go = W.Button(q, "", 320, 204, 230, 64, function() b:Hide(); b.fn() end)
end

-- Keys, while the window is open and the character is not in combat. Whatever the
-- game does not use goes on to the client.
function M.Keys(on) if M.window and not (on and InCombatLockdown()) then M.window:EnableKeyboard(on and not M.rest:IsShown() and ns.db.settings.keys ~= false) end end
-- After real combat only a small button comes back, so that nothing is in the way
-- of the player's next pull. With hiding turned off the open window waits for a click.
function M.Back()
    if not M.back then
        M.back = W.Button(UIParent, "", 0, 0, 280, 50, function() M.Toggle(); M.Hold(0.4) end)
        M.back:ClearAllPoints(); M.back:SetPoint("TOP", UIParent, "TOP", 0, -130)
        M.back:SetFrameStrata("HIGH")
        W.Font(M.back.label, 18); M.back:Label("Go on with Project X")
    end
    M.back:Show()
end
function M.Rest()
    M.rest:Show(); M.Hold(0.6)
    M.window:Show()
end
local OURS = {TAB = true, SPACE = true}
for i = 0, 9 do OURS[tostring(i)] = true end
function M.Key(w, key)
    if InCombatLockdown() then return end
    if M.rest:IsShown() then w:SetPropagateKeyboardInput(true); return end
    local used = true
    if key == "ESCAPE" then
        if M.report and M.report:IsShown() then M.report:Hide()
        elseif M.menu:IsShown() then M.menu:Hide()
        elseif M.box:IsShown() then M.box:Hide()
        elseif M.picker:IsShown() then M.picker:Hide()
        elseif M.help:IsShown() then M.help:Hide()
        elseif M.note:IsShown() then M.note:Hide()
        else used = false end
    elseif not IsModifierKeyDown() and OURS[key] and (M.shield:IsShown() or GetTime() - (M.fought or -9) < 1.5 or F.frame:IsShown() and (M.box:IsShown() or M.help:IsShown() or M.menu:IsShown())) then
        if M.shield:IsShown() then M.held = math.max(M.held, M.quiet) end -- pressed for the fight: neither the game nor the character gets it
    elseif not F.b or not F.frame:IsShown() or M.box:IsShown() or M.help:IsShown() or M.menu:IsShown() or M.report and M.report:IsShown() or M.shield:IsShown() or IsModifierKeyDown() then used = false
    elseif key:match("^[1-8]$") then F.PlaySlot(tonumber(key), key)
    elseif key == "9" then F.Act(1)
    elseif key == "0" then F.Act(2)
    elseif key == "TAB" then F.NextTarget()
    elseif key == "SPACE" then F.EndTurn()
    else used = false end
    w:SetPropagateKeyboardInput(not used)
end

local function back(p, name, dim)
    if ns.Scenery.SCENES[name] then
        p.scene = ns.Scenery.New(p, 4, dim)
        p.scene:Set(name)
        M.scenic[#M.scenic + 1] = p
    else W.Tex(p, name, 0, 0, W.WIDTH, W.HEIGHT, "BACKGROUND") end
    local top = W.Tex(p, "fade", 0, 0, W.WIDTH, 170, "BORDER")
    top:SetVertexColor(0.05, 0.08, 0.2)
    p.text = W.Frame(p, 0, 0, W.WIDTH, W.HEIGHT, 9) -- a page's own writing lies above whatever moves behind it
end
local function lower(p, h)
    local low = W.Tex(p, "fade", 0, W.HEIGHT - h, W.WIDTH, h, "BORDER")
    low:SetTexCoord(0, 1, 1, 0)
    low:SetVertexColor(0.05, 0.08, 0.2)
end
-- A price, or how much gold is missing for it.
local function price(run, c, what) return run.gold >= c and (what or "") .. c .. " gold" or c .. " gold, " .. "|cffff7a60" .. c - run.gold .. " short|r" end
local function itemLines(it) return table.concat(E.ItemText(it), "\n") end
local function tint(c, text) return string.format("|cff%02x%02x%02x%s|r", c[1] * 255, c[2] * 255, c[3] * 255, text) end
local function itemName(it) return tint(D.QUALITY[it.q].color, E.ItemName(it)) end

-- The strip along the bottom of every page between fights.
local function strip(p)
    local s = W.Frame(p, 24, 918, 900, 88, 12)
    W.Tex(s, "strip", 0, 0, 900, 88, "BACKGROUND")
    s.face = W.Tex(s, nil, 10, 8, 72, 72)
    s.name = W.Text(s, 21, W.GOLD, 96, 8, 240, 28, "LEFT")
    s.hp = W.Bar(s, 98, 46, 230, 24, {0.3, 0.68, 0.24}, 17)
    s.nums = {}
    for i, k in ipairs({"gold", "power", "armor", "fire", "frost", "nature", "shadow"}) do
        local x = i == 1 and 346 or 440 + (i - 2) * 76
        W.Icon(s, k, x - 2, 24, 40)
        s.nums[k] = W.Text(s, 22, k == "gold" and W.GOLD or W.CREAM, x + 42, 26, i == 1 and 52 or 30, 36, "LEFT")
    end
    s:EnableMouse(true)
    s:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
        GameTooltip:AddLine("Your gold and stats")
        W.StatLines()
        GameTooltip:Show()
    end)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function s:Fill(run)
        local st = E.Stats(run)
        W.Pic(self.face, "face_" .. run.hero)
        self.name:SetText(D.HEROES[run.hero].name)
        self.hp:Set(run.hp / run.max, run.hp .. " / " .. run.max, true)
        self.nums.gold:SetText(run.gold)
        for _, k in ipairs({"power", "armor", "fire", "frost", "nature", "shadow"}) do self.nums[k]:SetText(st[k]) end
    end
    return s
end

-- One hero in a row of many: face, name and what they are.
local function tile(p, h, id, x, y, wide)
    local b = W.Frame(p, x, y, wide, 132, 8, "Button")
    b.glow = W.Tex(b, "glow", -50, -40, wide + 100, 212, "BACKGROUND", true)
    b.glow:SetVertexColor(1, 0.8, 0.3)
    W.Panel(b, 22, "BORDER")
    b.rim = W.Edge(b, 3, 4, W.GOLD)
    b.pick = W.Text(b, 17, W.GOLD, 0, -30, wide, 26, "CENTER", "OUTLINE"); b.pick:SetText("Selected")
    b.face = W.Tex(b, "face_" .. id, 14, 18, 62, 62)
    b.room = wide - 28
    b.name = W.Title(b, 28, h.epic and W.EPIC or W.GOLD, 84, 28, wide - 94, 42, "LEFT")
    b.name:SetText(h.name); W.Fit(b.name, wide - 98)
    b.title = W.Text(b, 17, W.CREAM, 14, 88, wide - 28, 28)
    return b
end
---------------------------------------------------------------------------
-- Choosing a hero
---------------------------------------------------------------------------
-- The heroes this build can show: those whose pictures are in.
function M.Heroes()
    local t = {}
    for _, id in ipairs(D.HERO_ORDER) do if ns.LOOKS[id] then t[#t + 1] = id end end
    return t
end
function M.CreateHeroes(stage)
    local p = page("heroes", W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 5))
    back(p, "key")
    lower(p, 620)
    W.Title(p.text, 78, W.GOLD, 40, 26, 900, 96, "LEFT"):SetText("Project X")
    W.Text(p.text, 23, W.CREAM, 46, 118, 900, 34, "LEFT"):SetText("Sixteen stops between you and the Bell Wyrm")
    p.panels = {}
    local list = M.Heroes()
    local n = #list
    local wide = n <= 3 and 460 or math.floor((W.WIDTH - 96 - (n - 1) * 14) / n)
    local many = n > 5 -- too many for a full panel each: a row of faces, and one panel that tells about the chosen hero
    if many then
        local a = W.Frame(p, 48, 706, W.WIDTH - 96, 172, 8)
        W.Panel(a, 26, "BORDER")
        a.name = W.Title(a, 32, W.GOLD, 26, 18, 420, 42, "LEFT")
        a.title = W.Text(a, 19, W.CREAM, 26, 64, 420, 28, "LEFT")
        a.record = W.Text(a, 18, W.DIM, 26, 94, 420, 28, "LEFT")
        a.help = W.Text(a, 20, W.CREAM, 460, 22, 430, 128, "LEFT", "")
        a.arts = {}
        for k = 1, 4 do a.arts[k] = W.Tex(a, "cards", 912 + (k - 1) * 128, 45, 122, 82) end
        p.about = a
    end
    for i, id in ipairs(list) do
        local h = D.HEROES[id]
        local small = wide < 400
        local high = small and 344 or 318
        local b = many and tile(p, h, id, 48 + (i - 1) * (wide + 14), 562, wide) or W.Frame(p, 48 + (i - 1) * (wide + (n <= 3 and 30 or 14)), 878 - high, wide, high, 8, "Button")
        if not many then
        b.glow = W.Tex(b, "glow", -70, -60, wide + 140, 440, "BACKGROUND", true)
        b.glow:SetVertexColor(1, 0.8, 0.3)
        W.Panel(b, 26, "BORDER")
        b.rim = W.Edge(b, 3, 4, W.GOLD)
        b.pick = W.Text(b, 17, W.GOLD, 0, -30, wide, 26, "CENTER", "OUTLINE"); b.pick:SetText("Selected")
        local face = small and 70 or 104
        b.face = W.Tex(b, "face_" .. id, 16, 16, face, face)
        b.name = W.Title(b, small and 32 or 38, h.epic and W.EPIC or W.GOLD, face + 28, small and 28 or 22, wide - face - 40, small and 44 or 48, "LEFT")
        b.name:SetText(h.name)
        b.title = small and W.Text(b, 17, W.CREAM, 18, 94, wide - 30, 26, "LEFT") or W.Text(b, 21, W.CREAM, face + 30, 72, wide - face - 40, 28, "LEFT")
        b.record = small and W.Text(b, 17, W.DIM, 18, 120, wide - 36, 26, "LEFT") or W.Text(b, 17, W.DIM, 280, 30, 158, 34, "RIGHT")
        b.help = W.Text(b, small and 17 or 19, W.CREAM, small and 18 or 22, small and 150 or 132, wide - (small and 32 or 44), small and 132 or 84, "LEFT", "")
        b.help:SetJustifyV("TOP")
        b.arts = {}
        local aw = small and math.floor((wide - 36 - 9) / 4) or 100
        for k, c in ipairs({h.deck[7], h.deck[8], h.pool[2], h.pool[8]}) do
            b.arts[k] = W.Tex(b, "cards", (small and 18 or 22) + (k - 1) * (aw + (small and 3 or 5)), small and 290 or 230, aw, aw * 0.66)
            W.CardArt(b.arts[k], c)
        end
        end
        b:SetScript("OnClick", function() ns.Sound("click"); M.hero = id; M.war = nil; M.ShowHeroes() end)
        p.panels[id] = b
    end
    p.war = W.Text(p.text, 21, W.CREAM, 520, 904, 420, 34)
    p.warHelp = W.Text(p.text, 17, W.DIM, 440, 944, 580, 62, "CENTER", "")
    p.less = W.Button(p, "-", 470, 900, 44, 44, function() M.war = M.war - 1; M.ShowHeroes() end, true)
    p.more = W.Button(p, "+", 946, 900, 44, 44, function() M.war = M.war + 1; M.ShowHeroes() end, true)
    p.go = W.Button(p, "Begin", 1210, 906, 290, 78, function()
        if not D.Unlocked(M.hero, ns.db.stats) then return end
        M.Begin()
    end)
    p.stats = W.Text(p.text, 18, W.DIM, 48, 896, 380, 34, "LEFT")
    p.feats = W.Button(p, "", 44, 936, 340, 56, function()
        local t = {}
        for _, f in ipairs(D.HEROES[M.hero].feats) do
            t[#t + 1] = ns.db.stats.feats[f[1]] and tint(W.GREEN, D.CARDS[f[1]].name .. " is open") or D.CARDS[f[1]].name .. ": " .. f[4]
        end
        M.Note("Abilities to earn as " .. D.HEROES[M.hero].name, table.concat(t, "\n"))
    end)
    W.Font(p.feats.label, 19)
end
-- A fresh run with the chosen hero and War Rank.
function M.Begin()
    local run = E.NewRun(math.floor((time() * 97 + GetTime() * 1000) % 2147483646), M.hero, M.war, M.Shut(M.hero))
    run.used = {}
    E.Begin(run)
    ns.db.run = run
    ns.db.lastHero = M.hero
    ns.Log("run", M.hero, "war " .. M.war, run.rng)
    M.Refresh()
end
-- The abilities whose feat has not been done yet; they stay out of the rewards.
function M.Shut(hero)
    local t = {}
    for _, f in ipairs(D.HEROES[hero].feats) do if not ns.db.stats.feats[f[1]] then t[f[1]] = true end end
    return t
end
-- A box with something to read and one button.
function M.Note(title, text)
    local n = M.note
    n.title:SetText(title); n.text:SetText(text)
    n:Show()
end
local function record(id, free)
    local h, r = D.HEROES[id], ns.db.stats.heroes[id]
    return not free and "Locked" or (h.epic and "Epic. " or "") .. (not r and "Not played yet" or r.wins > 0 and "Wins: " .. r.wins .. (r.war and ", best War " .. r.war or "") or "Best: stop " .. r.best)
end
function M.ShowHeroes()
    local p, db = M.heroes, ns.db
    M.hero = M.hero or db.lastHero or "krugga"
    M.war = ns.Clamp(M.war or db.war, 0, db.war)
    if not p.panels[M.hero] then M.hero = "krugga" end
    local open = D.Unlocked(M.hero, db.stats)
    for id, b in pairs(p.panels) do
        local h, free = D.HEROES[id], D.Unlocked(id, db.stats)
        b.glow:SetShown(id == M.hero); b.rim:SetShown(id == M.hero); b.pick:SetShown(id == M.hero)
        local dark = free and 1 or 0.08 -- a locked hero is only a dark shape
        b.face:SetVertexColor(dark, dark, math.min(1, dark * 1.6))
        local a = p.about and (id == M.hero and p.about) or not p.about and b
        if p.about then b.title:SetText(free and h.title or "Locked"); W.Fit(b.title, b.room) end
        if a then
            if p.about then
                a.name:SetText(h.name); a.name:SetTextColor(unpack(h.epic and W.EPIC or W.GOLD))
                for k, c in ipairs({h.deck[7], h.deck[8], h.pool[2], h.pool[8]}) do W.CardArt(a.arts[k], c) end
            end
            a.record:SetText(record(id, free))
            a.title:SetText(h.epic and not free and "Epic hero" or h.title .. ", " .. h.hp .. " health")
            a.help:SetText(free and h.help or "To unlock: " .. h.unlock)
            a.help:SetTextColor(unpack(free and W.CREAM or W.GOLD))
            for _, x in ipairs(a.arts) do x:SetVertexColor(dark, dark, math.min(1, dark * 1.6)) end
        end
    end
    p.war:SetText("War Rank " .. M.war)
    p.warHelp:SetText(M.war == 0 and "Win a run to unlock a harder War Rank." or "Monsters have " .. math.floor(M.war * 3.7 / 1.23 + 0.5) .. "% more health and damage. " .. (M.war > 1 and "All earlier twists, and: " or "") .. D.WAR[M.war])
    p.less:SetShown(M.war > 0); p.more:SetShown(M.war < db.war)
    p.go:Label(open and "Begin with " .. D.HEROES[M.hero].name or "Locked")
    p.go:Enable2(open)
    local done, all = 0, D.HEROES[M.hero].feats
    for _, f in ipairs(all) do if db.stats.feats[f[1]] then done = done + 1 end end
    p.feats:Label("Abilities to earn: " .. #all - done)
    p.feats:SetShown(open)
    p.stats:SetText("Runs: " .. db.stats.runs .. "     Wins: " .. db.stats.wins)
    p:Show()
end

---------------------------------------------------------------------------
-- The road: pick the next stop
---------------------------------------------------------------------------
local KIND = {fight = {"Battle", W.CREAM}, elite = {"Champion", {1, 0.55, 0.2}}, boss = {"Boss", W.RED}, rest = {"Rest", W.GREEN}, merchant = {"Merchant", W.GOLD}, event = {"Unknown", W.BLUE}}
local MARK = {ability = 0, gear = 1, elite = 2, rest = 3, merchant = 4, event = 5, banner = 6, boss = 7} -- the cells of mapicons
local LEGEND = {{"ability", "Battle: ability"}, {"gear", "Battle: gear"}, {"elite", "Champion"}, {"rest", "Rest"}, {"merchant", "Merchant"}, {"event", "Unknown"}}
-- The land is two pictures wide and scrolls under the window.
local LAND = W.WIDTH * 2
local COLX = {230, 410, 590, 770, 1006, 1165, 1287, 1409, 1531, 1653, 1890, 2010, 2130, 2372, 2652, 2898}
local BOSSY = {[5] = 510, [14] = 506, [16] = 468} -- the gate, the pool and the round floor of the summit
local START = {66, 528}
local function setMark(t, name)
    local i = MARK[name]
    t:SetTexCoord(i % 4 / 4, (i % 4 + 1) / 4, math.floor(i / 4) / 2, (math.floor(i / 4) + 1) / 2)
end
-- Where a stop lies on the picture.
local function spot(run, s, i)
    if s < 1 then return START[1], START[2] end
    local n, node = #run.map[s], run.map[s][i]
    if BOSSY[s] then return COLX[s], BOSSY[s] end
    return COLX[s] + node.x, 505 + (i - (n + 1) / 2) * (n > 3 and 162 or 190) + node.y
end
-- A point on the curve between two stops, and its direction.
local function along(x1, y1, x2, y2, t)
    local h = (x2 - x1) * 0.5
    local u = 1 - t
    local x = u ^ 3 * x1 + 3 * u * u * t * (x1 + h) + 3 * u * t * t * (x2 - h) + t ^ 3 * x2
    local y = u ^ 3 * y1 + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t ^ 3 * y2
    local dx = 3 * u * u * h + 6 * u * t * (x2 - x1 - 2 * h) + 3 * t * t * h
    return x, y, math.atan2(-(6 * u * t * (y2 - y1)), dx)
end

function M.CreateRoad(stage)
    local p = page("road", W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 5))
    local land = W.Frame(p, 0, 0, LAND, W.HEIGHT, 5)
    p.land, p.scroll = land, 0
    W.Tex(land, "map_left", 0, 0, W.WIDTH + 1, W.HEIGHT, "BACKGROUND")
    W.Tex(land, "map_right", W.WIDTH, 0, W.WIDTH, W.HEIGHT, "BACKGROUND")
    local shade = W.Frame(p, 0, 0, W.WIDTH, W.HEIGHT, 6)
    W.Tex(shade, "fade", 0, 0, W.WIDTH, 170, "BORDER"):SetVertexColor(0.05, 0.08, 0.2)
    lower(shade, 190)
    -- drag the land, turn the wheel, or use the arrows
    p:EnableMouse(true); p:EnableMouseWheel(true); p:RegisterForDrag("LeftButton")
    p:SetScript("OnMouseWheel", function(_, d) p.want = (p.want or p.scroll) - d * 260 end)
    p:SetScript("OnDragStart", function() p.grab = {GetCursorPosition() / p:GetEffectiveScale(), p.scroll} end)
    p:SetScript("OnDragStop", function() p.grab = nil end)
    local x0
    local function down() x0 = GetCursorPosition() / p:GetEffectiveScale() end
    local function moved() return x0 and math.abs(GetCursorPosition() / p:GetEffectiveScale() - x0) > 8 end -- a pull, not a click
    p:SetScript("OnHide", function() p.grab = nil end)
    p.left = W.Button(p, "<", 1262, 852, 54, 60, function() p.want = (p.want or p.scroll) - 700 end)
    p.right = W.Button(p, ">", 1454, 852, 54, 60, function() p.want = (p.want or p.scroll) + 700 end)
    p.left:SetFrameLevel(14); p.right:SetFrameLevel(14)
    local hud = W.Frame(p, 0, 0, W.WIDTH, 110, 12)
    p.title = W.Title(hud, 42, W.GOLD, 32, 12, 520, 52, "LEFT")
    p.sub = W.Text(hud, 19, W.CREAM, 34, 64, 520, 28, "LEFT")
    W.Solid(hud, 520, 6, 740, 96, 0.05, 0.04, 0.04, 0.78, "BORDER")
    for i, l in ipairs(LEGEND) do
        local x = 536 + (i - 1) % 3 * 246
        local y = 12 + math.floor((i - 1) / 3) * 44
        setMark(W.Tex(hud, "mapicons", x, y, 40, 40), l[1])
        W.Text(hud, 17, W.CREAM, x + 46, y, 200, 40, "LEFT"):SetText(l[2])
    end
    p.paths = W.Frame(land, 0, 0, LAND, W.HEIGHT, 7)
    p.dashes = {}
    p.nodes = {}
    -- the shadows of clouds, and birds, cross the land
    local sky = W.Frame(land, 0, 0, LAND, W.HEIGHT, 6)
    p.clouds, p.birds = {}, {}
    for i = 1, 6 do
        p.clouds[i] = W.Tex(sky, "fog", 0, 0, 760, 340, "BACKGROUND")
        p.clouds[i]:SetVertexColor(0.05, 0.06, 0.2, 0.3)
    end
    for i = 1, 7 do p.birds[i] = W.Tex(sky, "bird", 0, 0, 34 + i % 3 * 6, 34 + i % 3 * 6, "ARTWORK") end
    for s = 1, D.STEPS do
        p.nodes[s] = {}
        local size = D.BOSSES[s] and 104 or 66
        for i = 1, D.BOSSES[s] and 1 or 4 do
            local b = W.Frame(land, 0, 0, size, size, 9, "Button")
            b.size = size
            b.glow = W.Tex(b, "glow", -size * 0.55, -size * 0.55, size * 2.1, size * 2.1, "BACKGROUND", true)
            b.glow:SetVertexColor(1, 0.85, 0.35)
            b.under = W.Tex(b, "shadow", -size * 0.1, size * 0.68, size * 1.2, size * 0.42, "BACKGROUND")
            b.under:SetVertexColor(0, 0, 0, 0.7)
            b.pic = W.Tex(b, not D.BOSSES[s] and "mapicons" or nil, 0, 0, size, size)
            b:SetScript("OnEnter", function() M.StopInfo(s, i) end)
            b:SetScript("OnLeave", function() M.StopInfo(nil) end)
            b:SetScript("OnMouseDown", down)
            b:SetScript("OnClick", function() if not moved() then M.Travel(s, i) end; x0 = nil end)
            p.nodes[s][i] = b
        end
    end
    p.fig = W.Figure(W.Frame(land, 0, 0, LAND, W.HEIGHT, 11))
    -- what the stop under the mouse holds
    local k = W.Frame(p, 0, 0, 380, 330, 20)
    W.Panel(k, 28, "BORDER")
    k.head = W.Title(k, 32, W.GOLD, 16, 12, 348, 42)
    k.pics = {}
    for n = 1, 3 do k.pics[n] = W.Tex(k, nil, 0, 0, 84, 84) end
    k.who = W.Text(k, 19, W.CREAM, 16, 146, 348, 28)
    k.lines = W.Text(k, 17, W.CREAM, 20, 176, 340, 104, "CENTER", "")
    k.gets = W.Text(k, 18, W.GOLD, 16, 284, 348, 34)
    k:Hide()
    p.info = k
    p.strip = strip(p)
    p.camp = W.Button(p, "Hero and gear", 960, 926, 270, 72, function() M.inCamp = true; M.Refresh() end)
    p.camp:SetFrameLevel(14)
    p.can = W.Text(W.Frame(p, 930, 896, 330, 26, 14), 17, W.GREEN, 0, 0, 330, 26)
    p.quit = W.Button(p, "Give up", 1340, 936, 160, 50, function()
        M.Ask("Give up this run?", "Your hero, gear and abilities of this run are lost.", "Keep playing", "Give up", function() ns.Log("gave up", "stop " .. ns.db.run.step); ns.db.run = nil; M.Refresh() end)
    end)
    p.quit:SetFrameLevel(14)
end
-- Is there anything the gold can pay for?
local function canSpend(run)
    for id in pairs(run.ranks) do local c = E.TrainCost(run, id); if c and c <= run.gold then return true end end
    for _, it in pairs(run.gear) do local c = E.ForgeCost(it); if c and c <= run.gold then return true end end
end
-- Slides the land so that x on it is at the left edge of the window.
local function scroll(p, x)
    p.scroll = ns.Clamp(x, 0, LAND - W.WIDTH)
    p.land:ClearAllPoints(); p.land:SetPoint("TOPLEFT", p, "TOPLEFT", -p.scroll, 0)
    p.left:SetShown(p.scroll > 1); p.right:SetShown(p.scroll < LAND - W.WIDTH - 1)
end
function M.ShowRoad()
    local p, run = M.road, ns.db.run
    p.title:SetText(D.PLACES[run.step])
    p.sub:SetText(D.BOSSES[run.step] and "There is no way around this one." .. " You healed a little on the way." or "Stop " .. run.step .. " of " .. D.STEPS .. ". Choose where to go next.")
    local open = E.Open(run)
    local used = 0
    local function path(s, i, k) -- from stop i of column s to stop k of the next
        local x1, y1 = spot(run, s, i)
        local x2, y2 = spot(run, s + 1, k)
        local walked = run.path[s + 1] == k and (s == 0 or run.path[s] == i)
        local next_ = s == run.step - 1 and (s == 0 or not run.path[s] or run.path[s] == i)
        local far = s >= run.step and open[s][i]
        local n = math.floor(math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2) / 25)
        for j = 1, n - 1 do
            local t = j / n
            local x, y, a = along(x1, y1, x2, y2, t)
            if math.sqrt((x - x1) ^ 2 + (y - y1) ^ 2) > 34 and math.sqrt((x - x2) ^ 2 + (y - y2) ^ 2) > (D.BOSSES[s + 1] and 56 or 36) then
                used = used + 1
                local d = p.dashes[used]
                if not d then d = W.Tex(p.paths, "dash", 0, 0, 27, 13); p.dashes[used] = d end
                W.Center(d, p.paths, x, y)
                d:SetRotation(a)
                d.next, d.t = next_, t
                if walked then d:SetVertexColor(1, 0.78, 0.2) elseif next_ then d:SetVertexColor(1, 1, 1) elseif far then d:SetVertexColor(1, 0.95, 0.82) else d:SetVertexColor(0.5, 0.52, 0.62) end
                d:SetAlpha((walked or next_) and 1 or far and 0.85 or 0.4)
                d:Show()
            end
        end
    end
    for k in ipairs(run.map[1]) do path(0, 1, k) end
    for s = 1, D.STEPS do
        for i, b in ipairs(p.nodes[s]) do
            local node = run.map[s][i]
            b:SetShown(node ~= nil)
            if node then
                b.cx, b.cy = spot(run, s, i)
                b.next = s == run.step and open[s][i] or false
                b.glow:SetShown(b.next)
                if D.BOSSES[s] then W.Pic(b.pic, "face_" .. node.foes[1]) else setMark(b.pic, node.kind == "fight" and node.loot or node.kind) end
                local been = run.path[s] == i
                local alive = s >= run.step and open[s][i]
                local c = (alive or been) and 1 or 0.5
                b.pic:SetVertexColor(c, c, c)
                local under = been and s == run.step - 1 and not D.BOSSES[s] -- the hero stands here
                b.pic:SetAlpha(under and 0 or (alive or been) and 1 or 0.6)
                b.under:SetShown(not under)
                W.Center(b, p.land, b.cx, b.cy)
                if s < D.STEPS then for _, k in ipairs(node.to) do path(s, i, k) end end
            end
        end
    end
    for i = used + 1, #p.dashes do p.dashes[i]:Hide(); p.dashes[i].next = nil end
    local x, y = spot(run, run.step - 1, run.path[run.step - 1] or 1)
    p.walk = nil
    p.want, p.grab = nil, nil
    scroll(p, x - 480)
    p.fig:Set(run.hero, x, y + 16, 1, 0.27); p.fig:Wear(run.gear); p.fig:Show(true)
    M.StopInfo(nil)
    p.strip:Fill(run)
    p.can:SetText(canSpend(run) and "You can afford an upgrade" or "")
    p:Show()
end
-- The panel beside the stop under the mouse; any stop on the map can be looked at.
function M.StopInfo(s, i)
    local p, run = M.road, ns.db.run
    local k = p.info
    local r = s and run and run.map and run.map[s][i]
    k:SetShown(r and not p.walk or false)
    if not r then return end
    local b = p.nodes[s][i]
    k:ClearAllPoints()
    k:SetPoint("TOPLEFT", p, "TOPLEFT", b.cx - p.scroll < 800 and b.cx - p.scroll + b.size * 0.75 or b.cx - p.scroll - b.size * 0.75 - 380, -ns.Clamp(b.cy - 165, 112, 570))
    local far = s > run.step and not E.Open(run)[s][i] or s == run.step and not b.next
    k.head:SetText(KIND[r.kind][1]); k.head:SetTextColor(unpack(KIND[r.kind][2]))
    local n = r.foes and #r.foes or 1
    for j, t in ipairs(k.pics) do
        t:SetShown(j <= n)
        if j <= n then
            if r.foes then W.Pic(t, "face_" .. r.foes[j]); t:SetTexCoord(0, 1, 0, 1)
            else W.Pic(t, "mapicons"); setMark(t, r.kind) end
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", k, "TOPLEFT", 190 - n * 46 + (j - 1) * 92 + 4, -58)
        end
    end
    if r.foes then
        local names, deals, weak, count = {}, {}, {}, {}
        for _, id in ipairs(r.foes) do
            if not count[id] then names[#names + 1] = id end
            count[id] = (count[id] or 0) + 1
            for _, m in ipairs(D.FOES[id].moves) do if m.school then deals[m.school] = true end end
            if D.FOES[id].weak then weak[D.FOES[id].weak] = true end
        end
        for j, id in ipairs(names) do names[j] = (j == 1 and r.trait and D.TRAITS[r.trait].name .. " " or "") .. F.Short(id) .. (count[id] > 1 and " x" .. count[id] or "") end
        local function list(set)
            local t = {}
            for _, x in ipairs({"phys", "fire", "frost", "nature", "shadow"}) do if set[x] then t[#t + 1] = tint(D.SCHOOLS[x].color, D.SCHOOLS[x].name) end end
            return table.concat(t, ", ")
        end
        k.who:SetText(table.concat(names, " and "))
        k.lines:SetText("Attacks with " .. list(deals) .. "\nWeak to " .. list(weak) .. (r.trait and "\n\n" .. tint(W.GOLD, D.TRAITS[r.trait].name) .. ": " .. D.TRAITS[r.trait].text or ""))
        k.gets:SetText(r.kind == "boss" and (s == D.STEPS and "Win the run" or "Rare gear, an ability, lots of gold")
            or r.kind == "elite" and "Better gear, an ability and extra gold" or r.loot == "gear" and "Reward: gear and gold" or "Reward: a new ability and more gold")
    elseif r.kind == "rest" then
        k.who:SetText("Make camp")
        k.lines:SetText(run.hp >= run.max and "You are at full health. Train an ability for free, or forget a card." or "Heal " .. E.RestHeals(run) .. " health, train an ability for free, or forget a card.")
        k.gets:SetText("No fight, no reward")
    elseif r.kind == "event" then
        k.who:SetText("Smoke on the horizon")
        k.lines:SetText("Something is out there. You will have a choice to make when you reach it.")
        k.gets:SetText("No fight, but there may be a price")
    else
        k.who:SetText("A trader with no questions")
        k.lines:SetText("Buy gear, abilities or healing, or forget an ability you no longer want.")
        k.gets:SetText("You have " .. run.gold .. " gold")
    end
    if far then k.gets:SetText("No path from here leads to it") elseif s < run.step then k.gets:SetText("Behind you") end
end
-- The hero walks to a stop, then it begins.
function M.Travel(s, i)
    local p, run = M.road, ns.db.run
    if p.walk or run.state ~= "road" or s ~= run.step then return end
    for k, r in ipairs(run.roads) do
        if r.i == i then
            local x1, y1 = spot(run, s - 1, run.path[s - 1] or 1)
            local x2, y2 = spot(run, s, i)
            p.walk = {t = 0, road = k, x1, y1, x2, y2}
            if x1 < p.scroll + 100 or x2 > p.scroll + W.WIDTH - 100 then p.want = x1 - 480 end
            M.StopInfo(nil)
            ns.Sound("swing")
        end
    end
end
local function walk(p, dt)
    local w = p.walk
    w.t = w.t + dt / 0.75 * ns.db.settings.speed
    local t = math.min(1, w.t)
    p.fig.x, p.fig.y = along(w[1], w[2], w[3], w[4], t * t * (3 - 2 * t))
    p.fig.y = p.fig.y + 16 - math.abs(math.sin(t * math.pi * 4)) * 9 -- small hops
    if w.t >= 1 then p.walk = nil; M.Go(w.road) end
end
function M.Go(i)
    local run = ns.db.run
    if run.state ~= "road" or not run.roads[i] then return end
    local stop = run.step -- a rest moves straight on to the next one
    local kind = E.Take(run, i)
    ns.Log("stop " .. stop, kind)
    if kind == "rest" then ns.Sound("ward") end
    M.Refresh()
end

-- Called by the fight screen once the last event has played.
function M.FightDone()
    local run = ns.db.run
    local b = run.b
    local foes = {}
    for i, e in ipairs(b.e) do foes[i] = (e.trait and e.trait .. " " or "") .. e.id end
    ns.Log("fight " .. run.step, b.over, table.concat(foes, "+"), b.turn .. " turns", "health " .. b.h.hp .. "/" .. b.h.max)
    local open = {}
    for _, id in ipairs(E.FeatsDone(run)) do -- a feat opens its ability for good, this run included
        if not ns.db.stats.feats[id] then
            ns.db.stats.feats[id] = true; open[#open + 1] = id
            if run.shut then run.shut[id] = nil end
        end
    end
    run.feats = #open > 0 and open or nil
    E.EndFight(run)
    M.fought = GetTime()
    if run.state == "won" or run.state == "lost" then
        local db, s = ns.db, ns.db.stats
        s.runs = s.runs + 1
        if run.state == "won" then
            local before = {}
            for _, id in ipairs(D.HERO_ORDER) do before[id] = D.Unlocked(id, s) end
            s.heroes[run.hero] = s.heroes[run.hero] or {runs = 0, wins = 0, best = 0}
            s.heroes[run.hero].wins = s.heroes[run.hero].wins + 1
            for _, id in ipairs(M.Heroes()) do if not before[id] and D.Unlocked(id, s) then run.newHero = id end end
            s.heroes[run.hero].wins = s.heroes[run.hero].wins - 1 -- counted with the rest below
            s.wins = s.wins + 1
            if run.war == db.war and db.war < #D.WAR then db.war = db.war + 1; run.unlocked = db.war; M.war = db.war end
        end
        local r = s.heroes[run.hero] or {runs = 0, wins = 0, best = 0}
        s.heroes[run.hero] = r
        if run.state == "won" then r.war = math.max(r.war or 0, run.war) end
        r.runs, r.wins, r.best = r.runs + 1, r.wins + (run.state == "won" and 1 or 0), math.max(r.best, run.step)
        s.best = math.max(s.best, run.state == "won" and D.STEPS or run.step - 1)
        local t = {}
        for id, n in pairs(run.used or {}) do t[#t + 1] = id .. " " .. n end
        table.sort(t)
        local g = {}
        for _, slot in ipairs(D.SLOTS) do if run.gear[slot] then g[#g + 1] = E.ItemName(run.gear[slot]) end end
        ns.Log("run " .. run.state, run.hero, "stop " .. run.step, run.turns .. " turns", "War Rank " .. run.war, "played: " .. table.concat(t, ", "), "gear: " .. table.concat(g, ", "))
    end
    M.Refresh()
    M.Hold(0.8, 0.8)
end

---------------------------------------------------------------------------
-- Loot
---------------------------------------------------------------------------
-- A panel for one piece of gear, set against what is worn now.
local function itemPanel(p, x, y, onClick)
    local b = W.Frame(p, x, y, 330, 430, 9, "Button")
    b.glow = W.Tex(b, "glow", -60, -60, 450, 550, "BACKGROUND", true)
    b.glow:SetVertexColor(1, 0.8, 0.3, 0.8); b.glow:Hide()
    b.rim = W.Edge(b, 3, 3, W.GOLD); b.rim:SetShown(false)
    W.Panel(b, 30, "BORDER")
    b.item = W.Item(b, 111, 26, 108)
    b.name = W.Text(b, 21, W.CREAM, 14, 142, 302, 54)
    b.slot = W.Text(b, 16, W.DIM, 14, 194, 302, 22, "CENTER", "")
    b.stats = W.Text(b, 19, W.CREAM, 18, 218, 294, 92, "CENTER", "")
    b.old = W.Text(b, 15, W.DIM, 22, 300, 286, 104, "CENTER", "")
    if onClick then
        b:SetScript("OnEnter", function(self) self.glow:Show(); self.rim:SetShown(true) end)
        b:SetScript("OnLeave", function(self) self.glow:Hide(); self.rim:SetShown(false) end)
        b:SetScript("OnClick", onClick)
    end
    function b:Fill(run, it)
        self:SetShown(it and true or false)
        self.glow:Hide(); self.rim:SetShown(false)
        if not it then return end
        self.item:Set(it)
        self.name:SetText(itemName(it))
        local slot = D.ITEMS[it.id].slot
        self.slot:SetText(D.QUALITY[it.q].name .. " " .. D.SLOT_NAMES[slot])
        self.stats:SetText(itemLines(it))
        local o = run.gear[slot]
        local change = {}
        if o and slot ~= "trinket" then
            for _, c in ipairs(E.Compare(it, o)) do
                change[#change + 1] = tint(c[2] > 0 and W.GREEN or W.RED, (c[2] > 0 and "+" or "") .. c[2] .. " " .. D.STAT_NAMES[c[1]])
            end
            self.old:SetText("Instead of " .. itemName(o) .. ":\n" .. (#change > 0 and table.concat(change, "\n") or "No change"))
            return
        end
        self.old:SetText(o and "Wearing now: " .. itemName(o) .. "\n" .. itemLines(o) or "You have nothing in this slot.")
    end
    return b
end
M.ItemPanel = itemPanel

function M.CreateLoot(stage)
    local p = page("loot", W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 5))
    back(p, "bg_camp", 0.5)
    lower(p, 300)
    p.title = W.Title(p.text, 56, W.GOLD, 477, 60, 1000, 70)
    p.sub = W.Text(p.text, 24, W.CREAM, 477, 134, 1000, 66)
    p.items, p.cards = {}, {}
    for k = 1, 3 do
        p.items[k] = itemPanel(p, 466 + (k - 1) * 346, 230, function() M.Pick("items", k) end)
        p.items[k]:HookScript("OnEnter", function(self) M.TryOn(self.item.it) end)
        p.items[k]:HookScript("OnLeave", function() M.TryOn(nil) end)
        local c = W.Card(p)
        c:SetScale(1.4)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", (492 + (k - 1) * 346) / 1.4, -242 / 1.4)
        c:SetFrameLevel(12)
        c:SetScript("OnEnter", function(self) self:Hot(true); W.Explain(self) end)
        c:SetScript("OnLeave", function(self) self:Hot(false); GameTooltip:Hide() end)
        c:SetScript("OnClick", function() M.Pick("cards", k) end)
        p.cards[k] = c
    end
    p.fig = W.Figure(W.Frame(p, 0, 0, W.WIDTH, W.HEIGHT, 7))
    p.skip = W.Button(p, "", 847, 836, 260, 58, function()
        local items = p.kind == "items"
        M.Ask(items and "Leave all of it?" or "Learn nothing?", (items and "None of these pieces will be yours." or "None of these abilities joins your deck.") .. " You get " .. E.SkipPays(ns.db.run, p.kind) .. " gold instead.",
            "Go back", "Take the gold", function() M.Pick(p.kind, 0) end)
    end)
    p.skip:SetFrameLevel(12)
    W.Solid(p.text, 470, 694, 1014, 116, 0.03, 0.03, 0.05, 0.6)
    p.note = W.Text(p.text, 18, W.CREAM, 486, 700, 982, 104, "CENTER", "")
    p.strip = strip(p)
end
-- The hero puts on the piece under the mouse, to see how it looks.
function M.TryOn(it)
    local gear = {}
    for slot, x in pairs(ns.db.run.gear) do gear[slot] = x end
    if it then gear[D.ITEMS[it.id].slot] = it end
    M.loot.fig:Wear(gear)
end
function M.ShowLoot()
    local p, run = M.loot, ns.db.run
    local l = run.loot
    p.fig:Set(run.hero, 246, 880, 1); p.fig:Show(true)
    M.TryOn(nil)
    if p.cheered ~= run.step then p.cheered = run.step; p.fig:Cheer() end
    p.kind = l.cards and "cards" or "items"
    p.title:SetText(l.cards and "Learn an ability" or "Claim your gear")
    local new = {}
    for i, id in ipairs(run.feats or {}) do new[i] = D.CARDS[id].name end
    p.sub:SetText("Victory! You found " .. l.gold .. " gold." .. (#new > 0 and "\n" .. tint(W.GREEN, "Feat done! From now on you can find " .. table.concat(new, " and ") .. ".") or ""))
    p.skip:Label("Skip for " .. E.SkipPays(run, p.kind) .. " gold")
    local st = E.Stats(run)
    for k = 1, 3 do
        p.items[k]:Fill(run, not l.cards and l.items[k])
        local c = p.cards[k]
        local id = l.cards and l.cards[k]
        c:SetShown(id and true or false)
        if id then
            local have = run.ranks[id]
            local rank = E.NewRank(run, id)
            c:Set(id, rank, E.Text(id, rank, nil, st), have and (rank > have and "To Rank " .. rank or "Yours: Rank " .. have) or rank > 1 and "New, at Rank " .. rank or "New ability")
            c:Hot(false)
        end
    end
    if l.cards then
        local list, n = E.Known(run)
        for k, id in ipairs(list) do list[k] = D.CARDS[id].name .. (n[id] > 1 and " x" .. n[id] or "") end
        local out = E.Pushed(run)
        p.note:SetText((out and "|cffffd133It takes the place of one " .. D.CARDS[out].name .. ".|r\n" or "") .. "Your deck (" .. #run.deck .. " cards): " .. table.concat(list, ", "))
    else p.note:SetText("Point at a piece to try it on. The one you pick goes straight on, and your old piece goes in your bag, to swap back or sell.") end
    p.strip:Fill(run)
    p:Show()
end
function M.Pick(kind, k)
    local run = ns.db.run
    if run.state ~= "loot" or not run.loot[kind] then return end
    local x = k > 0 and run.loot[kind][k]
    ns.Log("pick", x and (kind == "cards" and x or E.ItemName(x)) or "skip")
    ns.Sound(kind == "cards" and "pick" or "block")
    E.Loot(run, kind, k)
    M.AfterStop()
end
-- Says so when a full bag had to sell its plainest piece.
function M.BagFull()
    local run = ns.db.run
    local it = run and run.over
    if not it then return end
    run.over = nil
    M.Note("Your bag was full", itemName(it) .. " was sold for " .. E.Worth(it) .. " gold.\nYou can buy it back under Hero and gear.")
end
function M.AfterStop() -- upgrades come before the next road
    if ns.db.run.state == "road" and canSpend(ns.db.run) then M.inCamp, M.toSpend = true, true end
    M.Refresh()
end

---------------------------------------------------------------------------
-- Hero and gear: train abilities, forge and swap gear
---------------------------------------------------------------------------
function M.CreateCamp(stage)
    local p = page("camp", W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 5))
    back(p, "bg_camp", 0.8)
    lower(p, 300)
    p.title = W.Title(p.text, 46, W.GOLD, 40, 14, 640, 54, "LEFT")
    p.sub = W.Text(p.text, 20, W.CREAM, 42, 70, 640, 30, "LEFT")
    p.fig = W.Figure(W.Frame(p, 0, 0, W.WIDTH, W.HEIGHT, 7))
    -- gear: three slots left of the hero, two right
    p.slots = {}
    for i, slot in ipairs(D.SLOTS) do
        local s = W.Frame(p, i <= 3 and 24 or 478, 112 + ((i - 1) % 3) * 262, 224, 254, 10)
        W.Panel(s)
        s.item = W.Item(s, 18, 20, 60)
        s.name = W.Text(s, 16, W.DIM, 88, 14, 122, 74, "LEFT")
        s.stats = W.Text(s, 16, W.CREAM, 18, 92, 190, 102, "LEFT", "")
        s.stats:SetJustifyV("TOP")
        s.forge = W.Button(s, "", 16, 198, 192, 42, function()
            if E.Forge(ns.db.run, slot) then ns.Log("forge", E.ItemName(ns.db.run.gear[slot])); ns.Sound("block"); M.Hold(0.35); M.ShowCamp() end
        end)
        W.Font(s.forge.label, 16)
        p.slots[slot] = s
    end
    p.stats = {}
    W.Panel(W.Frame(p, 252, 112, 222, 380, 7))
    local s = W.Frame(p, 0, 0, 480, 480, 8)
    for i, k in ipairs({"power", "armor", "health", "fire", "frost", "nature", "shadow"}) do
        local y = 132 + (i - 1) * 49
        W.Icon(s, k, 270, y - 2, 42)
        W.Text(s, 16, W.CREAM, 318, y, 90, 40, "LEFT"):SetText((D.STAT_NAMES[k]:gsub(" Resistance", "")))
        p.stats[k] = W.Text(s, 23, W.CREAM, 408, y, 48, 40, "RIGHT")
    end
    -- the bag
    local g = W.Frame(p, 478, 636, 224, 254, 10)
    W.Panel(g)
    p.bagTitle = W.Text(g, 18, W.GOLD, 20, 14, 180, 26, "LEFT")
    p.bag = {}
    for i = 1, E.BAG do
        local b = W.Item(g, 20 + (i - 1) % 4 * 48, 48 + math.floor((i - 1) / 4) * 54, 42, "Button")
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(self, button)
            local run = ns.db.run
            local it = run.bag[i]
            if not it then return end
            if button == "RightButton" and IsShiftKeyDown() then ns.Log("sell", E.ItemName(it)); E.Sell(run, i); ns.Sound("pick")
            else E.Equip(run, i); ns.Sound("block") end
            GameTooltip:Hide()
            M.Hold(0.35) -- the next piece slides under the mouse
            M.ShowCamp()
        end)
        b:SetScript("OnEnter", function(self)
            local it = self.it
            if not it then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(itemName(it))
            for _, l in ipairs(E.ItemText(it)) do GameTooltip:AddLine(l, 1, 1, 1) end
            local slot = D.ITEMS[it.id].slot
            local o = ns.db.run.gear[slot]
            if o then
                GameTooltip:AddLine("Instead of " .. itemName(o), 0.8, 0.76, 0.68)
                if slot == "trinket" then for _, l in ipairs(E.ItemText(o)) do GameTooltip:AddLine(l, 0.8, 0.76, 0.68, true) end
                else for _, x in ipairs(E.Compare(it, o)) do GameTooltip:AddLine(tint(x[2] > 0 and W.GREEN or W.RED, (x[2] > 0 and "+" or "") .. x[2] .. " " .. D.STAT_NAMES[x[1]])) end end
            end
            GameTooltip:AddLine("Click to wear it. Shift + right-click to sell it for " .. E.Worth(it) .. " gold.", 0.6, 0.9, 1)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        p.bag[i] = b
    end
    p.bagHelp = W.Text(g, 14, W.DIM, 14, 152, 196, 44, "CENTER", "")
    p.bagHelp:SetText("Click: wear\nShift + right-click: sell")
    p.buyback = W.Button(g, "", 16, 198, 192, 42, function() if E.BuyBack(ns.db.run) then ns.Sound("pick"); M.Hold(0.35); M.ShowCamp() end end)
    W.Font(p.buyback.label, 16)
    p.buyback.enter = function(self)
        local it = E.Sold(ns.db.run)
        if not it then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(itemName(it))
        for _, l in ipairs(E.ItemText(it)) do GameTooltip:AddLine(l, 1, 1, 1) end
        GameTooltip:Show()
    end
    p.buyback.leave = function() GameTooltip:Hide() end
    -- abilities
    local a = W.Frame(p, 716, 62, 800, 836, 10)
    W.Panel(a, 32)
    W.Text(a, 25, W.GOLD, 30, 18, 300, 34, "LEFT"):SetText("Abilities")
    p.hint = W.Text(a, 17, W.DIM, 300, 20, 468, 30, "RIGHT", "")
    p.hint:SetText("Training improves every copy in your deck")
    p.rows = {}
    for i = 1, 10 do
        local r = W.Frame(a, 20 + (i - 1) % 2 * 382, 58 + math.floor((i - 1) / 2) * 152, 378, 146, 12)
        r.back = W.Solid(r, 0, 0, 378, 146, 0.1, 0.07, 0.05, 0.85, "BACKGROUND")
        r.pic = W.Tex(r, "cards", 6, 6, 104, 68)
        r.name = W.Text(r, 18, W.CREAM, 118, 4, 200, 24, "LEFT")
        r.rank = W.Text(r, 16, W.DIM, 262, 5, 114, 22, "RIGHT", "")
        r.now = W.Text(r, 17, W.CREAM, 118, 27, 262, 54, "LEFT", "")
        r.now:SetJustifyV("TOP")
        r.next = W.Text(r, 16, W.GREEN, 8, 80, 232, 42, "LEFT", "")
        r.train = W.Button(r, "", 222, 75, 150, 38, function()
            if E.Train(ns.db.run, r.id) then ns.Log("train", r.id, ns.db.run.ranks[r.id]); ns.Sound("pick"); M.Hold(0.35); M.ShowCamp() end
        end)
        W.Font(r.train.label, 17)
        p.rows[i] = r
    end
    p.more = W.Button(a, "", 556, 12, 216, 42, function() p.page = (p.page or 0) + 1; M.ShowCamp() end)
    p.strip = strip(p)
    p.done = W.Button(p, "Back", 1210, 922, 290, 76, function() M.inCamp, M.toSpend = nil, nil; M.Refresh() end)
    p.done:SetFrameLevel(14)
end
function M.ShowCamp()
    local p, run = M.camp, ns.db.run
    local h = D.HEROES[run.hero]
    p.title:SetText(h.name)
    p.sub:SetText(h.title .. "   " .. run.gold .. " gold to spend")
    p.done:Label(M.toSpend and "Choose your road" or "Back")
    if p.fig.id ~= run.hero then p.fig:Set(run.hero, 363, 806, 1, 0.68); p.fig:Show(true) end
    p.fig:Wear(run.gear)
    for slot, s in pairs(p.slots) do
        local it = run.gear[slot]
        s.item:Set(it)
        s.name:SetText(it and itemName(it):gsub(" %+%d", "") or "No " .. D.SLOT_NAMES[slot]:lower() .. " yet")
        s.stats:SetText(it and (table.concat(E.ItemText(it, true), "\n"):gsub("Resistance", "resist")) or "")
        local c = it and E.ForgeCost(it)
        s.forge:SetShown(it ~= nil)
        s.forge:Label(c and price(run, c, "Forge +" .. it.up + 1 .. ": ") or "Fully forged")
        s.forge:Enable2(c and run.gold >= c or false)
    end
    local sold = E.Sold(run)
    p.buyback:SetShown(sold ~= nil)
    p.buyback:Label(sold and "Buy back: " .. E.Worth(sold) .. " gold" or "")
    p.buyback:Enable2(sold and run.gold >= E.Worth(sold) and #run.bag < E.BAG or false)
    p.bagTitle:SetText("Bag  " .. #run.bag .. "/" .. E.BAG)
    for i, b in ipairs(p.bag) do b:Set(run.bag[i]) end
    local st = E.Stats(run)
    for k, t in pairs(p.stats) do t:SetText(st[k]) end
    local list, n = E.Known(run)
    local pages = math.ceil(#list / 10)
    local from = (p.page or 0) % pages * 10
    p.hint:SetShown(pages == 1); p.more:SetShown(pages > 1)
    p.more:Label("More (" .. from / 10 + 1 .. " of " .. pages .. ") >")
    for i, r in ipairs(p.rows) do
        local id = list[from + i]
        r:SetShown(id ~= nil)
        if id then
            r.id = id
            -- few abilities get big rows; past eight they close up to fit
            local big = #list <= 8
            if r.big ~= big then
                r.big = big
                local rh, pw = big and 184 or 146, big and 160 or 86
                local function at(t, x, y, w, h, to)
                    t:ClearAllPoints(); t:SetPoint("TOPLEFT", to or r, "TOPLEFT", x, -y); t:SetSize(w, h)
                end
                at(r, 20 + (i - 1) % 2 * 382, 58 + math.floor((i - 1) / 2) * (rh + 6), 378, rh, r:GetParent())
                r.back:SetHeight(rh)
                r.pic:SetSize(pw, big and 104 or 56)
                W.Font(r.now, big and 17 or 14, "")
                at(r.name, pw + 14, 4, 204, 26)
                at(r.now, pw + 14, big and 53 or 30, 378 - pw - 20, big and 80 or 68)
                at(r.rank, big and pw + 14 or 318, big and 30 or 5, big and 200 or 54, 24)
                r.rank:SetJustifyH(big and "LEFT" or "RIGHT")
                at(r.next, 10, rh - 46, 206, 42)
                r.train:ClearAllPoints(); r.train:SetPoint("TOPLEFT", r, "TOPLEFT", 222, -(rh - 45))
            end
            local d, rank = D.CARDS[id], run.ranks[id]
            W.CardArt(r.pic, id)
            r.name:SetText(d.name .. (n[id] > 1 and " x" .. n[id] or ""))
            r.name:SetTextColor(unpack(rank == 3 and W.RANK3 or rank == 2 and W.RANK2 or W.CREAM))
            r.rank:SetText((r.big and "Rank " or "") .. rank .. "/3" .. (r.big and W.Kept(d) or ""))
            local now = E.Text(id, rank, nil, st) .. (not r.big and (d.once and " One use." or d.last and " Lasting." or "") or "")
            local long = #now:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            W.Font(r.now, big and (long > 60 and 13 or 17) or long > 78 and 13 or 15, "")
            r.now:SetText(now)
            local c = E.TrainCost(run, id)
            r.next:SetText(c and table.concat(E.Grows(id, rank, st), "\n") or "Highest rank")
            r.train:SetShown(c ~= nil)
            r.train:Label(c and price(run, c, "Train: ") or "")
            W.Font(r.train.label, c and run.gold < c and 13 or 16)
            r.train:Enable2(c and run.gold >= c or false)
        end
    end
    p.strip:Fill(run)
    p:Show()
end

---------------------------------------------------------------------------
-- The merchant
---------------------------------------------------------------------------
function M.CreateShop(stage)
    local p = page("shop", W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 5))
    back(p, "bg_camp", 0.5)
    lower(p, 300)
    W.Title(p.text, 50, W.GOLD, 40, 16, 800, 62, "LEFT"):SetText("Merchant")
    W.Text(p.text, 19, W.CREAM, 330, 32, 900, 34, "LEFT"):SetText("Click a price to buy. Gear goes straight on, and your old piece goes in your bag.")
    p.items, p.cards, p.tags = {}, {}, {}
    p.out = W.Text(p, 17, W.GOLD, 1070, 474, 440, 50)
    local function buy(kind, i)
        if E.Buy(ns.db.run, kind, i) then ns.Log("buy", kind); ns.Sound("pick"); M.Hold(0.35); M.ShowShop() end
    end
    for k = 1, 3 do
        p.items[k] = itemPanel(p, 40 + (k - 1) * 340, 96)
        p.tags["i" .. k] = W.Button(p, "", 105 + (k - 1) * 340, 532, 200, 52, function() buy("item", k) end)
        p.tags["i" .. k]:SetFrameLevel(12)
    end
    for k = 1, 2 do
        local c = W.Card(p)
        c:SetPoint("TOPLEFT", p, "TOPLEFT", 1080 + (k - 1) * 222, -110)
        c:SetFrameLevel(12)
        c:SetScript("OnEnter", function(self) W.Explain(self) end)
        c:SetScript("OnLeave", function(self) self:Hot(false); GameTooltip:Hide() end)
        p.cards[k] = c
        p.tags["c" .. k] = W.Button(p, "", 1080 + (k - 1) * 222, 412, 198, 52, function() buy("card", k) end)
        p.tags["c" .. k]:SetFrameLevel(12)
    end
    -- services along the bottom, each with what it does
    p.wares = {}
    for i, w in ipairs({{"heal", "health", "Bandages"}, {"oil", "oil", "Weapon oil"}, {"forget", "page", "Forget a card"}}) do
        local f = W.Frame(p, 40 + (i - 1) * 490, 626, 476, 250, 10)
        W.Panel(f, 28)
        W.Icon(f, w[2], 26, 28, 84)
        W.Text(f, 24, W.GOLD, 128, 26, 320, 34, "LEFT"):SetText(w[3])
        f.text = W.Text(f, 18, W.CREAM, 128, 62, 322, 104, "LEFT", "")
        f.text:SetJustifyV("TOP")
        f.buy = W.Button(f, "", 128, 178, 240, 50, function()
            if w[1] ~= "forget" then buy(w[1], M.oil); return end
            M.PickCard("forget", function(id) if E.Forget(ns.db.run, id) then ns.Log("forget", id); ns.Sound("slain"); M.ShowShop() end end, E.FORGET_PRICE)
        end)
        p.wares[w[1]] = f
    end
    M.oil = M.oil or "fire"
    p.kind = W.Button(p.wares.oil, "", 376, 178, 88, 50, function()
        for i, k in ipairs(E.OILS) do if k == M.oil then M.oil = E.OILS[i % #E.OILS + 1]; break end end
        M.ShowShop()
    end, true)
    p.strip = strip(p)
    p.camp = W.Button(p, "Hero and gear", 944, 926, 250, 72, function() M.inCamp = true; M.Refresh() end)
    p.camp:SetFrameLevel(14)
    p.go = W.Button(p, "Move on", 1230, 922, 270, 76, function()
        local run = ns.db.run
        local can, shop = false, run.shop
        for k = 1, 3 do can = can or shop.items[k] and run.gold >= shop.items[k].price end
        for k = 1, 2 do can = can or shop.cards[k] and run.gold >= E.CARD_PRICE end
        local function go() E.NextStep(run); M.Refresh() end
        if not can then go(); return end
        M.Ask("Leave the merchant?", "You have " .. run.gold .. " gold and could still buy something. There is no way back.", "Stay", "Move on", go)
    end)
    p.go:SetFrameLevel(14)
end
function M.ShowShop()
    M.BagFull()
    local p, run = M.shop, ns.db.run
    local s, st = run.shop, E.Stats(run)
    for k = 1, 3 do
        local it = s.items[k]
        p.items[k]:Fill(run, it)
        local b = p.tags["i" .. k]
        b:Label(it and price(run, it.price) or "Sold")
        b:Enable2(it and run.gold >= it.price or false)
    end
    for k = 1, 2 do
        local id = s.cards[k]
        local c, b = p.cards[k], p.tags["c" .. k]
        c:SetShown(id and true or false)
        if id then
            local have = run.ranks[id]
            local rank = E.NewRank(run, id)
            c:Set(id, rank, E.Text(id, rank, nil, st), have and (rank > have and "To Rank " .. rank or "Yours: Rank " .. have) or rank > 1 and "New, at Rank " .. rank or "New ability")
            c:Hot(false)
        end
        b:Label(id and price(run, E.CARD_PRICE) or "Sold")
        b:Enable2(id and run.gold >= E.CARD_PRICE or false)
    end
    local out = (s.cards[1] or s.cards[2]) and E.Pushed(run)
    p.out:SetText(out and "Either one takes the place of one " .. D.CARDS[out].name .. "." or "")
    local function ware(k, text, cost, sold, can)
        local f = p.wares[k]
        f.text:SetText(text)
        f.buy:Label(sold or price(run, cost))
        f.buy:Enable2(not sold and can ~= false and run.gold >= cost)
    end
    ware("heal", run.hp >= run.max and "You are at full health." or "Heal " .. math.min(run.max - run.hp, math.ceil(run.max * 0.25)) .. " health now. You have " .. run.hp .. " of " .. run.max .. ".", E.HEAL_PRICE, s.healed and "Used" or run.hp >= run.max and "Full health")
    local oil = s.oil and M.oil or run.oil
    p.kind:SetShown(s.oil and true or false); p.kind:Label("Change")
    ware("oil", oil and tint(D.SCHOOLS[oil].color, D.SCHOOLS[oil].name) .. " oil: your hits do a quarter more damage to monsters weak to " .. D.SCHOOLS[oil].name .. ", in the next fight only." or "None left.", E.OIL_PRICE, not s.oil and "Sold")
    ware("forget", "Take one card out of your deck. A smaller deck brings your best abilities around sooner.", E.FORGET_PRICE, not s.forget and "Used" or #run.deck <= E.LEAST and "Deck too small")
    p.strip:Fill(run)
    p:Show()
end

---------------------------------------------------------------------------
-- A chance meeting: a few lines and a choice
---------------------------------------------------------------------------
function M.CreateEvent(stage)
    local p = page("event", W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 5))
    back(p, "bg_canyon", 0.7)
    lower(p, 300)
    p.fig = W.Figure(W.Frame(p, 0, 0, W.WIDTH, W.HEIGHT, 7))
    local r = W.Frame(p, 560, 130, 900, 730, 10)
    W.Panel(r, 34)
    p.title = W.Title(r, 44, W.GOLD, 30, 30, 840, 60)
    p.pic = W.Tex(r, "icons", 402, 92, 96, 96)
    p.text = W.Text(r, 22, W.CREAM, 70, 190, 760, 90, "CENTER", "")
    p.options = {}
    for i = 1, 3 do
        local b = W.Button(r, "", 120, 292 + (i - 1) * 138, 660, 74, function()
            M.Hold(0.4)
            if M.event.done then
                if ns.db.run.event.id == "start" then E.Leave(ns.db.run); M.Refresh() else E.Leave(ns.db.run); M.AfterStop() end
            else
                local function choose(id)
                    if E.Choose(ns.db.run, i, id) then ns.Log("choice", ns.db.run.event.id, E.Options(ns.db.run)[i][1], id or ""); ns.Sound("pick"); M.Hold(0.4); M.ShowEvent() end
                end
                local pick = E.Pick(ns.db.run, i)
                if pick then M.PickCard(pick, choose) else choose() end
            end
        end)
        b.gets = W.Text(r, 19, W.GREEN, 70, 369 + (i - 1) * 138, 760, 34, "CENTER", "")
        p.options[i] = b
    end
    p.strip = strip(p)
end
function M.ShowEvent()
    M.BagFull()
    local p, run = M.event, ns.db.run
    local ev = E.Event(run)
    p.scene:Set(run.event.id == "rest" and "bg_camp" or D.Back(run.step))
    p.done = run.event.done
    p.title:SetText(ev.name)
    p.text:SetText(p.done or ev.text)
    if ev.face then W.Pic(p.pic, ev.face); p.pic:SetTexCoord(0, 1, 0, 1)
    else W.Pic(p.pic, "icons"); W.SetIcon(p.pic, ev.icon) end
    for i, b in ipairs(p.options) do
        local o = E.Options(run)[i]
        if p.done then o = i == 1 and {run.event.id == "start" and "Set out" or "Move on", ""} or nil end
        b:SetShown(o ~= nil); b.gets:SetShown(o ~= nil)
        if o then
            b:Label(o[1])
            local gets = o[2]:gsub("Lose %d+ health%.", function(t) return tint(W.RED, t) end):gsub("Stake %d+ gold%.", function(t) return tint(W.RED, t) end):gsub("but %d+ less Health", function(t) return tint(W.RED, t) end)
            if run.event.id == "rest" and i == 1 and not p.done then gets = run.hp >= run.max and "You are at full health." or "Heal " .. E.RestHeals(run) .. " health." end
            local can, why = true, nil
            if not p.done then can, why = E.Can(run, o) end
            if not can and run.event.id == "rest" and i > 1 then why = i == 2 and "Every ability is at its highest rank." or "Your deck can't get any smaller." end
            b.gets:SetText(why and tint(W.RED, why) or gets)
            b:Enable2(can)
        end
    end
    p.fig:Set(run.hero, 290, 880, 1); p.fig:Wear(run.gear); p.fig:Show(true)
    p.strip:Fill(run)
    p:Show()
end

---------------------------------------------------------------------------
-- The end of a run
---------------------------------------------------------------------------
function M.CreateEnd(stage)
    local p = page("finale", W.Frame(stage, 0, 0, W.WIDTH, W.HEIGHT, 5))
    back(p, "bg_boss", 0.6)
    p.fig = W.Figure(W.Frame(p, 0, 0, W.WIDTH, W.HEIGHT, 7))
    local r = W.Frame(p, 600, 190, 820, 620, 10)
    W.Panel(r, 34)
    p.title = W.Title(r, 54, W.GOLD, 20, 34, 780, 70)
    p.body = W.Text(r, 23, W.CREAM, 60, 120, 700, 190, "CENTER", "")
    p.items = {}
    for i = 1, 5 do p.items[i] = W.Item(r, 168 + (i - 1) * 100, 330, 84) end
    p.unlock = W.Text(r, 21, W.GREEN, 50, 424, 720, 72)
    W.Button(r, "New run", 130, 506, 260, 72, function() ns.db.run = nil; M.Refresh() end)
    W.Button(r, "Playtest report", 430, 506, 260, 72, function() M.Report() end)
end
-- One hint after a loss, about whatever would have helped most.
function M.Advice(run)
    local ranks = 0
    for _, n in pairs(run.ranks) do ranks = ranks + n - 1 end
    if canSpend(run) then return "Tip: you still had " .. run.gold .. " gold. Spend it under Hero and gear before each fight." end
    if ranks < 2 then return "Tip: train the abilities you own most copies of. Every copy gets stronger at once." end
    if run.b then
        for _, e in ipairs(run.b.e) do
            local f = D.FOES[e.id]
            if e.hp > 0 and f.weak then
                for _, id in ipairs(run.deck) do
                    if D.CARDS[id].school == f.weak then return "Tip: " .. F.Short(e.id) .. " is weak to " .. D.SCHOOLS[f.weak].name .. ". Your " .. D.CARDS[id].name .. " hits it half as hard again." end
                end
            end
        end
    end
    return "Tip: when the damage coming is high, play Guard first. Point at a card to see what it will do."
end
function M.ShowEnd()
    local p, run = M.finale, ns.db.run
    local won = run.state == "won"
    p.title:SetText(won and "The Bell Wyrm is silent" or "Your run ends here")
    p.title:SetTextColor(unpack(won and W.GOLD or W.RED))
    local h = D.HEROES[run.hero]
    p.body:SetText((won and h.name .. " stands alone on the Shattered Summit." or h.name .. " fell at " .. D.PLACES[run.step] .. ", stop " .. run.step .. " of " .. D.STEPS .. ".")
        .. "\n\nMonsters slain: " .. run.slain .. "\nTurns fought: " .. run.turns .. "\nWar Rank: " .. run.war)
    local k = 0
    for _, slot in ipairs(D.SLOTS) do if run.gear[slot] then k = k + 1; p.items[k]:Set(run.gear[slot]); p.items[k]:Show() end end
    for i = 1, k do p.items[i]:ClearAllPoints(); p.items[i]:SetPoint("TOPLEFT", p.items[i]:GetParent(), "TOPLEFT", 418 - k * 50 + (i - 1) * 100, -330) end
    for i = k + 1, 5 do p.items[i]:Hide() end
    p.unlock:SetText(run.newHero and "Epic hero unlocked: " .. D.HEROES[run.newHero].name .. (run.unlocked and "\nWar Rank " .. run.unlocked .. " unlocked" or "") or run.unlocked and "War Rank " .. run.unlocked .. " unlocked" or not won and M.Advice(run) or "")
    if run.feats then
        local t = {}
        for i, id in ipairs(run.feats) do t[i] = D.CARDS[id].name end
        p.unlock:SetText((p.unlock:GetText() ~= "" and p.unlock:GetText() .. "\n" or "") .. "Feat done: " .. table.concat(t, ", "))
    end
    p.fig:Set(run.hero, 330, 860, 1); p.fig:Wear(run.gear); p.fig:Show(true)
    if won then p.fig:Cheer() end
    p.fig.want, p.fig.alpha = won and 1 or 0.45, won and 1 or 0.45
    p:Show()
end

---------------------------------------------------------------------------
-- Help and the playtest report
---------------------------------------------------------------------------
local TIPS = {
    {"train", "Your turn", "Click ability cards to use them. The gem is the Energy cost, and you have 3 each turn. When you are done, press End turn: the monsters make the moves shown above them."},
    {"phys", "Aim at weak spots", "Click a monster to aim at it, and point at it to see its weak spot and next two moves. A weak spot takes half as much damage again."},
    {"guard", "Stay alive", "Guard stops hits until your next turn, but not Poison. The blinking part of your health bar is what you are about to lose."},
    {"forge", "Get stronger", "Between fights, spend gold under Hero and gear: train abilities and forge gear. Different abilities used in one turn fill the Special meter."},
}
function M.CreateHelp(stage)
    M.help = veil(stage, 94)
    local h = W.Frame(M.help, 308, 130, 920, 740, 95)
    h:EnableMouse(true)
    W.Panel(h, 34)
    W.Title(h, 42, W.GOLD, 30, 30, 860, 54):SetText("How to play")
    for i, t in ipairs(TIPS) do
        local y = 104 + (i - 1) * 118
        W.Icon(h, t[1], 44, y + 6, 80)
        W.Text(h, 23, W.GOLD, 146, y, 730, 30, "LEFT"):SetText(t[2])
        local b = W.Text(h, 18, W.CREAM, 146, y + 30, 736, 82, "LEFT", "")
        b:SetJustifyV("TOP"); b:SetText(t[3])
    end
    W.Text(h, 17, W.DIM, 40, 584, 840, 54, "CENTER", ""):SetText("Keys in a fight: 1 to 8 use a card, 9 and 0 your special moves, Tab aims at the next monster, Space ends your turn. While a fight is open your character does not get these keys. Type /px keys to turn them off.")
    W.Button(h, "Got it", 350, 652, 220, 62, function() M.help:Hide() end)

    local v = veil(stage, 94)
    local n = W.Frame(v, 408, 320, 720, 380, 95) -- see M.Note
    n:EnableMouse(true)
    W.Panel(n, 32)
    n.title = W.Title(n, 32, W.GOLD, 30, 28, 660, 48)
    n.text = W.Text(n, 20, W.CREAM, 40, 84, 640, 200, "CENTER", "")
    if n.text.SetSpacing then n.text:SetSpacing(6) end
    W.Button(n, "Close", 250, 298, 220, 58, function() v:Hide() end)
    M.note, v.title, v.text = v, n.title, n.text
end

-- The menu behind the first button at the top right, there on every page.
function M.CreateMenu(stage)
    M.menu = veil(stage, 93)
    local m = W.Frame(M.menu, 548, 230, 440, 520, 94)
    m:EnableMouse(true)
    W.Panel(m, 32)
    W.Title(m, 40, W.GOLD, 30, 26, 380, 54):SetText("Menu")
    -- hero: who starts the next run, or nothing for the page where a hero is chosen
    local function over(title, text, go, hero)
        local run = ns.db.run
        local function fn()
            ns.Log("gave up", "stop " .. run.step)
            M.inCamp, ns.db.run = nil, nil
            M.hero, M.war = run.hero, run.war
            if hero then M.Begin() else M.Refresh() end
        end
        M.menu:Hide()
        if run.state == "won" or run.state == "lost" then fn() -- nothing left to lose
        else M.Ask(title, text, "Keep playing", go, fn) end
    end
    local function row(i, label, fn) return W.Button(m, label, 50, 98 + (i - 1) * 78, 340, 64, fn) end
    row(1, "Back to the game", function() M.menu:Hide() end)
    M.again = row(2, "Restart", function()
        over("Restart?", "This run is lost. You start again from the first stop as " .. D.HEROES[ns.db.run.hero].name .. ", War Rank " .. ns.db.run.war .. ".", "Restart", true)
    end)
    M.other = row(3, "Choose another hero", function() over("Leave this run?", "Your hero, gear and abilities of this run are lost.", "Leave") end)
    row(4, "How to play", function() M.menu:Hide(); M.help:Show() end)
    row(5, "Close the window", function() M.menu:Hide(); M.Toggle() end)
end
function M.ShowMenu(on)
    M.help:Hide(); M.box:Hide(); M.note:Hide()
    M.again:Enable2(ns.db.run ~= nil); M.other:Enable2(ns.db.run ~= nil)
    M.menu:SetShown(on)
end

function M.Report()
    if not M.report then
        local v = veil(M.stage, 95)
        local p = W.Frame(v, 338, 200, 860, 600, 96)
        p:EnableMouse(true)
        W.Solid(p, 8, 8, 844, 584, 0.03, 0.08, 0.09, 1, "BACKGROUND")
        W.Panel(p, 34, "BORDER")
        W.Text(p, 30, W.GOLD, 30, 22, 800, 40):SetText("Playtest report")
        W.Text(p, 18, W.CREAM, 30, 64, 800, 26, "CENTER", ""):SetText("Press Ctrl+C to copy it, then send it to whoever gave you this build.")
        local box = CreateFrame("EditBox", nil, p)
        box:SetSize(790, 390)
        box:SetPoint("TOPLEFT", p, "TOPLEFT", 36, -104)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetFont(STANDARD_TEXT_FONT, 14, "")
        box:SetClipsChildren(true)
        box:SetScript("OnEscapePressed", function() v:Hide() end)
        v.box = box
        W.Button(p, "Close", 330, 516, 200, 56, function() v:Hide() end)
        M.report = v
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
    if M.shield:IsShown() then
        M.held = M.held - dt
        if M.held <= 0 then M.shield:Hide() end
    end
    local pulse = ns.db.settings.calm and 0.8 or 0.6 + 0.35 * math.sin(M.clock * 3)
    for _, p in ipairs(M.scenic) do if p:IsShown() then p.scene:Tick(ns.db.settings.calm and 0 or dt) end end
    if M.camp:IsShown() then M.camp.fig:Tick(dt)
    elseif M.loot:IsShown() then M.loot.fig:Tick(dt)
    elseif M.event:IsShown() then M.event.fig:Tick(dt)
    elseif M.finale:IsShown() then M.finale.fig:Tick(dt)
    elseif M.road:IsShown() then
        local p = M.road
        local still = ns.db.settings.calm
        p.sky = (p.sky or 0) + (still and 0 or dt)
        for _, b in ipairs(p.nodes[ns.db.run.step]) do
            if b.next then b.glow:SetAlpha(pulse); W.Center(b, p.land, b.cx, b.cy - 4 - (still and 0 or 4 * math.sin(M.clock * 3.4 + b.cy))) end
        end
        for _, d in ipairs(p.dashes) do if d.next then d:SetAlpha(still and 1 or 0.55 + 0.45 * math.sin(d.t * 9 - M.clock * 5)) end end -- light runs along the open paths
        for i, t in ipairs(p.clouds) do
            W.Center(t, p.land, (i * 620 + p.sky * 16) % (LAND + 800) - 400, 200 + i * 397 % 640)
        end
        for i, t in ipairs(p.birds) do
            local at = p.sky * (0.8 + i % 3 * 0.15) + i * 5
            W.Pic(t, math.floor(at * 4) % 7 % 2 == 1 and "bird_down" or "bird")
            W.Center(t, p.land, (i * 470 + at * 60) % (LAND + 200) - 100, 150 + i * 283 % 640 + math.sin(at) * 16)
        end
        p.fig:Tick(dt)
        if p.grab then p.want = nil; scroll(p, p.grab[2] + p.grab[1] - GetCursorPosition() / p:GetEffectiveScale())
        elseif p.want then
            p.want = ns.Clamp(p.want, 0, LAND - W.WIDTH)
            scroll(p, p.scroll + (p.want - p.scroll) * math.min(1, dt * 8))
            if math.abs(p.want - p.scroll) < 1 then p.want = nil end
        end
        if p.walk and not M.box:IsShown() then walk(p, dt) end
    elseif M.heroes:IsShown() then for _, b in pairs(M.heroes.panels) do b.glow:SetAlpha(pulse) end end
end
