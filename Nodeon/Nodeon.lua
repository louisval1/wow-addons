-- Nodeon: an audio + on-screen alert when a chosen gathering node is detected.
--
-- How detection works: addons cannot read minimap tracking blips directly.
-- What they CAN read is the tooltip the game shows when your mouse is over a
-- minimap blip (Find Minerals) or over the node itself in the world. This
-- addon watches GameTooltip and fires when a line matches one of your triggers.

local ADDON_NAME = ...
local SOUND_DIR = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Sounds\\"
-- Alert clip(s). To use a different recording, replace Nodeon.ogg
-- (keep the same name) and fully restart the game.
local VOICES = { "Nodeon.ogg" }
local ALERT_TEXT = "Drill me, Daddy"

-- Defaults. Everything the future options menu will toggle lives in this table.
local DEFAULTS = {
    enabled  = true,
    sound    = true,          -- play the voice clip
    text     = true,          -- show big on-screen text
    debug    = false,         -- print where each detection came from
    nearby   = true,          -- proximity alert via the game's soft-interact targeting
    range    = 20,            -- soft-interact range in yards (the gamepad UI uses 20)
    voice    = 1,             -- which clip in VOICES to play
    channel  = "Master",      -- sound channel: Master, SFX, Dialog, Ambience, Music
    cooldown = 20,            -- seconds before the same node type can alert again
    triggers = {              -- node names (lower case) -> enabled
        ["rich thorium vein"] = true,
    },
}

local db
local lastAlert = {}

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} ; CopyDefaults(v, dst[k]) end
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function Print(msg)
    print("|cffff8800Nodeon:|r " .. msg)
end

---------------------------------------------------------------------------
-- On-screen alert (our own frame, so it works whether or not RaidWarningFrame exists)
---------------------------------------------------------------------------
local alertFrame = CreateFrame("Frame", nil, UIParent)
alertFrame:SetSize(800, 80)
alertFrame:SetPoint("TOP", UIParent, "TOP", 0, -60)
alertFrame:SetFrameStrata("HIGH")
alertFrame:Hide()

local alertText = alertFrame:CreateFontString(nil, "OVERLAY")
alertText:SetFont(STANDARD_TEXT_FONT, 36, "THICKOUTLINE")
alertText:SetPoint("CENTER")
alertText:SetTextColor(1, 0.55, 0.1)

local SHOW_TIME, FADE_TIME = 3, 1.5
alertFrame:SetScript("OnUpdate", function(self, elapsed)
    self.t = (self.t or 0) + elapsed
    if self.t > SHOW_TIME + FADE_TIME then
        self:Hide()
    elseif self.t > SHOW_TIME then
        self:SetAlpha(1 - (self.t - SHOW_TIME) / FADE_TIME)
    end
end)

local function ShowText(nodeName)
    alertText:SetText(ALERT_TEXT)
    alertFrame.t = 0
    alertFrame:SetAlpha(1)
    alertFrame:Show()
end

local function PlayAlertSound()
    local ok, willPlay = pcall(PlaySoundFile, SOUND_DIR .. (VOICES[db.voice] or VOICES[1]), db.channel)
    if not ok or not willPlay then
        -- Custom file missing or blocked: fall back to the built-in raid warning sound.
        if SOUNDKIT and SOUNDKIT.RAID_WARNING then
            PlaySound(SOUNDKIT.RAID_WARNING, db.channel)
        end
    end
end

local function Alert(nodeName, force)
    if not db.enabled and not force then return end
    local key = nodeName:lower()
    local now = GetTime()
    if not force and lastAlert[key] and now - lastAlert[key] < db.cooldown then return end
    lastAlert[key] = now
    if db.debug then
        local src = (Minimap and Minimap:IsMouseOver()) and "minimap blip under cursor"
            or (db.nearby and UnitExists("softinteract") and "nearby (proximity)")
            or "object in the 3D world under cursor"
        Print(("debug: '%s' detected from %s."):format(nodeName, src))
    end
    if db.sound then PlayAlertSound() end
    if db.text then ShowText(nodeName) end
end

---------------------------------------------------------------------------
-- Tooltip scanning
---------------------------------------------------------------------------
local function CleanText(s)
    -- strip colour codes and inline textures (minimap tooltips include icons)
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    return s
end

local function ScanTooltip(tooltip)
    if not db or not db.enabled then return end
    local name = tooltip:GetName()
    if not name then return end
    for i = 1, tooltip:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local raw = fs and fs:GetText()
        -- Forever can hand back "secret" values in some contexts; never touch those.
        if raw and not (issecretvalue and issecretvalue(raw)) and type(raw) == "string" then
            -- Minimap tooltips stack several blips in one line separated by newlines.
            for line in CleanText(raw):gmatch("[^\n]+") do
                local lower = strtrim(line):lower()
                for trigger, on in pairs(db.triggers) do
                    if on and lower:find(trigger, 1, true) then
                        Alert(strtrim(line))
                        return
                    end
                end
            end
        end
    end
end

-- Zero-delay detection: scan the instant the game writes text into the tooltip
-- (post-hooks on SetText/AddLine/Show), plus a every-frame check while the
-- tooltip is visible, because minimap blip tooltips change text in place as
-- the cursor moves. The per-frame check only does work when the text changed.
local lastSeen
local function ScanIfChanged(tt)
    local fs = _G[tt:GetName() .. "TextLeft1"]
    local t = fs and fs:GetText()
    if t and issecretvalue and issecretvalue(t) then return end
    if t ~= lastSeen then
        lastSeen = t
        ScanTooltip(tt)
    end
end

local function HookTooltip(tt)
    if not tt or tt.NodeonHooked then return end
    tt.NodeonHooked = true
    local function now(self) ScanIfChanged(self) end
    hooksecurefunc(tt, "SetText", now)
    hooksecurefunc(tt, "AddLine", now)
    hooksecurefunc(tt, "Show", now)
    -- The minimap re-fills the tooltip with this call on every frame while the
    -- cursor is over it, so this fires on the very first frame you touch a blip.
    if tt.SetMinimapMouseover then hooksecurefunc(tt, "SetMinimapMouseover", now) end
    tt:HookScript("OnShow", now)
    tt:HookScript("OnHide", function() lastSeen = nil end)
    tt:HookScript("OnUpdate", ScanIfChanged)
end


---------------------------------------------------------------------------
-- Proximity detection (no cursor needed)
-- The game's "soft interact" system picks the nearest interactable object
-- around you (used by gamepads and the Interact key) and fires
-- PLAYER_SOFT_INTERACT_CHANGED. We turn it on for all directions and listen.
---------------------------------------------------------------------------
-- Known object IDs, so detection still works if the name isn't readable.
local KNOWN_IDS = {
    [175404] = "rich thorium vein",
}

local SOFT_CVARS = { "SoftTargetInteract", "SoftTargetInteractArc", "SoftTargetInteractRange", "SoftTargetTooltipInteract" }

local function SetSoftCVars(on)
    if InCombatLockdown() then return false end
    if on then
        db.savedCVars = db.savedCVars or {}
        for _, k in ipairs(SOFT_CVARS) do
            if db.savedCVars[k] == nil then db.savedCVars[k] = GetCVar(k) end
        end
        SetCVar("SoftTargetInteract", 3)        -- always on, also with mouse+keyboard
        SetCVar("SoftTargetInteractArc", 2)     -- 360 degrees around you
        SetCVar("SoftTargetInteractRange", db.range)
        SetCVar("SoftTargetTooltipInteract", 1) -- also show its tooltip (our tooltip hook reads it)
    elseif db.savedCVars then
        for k, v in pairs(db.savedCVars) do SetCVar(k, v) end
        db.savedCVars = nil
    end
    return true
end

local function IsSecret(v) return issecretvalue and issecretvalue(v) end

local function CheckSoftInteract(guid)
    if not db.enabled or not db.nearby then return end
    -- by object ID from the GUID
    if guid and not IsSecret(guid) and type(guid) == "string" then
        local kind, _, _, _, _, id = strsplit("-", guid)
        id = tonumber(id)
        if kind == "GameObject" and id and KNOWN_IDS[id] and db.triggers[KNOWN_IDS[id]] then
            Alert((KNOWN_IDS[id]:gsub("(%a)(%w*)", function(a, b) return a:upper() .. b end)))
            return
        end
    end
    -- by name
    local name = UnitName("softinteract")
    if name and not IsSecret(name) and type(name) == "string" then
        local lower = name:lower()
        for trigger, on in pairs(db.triggers) do
            if on and lower:find(trigger, 1, true) then
                Alert(name)
                return
            end
        end
    end
end

---------------------------------------------------------------------------
-- Slash commands (the future menu will just flip the same db fields)
---------------------------------------------------------------------------
local function ListTriggers()
    Print("alerting on:")
    local any = false
    for t, on in pairs(db.triggers) do
        print(("  %s %s"):format(on and "|cff00ff00[on]|r" or "|cff888888[off]|r", t))
        any = true
    end
    if not any then print("  (nothing yet - use /nodeon add <node name>)") end
end

SLASH_NODEON1 = "/nodeon"
SlashCmdList.NODEON = function(input)
    local cmd, rest = strtrim(input or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    rest = strtrim(rest or ""):lower()

    if cmd == "test" then
        Alert("Rich Thorium Vein", true)
    elseif cmd == "add" and rest ~= "" then
        db.triggers[rest] = true
        lastSeen = nil
        Print("now alerting on '" .. rest .. "'.")
    elseif (cmd == "remove" or cmd == "del") and rest ~= "" then
        db.triggers[rest] = nil
        Print("removed '" .. rest .. "'.")
    elseif cmd == "list" then
        ListTriggers()
    elseif cmd == "on" or cmd == "off" then
        db.enabled = (cmd == "on")
        Print(db.enabled and "enabled." or "disabled.")
    elseif cmd == "sound" then
        db.sound = not db.sound
        Print("voice clip " .. (db.sound and "on." or "off."))
    elseif cmd == "nearby" then
        db.nearby = not db.nearby
        if SetSoftCVars(db.nearby) then
            Print("proximity alert " .. (db.nearby and ("on (" .. db.range .. " yards).") or "off, game settings restored."))
        else
            Print("can't change that in combat, try again after.")
            db.nearby = not db.nearby
        end
    elseif cmd == "range" and tonumber(rest) then
        db.range = tonumber(rest)
        if db.nearby then SetSoftCVars(true) end
        Print("proximity range set to " .. db.range .. " yards (the game may cap it).")
    elseif cmd == "debug" then
        db.debug = not db.debug
        Print("debug messages " .. (db.debug and "on." or "off."))
    elseif cmd == "text" then
        db.text = not db.text
        Print("on-screen text " .. (db.text and "on." or "off."))
    elseif cmd == "cooldown" and tonumber(rest) then
        db.cooldown = tonumber(rest)
        Print("cooldown set to " .. db.cooldown .. "s.")
    elseif cmd == "channel" and rest ~= "" then
        db.channel = rest:sub(1, 1):upper() .. rest:sub(2)
        Print("sound channel set to " .. db.channel .. ".")
    else
        Print("commands:")
        print("  /nodeon test - play the alert now")
        print("  /nodeon list - show which nodes trigger it")
        print("  /nodeon add <node name> - e.g. /nodeon add small thorium vein")
        print("  /nodeon remove <node name>")
        print("  /nodeon on | off - enable or disable")
        print("  /nodeon nearby - toggle the proximity alert (currently " .. (db.nearby and "on" or "off") .. ")")
        print("  /nodeon range <yards> - proximity range, currently " .. db.range)
        print("  /nodeon debug - print where each alert came from")
        print("  /nodeon sound | text - toggle voice clip / on-screen text")
        print("  /nodeon cooldown <seconds> - currently " .. db.cooldown)
        print("  /nodeon channel <Master|SFX|Dialog> - currently " .. db.channel)
    end
end

---------------------------------------------------------------------------
-- Init
---------------------------------------------------------------------------
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("PLAYER_REGEN_ENABLED")
loader:RegisterEvent("PLAYER_SOFT_INTERACT_CHANGED")
loader:SetScript("OnEvent", function(self, event, name, newGUID)
    if event == "PLAYER_SOFT_INTERACT_CHANGED" then
        if db then CheckSoftInteract(newGUID) end
        return
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_REGEN_ENABLED" then
        if db and db.nearby and not self.cvarsSet then
            self.cvarsSet = SetSoftCVars(true)
        end
        return
    end
    if name ~= ADDON_NAME then return end
    NodeonDB = NodeonDB or {}
    CopyDefaults(DEFAULTS, NodeonDB)
    db = NodeonDB
    HookTooltip(GameTooltip)
    Print("loaded. Alerts when you hover ore (minimap or world) or get near it. Type /nodeon for options.")
end)
