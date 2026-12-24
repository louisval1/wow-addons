dofile("tests/wowmock.lua")
local ns = {}
for _, f in ipairs{"Sha256","Cards","Engine","Life","Net","Session","UI","Holdem"} do
  loadfile("./"..f..".lua")("Holdem", ns)
end
-- fire ADDON_LOADED on all frames with OnEvent
local function fire(ev, ...)
  for _, f in ipairs(allFrames) do local h = f._scripts.OnEvent; if h then h(f, ev, ...) end end
end
fire("ADDON_LOADED", "Holdem")
local s = ns.session
SlashCmdList.HOLDEM("")
ns.UI.frame._scripts.OnShow()
assert(ns.UI.lobby:IsShown())
-- receive a table advert from Carl
fire("CHAT_MSG_ADDON", "HOLDEM1", "!T^10^20^1000^6^2", "PARTY", "Carl")
ns.UI.Refresh()
assert(ns.UI.tableRows[1]:IsShown())
print("lobby row:", ns.UI.tableRows[1].name._text, ns.UI.tableRows[1].info._text)
-- host a table via button: find the Open table button by calling OpenTable directly
s:OpenTable{stack=1000, sb=10, bb=20, maxSeats=6, turnTime=45}
ns.UI.Refresh()
assert(ns.UI.tablePanel:IsShown())
-- Bob joins
fire("CHAT_MSG_ADDON", "HOLDEM1", "!J", "WHISPER", "Bob")
assert(#s.engine.seats == 2)
advance(2.1)  -- auto start hand
assert(s.engine.hand and s.engine.hand.street == -1, "waiting seeds")
-- Bob's seed
fire("CHAT_MSG_ADDON", "HOLDEM1", "!K^1^deadbeef", "WHISPER", "Bob")
assert(s.engine.hand.street == 0, "dealt")
ns.UI.Refresh()
local v = s.view
print("toAct:", v.toAct, "pot", v.pot, "board", v.board)
print("my tag:", ns.UI.seats[1].tag.text._text, "| my hole:", s.hand.hole, "| pot label:", ns.UI.pot._text)
-- heads-up: Alice button = SB acts first
local o = s:MyOptions()
assert(o, "my turn")
s:Act("call")
assert(s.view.toAct == "Bob")
fire("CHAT_MSG_ADDON", "HOLDEM1", "!A^1^raise^100", "WHISPER", "Bob")
o = s:MyOptions(); print("options: call", o.call, "minTo", o.minTo, "maxTo", o.maxTo)
ns.UI.Refresh()
print("call btn:", ns.UI.callBtn.label._text, "| raise:", ns.UI.raiseBtn.label._text)
s:Act("raise", 1000)  -- all in
fire("CHAT_MSG_ADDON", "HOLDEM1", "!A^1^call^", "WHISPER", "Bob")
ns.UI.Refresh()
print("street:", s.view.street, "verified:", s.hand.verified, s.hand.verifyText)
for i = 1, 6 do local seat = ns.UI.seats[i]; if seat._shown then print("seat", seat.name._text, seat.chips._text, seat.tag.text._text) end end
print("board label:", ns.UI.street._text, ns.UI.pot._text, ns.UI.verify._text)
for i=1,20 do advance(1) end
-- what was sent over the wire
local bytes = 0
for _, m in ipairs(sent) do bytes = math.max(bytes, #m.text) end
print("messages sent:", #sent, "max len:", bytes)
for i = 1, math.min(#sent, 6) do print("  ", sent[i].ch, sent[i].target or "", sent[i].text:sub(1,90)) end
-- whisper of Bob's cards present?
local sawC = false
for _, m in ipairs(sent) do if m.text:match("^!C^") and m.target=="Bob" then sawC = true end end
assert(sawC, "bob got cards")
-- next hand auto (already advanced 20s)
print("hand no:", s.engine.handNo, "street", s.engine.hand.street)
-- group leaves
UnitInParty = function(n) return n=="Alice" end
UnitExists = function(u) return u == "player" end
fire("GROUP_ROSTER_UPDATE")
print("seats after Bob left:", #s.engine.seats)
SlashCmdList.HOLDEM("leave")
print("host now:", s.host, "lobby shown:", ns.UI.lobby:IsShown())
for i = math.max(1,#s.log-10), #s.log do print("  log:", s.log[i]) end
print("sounds played:", #SOUNDS_PLAYED, table.concat(SOUNDS_PLAYED, " "):sub(1, 200))
-- batch 1 widgets build and answer clicks
local sent = {}
SendChatMessage = function(text, ch) sent[#sent+1] = ch .. ": " .. text end
ns.UI.helpBtn:Click(); assert(ns.UI.cheat and ns.UI.cheat:IsShown(), "cheat sheet opens")
ns.UI.helpBtn:Click(); assert(not ns.UI.cheat:IsShown(), "cheat sheet closes")
SlashCmdList.HOLDEM("hands"); assert(ns.UI.cheat:IsShown())
SlashCmdList.HOLDEM("pace slow"); assert(HoldemDB.pace == "slow")
IsInGroup = function() return true end
ns.UI.lobby.open = ns.UI.lobby.open
s:OpenTable{sb=10, bb=20, stack=1000, pace = HoldemDB.pace}
assert(s.pace == "slow")
ns.UI.Refresh()
assert(ns.UI.inviteBtn:IsShown(), "host sees Invite")
ns.UI.inviteBtn:Click()
assert(#sent == 1 and sent[1]:find("^PARTY: I opened a Hold'em table"), tostring(sent[1]))
s.engine.seats[1].chips = 300
s:BroadcastState()
assert(ns.UI.topupBtn:IsShown(), "short stack sees Top up")
ns.UI.topupBtn:Click()
assert(s.engine.seats[1].chips == 1000 and not ns.UI.topupBtn:IsShown(), "topped up between hands")
-- batch 2 widgets
local U = ns.UI
U.gearBtn:Click(); assert(U.settings:IsShown() and not U.cheat:IsShown(), "settings open, cheat sheet shut")
assert(U.settings.sound:GetChecked() == (HoldemDB.sound and true or false))
U.settings.sound:Click(); assert(HoldemDB.sound == false and not U.settings.sound:GetChecked())
U.settings.sound:Click(); assert(HoldemDB.sound == true)
U.settings.minimap:Click(); assert(HoldemDB.minimapHidden == true)
U.settings.minimap:Click(); assert(HoldemDB.minimapHidden == false)
U.settings.notify:Click(); U.settings.notify:Click()
assert(not HoldemDB.keys); U.settings.keys:Click(); assert(HoldemDB.keys == true)
assert(s.pace == "slow"); U.settings.pace:Click(); assert(s.pace == "fast" and HoldemDB.pace == "fast", "pace cycles and applies to the table")
U.settings.scale.GetValue = function() return 120 end
U.settings.scale:GetScript("OnMouseUp")(U.settings.scale); assert(HoldemDB.scale == 1.2)
U.SetScale(1)
U.gearBtn:Click(); assert(not U.settings:IsShown())
assert(U.emoteBtn:IsShown() and not U.emotePop:IsShown())
U.emoteBtn:Click(); assert(U.emotePop:IsShown())
U.sitBox:Click(); assert(s.engine.seats[1].away and U.sitBox:GetChecked(), "sit out box ticks once the host has it")
U.sitBox:Click(); assert(not s.engine.seats[1].away and not U.sitBox:GetChecked())
-- keyboard shortcuts: only when turned on, on your turn, out of combat
do
  local acted, prop = {}, {}
  local realOpt, realAct = s.MyOptions, s.Act
  s.Act = function(_, kind) acted[#acted+1] = kind end
  U.keyFrame.SetPropagateKeyboardInput = function(_, v) prop[#prop+1] = v end
  local key = U.keyFrame:GetScript("OnKeyDown")
  s.MyOptions = function() return { check = false, call = 20, minTo = 40, maxTo = 500, canRaise = true } end
  U.foldBtn:Show(); U.callBtn:Show(); U.raiseBtn:Show()
  HoldemDB.keys = false; key(U.keyFrame, "F"); assert(#acted == 0 and prop[#prop] == true, "off: key passes through")
  HoldemDB.keys = true
  key(U.keyFrame, "W"); assert(#acted == 0 and prop[#prop] == true, "other keys pass through")
  key(U.keyFrame, "F"); assert(acted[1] == "fold" and prop[#prop] == false, "F folds and is swallowed")
  key(U.keyFrame, "C"); assert(acted[2] == "call")
  key(U.keyFrame, "R"); assert(acted[3] == "raise")
  InCombatLockdown = function() return true end
  local n = #prop; key(U.keyFrame, "F"); assert(#acted == 3 and #prop == n, "in combat: untouched")
  InCombatLockdown = function() return false end
  s.MyOptions = function() return nil end
  key(U.keyFrame, "F"); assert(#acted == 3 and prop[#prop] == true, "not your turn: key passes through")
  s.MyOptions, s.Act = realOpt, realAct
  HoldemDB.keys = false
end
assert(#U.histTabs == 2); U.histTabs[2]:Click(); assert(U.histPage == "standings" and U.standRows[1]:IsShown() and not U.standRows[2]:IsShown())
assert(U.standPost:IsShown()); U.histTabs[1]:Click(); assert(U.histPage == "hands")
-- batch 3: muck setting, saved table, tournament choice
U.gearBtn:Click()
U.settings.muck:Click(); assert(HoldemDB.muck == true and s.muckPref == true and s.engine.seats[1].muck == true, "muck wish reaches the host seat")
U.settings.muck:Click(); assert(HoldemDB.muck == false and not s.engine.seats[1].muck)
U.gearBtn:Click()
assert(type(HoldemDB.hostSave) == "table" and HoldemDB.hostSave.seats[1].name == s.me, "host table is saved")
SlashCmdList.HOLDEM("leave")
assert(HoldemDB.hostSave == nil, "closing the table clears the save")
U.Refresh()
assert(U.tourneyChoice and (HoldemDB.tourney or 0) == 0)
U.tourneyChoice:Click(); assert(HoldemDB.tourney == 3)
U.tourneyChoice:Click(nil); U.tourneyChoice:Click(); assert(HoldemDB.tourney == 10)
U.openBtn:Click()
assert(s.isHost and s.engine.tourney == 10 and s.engine.rebuys == 0, "tournament table opened from the lobby")
U.Refresh(); U.UpdateTourney()
assert(U.tourneyText:IsShown() and U.tourneyText:GetText():find("Level 1"), tostring(U.tourneyText:GetText()))
assert(not U.topupBtn:IsShown())
s.engine:AddPlayer("Bob"); s:BroadcastState(); advance = advance or function() end
U.Refresh()
assert(U.dealBtn.label:GetText() == "Start", "host button says Start: " .. tostring(U.dealBtn.label:GetText()))
assert(s.engine.handNo == 0 and not s:StartHand(), "no automatic first hand in a tournament")
U.dealBtn:Click()
assert(s.engine.handNo == 1, "Start deals the first hand")
SlashCmdList.HOLDEM("leave")
HoldemDB.tourney = 0
print("ADDON LOAD TEST OK")
-- themes cycle
for i = 1, 7 do ns.UI.themeBtn._scripts.OnClick() end
print("theme after 7 clicks:", HoldemDB.theme, ns.UI.tableTex and "tex ok")
