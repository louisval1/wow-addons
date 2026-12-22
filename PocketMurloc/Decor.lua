-- Pocket Murloc: decorating. Furniture for three spots in the home, device skins,
-- and the treasure dig scene.
local ADDON, ns = ...
local Decor = {}
ns.Decor = Decor
local Sim, Art = ns.Sim, ns.Art

local function S() return ns.Screens.S end

-- Three spots: far left and far right on the ground, and one further back.
Decor.SLOTS = {
    {key = "left",  name = "Left spot",  x = 0.11, y = -2, scale = 1},
    {key = "back",  name = "Back spot",  x = 0.66, y = 16, scale = 0.72},
    {key = "right", name = "Right spot", x = 0.9,  y = -2, scale = 1},
}

function Decor.Paint()
    local s = S()
    if not s.screen then return end
    s.decor = s.decor or {}
    local Sc = ns.Screens
    for _, slot in ipairs(Decor.SLOTS) do
        local t = s.decor[slot.key]
        if not t then
            t = s.screen:CreateTexture(nil, "BORDER", nil, 3)
            s.decor[slot.key] = t
        end
        local key = ns.db.decor[slot.key]
        local f = key and Art.FURN[key]
        if f and ns.db.furniture[key] then
            Art.Furniture(t, key)
            local size = f.size * 1.15 * slot.scale
            t:SetSize(size, size)
            t:ClearAllPoints()
            t:SetPoint("BOTTOM", s.screen, "BOTTOMLEFT", Sc.W * slot.x, Sc.GROUND + slot.y - size * 0.1)
            t:SetBlendMode("BLEND")
            t:SetVertexColor(1, 1, 1, 1)
            t:Show()
        else
            t:Hide()
        end
    end
end

local function cycle(slot)
    local db = ns.db
    local owned = {false}
    for _, f in ipairs(Art.FURNITURE) do if db.furniture[f.key] then owned[#owned + 1] = f.key end end
    local cur, idx = db.decor[slot], 1
    for i, k in ipairs(owned) do if k == (cur or false) then idx = i end end
    local nxt = owned[idx % #owned + 1]
    db.decor[slot] = nxt or nil
    Decor.Paint()
end

local function decorRows()
    local db, rows = ns.db, {}
    local Sc = ns.Screens
    local back = function() Sc.Status(Sc.PageIndex("Decorate")) end
    for _, slot in ipairs(Decor.SLOTS) do
        local key = db.decor[slot.key]
        table.insert(rows, {
            label = slot.name .. ": " .. (key and Art.FURN[key].name or "empty"),
            sub = "Click to change", right = "Swap",
            icon = function(t) if key then Art.Furniture(t, key) else Art.Icon(t, "lock") end end,
            pick = function() cycle(slot.key); back() end,
        })
    end
    for _, f in ipairs(Art.FURNITURE) do
        local own = db.furniture[f.key]
        if f.old and not own then -- dev7 stand-ins are no longer sold
        else table.insert(rows, {
            label = f.name, sub = own and "Yours: place it in a spot above" or (f.key == "loot" and "Treasure hunt prize, or buy it" or "Furniture"),
            right = own and "Owned" or (f.cost .. " shells"), disabled = own,
            icon = function(t) Art.Furniture(t, f.key) end,
            pick = function()
                if db.shells < f.cost then ns.Sound("nope"); Sc.Toast("Not enough shells.") return end
                ns.AddShells(-f.cost)
                db.furniture[f.key] = true
                -- put it in the first empty spot
                for _, slot in ipairs(Decor.SLOTS) do
                    if not db.decor[slot.key] then db.decor[slot.key] = f.key break end
                end
                Decor.Paint()
                ns.Sound("buy")
                Sc.Toast(f.name .. " is yours!", 2.5)
                back()
            end,
        }) end
    end
    for _, sk in ipairs(Art.SKINS) do
        local own = db.skins[sk.key]
        local using = (db.settings.skin or "teal") == sk.key
        table.insert(rows, {
            label = "Device: " .. sk.name, sub = using and "In use" or own and "Click to use" or "A new shell colour",
            right = own and (using and "" or "Use") or (sk.cost .. " shells"),
            icon = function(t) Art.Icon(t, "skin") end,
            pick = function()
                if not own then
                    if db.shells < sk.cost then ns.Sound("nope"); Sc.Toast("Not enough shells.") return end
                    ns.AddShells(-sk.cost)
                    db.skins[sk.key] = true
                    ns.Sound("buy")
                end
                ns.Device.SetSkin(sk.key)
                back()
            end,
        })
    end
    return rows
end
ns.Screens.BUILDERS.Decorate = decorRows

---------------------------------------------------------------- the dig
function ns.Screens.DigScene(hat)
    local s, Sc = S(), ns.Screens
    if not s.screen or not ns.Device.frame:IsShown() then return end
    Sc.CloseOverlay(); Sc.CloseOverlay()
    if not s.dig then
        s.dig = s.screen:CreateTexture(nil, "ARTWORK", nil, 7)
        s.digChest = s.screen:CreateTexture(nil, "OVERLAY")
    end
    local x = Sc.W * 0.68
    local spot, chest = s.dig, s.digChest
    Art.Item3(spot, "dig")
    spot:SetSize(56, 56)
    spot:ClearAllPoints()
    spot:SetPoint("BOTTOM", s.screen, "BOTTOMLEFT", x, Sc.GROUND - 10)
    spot:Show()
    chest:Hide()
    local a = s.actor
    a:WalkTo(x - 66)
    Sc.BusyFor(7)
    s.tw:Add(1.6, function(k)
        if k > 0 and math.floor(k * 10) % 2 == 0 then
            s.fx:Emit({kind = "dot", x = x + (math.random() - 0.5) * 20, y = Sc.GROUND + 4, vx = (math.random() - 0.5) * 80,
                       vy = 60 + math.random() * 50, gravity = 200, life = 0.7, size = 6, color = {0.9, 0.78, 0.5}})
        end
    end, function()
        Art.Item3(spot, "sand")
        Art.Treasure(chest, 5)
        chest:ClearAllPoints()
        chest:SetPoint("BOTTOM", s.screen, "BOTTOMLEFT", x, Sc.GROUND)
        chest:SetSize(10, 10)
        chest:Show()
        s.tw:Add(0.4, function(k) local z = 10 + 54 * ns.EaseOutBack(k); chest:SetSize(z, z) end, function()
            s.tw:Add(0.01, function() end, function()
                Art.Treasure(chest, 6)
                s.fx:Burst("2:confetti", x, Sc.GROUND + 40, 12, {speed = 100, size = 14, life = 1.5, gravity = 90})
                s.fx:Burst("2:shiny", x, Sc.GROUND + 40, 8, {speed = 60, size = 14, life = 1.2, gravity = 0})
                a.facing = 1
                a:SetPose("happy")
                a:Do("hop", {hops = 2})
                ns.Sound("fanfare")
                Sc.Toast("Treasure!" .. (hat and (" A " .. hat.name .. "!") or " A pile of shells!"), 4)
                s.tw:Add(0.6, function(k) chest:SetAlpha(1 - k); spot:SetAlpha(1 - k) end, function()
                    chest:Hide(); spot:Hide(); chest:SetAlpha(1); spot:SetAlpha(1)
                end, 3.5)
            end, 0.5)
        end)
    end, 1.2)
end
