dofile("tests/wowmock.lua")
math.randomseed(tonumber(arg[1]) or 1)
local ns = {}
local inbox = {}
C_ChatInfo.SendAddonMessage = function(p, text, ch, target)
  if ch == "WHISPER" and target == "Bob" or ch == "PARTY" then inbox[#inbox+1] = {to="Bob", raw=text, ch=ch} end
  return 0
end
for _, f in ipairs{"Sha256","Cards","Engine","Life","Net","Session","UI","Holdem"} do
  loadfile("./"..f..".lua")("Holdem", ns)
end
local function fire(ev, ...)
  for _, f in ipairs(allFrames) do local h = f._scripts.OnEvent; if h then h(f, ev, ...) end end
end
fire("ADDON_LOADED", "Holdem")
local alice = ns.session
SlashCmdList.HOLDEM("")
ns.UI.frame._scripts.OnShow()
-- Bob hosts in-process
local bobNet = {
  Me = function() return "Bob" end, IsMe = function(n) return n == "Bob" end,
  SameName = ns.Net.SameName,
  Broadcast = function(msg) inbox[#inbox+1] = {to="Alice", msg=msg, ch="PARTY"} return true end,
  Whisper = function(to, msg) inbox[#inbox+1] = {to="Alice", msg=msg, ch="WHISPER"} end,
  InGroupWith = function() return true end,
}
local bob = ns.Session.New{ net = bobNet, now = GetTime, after = function(s, fn) C_Timer.After(s, fn) end,
  random = function() return string.format("%08x", math.random(0, 0x7fffffff)) end }
local partial = ""
local function pump()
  while #inbox > 0 do
    local m = table.remove(inbox, 1)
    if m.to == "Alice" then
      fire("CHAT_MSG_ADDON", "HOLDEM1", "!" .. m.msg, m.ch, "Bob")
    else
      local flag, body = m.raw:sub(1,1), m.raw:sub(2)
      if flag == "<" then partial = partial .. body
      else if flag == ">" then body = partial .. body partial = "" end
        bob:OnMessage(body, "Alice", m.ch == "WHISPER") end
    end
  end
end
-- log chip throws with the current event
local lastEvent = ""
local origPSF = PlaySoundFile
PlaySoundFile = function(p, ch)
  local n = p:match("([%w_]+)%.ogg$")
  if n == "chip_throw" or n == "allin" or n == "chip_sweep" then print(string.format("  %6.2f THROW(%s)  after: %s", GetTime(), n, lastEvent)) end
end
local origLog = alice.Log
local tooSoon = 0
local showcaseEnds = {}
alice.Log = function(self, t)
  if t and t:find(" dealt") then
    for _, e in ipairs(showcaseEnds) do if e > GetTime() then tooSoon = tooSoon + 1 print("  !! next hand dealt before the showcase ended") end end
    showcaseEnds = {}
  end
  lastEvent = t or lastEvent print(string.format("%6.2f %s", GetTime(), t or "")) return origLog(self, t) end
local SS, SB = ns.UI.ShowShowcase, ns.UI.ShowBanner
local showcases, banners = 0, 0
ns.UI.ShowShowcase = function(hole, best, hand, title, d, board, side) showcases = showcases + 1
  assert(board and #board == 5, "the reveal gets the five table cards")
  local seen = {} for _, c in ipairs(hole) do seen[c] = true end for _, c in ipairs(board) do seen[c] = true end
  for _, c in ipairs(best) do assert(seen[c], "winning card " .. c .. " is among the seven shown") end
  showcaseEnds[#showcaseEnds + 1] = GetTime() + (d or 0) + 0.45 + 6   -- at least 6 s on screen
  print("   SHOWCASE", table.concat(hole, " "), "|", table.concat(best, " "), hand, title) return SS(hole, best, hand, title, d, board, side) end
ns.UI.ShowBanner = function(t, s, d) banners = banners + 1 print("   BANNER", t, s) return SB(t, s, d) end
bob:OpenTable{sb=10, bb=20, stack=1000, maxSeats=6, turnTime=30, game=os.getenv("GAME")}
pump()
alice:Join("Bob") pump()
-- Alice sometimes leaves it to an auto action picked before her turn.
local autoActs, autoMode = 0, nil
local origRun = ns.UI.RunAutoAction
local clickedHand
ns.UI.RunAutoAction = function(o, v)
  local r = origRun(o, v)
  if r then
    autoActs = autoActs + 1
    assert(v.handNo == clickedHand, "auto action from hand " .. tostring(clickedHand) .. " fired in hand " .. v.handNo)
  end
  return r
end
local shownSteps = 0
for step = 1, 1200 do
  advance(0.1); pump()
  local o = alice:MyOptions()
  local vb = ns.UI.autoBtns and ns.UI.autoBtns[1]
  if vb and vb:IsShown() then shownSteps = shownSteps + 1 end
  if not o and vb and vb:IsShown() and not ns.UI.autoAct and math.random() < 0.1 then
    local modes = { "checkfold", "check", "callany" }
    ns.UI.autoBtns[math.random(3)]:Click()
    clickedHand = alice.view.handNo
  end
  autoMode = ns.UI.autoAct
  if o and not autoMode and math.random() < 0.05 then
    local r = math.random()
    if r < 0.1 then alice:Act("fold") elseif r < 0.7 then alice:Act(o.check and "check" or "call")
    elseif o.canRaise then alice:Act("raise", math.min(o.maxTo, o.minTo * 2)) else alice:Act("call") end
    pump()
  end
  local bo = bob:MyOptions()
  if bo and math.random() < 0.05 then
    local r = math.random()
    if r < 0.1 then bob:Act("fold") elseif r < 0.7 then bob:Act(bo.check and "check" or "call")
    elseif bo.canRaise then bob:Act("raise", math.min(bo.maxTo, bo.minTo * 2)) else bob:Act("call") end
    pump()
  end
end

print("showcases", showcases, "banners", banners, "auto actions", autoActs, "auto shown", shownSteps)
assert(showcases > 0 and banners > 0)
assert(autoActs > 0, "auto actions never fired")
-- hand history panel
ns.UI.SetHistoryOpen(true, true)
for i = 1, 100 do advance(0.1); pump() end
ns.UI.RefreshHistory()
local h1 = alice.history[1]
print("history", #alice.history, "newest hand", h1 and h1.no, h1 and h1.winners[1].name, h1 and h1.pot, h1 and tostring(h1.showdown))
assert(#alice.history > 0, "no history")
assert(ns.UI.histRows[1]:IsShown(), "history row not shown")
local sd = 0
for _, e in ipairs(alice.history) do if e.showdown then sd = sd + 1 assert(e.winners[1].hole, "showdown without cards") else assert(not e.winners[1].hole, "fold win leaked cards") end end
print("showdown rows", sd)
-- sit out: with two players, sitting out stops the deals; coming back restarts them
alice:SetAway(true)
for i = 1, 300 do advance(0.1); pump(); local o = alice:MyOptions() if o then alice:Act("fold") pump() end local bo = bob:MyOptions() if bo then bob:Act("call") pump() end end
local function mine(v) for _, s in ipairs(v.seats) do if s.name == alice.me then return s end end end
assert(mine(alice.view).away, "host recorded sit out")
local stalledAt = bob.engine.handNo
for i = 1, 300 do advance(0.1); pump() end
assert(bob.engine.handNo == stalledAt, "dealt while only one player is in")
assert(ns.UI.sitBox:IsShown())
alice:SetAway(false)
for i = 1, 100 do advance(0.1); pump() end
assert(bob.engine.handNo > stalledAt, "game did not resume after coming back")
print("sit out ok, resumed at hand", bob.engine.handNo)
assert(tooSoon == 0, "next hand came before the winning hand was shown")
-- the winner is not named anywhere until the showdown cards have turned
do
  local U = ns.UI
  local function wins(no)
    local n = 0
    for _, l in ipairs(alice.log) do if l:find(" wins %d") then n = n + 1 end end
    return n
  end
  local found, before
  for i = 1, 4000 do
    before = wins()
    advance(0.1); pump()
    local o, bo = alice:MyOptions(), bob:MyOptions()
    if o then alice:Act(o.check and "check" or "call") pump() elseif bo then bob:Act(bo.check and "check" or "call") pump() end
    local h = alice.hand
    if h and h.done and h.showdown then found = h break end
  end
  assert(found, "a showdown happened")
  U.Refresh()
  assert(U.winnerKnown == false, "winner held back when the result arrives")
  assert(found.winLines, "no 'wins' line in the log yet")
  assert(not U.showcase:IsShown(), "winner panel not up yet")
  advance(1.5); U.Refresh()
  assert(U.winnerKnown == false and found.winLines, "still held while the cards turn")
  for _ = 1, 100 do advance(0.1) end
  U.Refresh()
  assert(U.winnerKnown == true and not found.winLines and alice.log[#alice.log]:find(" wins %d") and U.showcase:IsShown(), "winner named once the cards are up")
  print("winner hold ok")
end
-- table cards turn in order even when a hand is checked through in a hurry
do
  local U = ns.UI
  local seen, no, found = {}, nil, nil
  local function watch()
    local v = alice.view
    if v and v.handNo ~= no then no, seen = v.handNo, {} end
    for i, c in ipairs(U.board) do
      if not seen[i] and type(c.shown) == "string" and c.shown ~= "back" then seen[i] = GetTime() end
    end
  end
  for i = 1, 6000 do
    advance(0.1); pump(); watch()
    local o, bo = alice:MyOptions(), bob:MyOptions()
    if o then alice:Act(o.check and "check" or "call") pump() elseif bo then bob:Act(bo.check and "check" or "call") pump() end
    local h = alice.hand
    if h and h.done and h.showdown and h.no == no and not found and i > 5 and next(seen) == nil then found = h.no break end
  end
  assert(found, "a hand reached its showdown before any table card had turned")
  for _ = 1, 120 do advance(0.1); U.Refresh(); watch(); if alice.view.handNo ~= found then break end end
  for i = 1, 5 do assert(seen[i], "table card " .. i .. " turned") end
  for i = 2, 5 do assert(seen[i] >= seen[i - 1], "table card " .. i .. " turned before card " .. (i - 1)) end
  print(("board order ok (%.2f %.2f %.2f %.2f %.2f)"):format(seen[1], seen[2], seen[3], seen[4], seen[5]))
end
-- show my cards: after a fold win the button appears for both players, and
-- pressing it turns the cards over on the other side
do
  local U = ns.UI
  local found
  for i = 1, 3000 do
    advance(0.1); pump()
    local o, bo = alice:MyOptions(), bob:MyOptions()
    if o then alice:Act("fold") pump() elseif bo then bob:Act(bo.check and "check" or "call") pump() end
    local h = alice.hand
    if h and h.done and not h.showdown and h.winners and h.winners[1].name == "Bob" then found = h break end
  end
  assert(found, "Bob won a hand by a fold")
  U.Refresh()
  assert(not U.showBtn:IsShown(), "nothing about the result before the table has shown it")
  for _ = 1, 80 do advance(0.1) U.Refresh() if U.showBtn:IsShown() then break end end
  assert(U.showBtn:IsShown(), "folded player is offered Show my cards")
  U.showBtn:Click(); pump(); U.Refresh()
  assert(found.volShown and found.volShown[alice.me], "Alice's cards are marked shown")
  assert(not U.showBtn:IsShown(), "button goes once shown")
  bob:ShowCards(); pump(); U.Refresh()
  assert(found.volShown.Bob, "Alice sees Bob show")
  local slot = U.slotOf.Bob
  advance(1.5)
  assert(U.seats[slot].cards[1].target ~= "back" and U.seats[slot].cards[1].target ~= nil, "Bob's cards face up on Alice's table")
  print("show cards ok")
end
if os.getenv("GAME") == "omaha" then
  -- pot limit: nobody can shove before the flop, so the replay ends here
  for _, seat in ipairs(ns.UI.seats) do
    if type(seat.count) == "number" and seat:IsShown() then assert(seat.count == 4, "seats lay out four cards") end
  end
  print("ANIM CHECK OK (Omaha)")
  return
end
-- all-in run-out: hands face up first, win chances shown, then the table cards
do
  local U = ns.UI
  local found, seenNo, since = nil, nil, 0
  for i = 1, 4000 do
    advance(0.1); pump()
    local h = alice.hand
    if h and h.done and h.showdown and h.runFrom then found = h break end
    if h and h.no ~= seenNo then seenNo, since = h.no, GetTime() end
    local o, bo = alice:MyOptions(), bob:MyOptions()
    if GetTime() - since < 7 then        -- let the deal finish before anyone acts
    elseif o then
      if o.canRaise and alice.view.street == 0 then alice:Act("raise", o.maxTo) else alice:Act(o.check and "check" or "call") end
      pump()
    elseif bo then bob:Act(bo.check and "check" or "call") pump() end
  end
  assert(found and found.runFrom == 0, "an all-in before the flop was run out")
  U.Refresh()
  local slot = U.slotOf.Bob
  local bobCard, river = U.seats[slot].cards[1], U.board[5]
  advance(1.2); U.Refresh()
  assert(type(bobCard.shown) == "string" and bobCard.shown ~= "back", "Bob's hand is face up straight away")
  assert(type(river.shown) ~= "string" or river.shown == "back", "the river is not out yet")
  assert(U.winnerKnown == false, "no winner named yet")
  for _ = 1, 12 do advance(0.1) end
  assert(U.odds and U.odds.no == found.no and U.odds.pct.Bob and U.odds.pct[alice.me], "win chances are shown")
  assert(U.odds.pct.Bob + U.odds.pct[alice.me] >= 99 and U.odds.pct.Bob + U.odds.pct[alice.me] <= 101)
  assert(U.winnerKnown == false)
  for _ = 1, 140 do advance(0.1) end
  U.Refresh()
  assert(river.shown == found.fullBoard:sub(9, 10), "the river came last")
  assert(U.winnerKnown == true, "then the winner is named")
  print("all-in run-out ok")
end
-- watching: Alice leaves her seat and watches Bob play Cy
do
  local U = ns.UI
  local function settle() for _ = 1, 10 do advance(0.1); pump() end end
  alice:Leave(); settle()
  assert(not alice.host and U.lobby:IsShown())
  alice:FindTables(); settle(); U.Refresh()
  local nt = 0 for k in pairs(alice.tables) do nt = nt + 1 end
  assert(U.tableRows[1]:IsShown() and U.tableRows[1].watch:IsShown(), "tables " .. nt .. " frame " .. tostring(U.frame:IsShown()) .. " lobby " .. tostring(U.lobby:IsShown()))
  U.tableRows[1].watch:Click(); settle(); U.Refresh()
  assert(alice.spectating and alice.view, "watching with a view of the table")
  assert(U.tablePanel:IsShown() and U.seatBtn:IsShown() and not U.sitBox:IsShown() and not U.emoteBtn:IsShown(), "watcher controls")
  assert(not U.foldBtn:IsShown() and not U.rebuyBtn:IsShown() and not U.topupBtn:IsShown())
  U.seatBtn:Click(); settle(); U.Refresh()
  assert(not alice.spectating and U.sitBox:IsShown() and not U.seatBtn:IsShown(), "took a seat from the watch view")
  print("watch ok")
end
do
  -- emotes and throws draw beside the seats, never on a portrait
  local U = ns.UI
  local names = {}
  for name in pairs(U.slotOf) do names[#names + 1] = name end
  table.sort(names)
  assert(#names >= 2, "two seats to throw between")
  U.ShowEmote(names[1], 14)
  U.ShowThrow(U.slotOf[names[1]], U.slotOf[names[2]], 18)
  for _ = 1, 12 do advance(0.1) end
  for slot = 1, 6 do
    local ex, ey = U.EmoteXY(slot)
    local px, py = U.SeatXY(slot, 0, 24)
    assert(math.abs(ex - px) >= 37 + 32 - 4 or math.abs(ey - py) >= 37 + 32 - 4, "emote spot " .. slot .. " is clear of the portrait")
    local nx, ny = U.SeatXY(slot, 0, -20)
    assert(math.abs(ex - nx) >= 67 + 32 or math.abs(ey - ny) >= 17 + 32, "emote spot " .. slot .. " is clear of the name plate at its biggest")
    local tx, ty = U.SeatXY(slot, 0, -46)
    assert(math.abs(ex - tx) >= 64 + 32 or math.abs(ey - ty) >= 9 + 32, "emote spot " .. slot .. " is clear of the tag")
  end
  for _ = 1, 40 do advance(0.1) end
  for id = 1, 16 do       -- every reaction has a motion that stays near its spot
    for k = 0, 24 do
      local dx, dy, scale = U.EMOTE_MOVES[id](k * 0.1)
      assert(math.abs(dx or 0) <= 6 and math.abs(dy or 0) <= 6 and (scale or 1) <= 1.2 and (scale or 1) >= 0.9, "emote " .. id .. " keeps to its spot")
    end
    U.ShowEmote(names[1], id); for _ = 1, 36 do advance(0.1) end
  end
  U.EmotePage(2); U.EmotePage(3); U.StartThrow(17); U.UpdateThrowTargets(); U.StopThrow()
  print("emote ui ok")
end
do
  -- the raise box in big blinds
  local UI = ns.UI
  local was = UI.raiseInBB
  UI.raiseInBB = 20
  UI.SetRaise(250)
  local shown = UI.raiseBox:GetText()
  if type(shown) == "string" then
    assert(shown == "12.5", "250 chips at 20 a blind reads 12.5: " .. shown)
    assert(UI.RaiseChips() == 250)
    UI.SetRaise(400); assert(UI.raiseBox:GetText() == "20" and UI.RaiseChips() == 400)
  end
  UI.raiseInBB = nil
  UI.SetRaise(250)
  if type(shown) == "string" then assert(UI.raiseBox:GetText() == "250" and UI.RaiseChips() == 250) end
  UI.raiseInBB = was
  -- leaving asks first when there is something to lose, and not otherwise
  local sess = UI.session
  if sess.host and sess.view then
    -- as it stands, then as a host with company in the middle of a hand
    local v = sess.view
    local keep = { v.closing, v.street, v.seats, v.players, sess.isHost }
    v.closing, v.street, sess.isHost = nil, 1, true
    v.seats = { { name = sess.me, chips = 500 }, { name = "Bob", chips = 500 } }
    v.players = { { name = sess.me, bet = 20 }, { name = "Bob", bet = 20 } }
    local title, text, yes = UI.LeaveQuestion()
    assert(title == "Leave the table?" and yes == "Leave" and text:find("in this hand") and text:find("next player becomes the host"), tostring(text))
    UI.AskLeave()
    assert(UI.confirm and UI.confirm:IsShown() and sess.host, "asked, still seated")
    UI.confirm:Hide()
    v.seats = { { name = sess.me, chips = 500 } }
    v.street = -1
    assert(UI.LeaveQuestion() == nil, "alone and idle: no question")
    v.closing, v.street, v.seats, v.players, sess.isHost = keep[1], keep[2], keep[3], keep[4], keep[5]
  end
  -- the lobby pager button and the wheel both move through the list
  local keepT = sess.tables
  sess.tables = {}
  for i = 1, 7 do sess.tables["Host" .. i] = { host = "Host" .. i, sb = 10, bb = 20, stack = 500, count = 2, maxSeats = 6 } end
  UI.lobbyFirst = 0
  UI.ScrollLobby("next"); assert(UI.lobbyFirst == 3, "next page: " .. UI.lobbyFirst)
  UI.ScrollLobby("next"); assert(UI.lobbyFirst == 0, "wraps to the start")
  UI.ScrollLobby(1); assert(UI.lobbyFirst == 1)
  UI.ScrollLobby(-5); assert(UI.lobbyFirst == 0)
  sess.tables = keepT
  UI.ScrollLobby(0)
  -- the options page registers without error
  assert(UI.optionsPanel and UI.optionsPanel.name == "Hold'em")
  print("raise box, leave question, options page ok", type(shown))
end
print("ANIM CHECK OK")
