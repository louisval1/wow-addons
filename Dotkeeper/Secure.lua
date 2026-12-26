--[[ Dotkeeper - the secure buttons the keys click. One key press runs one macro, once.
  With "Whenever ready" skills, presses take turns between the rotation and those skills,
  so one that is still on cooldown can never hold up the rotation. ]]

local _, DK = ...

-- Random turns rather than strict ones: a steady press rhythm could otherwise line up with
-- the global cooldown so that the same side always got the press that counts.
local ON_CLICK = [[
    local n = self:GetAttribute("dk-any") or 0
    if n == 0 then return end
    if random(2) == 1 then
        self:SetAttribute("macrotext", self:GetAttribute("dk-main"))
    else
        self:SetAttribute("macrotext", self:GetAttribute("dk-any" .. random(n)))
    end
]]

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
    buttons[id] = b
    return b
end

function DK.SyncSecure()
    if InCombatLockdown() then return end
    ClearOverrideBindings(binder)
    for _, r in ipairs(DotkeeperDB.rotations) do
        local b, built = Button(r.id), DK.built[r.id]
        b:SetAttribute("macrotext", built.main)
        b:SetAttribute("dk-main", built.main)
        b:SetAttribute("dk-any", #built.any)
        for n, text in ipairs(built.any) do b:SetAttribute("dk-any" .. n, text) end
        if r.key and (built.main ~= "" or #built.any > 0) then
            SetOverrideBindingClick(binder, true, r.key, b:GetName(), "LeftButton")
            if r.shift and not r.key:find("%-.") then
                SetOverrideBindingClick(binder, true, "SHIFT-" .. r.key, b:GetName(), "LeftButton")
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
