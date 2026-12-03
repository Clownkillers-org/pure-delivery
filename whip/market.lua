if not IsWhip then return end

local MK = Config.Market

local function wanted(shop)
    if shop.mode ~= 'npc' and shop.mode ~= 'infinite' then return false end
    local cur = shop.settings and shop.settings.currency
    if cur and cur ~= 'cash' then return false end
    local prefix = MK.shopPrefix or ''
    return prefix == '' or (type(shop.key) == 'string' and shop.key:sub(1, #prefix) == prefix)
end

local function shops()
    local list = {}
    for _, shop in ipairs(Whip.core:GetShops() or {}) do list[#list + 1] = shop end
    if GetResourceState('pure-247') == 'started' then
        local ok, stores = pcall(function() return exports['pure-247']:GetStores() end)
        for _, st in ipairs(ok and type(stores) == 'table' and stores or {}) do
            list[#list + 1] = { key = st.key, name = st.name, mode = 'npc', catalog = st.goods,
                                x = st.coords.x, y = st.coords.y, z = st.coords.z }
        end
    end
    return list
end

function Market.loadSource()
    for _, shop in ipairs(shops()) do
        if wanted(shop) and type(shop.catalog) == 'table' then
            local goods = {}
            for item, offer in pairs(shop.catalog) do
                local price = tonumber(type(offer) == 'table' and offer.price or offer)
                local label = not (MK.exclude or {})[item] and Bridge.itemLabel(item)
                if label and Market.addItem(item, label, price) then goods[item] = price end
            end
            if next(goods) then
                Market.addStore(shop, shop.name or 'Store', shop.key or tostring(shop.shopId), goods)
            end
        end
    end
    table.sort(Market.items, function(a, b) return a.label < b.label end)
    return 'no shops sell anything for a list (start pure-247, or set Market.shopPrefix): market orders are off'
end

local function bought(e)
    if type(e) ~= 'table' or not e.source or type(e.items) ~= 'table' then return end
    if e.paymentMethod ~= 'cash' and e.paymentMethod ~= 'bank' then return end
    for _, line in ipairs(e.items) do Market.bought(e.source, line.itemKey, line.price, line.amount) end
end

AddEventHandler('whip_core:shop:purchased', bought)
AddEventHandler('pure-247:purchased', function(e)
    if GetInvokingResource() == 'pure-247' then bought(e) end
end)

AddEventHandler('whip_core:shop:created', Market.reloadSoon)
AddEventHandler('whip_core:shop:updated', Market.reloadSoon)
AddEventHandler('whip_core:shop:deleted', Market.reloadSoon)
Whip.onConfigChanged('Market', Market.reloadSoon)
AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then Market.reloadSoon() end
end)
