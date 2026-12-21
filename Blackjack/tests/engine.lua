-- Rules tests with stacked shoes. Run from the Blackjack folder.
bit = require("bit")
local ns = {}
for _, f in ipairs{"Sha256", "Cards", "Engine"} do loadfile("./" .. f .. ".lua")("Blackjack", ns) end
local Cards, Engine = ns.Cards, ns.Engine
local E = Engine

-- Cards
assert(Cards.Total("AsKd") == 21 and Cards.IsBlackjack("AsKd"))
local t, soft = Cards.Total("As6d"); assert(t == 17 and soft)
t, soft = Cards.Total("As6dTc"); assert(t == 17 and not soft)
assert(Cards.Total("AsAdAh") == 13)
assert(Cards.Describe("As6d") == "Soft 17" and Cards.Describe("KsQdJc") == "Bust 30")
assert(Cards.DealerHits({"As","6d"}, true) and not Cards.DealerHits({"As","6d"}, false))
assert(#Cards.NewShoe() == 312)
local s1 = Cards.ShuffledShoe("abc", {"x=1"}) ; local s2 = Cards.ShuffledShoe("abc", {"x=1"})
assert(table.concat(s1) == table.concat(s2) and #s1 == 312)

-- stacked shoe: list of cards in draw order
local stacked
Cards.ShuffledShoe = function() for i = #stacked + 1, 312 do stacked[i] = "2c" end return stacked end

local function table1(names, bets, opts)
  local e = Engine.New(opts or { stack = 1000, minBet = 10, maxBet = 500 })
  for _, n in ipairs(names) do assert(e:AddPlayer(n)) end
  assert(e:OpenBetting())
  for i, n in ipairs(names) do if bets[i] then assert(e:PlaceBet(n, bets[i])) end end
  return e
end
local function deal(e, shoe)
  stacked = shoe
  assert(e:CloseBetting("secret"))
  assert(e:Deal())
end
local function chips(e, n) local _, s = e:FindSeat(n) return s.chips end

-- 1. simple win vs dealer stand: A: T,9 (19) ; dealer 7, T (17)
local e = table1({"A"}, {100})
deal(e, {"Ts","7h","9d","Tc"})
assert(e.round.phase == E.PLAY)
assert(e:Act("A", "stand"))
assert(e.round.phase == E.DONE)
assert(e.round.order[1].hands[1].result == "W" and chips(e, "A") == 1100, chips(e,"A"))

-- 2. blackjack pays 3:2, dealer no peek on 9
e = table1({"A","B"}, {100, 50})
deal(e, {"As","9s","9h","Kd","Th","7c"}) -- A: As Kd (BJ), B: 9s Th(19), dealer 9h 7c(16)
assert(e.round.phase == E.PLAY and e.round.order[e.round.toAct].name == "B")
stacked[7] = "5d"
assert(e:Act("B", "stand"))
-- dealer 16 hits 5 -> 21
assert(e.round.phase == E.DONE)
assert(e.round.order[1].hands[1].result == "B" and chips(e, "A") == 1150)
assert(e.round.order[2].hands[1].result == "L" and chips(e, "B") == 950)

-- 3. dealer ace, insurance, dealer blackjack
e = table1({"A","B"}, {100, 100})
deal(e, {"Ts","Js","Ah","9d","8c","Kh"}) -- A: Ts 9d, B: Js 8c, dealer Ah Kh
assert(e.round.phase == E.INSURANCE)
assert(e:Insure("A", true))
assert(e.round.phase == E.INSURANCE)
assert(e:Insure("B", false))
assert(e.round.phase == E.DONE and e.round.dealerBJ)
assert(chips(e, "A") == 1000, chips(e,"A"))  -- lost 100, insurance 50 pays 150
assert(chips(e, "B") == 900)

-- 4. dealer ace, no blackjack, insurance lost, play continues
e = table1({"A"}, {100})
deal(e, {"Ts","Ah","9d","5h"})
assert(e:Insure("A", true))
assert(e.round.phase == E.PLAY)
stacked[5] = "Kc"  -- dealer soft 16 -> draws K -> 16 hard -> draws
stacked[6] = "3c"  -- 19
assert(e:Act("A", "stand"))
assert(e.round.phase == E.DONE and Cards.Total(e.round.dealer.cards) == 19)
assert(chips(e, "A") == 950, chips(e,"A"))

-- 5. split, double after split, bust
e = table1({"A"}, {100})
deal(e, {"8s","6h","8d","Tc", "3c", "Kd", "9h", "Ts"})
-- A: 8s 8d ; dealer 6h Tc (16)
local o = e:Options(); assert(o.split and o.double and o.surrender)
assert(e:Act("A", "split"))          -- hand1: 8s 3c
assert(#e.round.order[1].hands == 2 and e.round.handIdx == 1)
assert(not e:Options().surrender)
assert(e:Act("A", "double"))          -- hand1: 8s 3c Kd = 21, doubled 200; hand2 gets 9h -> 17
assert(e.round.handIdx == 2 and #e.round.order[1].hands[2].cards == 2)
assert(e:Act("A", "stand"))
-- dealer 16 draws Ts -> bust
assert(e.round.phase == E.DONE)
local hs = e.round.order[1].hands
assert(hs[1].result == "W" and hs[1].payout == 400 and hs[2].result == "W")
assert(chips(e, "A") == 1300, chips(e, "A"))

-- 6. split aces one card each
e = table1({"A"}, {100})
deal(e, {"As","6h","Ad","Tc","Kc","5d","Ts"})
assert(e:Act("A", "split"))
assert(e.round.phase == E.DONE, "split aces auto done")
hs = e.round.order[1].hands
assert(hs[1].result == "W" and not hs[1].bj, "21 after split is not blackjack") -- dealer 16 + T bust
assert(Cards.Total(hs[2].cards) == 16)

-- 7. surrender, all hands done -> dealer doesn't draw
e = table1({"A"}, {100})
deal(e, {"Ts","9h","6d","Tc"})
assert(e:Act("A", "surrender"))
assert(e.round.phase == E.DONE and #e.round.dealer.cards == 2)
assert(chips(e, "A") == 950)

-- 8. bust, dealer doesn't need to draw
e = table1({"A"}, {100})
deal(e, {"Ts","5h","6d","Tc","Kd"})
assert(e:Act("A", "hit"))
assert(e.round.phase == E.DONE and #e.round.dealer.cards == 2 and chips(e, "A") == 900)

-- 9. peek on ten: dealer blackjack ends round, player blackjack pushes
e = table1({"A","B"}, {100, 100})
deal(e, {"As","9s","Kh","Kd","Th","Ac"})
assert(e.round.phase == E.DONE)
assert(chips(e, "A") == 1000 and chips(e, "B") == 900)

-- 10. betting validation, eligibility, leaving mid-round
e = table1({"A","B","C"}, {})
assert(not e:PlaceBet("A", 5)); assert(not e:PlaceBet("A", 600)); assert(e:PlaceBet("A", 50))
assert(e:PlaceBet("A", 80) and chips(e, "A") == 920)
assert(not e:BettingComplete())
e:SetAway("C", true)
assert(e:PlaceBet("B", 10)); assert(e:BettingComplete())
deal(e, {"Ts","9s","9h","7d","8c","8h"})  -- A: Ts 7d(17) B: 9s 8c(17) dealer 9h 8h
assert(e.round.order[e.round.toAct].name == "A")
e:RemovePlayer("A")
assert(e.round.order[e.round.toAct].name == "B")
assert(e:Act("B", "stand"))
assert(e.round.phase == E.DONE)
assert(e.round.order[2].hands[1].result == "P")
assert(not e:FindSeat("A"))

-- 11. rebuy
e = table1({"A"}, {})
local _, s = e:FindSeat("A"); s.chips = 5
assert(e:Rebuy("A") and chips(e, "A") == 1000)
assert(not e:Rebuy("A"))

-- 12. h17
e = table1({"A"}, {100}, { stack = 1000, minBet = 10, maxBet = 500, h17 = true })
deal(e, {"Ts","As","9s","6s","2h"})
assert(e:Insure("A", false)); assert(e:Act("A", "stand"))
assert(Cards.Total(e.round.dealer.cards) == 19, "dealer hit soft 17")
-- 13. side bets
assert(Cards.PerfectPairs("7h", "7h") == "P" and Cards.PerfectPairs("7h", "7d") == "C")
assert(Cards.PerfectPairs("7h", "7s") == "M" and Cards.PerfectPairs("7h", "8h") == nil)
assert(Cards.TwentyOnePlus3("7h", "7h", "7h") == "U" and Cards.TwentyOnePlus3("7h", "8h", "9h") == "F")
assert(Cards.TwentyOnePlus3("7h", "7d", "7s") == "T" and Cards.TwentyOnePlus3("Ah", "2d", "3s") == "S")
assert(Cards.TwentyOnePlus3("Qh", "Kd", "As") == "S" and Cards.TwentyOnePlus3("Kh", "Ad", "2s") == nil)
assert(Cards.TwentyOnePlus3("2h", "9h", "Kh") == "L" and Cards.TwentyOnePlus3("2h", "9d", "Kh") == nil)
e = table1({"A"}, {}, { stack = 1000, minBet = 10, maxBet = 500, sideBets = true })
assert(e:PlaceBet("A", 100, 10, 20) and chips(e, "A") == 870)
assert(e:PlaceBet("A", 0) and chips(e, "A") == 1000)
assert(e:PlaceBet("A", 100, 10, 20))
-- A: 8h 8h (perfect pair, 25:1 -> 260); 21+3 with dealer up 9h: 8h 8h 9h = flush (5:1 -> 120)
deal(e, {"8h","9h","8h","7c"})
assert(e.round.order[1].ppPay == 260 and e.round.order[1].t3Pay == 120)
assert(e:Act("A", "stand"))     -- 16 vs dealer 16: dealer draws 2c -> 18, A loses 100
assert(e.round.phase == E.DONE and e.round.order[1].net == 260 + 120 - 130, tostring(e.round.order[1].net))
assert(chips(e, "A") == 1000 - 130 + 380)
e = table1({"A"}, {}, { stack = 1000, minBet = 10, maxBet = 500 })   -- side bets off: ignored
assert(e:PlaceBet("A", 100, 10, 20) and chips(e, "A") == 900)

-- 14. basic strategy hints
local can = { double = true, split = true, surrender = true }
assert(Cards.Hint({"Ts","6d"}, "Th", can) == "surrender")
assert(Cards.Hint({"Ts","6d"}, "Th", {}) == "hit")
assert(Cards.Hint({"Ts","6d"}, "5h", can) == "stand")
assert(Cards.Hint({"8s","8d"}, "Ah", can) == "split")
assert(Cards.Hint({"Ts","Td"}, "6h", can) == "stand")
assert(Cards.Hint({"6s","5d"}, "Th", can) == "double")
assert(Cards.Hint({"6s","5d"}, "Ah", can, false) == "hit" and Cards.Hint({"6s","5d"}, "Ah", can, true) == "double")
assert(Cards.Hint({"As","7d"}, "9h", can) == "hit" and Cards.Hint({"As","7d"}, "8h", can) == "stand")
assert(Cards.Hint({"As","7d"}, "4h", can) == "double" and Cards.Hint({"As","4d","3h"}, "4h", {}) == "stand")
assert(Cards.Hint({"As","6d"}, "4h", {}) == "hit")
assert(Cards.Hint({"5s","7d"}, "3h", can) == "hit" and Cards.Hint({"5s","7d"}, "4h", can) == "stand")
assert(Cards.Hint({"9s","9d"}, "7h", can) == "stand" and Cards.Hint({"9s","9d"}, "8h", can) == "split")
print("engine ok")
