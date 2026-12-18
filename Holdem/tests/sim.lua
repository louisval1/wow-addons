bit = require("bit")
local ns = {}
for _, f in ipairs{"Sha256","Cards","Engine","Session"} do loadfile("./"..f..".lua")("Holdem", ns) end
local Session = ns.Session
math.randomseed(tonumber(arg[1]) or 1)

-- fake clock + network
local now = 0
local timers = {}
local inbox = {}
local sessions = {}
local function after(sec, fn) timers[#timers+1] = {t = now + sec, fn = fn} end
local cheat = arg[2] == "cheat"
local function mk(name)
  local net = {
    Me = function() return name end,
    Broadcast = function(msg) for n, _ in pairs(sessions) do if n ~= name or true then inbox[#inbox+1] = {to=n, from=name, msg=msg, w=false} end end return true end,
    Whisper = function(to, msg) inbox[#inbox+1] = {to=to, from=name, msg=msg, w=true} end,
    InGroupWith = function(n) return sessions[n] ~= nil end,
  }
  local s = Session.New{ net = net, now = function() return now end, after = after,
    random = function() return string.format("%08x", math.random(0, 0x7fffffff)) end }
  sessions[name] = s
  return s
end
local function pump()
  local guard = 0
  while #inbox > 0 do
    guard = guard + 1; assert(guard < 100000)
    local m = table.remove(inbox, 1)
    local s = sessions[m.to]
    if s then
      if cheat and m.msg:sub(1,1) == "C" and m.to == "Bob" then m.msg = m.msg:sub(1,-3) .. "2c" end
      s:OnMessage(m.msg, m.from, m.w)
    end
  end
end
local function tick(dt)
  now = now + dt
  local due = {}
  for i = #timers, 1, -1 do if timers[i].t <= now then table.insert(due, 1, table.remove(timers, i)) end end
  table.sort(due, function(a,b) return a.t < b.t end)
  for _, t in ipairs(due) do t.fn(); pump() end
end

local host = mk("Alice"); local bob = mk("Bob"); local cat = mk("Cat"); local dan = mk("Dan")
host:OpenTable{sb=10, bb=20, stack=500, maxSeats=6, turnTime=30}
pump()
bob:FindTables(); pump()
assert(bob.tables.Alice and bob.tables.Alice.count == 1, "table discovered")
bob:Join("Alice"); pump()
assert(bob.host == "Alice")
cat:Join("Alice"); pump()
dan:Join("Alice"); pump()
assert(#host.engine.seats == 4)

local hands, verified, fails = 0, 0, 0
local lastNo = 0
for step = 1, 20000 do
  tick(0.5)
  for name, s in pairs(sessions) do
    local o = s:MyOptions()
    if o and not (arg[2]=="afk" and name=="Dan") and math.random() < 0.6 then
      local r = math.random()
      if r < 0.12 then s:Act("fold")
      elseif r < 0.7 then s:Act(o.check and "check" or "call")
      elseif o.canRaise then s:Act("raise", math.random(o.minTo, o.maxTo))
      else s:Act("call") end
      pump()
    end
    if s.view then
      for _, seat in ipairs(s.view.seats) do
        if seat.name == name and seat.chips == 0 and not seat.rebuy and math.random() < 0.05 then s:Rebuy(); pump() end
      end
    end
  end
  -- every session's view of finished hands
  for name, s in pairs(sessions) do
    local h = s.hand
    if h and h.done and not h.counted then
      h.counted = true
      if h.verified then verified = verified + 1 else fails = fails + 1; print(name, "verify fail:", h.verifyText) end
    end
  end
  if host.engine.handNo ~= lastNo then lastNo = host.engine.handNo; hands = hands + 1 end
  if step == 7999 then local n=0 for _, l in ipairs(host.log) do if l:find("ran out of time") then n=n+1 end end print("timeouts in recent log @7999:", n) end
  if step == 8000 then dan:Leave(); pump(); sessions.Dan = nil end
end
-- consistency: all views agree with engine chips
local total = 0
for _, s in ipairs(host.engine.seats) do total = total + s.chips end
print("hands:", hands, "verified views:", verified, "fails:", fails, "seats:", #host.engine.seats, "chips on table:", total)
print("timeouts in log:", (function() local n=0 for _, l in ipairs(host.log) do if l:find("ran out of time") then n=n+1 end end return n end)())
for i = math.max(1,#bob.log-8), #bob.log do print("  bob log:", bob.log[i]) end
