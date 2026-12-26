--[[ Dotkeeper - the Keys and options page. ]]

local _, DK = ...

local W = DK.W
local C = W.COLORS

local f
local rows = {}

local function Section(text, y, note)
    local t = W.Text(f, 13, C.text, true)
    t:SetPoint("TOPLEFT", 0, y)
    t:SetText(text)
    if note then
        local n = W.Text(f, 11, C.sub)
        n:SetPoint("LEFT", t, "RIGHT", 10, -1)
        return n
    end
end

-- A card with a label and an explanation; controls go on its right
local function Row(y, title, text, x, width)
    local row = CreateFrame("Frame", nil, f)
    row:SetSize(width or DK.INNER, 46)
    row:SetPoint("TOPLEFT", x or 0, y)
    W.Shape(row, "Round", C.card)
    local a = W.Text(row, 12, C.text, true)
    a:SetPoint("TOPLEFT", 14, -8)
    a:SetText(title)
    local b = W.Text(row, 11, C.sub)
    b:SetPoint("TOPLEFT", 14, -25)
    b:SetText(text)
    row.note, row.text = b, text
    return row
end

local function Switch(row, get, set)
    local s = W.Switch(row, function(on) set(on); DK.Refresh() end)
    s:SetPoint("RIGHT", -14, 0)
    rows[#rows + 1] = function() s:SetOn(get()) end
end

local CHOICES = { { false, "Off" }, { "ALT", "Alt" }, { "CTRL", "Ctrl" }, { "SHIFT", "Shift" } }
local SIZES = { { 0.85, "Small" }, { 1, "Medium" }, { 1.25, "Large" } }

local function Create(frame)
    f = frame
    local half = (DK.INNER - 8) / 2

    f.forWhich = Section("Your key", 0, true)
    local key = Row(-22, "Rotation key", "Tap it to fight. Each press tries one cast.")
    f.key = DK.CreateKeyButton(key, 190, "field")
    f.key:SetPoint("RIGHT", -10, 0)

    f.held = Section("Hold with your key", -84, true)
    for i, item in ipairs({
        { "skip", "Skip DoTs", "For an enemy about to die, or one that still has them." },
        { "move", "Moving", "Instant skills only, so nothing holds you up." },
        { "restart", "Start over", "Back to the top of the order. Press once, for example after a resist." },
    }) do
        local row = Row(-106 - (i - 1) * 50, item[2], item[3])
        local segment = W.Segment(row, CHOICES, 200, function(value)
            DK.SetModifier(DK.Active(), item[1], value or nil)
        end)
        segment:SetPoint("RIGHT", -8, 0)
        rows[#rows + 1] = function()
            segment:SetValue(DK.Active().mods[item[1]] or false)
            segment:Enable2(DK.CanUseModifiers(DK.Active()))
            local built = DK.built[DK.Active().id]
            local general = built and built.general
            local short = general and not general.empty and (item[1] == "skip" and not general.canSkip
                and "Nothing left to cast: this rotation is all DoTs." or item[1] == "move" and not general.canMove
                and "Nothing to cast: this rotation has no instant skills besides DoTs.")
            row.note:SetText(short or row.text)
            row.note:SetTextColor(unpack(short and C.warn or C.sub))
        end
    end

    Section("With every press", -272)
    local third = (DK.INNER - 16) / 3
    for i, item in ipairs({
        { "attack", "Auto-attack", "Starts your melee swings" },
        { "pet", "Pet attack", "Sends in your pet" },
        { "target", "Pick a target", "When you have none" },
    }) do
        local row = Row(-294, item[2], item[3], (i - 1) * (third + 8), third)
        Switch(row, function() return DK.Active()[item[1]] end, function(on) DK.Active()[item[1]] = on end)
    end

    Section("On screen", -356)
    local bar = Row(-378, "Skill bar", "Next cast and countdowns. Drag it to move it.", 0, half)
    Switch(bar, function() return DotkeeperDB.bar.shown end, function(on) DotkeeperDB.bar.shown = on end)
    local size = Row(-378, "Bar size", "", half + 8, half)
    local segment = W.Segment(size, SIZES, 200, function(value) DotkeeperDB.bar.scale = value; DK.Refresh() end)
    segment:SetPoint("RIGHT", -8, 0)
    rows[#rows + 1] = function() segment:SetValue(DotkeeperDB.bar.scale or 1) end
    local lock = Row(-428, "Lock the bar", "Clicks go through it.", 0, half)
    Switch(lock, function() return DotkeeperDB.bar.locked end, function(on) DotkeeperDB.bar.locked = on end)
    local map = Row(-428, "Minimap button", "Drag it around the minimap.", half + 8, half)
    Switch(map, function() return DotkeeperDB.minimap.shown end, function(on)
        DotkeeperDB.minimap.shown = on
        DK.RefreshMinimapButton()
    end)
    local warn = Row(-478, "Warn about resists", "Flashes a DoT that didn't land.", 0, half)
    Switch(warn, function() return DotkeeperDB.warn end, function(on) DotkeeperDB.warn = on end)
    local sound = Row(-478, "Warning sound", "Plays along with the flash.", half + 8, half)
    Switch(sound, function() return DotkeeperDB.sound end, function(on) DotkeeperDB.sound = on end)
end

local function Refresh()
    local r = DK.Active()
    f.key:Update()
    f.forWhich:SetText("for " .. r.name)
    f.held:SetText(DK.CanUseModifiers(r) and "" or "Only works with a key that has no Alt, Ctrl or Shift in it.")
    f.held:SetTextColor(unpack(C.warn))
    for _, update in ipairs(rows) do update() end
end

DK.pages.options = { title = "Keys and options", create = Create, refresh = Refresh }
