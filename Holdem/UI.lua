-- UI: the lobby and the poker table window.

local ADDON_NAME, ns = ...
local Cards, Engine = ns.Cards, ns.Engine

local UI = {}
ns.UI = UI

local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
local SUIT_TEX = { s = "spade", h = "heart", d = "diamond", c = "club" }
local RED = { h = true, d = true }
local BACKDROP = BackdropTemplateMixin and "BackdropTemplate" or nil
local WHITE = "Interface\\Buttons\\WHITE8X8"

local function Comma(n)
    n = tostring(math.floor(tonumber(n) or 0))
    local out = n:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
UI.Comma = Comma

local function SetBackdrop(f, bg, edge, edgeSize)
    if not f.SetBackdrop then return end
    f:SetBackdrop({
        bgFile = WHITE,
        edgeFile = edge or "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = edgeSize or 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
end

local function Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 80, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function Label(parent, text, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    fs:SetText(text or "")
    return fs
end

local function EditBox(parent, width, numeric)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(width or 60, 20)
    e:SetAutoFocus(false)
    if numeric then e:SetNumeric(true) end
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnEnterPressed", e.ClearFocus)
    return e
end

---------------------------------------------------------------------------
-- Card widget
---------------------------------------------------------------------------

local function CreateCard(parent, w, h)
    local c = CreateFrame("Frame", nil, parent, BACKDROP)
    c:SetSize(w, h)
    if c.SetBackdrop then
        c:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        c:SetBackdropBorderColor(0, 0, 0, 0.8)
    end
    c.rank = c:CreateFontString(nil, "OVERLAY")
    c.rank:SetFont(STANDARD_TEXT_FONT, math.floor(h * 0.3), "")
    c.rank:SetPoint("TOPLEFT", 3, -2)
    c.suit = c:CreateTexture(nil, "ARTWORK")
    c.suit:SetSize(w * 0.62, w * 0.62)
    c.suit:SetPoint("BOTTOMRIGHT", -2, 3)
    function c:SetCard(card)
        if not card then self:Hide() return end
        self:Show()
        if card == "back" then
            self:SetBackdropColor(0.16, 0.24, 0.55, 1)
            self.rank:SetText("")
            self.suit:SetTexture(MEDIA .. "spade.tga")
            self.suit:SetVertexColor(0.3, 0.4, 0.75, 0.6)
            return
        end
        local r, s = card:sub(1, 1), card:sub(2, 2)
        self:SetBackdropColor(0.97, 0.97, 0.94, 1)
        self.rank:SetText(r == "T" and "10" or r)
        local col = RED[s] and { 0.82, 0.1, 0.1 } or { 0.08, 0.08, 0.08 }
        self.rank:SetTextColor(col[1], col[2], col[3])
        self.suit:SetTexture(MEDIA .. SUIT_TEX[s] .. ".tga")
        self.suit:SetVertexColor(col[1], col[2], col[3], 1)
    end
    function c:SetDim(dim) self:SetAlpha(dim and 0.45 or 1) end
    c:Hide()
    return c
end

---------------------------------------------------------------------------
-- Main window
---------------------------------------------------------------------------

function UI.Create(session, db)
    UI.session, UI.db = session, db

    local f = CreateFrame("Frame", "HoldemFrame", UIParent, BACKDROP)
    UI.frame = f
    f:SetSize(720, 500)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        db.pos = { point, rel, x, y }
    end)
    if db.pos then
        f:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4])
    else
        f:SetPoint("CENTER")
    end
    SetBackdrop(f, { 0.05, 0.05, 0.07, 0.95 }, "Interface\\DialogFrame\\UI-DialogBox-Border", 24)
    f:Hide()
    tinsert(UISpecialFrames, "HoldemFrame")    -- Escape closes it

    f.title = Label(f, "Hold'em", "GameFontNormalLarge")
    f.title:SetPoint("TOP", 0, -14)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    UI.CreateLobby(f)
    UI.CreateTable(f)

    -- Event log, shared by both panels.
    local log = CreateFrame("ScrollingMessageFrame", nil, f)
    UI.logFrame = log
    log:SetPoint("BOTTOMLEFT", 18, 14)
    log:SetPoint("BOTTOMRIGHT", -18, 14)
    log:SetHeight(64)
    log:SetFontObject(GameFontHighlightSmall)
    log:SetJustifyH("LEFT")
    log:SetFading(false)
    log:SetMaxLines(60)
    log:EnableMouseWheel(true)
    log:SetScript("OnMouseWheel", function(self, d) if d > 0 then self:ScrollUp() else self:ScrollDown() end end)
    UI.loggedCount = 0

    f:SetScript("OnUpdate", function(_, elapsed)
        UI.tick = (UI.tick or 0) + elapsed
        if UI.tick > 0.25 then UI.tick = 0 UI.UpdateTimer() end
    end)
    f:SetScript("OnShow", function()
        if not session.host then session:FindTables() end
        UI.Refresh()
    end)
end

function UI.Toggle()
    if UI.frame:IsShown() then UI.frame:Hide() else UI.frame:Show() end
end

---------------------------------------------------------------------------
-- Lobby
---------------------------------------------------------------------------

function UI.CreateLobby(f)
    local l = CreateFrame("Frame", nil, f)
    UI.lobby = l
    l:SetPoint("TOPLEFT", 20, -44)
    l:SetPoint("BOTTOMRIGHT", -20, 86)
    local db = UI.db

    local h1 = Label(l, "Host a table", "GameFontNormal")
    h1:SetPoint("TOPLEFT", 0, 0)
    local fields = {
        { key = "stack", label = "Starting chips" },
        { key = "sb", label = "Small blind" },
        { key = "bb", label = "Big blind" },
        { key = "maxSeats", label = "Seats (2-6)" },
        { key = "turnTime", label = "Turn timer (sec)" },
    }
    UI.hostFields = {}
    for i, fd in ipairs(fields) do
        local lab = Label(l, fd.label)
        lab:SetPoint("TOPLEFT", 10, -10 - i * 26)
        local e = EditBox(l, 70, true)
        e:SetPoint("TOPLEFT", 150, -6 - i * 26)
        e:SetText(tostring(db[fd.key]))
        UI.hostFields[fd.key] = e
    end
    local open = Button(l, "Open table", 120, function()
        local opts = {}
        for key, e in pairs(UI.hostFields) do opts[key] = tonumber(e:GetText()) or db[key] end
        opts.maxSeats = math.max(2, math.min(6, opts.maxSeats))
        opts.turnTime = math.max(10, math.min(300, opts.turnTime))
        opts.stack = math.max(1, opts.stack)
        opts.sb = math.max(1, opts.sb)
        opts.bb = math.max(opts.sb, opts.bb)
        for k, v in pairs(opts) do db[k] = v end
        if not ns.Net.GroupChannel() then
            UI.session:Log("|cffff8040Join a party or raid first: only group members can sit at your table.|r")
            UI.Refresh()
            return
        end
        UI.session:OpenTable(opts)
        UI.Refresh()
    end)
    open:SetPoint("TOPLEFT", 10, -10 - (#fields + 1) * 26)

    local h2 = Label(l, "Tables in your group", "GameFontNormal")
    h2:SetPoint("TOPLEFT", 330, 0)
    local refresh = Button(l, "Refresh", 80, function() UI.session:FindTables() end)
    refresh:SetPoint("TOPRIGHT", 0, 4)
    UI.tableRows = {}
    for i = 1, 6 do
        local row = CreateFrame("Frame", nil, l)
        row:SetSize(340, 26)
        row:SetPoint("TOPLEFT", 330, -6 - i * 30)
        row.text = Label(row, "", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 0, 0)
        row.text:SetWidth(260)
        row.text:SetJustifyH("LEFT")
        row.join = Button(row, "Join", 60, function()
            if row.host then UI.session:Join(row.host) end
        end)
        row.join:SetPoint("RIGHT", 0, 0)
        UI.tableRows[i] = row
    end
    UI.noTables = Label(l, "No tables found yet. Ask a friend in your group to open one, or open your own.", "GameFontDisableSmall")
    UI.noTables:SetPoint("TOPLEFT", 330, -40)
    UI.noTables:SetWidth(340)
    UI.noTables:SetJustifyH("LEFT")

    local note = Label(l, "Everyone needs the Hold'em addon and must be in your party or raid. Chips are pretend: no gold ever changes hands.", "GameFontDisableSmall")
    note:SetPoint("BOTTOMLEFT", 0, 0)
    note:SetWidth(660)
    note:SetJustifyH("LEFT")
end

function UI.RefreshLobby()
    local s = UI.session
    local list = {}
    for _, t in pairs(s.tables) do list[#list + 1] = t end
    table.sort(list, function(a, b) return a.host < b.host end)
    for i, row in ipairs(UI.tableRows) do
        local t = list[i]
        if t then
            row.host = t.host
            row.text:SetText(string.format("%s's table: %d/%d seated, blinds %s/%s, %s chips",
                t.host, t.count, t.maxSeats or 6, Comma(t.sb), Comma(t.bb), Comma(t.stack)))
            local pending = s.pendingHost == t.host
            row.join:SetText(pending and "..." or "Join")
            row.join:SetEnabled(not pending and t.count < (t.maxSeats or 6))
            row:Show()
        else
            row:Hide()
        end
    end
    UI.noTables:SetShown(#list == 0)
end

---------------------------------------------------------------------------
-- Table
---------------------------------------------------------------------------

-- Seat slots around the felt, clockwise from the bottom (you).
local SLOTS = {
    { 0, -112 }, { -232, -62 }, { -232, 66 }, { 0, 118 }, { 232, 66 }, { 232, -62 },
}
local LAYOUT = {
    [1] = { 1 }, [2] = { 1, 4 }, [3] = { 1, 3, 5 }, [4] = { 1, 2, 4, 6 },
    [5] = { 1, 2, 3, 5, 6 }, [6] = { 1, 2, 3, 4, 5, 6 },
}

local function CreateSeat(parent)
    local s = CreateFrame("Frame", nil, parent, BACKDROP)
    s:SetSize(170, 58)
    SetBackdrop(s, { 0.04, 0.04, 0.05, 0.85 })
    s.name = Label(s, "", "GameFontNormal")
    s.name:SetPoint("TOPLEFT", 8, -7)
    s.name:SetWidth(96)
    s.name:SetJustifyH("LEFT")
    s.chips = Label(s, "", "GameFontHighlightSmall")
    s.chips:SetPoint("TOPLEFT", 8, -24)
    s.status = Label(s, "", "GameFontHighlightSmall")
    s.status:SetPoint("TOPLEFT", 8, -38)
    s.status:SetWidth(100)
    s.status:SetWordWrap(false)
    s.status:SetJustifyH("LEFT")
    s.dealer = CreateFrame("Frame", nil, s, BACKDROP)
    s.dealer:SetSize(18, 18)
    s.dealer:SetPoint("CENTER", s, "TOPLEFT", 2, -2)
    if s.dealer.SetBackdrop then
        s.dealer:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
        s.dealer:SetBackdropColor(0.95, 0.95, 0.9, 1)
        s.dealer:SetBackdropBorderColor(0, 0, 0, 1)
    end
    local d = s.dealer:CreateFontString(nil, "OVERLAY")
    d:SetFont(STANDARD_TEXT_FONT, 11, "")
    d:SetTextColor(0, 0, 0)
    d:SetText("D")
    d:SetPoint("CENTER", 0, 0)
    s.cards = { CreateCard(s, 30, 42), CreateCard(s, 30, 42) }
    s.cards[2]:SetPoint("RIGHT", s, "RIGHT", -7, 0)
    s.cards[1]:SetPoint("RIGHT", s.cards[2], "LEFT", -3, 0)
    return s
end

function UI.CreateTable(f)
    local t = CreateFrame("Frame", nil, f)
    UI.tablePanel = t
    t:SetPoint("TOPLEFT", 14, -38)
    t:SetPoint("BOTTOMRIGHT", -14, 84)

    local felt = CreateFrame("Frame", nil, t, BACKDROP)
    UI.felt = felt
    felt:SetPoint("TOP", 0, -6)
    felt:SetSize(600, 300)
    SetBackdrop(felt, { 0.05, 0.33, 0.17, 1 }, "Interface\\DialogFrame\\UI-DialogBox-Border", 20)
    if felt.SetBackdropBorderColor then felt:SetBackdropBorderColor(0.55, 0.35, 0.15) end

    UI.board = {}
    for i = 1, 5 do
        local c = CreateCard(felt, 44, 62)
        c:SetPoint("CENTER", felt, "CENTER", (i - 3) * 50, 18)
        UI.board[i] = c
    end
    UI.street = Label(felt, "", "GameFontNormalSmall")
    UI.street:SetPoint("BOTTOM", felt, "CENTER", 0, 56)
    UI.pot = Label(felt, "", "GameFontHighlight")
    UI.pot:SetPoint("TOP", felt, "CENTER", 0, -18)
    UI.verify = Label(felt, "", "GameFontHighlightSmall")
    UI.verify:SetPoint("LEFT", UI.pot, "RIGHT", 14, 0)

    UI.seats = {}
    for i = 1, 6 do UI.seats[i] = CreateSeat(felt) end

    -- Action bar.
    local bar = CreateFrame("Frame", nil, t)
    UI.bar = bar
    bar:SetPoint("BOTTOMLEFT", 6, 0)
    bar:SetPoint("BOTTOMRIGHT", -6, 0)
    bar:SetHeight(46)
    local s = function() return UI.session end
    UI.foldBtn = Button(bar, "Fold", 64, function() s():Act("fold") end)
    UI.foldBtn:SetPoint("TOPLEFT", 0, 0)
    UI.callBtn = Button(bar, "Check", 100, function()
        local o = s():MyOptions()
        if o then s():Act(o.check and "check" or "call") end
    end)
    UI.callBtn:SetPoint("LEFT", UI.foldBtn, "RIGHT", 4, 0)
    UI.raiseBtn = Button(bar, "Raise to", 74, function()
        local o = s():MyOptions()
        if not o then return end
        local amt = tonumber(UI.raiseBox:GetText()) or o.minTo
        amt = math.max(o.minTo, math.min(o.maxTo, amt))
        s():Act("raise", amt)
    end)
    UI.raiseBtn:SetPoint("LEFT", UI.callBtn, "RIGHT", 4, 0)
    UI.raiseBox = EditBox(bar, 64, true)
    UI.raiseBox:SetPoint("LEFT", UI.raiseBtn, "RIGHT", 8, 0)
    local function preset(label, width, fn)
        local b = Button(bar, label, width, function()
            local o = s():MyOptions()
            if o then UI.raiseBox:SetText(tostring(math.max(o.minTo, math.min(o.maxTo, math.floor(fn(o)))))) end
        end)
        return b
    end
    -- A pot-sized raise: call first, then raise by the pot after calling.
    local function potTo(o, frac)
        local toCall = o.currentBet - o.myBet
        return o.currentBet + (o.pot + toCall) * frac
    end
    UI.minBtn = preset("Min", 44, function(o) return o.minTo end)
    UI.minBtn:SetPoint("LEFT", UI.raiseBox, "RIGHT", 4, 0)
    UI.halfBtn = preset("1/2 pot", 60, function(o) return potTo(o, 0.5) end)
    UI.halfBtn:SetPoint("LEFT", UI.minBtn, "RIGHT", 2, 0)
    UI.potBtn = preset("Pot", 44, function(o) return potTo(o, 1) end)
    UI.potBtn:SetPoint("LEFT", UI.halfBtn, "RIGHT", 2, 0)
    UI.allinBtn = preset("All-in", 54, function(o) return o.maxTo end)
    UI.allinBtn:SetPoint("LEFT", UI.potBtn, "RIGHT", 2, 0)
    UI.timer = Label(bar, "", "GameFontNormal")
    UI.timer:SetPoint("BOTTOMLEFT", 230, 4)
    UI.actionWidgets = { UI.foldBtn, UI.callBtn, UI.raiseBtn, UI.raiseBox, UI.minBtn, UI.halfBtn, UI.potBtn, UI.allinBtn }

    -- Table controls (second row).
    UI.leaveBtn = Button(bar, "Leave table", 100, function() s():Leave() UI.Refresh() end)
    UI.leaveBtn:SetPoint("BOTTOMRIGHT", 0, 0)
    UI.dealBtn = Button(bar, "Deal", 90, function()
        local sess = s()
        local h = sess.engine and sess.engine.hand
        local running = h and h.street < Engine.DONE
        if sess.paused then
            sess:SetPaused(false)
        elseif running then
            sess:SetPaused(true)
        else
            sess:StartHand()
        end
        UI.Refresh()
    end)
    UI.dealBtn:SetPoint("RIGHT", UI.leaveBtn, "LEFT", -4, 0)
    UI.rebuyBtn = Button(bar, "Rebuy", 80, function() s():Rebuy() end)
    UI.rebuyBtn:SetPoint("RIGHT", UI.leaveBtn, "LEFT", -4, 0)
    UI.statusLine = Label(bar, "", "GameFontDisableSmall")
    UI.statusLine:SetPoint("BOTTOMLEFT", 0, 4)
end

local LAST_TEXT = {
    fold = "Folded", check = "Check", call = "Call", bet = "Bet", raise = "Raise",
    allin = "All-in", sb = "Small blind", bb = "Big blind",
}

function UI.RefreshTable()
    local sess = UI.session
    local v, h = sess.view, sess.hand
    UI.frame.title:SetText(sess.host and (sess.host .. "'s table") or "Hold'em")
    if not v then
        for _, seat in ipairs(UI.seats) do seat:Hide() end
        for _, c in ipairs(UI.board) do c:SetCard(nil) end
        UI.pot:SetText("Joining...")
        UI.street:SetText("")
        UI.verify:SetText("")
        return
    end

    local inHand = v.street and v.street >= 0
    local done = inHand and v.street >= Engine.DONE
    local handInfo = (h and h.no == v.handNo) and h or nil

    -- Board
    local boardStr = v.board or ""
    if done and handInfo and handInfo.fullBoard and handInfo.shown and #handInfo.shown > 1 then
        boardStr = handInfo.fullBoard
    end
    local boardCards = Cards.Split(boardStr)
    for i = 1, 5 do UI.board[i]:SetCard(boardCards[i]) end
    if inHand then
        UI.street:SetText("Hand #" .. v.handNo .. "  ·  " .. Engine.STREET_NAMES[v.street])
        UI.pot:SetText("Pot: " .. Comma(v.pot))
    else
        UI.street:SetText("")
        UI.pot:SetText(#v.seats < 2 and "Waiting for players to join..." or "Waiting for the host to deal...")
    end
    if handInfo and handInfo.verified ~= nil then
        UI.verify:SetText(handInfo.verified and "|cff50ff50Deck verified|r" or "|cffff4040Deck check failed!|r")
    else
        UI.verify:SetText(inHand and "|cffaaaaaaDeck sealed|r" or "")
    end

    -- Seats, rotated so you sit at the bottom.
    local n = #v.seats
    local myIdx = 1
    for i, seat in ipairs(v.seats) do if seat.name == sess.me then myIdx = i end end
    local layout = LAYOUT[math.max(1, math.min(6, n))]
    local players = {}
    for _, p in ipairs(v.players) do players[p.name] = p end
    local winners = {}
    if handInfo and handInfo.winners then
        for _, w in ipairs(handInfo.winners) do winners[w.name] = w end
    end
    for i, frame in ipairs(UI.seats) do frame:Hide() end
    for i, seat in ipairs(v.seats) do
        local slot = layout[((i - myIdx) % n) + 1]
        local frame = UI.seats[slot]
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UI.felt, "CENTER", SLOTS[slot][1], SLOTS[slot][2])
        frame:Show()
        local p = inHand and players[seat.name]
        frame.name:SetText(seat.name)
        frame.chips:SetText(Comma(seat.chips) .. " chips" .. (seat.rebuy and " (rebuy)" or ""))
        frame.dealer:SetShown(v.button == seat.name and inHand)
        local status = ""
        if p then
            if winners[seat.name] and done then
                local w = winners[seat.name]
                status = "|cffffd100Wins " .. Comma(w.amount) .. (w.hand and (", " .. w.hand) or "") .. "|r"
            elseif p.folded then
                status = "|cff888888Folded|r"
            else
                status = LAST_TEXT[p.last] or ""
                if p.bet > 0 then status = (status ~= "" and (status .. " ") or "Bet ") .. Comma(p.bet) end
                if p.allin and p.last ~= "allin" then status = status .. " (all-in)" end
            end
        elseif inHand and not done then
            status = "|cff888888Sitting out|r"
        elseif seat.chips == 0 and not seat.rebuy then
            status = "|cff888888Out of chips|r"
        end
        frame.status:SetText(status)
        local toAct = v.toAct == seat.name and not done
        if frame.SetBackdropBorderColor then
            if toAct then frame:SetBackdropBorderColor(1, 0.82, 0, 1)
            elseif winners[seat.name] and done then frame:SetBackdropBorderColor(0.3, 1, 0.3, 1)
            else frame:SetBackdropBorderColor(0.6, 0.6, 0.6, 1) end
        end
        frame:SetAlpha((p and p.folded) and 0.6 or 1)

        -- Cards: yours face up, others face down, shown hands face up at showdown.
        local hole
        if p and not p.folded then
            if seat.name == sess.me and handInfo and handInfo.hole then
                hole = handInfo.hole
            elseif done and handInfo and handInfo.revealedHoles and handInfo.shown then
                for _, name in ipairs(handInfo.shown) do
                    if name == seat.name and #handInfo.shown > 1 then hole = handInfo.revealedHoles[name] end
                end
            end
            hole = hole or "backback"
        end
        if hole == "backback" then
            frame.cards[1]:SetCard("back"); frame.cards[2]:SetCard("back")
        elseif hole then
            local cs = Cards.Split(hole)
            frame.cards[1]:SetCard(cs[1]); frame.cards[2]:SetCard(cs[2])
        else
            frame.cards[1]:SetCard(nil); frame.cards[2]:SetCard(nil)
        end
    end

    -- Your hand name.
    local status = ""
    if handInfo and handInfo.hole and inHand then
        local mine = Cards.Split(handInfo.hole)
        for _, c in ipairs(Cards.Split(v.board or "")) do mine[#mine + 1] = c end
        if #mine >= 5 then status = "You have: " .. Cards.HandName(mine) end
    end
    UI.statusLine:SetText(status)

    -- Action bar
    local o = sess:MyOptions()
    for _, w in ipairs(UI.actionWidgets) do w:SetShown(o ~= nil) end
    if o then
        UI.callBtn:SetText(o.check and "Check" or ("Call " .. Comma(o.call)))
        UI.raiseBtn:SetText(o.isBet and "Bet" or "Raise to")
        local canRaise = o.canRaise
        for _, w in ipairs({ UI.raiseBtn, UI.raiseBox, UI.minBtn, UI.halfBtn, UI.potBtn, UI.allinBtn }) do
            w:SetShown(canRaise)
        end
        if UI.lastPrompt ~= (v.handNo .. ":" .. v.street .. ":" .. v.currentBet) then
            UI.lastPrompt = v.handNo .. ":" .. v.street .. ":" .. v.currentBet
            UI.raiseBox:SetText(tostring(o.minTo))
            if PlaySound and SOUNDKIT and SOUNDKIT.IG_PLAYER_INVITE then
                PlaySound(SOUNDKIT.IG_PLAYER_INVITE, "Master")
            end
        end
    end

    -- Host / player controls
    UI.leaveBtn:SetText(sess.isHost and "Close table" or "Leave table")
    UI.dealBtn:SetShown(sess.isHost)
    if sess.isHost then
        local eh = sess.engine.hand
        local running = eh and eh.street < Engine.DONE
        if sess.paused then UI.dealBtn:SetText("Resume")
        elseif running then UI.dealBtn:SetText("Pause")
        else UI.dealBtn:SetText("Deal") end
    end
    local mySeat
    for _, seat in ipairs(v.seats) do if seat.name == sess.me then mySeat = seat end end
    UI.rebuyBtn:SetShown(not sess.isHost and mySeat and mySeat.chips == 0 and not mySeat.rebuy)
    if sess.isHost and mySeat and mySeat.chips == 0 and not mySeat.rebuy then
        -- The host rebuys through the same path.
        UI.rebuyBtn:SetShown(true)
        UI.rebuyBtn:ClearAllPoints()
        UI.rebuyBtn:SetPoint("RIGHT", UI.dealBtn, "LEFT", -4, 0)
    else
        UI.rebuyBtn:ClearAllPoints()
        UI.rebuyBtn:SetPoint("RIGHT", UI.leaveBtn, "LEFT", -4, 0)
    end
end

function UI.UpdateTimer()
    local sess = UI.session
    local v = sess and sess.view
    if not v or not v.toAct or not v.timeLeft or not UI.timer then
        if UI.timer then UI.timer:SetText("") end
        return
    end
    local left = math.max(0, math.floor(v.timeLeft - (GetTime() - v.receivedAt)))
    local who = v.toAct == sess.me and "Your turn" or (v.toAct .. "'s turn")
    UI.timer:SetText(who .. ": " .. left .. "s")
    UI.timer:SetShown(true)
end

function UI.Refresh()
    if not UI.frame or not UI.frame:IsShown() then return end
    local sess = UI.session
    local atTable = sess.host ~= nil
    UI.lobby:SetShown(not atTable)
    UI.tablePanel:SetShown(atTable)
    if atTable then UI.RefreshTable() else
        UI.frame.title:SetText("Hold'em")
        UI.RefreshLobby()
    end
    -- New log lines
    local log = sess.log
    if UI.lastLogged ~= log[#log] or UI.loggedCount ~= #log then
        UI.logFrame:Clear()
        for _, line in ipairs(log) do UI.logFrame:AddMessage(line) end
        UI.lastLogged, UI.loggedCount = log[#log], #log
    end
    UI.UpdateTimer()
end
