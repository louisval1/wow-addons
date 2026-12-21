-- Pure-Lua SHA-256, used for the sealed-deck check.
-- Uses WoW's built-in "bit" library (LuaBitOp), which returns signed 32-bit
-- values, so every result is folded back into 0..2^32-1 with % 2^32.

local _, ns = ...

local MOD = 4294967296

-- Fallback in case the client ever ships without the "bit" library:
-- slow arithmetic versions, plenty fast for a few hashes per hand.
local bitlib = bit
if not bitlib then
    local function op2(a, b, fn)
        a, b = a % MOD, b % MOD
        local r, p = 0, 1
        for _ = 1, 32 do
            if fn(a % 2, b % 2) then r = r + p end
            a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
        end
        return r
    end
    local function fold(fn)
        return function(a, ...)
            for i = 1, select("#", ...) do a = op2(a, (select(i, ...)), fn) end
            return a
        end
    end
    bitlib = {
        band = fold(function(x, y) return x == 1 and y == 1 end),
        bor  = fold(function(x, y) return x == 1 or y == 1 end),
        bxor = fold(function(x, y) return x ~= y end),
        bnot = function(a) return MOD - 1 - (a % MOD) end,
        rshift = function(a, n) return math.floor((a % MOD) / 2 ^ n) end,
        lshift = function(a, n) return ((a % MOD) * 2 ^ n) % MOD end,
    }
end
local band, bor, bxor, bnot = bitlib.band, bitlib.bor, bitlib.bxor, bitlib.bnot
local rshift, lshift = bitlib.rshift, bitlib.lshift

local K = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

local function u32(x) return x % MOD end
local function ror(x, n) return u32(bor(rshift(x, n), lshift(x, 32 - n))) end

local function preprocess(msg)
    local len = #msg
    local extra = 64 - ((len + 9) % 64)
    if extra == 64 then extra = 0 end
    local bits = len * 8
    local lenBytes = {}
    for i = 8, 1, -1 do
        lenBytes[i] = string.char(bits % 256)
        bits = math.floor(bits / 256)
    end
    return msg .. "\128" .. string.rep("\0", extra) .. table.concat(lenBytes)
end

local function digestBlock(msg, pos, H)
    local w = {}
    for j = 1, 16 do
        local a, b, c, d = msg:byte(pos + (j - 1) * 4, pos + (j - 1) * 4 + 3)
        w[j] = ((a * 256 + b) * 256 + c) * 256 + d
    end
    for j = 17, 64 do
        local v, u = w[j - 15], w[j - 2]
        local s0 = bxor(ror(v, 7), ror(v, 18), rshift(v, 3))
        local s1 = bxor(ror(u, 17), ror(u, 19), rshift(u, 10))
        w[j] = u32(w[j - 16] + u32(s0) + w[j - 7] + u32(s1))
    end
    local a, b, c, d, e, f, g, h = H[1], H[2], H[3], H[4], H[5], H[6], H[7], H[8]
    for j = 1, 64 do
        local S1 = u32(bxor(ror(e, 6), ror(e, 11), ror(e, 25)))
        local ch = u32(bxor(band(e, f), band(bnot(e), g)))
        local t1 = u32(h + S1 + ch + K[j] + w[j])
        local S0 = u32(bxor(ror(a, 2), ror(a, 13), ror(a, 22)))
        local maj = u32(bxor(band(a, b), band(a, c), band(b, c)))
        local t2 = u32(S0 + maj)
        h, g, f, e, d, c, b, a = g, f, e, u32(d + t1), c, b, a, u32(t1 + t2)
    end
    H[1] = u32(H[1] + a); H[2] = u32(H[2] + b); H[3] = u32(H[3] + c); H[4] = u32(H[4] + d)
    H[5] = u32(H[5] + e); H[6] = u32(H[6] + f); H[7] = u32(H[7] + g); H[8] = u32(H[8] + h)
end

-- Returns the SHA-256 of msg as 64 lower-case hex characters.
function ns.sha256(msg)
    msg = preprocess(msg)
    local H = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
    for pos = 1, #msg, 64 do digestBlock(msg, pos, H) end
    local out = {}
    for i = 1, 8 do out[i] = string.format("%08x", H[i]) end
    return table.concat(out)
end
