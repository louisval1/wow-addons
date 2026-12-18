bit = nil
local ns = {}
loadfile("./Sha256.lua")("Holdem", ns)
assert(ns.sha256("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
assert(ns.sha256(string.rep("a", 1000)) == "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3")
local t=os.clock(); for i=1,20 do ns.sha256("x"..i) end; print("nobit ok, ms per hash", (os.clock()-t)/20*1000)
