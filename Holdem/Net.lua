-- Net: addon-to-addon messages with a send queue (to stay under the game's
-- addon-message throttle) and automatic splitting of long messages.

local _, ns = ...

local Net = {}
ns.Net = Net

Net.PREFIX = "HOLDEM1"
local MAX_PAYLOAD = 250          -- the game allows 255 bytes per message
local BURST, REFILL = 8, 1.0     -- game allowance is 10 per prefix, +1 per second

local Send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
local Register = (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix

local queue = {}
local tokens, lastRefill = BURST, 0
local handler           -- function(msg, sender, isWhisper)
local partial = {}      -- sender -> buffered text of a split message

-- WoW: Forever characters have a first and a last name, and different parts
-- of the game spell them differently ("First Last", "First-Last", or just
-- "First"). Names are compared through Net.Canon so those all line up.
function Net.ShortName(name)
    if not name then return nil end
    if Ambiguate then name = Ambiguate(name, "none") or name end
    return (name:gsub("^%s+", ""):gsub("%s+$", ""))
end

function Net.Canon(name)
    if not name then return "" end
    return (name:lower():gsub("[%s%-]+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function firstWord(name)
    return Net.Canon(name):match("^[^ ]+") or ""
end

-- True when a and b name the same character. A bare first name matches a
-- full name with that first name, since that is how UnitName may report it.
function Net.SameName(a, b)
    if not a or not b then return false end
    local ca, cb = Net.Canon(a), Net.Canon(b)
    if ca == cb then return true end
    if not ca:find(" ") or not cb:find(" ") then
        return firstWord(a) == firstWord(b)
    end
    return false
end

function Net.Me()
    return (UnitName("player"))
end

function Net.IsMe(name)
    if Net.SameName(name, UnitName("player")) then return true end
    if GetUnitName and Net.SameName(name, GetUnitName("player", true)) then return true end
    return false
end

function Net.GroupChannel()
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    if GetNumGroupMembers and GetNumGroupMembers() > 0 then return "PARTY" end
end

function Net.InGuild()
    return IsInGuild and IsInGuild() and true or false
end

-- Guild roster cache: canonical name -> { online = bool, class = "WARRIOR" }.
local guildRoster, guildStamp = {}, 0
function Net.RefreshGuild()
    if not Net.InGuild() or not GetNumGuildMembers then guildRoster = {} return end
    local roster = {}
    for i = 1, GetNumGuildMembers() do
        local name, _, _, _, _, _, _, _, online, _, class = GetGuildRosterInfo(i)
        if name then
            roster[Net.Canon(Net.ShortName(name))] = { online = online and true or false, class = class, full = name }
        end
    end
    guildRoster, guildStamp = roster, GetTime()
end

-- Returns the roster entry for a guild member (or nil when unknown).
function Net.GuildMember(name)
    if not name then return nil end
    local key = Net.Canon(Net.ShortName(name))
    if guildRoster[key] then return guildRoster[key] end
    for k, entry in pairs(guildRoster) do
        if Net.SameName(k, key) then return entry end
    end
end

-- Can we still reach this player at a table of the given scope?
-- For guild tables an unknown name counts as reachable: the roster can lag.
-- Is a table's host still there to run it? Stricter than Reachable: a host
-- who is still in the group but has disconnected counts as gone.
function Net.HostOnline(name, scope)
    if not Net.Reachable(name, scope) then return false end
    if scope == "guild" or not UnitIsConnected then return true end
    local units = {}
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do units[#units + 1] = "raid" .. i end
    else
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    for _, unit in ipairs(units) do
        if (UnitExists == nil or UnitExists(unit)) and Net.SameName(name, UnitName(unit)) then
            return UnitIsConnected(unit) and true or false
        end
    end
    return true
end

function Net.Reachable(name, scope)
    if scope == "guild" then
        if Net.IsMe(name) then return true end
        if not Net.InGuild() then return false end
        local m = Net.GuildMember(name)
        return m == nil or m.online
    end
    return Net.InGroupWith(name)
end

function Net.InGroupWith(name)
    if not name then return false end
    if Net.IsMe(name) then return true end
    if UnitInParty and UnitInParty(name) then return true end
    if UnitInRaid and UnitInRaid(name) then return true end
    -- Compare against every group member's name, however it is spelled.
    local units = {}
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do units[#units + 1] = "raid" .. i end
    else
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    for _, unit in ipairs(units) do
        if UnitExists == nil or UnitExists(unit) then
            if Net.SameName(name, UnitName(unit)) then return true end
            if GetUnitName and Net.SameName(name, GetUnitName(unit, true)) then return true end
        end
    end
    return false
end

-- /holdem debug prints every message sent and received.
Net.debug = false
local function Debug(dir, channel, who, text)
    if Net.debug then
        print(("|cff33cc66Hold'em debug|r %s %s %s: %s"):format(dir, channel or "", who or "", (text or ""):sub(1, 120)))
    end
end

local function rawSend(item)
    Debug("send", item.channel, item.target, item.text)
    local ok, result = pcall(Send, Net.PREFIX, item.text, item.channel, item.target)
    -- Newer clients return a result code; 0 or true means sent.
    if ok and (result == nil or result == true or result == 0) then return true end
    if ok and result == 3 then return false end    -- throttled: try again later
    return true                                     -- other failures: drop it
end

local function refill()
    local now = GetTime()
    tokens = math.min(BURST, tokens + (now - lastRefill) * REFILL)
    lastRefill = now
end

local pump = CreateFrame("Frame")
pump:Hide()
pump:SetScript("OnUpdate", function(self)
    refill()
    while queue[1] and tokens >= 1 do
        if not rawSend(queue[1]) then return end
        table.remove(queue, 1)
        tokens = tokens - 1
    end
    if not queue[1] then self:Hide() end
end)

local function enqueue(text, channel, target)
    -- Whispers outside instances are not throttled by the game.
    if channel == "WHISPER" and not (IsInInstance and IsInInstance()) and not queue[1] then
        if rawSend({ text = text, channel = channel, target = target }) then return end
    end
    queue[#queue + 1] = { text = text, channel = channel, target = target }
    pump:Show()
end

local function sendSplit(msg, channel, target)
    if #msg <= MAX_PAYLOAD then
        enqueue("!" .. msg, channel, target)
        return
    end
    local pos = 1
    while pos <= #msg do
        local piece = msg:sub(pos, pos + MAX_PAYLOAD - 1)
        pos = pos + MAX_PAYLOAD
        enqueue((pos > #msg and ">" or "<") .. piece, channel, target)
    end
end

-- Sends to the whole party or raid, or with scope "guild" to the guild.
-- Returns false when there is nobody to send to.
function Net.Broadcast(msg, scope)
    local channel
    if scope == "guild" then
        channel = Net.InGuild() and "GUILD" or nil
    else
        channel = Net.GroupChannel()
    end
    if not channel then return false end
    sendSplit(msg, channel)
    return true
end

-- A plain chat line to the group or guild (the host's table invite).
-- Returns false when there is nobody to say it to.
function Net.Chat(text, scope)
    local channel
    if scope == "guild" then
        channel = Net.InGuild() and "GUILD" or nil
    else
        channel = Net.GroupChannel()
    end
    if not channel then return false end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false end
    send(text, channel)
    return true
end

function Net.Whisper(target, msg)
    sendSplit(msg, "WHISPER", target)
end

function Net.Init(onMessage)
    handler = onMessage
    if Register then Register(Net.PREFIX) end
    local f = CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:SetScript("OnEvent", function(_, _, prefix, text, channel, sender)
        if prefix ~= Net.PREFIX or type(text) ~= "string" then return end
        Debug("recv", channel, sender, text)
        sender = Net.ShortName(sender)
        local flag, body = text:sub(1, 1), text:sub(2)
        local key = sender .. ":" .. (channel == "WHISPER" and "W" or "G")
        if flag == "<" then
            partial[key] = (partial[key] or "") .. body
            return
        elseif flag == ">" then
            body = (partial[key] or "") .. body
            partial[key] = nil
        elseif flag ~= "!" then
            return
        end
        local ok, err = pcall(handler, body, sender, channel == "WHISPER")
        if not ok then geterrorhandler()(err) end
    end)
end
