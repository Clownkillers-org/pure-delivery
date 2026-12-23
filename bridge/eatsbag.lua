-- The Eats bag without WHIP (WHIP has its own in whip/eatsbag.lua).
--   ox_inventory: the bag is a container item; the packages are inside it.
--   qb-inventory: the bag is a usable item that opens the courier's own stash; the packages are in the stash.
-- Anything else has no item storage: no bag is given and the packages stay in the pockets.
if IsWhip then return end

local PREFIX = GetCurrentResourceName()
local MAX_WEIGHT = 100000
local STASH = 'pd_eats_'
local warned = {}

local function started(res) local s = GetResourceState(res) return s == 'started' or s == 'starting' end
local function call(fn, ...) local ok, r = pcall(fn, ...) if ok then return r end end

local function warnOnce(key, msg)
    if warned[key] then return end
    warned[key] = true
    print(('^3[pure-delivery] Eats bag: %s^7'):format(msg))
end

-- only an item named for this resource is ever handed out, taken back or turned into a container
local function ours(item) return type(item) == 'string' and item:sub(1, #PREFIX) == PREFIX end

local function slots() return math.max(1, math.min(20, math.floor(tonumber(Config.EatsItem.slots) or 8))) end

local function kind()
    if Bridge.inventory == 'ox_inventory' then return 'ox' end
    if Bridge.inventory == 'framework' and Bridge.framework == 'qb' and started('qb-inventory') then return 'qb' end
end

-- The inventory functions from bridge/server.lua: the pockets only.
local pocketCount, pocketRemove = Bridge.itemCount, Bridge.removeItem

-- ox_inventory -----------------------------------------------------------------------------------------------

local function oxRegister()
    local item, package = Config.EatsItem.item, Config.Package.item
    if not ours(item) or not package or package == '' then return false end
    local ok, why = pcall(function()
        exports.ox_inventory:setContainerProperties(item, { slots = slots(), maxWeight = MAX_WEIGHT, whitelist = { package } })
    end)
    if not ok then warnOnce('ox', ('ox_inventory could not make it a container, update ox_inventory (%s)'):format(tostring(why))) end
    return ok
end

local function oxBags(src)
    local out = {}
    for _, d in pairs(call(function() return exports.ox_inventory:GetSlotsWithItem(src, Config.EatsItem.item) end) or {}) do
        if d.metadata and d.metadata.container then
            local bag = call(function() return exports.ox_inventory:GetContainerFromSlot(src, d.slot) end)
            if bag and bag.id then out[#out + 1] = bag.id end
        end
    end
    return out
end

-- qb-inventory -----------------------------------------------------------------------------------------------

local function qbStash(src)
    local id = Bridge.identifier(src)
    if not id then return nil end
    local stash = STASH .. id
    local ok = pcall(function()
        exports['qb-inventory']:CreateInventory(stash, { label = L('item_eats'), slots = slots(), maxweight = MAX_WEIGHT })
    end)
    return ok and stash or nil
end

local function slotOf(items, slot)
    return type(items) == 'table' and (items[slot] or items[tostring(slot)]) or nil
end

-- The stash takes packages only, like the bag on WHIP and ox_inventory.
local function qbGuard(_, data)
    local function isBag(id) return type(id) == 'string' and id:sub(1, #STASH) == STASH end
    local function allowed(item) return not item or item.name == Config.Package.item end
    if isBag(data.toId) and not allowed(slotOf(data.fromInventory and data.fromInventory.items, data.fromSlot)) then
        return false
    end
    -- a swap also moves the target's item back into the bag
    if isBag(data.fromId) and not allowed(slotOf(data.toInventory and data.toInventory.items, data.toSlot)) then
        return false
    end
end

local qbReady = false

local function qbRegister()
    local item = Config.EatsItem.item
    if qbReady or not ours(item) then return qbReady end
    local ok = pcall(function()
        exports['qb-core']:GetCoreObject().Functions.CreateUseableItem(item, function(source)
            if pocketCount(source, item) < 1 then return end
            local stash = qbStash(source)
            if stash then exports['qb-inventory']:OpenInventory(source, stash) end
        end)
    end)
    if not ok then
        warnOnce('qb', 'qb-core could not make it usable')
        return false
    end
    if not pcall(function() exports['qb-inventory']:AddHook('ItemMoved', qbGuard) end) then
        warnOnce('qbhook', 'this qb-inventory has no AddHook, so players can put other items in the bag; update qb-inventory')
    end
    qbReady = true
    return true
end

-- What is inside the bags a player carries -----------------------------------------------------------------------

-- a list of { id, count }: every bag (or the stash) and how many of `name` it holds
local function inside(src, name)
    local k, out = kind(), {}
    if not ours(Config.EatsItem.item) then return out end
    if k == 'ox' then
        for _, id in ipairs(oxBags(src)) do
            out[#out + 1] = { id = id, count = tonumber(call(function() return exports.ox_inventory:GetItemCount(id, name) end)) or 0 }
        end
    elseif k == 'qb' and pocketCount(src, Config.EatsItem.item) > 0 then
        local stash = qbStash(src)
        local inv = stash and call(function() return exports['qb-inventory']:GetInventory(stash) end)
        if inv then
            local n = 0
            for _, it in pairs(inv.items or {}) do
                if it.name == name then n = n + (tonumber(it.amount) or 0) end
            end
            out[1] = { id = stash, count = n }
        end
    end
    return out
end

local function removeInside(id, name, count)
    if kind() == 'ox' then
        return call(function() return exports.ox_inventory:RemoveItem(id, name, count) end) and true or false
    end
    local inv = call(function() return exports['qb-inventory']:GetInventory(id) end)
    for _, it in pairs(inv and inv.items or {}) do
        if count <= 0 then break end
        if it.name == name then
            local n = math.min(count, tonumber(it.amount) or 0)
            if n > 0 and call(function() return exports['qb-inventory']:RemoveItem(id, name, n, it.slot, 'pure-delivery') end) then
                count = count - n
            end
        end
    end
    return count <= 0
end

-- Packages in the bag count as carried: the door, the hand-over and the clean-up all see them.
function Bridge.itemCount(src, name)
    local n = pocketCount(src, name)
    if name == Config.Package.item then
        for _, bag in ipairs(inside(src, name)) do n = n + bag.count end
    end
    return n
end

function Bridge.removeItem(src, name, count, reason)
    if name ~= Config.Package.item or count <= 0 then return pocketRemove(src, name, count, reason) end
    local bags = inside(src, name)
    if #bags == 0 then return pocketRemove(src, name, count, reason) end
    local pockets, total = pocketCount(src, name), 0
    for _, bag in ipairs(bags) do total = total + bag.count end
    if pockets + total < count then return false end
    local take = math.min(pockets, count)
    if take > 0 then
        if not pocketRemove(src, name, take, reason) then return false end
        count = count - take
    end
    for _, bag in ipairs(bags) do
        local n = math.min(bag.count, count)
        if n > 0 then
            if not removeInside(bag.id, name, n) then return false end
            count = count - n
        end
    end
    return count <= 0
end

-- The calls server/parcels.lua makes -------------------------------------------------------------------------

function Bridge.packBag(src, item, count)
    if not Config.EatsItem.enabled then return count end
    local bag = inside(src, item)[1]
    if not bag then return count end
    local n = math.min(count, slots() - bag.count) -- slots = packages it holds, stacked or not
    if n <= 0 then return count end
    local added
    if kind() == 'ox' then
        added = call(function() return exports.ox_inventory:AddItem(bag.id, item, n) end)
    else
        added = call(function() return exports['qb-inventory']:AddItem(bag.id, item, n, false, false, 'pure-delivery') end)
    end
    return added and (count - n) or count
end

function Bridge.giveEatsBag(src)
    local E, k = Config.EatsItem, kind()
    if not E.enabled then return true end
    if not k then
        warnOnce('none', 'needs ox_inventory or qb-inventory; the packages stay in the pockets')
        return true
    end
    if not ours(E.item) then
        warnOnce('name', ('Config.EatsItem.item must start with "%s"'):format(PREFIX))
        return true
    end
    if not Bridge.itemExists(E.item) then
        warnOnce('item', ('the item "%s" is not in your inventory (see the README)'):format(E.item))
        return true
    end
    -- again at every sign-on: the slots or the package item may have been changed in game
    if (k == 'ox' and not oxRegister()) or (k == 'qb' and not qbRegister()) then return true end
    if not Bridge.addItem(src, E.item, 1) then return false end
    -- the qb stash outlives the bag: a new shift starts with no packages left in it
    local package = Config.Package.item
    for _, bag in ipairs(inside(src, package)) do
        if bag.count > 0 then removeInside(bag.id, package, bag.count) end
    end
    return true
end

-- Runs even with the bag switched off, so one left over from before is collected.
function Bridge.takeEatsBag(src)
    local item = Config.EatsItem.item
    if not kind() or not ours(item) or not Bridge.itemExists(item) then return end
    local count = pocketCount(src, item)
    if count <= 0 then return end
    local package = Config.Package.item
    if package and package ~= '' then
        for _, bag in ipairs(inside(src, package)) do
            if bag.count > 0 then removeInside(bag.id, package, bag.count) end
        end
    end
    pocketRemove(src, item, count)
end

-- Called by Bridge.init, once the inventory is known. Bags players already hold work again after a restart.
function Bridge.initEatsBag()
    if not ours(Config.EatsItem.item) or not Bridge.itemExists(Config.EatsItem.item) then return end
    if kind() == 'ox' then oxRegister() elseif kind() == 'qb' then qbRegister() end
end

AddEventHandler('onResourceStart', function(name)
    if name == 'ox_inventory' and Bridge.inventory == 'ox_inventory' then
        SetTimeout(2000, Bridge.initEatsBag)
    elseif name == 'qb-inventory' and qbReady then
        qbReady = false
        SetTimeout(2000, Bridge.initEatsBag)
    end
end)
