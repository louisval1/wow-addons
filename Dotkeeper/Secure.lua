--[[ Dotkeeper - the secure buttons the keys click. One key press runs one macro, once.

  Attributes on a button: dk-form<n> = the list used in stance n (0 without its own list), and
  per list s: dk<s>-main, dk<s>-skip, dk<s>-mainany<k>, dk<s>-skipany<k>, dk<s>-move<k>. ]]

local _, DK = ...

-- "Whenever ready" skills get about half the presses, so one that is still on cooldown can't hold
-- up the rotation. Turns are random because a steady press rhythm could otherwise line up with
-- the global cooldown, and the same side would always get the press that counts.
local ON_CLICK = [[
    local list = "dk" .. (self:GetAttribute("dk-form" .. (GetShapeshiftForm() or 0)) or 0) .. "-"
    local held = IsAltKeyDown() and "ALT" or IsControlKeyDown() and "CTRL" or IsShiftKeyDown() and "SHIFT"
    local text
    if held and held == self:GetAttribute("dk-move") then
        local n = self:GetAttribute(list .. "moves") or 0
        text = n > 0 and self:GetAttribute(list .. "move" .. random(n))
    else
        local order = held and held == self:GetAttribute("dk-skip") and "skip" or "main"
        local n = self:GetAttribute(list .. "any") or 0
        text = self:GetAttribute(list .. order)
        if n > 0 and (text == "" or random(2) == 1) then
            text = self:GetAttribute(list .. order .. "any" .. random(n))
        end
    end
    self:SetAttribute("macrotext", text or "")
]]
DK.ON_CLICK = ON_CLICK

local buttons = {}
local binder = CreateFrame("Frame", "DotkeeperBinder")

local function Button(id)
    local b = buttons[id]
    if b then return b end
    b = CreateFrame("Button", "DotkeeperButton" .. id, nil,
        "SecureActionButtonTemplate,SecureHandlerBaseTemplate")
    b:SetAttribute("type", "macro")
    b:SetAttribute("useOnKeyDown", true)
    b:RegisterForClicks("AnyDown")
    b:WrapScript(b, "OnClick", ON_CLICK)
    -- after the cast, and only for the bar: which rotation is in use
    b:HookScript("OnClick", function() DK.pressed = id end)
    buttons[id] = b
    return b
end

local function SetList(b, slot, built)
    local name = "dk" .. slot .. "-"
    b:SetAttribute(name .. "main", built.main)
    b:SetAttribute(name .. "skip", built.skip)
    b:SetAttribute(name .. "any", #built.mainAny)
    b:SetAttribute(name .. "moves", #built.move)
    for n in ipairs(built.mainAny) do
        b:SetAttribute(name .. "mainany" .. n, built.mainAny[n])
        b:SetAttribute(name .. "skipany" .. n, built.skipAny[n])
    end
    for n, text in ipairs(built.move) do b:SetAttribute(name .. "move" .. n, text) end
end

-- Modifiers only work with a key that has none of its own
function DK.CanUseModifiers(r)
    return r.key == nil or not r.key:find("%-.")
end

function DK.SyncSecure()
    if InCombatLockdown() then return end
    ClearOverrideBindings(binder)
    for _, r in ipairs(DotkeeperDB.rotations) do
        local b, built = Button(r.id), DK.built[r.id]
        for index = 0, 10 do b:SetAttribute("dk-form" .. index, 0) end
        SetList(b, 0, built.general)
        for index, list in pairs(built.forms) do
            b:SetAttribute("dk-form" .. index, index)
            SetList(b, index, list)
        end
        b:SetAttribute("dk-skip", r.mods.skip)
        b:SetAttribute("dk-move", r.mods.move)
        if r.key and not built.empty then
            SetOverrideBindingClick(binder, true, r.key, b:GetName(), "LeftButton")
            if DK.CanUseModifiers(r) then
                for _, modifier in pairs(r.mods) do
                    SetOverrideBindingClick(binder, true, modifier .. "-" .. r.key, b:GetName(), "LeftButton")
                end
            end
        end
    end
end

function DK.SetKey(r, key)
    for _, other in ipairs(DotkeeperDB.rotations) do
        if other ~= r and other.key == key then other.key = nil end
    end
    r.key = key
    DK.Refresh()
end

-- One modifier does one thing
function DK.SetModifier(r, what, modifier)
    for other, used in pairs(r.mods) do
        if used == modifier then r.mods[other] = nil end
    end
    r.mods[what] = modifier
    DK.Refresh()
end
