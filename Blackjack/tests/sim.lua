bit = require("bit")
local ns = {}
-- Net.lua needs a frame at load time; only its name helpers are used here.
CreateFrame = function() return setmetatable({}, {__index = function() return function() end end}) end
for _, f in ipairs{"Sha256","Cards","Engine","Net","Session"} do loadfile("./"..f..".lua")("Blackjack", ns) end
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
      -- cheat: the host's reveal claims a different card order
      if cheat and m.msg:sub(1,1) == "R" and m.to == "Bob" then m.msg = m.msg:gsub("^(R%^%d+%^%x+%^)(%w%w)(%w%w)", "%1%3%2", 1); CHEATED = (CHEATED or 0) + 1 end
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
host:OpenTable{minBet=10, maxBet=200, stack=500, maxSeats=6, turnTime=20, sideBets=true, scope = arg[2] == "guild" and "guild" or nil}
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
bob:SetTheme("horde"); pump()
for name, s in pairs(sessions) do assert(s.view.theme == "horde", name .. " sees shared theme") end

local rounds, verified, fails, results = 0, 0, 0, {}
local lastNo = 0
local betRound = {}
for step = 1, 12000 do
  tick(0.5)
  for name, s in pairs(sessions) do
    local v = s.view
    local afk = arg[2] == "afk" and name == "Dan"
    if v and not afk then
      local seat = s:MySeat()
      if v.phase == 1 and seat and seat.bet == 0 and betRound[name] ~= v.round and math.random() < 0.3 then
        betRound[name] = v.round
        local amt = math.min(seat.chips, 10 * math.random(1, 20))
        s.sides.pp, s.sides.t3 = math.random() < 0.5, math.random() < 0.5
        if amt >= 10 then s:Bet(amt); pump() end
      end
      local cost = s:MyInsurance()
      if cost and math.random() < 0.5 then s:Insure(math.random() < 0.3); pump() end
      local o = s:MyOptions()
      if o and math.random() < 0.6 then
        local r = math.random()
        local kind = "stand"
        if o.split and r < 0.5 then kind = "split"
        elseif o.double and o.total >= 9 and o.total <= 11 then kind = "double"
        elseif o.surrender and o.total == 16 and r < 0.3 then kind = "surrender"
        elseif o.total < 17 then kind = "hit" end
        s:Act(kind); pump()
      end
      if seat and seat.chips + seat.bet < 10 and math.random() < 0.05 then s:Rebuy(); pump() end
    end
  end
  for name, s in pairs(sessions) do
    local rd = s.round
    if rd and rd.done and not rd.counted then
      rd.counted = true
      if rd.verified then verified = verified + 1 else fails = fails + 1; if fails < 5 then print(name, "verify fail:", rd.verifyText) end end
    end
  end
  local r = host.engine.round
  if r and r.phase == 6 and not r.tallied then
    r.tallied = true; rounds = rounds + 1
    for _, p in ipairs(r.order) do
      for _, h in ipairs(p.hands) do results[h.result] = (results[h.result] or 0) + 1 end
      if (p.ppPay or 0) > 0 then results["pp" .. p.ppCode] = (results["pp" .. p.ppCode] or 0) + 1 end
      if (p.t3Pay or 0) > 0 then results["t3" .. p.t3Code] = (results["t3" .. p.t3Code] or 0) + 1 end
    end
  end
  if step == 6000 then dan:Leave(); pump(); sessions.Dan = nil end
end
local parts = {}
for k, n in pairs(results) do parts[#parts+1] = k .. "=" .. n end
table.sort(parts)
print("cheated:", CHEATED); print("rounds:", rounds, "verified views:", verified, "fails:", fails, "seats:", #host.engine.seats, "results:", table.concat(parts, " "))
for i = math.max(1,#bob.log-6), #bob.log do print("  bob log:", bob.log[i]) end
