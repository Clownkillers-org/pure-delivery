if not IsWhip then return end

local PREFIX = GetCurrentResourceName()
local OPEN, CLOSE = 'open_pure_eats', 'close_pure_eats'

local function ours(item) return type(item) == 'string' and item:sub(1, #PREFIX) == PREFIX end

local function findBag(src)
    for container, slots in pairs(Whip.core:GetInventory(src) or {}) do
        for slot, d in pairs(slots) do
            if d.item == Config.EatsItem.item then return { kind = 'player', id = src, sub = container, slot = tonumber(slot) or slot } end
        end
    end
end

function Bridge.packBag(src, item, count)
    if not Config.EatsItem.enabled then return count end
    local addr = findBag(src)
    local bag = addr and Whip.core:GetItemAt(addr)
    if not bag then return count end
    local slots, left = {}, count
    for place, d in pairs(type(bag.metadata) == 'table' and bag.metadata.slots or {}) do slots[tonumber(place) or place] = d end
    for place = 1, Config.EatsItem.slots do
        if left > 0 and not slots[place] then
            slots[place] = { item = item, amount = 1, metadata = {} }
            left = left - 1
        end
    end
    if left == count or not Whip.core:SetItemMetadata(addr, { slots = slots }) then return count end
    return left
end

function Bridge.giveEatsBag(src)
    local E = Config.EatsItem
    if not E.enabled then return true end
    return Bridge.addItem(src, E.item, 1, 'Courier shift started', true)
end

function Bridge.takeEatsBag(src)
    local item = Config.EatsItem.item
    if not ours(item) then return end
    local count = Bridge.itemCount(src, item)
    if count > 0 then Bridge.removeItem(src, item, count, 'Courier shift over') end
end

function Bridge.registerParcels()
    local package, E = Config.Package.item, Config.EatsItem
    if ours(package) then
        Whip.core:RegisterItem(package, {
            name = L('item_package'), desc = L('item_package_desc'), weight = 0.5, type = 'misc', stack = true, maxStack = 10,
            usable = false, prop = Config.DropOff.prop, image = '@whip_media_props/img/props/prop_cs_cardbox_01.webp',
            pureEats = true,
        })
    end
    if not ours(E.item) then return end
    Whip.core:RegisterContextAction(CLOSE, function(source) return Whip.core:ClosePanel(source) end)
    Whip.core:RegisterItem(E.item, {
        name = L('item_eats'), desc = L('item_eats_desc'), weight = 0.5, type = 'accessory', stack = false, maxStack = 1,
        usable = false, prop = E.prop, image = '@whip_core/html/img/items/duffle_bag.webp', defaultAction = OPEN,
        contextOptions = { { action = OPEN, label = L('item_open') }, { action = CLOSE, label = L('item_close') } },
    })
    local ok, why = Whip.core:RegisterPanelItem(E.item, {
        label = L('item_eats'), slots = E.slots, action = OPEN, allowedItems = { package }, allowedFlag = 'pureEats',
    })
    if not ok then Whip.startProblem('Eats bag: %s', tostring(why)) end
end
