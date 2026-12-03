-- Market orders, shop data (server). With ox_inventory and Config.Market.oxShop the items, list prices and clerk spots
-- come from ox_inventory's data/shops.lua, and a buyItem hook records what a courier really paid during the order (for
-- the refund). Any other inventory uses Config.Market.items and Config.Market.stores; items missing on the server are
-- left out, and the refund uses the configured price.

Market = { ready = false, stores = {}, items = {}, byName = {} }

local MK = Config.Market
local ledgers = {} -- [src] = { [itemName] = { { price = unit, count = n }, ... } }

local function warn(msg) print(('^3[pure-delivery] market: %s^7'):format(msg)) end

local function addItem(name, label, price)
    if Market.byName[name] or type(price) ~= 'number' or price <= 0 then return end
    if MK.maxItemPrice and MK.maxItemPrice > 0 and price > MK.maxItemPrice then return end
    local item = { name = name, label = label or name, price = price }
    Market.items[#Market.items + 1] = item
    Market.byName[name] = item
end

local function addStore(coords, label)
    Market.stores[#Market.stores + 1] = {
        key = ('%.1f,%.1f'):format(coords.x, coords.y), label = label,
        coords = vec3(coords.x + 0.0, coords.y + 0.0, (coords.z or 0.0) + 0.0),
    }
end

-- ox_inventory's own shop: true when it was read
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
        if type(it.name) == 'string' and not (MK.exclude or {})[it.name]
            and (not it.currency or it.currency == 'money') and not it.license and not it.grade and not it.count then
            local label = Bridge.itemLabel(it.name)
            if label then addItem(it.name, label, it.price) end
        end
    end
    for _, spot in ipairs(shop.targets or shop.locations or {}) do
        local c = type(spot) == 'table' and (spot.loc or spot.coords) or spot
        if c and c.x then
            local label = shop.name or 'Market'
            for _, st in ipairs(MK.stores or {}) do
                if #(vec2(c.x, c.y) - vec2(st.coords.x, st.coords.y)) <= 5.0 then label = st.label break end
            end
            addStore(c, label)
        end
    end
    return true
end

local function loadShop()
    Market.ready, Market.stores, Market.items, Market.byName = false, {}, {}, {}
    if not MK.enabled then return end
    if Bridge.inventory == 'none' then
        warn('no inventory found, market orders are off')
        return
    end
    if not loadOxShop() then
        for _, it in ipairs(MK.items or {}) do
            if not (MK.exclude or {})[it.name] then
                local label = Bridge.itemLabel(it.name)
                if label then addItem(it.name, it.label or label, it.price) end
            end
        end
        for _, st in ipairs(MK.stores or {}) do addStore(st.coords, st.label) end
    end
    if #Market.items == 0 or #Market.stores == 0 then
        warn('no items or no stores, market orders are off')
        return
    end
    Market.ready = true
    print(('[pure-delivery] market orders: %d stores, %d items'):format(#Market.stores, #Market.items))
end

-- Purchase ledger (ox_inventory) -----------------------------------------------------------------------------

local function registerHook()
    if not MK.enabled or Bridge.inventory ~= 'ox_inventory' or not MK.oxShop then return end
    local ok = pcall(function()
        exports.ox_inventory:registerHook('buyItem', function(payload)
            local book = ledgers[payload.source]
            if not book or payload.currency ~= 'money' or not Market.byName[payload.itemName] then return end
            local price, count = tonumber(payload.price), tonumber(payload.count)
            if not price or not count or count <= 0 then return end
            local list = book[payload.itemName] or {}
            book[payload.itemName] = list
            if #list < 50 then list[#list + 1] = { price = price, count = math.floor(count) } end
        end, { typeFilter = { [MK.oxShop] = true } })
    end)
    if not ok then warn('could not register the ox_inventory buyItem hook; refunds use list prices') end
end

function Market.openLedger(src) ledgers[src] = {} end
function Market.closeLedger(src) ledgers[src] = nil end

-- the refund: units bought during the order at the price paid (oldest first), the rest at the list price
function Market.refund(src, lines)
    local book = ledgers[src] or {}
    local total = 0
    for _, line in ipairs(lines) do
        local need = line.qty
        for _, buy in ipairs(book[line.name] or {}) do
            if need <= 0 then break end
            local n = math.min(need, buy.count)
            total = total + n * buy.price
            buy.count = buy.count - n
            need = need - n
        end
        if need > 0 then total = total + need * line.price end
    end
    return math.floor(total + 0.5)
end

-- what is missing from the player's inventory for the list
function Market.missing(src, lines)
    local miss = {}
    for _, line in ipairs(lines) do
        local have = Bridge.itemCount(src, line.name)
        if have < line.qty then miss[#miss + 1] = ('%dx %s'):format(line.qty - have, line.label) end
    end
    return miss
end

-- takes exactly the listed items; all or nothing
function Market.take(src, lines)
    local taken = {}
    for _, line in ipairs(lines) do
        if not Bridge.removeItem(src, line.name, line.qty) then
            for _, t in ipairs(taken) do Bridge.addItem(src, t.name, t.qty) end
            return false, line
        end
        taken[#taken + 1] = line
    end
    return true
end

function Market.init()
    Market.inited = true
    loadShop()
    registerHook()
end

-- the inventory restarted: its hooks are gone and its data may have changed
AddEventHandler('onResourceStart', function(name)
    if name ~= 'ox_inventory' or not Market.inited then return end
    SetTimeout(2000, Market.init)
end)

AddEventHandler('playerDropped', function() ledgers[source] = nil end)
