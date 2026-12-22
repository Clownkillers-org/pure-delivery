Market = { ready = false, stores = {}, items = {}, byName = {} }

local MK = Config.Market
local ledgers = {}
local MAX_OVER_LIST = 1.5

local function warn(msg) print(('^3[pure-delivery] market: %s^7'):format(msg)) end

function Market.addItem(name, label, price)
    if type(price) ~= 'number' or price <= 0 then return false end
    if (MK.maxItemPrice or 0) > 0 and price > MK.maxItemPrice then return false end
    local known = Market.byName[name]
    if known then
        known.price = math.min(known.price, price)
        return true
    end
    local item = { name = name, label = label or name, price = price }
    Market.items[#Market.items + 1] = item
    Market.byName[name] = item
    return true
end

function Market.addStore(coords, label, key, goods)
    Market.stores[#Market.stores + 1] = {
        key = key or ('%.1f,%.1f'):format(coords.x, coords.y), label = label, goods = goods,
        coords = vec3(coords.x + 0.0, coords.y + 0.0, (coords.z or 0.0) + 0.0),
    }
end

function Market.itemsAt(store)
    if not store.goods then return Market.items end
    local out = {}
    for _, it in ipairs(Market.items) do
        if store.goods[it.name] then out[#out + 1] = { name = it.name, label = it.label, price = store.goods[it.name] } end
    end
    return out
end

local function loadOxShop()
    if Bridge.inventory ~= 'ox_inventory' or not MK.oxShop then return false end
    local raw = LoadResourceFile('ox_inventory', 'data/shops.lua')
    local chunk = raw and load(raw, '@@ox_inventory/data/shops.lua', 't')
    local ok, shops = false, nil
    if chunk then ok, shops = pcall(chunk) end
    local shop = ok and type(shops) == 'table' and shops[MK.oxShop] or nil
    if type(shop) ~= 'table' or type(shop.inventory) ~= 'table' then
        warn(('shop "%s" not found in ox_inventory/data/shops.lua; using Config.Market.items'):format(tostring(MK.oxShop)))
        return false
    end
    for _, it in ipairs(shop.inventory) do
        if type(it.name) == 'string' and not (MK.exclude or {})[it.name] and not Market.byName[it.name]
            and (not it.currency or it.currency == 'money') and not it.license and not it.grade and not it.count then
            local label = Bridge.itemLabel(it.name)
            if label then Market.addItem(it.name, label, it.price) end
        end
    end
    for _, spot in ipairs(shop.targets or shop.locations or {}) do
        local c = type(spot) == 'table' and (spot.loc or spot.coords) or spot
        if c and c.x then
            local label = shop.name or 'Market'
            for _, st in ipairs(MK.stores or {}) do
                if #(vec2(c.x, c.y) - vec2(st.coords.x, st.coords.y)) <= 5.0 then label = st.label break end
            end
            Market.addStore(c, label)
        end
    end
    return true
end

function Market.loadSource()
    if Bridge.inventory == 'none' then return 'no inventory found, market orders are off' end
    if not loadOxShop() then
        for _, it in ipairs(MK.items or {}) do
            if not (MK.exclude or {})[it.name] and not Market.byName[it.name] then
                local label = Bridge.itemLabel(it.name)
                if label then Market.addItem(it.name, it.label or label, it.price) end
            end
        end
        for _, st in ipairs(MK.stores or {}) do Market.addStore(st.coords, st.label) end
    end
    return 'no items or no stores, market orders are off'
end

local function loadShops()
    Market.ready, Market.stores, Market.items, Market.byName = false, {}, {}, {}
    if not MK.enabled then return end
    local why = Market.loadSource()
    if #Market.items == 0 or #Market.stores == 0 then return warn(why) end
    Market.ready = true
    print(('[pure-delivery] market orders: %d stores, %d items'):format(#Market.stores, #Market.items))
end

function Market.bought(src, name, price, count)
    local book = ledgers[src]
    if not book or not Market.byName[name] then return end
    price, count = tonumber(price), tonumber(count)
    if not price or price < 0 or not count or count <= 0 then return end
    local list = book[name] or {}
    book[name] = list
    if #list < 50 then list[#list + 1] = { price = price, count = math.floor(count) } end
end

local function registerHook()
    if not MK.enabled or Bridge.inventory ~= 'ox_inventory' or not MK.oxShop then return end
    local ok = pcall(function()
        exports.ox_inventory:registerHook('buyItem', function(payload)
            if payload.currency == 'money' then Market.bought(payload.source, payload.itemName, payload.price, payload.count) end
        end, { typeFilter = { [MK.oxShop] = true } })
    end)
    if not ok then warn('could not register the ox_inventory buyItem hook; refunds use list prices') end
end

function Market.openLedger(src) ledgers[src] = {} end
function Market.closeLedger(src) ledgers[src] = nil end

function Market.refund(src, lines)
    local book = ledgers[src] or {}
    local total = 0
    for _, line in ipairs(lines) do
        local need = line.qty
        for _, buy in ipairs(book[line.name] or {}) do
            if need <= 0 then break end
            local n = math.min(need, buy.count)
            total = total + n * math.min(buy.price, line.price * MAX_OVER_LIST)
            buy.count = buy.count - n
            need = need - n
        end
        if need > 0 then total = total + need * line.price end
    end
    return math.floor(total + 0.5)
end

function Market.missing(src, lines)
    local miss = {}
    for _, line in ipairs(lines) do
        local have = Bridge.itemCount(src, line.name)
        if have < line.qty then miss[#miss + 1] = ('%dx %s'):format(line.qty - have, line.label) end
    end
    return miss
end

function Market.take(src, lines)
    local taken = {}
    for _, line in ipairs(lines) do
        if not Bridge.removeItem(src, line.name, line.qty, 'Market order handed over') then
            for _, t in ipairs(taken) do Bridge.addItem(src, t.name, t.qty, 'Market order not handed over') end
            return false, line
        end
        taken[#taken + 1] = line
    end
    return true
end

function Market.init()
    Market.inited = true
    loadShops()
    registerHook()
end

local pending = false
function Market.reloadSoon()
    if pending or not Market.inited then return end
    pending = true
    SetTimeout(1000, function()
        pending = false
        loadShops()
    end)
end

AddEventHandler('onResourceStart', function(name)
    if name ~= 'ox_inventory' or not Market.inited then return end
    SetTimeout(2000, Market.init)
end)

AddEventHandler('playerDropped', function() ledgers[source] = nil end)
