-- Tidekin window. Layout coordinates are window pixels on the 561 x 701
-- painted plate (Panel), measured from the top left.
--
--   y  40-300  stage: the beach scene. Clips its children, so Pip, the egg,
--              props and speech never spill onto the controls.
--   y 264-298  info strip: page status and action results (Pip stands on it)
--   y 300-380  name plaque, mood and XP bar
--   y 390-445  the four needs
--   y 463-501  tabs           y 508-610  four action buttons
--   y 622-653  page chips: every page of the tab, one click away
local _, ns = ...
local UI = {}
ns.UI = UI

local floor, min, max = math.floor, math.min, math.max
local Pet, Anim = ns.Pet, ns.Anim
local ART = ns.ART
local W, H = 561, 701
local STAGE = {x = 26, y = 40, w = 509, h = 260}
local FLOOR = 36          -- Pip's feet, measured up from the stage bottom
local PET_SIZE = 206
local GOLD = {1, .87, .56}

local db, f, stage, pet, strip, bubble, meter
local tabs, chips, buttons, bars, readouts = {}, {}, {}, {}, {}
local controls = {}
local tab, pageIndex = 1, {1, 1, 1, 1, 1}
local page
local notice, noticeUntil = nil, 0
local portrait = false
local lastLevel
local nextCuddleJoy, nextBubble = 0, 0
local shown = {0, 0, 0, 0, xp = 0}

local TABS = {
    {name = "Care", pages = function(d) return Pet.CarePages(d) end},
    {name = "Play", pages = function(d) return ns.Games.Pages(d) end},
    {name = "Explore", pages = function(d)
        local w = ns.World.Pages(d)
        return {Pet.ShorePage(d), w.voyages, w.festivals}
    end},
    {name = "Shop", pages = function(d) return ns.Home.ShopPages(d) end},
    {name = "Journal", pages = function(d) return ns.Home.JournalPages(d) end},
}

-- Helpers -------------------------------------------------------------------
local function place(region, x, y, w, h, parent)
    region:SetPoint("TOPLEFT", parent or region:GetParent(), "TOPLEFT", x, -y)
    region:SetSize(w, h)
    return region
end

local function label(parent, x, y, w, h, size, justify)
    local t = place(parent:CreateFontString(nil, "OVERLAY", "GameFontNormal"), x, y, w, h)
    t:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    t:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    t:SetShadowOffset(1, -1)
    t:SetWordWrap(false)
    if justify then t:SetJustifyH(justify) end
    return t
end

local function fit(fontString, text, sizes, widths)
    local size = sizes[#sizes]
    for i, limit in ipairs(widths) do
        if #text <= limit then size = sizes[i] break end
    end
    fontString:SetFont(STANDARD_TEXT_FONT, size, "OUTLINE")
    fontString:SetText(text)
end

local function bar(parent, x, y, w, h, r, g, b)
    local t = place(parent:CreateTexture(nil, "ARTWORK"), x, y, w, h)
    t:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    t:SetVertexColor(r, g, b)
    t.full = w
    return t
end

-- Icon numbers: 0-15 Icons, 16-31 Goods, 32-47 Treasures, or a table
-- {sheet=, cell=, tint=}.
local function setIcon(t, icon)
    if type(icon) == "table" then
        t:SetTexture(ART .. icon.sheet)
        Anim.Cell(t, icon.cell)
        local c = icon.tint or {1, 1, 1}
        t:SetVertexColor(c[1], c[2], c[3])
    else
        t:SetTexture(ART .. (icon >= 32 and "Treasures" or icon >= 16 and "Goods" or "Icons"))
        Anim.Cell(t, icon % 16)
        t:SetVertexColor(1, 1, 1)
    end
end

local function tooltip(owner, text, anchor)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:SetText(text, 1, .9, .7, 1, true)
    GameTooltip:Show()
end

function UI.Say(text)
    if not text then return end
    notice, noticeUntil = text, GetTime() + 4.5
end

-- Pip's own words, in a bubble beside the head.
function UI.Bubble(text)
    if not text or db.settings.bubbles == false then return end
    bubble.text:SetText(text)
    bubble.start = GetTime()
end

-- Window ----------------------------------------------------------------------
local function build()
    f = CreateFrame("Frame", "TidekinHome", UIParent)
    f:SetSize(W, H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:Hide()
    table.insert(UISpecialFrames, "TidekinHome")

    f.panel = f:CreateTexture(nil, "BACKGROUND")
    f.panel:SetPoint("TOPLEFT")
    f.panel:SetSize(W, H)
    f.panel:SetTexture(ART .. "Panel")

    local close = place(CreateFrame("Button", nil, f), 510, 4, 44, 42)
    close:SetScript("OnClick", function() f:Hide() end)
    close:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    -- Stage
    stage = place(CreateFrame("Frame", nil, f), STAGE.x, STAGE.y, STAGE.w, STAGE.h)
    if stage.SetClipsChildren then stage:SetClipsChildren(true) end
    stage.props = {}
    -- Habitat props, positioned in stage pixels, behind Pip.
    local spots = {{28, 142, 64}, {404, 186, 58}, {22, 200, 58}, {398, 92, 100}}
    for i, s in ipairs(spots) do
        local t = place(stage:CreateTexture(nil, "BORDER"), s[1], s[2], s[3], s[3])
        t:SetTexture(ART .. "Goods")
        Anim.Cell(t, i + 3)
        stage.props[i] = t
    end
    stage.keepsake = place(stage:CreateTexture(nil, "BORDER"), 112, 22, 40, 40)
    stage.keepsake:SetTexture(ART .. "Treasures")

    pet = Anim.NewPet(stage, PET_SIZE)
    pet.floorY = FLOOR
    pet.frame:SetFrameLevel(stage:GetFrameLevel() + 5)
    pet.frame:SetScript("OnClick", function() UI.Cuddle() end)

    ns.Hatch.Create(stage, FLOOR, function()
        pet:Reset()
        pet.x = ns.Hatch.X
        pet.nextWalk = math.huge
        pet.frame:Show()
        pet.sq = -0.35
        pet:Play("hatch")
    end, function(name)
        db.name, db.hatched, db.born, db.last = name, true, time(), time()
        db.egg = nil
        db.day = nil
        Pet.Tick(db, time())
        ns.Home.Record(db, name .. " hatched!")
        pet:Play("dance")
        -- Walk back to the middle once the welcome dance is done.
        pet.nextWalk = GetTime() + 2.2
        pet.homeX = 0
        UI.Bubble("Hi! I'm " .. name .. "!")
        UI.Say("Click " .. name .. " for a cuddle. Hover any button to learn what it does.")
        UI.Refresh()
    end)

    -- Speech bubble
    bubble = CreateFrame("Frame", nil, stage)
    bubble:SetSize(170, 52)
    bubble:SetFrameLevel(stage:GetFrameLevel() + 10)
    local bg = bubble:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bubble)
    bg:SetTexture(ART .. "Plaque")
    bubble.text = bubble:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bubble.text:SetPoint("CENTER", bubble, "CENTER", 0, 0)
    bubble.text:SetSize(146, 40)
    bubble.text:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    bubble.text:SetTextColor(1, .95, .8)
    bubble.text:SetWordWrap(true)
    bubble.start = -100
    bubble:Hide()


    -- Game card: shows the state of a running mini-game on the right of
    -- the stage while Pip steps aside to watch.
    local card = CreateFrame("Frame", nil, stage)
    card:SetSize(214, 158)
    card:SetPoint("TOPRIGHT", stage, "TOPRIGHT", -12, -56)
    card:SetFrameLevel(stage:GetFrameLevel() + 15)
    local cbg = card:CreateTexture(nil, "BACKGROUND")
    cbg:SetAllPoints(card)
    cbg:SetTexture(ART .. "Plaque")
    card.title = label(card, 10, 12, 194, 20, 14)
    card.big = label(card, 10, 52, 194, 40, 22)
    card.text = label(card, 14, 124, 186, 20, 11)
    card.icons, card.labels = {}, {}
    for i = 1, 8 do
        card.icons[i] = card:CreateTexture(nil, "ARTWORK")
        card.labels[i] = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        card.labels[i]:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
        card.labels[i]:SetTextColor(1, 1, 1)
    end
    card:Hide()
    stage.card = card

    -- Info strip, drawn above the stage so Pip stands on it.
    strip = place(CreateFrame("Frame", nil, f), 66, 262, 430, 36)
    strip:SetFrameLevel(stage:GetFrameLevel() + 30)
    local function slice(x, w, l, r)
        local t = place(strip:CreateTexture(nil, "BACKGROUND"), x, 0, w, 36)
        t:SetTexture(ART .. "Plaque")
        t:SetTexCoord(l, r, 0, 1)
    end
    slice(0, 18, 0, .09)
    slice(18, 394, .09, .91)
    slice(412, 18, .91, 1)
    strip.text = label(strip, 16, 1, 398, 34, 12)
    meter = {
        track = bar(strip, 40, 24, 350, 5, .55, .42, .3),
        zone = bar(strip, 40, 24, 70, 5, .25, 1, .4),
        needle = bar(strip, 40, 20, 4, 13, 1, 1, 1),
    }

    -- Name plaque and progress
    -- Level and shells sit on painted plaques inside the scene; their text
    -- lives on a frame above the stage so Pip never hides it.
    local hud = CreateFrame("Frame", nil, f)
    hud:SetAllPoints(f)
    hud:SetFrameLevel(stage:GetFrameLevel() + 40)
    f.level = label(hud, 45, 58, 85, 28, 16)
    f.wallet = label(hud, 470, 58, 46, 28, 16)
    f.name = label(f, 200, 304, 160, 28, 23)
    f.mood = label(f, 175, 330, 210, 20, 13)
    f.xp = bar(f, 111, 364, 338, 14, .07, .92, .83)
    f.xpText = label(f, 106, 360, 348, 22, 13)
    local colors = {{1, .64, .12}, {1, .29, .4}, {.17, .74, 1}, {.56, .95, .13}}
    for i = 1, 4 do
        local x, y = i % 2 == 1 and 141 or 391, i <= 2 and 399 or 435
        bars[i] = bar(f, x, y, 122, 10, unpack(colors[i]))
        readouts[i] = label(f, x, y - 5, 122, 19, 12)
    end

    -- Tabs
    local edges = {37, 139, 231, 328, 423, 524}
    for i, t in ipairs(TABS) do
        local w = edges[i + 1] - edges[i]
        local b = place(CreateFrame("Button", nil, f), edges[i], 463, w, 38)
        b.bg = b:CreateTexture(nil, "ARTWORK")
        b.bg:SetAllPoints(b)
        b.bg:SetTexture(ART .. "Panel")
        b.text = label(b, 0, 0, w, 38, 16)
        b.text:SetText(t.name)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnClick", function() UI.SetTab(i) end)
        tabs[i] = b
    end

    -- Action buttons
    for i = 1, 4 do
        local b = place(CreateFrame("Button", nil, f), 48 + (i - 1) * 119, 508, 107, 102)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b.icon = place(b:CreateTexture(nil, "ARTWORK"), 20, 6, 67, 67)
        b.text = label(b, 5, 71, 97, 23, 15)
        b:SetScript("OnClick", function() UI.Press(i) end)
        b:SetScript("OnEnter", function(self) if self.tip then tooltip(self, self.tip) end end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        buttons[i] = b
    end

    -- Page chips sit on one long plaque rail that covers the painted footer.
    local rail = place(CreateFrame("Frame", nil, f), 60, 619, 441, 36)
    local function railSlice(x, w, l, r)
        local t = place(rail:CreateTexture(nil, "BACKGROUND"), x, 0, w, 36)
        t:SetTexture(ART .. "Plaque")
        t:SetTexCoord(l, r, 0, 1)
    end
    railSlice(0, 20, 0, .09)
    railSlice(20, 401, .09, .91)
    railSlice(421, 20, .91, 1)
    f.rail = rail
    for i = 1, 5 do
        local c = CreateFrame("Button", nil, rail)
        c.bg = c:CreateTexture(nil, "BACKGROUND")
        c.bg:SetAllPoints(c)
        c.bg:SetTexture(ART .. "Plaque")
        c.text = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        c.text:SetAllPoints(c)
        c.text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
        c.text:SetWordWrap(false)
        c:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        c:SetScript("OnClick", function() UI.SetPage(i) end)
        chips[i] = c
    end

    UI.BuildSizing()
    for _, r in ipairs({f.xp, f.xpText}) do controls[#controls + 1] = r end
    for _, list in ipairs({tabs, buttons, bars, readouts, chips}) do
        for _, r in ipairs(list) do controls[#controls + 1] = r end
    end
    controls[#controls + 1] = f.grip
    controls[#controls + 1] = f.rail

    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta) UI.StepPage(delta > 0 and -1 or 1) end)
    f:SetScript("OnDragStart", function() if not f.resizing then f:StartMoving() end end)
    f:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local x, y = f:GetCenter()
        local s = f:GetScale()
        db.x, db.y = x * s - UIParent:GetWidth() / 2, y * s - UIParent:GetHeight() / 2
    end)
    local refresh = 0
    f:SetScript("OnUpdate", function(_, dt)
        refresh = refresh + dt
        if refresh >= 1 then refresh = 0 UI.Refresh() end
        UI.Animate(dt)
    end)
    f:SetScript("OnShow", function()
        pet:Reset()
        if not db.hatched then pet.x, pet.nextWalk = ns.Hatch.X, math.huge end
        ns.Mini.Sync()
        UI.Refresh()
    end)
    f:SetScript("OnHide", function()
        f.resizing = nil
        if portrait then UI.Portrait(false) end
        ns.Mini.Sync()
    end)
end

-- Resizing and position ------------------------------------------------------
function UI.Place()
    f:ClearAllPoints()
    local scale = min(db.settings.zoom or 1, UIParent:GetHeight() / (H + 20), UIParent:GetWidth() / (W + 20))
    local h = portrait and 300 or H
    local limitX = max(0, (UIParent:GetWidth() - W * scale) / 2)
    local limitY = max(0, (UIParent:GetHeight() - h * scale) / 2)
    local x = ns.Clamp(db.x or 0, -limitX, limitX)
    local y = ns.Clamp(db.y or 0, -limitY, limitY)
    f:SetScale(scale)
    f:SetPoint("CENTER", UIParent, "CENTER", x / scale, y / scale)
end

function UI.BuildSizing()
    local grip = place(CreateFrame("Button", nil, f), 513, 657, 37, 35)
    label(grip, 0, 0, 37, 35, 16):SetText("//")
    grip:SetScript("OnMouseDown", function(_, key)
        if key == "RightButton" then
            db.settings.zoom = 1
            UI.Place()
            return
        end
        local x, y = GetCursorPosition()
        local cx, cy = f:GetCenter()
        local s = f:GetScale()
        f.resizing = {x = x, y = y, zoom = s,
            left = cx * s - UIParent:GetWidth() / 2 - W / 2 * s,
            top = cy * s - UIParent:GetHeight() / 2 + H / 2 * s}
    end)
    grip:SetScript("OnMouseUp", function() f.resizing = nil end)
    grip:SetScript("OnEnter", function(self) tooltip(self, "Drag to resize. Right-click for the default size.", "ANCHOR_TOP") end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.grip = grip
end

local function sizing()
    local r = f.resizing
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then f.resizing = nil return end
    local x, y = GetCursorPosition()
    local delta = ((x - r.x) * W + (r.y - y) * H) / (W * W + H * H) / UIParent:GetEffectiveScale()
    local z = min(1.7, UIParent:GetHeight() / (H + 20), UIParent:GetWidth() / (W + 20), max(.55, r.zoom + delta))
    db.settings.zoom = z
    db.x, db.y = r.left + W / 2 * z, r.top - H / 2 * z
    UI.Place()
end

function UI.Portrait(on)
    portrait = on and true or false
    for _, r in ipairs(controls) do r:SetShown(not portrait) end
    for _, r in ipairs({f.name, f.mood}) do r:SetShown(not portrait) end
    strip:SetShown(not portrait)
    local h = portrait and 300 or H
    f.panel:SetTexCoord(0, 1, 0, h / H)
    f.panel:SetSize(W, h)
    f:SetSize(W, h)
    UI.Place()
    UI.Refresh()
end

-- Navigation -------------------------------------------------------------------
local function pages()
    if ns.Hatch.Active(db) then return {ns.Hatch.Page(db)} end
    return TABS[tab].pages(db)
end

function UI.SetTab(i)
    if ns.Hatch.Active(db) then UI.Say("Your egg needs you first!") return end
    if portrait then return end
    tab = i
    notice = nil
    UI.Refresh()
end

function UI.SetPage(i)
    if ns.Hatch.Active(db) or portrait then return end
    pageIndex[tab] = i
    notice = nil
    UI.Refresh()
end

function UI.StepPage(step)
    if ns.Hatch.Active(db) or portrait then return end
    local n = #pages()
    pageIndex[tab] = (pageIndex[tab] - 1 + step) % n + 1
    notice = nil
    UI.Refresh()
end

function UI.Open(tabIndex, pageNumber)
    if portrait then UI.Portrait(false) end
    if tabIndex and not ns.Hatch.Active(db) then
        tab = tabIndex
        pageIndex[tab] = pageNumber or 1
    end
    f:Show()
    UI.Refresh()
end

-- Actions ------------------------------------------------------------------------
local function afterAction(message, clip)
    if message then UI.Say(message) end
    if clip then pet:Play(clip) end
    local lv = Pet.Level(db)
    if db.hatched and lastLevel and lv > lastLevel then
        UI.Bubble("Level " .. lv .. "! Look how far we've come!")
        ns.Home.Record(db, db.name .. " reached level " .. lv)
        pet.pendingLevel = true
    end
    lastLevel = lv
    UI.Refresh()
end

function UI.Press(i)
    Pet.Tick(db, time())
    local a = page and page.actions[i]
    if not a then return end
    afterAction(a.run())
end

function UI.Cuddle()
    if portrait then UI.Portrait(false) return end
    if not db.hatched then return end
    Pet.Tick(db, time())
    if db.sleep then UI.Bubble("Zzz...") return end
    if not db.tasks.Cuddle then Pet.Reward(db, "Cuddle", 5, 1) end
    -- Joy from cuddles is limited so clicking repeatedly cannot fill the bar.
    if GetTime() >= nextCuddleJoy then
        Pet.Change(db, 2, 3)
        nextCuddleJoy = GetTime() + 30
    end
    UI.Bubble(({"Prrrrp!", "Hehe, that tickles!", "Again! Again!", "I love you!"})[math.random(4)])
    afterAction(nil, "cuddle")
end

-- Drawing ----------------------------------------------------------------------
function UI.Refresh()
    if not f or not f:IsShown() then return end
    if Pet.Tick(db, time()) then pet:Play("wake") UI.Bubble("What a lovely nap!") end
    local hatching = ns.Hatch.Active(db)
    local list = pages()
    local index = hatching and 1 or min(pageIndex[tab], #list)
    if not hatching then pageIndex[tab] = index end
    page = list[index]

    f.level:SetText(hatching and "Egg" or "Level " .. Pet.Level(db))
    f.wallet:SetText(db.shells)
    if hatching then
        f.name:SetText(ns.Hatch.State() == "naming" and "?" or "Mystery egg")
        f.mood:SetText("Warm and cozy")
        f.xpText:SetText("A new friend is on the way")
    else
        fit(f.name, db.name, {23, 17, 13}, {6, 9})
        f.mood:SetText(Pet.Mood(db) .. " " .. Pet.Stage(db))
        f.xpText:SetText(db.xp % 50 .. " / 50 XP")
    end
    if lastLevel == nil then lastLevel = Pet.Level(db) end

    -- Tabs: the plate paints one active and one plain tab; reuse both.
    for i, b in ipairs(tabs) do
        local active = i == tab and not hatching
        local x, w = active and 74 or 276, active and 206 or 187
        b.bg:SetTexCoord(x / 1122, (x + w) / 1122, 926 / 1402, 1002 / 1402)
        b.text:SetAlpha(hatching and .45 or 1)
    end

    -- Chips
    local n = hatching and 0 or #list
    f.rail:SetShown(n > 0 and not portrait)
    local width = n > 0 and min(110, floor((410 - (n - 1) * 6) / n)) or 0
    local start = 280 - (n * width + (n - 1) * 6) / 2
    for i, c in ipairs(chips) do
        local p = list[i]
        c:SetShown(i <= n and not portrait)
        if i <= n then
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", f, "TOPLEFT", start + (i - 1) * (width + 6), -623)
            c:SetSize(width, 28)
            c.text:SetText(p.title)
            local on = i == index
            c.text:SetTextColor(on and 1 or .8, on and .97 or .7, on and .8 or .52)
            c.bg:SetShown(on)
            c.bg:SetVertexColor(.45, 1, .92)
        end
    end

    -- Buttons
    for i, b in ipairs(buttons) do
        local a = page.actions[i]
        b:SetShown(a ~= nil and not portrait)
        if a then
            fit(b.text, a.label, {15, 13, 11}, {7, 9})
            setIcon(b.icon, a.icon)
            b.tip = a.tip
        end
    end

    UI.DrawCard(page.board)

    -- Scene dressing
    for i, t in ipairs(stage.props) do t:SetShown(db.home.placed[i + 4] and true or false) end
    local keep = db.world and db.world.equipped
    stage.keepsake:SetShown(keep ~= nil)
    if keep then Anim.Cell(stage.keepsake, keep - 1) end
    local hour = tonumber(date("%H")) or 12
    local dark = db.sleep or hour >= 20 or hour < 6
    f.panel:SetVertexColor(dark and .82 or 1, dark and .87 or 1, 1)

    -- Strip text: a fresh result first, then the page status, then a need.
    local line = GetTime() < noticeUntil and notice or nil
    if not line then
        line = page.info
        if not line and db.sleep then line = "Napping. Wakes in " .. ns.Clock(db.sleep - time()) end
        if not line and db.home.away then line = "Vacation is on. Needs are paused." end
        if not line then line = Pet.Wish(db) or (db.name .. " is " .. Pet.Mood(db):lower() .. ".") end
    end
    if page.meter then line = page.info end
    strip.text:ClearAllPoints()
    strip.text:SetPoint("TOPLEFT", strip, "TOPLEFT", 16, page.meter and -0 or -1)
    strip.text:SetSize(398, page.meter and 22 or 34)
    fit(strip.text, line or "", {12, 11, 10}, {52, 62})

    -- Occasional wishes from Pip.
    if db.hatched and GetTime() > nextBubble then
        nextBubble = GetTime() + 40
        local wish = Pet.Wish(db)
        if wish then UI.Bubble(wish) end
    end
    ns.Mini.Sync()
end

local function animateBubble(now)
    local t = now - bubble.start
    local life = 4
    if t > life or portrait or stage.card:IsShown() then bubble:Hide() return end
    bubble:Show()
    local a = t < .2 and t / .2 or t > life - .4 and (life - t) / .4 or 1
    bubble:SetAlpha(a)
    -- Beside Pip's face, on whichever side has more room.
    local cx = STAGE.w / 2 + pet.x
    local rise = (1 - Anim.OutBack(min(1, t / .35))) * -10
    bubble:ClearAllPoints()
    if cx < STAGE.w / 2 + 10 then
        bubble:SetPoint("TOPLEFT", stage, "TOPLEFT", min(STAGE.w - 178, cx + 62), -60 + rise)
    else
        bubble:SetPoint("TOPRIGHT", stage, "TOPLEFT", max(178, cx - 62), -60 + rise)
    end
end

function UI.Animate(dt)
    local now = GetTime()
    if f.resizing then sizing() end
    local hatching = not db.hatched
    if hatching or ns.Hatch.State() ~= "done" then ns.Hatch.Update(db, now) end
    local hidden = hatching and ns.Hatch.Hidden()
    pet.frame:SetShown(not hidden)
    if not hidden then
        if pet.pendingLevel and not pet:Busy() then
            pet.pendingLevel = nil
            pet:Play("level")
        end
        local _, mood = Pet.Mood(db)
        if hatching then mood = nil end
        pet:Update(db, now, dt, mood)
    end
    animateBubble(now)

    -- Bars glide to their values instead of jumping.
    for i = 1, 4 do
        shown[i] = Anim.Approach(shown[i], hatching and 0 or db.stats[i], 6, dt)
        bars[i]:SetWidth(max(.1, bars[i].full * shown[i] / 100))
        readouts[i]:SetText(hatching and "" or floor(db.stats[i] + .5))
    end
    shown.xp = Anim.Approach(shown.xp, hatching and 0 or db.xp % 50, 6, dt)
    f.xp:SetWidth(max(.1, f.xp.full * shown.xp / 50))

    local active = page and page.meter and not portrait
    for _, t in pairs(meter) do t:SetShown(active and true or false) end
    if active then
        local pos, zone = page.meter()
        local w = meter.track.full
        meter.zone:SetWidth(w * zone * 2)
        meter.zone:ClearAllPoints()
        meter.zone:SetPoint("TOPLEFT", strip, "TOPLEFT", 40 + w * (.5 - zone), -24)
        meter.needle:ClearAllPoints()
        meter.needle:SetPoint("TOPLEFT", strip, "TOPLEFT", 38 + w * pos, -20)
    end
end

function UI.DrawCard(board)
    local card = stage.card
    if not board or portrait then
        card:Hide()
        pet:SetAnchor(0, 45)
        return
    end
    card:Show()
    pet:SetAnchor(-118, 12)
    card.title:SetText(board.title or "")
    card.big:SetText(board.big or "")
    card.text:SetText(board.text or "")
    local icons = board.icons or {}
    local n = #icons
    local perRow = n > 4 and math.ceil(n / 2) or n
    local size = n > 4 and 36 or 42
    for i = 1, 8 do
        local t, l = card.icons[i], card.labels[i]
        local item = icons[i]
        t:SetShown(item ~= nil)
        l:SetShown(item ~= nil and item.label ~= nil)
        if item then
            local row = i > perRow and 1 or 0
            local col = i - row * perRow
            local inRow = row == 0 and perRow or n - perRow
            local x = 107 - (inRow * (size + 4) - 4) / 2 + (col - 1) * (size + 4)
            local y = (n > 4 and 38 or 50) + row * (size + 4)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", card, "TOPLEFT", x, -y)
            t:SetSize(size, size)
            setIcon(t, item.icon)
            if item.dim then t:SetVertexColor(.42, .42, .5) end
            t:SetAlpha(item.dim and .8 or 1)
            if item.label then
                l:ClearAllPoints()
                l:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, 2)
                l:SetSize(size, 14)
                l:SetText(item.label)
            end
        end
    end
end

function UI.Init(data)
    db = data
    build()
    ns.Hatch.Reset(db)
    UI.Place()
end

function UI.Frame() return f end
function UI.Pet() return pet end
