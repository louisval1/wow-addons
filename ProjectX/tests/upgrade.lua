-- Runs saved by an older build must go on in this one.
--   in the folder of the old build:  lua5.1 NEW/tests/upgrade.lua save OUTDIR SEED
--   in this folder:                  lua5.1 tests/upgrade.lua load FILE
-- It drives tests/fuzz.lua of the folder it is started in. tests/upgrade.sh does both for the last builds.
local mode, where, seed = arg[1], arg[2], arg[3]
local real = dofile
local function write(v)
    if type(v) == "table" then
        local t = {}
        for k, x in pairs(v) do t[#t + 1] = "[" .. write(k) .. "]=" .. write(x) end
        return "{" .. table.concat(t, ",") .. "}"
    end
    return type(v) == "string" and string.format("%q", v) or tostring(v)
end
if mode == "save" then
    local count = {}
    dofile = function(path)
        local mock = real(path)
        if not path:find("wowmock") then return mock end
        local advance = mock.advance
        mock.advance = function(...)
            advance(...)
            local db = ProjectXDB
            local run = db and db.run
            if not run then return end
            local kind = run.state .. (run.state == "fight" and run.b and "-" .. math.min(run.b.turn, 4) or "")
            count[kind] = (count[kind] or 0) + 1
            local n = count[kind]
            if n == 1 or n == 40 then
                local f = assert(io.open(where .. "/" .. seed .. "-" .. kind .. "-" .. n .. ".lua", "w"))
                f:write("ProjectXDB = ", write(db), "\n"); f:close()
            end
        end
        return mock
    end
    arg = {[0] = "tests/fuzz.lua", seed, "2"}
else
    real(where)
    local saved = ProjectXDB
    dofile = function(path)
        local mock = real(path)
        if path:find("wowmock") then local load = mock.load; mock.load = function(dir) return load(dir, saved) end end
        return mock
    end
    arg = {[0] = "tests/fuzz.lua", "1", "1"}
end
real("tests/fuzz.lua")
