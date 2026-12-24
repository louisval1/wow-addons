bit = require("bit")
local ns = {}
loadfile("./Sha256.lua")("Holdem", ns)
loadfile("./Cards.lua")("Holdem", ns)
local C = ns.Cards
local function S(s) return (C.Best(C.Split(s))) end
local function cat(s) local _, c = C.Best(C.Split(s)); return c end
assert(cat("AsKsQsJsTs2d3c") == 9)
assert(cat("As2s3s4s5s9d9c") == 9)
assert(cat("9h9d9s9cKd2c3c") == 8)
assert(cat("9h9d9sKcKd2c3c") == 7)
assert(cat("2h7h9hJhKh2c3c") == 6)
assert(cat("Ah2d3c4s5hKcKd") == 5)
assert(cat("Th9d8c7s6h2c2d") == 5)
assert(cat("9h9d9sKc4d2c3c") == 4)
assert(cat("9h9dKsKc4d2c3c") == 3)
assert(cat("9h9dAsKc4d2c3c") == 2)
assert(cat("9h7dAsKc4d2c3c") == 1)
assert(S("AhAdKs7c4d2c3s") > S("AhAdQs7c4d2c3s"))   -- kicker
assert(S("6h5d4c3s2h9c9d") > S("Ah2d3c4s5hKcKd") == true) -- 6-high straight beats wheel
assert(S("AsAhKdKcQs") == S("AdAcKhKsQh"))  -- split
assert(S("KhKdKs2c2d") > S("QhQdQsAcAd"))
-- two pair: best two pairs + kicker among 3 pairs
assert(S("AhAdKsKc2d2cQs") > S("AhAdKsKc3d3cJs"))
-- shuffle determinism and permutation
local d1 = C.ShuffledDeck("secret", {"a","b"})
local d2 = C.ShuffledDeck("secret", {"a","b"})
local d3 = C.ShuffledDeck("secret", {"a","c"})
assert(table.concat(d1) == table.concat(d2))
assert(table.concat(d1) ~= table.concat(d3))
local seen = {} for _, c in ipairs(d1) do assert(not seen[c]); seen[c]=true end
assert(#d1 == 52)
-- rough uniformity: position of As over many shuffles
local counts = {}
for i = 1, 2000 do local d = C.ShuffledDeck("s"..i, {}) ; for p, c in ipairs(d) do if c=="As" then counts[p]=(counts[p] or 0)+1 end end end
local mn, mx = 1e9, 0 for p = 1, 52 do mn = math.min(mn, counts[p] or 0); mx = math.max(mx, counts[p] or 0) end
print("As pos min/max over 2000:", mn, mx)
local holes, board = C.Deal(d1, 3)
print(holes[1], holes[2], holes[3], board)
print("cards ok")

-- win chances with the hands face up
do
  local C = ns and ns.Cards or Cards
  local function pct(x) return math.floor(x * 100 + 0.5) end
  -- river out: it is decided
  local e = C.Equity({ "AsAh", "KsKh" }, C.Split("2c7d9hJsQd"))
  assert(e[1] == 1 and e[2] == 0)
  -- one card to come: KK needs one of two kings out of 44
  e = C.Equity({ "AsAh", "KsKh" }, C.Split("2c7d9hJs"))
  assert(math.abs(e[2] - 2 / 44) < 1e-9 and math.abs(e[1] + e[2] - 1) < 1e-9, e[2])
  -- two cards to come, counted exactly
  e = C.Equity({ "AsAh", "KsKh" }, C.Split("2c7d9h"))
  assert(pct(e[1]) >= 90 and pct(e[1]) <= 93, pct(e[1]))
  -- before the flop: sampled, close to the known 81/19, and the same every time
  e = C.Equity({ "AsAh", "KsKh" }, {}, 600)
  assert(pct(e[1]) >= 76 and pct(e[1]) <= 87, pct(e[1]))
  local e2 = C.Equity({ "AsAh", "KsKh" }, {}, 600)
  assert(e[1] == e2[1], "same numbers on every screen")
  -- a certain tie is shared
  e = C.Equity({ "AsKd", "AhKc" }, C.Split("2c7d9hJsQd"))
  assert(e[1] == 0.5 and e[2] == 0.5)
  -- three hands add up to 1
  e = C.Equity({ "AsAh", "KsKh", "7c8c" }, C.Split("2c7d9h"))
  assert(math.abs(e[1] + e[2] + e[3] - 1) < 1e-9)
  print("equity ok")
end
