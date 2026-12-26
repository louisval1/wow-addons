--[[ Dotkeeper - the setup window (/dot). ]]

local _, DK = ...

local WIDTH, ROW = 560, 38
local GOLD, GREY, GREEN, RED = { 1, 0.82, 0.25 }, { 0.62, 0.62, 0.62 }, { 0.5, 0.83, 0.36 }, { 1, 0.42, 0.35 }
local ui

local function Fill(frame, r, g, b, a)
    local t = frame:CreateTexture(nil, "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

local function Text(parent, font, color)
    local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    if color then t:SetTextColor(unpack(color)) end
    t:SetJustifyH("LEFT")
    return t
end

local function Tip(frame, title, body)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(type(title) == "function" and title() or title)
        local text = type(body) == "function" and body() or body
        if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Finish typing in a cooldown box before its row starts showing another skill
local function DropFocus()
    for _, row in ipairs(ui.rows) do row.cd:ClearFocus() end
end

local function Button(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

local function Check(parent, label, field, tip)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    c.label = Text(c, "GameFontHighlightSmall")
    c.label:SetPoint("LEFT", c, "RIGHT", 2, 0)
    c.label:SetText(label)
    c.field = field
    c:SetScript("OnClick", function(self)
        DK.Active()[field] = self:GetChecked() and true or false
        DK.Refresh()
    end)
    Tip(c, label, tip)
    return c
end

-- Take the spell held on the cursor, from the spellbook or an action bar
local function TakeCursor()
    local kind, a, b, c = GetCursorInfo()
    if kind ~= "spell" then return end
    local id = c or (C_SpellBook and C_SpellBook.GetSpellBookItemInfo and select(2, pcall(function()
        return C_SpellBook.GetSpellBookItemInfo(a, b).spellID
    end)))
    ClearCursor()
    local skill, problem = DK.AddSkill(DK.Active(), id)
    if not skill then DK.Print(problem) end
    DK.Refresh()
end

local function Row(index)
    local row = CreateFrame("Button", nil, ui)
    row:SetSize(WIDTH - 32, ROW - 4)
    row:SetPoint("TOPLEFT", 16, -96 - (index - 1) * ROW)
    Fill(row, 1, 1, 1, 0.05)
    row:SetScript("OnReceiveDrag", TakeCursor)
    row:SetScript("OnMouseUp", TakeCursor)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(28, 28)
    row.icon:SetPoint("LEFT", 3, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.name = Text(row)
    row.name:SetPoint("LEFT", 38, 0)
    row.name:SetWidth(150)
    row.name:SetWordWrap(false)

    local function Move(by)
        DropFocus()
        local list = DK.Active().skills
        local to = index + by
        if list[to] then list[index], list[to] = list[to], list[index]; DK.Refresh() end
    end
    row.remove = Button(row, "X", 24, function()
        DropFocus()
        table.remove(DK.Active().skills, index)
        DK.Refresh()
    end)
    row.remove:SetPoint("RIGHT", -3, 0)
    Tip(row.remove, "Remove")
    row.down = Button(row, "v", 24, function() Move(1) end)
    row.down:SetPoint("RIGHT", row.remove, "LEFT", -2, 0)
    Tip(row.down, "Lower priority")
    row.up = Button(row, "^", 24, function() Move(-1) end)
    row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
    Tip(row.up, "Higher priority")

    row.mode = Button(row, "", 124, function()
        local skill = DK.Active().skills[index]
        for i, mode in ipairs(DK.MODES) do
            if mode == skill.mode then skill.mode = DK.MODES[i % #DK.MODES + 1] break end
        end
        DK.Refresh()
    end)
    row.mode:SetPoint("RIGHT", row.up, "LEFT", -8, 0)
    Tip(row.mode, function() return DK.MODE_LABEL[DK.Active().skills[index].mode] end,
        function() return DK.MODE_HELP[DK.Active().skills[index].mode] .. "\n\nClick to change." end)

    row.cd = CreateFrame("EditBox", nil, row, "InputBoxTemplate")
    row.cd:SetSize(42, 22)
    row.cd:SetPoint("RIGHT", row.mode, "LEFT", -34, 0)
    row.cd:SetAutoFocus(false)
    row.cd:SetMaxLetters(5)
    row.cd:SetJustifyH("CENTER")
    row.sec = Text(row, "GameFontHighlightSmall", GREY)
    row.sec:SetPoint("LEFT", row.cd, "RIGHT", 4, 0)
    row.sec:SetText("sec")
    local function Save(self)
        local skill = DK.Active().skills[index]
        local value = tonumber((self:GetText():gsub(",", ".")))
        if skill and value and value >= 0 and value <= 600 and value ~= skill.cd then
            skill.cd = value
            DK.Refresh()
        elseif skill then
            self:SetText(("%g"):format(skill.cd or 0))
        end
    end
    row.cd:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    row.cd:SetScript("OnEscapePressed", function(self)
        self:SetText(("%g"):format(DK.Active().skills[index].cd or 0))
        self:ClearFocus()
    end)
    row.cd:SetScript("OnEditFocusLost", Save)
    Tip(row.cd, "Built-in cooldown", "Seconds this skill must wait before the key casts it again. "
        .. "For a DoT, enter how long it lasts: 15 for Serpent Sting. 0 makes it a filler.")
    return row
end

-- Keys are caught by a frame that only listens while you are choosing one
local function CaptureKey(button)
    if InCombatLockdown() then DK.Print("You can't change keys in combat.") return end
    button:SetText("Press a key...")
    button:EnableKeyboard(true)
    button:EnableMouseWheel(true)
    button.capturing = true
end

local function EndCapture(button, key)
    button.capturing = false
    button:EnableKeyboard(false)
    button:EnableMouseWheel(false)
    if key == false or InCombatLockdown() then DK.RefreshUI() return end
    DK.SetKey(DK.Active(), key)
end

local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true, UNKNOWN = true }

local function WithModifiers(key)
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

local function CreateUI()
    ui = CreateFrame("Frame", "DotkeeperFrame", UIParent)
    ui:SetSize(WIDTH, 640)
    ui:SetPoint("CENTER")
    ui:SetFrameStrata("HIGH")
    ui:SetMovable(true)
    ui:SetClampedToScreen(true)
    ui:EnableMouse(true)
    ui:RegisterForDrag("LeftButton")
    ui:SetScript("OnDragStart", ui.StartMoving)
    ui:SetScript("OnDragStop", ui.StopMovingOrSizing)
    ui:SetScript("OnReceiveDrag", TakeCursor)
    ui:SetScript("OnMouseUp", TakeCursor)
    Fill(ui, 0.05, 0.06, 0.05, 0.96)
    local line = ui:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    line:SetHeight(3)
    line:SetColorTexture(unpack(GREEN))
    table.insert(UISpecialFrames, "DotkeeperFrame")

    local title = Text(ui, "GameFontNormalLarge", GOLD)
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Dotkeeper")
    local close = CreateFrame("Button", nil, ui, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -8)

    ui.pick = Button(ui, "", 150, function()
        DropFocus()
        local db = DotkeeperDB
        db.active = db.active % #db.rotations + 1
        DK.Refresh()
    end)
    ui.pick:SetPoint("TOPLEFT", 16, -48)
    Tip(ui.pick, "Rotation", "Click to show the next one. Each rotation has its own key.")
    ui.new = Button(ui, "New", 56, function()
        DropFocus()
        DK.NewRotation()
        DotkeeperDB.active = #DotkeeperDB.rotations
        DK.Refresh()
    end)
    ui.new:SetPoint("LEFT", ui.pick, "RIGHT", 4, 0)
    ui.delete = Button(ui, "Delete", 64, function()
        if InCombatLockdown() then DK.Print("You can't delete a rotation in combat.") return end
        DropFocus()
        table.remove(DotkeeperDB.rotations, DotkeeperDB.active)
        DotkeeperDB.active = 1
        DK.Refresh()
    end)
    ui.delete:SetPoint("LEFT", ui.new, "RIGHT", 4, 0)

    ui.key = Button(ui, "", 190, nil)
    ui.key:SetPoint("TOPRIGHT", -16, -48)
    ui.key:RegisterForClicks("AnyUp")
    ui.key:SetScript("OnClick", function(self, mouse)
        if self.capturing then
            local extra = mouse == "MiddleButton" and "BUTTON3" or mouse:match("^Button(%d+)$")
            if extra then EndCapture(self, WithModifiers(extra == "BUTTON3" and extra or "BUTTON" .. extra))
            else EndCapture(self, false) end
        elseif mouse == "RightButton" then
            if not InCombatLockdown() then DK.SetKey(DK.Active(), nil) end
        else
            CaptureKey(self)
        end
    end)
    ui.key:SetScript("OnKeyDown", function(self, key)
        if not self.capturing or MODIFIERS[key] then return end
        EndCapture(self, key ~= "ESCAPE" and WithModifiers(key))
    end)
    ui.key:SetScript("OnMouseWheel", function(self, delta)
        if self.capturing then EndCapture(self, WithModifiers(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")) end
    end)
    ui.key:EnableKeyboard(false)
    ui.key:EnableMouseWheel(false)
    ui.key:SetScript("OnHide", function(self) if self.capturing then EndCapture(self, false) end end)
    Tip(ui.key, "Key", "Click, then press the key to use. Right-click to clear it.")

    local columns = Text(ui, "GameFontNormalSmall", GREY)
    columns:SetPoint("TOPLEFT", 20, -80)
    columns:SetText("Skills, highest priority first")

    ui.rows = {}
    for i = 1, DK.MAX_SKILLS do ui.rows[i] = Row(i) end

    ui.drop = Text(ui, "GameFontNormal", GREY)
    ui.add = CreateFrame("EditBox", nil, ui, "InputBoxTemplate")
    ui.add:SetSize(190, 22)
    ui.add:SetPoint("BOTTOMLEFT", 24, 132)
    ui.add:SetAutoFocus(false)
    local function Add()
        local text = ui.add:GetText():match("^%s*(.-)%s*$")
        if text == "" then return end
        local skill, problem = DK.AddSkill(DK.Active(), tonumber(text) or text)
        if not skill then DK.Print(problem) end
        ui.add:SetText("")
        ui.add:ClearFocus()
        DK.Refresh()
    end
    ui.add:SetScript("OnEnterPressed", Add)
    ui.add:SetScript("OnEscapePressed", ui.add.ClearFocus)
    local addButton = Button(ui, "Add skill", 90, Add)
    addButton:SetPoint("LEFT", ui.add, "RIGHT", 6, 0)
    ui.drop:SetPoint("LEFT", addButton, "RIGHT", 12, 0)
    ui.drop:SetText("or drag it from your spellbook")

    ui.checks = {
        Check(ui, "Auto-attack", "attack", "Starts your auto-attack on an enemy target."),
        Check(ui, "Pet attack", "pet", "Sends your pet at your target."),
        Check(ui, "Pick a target", "target", "Targets the nearest enemy when you have none."),
        Check(ui, "Shift starts over", "shift",
            "Hold Shift with the key to start the rotation from the top, for example after a DoT was resisted. Uses Shift + your key while this is on."),
    }
    for i, c in ipairs(ui.checks) do c:SetPoint("BOTTOMLEFT", 16 + (i - 1) * 128, 100) end

    ui.status = Text(ui, "GameFontHighlightSmall")
    ui.status:SetPoint("BOTTOMLEFT", 20, 50)
    ui.status:SetSize(WIDTH - 40, 46)
    ui.status:SetJustifyV("TOP")
    ui.order = {}
end

local function Status(r, built)
    if DK.HasPendingChanges() then return "Your changes start when combat ends.", GOLD end
    if not built.plan then return DK.ProblemText(built.problem, r), built.problem == "empty" and GREY or RED end
    local parts = {}
    for i, s in ipairs(built.skills) do
        if (s.cd or 0) > 0 and built.plan.gap[i] then
            parts[#parts + 1] = ("%s every %.1f s or more"):format(s.name, built.plan.gap[i])
        end
    end
    for _, i in ipairs(built.plan.missing) do
        parts[#parts + 1] = built.skills[i].name .. " never gets a turn"
    end
    if not r.key then parts[#parts + 1] = "choose a key to start" end
    return #parts > 0 and table.concat(parts, ", ") .. "." or "Ready.", #built.plan.missing > 0 and RED or GREEN
end

function DK.RefreshUI()
    if not ui or not ui:IsShown() then return end
    local r = DK.Active()
    local built = DK.built[r.id] or { skills = {}, problem = "empty" }
    ui.pick:SetText(r.name)
    ui.delete:SetEnabled(#DotkeeperDB.rotations > 1)
    if not ui.key.capturing then
        ui.key:SetText(r.key and "Key: " .. (GetBindingText and GetBindingText(r.key) or r.key) or "Choose a key")
    end
    for i, row in ipairs(ui.rows) do
        local skill = r.skills[i]
        row:SetShown(skill ~= nil)
        if skill then
            local name, icon = DK.Spell(skill.id)
            row.icon:SetTexture(icon or DK.FALLBACK_ICON)
            row.name:SetText(name or ("Spell " .. skill.id))
            row.mode:SetText(DK.MODE_LABEL[skill.mode])
            row.cd:SetShown(skill.mode == "loop")
            row.sec:SetShown(skill.mode == "loop")
            if not row.cd:HasFocus() then row.cd:SetText(("%g"):format(skill.cd or 0)) end
            row.up:SetEnabled(i > 1)
            row.down:SetEnabled(i < #r.skills)
        end
    end
    for _, c in ipairs(ui.checks) do c:SetChecked(r[c.field]) end

    local text, color = Status(r, built)
    ui.status:SetText(text)
    ui.status:SetTextColor(unpack(color))

    -- the planned order, as icons
    local steps = built.plan and built.plan.steps or {}
    local size = math.min(28, math.floor((WIDTH - 32) / math.max(1, #steps)))
    for i = 1, math.max(#steps, #ui.order) do
        local t = ui.order[i]
        if not t then
            t = ui:CreateTexture(nil, "ARTWORK")
            t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            ui.order[i] = t
        end
        t:SetShown(steps[i] ~= nil)
        if steps[i] then
            t:SetSize(size - 1, size - 1)
            t:ClearAllPoints()
            t:SetPoint("BOTTOMLEFT", 16 + (i - 1) * size, 16)
            t:SetTexture(built.skills[steps[i]].icon or DK.FALLBACK_ICON)
        end
    end
end

function DK.ToggleUI()
    if not ui then
        CreateUI()
    else
        ui:SetShown(not ui:IsShown())
    end
    DK.RefreshUI()
end
