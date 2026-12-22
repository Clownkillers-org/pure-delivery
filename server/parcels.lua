Parcels = {}

local warned

local function itemName()
    local item = Config.Package.enabled and Config.Package.item or ''
    if item == '' then return nil end
    if Bridge.itemExists(item) then return item end
    if warned ~= item then
        warned = item
        print(('^3[pure-delivery] the package item "%s" is not in your inventory: couriers get no item (see the README)^7'):format(item))
    end
end

local function drop(src, item, count)
    count = math.min(count, Bridge.itemCount(src, item))
    if count > 0 then Bridge.removeItem(src, item, count, 'Delivery package taken back') end
end

function Parcels.give(src, job)
    local item = itemName()
    if not item then return true end
    local left = Bridge.packBag(src, item, #job.orders)
    if left > 0 and not Bridge.addItem(src, item, left, 'Delivery package collected', true) then
        drop(src, item, #job.orders - left)
        return false
    end
    job.parcel = item
    return true
end

function Parcels.has(src, job) return not job.parcel or Bridge.itemCount(src, job.parcel) > 0 end

function Parcels.hand(src, job)
    return not job.parcel or Bridge.removeItem(src, job.parcel, 1, 'Delivery package handed over')
end

function Parcels.takeBack(src, job)
    if not job.parcel then return end
    local open = 0
    for _, o in ipairs(job.orders) do if not o.delivered then open = open + 1 end end
    drop(src, job.parcel, open)
    job.parcel = nil
end

function Parcels.startShift(src)
    local item = itemName()
    if item then drop(src, item, math.huge) end
    Bridge.takeEatsBag(src)
    if item and not Bridge.giveEatsBag(src) then Bridge.notify(src, L('eats_full'), 'error') end
end

function Parcels.endShift(src, job)
    if job then Parcels.takeBack(src, job) end
    Bridge.takeEatsBag(src)
end
