-- Pocket Murloc: feeding your murloc real fish and food from your bags. Each feed
-- eats exactly ONE item: the stack is split to one on the cursor, checked,
-- and only then deleted. Anything unexpected and nothing is deleted.
local ADDON, ns = ...
local Bags = {}
ns.Bags = Bags
local Sim = ns.Sim

-- Raw fish murlocs love (classic item ids). Rare catches give a bonus.
Bags.FISH = {
    [6291] = true, [6303] = true, [6289] = true, [6317] = true, [6361] = true, [6308] = true, [21071] = true,
    [6362] = true, [4603] = true, [8365] = true, [13754] = true, [13758] = true, [13759] = true, [13760] = true,
    [13889] = true, [13756] = true, [13888] = true, [21153] = true,
}
Bags.RARE = {
    [6522] = true, [6359] = true, [6358] = true, [13422] = true, [13893] = true,
    [6309] = true, [6310] = true, [6311] = true,
}

local C = C_Container
local function numSlots(bag)
    if C and C.GetContainerNumSlots then return C.GetContainerNumSlots(bag) end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
local function slotInfo(bag, slot)
    if C and C.GetContainerItemInfo then
        local i = C.GetContainerItemInfo(bag, slot)
        if i then return i.itemID, i.stackCount, i.isLocked, i.iconFileID end
        return
    end
    if GetContainerItemInfo then
        local tex, count, locked, _, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
        return id, count, locked, tex
    end
end
local function split(bag, slot, n)
    if C and C.SplitContainerItem then C.SplitContainerItem(bag, slot, n) else SplitContainerItem(bag, slot, n) end
end
local function pickup(bag, slot)
    if C and C.PickupContainerItem then C.PickupContainerItem(bag, slot) else PickupContainerItem(bag, slot) end
end

local foodName
-- What kind of murloc food an item is: "rarefish", "realfish", "realfood" or nil.
function Bags.Kind(id)
    if not id then return end
    if Bags.RARE[id] then return "rarefish" end
    if Bags.FISH[id] then return "realfish" end
    local name = GetItemInfo and GetItemInfo(id)
    if name and name:find("^Raw ") and name:lower():find("fish") then return "realfish" end
    if GetItemSpell and GetSpellInfo then
        foodName = foodName or GetSpellInfo(433) -- "Food"
        local spell = GetItemSpell(id)
        if spell and foodName and spell == foodName then return "realfood" end
    end
end

-- Everything edible in your bags, one entry per item kind.
function Bags.List()
    local seen, list = {}, {}
    for bag = 0, 4 do
        for slot = 1, numSlots(bag) do
            local id, count, locked, icon = slotInfo(bag, slot)
            local kind = id and not locked and Bags.Kind(id)
            if kind then
                local e = seen[id]
                if not e then
                    e = {id = id, kind = kind, count = 0, icon = icon or (GetItemIcon and GetItemIcon(id)),
                         name = (GetItemInfo and GetItemInfo(id)) or "Item " .. id}
                    seen[id] = e
                    list[#list + 1] = e
                end
                e.count = e.count + (count or 1)
            end
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- Take exactly one of item id out of the bags. Returns true if one was eaten.
function Bags.TakeOne(id)
    if InCombatLockdown and InCombatLockdown() then return false end
    if GetCursorInfo and GetCursorInfo() then ClearCursor() end
    local best
    for bag = 0, 4 do
        for slot = 1, numSlots(bag) do
            local sid, count, locked = slotInfo(bag, slot)
            if sid == id and not locked and (not best or (count or 1) < best.count) then
                best = {bag = bag, slot = slot, count = count or 1}
            end
        end
    end
    if not best then return false end
    if best.count > 1 then split(best.bag, best.slot, 1) else pickup(best.bag, best.slot) end
    local what, cid = GetCursorInfo()
    if what ~= "item" or cid ~= id then
        ClearCursor()
        return false
    end
    DeleteCursorItem()
    return true
end

-- An item dropped on the device: feed it if it's food, otherwise hand it back.
function Bags.FromCursor()
    local what, id = GetCursorInfo()
    if what ~= "item" then return false end
    ClearCursor()
    if not Bags.Kind(id) then
        ns.Screens.Toast("Murlocs don't eat that!", 2.5)
        return true
    end
    ns.Screens.FeedReal({id = id, kind = Bags.Kind(id), name = (GetItemInfo and GetItemInfo(id)) or "it",
                         icon = GetItemIcon and GetItemIcon(id)})
    return true
end
