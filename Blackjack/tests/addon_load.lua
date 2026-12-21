-- Loads the whole addon against a mock of the WoW API, then plays rounds
-- with a second player (Bob) whose messages arrive as addon messages.
dofile("tests/wowmock.lua")
local ns = {}
for _, f in ipairs{"Sha256","Cards","Engine","Net","Session","UI","Blackjack"} do
  loadfile("./"..f..".lua")("Blackjack", ns)
end
local function fire(ev, ...)
  for _, f in ipairs(allFrames) do local h = f._scripts.OnEvent; if h then h(f, ev, ...) end end
end
local function bob(msg) fire("CHAT_MSG_ADDON", "BJACK1", "!" .. msg, "WHISPER", "Bob") end
fire("ADDON_LOADED", "Blackjack")
local s, UI = ns.session, ns.UI
math.randomseed(tonumber(arg and arg[1]) or 7)
SlashCmdList.BLACKJACK("")
UI.frame._scripts.OnShow()
assert(UI.lobby:IsShown())
fire("CHAT_MSG_ADDON", "BJACK1", "!T^10^500^1000^6^2^group^-1^s", "PARTY", "Carl")
UI.Refresh()
assert(UI.tableRows[1]:IsShown())
print("lobby row:", UI.tableRows[1].name._text, "|", UI.tableRows[1].info._text, "|", UI.tableRows[1].rebuys._text)
-- host a table with the lobby button, side bets offered
BlackjackDB.sideBets = true
UI.openBtn._scripts.OnClick(UI.openBtn)
assert(s.view.sideBets, "side bets offered")
assert(s.isHost and UI.tablePanel:IsShown(), "table open")
bob("J")
assert(#s.engine.seats == 2)
UI.Refresh()

local rounds, verified, splits, doubles, ins = 0, 0, 0, 0, 0
local lastRound
for step = 1, 4000 do
  advance(0.25)
  local v = s.view
  if v then
    local r = s.engine.round
    if v.phase == 1 then
      local me = s:MySeat()
      if me.bet == 0 and me.chips >= 10 and math.random() < 0.3 then
        -- side bets: click your own spots; chips: left adds, right takes off
        local slot = UI.pos[s.me].slot
        for _, kind in ipairs({ "pp", "t3" }) do
          local b = UI.sideSpots[slot][kind]
          assert(b._shown and b.mine, "my side spot is clickable")
          if math.random() < 0.3 then b._scripts.OnClick(b) end
        end
        UI.betBox:SetText("")
        local chip = UI.chipBtns[math.random(1, 2)]
        chip._scripts.OnClick(chip, "LeftButton")
        chip._scripts.OnClick(chip, "LeftButton")
        if math.random() < 0.5 then chip._scripts.OnClick(chip, "RightButton") end
        assert(UI.pending._shown, "pending bet shows on the spot")
        UI.betBtn._scripts.OnClick(UI.betBtn)
        sideRounds = (sideRounds or 0) + ((s.sides.pp or s.sides.t3) and 1 or 0)
      end
      local _, bs = s.engine:FindSeat("Bob")
      if bs and bs.bet == 0 and math.random() < 0.3 then
        if bs.chips < 30 then bob("B") else bob("P^" .. v.round .. "^" .. math.min(bs.chips - 20, 10 * math.random(1, 20)) .. "^10^10") end
      end
      local _, as = s.engine:FindSeat("Alice")
      if as.chips < 10 and as.bet == 0 then UI.rebuyBtn._scripts.OnClick(UI.rebuyBtn) end
    elseif v.phase == 3 then
      if s:MyInsurance() and math.random() < 0.5 then
        local b = math.random() < 0.5 and UI.insureBtn or UI.noInsureBtn
        if b == UI.insureBtn then ins = ins + 1 end
        b._scripts.OnClick(b)
      end
      if math.random() < 0.3 then bob("I^" .. v.round .. "^" .. (math.random() < 0.5 and 1 or 0)) end
    elseif v.phase == 4 and math.random() < 0.5 then
      local o = s.engine:Options()
      if o then
        local kind = "stand"
        local p, hand = s.engine:Current()
        local total = ns.Cards.Total(hand.cards)
        if o.split and math.random() < 0.7 then kind = "split" splits = splits + 1
        elseif o.double and total >= 9 and total <= 11 then kind = "double" doubles = doubles + 1
        elseif total < 17 then kind = "hit" end
        if o.name == "Bob" then bob("A^" .. v.round .. "^" .. kind)
        else
          local btn = ({ hit = UI.hitBtn, stand = UI.standBtn, double = UI.doubleBtn, split = UI.splitBtn })[kind]
          btn._scripts.OnClick(btn)
        end
      end
    end
    if r and r.phase == 6 and lastRound ~= r.no then
      lastRound = r.no
      rounds = rounds + 1
    end
    if s.round and s.round.done and not s.round.counted then
      s.round.counted = true
      assert(s.round.verified, s.round.verifyText)
      verified = verified + 1
    end
  end
  UI.Refresh()
  -- once the result is up, every card on the table shows its face
  if v and v.phase == 6 and UI.resultsAt and GetTime() > UI.resultsAt + 0.5 then
    local n = 0
    for _, p in ipairs(v.players) do
      for hi, h in ipairs(p.hands) do
        for ci, c in ipairs(h.cards) do
          local f = UI.cardPool[p.name .. ":" .. hi .. ":" .. ci]
          assert(f and rawget(f, "shown") == c and f._shown, "card shown " .. p.name .. hi .. ci .. " " .. tostring(f and rawget(f, "shown")) .. " vs " .. c)
          n = n + 1
        end
      end
    end
    for ci, c in ipairs(v.dealer) do
      local f = UI.cardPool["D:" .. ci]
      assert(f and rawget(f, "shown") == c, "dealer card " .. ci .. " " .. tostring(f and rawget(f, "shown")) .. " vs " .. c)
    end
    checkedCards = (checkedCards or 0) + n
  end
  if v and v.phase == 4 then
    local f = UI.cardPool["D:2"]
    assert(not f or rawget(f, "shown") == nil or rawget(f, "shown") == "back", "hole card hidden during play " .. tostring(f and rawget(f, "shown")) .. " " .. table.concat(v.dealer, ","))
  end
end
print("cards checked:", checkedCards, "rounds with my side bets:", sideRounds)
UI.SetHistoryOpen(true, true)
UI.RefreshStats()
print("stats:", UI.statsUI.you._text, "|", UI.statsUI.detail._text, "|", UI.statsUI.board[1].name._text, UI.statsUI.board[1].net._text)
assert(s.stats.rounds > 0)
for _, line in ipairs(UI.TidyLog(s.log)) do last = line end
print("log:", last)
print("rounds:", rounds, "verified:", verified, "splits:", splits, "doubles:", doubles, "insured:", ins)
assert(rounds > 30 and verified >= rounds - 1)
-- the table as the UI shows it at the end
for i = 1, 6 do local seat = UI.seats[i]; if seat._shown then print("seat", seat.name._text, seat.chips._text, seat.tag.text._text) end end
print("phase:", UI.phase._text, "| dealer:", UI.dealerLabel._text, "| verify:", UI.verify._text)
print("history rows:", #(s.history or {}), UI.histRows[1].no._text, UI.histRows[1].pot._text, UI.histRows[1].name._text, UI.histRows[1].others._text)
local bytes = 0
for _, m in ipairs(sent) do bytes = math.max(bytes, #m.text) end
print("messages sent:", #sent, "max len:", bytes)
-- Rebet automatically: with the window closed, the last bet goes down when bets open
BlackjackDB.autoRebet = true
UI.frame:Hide()
local placed, start = false, s.view.round
s.lastBet = s.lastBet or 20
for i = 1, 400 do
  advance(0.25)
  local v, me = s.view, s:MySeat()
  if v.round > start + 1 then break end
  if v.round > start and v.phase == 1 and me.bet > 0 then placed = true break end
  if v.phase == 1 and s.betAsked == v.round and v.round > start and me.bet == 0 then advance(0.5) end
  -- Bob keeps playing so rounds move on
  local _, bs = s.engine:FindSeat("Bob")
  if v.phase == 1 and bs and bs.bet == 0 then bob("P^" .. v.round .. "^10") end
  local o = s.engine:Options()
  if o then if o.name == "Bob" then bob("A^" .. v.round .. "^stand") else s:Act("stand") end end
  if v.phase == 3 then bob("I^" .. v.round .. "^0") s:Insure(false) end
end
assert(placed, "auto rebet placed a bet")
print("auto rebet ok, bet", s:MySeat().bet)
UI.frame:Show()
-- themes cycle and slash commands
for i = 1, 7 do UI.themeBtn._scripts.OnClick() end
for _, c in ipairs{"sound", "scale 1.2", "minimap", "notify", "debug", "debug", "help", "dealer up", "dealer bigger", "dealer 1.2", "dealer reset"} do SlashCmdList.BLACKJACK(c) end
bob("L")
assert(#s.engine.seats == 1)
SlashCmdList.BLACKJACK("leave")
UI.Refresh()
assert(UI.lobby:IsShown() and not s.host)
print("sounds:", #SOUNDS_PLAYED)
print("ADDON LOAD TEST OK")
