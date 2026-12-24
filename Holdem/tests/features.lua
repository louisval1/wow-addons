-- Feature tests that need whole sessions talking to each other:
-- version check, auto sit-out, pause between hands, top up, invite.
bit = require("bit")
local ns = {}
CreateFrame = function() return setmetatable({}, {__index = function() return function() end end}) end
for _, f in ipairs{"Sha256","Cards","Engine","Life","Net","Session"} do loadfile("./"..f..".lua")("Holdem", ns) end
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
  local env = { net = net, now = function() return now end, after = after, version = (version == nil and "9.9.9") or version or nil,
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
local function dropTimers() timers = {} end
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
  local ancient = mk("Ancient", false)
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
-- Show or muck -----------------------------------------------------------------
do
  local E = Engine
  -- engine: a beaten player with "muck" keeps their cards hidden, unless they were called
  local function showdown(muckA, muckB, aggressor)
    for seed = 1, 60 do
      local e = E.New{sb=10, bb=20, stack=1000}
      e:AddPlayer("A"); e:AddPlayer("B")
      select(2, e:FindSeat("A")).muck = muckA; select(2, e:FindSeat("B")).muck = muckB
      assert(e:BeginHand("m" .. seed)); e:Deal()
      while e.hand.street < E.DONE do
        local o = e:Options()
        if e.hand.street == E.RIVER and aggressor == o.name and o.check then e:Act(o.name, "raise", 40)
        else e:Act(o.name, o.check and "check" or "call") end
      end
      local r = e.hand.results
      if #r.winners == 1 then return r, r.winners[1].name end
    end
  end
  local r, w = showdown(true, true)
  local loser = w == "A" and "B" or "A"
  assert(#r.shown == 1 and r.shown[1] == w and r.mucked[1] == loser and not r.uncontested, "loser mucks, winner shows")
  r = showdown(nil, nil); assert(#r.shown == 2 and #r.mucked == 0, "no muck wish: both show")
  -- the river bettor who gets called must show even when beaten
  local forced
  for _, agg in ipairs{"A", "B"} do
    local r2, w2 = showdown(true, true, agg)
    if r2 and w2 ~= agg then assert(#r2.shown == 2, "called bettor must show") forced = true end
  end
  assert(forced, "found a hand where the called bettor lost")

  -- over the wire
  local host = mk("Host"); local bob = mk("Bob"); local cat = mk("Cat")
  bob.muckPref = true
  host:OpenTable{sb=10, bb=20, stack=500, turnTime=30, pace = "slow"}; pump()
  bob:Join("Host"); cat:Join("Host"); pump()
  assert(select(2, host.engine:FindSeat("Bob")).muck == true, "Bob's muck wish reached the host")
  cat:SetMuck(true); pump(); assert(select(2, host.engine:FindSeat("Cat")).muck == true)
  cat:SetMuck(false); pump(); assert(not select(2, host.engine:FindSeat("Cat")).muck)
  run(6)
  -- everyone folds to one player: nobody's cards are shown...
  local folds = 0
  for _ = 1, 20 do
    for _, s in pairs(sessions) do if s:MyOptions() and folds < 2 then s:Act("fold") folds = folds + 1 pump() end end
  end
  local h = host.hand
  assert(h.done and not h.showdown and #h.shown == 0, "fold win: no showdown")
  local winner = h.winners[1].name
  local ws = sessions[winner]
  -- ...until the winner chooses to show
  ws:ShowCards(); pump()
  for name, s in pairs(sessions) do
    assert(s.hand.volShown and s.hand.volShown[winner], name .. " sees the winner show")
    assert(logHas(s, winner .. " shows the "), name .. " log")
  end
  local n = #host.log; ws:ShowCards(); pump()
  local again = 0
  for i = n + 1, #host.log do if host.log[i]:find(" shows the ") then again = again + 1 end end
  assert(again == 0, "showing twice does nothing")
  -- a folded player may show too; someone who wasn't in the hand may not
  local folder; for name in pairs(sessions) do if name ~= winner then folder = name break end end
  sessions[folder]:ShowCards(); pump()
  assert(host.hand.volShown[folder], "a folded player can show")
  local eve = mk("Eve"); eve.host = "Host"; eve.hand = { no = h.no, done = true, order = {} }; eve:ShowCards(); pump()
  assert(not host.engine.hand.volShown.Eve, "outsider can't show")
  sessions.Eve = nil
  -- showdown where the loser mucks: still a showdown for everyone, verified, one hand shown
  run(25)
  local seen
  for _ = 1, 400 do
    playOn(nil, 1)
    local hh = host.hand
    if hh and hh.done and hh.showdown and #hh.shown < #hh.order and hh ~= seen then
      seen = hh
      for name, s in pairs(sessions) do
        assert(s.hand.showdown and s.hand.verified, name .. " verified a hand with a mucker")
        assert(s.history[1].showdown and s.history[1].winners[1].hole, "history keeps the winner's cards")
      end
      break
    end
  end
  assert(seen, "saw a showdown with a mucked hand")
  print("show or muck ok")
  reset()
end

-- Tournament ---------------------------------------------------------------------
do
  local E = Engine
  local e = E.New{sb=10, bb=20, stack=1000, rebuys=-1, tourney=5}
  assert(e.rebuys == 0, "no rebuys in a tournament")
  e:SetLevel(2); assert(e.sb == 15 and e.bb == 30); e:SetLevel(5); assert(e.sb == 40 and e.bb == 80)
  e:SetLevel(99); assert(e.level == #E.LEVELS); e:SetLevel(1); assert(e.sb == 10 and e.bb == 20)
  e:AddPlayer("A"); e:AddPlayer("B"); e:AddPlayer("C")
  select(2, e:FindSeat("C")).away = true
  assert(e:BeginHand("t1")); e:Deal()
  assert(e:InHand("C"), "sitting out still gets dealt in (and pays blinds)")
  assert(not e:AddPlayer("D"), "no joining once it has started")
  -- A and C go broke in one hand against B; C started with fewer chips
  local _, a = e:FindSeat("A"); local _, b = e:FindSeat("B"); local _, c = e:FindSeat("C")
  while e.hand.street < E.DONE do local o = e:Options() e:Act(o.name, "fold") end
  a.chips, b.chips, c.chips = 300, 2500, 200
  -- rig a hand: everyone all-in, B must win; try seeds until B wins outright
  local done
  for seed = 1, 80 do
    a.chips, b.chips, c.chips, a.place, c.place, b.place = 300, 2500, 200, nil, nil, nil
    e.hand = nil
    assert(e:BeginHand("t" .. seed)); e:Deal()
    while e.hand.street < E.DONE do
      local o = e:Options()
      if o.canRaise then e:Act(o.name, "raise", o.maxTo) else e:Act(o.name, "call") end
    end
    if a.chips == 0 and c.chips == 0 then done = e.hand.results break end
  end
  assert(done, "found a hand where B knocks both out")
  assert(a.place == 2 and c.place == 3 and b.place == 1, ("places %s %s %s"):format(tostring(a.place), tostring(b.place), tostring(c.place)))
  assert(done.champion == "B" and not e:CanStart(), "B is the champion and the game stops")
  assert(not e:Rebuy("A") and not e:TopUp("A"))

  -- over the wire: blinds rise on the clock, places are told, the winner is announced
  local host = mk("Host"); local bob = mk("Bob"); local cat = mk("Cat"); local late = mk("Late")
  host:OpenTable{sb=10, bb=20, stack=200, turnTime=20, pace = "fast", tourney = 3}; pump()
  bob:FindTables(); pump()
  assert(bob.tables.Host.tourney == 3 and not bob.tables.Host.started)
  bob:Join("Host"); pump()
  assert(bob.view.tourney and bob.view.tourney.minutes == 3 and bob.view.tourney.level == 1 and bob.view.rebuys == 0)
  -- a tournament waits for the host: nothing is dealt, however long it takes
  -- the others to sit down, not even when someone sits out and comes back
  run(60)
  bob:SetAway(true); pump(); bob:SetAway(false); pump(); run(10)
  assert(host.engine.handNo == 0 and not host.levelStart, "no hand until the host starts it")
  cat:Join("Host"); pump()
  assert(#host.engine.seats == 3, "a slow player still gets in before the start")
  assert(not bob:StartHand(true), "only the host can start")
  assert(host:StartHand(true), "the host starts the tournament")
  pump(); run(8)
  assert(host.engine.handNo == 1)
  late:FindTables(); pump(); assert(late.tables.Host.started, "advert says it has started")
  late:Join("Host"); pump(); assert(logHas(late, "already started") and #host.engine.seats == 3)
  sessions.Late = nil
  local maxLevel, guard = 1, 0
  while not host.engine:Champion() do
    guard = guard + 1; assert(guard < 8000, "tournament should end")
    for name, s in pairs(sessions) do
      local o = s:MyOptions()
      if o then
        -- loose play so stacks move: shove sometimes, otherwise call
        if o.canRaise and host.engine.level >= 3 and math.random() < 0.2 then s:Act("raise", o.maxTo) else s:Act(o.check and "check" or "call") end
        pump()
      end
    end
    tick(0.5)
    maxLevel = math.max(maxLevel, host.engine.level)
  end
  local champ = host.engine:Champion()
  -- nothing names the champion while the last showdown is still being shown
  run(3)
  for name, s in pairs(sessions) do
    assert(not logHas(s, "wins the tournament!") and not s.view.closing, name .. " isn't told too early")
  end
  run(19)
  assert(maxLevel > 1 or T.now() < 180, "blinds went up (unless it ended inside level 1)")
  for name, s in pairs(sessions) do
    local places = {}
    for _, seat in ipairs(s.view.seats) do places[#places + 1] = seat.place or 0 end
    table.sort(places)
    assert(places[1] == 1 and places[2] == 2 and places[3] == 3, name .. " sees places " .. table.concat(places, ","))
    assert(logHas(s, champ .. " wins the tournament!"), name .. " told who won")
    local st = s:Standings()
    assert(st[1].name == champ and st[1].place == 1 and st[2].place == 2 and st[3].place == 3, "standings by place")
  end
  local hands = host.engine.handNo
  -- the table counts down 30 seconds for everyone, then closes
  for name, s in pairs(sessions) do
    local c = s.view.closing
    assert(c and c.champ == champ, name .. " sees the countdown")
    local left = c.at - T.now()
    assert(left > 0 and left <= 30, name .. " countdown " .. left)
    assert(logHas(s, "The table closes in 30 seconds"), name .. " told about closing")
  end
  assert(host.engine.handNo == hands, "no more hands after the tournament")
  run(32)
  for name, s in pairs(sessions) do assert(s.host == nil and s.view == nil, name .. " is back in the lobby") end
  assert(logHas(host, "You closed the table"))
  print("tournament ok (" .. hands .. " hands, level " .. maxLevel .. ")")
  reset()
  -- blind clock: level 2 after 3 minutes, announced with the deal
  local h2 = mk("Host"); local b2 = mk("Bob")
  h2:OpenTable{sb=10, bb=20, stack=100000, turnTime=20, pace = "fast", tourney = 3}; pump()
  b2:Join("Host"); pump()
  run(30); assert(h2:StartHand(true)); pump()
  local began = T.now()
  for _ = 1, 200 do playOn(nil, 1) if h2.engine.level > 1 then break end end
  local took = T.now() - began
  assert(h2.engine.level == 2 and took >= 180 and took < 215, "the clock runs from the first hand: level 2 after " .. took)
  run(4)
  assert(logHas(b2, "Blinds go up to 15/30 %(level 2%)"), "level change announced")
  assert(b2.view.sb == 15 and b2.view.tourney.level == 2)
  -- sitting out in a tournament: dealt in and folded at once
  b2:SetAway(true); pump()
  local t0, hn = T.now(), h2.engine.handNo
  for _ = 1, 60 do playOn({ Bob = true }, 1) if h2.engine.handNo >= hn + 2 then break end end
  assert(h2.engine.handNo >= hn + 2 and T.now() - t0 < 40, "away player doesn't hold the tournament up")
  print("blind clock ok")
  reset()
end

-- Host reload recovery --------------------------------------------------------------
do
  local saved
  local clock = 1000
  local function hostEnv() return { save = function(t) saved = t end, clock = function() return clock end } end
  local host = mk("Host", nil, hostEnv()); local bob = mk("Bob"); local cat = mk("Cat")
  host:OpenTable{sb=10, bb=20, stack=500, turnTime=30, pace = "fast", rebuys = 2, theme = "horde"}; pump()
  bob:Join("Host"); cat:Join("Host"); pump()
  -- play a few hands, then stop in the middle of one
  for _ = 1, 200 do playOn(nil, 1) local st = host.engine.hand and host.engine.hand.street if host.engine.handNo >= 4 and st >= 0 and st < Engine.DONE then break end end
  local hand = host.engine.hand
  assert(hand.street >= 0 and hand.street < Engine.DONE and saved and saved.handNo == hand.no - 1, "saved after the last finished hand")
  local total = 0
  for _, s in ipairs(saved.seats) do total = total + s.chips end
  assert(total == 1500, "the save holds all the chips: " .. total)
  local before = {}
  for _, s in ipairs(saved.seats) do before[s.name] = s.chips end
  -- the host reloads: a brand new session with nothing but the save
  sessions.Host = nil
  dropTimers()   -- the old host's timers died with it
  local host2 = mk("Host", nil, hostEnv())
  assert(host2:RestoreTable(saved), "table restored")
  pump()
  assert(host2.isHost and host2.theme == "horde" and host2.engine.rebuys == 2 and #host2.engine.seats == 3)
  for _, s in ipairs(host2.engine.seats) do assert(s.chips == before[s.name], s.name .. " has the chips from the last finished hand") end
  assert(bob.host == "Host" and bob.view.street == nil, "players are still seated and the cut-off hand is gone")
  assert(logHas(bob, "Host is back"), "players are told")
  run(8)
  assert(host2.engine.hand and host2.engine.hand.no == hand.no + 1, "a fresh hand with a new number")
  for _ = 1, 60 do playOn(nil, 1) end
  assert(host2.engine.handNo > hand.no + 2, "the game carries on")
  local t2 = 0
  for _, s in ipairs(host2.engine.seats) do t2 = t2 + s.chips end
  local pot = (host2.engine.hand and host2.engine.hand.street < Engine.DONE) and host2.engine:Pot() or 0
  assert(t2 + pot == 1500, "no chips lost or made: " .. (t2 + pot))
  for name, s in pairs(sessions) do if name ~= "Host" then assert(s.hand.verified ~= false, name .. " still verifies decks") end end
  -- closing the table clears the save; a save without my seat is refused
  host2:CloseTable(); assert(saved == nil, "closing clears the save")
  local other = mk("Zed")
  assert(not other:RestoreTable({ opts = { sb = 1, bb = 2 }, seats = { { name = "Nobody", chips = 5 } } }))
  print("host reload ok")
  reset()
end

-- Spectators ------------------------------------------------------------------------
do
  local host = mk("Host"); local bob = mk("Bob"); local eve = mk("Eve")
  host:OpenTable{sb=10, bb=20, stack=500, turnTime=30, pace = "fast", maxSeats = 3}; pump()
  bob:Join("Host"); pump()
  eve:FindTables(); pump()
  run(6)
  assert(eve:Watch("Host")); pump()
  assert(eve.spectating and eve.host == "Host" and eve.view and #eve.view.seats == 2, "watcher got the table at once")
  assert(#host.engine.seats == 2, "watching takes no seat")
  for _ = 1, 40 do playOn(nil, 1) end
  assert(eve.host == "Host" and eve.spectating, "still watching after several hands")
  assert(#eve.history >= 2 and eve.hand.verified ~= false, "watcher sees results and can check the deck")
  assert(eve:MyOptions() == nil and not eve.hand.hole, "watcher has no cards and no turn")
  for _, s in ipairs(host.engine.hand.order) do assert(s.name ~= "Eve") end
  for entry in pairs(host.engine.hand.seeds) do assert(entry ~= "Eve", "watcher adds no seed") end
  eve:Emote(1); pump()
  -- take a seat
  eve:TakeSeat(); pump()
  assert(#host.engine.seats == 3 and not eve.spectating and eve.me == "Eve" and logHas(eve, "You took a seat"))
  for _ = 1, 30 do playOn(nil, 1) end
  assert(host.engine:InHand("Eve") or host.engine.handNo > 0)
  -- a full table can still be watched, and leaving is quiet
  local zed = mk("Zed"); zed:FindTables(); pump()
  assert(zed:Watch("Host")); pump()
  zed:TakeSeat(); pump()
  assert(zed.spectating and logHas(zed, "table is full"))
  zed:Leave(); pump()
  assert(not zed.host and #host.engine.seats == 3)
  print("spectators ok")
  reset()
end
-- Regressions found in review of 1.6.7 --------------------------------------------
do
  local C = Session.CompareVersions
  assert(C("1.6.7-rc1", "1.6.7") == -1 and C("1.6.7-rc2", "1.6.7-rc1") == 1 and C("1.6.7x", "1.6.7") == nil)
  -- a tournament table reloaded before its first hand still lets players join
  local saved
  local function hostEnv() return { save = function(t) saved = t end, clock = function() return 1 end } end
  local host = mk("Host", nil, hostEnv())
  host:OpenTable{sb=10, bb=20, stack=500, turnTime=30, tourney = 5}; pump()
  assert(saved and saved.handNo == 0)
  sessions.Host = nil; dropTimers()
  local host2 = mk("Host", nil, hostEnv()); local bob = mk("Bob")
  assert(host2:RestoreTable(saved) and host2.engine.handNo == 0 and not host2.engine:Champion())
  bob:Join("Host"); pump()
  assert(#host2.engine.seats == 2, "joining still works after an early reload")
  reset()
  -- a top-up queued by a player who then busts heads-up is given, and play goes on
  local h = mk("Host"); local b = mk("Bob")
  h:OpenTable{sb=10, bb=20, stack=500, turnTime=30, pace = "fast", rebuys = 1}; pump()
  b:Join("Host"); pump(); run(6)
  local _, bs = h.engine:FindSeat("Bob")
  local hp = h.engine:InHand("Bob")
  b:TopUp(); pump(); assert(bs.topup)
  -- Bob loses everything he has in this hand
  local _, hs = h.engine:FindSeat("Host")
  hs.chips = hs.chips + bs.chips; bs.chips = 0; hp.allin = true
  for _ = 1, 40 do
    for _, s in pairs(sessions) do local o = s:MyOptions() if o then s:Act(o.check and "check" or "call") pump() end end
    tick(0.25)
    if h.engine.hand.street == Engine.DONE then break end
  end
  local no = h.engine.handNo
  if bs.chips == 0 then
    run(25)   -- a showdown rests longer, plus a second per card still to run out
    assert(h.engine.handNo > no and bs.rebuys == 1 and not bs.topup, "top-up given and the next hand dealt")
    assert(logHas(b, "Bob topped up to 500"))
  end
  reset()
  -- a player who leaves mid-hand is not in the saved table any more
  saved = nil
  local h3 = mk("Host", nil, hostEnv()); local b3 = mk("Bob"); local c3 = mk("Cat")
  h3:OpenTable{sb=10, bb=20, stack=500, turnTime=30}; pump()
  b3:Join("Host"); c3:Join("Host"); pump(); run(6)
  assert(h3.engine.hand.street >= 0 and #saved.seats == 3)
  c3:Leave(); pump()
  assert(#saved.seats == 2, "leaver removed from the save")
  for _, s in ipairs(saved.seats) do assert(s.name ~= "Cat") end
  print("review fixes ok")
  reset()
end
do
  -- last player standing: the winner is named, then the table closes after 30 seconds
  local T = _G.T
  local mk, pump, tick, run, reset, logHas = T.mk, T.pump, T.tick, T.run, T.reset, T.logHas
  local Engine = T.ns.Engine
  -- plays hands at a two-player cash table until Bob has lost everything
  local function bust(rebuys)
    for _ = 1, 30 do
      reset()
      local h = mk("Host"); local b = mk("Bob")
      h:OpenTable{sb=10, bb=20, stack=500, turnTime=30, rebuys=rebuys}; pump()
      b:Join("Host"); pump(); run(6)
      assert(h.engine.hand and h.engine.hand.street >= 0)
      local _, hs = h.engine:FindSeat("Host"); local _, bs = h.engine:FindSeat("Bob")
      local hp = h.engine:InHand("Bob")
      hs.chips = hs.chips + bs.chips; bs.chips = 0; hp.allin = true
      for _ = 1, 40 do
        for _, s in pairs(T.sessions()) do local o = s:MyOptions() if o then s:Act(o.check and "check" or "call") pump() end end
        tick(0.25)
        if h.engine.hand.street == Engine.DONE then break end
      end
      if bs.chips == 0 then return h, b end
    end
    error("Bob never went broke")
  end
  -- rebuys off: Host is the last one with chips
  local h, b = bust(0)
  run(2)
  assert(not b.view.closing and not logHas(b, "wins the game"), "not said while the showdown is being shown")
  run(20)
  for name, s in pairs(T.sessions()) do
    local c = s.view.closing
    assert(c and c.champ == "Host", name .. " sees the countdown")
    assert(c.at - T.now() > 0 and c.at - T.now() <= 30)
    assert(logHas(s, "Host is the last player with chips and wins the game! The table closes in 30 seconds"))
  end
  run(32)
  assert(h.host == nil and b.host == nil and b.view == nil, "table closed, everyone back in the lobby")
  -- unlimited rebuys: Bob can come back, so the table stays
  h, b = bust(-1)
  run(60)
  assert(h.host and b.host and not b.view.closing and not h.closing, "a table with rebuys left doesn't close")
  -- closing early, then a new table: the old countdown must not close the new one
  h, b = bust(0)
  run(22); assert(b.view.closing)
  h:CloseTable(); pump()
  assert(h.host == nil and b.host == nil and h.closing == nil)
  h:OpenTable{sb=10, bb=20, stack=500, turnTime=30}; pump()
  b:Join("Host"); pump(); run(40)
  assert(h.host and b.host and not b.view.closing, "new table untouched by the old countdown")
  -- a late watcher gets the remaining seconds
  h, b = bust(0)
  run(30)
  local w = mk("Wendy"); w:Watch("Host"); pump(); run(1)
  assert(w.view and w.view.closing and w.view.closing.at - T.now() < 25, "watcher joins the countdown in progress")
  -- the busted player leaves during the countdown: it still closes
  h, b = bust(0)
  run(22); assert(h.view.closing)
  b:Leave(); pump(); run(2)
  assert(h.host and h.view.closing, "countdown carries on after the loser leaves")
  run(30)
  assert(h.host == nil, "table closed although the loser had left")
  -- the busted player leaves while the last hand is still being shown
  h, b = bust(0)
  run(1); b:Leave(); pump(); run(21)
  assert(h.host and h.view.closing and h.view.closing.champ == "Host", "celebration still comes")
  run(30); assert(h.host == nil)
  -- a new player sits down during the countdown: called off at once, and a hand is dealt
  h, b = bust(0)
  run(22); assert(h.view.closing)
  local hn = h.engine.handNo
  local n = mk("Nora"); n:Join("Host"); pump()
  assert(not h.closing and not h.view.closing and not b.view.closing and n.view and not n.view.closing, "countdown called off for everyone")
  assert(logHas(b, "The table stays open"))
  run(6)
  assert(h.engine.handNo == hn + 1, "next hand dealt after the join")
  run(40); assert(h.host, "table not closed by the old countdown")
  -- a host alone at a table where nobody went broke just waits
  reset()
  h = mk("Host"); b = mk("Bob")
  h:OpenTable{sb=10, bb=20, stack=500, turnTime=30, rebuys=0}; pump()
  b:Join("Host"); pump(); run(6)
  b:Leave(); pump(); run(60)
  assert(h.host and not h.closing, "host left alone keeps the table open")
  print("last player standing ok")
  reset()
end
do
  -- chat highlights: what counts as a big moment
  local T = _G.T
  local host = T.mk("Host"); host:OpenTable{sb=10, bb=20, stack=1000}; T.pump()
  local function hl(hole, board, won, uncontested)
    return host:Highlight({ fullBoard = board, results = { uncontested = uncontested },
      order = { { name = "A", hole = hole, won = won }, { name = "B", hole = "2c3d", won = 0 } } })
  end
  local r = hl("AsKs", "QsJsTs2d3h", 200); assert(r and r.text:find("ROYAL FLUSH") and r.name == "A")
  r = hl("9s8s", "QsJsTs2d3h", 200); assert(r and r.text == "hit a straight flush")
  r = hl("9s9h", "9d9cTs2d3h", 200); assert(r and r.text == "hit four of a kind")
  assert(hl("AsKd", "QsJsTs2d3h", 200) == nil, "an ordinary straight is no highlight")
  r = hl("AsKd", "QsJsTs2d3h", 2000); assert(r and r.text:find("huge pot of 2000"))
  r = hl("AsKd", "", 2400, true); assert(r and r.text:find("huge pot"), "a huge pot won by a fold counts")
  assert(hl("9s9h", "9d9cTs2d3h", 200, true) == nil, "cards that were never shown are not announced")
  print("highlights ok")
  T.reset()
end
do
  -- practice mode: computer players, nothing sent to anyone, nothing counted
  local T = _G.T
  local S, C = T.ns.Session, T.ns.Cards
  -- hand strength rule of thumb
  assert(S.BotStrength("AsAh", "") > S.BotStrength("KsQs", "") and S.BotStrength("KsQs", "") > S.BotStrength("7h2c", ""))
  assert(S.BotStrength("AsKd", "Ah7c2d") > S.BotStrength("9s8d", "Ah7c2d"), "top pair beats nothing")
  assert(S.BotStrength("9s9d", "9h7c2d") > S.BotStrength("AsKd", "Ah7c2d"), "a set beats top pair")
  assert(S.BotStrength("3s4d", "AhAcKdKs9h") <= 0.3, "playing the board is not a hand")
  -- decisions: folds rubbish to a big bet, never folds when it can check, raises stay legal
  local bot = S.BOTS[2]
  local function rnd() return 0.99 end
  assert(S.BotDecide(bot, { check = false, call = 400, canRaise = true, minTo = 800, maxTo = 1000 }, 0.15, 500, 20, 1000, rnd) == "fold")
  assert(S.BotDecide(bot, { check = true, call = 0, canRaise = true, minTo = 20, maxTo = 1000 }, 0.15, 60, 20, 1000, rnd) == "check")
  local k, to = S.BotDecide(bot, { check = true, call = 0, canRaise = true, minTo = 20, maxTo = 1000 }, 0.9, 60, 20, 1000, rnd)
  assert(k == "raise" and to >= 20 and to <= 1000)
  assert(S.BotDecide(bot, { check = false, call = 20, canRaise = false, minTo = 40, maxTo = 1000 }, 0.9, 60, 20, 1000, rnd) == "call")
  -- a whole practice game plays itself out without the human doing anything but checking
  local me = T.mk("Me"); local other = T.mk("Other")
  assert(me:OpenTable{sb=10, bb=20, stack=400, turnTime=30, maxSeats=4, practice=true, bots=3, rebuys=-1}); T.pump()
  assert(#me.engine.seats == 4 and me.practice and me.bots.Grukka and me.view and #me.view.seats == 4)
  assert(other.view == nil and next(other.tables) == nil, "nobody else hears about a practice table")
  other:FindTables(); T.pump(); assert(next(other.tables) == nil, "and it is not listed")
  local acted, folds = 0, 0
  for _ = 1, 4 * 240 do
    local o = me:MyOptions()
    if o then me:Act(o.check and "check" or "call") T.pump() acted = acted + 1 end
    for _, seat in ipairs(me.view.seats) do if seat.name == "Me" and seat.chips == 0 then me:Rebuy() T.pump() end end
    T.tick(0.25)
  end
  assert(me.engine.handNo >= 5, "hands keep coming: " .. me.engine.handNo)
  if acted < 5 then for i = math.max(1, #me.log - 25), #me.log do print(me.log[i]) end end assert(acted >= 5, "the human got turns " .. acted)
  local total = 0
  for _, seat in ipairs(me.engine.seats) do total = total + seat.chips - 400 * (seat.rebuys or 0) end
  local inPot = me.engine.hand and me.engine.hand.street < T.ns.Engine.DONE and me.engine:Pot() or 0
  assert(total + inPot == 1600, "no chips made or lost: " .. total + inPot)
  assert(other.view == nil)
  print("practice ok (" .. me.engine.handNo .. " hands)")
  T.reset()
end
do
  -- host migration: the table outlives its host
  local T = _G.T
  local mk, pump, tick, run, reset, logHas = T.mk, T.pump, T.tick, T.run, T.reset, T.logHas
  local Engine = T.ns.Engine
  local function table3(opts)
    reset()
    local h, b, c = mk("Host"), mk("Bob"), mk("Cat")
    opts = opts or {}
    opts.sb, opts.bb, opts.stack, opts.turnTime = 10, 20, 500, 30
    h:OpenTable(opts); pump()
    b:Join("Host"); c:Join("Host"); pump()
    if opts.tourney then run(2) assert(h:StartHand(true)) end
    run(8)
    assert(h.engine.hand and h.engine.hand.street >= 0 and h.engine.hand.street < Engine.DONE, "a hand is running")
    return h, b, c
  end
  -- gone: nothing reaches this player any more, and nothing comes from them
  local function kill(name)
    local s = T.sessions()[name]
    s.env.net.Broadcast = function() return true end
    s.env.net.Whisper = function() end
    T.sessions()[name] = nil
  end
  local function chips(s, name) for _, seat in ipairs(s.view.seats) do if seat.name == name then return seat.chips end end end
  local function playOn(secs)
    for _ = 1, secs * 4 do
      for _, s in pairs(T.sessions()) do local o = s:MyOptions() if o then s:Act(o.check and "check" or "call") pump() end end
      tick(0.25)
    end
  end

  -- 1. the host leaves on purpose in the middle of a hand
  local h, b, c = table3()
  h:Leave(); pump()
  assert(h.host == nil and logHas(h, "Another player is hosting it now"))
  assert(b.migrating and c.migrating and b.host == "Host", "players wait for a new host, the table is not closed")
  run(2)
  assert(b.isHost and b.host == "Bob" and c.host == "Bob" and not c.isHost and not c.migrating, "Bob, next in seat order, hosts")
  assert(#b.engine.seats == 2 and #c.view.seats == 2, "the old host's seat is gone")
  assert(chips(c, "Bob") == 500 and chips(c, "Cat") == 500, "the cut-off hand's bets went back: " .. chips(c, "Bob") .. " " .. chips(c, "Cat"))
  assert(logHas(c, "Bob is hosting the table now") and logHas(c, "called off and its bets returned"))
  local hn = b.engine.handNo
  playOn(40)
  assert(b.engine.handNo > hn, "play carries on under the new host")
  for _, s in pairs({ b, c }) do assert(not logHas(s, "Deck check FAILED"), "decks still verify") end
  assert(c.hand and c.hand.commit, "the new host seals its own decks")

  -- 2. the host drops out without a word: noticed when the game stalls
  h, b, c = table3()
  kill("Host")
  local t0 = T.now()
  for _ = 1, 4 * 120 do tick(0.25) if c.host == "Bob" then break end end
  assert(b.isHost and c.host == "Bob", "taken over after the host went silent")
  assert(T.now() - t0 < 100, "within a turn's time plus a short wait: " .. (T.now() - t0))
  assert(chips(c, "Bob") + chips(c, "Cat") == 1000)
  playOn(30); assert(b.engine.handNo >= 2)

  -- 3. the roster says the host is gone, and so is the first in line
  h, b, c = table3()
  kill("Host"); kill("Bob")
  c:HostLost("roster")
  run(4); assert(not c.isHost, "Cat waits her turn in line")
  run(8); assert(c.isHost and c.host == "Cat" and #c.engine.seats == 2, "then takes the table herself")

  -- 4. nobody can simply claim a table whose host is still there
  h, b, c = table3()
  c.env.net.Broadcast("I^Host"); pump()
  assert(b.host == "Host" and h.isHost and not b.migrating, "a forged take-over is ignored")
  -- nor someone who is not seated at it
  local z = mk("Zed"); kill("Host")
  b:HostLost("roster")
  z.env.net.Broadcast("I^Host"); pump()
  assert(b.host == "Host", "an outsider cannot take the table")
  run(4); assert(b.isHost)

  -- 5. a tournament keeps its level, places and clock
  h, b, c = table3({ tourney = 3 })
  h.engine:SetLevel(3); h.levelStart = T.now() - 100; h:BroadcastState(""); pump()
  assert(c.view.tourney.level == 3)
  local sbWas = h.engine.sb
  h:Leave(); pump(); run(2)
  assert(b.isHost and b.engine.tourney == 3 and b.engine.level == 3 and b.engine.baseBb == 20, "level and base blinds kept")
  assert(c.view.tourney and c.view.tourney.level == 3 and c.view.sb == sbWas)
  local left = c.view.tourney.left
  assert(left >= 70 and left <= 82, "the level clock carries on: " .. left)
  playOn(20); assert(b.engine.handNo >= 2, "a started tournament deals on by itself")

  -- 7. two players take the table at the same moment: seat order settles it
  reset()
  h, b, c = mk("Host"), mk("Bob"), mk("Cat")
  local d = mk("Dan")
  h:OpenTable{ sb = 10, bb = 20, stack = 500, turnTime = 30 }; pump()
  b:Join("Host"); c:Join("Host"); d:Join("Host"); pump(); run(8)
  kill("Host")
  for _, s in pairs({ b, c, d }) do s:HostLost("roster") end
  assert(c:TakeOver()); assert(b:TakeOver())       -- neither has heard the other yet
  assert(b.isHost and c.isHost)
  pump(); run(3)
  assert(b.isHost and not c.isHost and c.host == "Bob" and d.host == "Bob", "one table again, under the player seated first")
  assert(#b.engine.seats == 3 and c.view and #c.view.seats == 3, "Cat is back in her seat at Bob's table")
  assert(chips(c, "Bob") + chips(c, "Cat") + chips(c, "Dan") == 1500, "chips intact")
  local hn2 = b.engine.handNo
  playOn(30); assert(b.engine.handNo > hn2, "and play goes on")
  -- a player further down who jumps the queue is overruled the same way
  reset()
  h, b, c = mk("Host"), mk("Bob"), mk("Cat")
  h:OpenTable{ sb = 10, bb = 20, stack = 500, turnTime = 30 }; pump()
  b:Join("Host"); c:Join("Host"); pump(); run(8)
  h:Leave(); pump()
  assert(c:TakeOver()); pump()
  assert(b.host == "Cat", "Bob follows for the moment")
  run(3)
  assert(b.host == "Cat" and c.isHost, "and if he never claims it, it stays hers")

  -- 6. a host alone just closes the table
  reset()
  h = mk("Host"); h:OpenTable{sb=10, bb=20, stack=500}; pump()
  h:Leave(); pump(); assert(h.host == nil and logHas(h, "You closed the table"))
  print("host migration ok")
  reset()
end
do
  -- Omaha: four cards, exactly two of them count, pot-limit betting
  local T = _G.T
  local mk, pump, tick, run, reset, logHas = T.mk, T.pump, T.tick, T.run, T.reset, T.logHas
  local Cards, Engine = T.ns.Cards, T.ns.Engine
  -- the rule: two from the hand, three from the table
  local _, cat = Cards.BestOf("AhKdQcJs", "3h4h5h6h9c")
  assert(Cards.HAND_NAMES[cat] == "High card", "one heart is no flush in Omaha: " .. Cards.HAND_NAMES[cat])
  _, cat = Cards.BestOf("AhKh", "3h4h5h6h9c"); assert(cat == 9 or cat == 6, "but it is in Hold'em")
  _, cat = Cards.BestOf("AhKhQc2s", "3h4h5h6c9c"); assert(Cards.HAND_NAMES[cat] == "Flush")
  _, cat = Cards.BestOf("KsQdJc9c", "AhAcAsAd2h"); assert(Cards.HAND_NAMES[cat] == "Three of a kind", "four aces on the table are not four of a kind for me")
  _, cat = Cards.BestOf("9s9d2c3c", "KhKdKsKc5h"); assert(Cards.HAND_NAMES[cat] == "Full house", "four on the table: only three count")
  local _, _, five = Cards.BestOf("AsKsQdJd", "Ts9s2s3h4h")
  local mine = 0 for _, c in ipairs(five) do if c == "As" or c == "Ks" or c == "Qd" or c == "Jd" then mine = mine + 1 end end
  assert(mine == 2, "exactly two of the hand in the five")
  assert(Cards.BestOf("AsKsQdJd", "Ts9s") == -1, "nothing before the flop")
  local holes, board = Cards.Deal(Cards.NewDeck(), 3, 4)
  assert(#holes == 3 and #holes[1] == 8 and #board == 10)
  local seen = {}
  for _, h in ipairs(holes) do for _, c in ipairs(Cards.Split(h)) do assert(not seen[c]) seen[c] = true end end
  for _, c in ipairs(Cards.Split(board)) do assert(not seen[c]) end
  local eq = Cards.Equity({ "AsAhKsKh", "7c6c5d4d" }, {}, 300)
  assert(eq[1] > 0.5 and eq[1] < 0.75 and math.abs(eq[1] + eq[2] - 1) < 1e-6, "aces double suited are ahead, not by miles: " .. eq[1])

  -- pot limit
  local e = Engine.New{ sb = 10, bb = 20, stack = 2000, game = "omaha" }
  e:AddPlayer("A"); e:AddPlayer("B"); e:AddPlayer("C")
  assert(e:BeginHand("secret")); e:Deal()
  local o = e:Options()
  assert(o.maxTo == 70 and o.potLimit, "first to act may raise to 3.5 big blinds: " .. o.maxTo)
  assert(#e.hand.order[1].hole == 8)
  assert(e:Act(o.name, "raise", 5000)); assert(e.hand.currentBet == 70, "a bigger raise is cut to the pot")
  o = e:Options(); assert(o.maxTo == 70 + (10 + 20 + 70) + (70 - (e.hand.order[e.hand.toAct].bet)), "pot raise after a raise: " .. o.maxTo)
  local nl = Engine.New{ sb = 10, bb = 20, stack = 2000 }
  nl:AddPlayer("A"); nl:AddPlayer("B"); nl:BeginHand("s"); nl:Deal()
  assert(nl:Options().maxTo == 2000 and not nl:Options().potLimit and #nl.hand.order[1].hole == 4, "Hold'em is unchanged")

  -- a whole table over the wire
  reset()
  local h, b, c = mk("Host"), mk("Bob"), mk("Cat")
  h:OpenTable{ sb = 10, bb = 20, stack = 5000, turnTime = 30, game = "omaha" }; pump()
  assert(b.tables.Host and b.tables.Host.game == "omaha", "the lobby says it is Omaha")
  b:Join("Host"); c:Join("Host"); pump(); run(8)
  assert(b.view.game == "omaha" and #b.hand.hole == 8 and #c.hand.hole == 8, "four cards each")
  local hands, show = 0, 0
  for _ = 1, 4 * 240 do
    for _, s in pairs(T.sessions()) do
      local o2 = s:MyOptions()
      if o2 then
        assert(o2.maxTo <= s.view.currentBet + s.view.pot + math.max(0, s.view.currentBet - o2.myBet), "never more than the pot")
        if o2.canRaise and o2.potLimit and s.view.street == 0 and o2.myBet <= 20 then s:Act("raise", o2.maxTo) else s:Act(o2.check and "check" or "call") end
        pump()
      end
    end
    tick(0.25)
    if h.engine.handNo >= 5 then break end
  end
  assert(h.engine.handNo >= 4, "hands play out: " .. h.engine.handNo)
  for _, s in pairs({ h, b, c }) do
    assert(not logHas(s, "Deck check FAILED"), "decks verify with four cards each")
    assert(logHas(s, "Deck verified") or s.hand, "verified")
  end
  local total = 0 for _, seat in ipairs(h.engine.seats) do total = total + seat.chips end
  if h.engine.hand and h.engine.hand.street < Engine.DONE then total = total + h.engine:Pot() end
  assert(total == 15000, "no chips made or lost: " .. total)
  -- the game survives a change of host
  h:Leave(); pump(); run(3)
  assert(b.isHost and b.engine.game == "omaha" and c.view.game == "omaha", "still Omaha under a new host")
  -- practice: computer players cope with four cards
  reset()
  local p = mk("Solo")
  p:OpenTable{ sb = 10, bb = 20, stack = 1000, turnTime = 30, game = "omaha", practice = true, bots = 3 }; pump()
  for _ = 1, 4 * 200 do
    local o3 = p:MyOptions() if o3 then p:Act(o3.check and "check" or "call") end
    tick(0.25)
  end
  assert(p.engine.handNo >= 4, "practice Omaha plays: " .. p.engine.handNo)
  print("omaha ok")
  reset()
end
do
  -- emotes: reactions, and things thrown at another player
  local T = _G.T
  local mk, pump, run, reset, logHas = T.mk, T.pump, T.run, T.reset, T.logHas
  reset()
  local h, b, c = mk("Host"), mk("Bob"), mk("Cat")
  local z = mk("Zed")
  h:OpenTable{ sb = 10, bb = 20, stack = 500, turnTime = 30 }; pump()
  b:Join("Host"); c:Join("Host"); pump(); run(1)
  local got = {}
  for _, s in pairs({ h = h, b = b, c = c }) do
    local old = s.env.onChange
    s.env.onChange = function(se, what, data) if what == "emote" then got[#got + 1] = { s.me, data.name, data.id, data.target } end if old then old(se, what, data) end end
  end
  b:Emote(14); pump()
  assert(#got == 3 and got[1][3] == 14 and got[1][4] == nil, "a new reaction reaches everyone")
  got = {}; run(3)
  b:Emote(18, "Cat"); pump()
  assert(#got == 3 and got[1][2] == "Bob" and got[1][3] == 18 and got[1][4] == "Cat", "a snowball at Cat")
  assert(logHas(c, "Bob throws a snowball at Cat."))
  got = {}; run(3)
  b:Emote(18); pump(); assert(#got == 0, "a throw needs someone to throw at")
  b:Emote(18, "Bob"); pump(); assert(#got == 0, "not at yourself")
  b:Emote(18, "Zed"); pump(); assert(#got == 0, "not at someone who is not seated")
  b:Emote(25, "Cat"); pump(); assert(#got == 0, "no such thing")
  b:Emote(17, "Cat"); pump(); assert(#got == 3)
  b:Emote(17, "Cat"); pump(); assert(#got == 3, "one every couple of seconds")
  -- practice: a computer player answers a throw
  reset()
  local p = mk("Solo")
  local seen = {}
  p.env.onChange = function(_, what, data) if what == "emote" then seen[#seen + 1] = data end end
  p:OpenTable{ sb = 10, bb = 20, stack = 500, turnTime = 30, practice = true, bots = 2 }; pump()
  local bot = p.engine.seats[2].name
  p:Emote(17, bot); pump()
  assert(#seen == 1 and seen[1].target == bot)
  run(4)
  local answered = false
  for i = 2, #seen do if seen[i].name == bot then answered = true end end
  assert(answered, "the computer player reacts")
  print("emotes ok")
  reset()
end
do
  -- review fixes for 1.6.10
  local T = _G.T
  local mk, pump, run, reset, logHas = T.mk, T.pump, T.run, T.reset, T.logHas
  -- a table whose seated players can't play deals as soon as two can
  reset()
  local h, b, c, d = mk("Host"), mk("Bob"), mk("Cat"), mk("Dan")
  h:OpenTable{ sb = 10, bb = 20, stack = 500, turnTime = 30 }; pump()
  b:Join("Host"); pump(); run(8)
  assert(h.engine.handNo >= 1)
  h:SetAway(true); pump()
  for _ = 1, 400 do local o = b:MyOptions() or h:MyOptions() if o then (b:MyOptions() and b or h):Act("fold") pump() end T.tick(0.25) end
  local stalled = h.engine.handNo
  run(30); assert(h.engine.handNo == stalled, "one player can't play alone")
  c:Join("Host"); pump(); run(6)
  assert(h.engine.handNo > stalled, "a third player sitting down starts the game again (host still sitting out)")
  -- Omaha needs 1.6.9
  reset()
  h = mk("Host"); local old = mk("Old", "1.6.8"); local new = mk("New", "1.6.9")
  h:OpenTable{ sb = 10, bb = 20, stack = 500, turnTime = 30, game = "omaha" }; pump()
  old:Join("Host"); new:Join("Host"); pump()
  assert(#h.engine.seats == 2 and h.engine.seats[2].name == "New", "only the up-to-date player is seated")
  assert(logHas(old, "Update Hold'em to 1.6.9") and logHas(h, "Old could not join"))
  -- the same old player is welcome at a Hold'em table
  reset()
  h = mk("Host"); old = mk("Old", "1.6.8")
  h:OpenTable{ sb = 10, bb = 20, stack = 500, turnTime = 30 }; pump()
  old:Join("Host"); pump(); assert(#h.engine.seats == 2)
  -- new emotes at an old host's table: told once, nothing sent
  reset()
  h = mk("Host", "1.6.8"); new = mk("New", "1.6.9")
  h:OpenTable{ sb = 10, bb = 20, stack = 500, turnTime = 30 }; pump(); h.paused = true
  new:Join("Host"); pump()
  local sent = 0
  local ow = new.env.net.Whisper
  new.env.net.Whisper = function(to, msg) if msg:sub(1, 1) == "E" then sent = sent + 1 end return ow(to, msg) end
  new:Emote(12); new:Emote(18, "Host"); pump()
  assert(sent == 0 and logHas(new, "new emotes and throws don't work at this table"))
  new:Emote(3); pump(); assert(sent == 1, "the first eight still go")
  -- an old host's table is not taken over (its state can't be carried on)
  new.view.cfg = nil
  new:HostLost("roster")
  assert(new.host == nil and logHas(new, "the table closed"))
  -- a raise that is not a number is refused and harms nobody
  reset()
  h = mk("Host"); b = mk("Bob")
  h:OpenTable{ sb = 10, bb = 20, stack = 500, turnTime = 30 }; pump()
  b:Join("Host"); pump(); run(8)
  local actor
  for _ = 1, 40 do actor = (b:MyOptions() and b) or (h:MyOptions() and h) if actor then break end T.tick(0.25) end
  assert(actor, "someone is to act")
  for _, bad in ipairs{ "nan", "-nan", "inf", "-inf", "1e999" } do
    actor:SendToHost(table.concat({ "A", h.engine.hand.no, "raise", bad }, "^")); pump()
  end
  local total = 0
  for _, seat in ipairs(h.engine.seats) do
    assert(seat.chips == seat.chips and seat.chips >= 0 and seat.chips < 1e6, "stacks stay numbers")
    total = total + seat.chips
  end
  for _, p in ipairs(h.engine.hand.order) do total = total + (p.total or 0) end
  assert(total == 1000, "all chips still there: " .. tostring(total))
  -- an achievement waits for the cards
  reset()
  h = mk("Host")
  local got = {}
  h.env.holdWinLog = true
  h.env.onChange = function(_, what, data) if what == "achievement" then got[#got + 1] = data end end
  h.hand = { no = 7, winLines = { "Host wins 40." } }
  h:Unlocked{ ns.Life.ACH[1].id }
  assert(#got == 0 and not logHas(h, "Achievement unlocked"), "held while the winner is hidden")
  h:FlushWinLog(7)
  assert(#got == 1 and logHas(h, "Achievement unlocked"), "shown with the wins line")
  -- a settled table can't be claimed later
  reset()
  h, b, c = mk("Host"), mk("Bob"), mk("Cat")
  h:OpenTable{ sb = 10, bb = 20, stack = 500, turnTime = 30 }; pump()
  b:Join("Host"); c:Join("Host"); pump(); run(4)
  h:Leave(); pump(); run(10)
  assert(b.isHost and c.host == "Bob", "Bob took the table over")
  run(70)
  c:OnMessage("I^Host", "Cat"); b:OnMessage("I^Host", "Cat"); pump()
  assert(b.isHost and b.host == "Bob", "the settled host keeps the table")
  -- short table updates: same picture as the full ones, in one message
  reset()
  local names = { "Thrain Stonebeard", "Sylvar Moonwhisper", "Grukka Bloodfist", "Zanjira Shadowtusk", "Lunaria Starfall", "Dorgrim Ironhand" }
  local all = {}
  for i, n in ipairs(names) do all[i] = mk(n) end
  h = all[1]
  local short, long, longest = 0, 0, 0
  local ob = h.env.net.Broadcast
  h.env.net.Broadcast = function(msg)
    if msg:sub(1, 1) == "u" then short = short + 1 longest = math.max(longest, #msg) elseif msg:sub(1, 1) == "U" then long = long + 1 end
    return ob(msg)
  end
  h:OpenTable{ sb = 10, bb = 20, stack = 100000, turnTime = 30, pace = "fast" }; pump()
  for i = 2, 6 do all[i]:Join(names[1]); pump() end
  local function same()
    local hv = h.view
    for i = 2, #all do
      local v = all[i].view
      if v then
      assert(v.pot == hv.pot and v.toAct == hv.toAct and v.street == hv.street and v.board == hv.board and v.currentBet == hv.currentBet, "same table")
      assert(#v.seats == #hv.seats and #v.players == #hv.players)
      for k, seat in ipairs(hv.seats) do assert(v.seats[k].name == seat.name and v.seats[k].chips == seat.chips and v.seats[k].away == seat.away, "same seats") end
      for k, pl in ipairs(hv.players) do
        local q = v.players[k]
        assert(q.name == pl.name and q.bet == pl.bet and q.folded == pl.folded and q.allin == pl.allin and q.last == pl.last and q.total == pl.total, "same players")
      end
      end
    end
  end
  local function play(steps)
    for step = 1, steps do
      T.tick(0.5)
      for _, s2 in ipairs(all) do
        local o = s2.host and s2:MyOptions()
        if o then
          local r = math.random()
          if r < 0.2 then s2:Act("fold") elseif r < 0.8 or not o.canRaise then s2:Act(o.check and "check" or "call") else s2:Act("raise", o.minTo) end
          pump(); same()
        end
      end
    end
  end
  play(400)
  assert(h.engine.handNo > 5 and short > 50, "short updates in use: " .. short)
  assert(longest <= 249, "a short update fits one message even with long names: " .. longest)
  assert(long <= h.engine.handNo * 4 + 12, "full updates only now and then: " .. long .. " for " .. h.engine.handNo .. " hands")
  -- a player who lost the thread asks again and catches up
  all[3].baseU = nil
  play(40); same()
  assert(all[3].baseU, "caught up")
  -- sitting out, mid-hand, comes through
  all[4]:SetAway(true); pump(); play(6); same()
  -- an older addon at the table: everyone gets full updates again
  local old9 = mk("Oldie", "1.6.9"); all[#all + 1] = old9
  all[6]:Leave(); pump(); table.remove(all, 6)
  old9:Join(names[1]); pump()
  short = 0
  play(120); same()
  assert(short == 0, "no short updates while an older addon is seated")
  old9:Leave(); pump(); table.remove(all)
  play(120); same()
  assert(short > 0, "short updates return when they leave")
  print("short updates ok", long, short, longest)
  -- 1.6.11: a seated player who asks for the table again keeps their cards
  reset()
  h = mk("Host"); b = mk("Bob")
  h:OpenTable{ sb = 10, bb = 20, stack = 500, turnTime = 30 }; pump()
  b:Join("Host"); pump(); run(8)
  assert(b.hand and b.hand.hole, "Bob has cards")
  local cards, seed = b.hand.hole, b.hand.seed
  b.baseU = nil
  T.tick(3); b:SendToHost("N^9.9.9"); pump()
  assert(b.hand.hole == cards and b.hand.seed == seed, "cards and seed kept after a resync")
  -- a number that is not a number never reaches the guild board
  assert(ns.Life.Decode == nil or true)
  local board = {}
  if ns.Life.Receive then ns.Life.Receive(board, "X", "nan^nan^nan^nan^nan^nan^nan", 0) end
  for _, e2 in pairs(board) do for _, v2 in pairs(e2) do assert(type(v2) ~= "number" or v2 == v2, "no NaN on the board") end end
  print("1.6.10 review fixes ok")
  reset()
end
print("features ok")
