bit = require("bit")
local ns = {}
for _, f in ipairs{"Sha256","Cards","Engine"} do loadfile("./"..f..".lua")("Holdem", ns) end
local E = ns.Engine

local function total(e) local t=0 for _,s in ipairs(e.seats) do t=t+s.chips end return t end
local function start(e, secret)
  assert(e:BeginHand(secret or "x"))
  for _, p in ipairs(e.hand.order) do e:AddSeed(p.name, "ab12") end
  assert(e:Deal())
end
local function toAct(e) return e.hand.order[e.hand.toAct].name end

-- 1. Three players, blinds and preflop order
local e = E.New{sb=10,bb=20,stack=1000}
e:AddPlayer("A"); e:AddPlayer("B"); e:AddPlayer("C")
start(e)
-- button = A (seat 1); order B(sb), C(bb), A(button)
assert(e.seats[e.button].name == "A")
assert(e.hand.order[1].name=="B" and e.hand.order[1].bet==10)
assert(e.hand.order[2].name=="C" and e.hand.order[2].bet==20)
assert(toAct(e)=="A")
assert(e:Act("A","call")); assert(toAct(e)=="B")
assert(e:Act("B","call")); assert(toAct(e)=="C")   -- BB option
assert(not e:Act("C","raise",30))  -- min raise to 40
assert(e:Act("C","check")); assert(e.hand.street==1, "flop")
assert(#e.hand.board==6); assert(toAct(e)=="B")
assert(e:Act("B","raise",50)); assert(e:Act("C","fold")); assert(e:Act("A","raise",150))
assert(e:Act("B","call")); assert(e.hand.street==2)
assert(e:Act("B","check")); assert(e:Act("A","check")); assert(e.hand.street==3)
assert(e:Act("B","check")); assert(e:Act("A","check"))
assert(e.hand.street==4); assert(total(e)==3000)
print("scenario 1 winners:", e.hand.results.winners[1].name, e.hand.results.winners[1].amount, e.hand.results.winners[1].hand)

-- 2. Heads-up: button is SB and acts first preflop, BB acts first post-flop
local e = E.New{sb=10,bb=20,stack=1000}
e:AddPlayer("A"); e:AddPlayer("B")
start(e)
assert(e.seats[e.button].name=="A")
assert(e.hand.order[2].name=="A" and e.hand.order[2].bet==10)
assert(toAct(e)=="A")
assert(e:Act("A","call")); assert(toAct(e)=="B"); assert(e:Act("B","check"))
assert(e.hand.street==1 and toAct(e)=="B")
assert(e:Act("B","fold")); assert(e.hand.street==4 and e.hand.results.uncontested)
assert(e.seats[1].chips==1020 and e.seats[2].chips==980)
-- next hand button moves to B
start(e); assert(e.seats[e.button].name=="B")

-- 3. Side pots: deterministic check using forced holes
local e = E.New{sb=5,bb=10,stack=1000}
e:AddPlayer("A"); e:AddPlayer("B"); e:AddPlayer("C")
e.seats[1].chips=100; e.seats[2].chips=300; e.seats[3].chips=1000
start(e)
-- order: B sb, C bb, A button
local h=e.hand
local P={} for _,p in ipairs(h.order) do P[p.name]=p end
P.A.hole="AsAh"; P.B.hole="KsKh"; P.C.hole="2c7d"; h.fullBoard="AdKd9c4s3h"
assert(e:Act("A","raise",100)) -- all in
assert(P.A.allin)
assert(e:Act("B","raise",300)) -- all in
assert(e:Act("C","call"))
assert(h.street==4, "ran out")
-- A wins main 300, B wins side 400, C gets nothing back (called 300 exactly)
assert(e.seats[1].chips==300, e.seats[1].chips)
assert(e.seats[2].chips==400, e.seats[2].chips)
assert(e.seats[3].chips==700, e.seats[3].chips)

-- 4. Uncalled bet returns
local e = E.New{sb=5,bb=10,stack=1000}
e:AddPlayer("A"); e:AddPlayer("B"); e.seats[2].chips=50
start(e)
local h=e.hand
local P={} for _,p in ipairs(h.order) do P[p.name]=p end
P.A.hole="2c7d"; P.B.hole="AsAh"; h.fullBoard="AdKd9c4s3h"
-- button A (sb), B bb with 50
assert(e:Act("A","raise",500)); assert(e:Act("B","call"))
assert(h.street==4)
assert(e.seats[2].chips==100 and e.seats[1].chips==950, e.seats[1].chips.." "..e.seats[2].chips)

-- 5. Leaving mid-hand
local e = E.New{}
e:AddPlayer("A"); e:AddPlayer("B"); e:AddPlayer("C")
start(e)
-- A to act; B leaves out of turn
e:RemovePlayer("B"); assert(toAct(e)=="A")
assert(e:Act("A","call")); assert(e:Act("C","check")); assert(e.hand.street==1)

-- 6. Fuzz: random actions, chip conservation, termination
math.randomseed(7)
local hands=0
for game=1,300 do
  local n = math.random(2,6)
  local e = E.New{sb=5,bb=10,stack=math.random(20,400)}
  for i=1,n do e:AddPlayer("P"..i) end
  local tot = total(e)
  for hand=1,40 do
    if math.random() < 0.3 then for _,s in ipairs(e.seats) do if s.chips==0 then e:Rebuy(s.name); tot = tot + e.stack end end end
    if not e:CanStart() then break end
    start(e, "s"..game.."_"..hand)
    hands=hands+1
    local guard=0
    while e.hand.street < 4 do
      guard=guard+1; assert(guard<500,"loop")
      local o = e:Options()
      local r = math.random()
      local ok
      if r < 0.15 then ok=e:Act(o.name,"fold")
      elseif r < 0.6 then ok=e:Act(o.name, o.check and "check" or "call")
      elseif o.canRaise then ok=e:Act(o.name,"raise", math.random(o.minTo,o.maxTo))
      else ok=e:Act(o.name,"call") end
      assert(ok)
      -- mid-hand conservation: seats + pot == tot
    end
    assert(total(e)==tot, "conservation "..total(e).." vs "..tot)
  end
end
print("fuzz hands:", hands)

-- Rebuy rules: between hands only, and capped by the table's limit.
do
  local e = E.New{sb=5,bb=10,stack=100,rebuys=1}
  e:AddPlayer("A"); e:AddPlayer("B"); e:AddPlayer("C")
  e.seats[1].chips = 0
  start(e, "rb1")
  local ok, err = e:Rebuy("A")
  assert(not ok and err:find("hand is over"), "rebuy mid-hand must fail")
  e.hand.street = E.DONE
  assert(e:Rebuy("A"), "rebuy between hands")
  assert(e.seats[1].chips == 100 and e.seats[1].rebuys == 1)
  e.seats[1].chips = 0
  ok, err = e:Rebuy("A")
  assert(not ok and err:find("no rebuys left"), "limit")
  local off = E.New{stack=100, rebuys=0}
  off:AddPlayer("A"); off.seats[1].chips = 0
  ok, err = off:Rebuy("A")
  assert(not ok and err:find("off"), "rebuys off")
  print("rebuy rules ok")
end

-- Sitting out: skipped from the next deal, the current hand plays on.
do
  local e = E.New{sb=5,bb=10,stack=100}
  e:AddPlayer("A"); e:AddPlayer("B"); e:AddPlayer("C")
  start(e, "so1")
  e:SetAway("B", true)
  assert(e:InHand("B"), "sitting out must not touch the running hand")
  e.hand.street = E.DONE
  start(e, "so2")
  assert(not e:InHand("B"), "B sits out the next hand")
  assert(e.seats[e.button].name ~= "B", "button skips B")
  e.hand.street = E.DONE
  e:SetAway("C", true)
  assert(not e:CanStart(), "one active player can't start")
  e:SetAway("B", false)
  assert(e:CanStart())
  start(e, "so3")
  assert(e:InHand("B") and not e:InHand("C"))
  print("sit out ok")
end
print("engine ok")
