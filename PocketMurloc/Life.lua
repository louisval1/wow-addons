-- Pocket Murloc: the murloc's inner life. Bond, secret tastes, a diary that
-- writes itself, murloc chatter, mailbox gifts and murloc tooltips.
local ADDON, ns = ...
local Life = {}
ns.Life = Life
local Sim, Art = ns.Sim, ns.Art
local rand = math.random

local function S() return ns.Screens.S end
local function shown() return S().screen and ns.Device.frame and ns.Device.frame:IsShown() end
local function nameOf(p) return p.name or "Your murloc" end

---------------------------------------------------------------- diary
-- Short dated entries, newest last. once = a key so a milestone is only
-- written the first time.
Life.DIARY_MAX = 60
function Life.Write(p, text, once)
    if not p or p.stage == "dead" then return end
    p.diary = p.diary or {}
    p.diaryKeys = p.diaryKeys or {}
    if once then
        if p.diaryKeys[once] then return end
        p.diaryKeys[once] = true
    end
    table.insert(p.diary, {t = time(), age = p.age or 0, text = text})
    while #p.diary > Life.DIARY_MAX do table.remove(p.diary, 2) end -- keep the very first entry
end

ns.On("HATCH", function(p)
    if not ns.db then return end
    local v = Sim.Variant(p)
    Life.Write(p, "Hatched from a " .. v.name .. " egg" .. (p.shiny and ", and sparkly too!" or "!"), "hatch")
end)
ns.On("NAMED", function(p) Life.Write(p, "Got a name: " .. p.name .. ".", "named") end)
ns.On("EVOLVE", function(p, from, to)
    if to == "adult" then Life.Write(p, "Grew up into a " .. Sim.FORMS[p.form].name .. "!")
    else Life.Write(p, "Grew into a " .. Sim.STAGES[to].title .. ".") end
end)
ns.On("TRICK", function(p, key) Life.Write(p, "Learned to " .. key .. "!", "trick:" .. key) end)
ns.On("BOND", function(p, lvl)
    Life.Write(p, "We're " .. (({"strangers", "friends", "buddies", "best friends"})[lvl]) .. " now.", "bond" .. lvl)
end)
ns.On("WISH_END", function(p, ok) if ok then Life.Write(p, "A wish came true!", "wish") end end)
ns.On("MATED", function(p) Life.Write(p, "Paired up with " .. (p.mate and p.mate.name or "a friend") .. ".") end)
ns.On("VISIT", function(f) if ns.db then Life.Write(ns.db.pet, (f.petName or "A murloc") .. " came to visit.", "visit") end end)
ns.On("REALFOOD", function(p, e) Life.Write(p, "Ate a real " .. (e.name or "fish") .. "!", "real") end)
ns.On("GAME", function(key, won)
    if won and ns.db then Life.Write(ns.db.pet, "Won " .. (ns.Games.NAME[key] or "a game") .. " for the first time.", "won:" .. key) end
end)
ns.On("SICK", function(p) Life.Write(p, "Felt sick. Medicine helped.", "sick") end)

---------------------------------------------------------------- care counters (for weekly quests)
ns.On("CARE", function(p, kind)
    if not ns.db then return end
    local s = ns.db.stats
    if kind == "pat" then s.pats = (s.pats or 0) + 1
    elseif kind == "train" then s.lessons = (s.lessons or 0) + 1
    elseif kind == "feed" then s.feeds = (s.feeds or 0) + 1 end
    if ns.Quests then ns.Quests.Check() end
end)

---------------------------------------------------------------- tastes
ns.On("TASTE", function(p, how, key, first)
    local food = Sim.FOOD[key]
    if first then
        Life.Write(p, (how == "love" and "Found my favourite food: " or "Tried ") .. food.name
            .. (how == "love" and "!" or ". Never again."), "taste:" .. how)
    end
    if not shown() then return end
    local a, Sc = S().actor, ns.Screens
    if how == "love" then
        S().fx:Burst("heart", a.x, Sc.GROUND + 70, 8, {speed = 60, size = 14, life = 1.3, gravity = -10, lift = 30})
        Sc.Toast(first and (nameOf(p) .. " LOVES " .. food.name .. "! (Info page)") or "Mrgl! Favourite food!", 3.5)
        if ns.World then ns.World.Voice("happy") end
    else
        Sc.Toast(first and (nameOf(p) .. " hates " .. food.name .. "! (Info page)") or "Yuck! Not that again...", 3.5)
        S().tw:Add(0.01, function() end, function()
            a:SetPose("angry")
            S().fx:Emit({kind = "2:anger", x = a.x + 22 * a.facing, y = Sc.GROUND + 80, vy = 8, life = 1, size = 18})
            Sc.BusyFor(1.2)
        end, 1.4)
    end
end)

---------------------------------------------------------------- chatter
local MRGL = {"Mrgl mrgl!", "Mrglglglgl!", "Mrrrgll?", "Grrml mrgl...", "Mmmrrrglll!", "Rwlrwlrwlrwl!",
              "Mrgl? Mrgl!", "Mlblblbl...", "Glrrgl gl!", "Mrrrrgl mgl mgl!"}

-- Something to say right now: the murloc words and what they mean.
function Life.Line(p)
    local lines = {}
    local function add(t, w) for _ = 1, w or 1 do lines[#lines + 1] = t end end
    local st = Sim.STAGES[p.stage]
    if p.hunger < 1.5 then add("My tummy is rumbling...", 3); add("Is it fish time yet?", 2) end
    if p.happy < 1.5 then add("Play with me?", 3); add("I'm so bored...", 2) end
    if st and p.awakeFor > st.awake * 0.8 then add("Yawn... so sleepy...", 2) end
    if p.knowLikes then add("I dream of " .. Sim.FOOD[p.likes].name .. "!") 
    elseif p.stage ~= "baby" then add("I wonder what my favourite food is...") end
    local W = ns.World and ns.World.state or {}
    if (W.night or 0) > 0.5 then add("The stars are pretty tonight."); add("It's getting late!") end
    if ns.World and ns.World.SNOW[W.zone or 0] then add("Brrr! My fins are freezing!", 2) end
    if ns.World and ns.World.RAIN[W.zone or 0] then add("Rain! Just like home!", 2) end
    if ns.World and ns.World.DARK[W.zone or 0] then add("I don't like these woods...", 2) end
    if W.holiday then add("Happy " .. W.holiday.name .. "!", 2) end
    if p.memZone then add("I miss " .. p.memZone .. "..."); add("Remember " .. p.memZone .. "?") end
    local lvl = Sim.BondLevel(p)
    if lvl >= 4 then add("You're my best friend!", 2) elseif lvl >= 3 then add("I'm glad you're here.") end
    if ns.Net and #ns.Net.List() > 0 then add("I hear another murloc nearby!") end
    if p.stage == "adult" then add("Back in my day, eggs were bigger.") end
    if p.hat then add("Do you like my hat?") end
    add("Life is good!"); add("Did you see that fish?"); add("Mrgl means hello!")
    add("One day I'll be a big murloc!"); add("Let's go to the coast!")
    return MRGL[rand(#MRGL)], lines[rand(#lines)]
end

local function buildSay()
    local screen = S().screen
    local f = CreateFrame("Frame", nil, screen)
    f:SetFrameLevel(screen:GetFrameLevel() + 7)
    -- the painted bubble (fx cell 13) stretched round the words; its tail
    -- points down-left at the murloc
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    ns.Art.Fx2(f.bg, "speech")
    f.bg:SetPoint("TOPLEFT", f, "TOPLEFT", -16, 12)
    f.bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 16, -22)
    f.mrgl = ns.Screens.Text(f, 11, "OVERLAY", 0.22, 0.12, 0.06)
    f.mrgl:SetFont(STANDARD_TEXT_FONT, 11, ""); f.mrgl:SetShadowOffset(0, 0)
    f.mrgl:SetPoint("TOP", f, "TOP", 0, -5)
    f.tr = ns.Screens.Text(f, 9, "OVERLAY", 0.25, 0.3, 0.45)
    f.tr:SetFont(STANDARD_TEXT_FONT, 9, ""); f.tr:SetShadowOffset(0, 0)
    f.tr:SetPoint("TOP", f.mrgl, "BOTTOM", 0, -2)
    f:Hide()
    S().say = f
    return f
end

function Life.Say(m, t, secs)
    local f = S().say or buildSay()
    local tr = ns.db.settings.translate and t or nil
    f.mrgl:SetText(m)
    f.tr:SetText(tr and ("\"" .. tr .. "\"") or "")
    -- the painted bubble is an oval: leave room so words stay inside its rim
    local w = math.max(f.mrgl:GetStringWidth(), tr and f.tr:GetStringWidth() or 0) + 40
    f:SetSize(math.min(ns.Screens.W - 40, w), tr and 40 or 22)
    f.left = secs or 4.5
    f:Show()
end

local brain = {chat = 25, trick = 50}
function Life.Update(dt)
    local Sc = ns.Screens
    local s = S()
    local p = ns.db.pet
    local f = s.say
    -- keep the chatter bubble over the head; hide it for menus, games and needs
    if f and f:IsShown() then
        f.left = f.left - dt
        local blocked = s.ov:IsShown() or s.game or s.bubble:IsShown() or not Sim.Awake(p)
        if f.left <= 0 or blocked then f:Hide()
        else
            local a = s.actor
            local x = ns.Clamp(a.x, f:GetWidth() / 2 + 18, Sc.W - f:GetWidth() / 2 - 18)
            local y = math.min(Sc.GROUND + a.y + Sc.PET_SIZE * a.scale * 0.86, Sc.H - 30 - f:GetHeight())
            f:ClearAllPoints()
            f:SetPoint("BOTTOM", s.screen, "BOTTOMLEFT", x, y)
            f:SetAlpha(math.min(1, f.left * 3))
        end
    end
    if not Sim.Awake(p) or s.ov:IsShown() or s.game or Sc.Busy() or s.visit then return end
    brain.chat = brain.chat - dt
    if brain.chat <= 0 then
        brain.chat = 45 + rand() * 50
        if ns.db.settings.chatter and not s.bubble:IsShown() then
            local m, t = Life.Line(p)
            Life.Say(m, t)
            if ns.World then ns.World.Voice("happy") end
        end
    end
    -- buddies show off little idle tricks of their own
    local lvl = Sim.BondLevel(p)
    brain.trick = brain.trick - dt
    if brain.trick <= 0 then
        brain.trick = 40 + rand() * 40
        if lvl >= 3 and s.actor.mode == "idle" then
            local a = s.actor
            if lvl >= 4 and rand() < 0.5 then
                a:Do("dance"); Sc.BusyFor(1.8)
            else
                a:SetPose("happy"); a:Do("hop", {hops = 2}); Sc.BusyFor(1.2)
            end
            s.fx:Burst("sparkle", a.x, Sc.GROUND + 50, 5, {speed = 40, size = 10, life = 0.8, gravity = 0, add = true})
        end
    end
end

-- Coming back: a friend runs over and waves; a best friend brings hearts.
ns.On("DEVICE_SHOWN", function()
    if not ns.db or not S().screen then return end
    local p = ns.db.pet
    local lvl = Sim.BondLevel(p)
    local now = GetTime()
    if lvl < 2 or not Sim.Awake(p) or (Life.lastGreet and now - Life.lastGreet < 120) then return end
    Life.lastGreet = now
    S().tw:Add(0.01, function() end, function()
        local s, Sc = S(), ns.Screens
        if s.ov:IsShown() or s.game or Sc.Busy() then return end
        local a = s.actor
        a:WalkTo(Sc.W / 2)
        s.tw:Add(0.01, function() end, function()
            a.facing = 1
            a:Do("wave")
            Sc.BusyFor(1.6)
            if lvl >= 4 then
                s.fx:Burst("heart", a.x, Sc.GROUND + 80, 6, {speed = 50, size = 14, life = 1.2, gravity = -10, lift = 30})
            end
            if ns.World then ns.World.Voice("happy") end
        end, 0.9)
    end, 0.5)
end)

---------------------------------------------------------------- mailbox gifts
Life.GIFTS = {
    {key = "pinkpearl", name = "Pink Pearl",        shells = 12, art = 1},
    {key = "starfish",  name = "Starfish",          shells = 5,  art = 2},
    {key = "bottle",    name = "Message in a Bottle", shells = 6, art = 3},
    {key = "coin",      name = "Old Gold Coin",     shells = 10, art = 4},
    {key = "seaglass",  name = "Sea Glass",         shells = 4,  art = 5},
    {key = "crab",      name = "Empty Crab Shell",  shells = 3,  art = 6},
    {key = "bracelet",  name = "Kelp Bracelet",     shells = 4,  art = 7, candy = true},
    {key = "ring",      name = "Little Gold Ring",  shells = 15, art = 8},
}
-- The gift pops up over the murloc's head for a moment.
function Life.ShowGift(g)
    local s = S()
    if not s.giftTex then
        s.giftTex = s.screen:CreateTexture(nil, "OVERLAY", nil, 2)
    end
    local t = s.giftTex
    ns.Art.Gift(t, g.art)
    local a = s.actor
    local x, y = a.x, ns.Screens.GROUND + a.y + ns.Screens.PET_SIZE * a.scale * 0.95
    t:ClearAllPoints()
    t:SetPoint("BOTTOM", s.screen, "BOTTOMLEFT", x, y)
    t:Show()
    s.tw:Add(0.35, function(k) local z = 44 * ns.EaseOutBack(k); t:SetSize(math.max(1, z), math.max(1, z)) end, function()
        s.tw:Add(2.2, function(k) t:SetAlpha(1 - math.max(0, k - 0.7) / 0.3) end, function() t:Hide(); t:SetAlpha(1) end)
    end)
    if s.fx then s.fx:Burst("2:shiny", x, y + 22, 6, {speed = 50, size = 12, life = 1, gravity = 0}) end
end

function Life.MailGift(roll)
    local db = ns.db
    local p = db.pet
    db.stats.mailVisits = (db.stats.mailVisits or 0) + 1
    if p.stage ~= "teen" and p.stage ~= "adult" or p.asleep or not p.name then return end
    local today = date("%Y-%m-%d")
    if db.mailDay == today then return end
    db.mailDay = today
    if (roll or rand()) > 0.6 then return end
    local g = Life.GIFTS[rand(#Life.GIFTS)]
    db.gifts[g.key] = (db.gifts[g.key] or 0) + 1
    ns.AddShells(g.shells)
    if g.candy then db.pantry.candy = (db.pantry.candy or 0) + 1 end
    ns.Awards.Bump("mailGifts")
    ns.Print(nameOf(p) .. " found a gift by the mailbox: " .. g.name .. "! +" .. g.shells .. " shells"
        .. (g.candy and " and a Coral Candy" or "") .. ".")
    Life.Write(p, "Found a " .. g.name .. " by a mailbox.", "mail:" .. g.key)
    if shown() then
        ns.Screens.Toast("A gift: " .. g.name .. "!", 3)
        Life.ShowGift(g)
    end
    ns.Sound("good")
    return g
end

---------------------------------------------------------------- tooltips
-- Hovering a player who has Pocket Murloc shows their murloc.
function Life.TooltipLine(name)
    if not ns.db or not name then return end
    if name == UnitName("player") then
        local p = ns.db.pet
        if p.stage == "egg" or p.stage == "dead" or not p.name then return end
        return p.name .. " the " .. Sim.Variant(p).name .. " " .. Sim.Title(p) .. (p.shiny and " *" or "")
    end
    local f = ns.Net.friends[name]
    if not f or f.petName == "" then return end
    if f.sheet == "egg" then return "a " .. Sim.VARIANTS[f.variant].name .. " egg" end
    return f.petName .. " the " .. Sim.VARIANTS[f.variant].name .. " " .. (f.title ~= "" and f.title or "murloc") .. (f.shiny and " *" or "")
end

local function onTooltipUnit(tip)
    if not tip.GetUnit then return end
    local ok, _, unit = pcall(tip.GetUnit, tip)
    if not ok then return end
    -- world tooltips can carry a secret unit token: the mouseover is the same unit
    if not ns.Usable(unit) then unit = "mouseover" end
    if not ns.UnitSafe(UnitIsPlayer, unit) then return end
    local name = ns.UnitSafe(UnitName, unit)
    if not name then return end
    local line = Life.TooltipLine(name)
    if line then tip:AddLine("|cff33ddccMurloc:|r " .. line, 0.9, 0.95, 1); tip:Show() end
end

Life.OnTooltipUnit = onTooltipUnit

---------------------------------------------------------------- events
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("MAIL_SHOW")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tip)
                if tip == GameTooltip then onTooltipUnit(tip) end
            end)
        elseif GameTooltip and GameTooltip.HookScript and (not GameTooltip.HasScript or GameTooltip:HasScript("OnTooltipSetUnit")) then
            GameTooltip:HookScript("OnTooltipSetUnit", onTooltipUnit)
        end
        return
    end
    if not ns.db then return end
    if event == "MAIL_SHOW" then
        Life.MailGift()
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        local p = ns.db.pet
        local z = GetRealZoneText and GetRealZoneText()
        if z and z ~= "" and z ~= p.lastZone then
            if p.lastZone then p.memZone = p.lastZone end
            p.lastZone = z
        end
    end
end)
