dofile("tests/wowmock.lua")
local ns = {}
for _, f in ipairs{"Sha256","Cards","Engine","Net","Session","UI","Holdem"} do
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
SlashCmdList.HOLDEM("leave")
print("ADDON LOAD TEST OK")
-- themes cycle
for i = 1, 7 do ns.UI.themeBtn._scripts.OnClick() end
print("theme after 7 clicks:", HoldemDB.theme, ns.UI.tableTex and "tex ok")
