-- Feature tests that need whole sessions talking to each other:
-- version check, auto sit-out, pause between hands, top up, invite.
bit = require("bit")
local ns = {}
CreateFrame = function() return setmetatable({}, {__index = function() return function() end end}) end
for _, f in ipairs{"Sha256","Cards","Engine","Net","Session"} do loadfile("./"..f..".lua")("Holdem", ns) end
local Session, Engine = ns.Session, ns.Engine
math.randomseed(7)

local now, timers, inbox, sessions, chat = 0, {}, {}, {}, {}
local function after(sec, fn) timers[#timers+1] = {t = now + sec, fn = fn} end
local function mk(name, version, extra)
  local net = {
    Me = function() return name end,
    Broadcast = function(msg) for n in pairs(sessions) do if n ~= name then inbox[#inbox+1] = {to=n, from=name, msg=msg, w=false} end end return true end,
    Whisper = function(to, msg) inbox[#inbox+1] = {to=to, from=name, msg=msg, w=true} end,
    Reachable = function(n) return sessions[n] ~= nil end,
    Chat = function(text, scope) chat[#chat+1] = {from=name, text=text, scope=scope} return true end,
  }
  local env = { net = net, now = function() return now end, after = after, version = version,
    random = function() return string.format("%08x", math.random(0, 0x7fffffff)) end }
  for k, v in pairs(extra or {}) do env[k] = v end
  local s = Session.New(env)
  sessions[name] = s
  return s
end
local function pump()
  local guard = 0
  while #inbox > 0 do
    guard = guard + 1; assert(guard < 100000)
    local m = table.remove(inbox, 1)
    local s = sessions[m.to]
    if s then s:OnMessage(m.msg, m.from, m.w) end
  end
end
local function tick(dt)
  now = now + dt
  local due = {}
  for i = #timers, 1, -1 do if timers[i].t <= now then table.insert(due, 1, table.remove(timers, i)) end end
  table.sort(due, function(a,b) return a.t < b.t end)
  for _, t in ipairs(due) do t.fn(); pump() end
end
local function run(sec) for _ = 1, sec * 4 do tick(0.25) end end
local function reset() now, timers, inbox, sessions, chat = 0, {}, {}, {}, {} end
local function logHas(s, pat) for _, l in ipairs(s.log) do if l:find(pat) then return true end end return false end
-- whoever is to act does it (check or call), unless skip[name]
local function playOn(skip, secs)
  for _ = 1, (secs or 30) * 4 do
    for name, s in pairs(sessions) do
      local o = s:MyOptions()
      if o and not (skip and skip[name]) then s:Act(o.check and "check" or "call") pump() end
    end
    tick(0.25)
  end
end
_G.T = { mk = mk, pump = pump, tick = tick, run = run, reset = reset, logHas = logHas, playOn = playOn,
  sessions = function() return sessions end, chat = function() return chat end, now = function() return now end, ns = ns }

-- Version check -----------------------------------------------------------
do
  local C = Session.CompareVersions
  assert(C("1.6.7", "1.6.7") == 0 and C("1.6.6", "1.6.7") == -1 and C("1.7.0", "1.6.9") == 1)
  assert(C("1.6.7-dev2", "1.6.7") == -1 and C("1.6.7-dev3", "1.6.7-dev2") == 1 and C("1.6.7-dev1", "1.6.6") == 1)
  assert(C("junk", "1.6.7") == nil)
  local host = mk("Host", "1.6.7"); local old = mk("Old", "1.6.6"); local same = mk("Same", "1.6.7")
  local ancient = mk("Ancient", nil)
  host:OpenTable{sb=10, bb=20, stack=500, turnTime=30}; pump()
  host.paused = true
  old:Join("Host"); same:Join("Host"); pump()
  -- a build from before the check sends a bare J
  ancient.pendingHost = "Host"; ancient:SendToHost("J"); pump()
  assert(logHas(host, "Old has an older Hold'em %(1%.6%.6%)"), "host told about old player")
  assert(logHas(old, "older than the host's %(1%.6%.7%)"), "old player told to update")
  assert(not logHas(host, "Same has") and not logHas(same, "older"), "same version: silence")
  assert(logHas(host, "Ancient has an older Hold'em"), "host told about pre-check player")
  assert(logHas(ancient, "Your Hold'em is older than the host's"), "pre-check player told through M")
  local n = #host.log
  old:SendToHost("J^1.6.6"); pump()
  for i = n + 1, #host.log do assert(not host.log[i]:find("older Hold'em"), "told once only") end
  reset()
  local h2 = mk("Host", "1.6.6"); local new = mk("New", "1.6.7-dev2")
  h2:OpenTable{sb=10, bb=20, stack=500, turnTime=30}; pump(); h2.paused = true
  new:Join("Host"); pump()
  assert(logHas(h2, "newer Hold'em") and logHas(new, "host's Hold'em %(1%.6%.6%) is older"), "newer joiner")
  print("version check ok")
  reset()
end

-- AFK auto sit-out ---------------------------------------------------------
do
  local host = mk("Host"); local bob = mk("Bob"); local cat = mk("Cat")
  host:OpenTable{sb=10, bb=20, stack=500, turnTime=10, pace = "fast"}; pump()
  bob:Join("Host"); cat:Join("Host"); pump()
  local _, seat = host.engine:FindSeat("Cat")
  for _ = 1, 120 do if seat.away then break end playOn({ Cat = true }, 1) end
  assert(seat.away, "Cat was sat out after missing turns")
  assert(not logHas(host, "your shuffle seed arrived too late"), "host isn't told its seed was late")
  assert(logHas(host, "Cat missed 2 turns in a row and is sitting out"), "event logged")
  assert(cat.view.seats[3].away or cat.view.seats[2].away, "Cat sees it")
  local hands = host.engine.handNo
  playOn(nil, 40)
  assert(host.engine.handNo > hands and not host.engine:InHand("Cat"), "game goes on without Cat")
  cat:SetAway(false); pump()
  assert(not seat.away, "Cat came back")
  -- one timeout then an action of their own: counter starts over
  host.timeouts.Bob = 1
  playOn(nil, 30)
  assert(host.timeouts.Bob == nil, "acting resets the count")
  print("afk sit-out ok")
  reset()
end

-- Pause between hands --------------------------------------------------------
do
  local function gap(pace)
    reset()
    local host = mk("Host"); local bob = mk("Bob")
    host:OpenTable{sb=10, bb=20, stack=500, turnTime=30, pace = pace}; pump()
    bob:Join("Host"); pump(); run(6)
    -- first to act folds: a fold win
    for _, s in pairs(sessions) do if s:MyOptions() then s:Act("fold") pump() break end end
    local t0, no = now, host.engine.handNo
    assert(bob.hand.nextIn == Session.PACES[pace or "normal"][1], "players are told the wait")
    while host.engine.handNo == no do tick(0.25) assert(now - t0 < 40) end
    return now - t0, host, bob
  end
  local fast, normal, slow = gap("fast"), gap(nil), gap("slow")
  assert(fast >= 4 and fast < 5 and normal >= 7 and normal < 8 and slow >= 10 and slow < 11,
    ("gaps %.2f %.2f %.2f"):format(fast, normal, slow))
  local _, host, bob = gap("fast")
  assert(host:SetPace("slow") and host.pace == "slow"); pump()
  assert(logHas(bob, "pause between hands to slow"))
  assert(not host:SetPace("bogus") and not bob:SetPace("fast"))
  print("pause between hands ok")
  reset()
end

-- Top up ---------------------------------------------------------------------
do
  local E = Engine
  local e = E.New{sb=10, bb=20, stack=1000, rebuys=2}
  e:AddPlayer("A"); e:AddPlayer("B")
  local _, a = e:FindSeat("A")
  assert(not e:TopUp("A"), "full stack: no top up")
  a.chips = 400
  local ok, how = e:TopUp("A")
  assert(ok and how == "done" and a.chips == 1000 and a.rebuys == 1)
  a.chips = 300
  assert(e:BeginHand("s1")); e:Deal()
  ok, how = e:TopUp("A")
  assert(ok and how == "queued" and a.topup and a.chips < 1000, "queued during a hand")
  ok, how = e:TopUp("A"); assert(ok and how == "cancelled" and not a.topup)
  assert(e:TopUp("A"))
  local o = e:Options(); e:Act(o.name, "fold")
  assert(e.hand.street == E.DONE and a.chips < 1000, "not applied until the next deal")
  assert(e:BeginHand("s2")); assert(a.chips == 1000 and a.rebuys == 2 and e.toppedUp[1] == "A")
  e:Deal(); o = e:Options(); e:Act(o.name, "fold")
  a.chips = 100
  ok, how = e:TopUp("A"); assert(not ok and how:find("no rebuys left"))
  local e2 = E.New{sb=10, bb=20, stack=1000, rebuys=0}
  e2:AddPlayer("A"); e2:AddPlayer("B"); select(2, e2:FindSeat("A")).chips = 5
  assert(not e2:TopUp("A"), "off when rebuys are off")
  -- over the wire
  local host = mk("Host"); local bob = mk("Bob")
  host:OpenTable{sb=10, bb=20, stack=500, turnTime=30, rebuys = 1}; pump()
  bob:Join("Host"); pump(); run(6)
  local _, bs = host.engine:FindSeat("Bob")
  bs.chips = 200
  bob:TopUp(); pump()
  assert(bs.topup == true, "Bob (blind posted) queued a top up")
  local mine; for _, s in ipairs(bob.view.seats) do if s.name == "Bob" then mine = s end end
  assert(mine.topup, "Bob sees it queued")
  for _, s in pairs(sessions) do if s:MyOptions() then s:Act("fold") pump() break end end
  run(9)
  assert(bs.rebuys == 1 and not bs.topup and bs.chips >= 470, "given out at the next deal")
  assert(logHas(bob, "Bob topped up to 500"))
  print("top up ok")
  reset()
end

-- Invite ---------------------------------------------------------------------
do
  local host = mk("Host"); local bob = mk("Bob")
  host:OpenTable{sb=10, bb=20, stack=500, turnTime=30, scope = "guild"}; pump()
  assert(host:Invite() and #chat == 1 and chat[1].scope == "guild" and chat[1].text:find("blinds 10/20"))
  assert(not host:Invite() and #chat == 1, "throttled")
  now = now + 31
  assert(host:Invite() and #chat == 2)
  assert(not bob:Invite(), "only the host invites")
  print("invite ok")
  reset()
end
-- Emotes ---------------------------------------------------------------------
do
  local seen = {}
  local function watch(name) return { onChange = function(_, what, data) if what == "emote" then seen[#seen+1] = name .. ":" .. data.name .. ":" .. data.id end end } end
  local host = mk("Host", nil, watch("Host")); local bob = mk("Bob", nil, watch("Bob")); local eve = mk("Eve", nil, watch("Eve"))
  host:OpenTable{sb=10, bb=20, stack=500, turnTime=30}; pump(); host.paused = true
  bob:Join("Host"); pump()
  bob:Emote(3); pump()
  table.sort(seen)
  assert(#seen == 2 and seen[1] == "Bob:Bob:3" and seen[2] == "Host:Bob:3", table.concat(seen, " "))
  bob:Emote(4); pump()
  assert(#seen == 2, "one emote every couple of seconds")
  now = now + 3
  bob:Emote(99); bob:Emote(0); bob:Emote(1.5); pump()
  assert(#seen == 2, "bad emote numbers ignored")
  host:Emote(8); pump()
  assert(#seen == 4, "host emotes too")
  -- someone who isn't seated can't make the table show emotes
  eve.host = "Host"; eve:Emote(2); pump(); eve.host = nil
  assert(#seen == 4, "not seated: ignored")
  print("emotes ok")
  reset()
end

-- Stats and standings -----------------------------------------------------------
do
  local host = mk("Host"); local bob = mk("Bob"); local cat = mk("Cat")
  host:OpenTable{sb=10, bb=20, stack=500, turnTime=30, pace = "fast"}; pump()
  bob:Join("Host"); cat:Join("Host"); pump()
  playOn(nil, 60)
  local played = host.engine.handNo - ((host.engine.hand and host.engine.hand.street < Engine.DONE) and 1 or 0)
  assert(played >= 3, "some hands were played")
  for _, s in pairs(sessions) do
    local st = s:Standings()
    assert(#st == 3)
    local net, won = 0, 0
    for i, r in ipairs(st) do
      net = net + r.net; won = won + r.won
      if i > 1 then assert(st[i - 1].net >= r.net, "sorted best first") end
      assert(r.hands == played, r.name .. " played " .. r.hands .. " of " .. played)
    end
    -- chips only move between players (the pot of a running hand is not in a stack)
    local pot = (s.view.street and s.view.street < Engine.DONE) and s.view.pot or 0
    assert(net + pot == 0, "nets cancel out: " .. net .. " pot " .. pot)
    assert(won >= played, "each hand has a winner")
  end
  -- a rebuy counts against you
  local _, bs = host.engine:FindSeat("Bob")
  local before
  for _, r in ipairs(host:Standings()) do if r.name == "Bob" then before = r.net end end
  host.paused = true
  playOn(nil, 20)
  bs.chips = 0; bob:Rebuy(); pump()
  for _, r in ipairs(bob:Standings()) do if r.name == "Bob" then assert(r.net == 500 - 1000, "net after rebuy " .. r.net) end end
  assert(host:PostStandings() and #chat >= 1 and chat[1].text:find("^Hold'em standings after %d+ hands: 1%. "), chat[1] and chat[1].text)
  assert(not host:PostStandings(), "throttled")
  assert(not bob:PostStandings(), "host only")
  print("stats and standings ok")
  reset()
end
print("features ok")
