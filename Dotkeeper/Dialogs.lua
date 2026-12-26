--[[ Dotkeeper - the two sheets of the Skills page: Add skill and Starter rotations. ]]

local _, DK = ...

local W = DK.W
local C = W.COLORS
local Try = DK.Try

------------------------------------------------------------------------
-- Everything you can cast, from your spellbook
------------------------------------------------------------------------
local function Bookspells()
    local out, seen = {}, {}
    local function Add(id)
        if not id or DK.isSecret(id) then return end
        if Try((C_Spell and C_Spell.IsSpellPassive) or IsPassiveSpell, id) then return end
        local name, icon, mine = DK.MySpell(id)
        if name and not seen[name] then
            seen[name] = true
            out[#out + 1] = { kind = "spell", id = mine, name = name, icon = icon }
        end
    end
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
        local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        for line = 1, Try(C_SpellBook.GetNumSpellBookSkillLines) or 0 do
            local info = Try(C_SpellBook.GetSpellBookSkillLineInfo, line)
            if info then
                for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                    local item = Try(C_SpellBook.GetSpellBookItemInfo, slot, bank)
                    if item and not item.isPassive and not item.isOffSpec then Add(item.spellID) end
                end
            end
        end
    elseif GetNumSpellTabs then
        for tab = 1, GetNumSpellTabs() do
            local _, _, start, count = GetSpellTabInfo(tab)
            for slot = start + 1, start + count do
                local _, id = GetSpellBookItemInfo(slot, "spell")
                Add(id)
            end
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    for slot = 14, 13, -1 do
        local name, icon, worn = DK.Describe({ kind = "slot", id = slot })
        if worn then table.insert(out, 1, { kind = "slot", id = slot, name = name, icon = icon }) end
    end
    return out
end

------------------------------------------------------------------------
-- Add skill
------------------------------------------------------------------------
local COLUMNS, ROWS, CELL = 3, 9, 46
local picker, choices, first = nil, {}, 0

local function Search()
    local text = picker.search:GetText():lower()
    picker.found = {}
    for _, choice in ipairs(choices) do
        if text == "" or choice.name:lower():find(text, 1, true) then picker.found[#picker.found + 1] = choice end
    end
end

function DK.RefreshPicker()
    local list, found = DK.EditList(), picker.found
    local rows = math.ceil(#found / COLUMNS)
    first = math.max(0, math.min(first, rows - ROWS))
    picker.scroll:Set(first, ROWS, rows)
    for i, cell in ipairs(picker.cells) do
        local choice = found[first * COLUMNS + i]
        cell.choice = choice
        cell:SetShown(choice ~= nil)
        if choice then
            cell.icon:SetTexture(choice.icon or DK.FALLBACK_ICON)
            cell.name:SetText(choice.name)
            cell.added = DK.Find(list, { kind = choice.kind ~= "spell" and choice.kind or nil, id = choice.id }) ~= nil
            cell.check:SetShown(cell.added)
            cell:Paint()
        end
    end
    picker.none:SetShown(#found == 0)
    picker.title:SetText("Add skills" .. (DK.editForm and " for " .. DK.editForm or ""))
end

local function CreatePicker()
    picker = DK.CreateSheet("Add skills", "Click a skill to add it, or click it again to take it out. "
        .. "Items such as potions can be dragged onto the list from your bags.")
    DK.picker = picker
    picker.search = W.Field(picker, 240, 12)
    picker.search:SetPoint("TOPLEFT", 20, -86)
    picker.hint = W.Text(picker.search, 12, C.sub)
    picker.hint:SetPoint("LEFT", 9, 0)
    picker.hint:SetText("Search your skills")
    picker.search:SetScript("OnTextChanged", function(self)
        picker.hint:SetShown(self:GetText() == "")
        first = 0
        Search()
        DK.RefreshPicker()
    end)
    picker.search:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
    picker.none = W.Text(picker, 13, C.sub)
    picker.none:SetPoint("TOPLEFT", 22, -138)
    picker.none:SetText("No skill with that name.")
    picker.cells = {}
    local width = (DK.INNER - 6 * (COLUMNS - 1)) / COLUMNS
    for i = 1, COLUMNS * ROWS do
        local col, row = (i - 1) % COLUMNS, math.floor((i - 1) / COLUMNS)
        local b = CreateFrame("Button", nil, picker)
        b:SetSize(width, CELL - 6)
        b:SetPoint("TOPLEFT", 20 + col * (width + 6), -128 - row * CELL)
        b.shape = W.Shape(b, "Round", C.card)
        b.ring = W.Shape(b, "Ring", C.accent, 0, 8, "BORDER")
        b.icon = W.GameIcon(b, 28)
        b.icon:SetPoint("LEFT", 6, 0)
        b.name = W.Text(b, 12, C.text, true)
        b.name:SetPoint("LEFT", 42, 0)
        b.name:SetWidth(width - 70)
        b.name:SetWordWrap(false)
        b.check = W.Icon(b, "Check", 14, C.accent)
        b.check:SetPoint("RIGHT", -9, 0)
        function b:Paint()
            self.shape:SetColor(self.hovered and C.hover or C.card)
            self.ring:SetColor(C.accent, self.added and 0.8 or 0)
        end
        b:SetScript("OnEnter", function(self)
            self.hovered = true
            self:Paint()
            if self.choice and self.choice.kind == "spell" and GameTooltip.SetSpellByID then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetSpellByID, GameTooltip, self.choice.id)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function(self) self.hovered = false; self:Paint(); GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self)
            local choice = self.choice
            local list = DK.EditList()
            local at = DK.Find(list, { kind = choice.kind ~= "spell" and choice.kind or nil, id = choice.id })
            if at then
                table.remove(list, at)
                DK.Refresh()
            else
                DK.Add(choice.kind, choice.id)
            end
        end)
        picker.cells[i] = b
    end
    picker.scroll = W.ScrollBar(picker, ROWS * CELL - 6, function(to) first = to; DK.RefreshPicker() end)
    picker.scroll:SetPoint("TOPRIGHT", -7, -128)
    picker:SetScript("OnMouseWheel", function(_, delta) first = first - delta; DK.RefreshPicker() end)
end

function DK.OpenPicker()
    if not picker then CreatePicker() end
    choices, first = Bookspells(), 0
    picker.search:SetText("")
    picker.search:ClearFocus()
    Search()
    picker:Show()
    DK.RefreshPicker()
end

------------------------------------------------------------------------
-- Starter rotations
------------------------------------------------------------------------
local starters

local function Card(n)
    local card = CreateFrame("Frame", nil, starters)
    card:SetSize(DK.INNER, 112)
    card:SetPoint("TOPLEFT", 20, -92 - (n - 1) * 122)
    W.Shape(card, "Round", C.card, 1, 10)
    card.name = W.Text(card, 15, C.text, true)
    card.name:SetPoint("TOPLEFT", 16, -14)
    card.note = W.Text(card, 12, C.sub)
    card.note:SetPoint("TOPLEFT", 16, -36)
    card.note:SetWidth(DK.INNER - 160)
    card.use = W.Button(card, "Use this", 100, "main", function()
        local r, problem = DK.UsePreset(card.preset)
        if r then starters:Hide() else DK.Print(problem) end
    end)
    card.use:SetPoint("TOPRIGHT", -14, -14)
    card.icons = {}
    for i = 1, 14 do
        card.icons[i] = W.GameIcon(card, 28)
        card.icons[i]:SetPoint("BOTTOMLEFT", 16 + (i - 1) * 34, 14)
    end
    card.none = W.Text(card, 12, C.warn)
    card.none:SetPoint("BOTTOMLEFT", 16, 20)
    card.none:SetText("You don't know any of these skills yet.")
    return card
end

function DK.OpenStarters()
    if not starters then
        starters = DK.CreateSheet("Starter rotations",
            "Ready-made lists for your class, with the cooldowns filled in. Only skills you know are added.")
        starters.done:SetLabel("Cancel")
        starters.done.kind = "plain"
        starters.done:Paint()
        starters.cards = {}
        DK.starters = starters
    end
    for n, preset in ipairs(DK.ClassPresets()) do
        local card = starters.cards[n] or Card(n)
        starters.cards[n] = card
        card.preset = preset
        card.name:SetText(preset.name)
        card.note:SetText(preset.note)
        local read, i = DK.ReadPreset(preset), 0
        local lists = { read.skills }
        for _, form in ipairs(DK.Forms()) do lists[#lists + 1] = read.forms[form.name] end
        for _, list in ipairs(lists) do
            for _, skill in ipairs(list) do
                i = i + 1
                if card.icons[i] then
                    local _, icon = DK.Describe(skill)
                    card.icons[i]:SetTexture(icon)
                end
            end
        end
        for k, icon in ipairs(card.icons) do icon:SetShown(k <= i) end
        card.none:SetShown(read.found == 0)
        card.use:Enable2(read.found > 0)
    end
    starters:Show()
end
