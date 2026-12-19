bit = require("bit")
local ns = {}
-- Net.lua needs a frame at load time; only its name helpers are used here.
CreateFrame = function() return setmetatable({}, {__index = function() return function() end end}) end
for _, f in ipairs{"Sha256","Cards","Engine","Net","Session"} do loadfile("./"..f..".lua")("Holdem", ns) end
local SameName = ns.Net.SameName
-- WoW Forever: UnitName gives the first name, but other players see "First Last".
local FULL = { Alice = "Alice Ash", Bob = "Bob Birch", Cat = "Cat Cedar", Dan = "Dan Dogwood" }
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
  local function resolve(n) for short, full in pairs(FULL) do if SameName(n, full) then return short end end end
  local net = {
    Me = function() return name end,
    SameName = SameName,
    IsMe = function(n) return SameName(n, FULL[name]) end,
    Broadcast = function(msg) for n, _ in pairs(sessions) do inbox[#inbox+1] = {to=n, from=FULL[name], msg=msg, w=false} end return true end,
    Whisper = function(to, msg) inbox[#inbox+1] = {to=resolve(to), from=FULL[name], msg=msg, w=true} end,
    InGroupWith = function(n) if arg[2] == "guild" then return false end local r = resolve(n) return r ~= nil and sessions[r] ~= nil end,
    Reachable = function(n, scope)
      local r = resolve(n)
      if scope == "guild" then return r ~= nil and sessions[r] ~= nil end
      if arg[2] == "guild" then return r == name end   -- nobody is grouped in guild mode
      return r ~= nil and sessions[r] ~= nil
    end,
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
host:OpenTable{sb=10, bb=20, stack=500, maxSeats=6, turnTime=30, scope = arg[2] == "guild" and "guild" or nil}
pump()
bob:FindTables(); pump()
assert(bob.tables["Alice Ash"] and bob.tables["Alice Ash"].count == 1, "table discovered")
bob:Join("Alice Ash"); pump()
assert(bob.host == "Alice Ash" and bob.me == "Bob Birch", tostring(bob.host).." "..tostring(bob.me))
local want = arg[2] == "guild" and "guild" or "group"
assert(bob.tables["Alice Ash"].scope == want and bob.scope == want, "table scope " .. tostring(bob.scope))
cat:Join("Alice Ash"); pump()
dan:Join("Alice Ash"); pump()
assert(#host.engine.seats == 4)
-- a seated player changes the table style: everybody sees it
bob:SetTheme("horde"); pump()
assert(host.theme == "horde", "host theme")
for name, s in pairs(sessions) do assert(s.view.theme == "horde", name .. " sees shared theme") end
bob:SetTheme("../x"); pump()
assert(host.theme == "horde", "bad theme ignored")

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
        if seat.name == s.me and seat.chips == 0 and not seat.rebuy and math.random() < 0.05 then s:Rebuy(); pump() end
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
