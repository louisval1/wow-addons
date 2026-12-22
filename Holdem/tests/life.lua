-- Lifetime record, achievements and the guild leaderboard.
bit = require("bit")
local ns = {}
CreateFrame = function() return setmetatable({}, {__index = function() return function() end end}) end
for _, f in ipairs{"Sha256","Cards","Engine","Life","Net","Session"} do loadfile("./"..f..".lua")("Holdem", ns) end
local Life, Session = ns.Life, ns.Session

local db = Life.Init(nil)
assert(db.hands == 0 and next(db.ach) == nil)
-- an ordinary hand won at showdown
local got = Life.Hand(db, { dealt = true, won = 300, showdown = true, cat = 3, hole = "AsKd" })
assert(#got == 0 and db.hands == 1 and db.won == 1 and db.biggest == 300 and db.bestCat == 3 and db.showdownsWon == 1)
-- not dealt in: nothing counts
Life.Hand(db, { dealt = false, won = 0 }); assert(db.hands == 1)
-- a fold win never unlocks a card achievement
got = Life.Hand(db, { dealt = true, won = 40, showdown = false, hole = "7h2c" }); assert(#got == 0)
got = Life.Hand(db, { dealt = true, won = 40, showdown = true, cat = 2, hole = "2c7h" }); assert(got[1] == "hammer" and #got == 1)
got = Life.Hand(db, { dealt = true, won = 40, showdown = true, cat = 2, hole = "7h2c" }); assert(#got == 0, "only once")
got = Life.Hand(db, { dealt = true, won = 900, showdown = true, cat = 9, royal = true, hole = "AsKs" }); assert(got[1] == "royal")
got = Life.Hand(db, { dealt = true, won = 900, showdown = true, cat = 8, hole = "9s9h" }); assert(got[1] == "quads")
got = Life.Hand(db, { dealt = true, won = 0, showdown = true, cat = 8, hole = "9s9h" }); assert(#got == 0, "losing with quads is no badge")
got = Life.Hand(db, { dealt = true, won = 30, showdown = true, cat = 1, hole = "Qs4h", start = 15, bb = 20, allin = true }); assert(got[1] == "chipchair")
got = Life.Hand(db, { dealt = true, won = 12000, showdown = false, hole = "Qs4h" }); assert(got[1] == "roller" and db.biggest == 12000)
got = Life.Hand(db, { dealt = true, won = 50, showdown = true, cat = 1, hole = "Qs4h", knockouts = 2, koTotal = 2 }); assert(#got == 0 and db.knockouts == 2)
got = Life.Hand(db, { dealt = true, won = 50, showdown = true, cat = 1, hole = "Qs4h", knockouts = 1, koTotal = 3 }); assert(got[1] == "hunter")
for _ = 1, 100 do got = Life.Hand(db, { dealt = true, won = 0 }) if #got > 0 then break end end
assert(got[1] == "regular" and db.hands == 100)
assert(#Life.Tourney(db, 3) == 0 and db.tourneys == 1 and db.tourneyWins == 0)
got = Life.Tourney(db, 1); assert(got[1] == "champion" and db.tourneyWins == 1 and db.tourneys == 2)
assert(Life.AchCount(db) == 8)
-- wire format
local f = {} for part in Life.Encode(db):gmatch("[^^]+") do f[#f + 1] = part end
local e = Life.Decode(f)
assert(e.hands == db.hands and e.won == db.won and e.biggest == 12000 and e.tourneyWins == 1 and e.ach == 8)
assert(Life.Decode({ "5", "9", "0", "0", "0", "0", "0" }) == nil, "more wins than hands is refused")
assert(Life.Decode({ "5" }) == nil)
-- top list, and old entries dropped
local board = {}
Life.Store(board, "Ann", { hands = 50, won = 20, biggest = 900, tourneyWins = 2, tourneys = 4, bestCat = 7, ach = 2 }, 1000)
Life.Store(board, "Bo", { hands = 80, won = 40, biggest = 400, tourneyWins = 1, tourneys = 9, bestCat = 6, ach = 1 }, 1000)
Life.Store(board, "Old", { hands = 999, won = 500, biggest = 9000, tourneyWins = 9, tourneys = 9, bestCat = 9, ach = 8 }, 1000 - 40 * 86400)
local top = Life.Top(board, "tourneyWins", 10, 1000)
assert(#top == 2 and top[1].name == "Ann" and top[2].name == "Bo")
top = Life.Top(board, "won", 10, 1000); assert(top[1].name == "Bo")
Life.Prune(board, 1000); assert(board.Old == nil and board.Ann)
do
  -- one record per character; the old shared record goes to the first one in
  local db = { life = { hands = 12, won = 5, ach = { first = 1 } } }
  local a = Life.ForCharacter(db, "Tsuda Torreto-Forever")
  assert(a.hands == 12 and a.ach.first == 1 and db.life == nil, "old record moved to this character")
  local b = Life.ForCharacter(db, "Alt-Forever")
  assert(b.hands == 0 and b ~= a and next(b.ach) == nil, "an alt starts fresh")
  b.hands = 3
  assert(Life.ForCharacter(db, "Tsuda Torreto-Forever") == a and a.hands == 12 and Life.ForCharacter(db, "Alt-Forever").hands == 3)
end
print("life ok")

-- two guild mates: the record travels with a played hand and on request
local now, timers, inbox, sessions = 0, {}, {}, {}
local function mk(name)
  local net = {
    Me = function() return name end,
    Broadcast = function(msg, scope) for n in pairs(sessions) do if n ~= name then inbox[#inbox+1] = {to=n, from=name, msg=msg} end end return true end,
    Whisper = function(to, msg) inbox[#inbox+1] = {to=to, from=name, msg=msg, w=true} end,
    Reachable = function(n) return sessions[n] ~= nil end,
  }
  local s = Session.New{ net = net, now = function() return now end, clock = function() return 5000 + now end,
    after = function(sec, fn) timers[#timers+1] = {t = now + sec, fn = fn} end,
    random = function() return string.format("%08x", math.random(0, 0x7fffffff)) end,
    life = Life.Init(nil), board = {} }
  sessions[name] = s
  return s
end
local function pump() while #inbox > 0 do local m = table.remove(inbox, 1) sessions[m.to]:OnMessage(m.msg, m.from, m.w) end end
local function tick(dt)
  now = now + dt
  local due = {}
  for i = #timers, 1, -1 do if timers[i].t <= now then table.insert(due, 1, table.remove(timers, i)) end end
  table.sort(due, function(a, b) return a.t < b.t end)
  for _, t in ipairs(due) do t.fn() pump() end
end
local host, bob = mk("Host"), mk("Bob")
host:OpenTable{sb=10, bb=20, stack=1000, turnTime=30}; pump()
bob:Join("Host"); pump()
for _ = 1, 400 do
  for _, s in pairs(sessions) do local o = s:MyOptions() if o then s:Act(o.check and "check" or "call") pump() end end
  tick(0.25)
  if host.env.life.hands >= 3 then break end
end
assert(host.env.life.hands >= 3 and bob.env.life.hands >= 3, "both records count the hands")
assert(host.env.life.won + bob.env.life.won >= 3, "someone won each hand")
assert(host.env.life.showdowns >= 3, "checked-down hands are showdowns")
assert(bob:ShareLife() and not bob:ShareLife(), "shared once, then throttled"); pump()
assert(host.env.board.Bob and host.env.board.Bob.hands == bob.env.life.hands, "host has Bob's record")
assert(host:AskBoard()); pump()
assert(bob.env.board.Host and bob.env.board.Host.hands > 0, "asking makes others answer, and shares mine")
local top = host:Board("won", 10)
assert(#top == 2 and (top[1].name == "Host" or top[1].name == "Bob"))
local names = {} for _, e in ipairs(top) do names[e.name] = true end
assert(names.Host and names.Bob, "my own record is on my board")
print("guild board ok")
