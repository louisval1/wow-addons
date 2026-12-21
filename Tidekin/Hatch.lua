-- Tidekin first launch: an egg that hatches after a short wait, then the
-- player names the hatchling. Until then the rest of the window is locked.
local _, ns = ...
local Hatch = {}
ns.Hatch = Hatch

local min, max, sin, pi = math.min, math.max, math.sin, math.pi
local Anim = ns.Anim

local EGG = 8          -- Goods cell with the spotted egg in its nest
local SPLIT = 0.50     -- where the shell cracks, as a fraction of the cell height
local SIZE = 150
local SHAKE_TIME = 1.6 -- hard shaking before the shell pops
local COOLDOWN = 4     -- seconds between helping actions
Hatch.X = -70          -- the nest sits left of centre; the name card goes right

local stage, holder, top, bottom, flash, dialog, edit, hint
local state, stateStart = "egg", 0
local wobbleStart, wobbleStrength = 0, 0
local nextHelp = 0
local onPop, onNamed

local function rotate(t, r)
    if t.SetRotation then t:SetRotation(r) end
end

local function piece(from, to)
    local t = holder:CreateTexture(nil, "ARTWORK")
    t:SetTexture(ns.ART .. "Goods")
    local u, v = (EGG % 4) / 4, math.floor(EGG / 4) / 4
    t:SetTexCoord(u + .002, u + .248, v + .002 + .246 * from, v + .002 + .246 * to)
    return t
end

local function button(parent, text, w, x, y, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 26)
    b:SetPoint("TOP", parent, "TOP", x, y)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(b)
    bg:SetTexture(ns.ART .. "Plaque")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetAllPoints(b)
    label:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    label:SetTextColor(1, .87, .56)
    label:SetText(text)
    b:SetScript("OnClick", fn)
    return b
end

-- stageFrame: the clipped scene frame. floorY: ground height in it.
function Hatch.Create(stageFrame, floorY, popped, named)
    stage, onPop, onNamed = stageFrame, popped, named
    holder = CreateFrame("Frame", nil, stage)
    holder:SetSize(SIZE, SIZE)
    holder:SetPoint("BOTTOM", stage, "BOTTOM", Hatch.X, floorY - 14)
    bottom = piece(SPLIT, 1)
    top = piece(0, SPLIT)
    flash = holder:CreateTexture(nil, "OVERLAY")
    flash:SetTexture(ns.ART .. "Goods")
    Anim.Cell(flash, EGG)
    flash:SetBlendMode("ADD")
    flash:SetAllPoints(holder)
    flash:SetAlpha(0)
    holder.floorY = floorY - 14

    -- Naming card, shown after the hatchling pops out.
    dialog = CreateFrame("Frame", nil, stage)
    dialog:SetSize(226, 116)
    dialog:SetPoint("TOPRIGHT", stage, "TOPRIGHT", -14, -40)
    dialog:SetFrameLevel(stage:GetFrameLevel() + 20)
    local bg = dialog:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(dialog)
    bg:SetTexture(ns.ART .. "Plaque")
    local title = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", dialog, "TOP", 0, -16)
    title:SetSize(200, 18)
    title:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
    title:SetTextColor(1, .87, .56)
    title:SetText("Name your hatchling")
    edit = CreateFrame("EditBox", nil, dialog, "InputBoxTemplate")
    edit:SetSize(116, 22)
    edit:SetPoint("TOP", dialog, "TOP", -36, -40)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(14)
    edit:SetFont(STANDARD_TEXT_FONT, 13, "")
    edit:SetScript("OnEnterPressed", function() Hatch.Confirm() end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    button(dialog, "Random", 66, 64, -38, function()
        edit:SetText(ns.RandomName(edit:GetText()))
    end)
    button(dialog, "That's you!", 120, 0, -70, function() Hatch.Confirm() end)
    hint = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hint:SetPoint("BOTTOM", dialog, "BOTTOM", 0, -16)
    hint:SetSize(226, 14)
    hint:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    hint:SetTextColor(1, .6, .5)
    dialog:Hide()
end

function Hatch.Active(db) return not db.hatched end

function Hatch.Confirm()
    local name, problem = ns.CleanName(edit:GetText())
    if not name then hint:SetText(problem) return end
    edit:ClearFocus()
    dialog:Hide()
    state = "done"
    onNamed(name)
end

local function wobble(strength)
    wobbleStart, wobbleStrength = GetTime(), strength
end

local function help(db, seconds, text)
    local now = GetTime()
    if now < nextHelp then return "Let it rest a moment...", nil end
    nextHelp = now + COOLDOWN
    db.egg.ready = max(time(), db.egg.ready - seconds)
    wobble(1)
    return text, nil
end

-- The four buttons while waiting.
function Hatch.Page(db)
    local action = ns.Pet.Action
    local left = max(0, db.egg.ready - time())
    local info = state ~= "egg" and "Something is happening!" or left > 0 and ("Hatching in " .. ns.Clock(left)) or "It's hatching!"
    return {title = "Egg", info = info, actions = {
        action("Warm", 24, "Cuddle the egg close. Hatches 20 seconds sooner.", function()
            return help(db, 20, "The egg feels warm and snug.")
        end),
        action("Sing", 28, "Hum a tide song. Hatches 10 seconds sooner.", function()
            return help(db, 10, "Something inside taps along!")
        end),
        action("Rock", 27, "Rock the nest gently. Hatches 10 seconds sooner.", function()
            return help(db, 10, "Rock-a-bye, little one.")
        end),
        action("Listen", 15, "Put your ear to the shell.", function()
            wobble(0.5)
            local lines = {"Tap... tap... tap.", "A tiny squeak!", "Something wriggles inside.", "You hear a soft purr."}
            return lines[math.random(#lines)], nil
        end),
    }}
end

-- Runs every frame while the egg exists. Returns false once it is gone.
function Hatch.Update(db, now)
    if state == "done" then
        holder:Hide()
        return false
    end
    holder:Show()
    if state == "egg" then
        flash:SetAlpha(0)
        top:ClearAllPoints()
        top:SetPoint("TOPLEFT", holder, "TOPLEFT")
        top:SetSize(SIZE, SIZE * SPLIT)
        bottom:ClearAllPoints()
        bottom:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT")
        bottom:SetSize(SIZE, SIZE * (1 - SPLIT))
        top:SetAlpha(1)
        bottom:SetAlpha(1)
        local left = db.egg.ready - time()
        -- Little rocks now and then, more often as the egg gets close.
        local every = left > 60 and 5 or left > 20 and 3 or 1.5
        if now - wobbleStart > every then wobble(left > 60 and 0.35 or 0.6) end
        local t = now - wobbleStart
        local r = t < 1 and sin(t * pi * 4) * (1 - t) * 0.12 * wobbleStrength or 0
        rotate(top, r)
        rotate(bottom, r)
        holder:ClearAllPoints()
        holder:SetPoint("BOTTOM", stage, "BOTTOM", Hatch.X + r * 40, holder.floorY)
        if left <= 0 then state, stateStart = "shaking", now end
    elseif state == "shaking" then
        local t = (now - stateStart) / SHAKE_TIME
        local r = sin(now * 38) * 0.06 * (0.4 + t)
        rotate(top, r)
        rotate(bottom, r * 0.6)
        holder:ClearAllPoints()
        holder:SetPoint("BOTTOM", stage, "BOTTOM", Hatch.X + sin(now * 45) * 3 * t, holder.floorY)
        flash:SetAlpha(max(0, t - 0.5) * 1.2)
        if t >= 1 then
            state, stateStart = "popping", now
            onPop()
        end
    elseif state == "popping" then
        local t = now - stateStart
        -- The cap flies up and spins away; the nest half sinks and fades.
        flash:SetAlpha(max(0, 0.6 - t * 2))
        top:ClearAllPoints()
        top:SetPoint("TOPLEFT", holder, "TOPLEFT", -t * 70, t * 260 - t * t * 260)
        rotate(top, -t * 4)
        top:SetAlpha(max(0, 1 - t * 1.1))
        bottom:SetAlpha(max(0, 1 - max(0, t - 0.6) * 1.5))
        if t > 1.4 then
            state = "naming"
            edit:SetText(ns.RandomName())
            hint:SetText("")
            dialog:Show()
        end
    elseif state == "naming" then
        top:SetAlpha(0)
        bottom:SetAlpha(0)
        flash:SetAlpha(0)
    end
    return state ~= "naming"
end

-- True while Pip should stay hidden (before the shell pops).
function Hatch.Hidden() return state == "egg" or state == "shaking" end
function Hatch.State() return state end

function Hatch.Reset(db)
    state = db.hatched and "done" or "egg"
    if dialog then dialog:Hide() end
end
function Hatch.Edit() return edit end
