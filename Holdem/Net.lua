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

function Net.ShortName(name)
    if not name then return nil end
    if Ambiguate then name = Ambiguate(name, "none") end
    return (name:gsub("%-.*$", ""))
end

function Net.Me()
    return (UnitName("player"))
end

function Net.GroupChannel()
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    if GetNumGroupMembers and GetNumGroupMembers() > 0 then return "PARTY" end
end

function Net.InGroupWith(name)
    if name == Net.Me() then return true end
    if UnitInParty and UnitInParty(name) then return true end
    if UnitInRaid and UnitInRaid(name) then return true end
    return false
end

local function rawSend(item)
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

-- Sends to the whole party or raid. Returns false when not in a group.
function Net.Broadcast(msg)
    local channel = Net.GroupChannel()
    if not channel then return false end
    sendSplit(msg, channel)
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
