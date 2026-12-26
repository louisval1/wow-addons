--[[ Dotkeeper - the window (/dot): frame, side menu and the Skills page. ]]

local _, DK = ...

local W = DK.W
local C = W.COLORS

local WIDTH, HEIGHT, SIDE = 880, 620, 200
local PAD = 20
local INNER = WIDTH - SIDE - PAD * 2      -- width of a page's content
local ROW = 46
local LABELS = 112                         -- room for the names beside the cast order
DK.INNER, DK.PAGE_HEIGHT = INNER, HEIGHT - 60

local ui
DK.pages = {}        -- name -> { title, create = function(frame), refresh = function() }

function DK.Window() return ui end

------------------------------------------------------------------------
-- Pop-ups: a small menu, and sheets that slide over the page
------------------------------------------------------------------------
-- items = { { title, text, onClick, on = is it the current one } }
function DK.OpenMenu(anchor, width, items)
    local m = ui.menu
    if not m then
        m = CreateFrame("Button", nil, ui)          -- covers the window: a click elsewhere closes it
        m:SetAllPoints(ui)
        m:SetFrameLevel(ui:GetFrameLevel() + 60)
        m:RegisterForClicks("AnyUp")
        m:SetScript("OnClick", m.Hide)
        m.box = CreateFrame("Frame", nil, m)
        m.box:EnableMouse(true)
        W.Shape(m.box, "Shadow", { 0, 0, 0 }, 0.6, 32, "BACKGROUND", 18)
        W.Shape(m.box, "Round", C.hover, 1, 8, "BORDER")
        m.items = {}
        ui.menu = m
    end
    local y = -6
    for i = 1, math.max(#items, #m.items) do
        local item, b = items[i], m.items[i]
        if item and not b then
            b = CreateFrame("Button", nil, m.box)
            b.shape = W.Shape(b, "Round", C.line, 0, 6)
            b.title = W.Text(b, 12, C.text, true)
            b.title:SetPoint("TOPLEFT", 10, -8)
            b.text = W.Text(b, 11, C.sub)
            b.text:SetPoint("TOPLEFT", 10, -25)
            b.check = W.Icon(b, "Check", 14, C.accent)
            b.check:SetPoint("TOPRIGHT", -10, -8)
            b:SetScript("OnEnter", function(self) self.shape:SetColor(C.line, 1) end)
            b:SetScript("OnLeave", function(self) self.shape:SetColor(C.line, 0) end)
            m.items[i] = b
        end
        if b then b:SetShown(item ~= nil) end
        if item then
            b.shape:SetColor(C.line, 0)
            b.title:SetText(item[1])
            b.text:SetWidth(width - 32)
            b.text:SetText(item[2] or "")
            b.check:SetShown(item.on or false)
            local height = item[2] and 34 + math.ceil(b.text:GetStringHeight()) or 30
            b:SetSize(width - 12, height)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 6, y)
            b:SetScript("OnClick", function() m:Hide(); item[3]() end)
            y = y - height - 2
        end
    end
    m.box:SetSize(width, -y + 4)
    m.box:ClearAllPoints()
    -- open upwards when there is no room below
    local low = anchor:GetBottom() and ui:GetBottom() and anchor:GetBottom() - ui:GetBottom() < -y + 16
    if low then m.box:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 4)
    else m.box:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4) end
    m:Show()
end

-- A sheet covers the page area. Returns it with .body to fill, a title and a Done button.
function DK.CreateSheet(title, sub)
    local s = CreateFrame("Frame", nil, ui)
    s:SetPoint("TOPLEFT", SIDE, 0)
    s:SetPoint("BOTTOMRIGHT")
    s:SetFrameLevel(ui:GetFrameLevel() + 30)
    s:EnableMouse(true)
    s:EnableMouseWheel(true)
    W.Shape(s, "Round", C.window, 1, 12)
    s.title = W.Text(s, 18, C.text, true)
    s.title:SetPoint("TOPLEFT", PAD, -18)
    s.title:SetText(title)
    s.sub = W.Text(s, 12, C.sub)
    s.sub:SetPoint("TOPLEFT", PAD, -44)
    s.sub:SetWidth(INNER - 110)
    s.sub:SetText(sub)
    s.done = W.Button(s, "Done", 90, "main", function() s:Hide() end)
    s.done:SetPoint("TOPRIGHT", -PAD, -20)
    s:Hide()
    return s
end

------------------------------------------------------------------------
-- Choosing a key
------------------------------------------------------------------------
local NOT_KEYS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LMETA = true, RMETA = true, UNKNOWN = true }

local function WithModifiers(key)
    return (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

function DK.KeyName(key)
    return key and (GetBindingText and GetBindingText(key) or key) or nil
end

function DK.CreateKeyButton(parent, width, kind)
    local b = W.Button(parent, "", width, kind or "plain")
    b:RegisterForClicks("AnyUp")
    b:EnableKeyboard(false)
    b:EnableMouseWheel(false)
    local function Stop(key)
        b.listening = false
        b:EnableKeyboard(false)
        b:EnableMouseWheel(false)
        if key and InCombatLockdown() then DK.Print("You can't change keys in combat.") key = nil end
        if key then DK.SetKey(DK.Active(), key) end
        b:Update()
    end
    function b:Update()
        if self.listening then return end
        local r = DK.Active()
        self.kind = r.key and (kind or "plain") or "main"
        self:SetLabel(r.key and "Key: " .. DK.KeyName(r.key) or "Choose a key")
        self:Paint()
    end
    b:SetScript("OnClick", function(self, mouse)
        if self.listening then
            local extra = mouse == "MiddleButton" and "3" or mouse:match("^Button(%d+)$")
            Stop(extra and WithModifiers("BUTTON" .. extra))
        elseif InCombatLockdown() then
            DK.Print("You can't change keys in combat.")
        elseif mouse == "RightButton" then
            DK.SetKey(DK.Active(), nil)
        else
            self.listening = true
            self:EnableKeyboard(true)
            self:EnableMouseWheel(true)
            self:SetLabel("Press a key...")
        end
    end)
    b:SetScript("OnKeyDown", function(self, key)
        if self.listening and not NOT_KEYS[key] then Stop(key ~= "ESCAPE" and WithModifiers(key)) end
    end)
    b:SetScript("OnMouseWheel", function(self, delta)
        if self.listening then Stop(WithModifiers(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")) end
    end)
    b:HookScript("OnHide", function(self) if self.listening then Stop() end end)
    W.Tip(b, "Your rotation key", "Click, then press the key to use. Escape cancels. Right-click clears it.")
    return b
end

------------------------------------------------------------------------
-- Skills page
------------------------------------------------------------------------
local page           -- the Skills page
local offset = 0     -- first skill shown, for long lists

-- Finish typing before rows start showing other skills
local function DropFocus()
    for _, row in ipairs(page.rows) do row.cd:ClearFocus() end
    page.name:ClearFocus()
end
DK.DropFocus = function() if page then DropFocus() end end

local function Add(kind, id)
    local skill, problem = DK.AddSkill(DK.EditList(true), kind, id)
    if not skill then DK.Print(problem) end
    DK.Refresh()
    return skill ~= nil
end
DK.Add = Add

-- Take what is held on the cursor, from the spellbook, an action bar or your bags
local function TakeCursor()
    local kind, a, b, c = GetCursorInfo()
    if kind == "spell" then
        if not c and C_SpellBook and C_SpellBook.GetSpellBookItemInfo then
            local info = DK.Try(C_SpellBook.GetSpellBookItemInfo, a, b)
            c = info and info.spellID
        end
        ClearCursor()
        if c then Add("spell", c) end
    elseif kind == "item" then
        ClearCursor()
        Add("item", a)
    end
end

local function AcceptDrops(frame)
    frame:SetScript("OnReceiveDrag", TakeCursor)
    frame:HookScript("OnMouseUp", TakeCursor)
end

local function RowText(skill, usable, built)
    if not usable then
        return skill.kind == "slot" and "Nothing equipped here" or "You don't know this spell", C.bad
    elseif skill.mode == "once" then
        return "First thing on each new target", C.sub
    elseif skill.mode == "any" then
        return skill.kind and "Used in combat when it is ready" or "Tried on about half your presses", C.sub
    end
    local name = DK.MySpell(skill.id)
    for i, s in ipairs(built and built.skills or {}) do
        if s.name == name then
            local gap = built.plan and built.plan.gap[i]
            if DK.Planner.IsFiller(s) and not s.finisher then
                return gap and "Filler, cast while the others wait" or "Not in the order: it takes no time to cast",
                    gap and C.sub or C.warn
            elseif not gap then
                return built.plan and "Never gets a turn. Move it up." or "Waiting for a cast order", C.warn
            end
            return ("Comes back after %.1f s or more"):format(gap), C.sub
        end
    end
    return "Starts when combat ends", C.warn
end

local function CreateRow(parent, n)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(INNER, ROW - 4)
    row:SetPoint("TOPLEFT", 0, -(n - 1) * ROW)
    row:EnableMouse(true)
    row.shape = W.Shape(row, "Round", C.card)
    row:SetScript("OnEnter", function(self) self.shape:SetColor(C.hover) end)
    row:SetScript("OnLeave", function(self) self.shape:SetColor(C.card) end)
    AcceptDrops(row)
    local function Skill() return DK.EditList()[row.index] end

    row.icon = W.GameIcon(row, 30)
    row.icon:SetPoint("LEFT", 8, 0)
    row.name = W.Text(row, 13, C.text, true)
    row.name:SetPoint("TOPLEFT", 48, -6)
    row.name:SetWidth(210)
    row.name:SetWordWrap(false)
    row.info = W.Text(row, 11, C.sub)
    row.info:SetPoint("TOPLEFT", 48, -23)
    row.info:SetWidth(230)
    row.info:SetWordWrap(false)

    local function Move(by)
        DropFocus()
        local list, from = DK.EditList(), row.index
        local to = from + by
        if list[to] then list[from], list[to] = list[to], list[from]; DK.Refresh() end
    end
    row.remove = W.IconButton(row, "Close", 24, "Remove", function()
        DropFocus()
        table.remove(DK.EditList(), row.index)
        DK.Refresh()
    end)
    row.remove:SetPoint("RIGHT", -8, 0)
    row.down = W.IconButton(row, "Down", 24, "Lower priority", function() Move(1) end)
    row.down:SetPoint("RIGHT", row.remove, "LEFT", -2, 0)
    row.up = W.IconButton(row, "Up", 24, "Higher priority", function() Move(-1) end)
    row.up:SetPoint("RIGHT", row.down, "LEFT", 0, 0)

    row.mode = W.Button(row, "", 134, "field", function(self)
        DropFocus()
        local items = {}
        for i, mode in ipairs(DK.MODES) do
            items[i] = { DK.MODE_LABEL[mode], DK.MODE_HELP[mode], function()
                local skill = Skill()
                if skill then skill.mode = mode; DK.Refresh() end
            end, on = Skill().mode == mode }
        end
        DK.OpenMenu(self, 270, items)
    end)
    row.mode:SetPoint("RIGHT", row.up, "LEFT", -8, 0)
    row.mode:SetHeight(28)
    row.mode.label:ClearAllPoints()
    row.mode.label:SetPoint("LEFT", 10, 0)
    row.mode.more = W.Icon(row.mode, "Down", 10, C.sub)
    row.mode.more:SetPoint("RIGHT", -8, 0)
    W.Tip(row.mode, function() return Skill() and DK.MODE_LABEL[Skill().mode] end,
        function()
            local skill = Skill()
            return skill and (skill.kind and "Trinkets and items are used in combat when they are ready."
                or DK.MODE_HELP[skill.mode])
        end)

    row.time = CreateFrame("Frame", nil, row)
    row.time:SetSize(122, 28)
    row.time:SetPoint("RIGHT", row.mode, "LEFT", -8, 0)
    row.cd = W.Field(row.time, 66)
    row.cd:SetPoint("CENTER")
    row.cd:SetMaxLetters(5)
    row.cd:SetJustifyH("LEFT")
    row.cd:SetTextInsets(10, 24, 0, 0)
    local unit = W.Text(row.cd, 11, C.sub)
    unit:SetPoint("RIGHT", -8, 0)
    unit:SetText("sec")
    local function Set(value)
        local skill = Skill()
        if not skill then return end
        value = math.max(0, math.min(600, value))
        if value ~= skill.cd then skill.cd = value; DK.Refresh() end
        row.cd:SetText(("%g"):format(skill.cd or 0))
    end
    row.cd:HookScript("OnEditFocusLost", function(self)
        local skill = Skill()
        Set(tonumber((self:GetText():gsub(",", "."))) or (skill and skill.cd or 0))
    end)
    row.cd:SetScript("OnEscapePressed", function(self)
        self:SetText(("%g"):format(Skill() and Skill().cd or 0))
        self:ClearFocus()
    end)
    local function Nudge(by) DropFocus(); local skill = Skill(); if skill then Set((skill.cd or 0) + by) end end
    row.less = W.IconButton(row.time, "Minus", 24, nil, function() Nudge(-1) end)
    row.less:SetPoint("LEFT")
    row.more = W.IconButton(row.time, "Plus", 24, nil, function() Nudge(1) end)
    row.more:SetPoint("RIGHT")
    W.Tip(row.cd, "Built-in cooldown", "Seconds before your key may cast this again. For a DoT, enter how long it lasts: "
        .. "15 for Serpent Sting. 0 makes it a filler.")
    -- controls inside a row keep it lit
    for _, child in ipairs({ row.remove, row.down, row.up, row.mode, row.cd, row.less, row.more }) do
        child:HookScript("OnEnter", function() row.shape:SetColor(C.hover) end)
        child:HookScript("OnLeave", function() row.shape:SetColor(C.card) end)
    end
    return row
end

------------------------------------------------------------------------
-- The cast order: icons along a time line, with a bar under them for each effect that is kept up
------------------------------------------------------------------------
local function CreateOrder(parent)
    local o = CreateFrame("Frame", nil, parent)
    o:SetSize(INNER, 124)
    W.Shape(o, "Round", C.side, 1, 10)
    o.title = W.Text(o, 12, C.text, true)
    o.title:SetPoint("TOPLEFT", 14, -12)
    o.title:SetText("Cast order")
    o.status = W.Text(o, 11, C.sub)
    o.status:SetPoint("TOPRIGHT", -14, -13)
    o.status:SetWidth(INNER - 120)
    o.status:SetJustifyH("RIGHT")
    o.status:SetWordWrap(false)
    o.casts = W.Text(o, 10, C.sub)
    o.casts:SetPoint("LEFT", o, "TOPLEFT", 14, -50)
    o.casts:SetText("Casts")
    o.icons, o.bars, o.names = {}, {}, {}
    o.message = W.Text(o, 12, C.sub)
    o.message:SetPoint("LEFT", 14, -8)
    o.message:SetWidth(INNER - 28)
    return o
end

local function Hide(list, from) for i = from, #list do list[i]:Hide() end end

local function DrawOrder(o, built, list)
    local plan = built and built.plan
    o.message:SetShown(not plan)
    o.casts:SetShown(plan ~= nil)
    local icons, bars, lanes = 0, 0, 0
    if not plan then
        o.message:SetText(built and DK.ProblemText(built, list) or "Your changes start when combat ends.")
        o.message:SetTextColor(unpack(built and built.problem and built.problem ~= "empty" and C.warn or C.sub))
        o.status:SetText("")
    else
        -- Every cast is one slot wide; a point in time falls inside the slot of the cast it is in
        local skills, starts, count = built.skills, plan.starts, #plan.steps
        local slot = math.min(30, (INNER - 28 - LABELS) / count)
        local size = math.min(26, math.max(7, math.floor(slot) - 1))
        local function Slot(time)
            for n = count, 1, -1 do
                if time >= starts[n] then
                    local length = (starts[n + 1] or plan.time) - starts[n]
                    return n - 1 + math.min(1, length > 0 and (time - starts[n]) / length or 0)
                end
            end
            return 0
        end
        for n, i in ipairs(plan.steps) do
            local t = o.icons[n]
            if not t then t = W.GameIcon(o, 26); o.icons[n] = t end
            t:SetSize(size, size)
            t:ClearAllPoints()
            t:SetPoint("LEFT", o, "TOPLEFT", 14 + LABELS + (n - 1) * slot, -50)
            t:SetTexture(skills[i].icon or DK.FALLBACK_ICON)
            t:Show()
            icons = n
        end
        for i, s in ipairs(skills) do
            if plan.gap[i] and lanes < 3 and (s.cd or 0) > (s.base or 0) then
                lanes = lanes + 1
                local color, y = W.LANES[lanes], -70 - (lanes - 1) * 15
                local label = o.names[lanes]
                if not label then
                    label = W.Text(o, 10, C.sub)
                    label:SetPoint("TOPLEFT", 14, y)
                    label:SetWidth(LABELS - 8)
                    label:SetWordWrap(false)
                    o.names[lanes] = label
                end
                label:SetText(s.name)
                label:SetTextColor(unpack(color))
                label:Show()
                for n, step in ipairs(plan.steps) do
                    if step == i then
                        bars = bars + 1
                        local b = o.bars[bars]
                        if not b then b = o:CreateTexture(nil, "ARTWORK"); o.bars[bars] = b end
                        local from = starts[n] + (s.cast or 0)
                        local left, right = Slot(from), Slot(math.min(plan.time, from + s.cd))
                        b:SetColorTexture(color[1], color[2], color[3], 0.9)
                        b:ClearAllPoints()
                        b:SetPoint("TOPLEFT", 14 + LABELS + left * slot, y - 3)
                        b:SetSize(math.max(2, (right - left) * slot - 2), 6)
                        b:Show()
                    end
                end
            end
        end
        local text = ("%d casts, about %d s, then it repeats"):format(#plan.steps, math.floor(plan.time + 0.5))
        if DK.HasPendingChanges() then text = "Your changes start when combat ends" end
        o.status:SetText(text)
    end
    Hide(o.icons, icons + 1)
    Hide(o.bars, bars + 1)
    Hide(o.names, lanes + 1)
end

------------------------------------------------------------------------
local function CreateSkills(f)
    page = f
    page.name = W.Field(f, 200, 14)
    page.name:SetPoint("TOPLEFT")
    page.name:SetMaxLetters(24)
    page.name:HookScript("OnEditFocusLost", function(self)
        local text = self:GetText():match("^%s*(.-)%s*$")
        if text ~= "" then DK.Active().name = text end
        DK.RefreshUI()
    end)
    page.name:SetScript("OnEscapePressed", function(self) self:SetText(DK.Active().name); self:ClearFocus() end)
    W.Tip(page.name, "Rotation name", "Click to rename it.")

    page.key = DK.CreateKeyButton(f, 170)
    page.key:SetPoint("TOPRIGHT", -36, 0)
    page.delete = W.IconButton(f, "Trash", 30, nil, function(self)
        if InCombatLockdown() then DK.Print("You can't delete a rotation in combat.") return end
        DropFocus()
        DK.OpenMenu(self, 220, { { "Delete this rotation", "This can't be undone.", function()
            local db = DotkeeperDB
            table.remove(db.rotations, db.active)
            if #db.rotations == 0 then DK.NewRotation("Main") end
            db.active = math.min(db.active, #db.rotations)
            DK.editForm = nil
            DK.Refresh()
        end } })
    end)
    page.delete:SetPoint("TOPRIGHT", 0, 0)
    W.Tip(page.delete, "Delete this rotation")

    page.tabs = {}
    page.heading = W.Text(f, 12, C.sub)
    page.add = W.Button(f, "Add skill", 110, "plain", function() DropFocus(); DK.OpenPicker() end, "Plus")
    page.starter = W.Button(f, "Starter rotations", 140, "quiet", function() DropFocus(); DK.OpenStarters() end)
    page.starter:SetPoint("RIGHT", page.add, "LEFT", -4, 0)

    page.list = CreateFrame("Frame", nil, f)
    page.list:EnableMouse(true)
    page.list:EnableMouseWheel(true)
    page.list:SetScript("OnMouseWheel", function(_, delta) DropFocus(); offset = offset - delta; DK.RefreshUI() end)
    AcceptDrops(page.list)
    page.rows = {}
    for n = 1, 8 do page.rows[n] = CreateRow(page.list, n) end
    page.scroll = W.ScrollBar(page.list, 100, function(to) DropFocus(); offset = to; DK.RefreshUI() end)
    page.scroll:SetPoint("TOPRIGHT", 13, 0)

    page.empty = CreateFrame("Frame", nil, page.list)
    page.empty:SetAllPoints()
    page.empty.title = W.Text(page.empty, 16, C.text, true)
    page.empty.title:SetPoint("CENTER", 0, 52)
    page.empty.text = W.Text(page.empty, 12, C.sub)
    page.empty.text:SetPoint("CENTER", 0, 22)
    page.empty.text:SetWidth(420)
    page.empty.text:SetJustifyH("CENTER")
    local start = W.Button(page.empty, "Pick a starter rotation", 180, "main", function() DK.OpenStarters() end)
    start:SetPoint("CENTER", -96, -24)
    page.empty.start = start
    local own = W.Button(page.empty, "Choose skills yourself", 180, "plain", function() DK.OpenPicker() end)
    own:SetPoint("CENTER", 96, -24)
    page.empty.own = own

    page.order = CreateOrder(f)
    page.order:SetPoint("BOTTOMLEFT", 0, PAD)
end

-- One tab for every stance, plus General. Returns the height they take.
local function RefreshTabs(r)
    local forms = DK.Forms()
    local names = {}
    if #forms > 0 then
        names[1] = { nil, "General" }
        for _, form in ipairs(forms) do names[#names + 1] = { form.name, form.name } end
    end
    local known = DK.editForm == nil
    local x = 0
    for i = 1, math.max(#names, #page.tabs) do
        local tab, b = names[i], page.tabs[i]
        if tab and not b then
            b = W.Button(page, "", 100, "quiet", function(self)
                DropFocus()
                DK.editForm, offset = self.form, 0
                DK.RefreshUI()
            end)
            W.Tip(b, function() return b.form or "General" end, function()
                return b.form and "Used while you are in " .. b.form .. ". Leave it empty to use General there."
                    or "Used in every stance or form that has no list of its own."
            end)
            page.tabs[i] = b
        end
        if b then b:SetShown(tab ~= nil) end
        if tab then
            b.form = tab[1]
            if b.form == DK.editForm then known = true end
            local filled = b.form and r.forms[b.form] and #r.forms[b.form] or b.form == nil and #r.skills or 0
            b:SetLabel(tab[2] .. (filled > 0 and "  " .. filled or ""))
            local width = math.min(132, math.floor(b.label:GetStringWidth()) + 28)
            b:SetWidth(width)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, -42)
            b.kind = b.form == DK.editForm and "plain" or "quiet"
            b:Paint()
            x = x + width + 4
        end
    end
    if not known then DK.editForm = nil; return RefreshTabs(r) end
    return #names > 0 and 38 or 0
end

local function RefreshSkills()
    local r = DK.Active()
    local built = DK.built[r.id]
    if not page.name:HasFocus() then page.name:SetText(r.name) end
    page.key:Update()
    local top = 46 + RefreshTabs(r)
    local list = DK.EditList()
    if DK.editForm then built = built and built.byName[DK.editForm] else built = built and built.general end

    page.heading:SetPoint("TOPLEFT", 0, -top - 9)
    page.heading:SetText(#list > 0 and "Highest priority first" or "")
    page.add:SetPoint("TOPRIGHT", 0, -top)
    page.add:Enable2(#list < DK.MAX_SKILLS)
    local height = DK.PAGE_HEIGHT - PAD - 124 - 12 - top - 38
    local visible = math.min(#page.rows, math.floor((height + 4) / ROW))
    page.list:SetPoint("TOPLEFT", 0, -top - 38)
    page.list:SetSize(INNER, height)
    offset = math.max(0, math.min(offset, #list - visible))
    page.scroll:SetHeight(visible * ROW - 4)
    page.scroll:Set(offset, visible, #list)

    for n, row in ipairs(page.rows) do
        local index = n + offset
        local skill = n <= visible and list[index] or nil
        row.index = index
        row:SetShown(skill ~= nil)
        if skill then
            local name, icon, usable = DK.Describe(skill)
            local text, color = RowText(skill, usable, built)
            row.icon:SetTexture(icon)
            row.icon:SetDesaturated(not usable)
            row.name:SetText(name)
            row.info:SetText(text)
            row.info:SetTextColor(unpack(color))
            row.mode:SetLabel(DK.MODE_LABEL[skill.mode])
            row.mode:Enable2(not skill.kind)
            row.mode.more:SetShown(not skill.kind)
            row.time:SetShown(skill.mode == "loop" and not skill.kind)
            if not row.cd:HasFocus() then row.cd:SetText(("%g"):format(skill.cd or 0)) end
            row.up:Enable2(index > 1)
            row.down:Enable2(index < #list)
        end
    end

    page.empty:SetShown(#list == 0)
    if #list == 0 then
        page.empty.title:SetText(DK.editForm and "No skills for " .. DK.editForm or "Build your rotation")
        page.empty.text:SetText(DK.editForm and "Your key uses the General list in this form until you add skills here."
            or "Start from a ready-made list for your class, or drag skills here from your spellbook.")
        page.empty.start:SetShown(DK.editForm == nil)
        page.empty.own:ClearAllPoints()
        page.empty.own:SetPoint("CENTER", DK.editForm and 0 or 96, -24)
    end
    DrawOrder(page.order, built, list)
end

DK.pages.skills = { title = "Skills", create = CreateSkills, refresh = RefreshSkills }

------------------------------------------------------------------------
-- Window and side menu
------------------------------------------------------------------------
local current = "skills"

local function SideItem(parent, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SIDE - 24, height)
    b.shape = W.Shape(b, "Round", C.card, 0)
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetSize(3, height - 18)
    b.mark:SetPoint("LEFT", 5, 0)
    b.mark:SetColorTexture(unpack(C.accent))
    b.label = W.Text(b, 13, C.text, true)
    b.label:SetWidth(SIDE - 60)
    b.label:SetWordWrap(false)
    function b:Paint()
        self.shape:SetColor(C.card, self.on and 1 or self.hovered and 0.5 or 0)
        self.mark:SetShown(self.on or false)
        self.label:SetTextColor(unpack((self.on or self.hovered) and C.text or C.sub))
    end
    b:SetScript("OnEnter", function(self) self.hovered = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hovered = false; self:Paint() end)
    return b
end

local function CreateWindow()
    ui = CreateFrame("Frame", "DotkeeperFrame", UIParent)
    ui:Hide()
    ui:SetSize(WIDTH, HEIGHT)
    ui:SetPoint("CENTER")
    ui:SetFrameStrata("HIGH")
    ui:SetToplevel(true)
    ui:SetMovable(true)
    ui:SetClampedToScreen(true)
    ui:EnableMouse(true)
    ui:RegisterForDrag("LeftButton")
    ui:SetScript("OnDragStart", ui.StartMoving)
    ui:SetScript("OnDragStop", ui.StopMovingOrSizing)
    ui:SetScript("OnMouseDown", function() DK.DropFocus() end)
    ui:SetScript("OnHide", function()
        if ui.menu then ui.menu:Hide() end
        for _, sheet in ipairs({ DK.picker or false, DK.starters or false }) do
            if sheet then sheet:Hide() end
        end
    end)
    table.insert(UISpecialFrames, "DotkeeperFrame")
    W.Shape(ui, "Shadow", { 0, 0, 0 }, 0.7, 32, "BACKGROUND", 22)
    W.Shape(ui, "Round", C.window, 1, 12, "BORDER")

    local side = CreateFrame("Frame", nil, ui)
    side:SetPoint("TOPLEFT")
    side:SetPoint("BOTTOMLEFT")
    side:SetWidth(SIDE)
    W.Shape(side, "Round", C.side, 1, 12)
    -- square off the right-hand corners where the side menu meets the page
    local join = side:CreateTexture(nil, "BACKGROUND")
    join:SetColorTexture(unpack(C.side))
    join:SetPoint("TOPRIGHT")
    join:SetPoint("BOTTOMRIGHT")
    join:SetWidth(12)
    local mark = side:CreateTexture(nil, "ARTWORK")
    mark:SetTexture(W.MEDIA .. "Logo")
    mark:SetSize(32, 32)
    mark:SetPoint("TOPLEFT", 16, -14)
    local brand = W.Text(side, 16, C.text, true)
    brand:SetPoint("LEFT", mark, "RIGHT", 10, 0)
    brand:SetText("Dotkeeper")
    local label = W.Text(side, 11, C.sub)
    label:SetPoint("TOPLEFT", 18, -66)
    label:SetText("Your rotations")

    ui.rotations = {}
    for i = 1, DK.MAX_ROTATIONS do
        local b = SideItem(side, 46)
        b:SetPoint("TOPLEFT", 12, -84 - (i - 1) * 50)
        b.label:SetPoint("TOPLEFT", 16, -7)
        b.key = W.Text(b, 11, C.sub)
        b.key:SetPoint("TOPLEFT", 16, -25)
        b:SetScript("OnClick", function()
            DK.DropFocus()
            DotkeeperDB.active, DK.editForm, offset = i, nil, 0
            DK.ShowPage("skills")
            DK.RefreshBar()
        end)
        ui.rotations[i] = b
    end
    ui.new = W.Button(side, "New rotation", SIDE - 24, "quiet", function()
        DK.DropFocus()
        if DK.NewRotation() then
            DotkeeperDB.active, DK.editForm, offset = #DotkeeperDB.rotations, nil, 0
            DK.ShowPage("skills")
            DK.Refresh()
        end
    end, "Plus")
    ui.new.icon:ClearAllPoints()
    ui.new.icon:SetPoint("LEFT", 14, 0)
    ui.new.label:ClearAllPoints()
    ui.new.label:SetPoint("LEFT", 34, 0)

    ui.nav = {}
    for i, item in ipairs({ { "options", "Keys and options", "Options" }, { "guide", "How to use", "Info" } }) do
        local b = SideItem(side, 38)
        b.label:SetText(item[2])
        b:SetPoint("BOTTOMLEFT", 12, 12 + (2 - i) * 42)
        b.label:SetPoint("LEFT", 40, 0)
        local icon = W.Icon(b, item[3], 16, C.sub)
        icon:SetPoint("LEFT", 16, 0)
        b.page = item[1]
        b:SetScript("OnClick", function() DK.ShowPage(item[1]) end)
        ui.nav[i] = b
    end

    ui.title = W.Text(ui, 20, C.text, true)
    ui.title:SetPoint("TOPLEFT", SIDE + PAD, -18)
    local close = W.IconButton(ui, "Close", 30, "Close", function() ui:Hide() end)
    close:SetPoint("TOPRIGHT", -14, -14)
    ui.info = W.IconButton(ui, "Info", 30, nil, function() DK.ShowPage(current == "guide" and "skills" or "guide") end)
    ui.info.icon:SetSize(20, 20)
    ui.info:SetPoint("RIGHT", close, "LEFT", -2, 0)
    W.Tip(ui.info, "How to use Dotkeeper", "What every feature does, step by step.")
end

function DK.ShowPage(name)
    if not ui then CreateWindow() end
    DK.DropFocus()
    current = name
    if ui.menu then ui.menu:Hide() end
    if DK.picker then DK.picker:Hide() end
    if DK.starters then DK.starters:Hide() end
    for key, p in pairs(DK.pages) do
        if key == name and not p.frame then
            p.frame = CreateFrame("Frame", nil, ui)
            p.frame:SetPoint("TOPLEFT", SIDE + PAD, -60)
            p.frame:SetSize(INNER, DK.PAGE_HEIGHT)
            p.create(p.frame)
        end
        if p.frame then p.frame:SetShown(key == name) end
    end
    ui:Show()
    DK.RefreshUI()
end

function DK.RefreshUI()
    if not ui or not ui:IsShown() then return end
    local db = DotkeeperDB
    for i, b in ipairs(ui.rotations) do
        local r = db.rotations[i]
        b:SetShown(r ~= nil)
        if r then
            b.on = current == "skills" and i == db.active
            b.label:SetText(r.name)
            b.key:SetText(r.key and "Key " .. DK.KeyName(r.key) or "No key yet")
            b.key:SetTextColor(unpack(r.key and C.sub or C.warn))
            b:Paint()
        end
    end
    ui.new:ClearAllPoints()
    ui.new:SetPoint("TOPLEFT", 12, -84 - #db.rotations * 50)
    ui.new:SetShown(#db.rotations < DK.MAX_ROTATIONS)
    for _, b in ipairs(ui.nav) do b.on = b.page == current; b:Paint() end
    ui.title:SetText(DK.pages[current].title)
    DK.pages[current].refresh()
    if DK.picker and DK.picker:IsShown() then DK.RefreshPicker() end
end

function DK.ToggleUI()
    if ui and ui:IsShown() then ui:Hide() else DK.ShowPage(current) end
end
