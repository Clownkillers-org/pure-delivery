Routes = { cache = {} }

local MAX_PAIRS = 2000

local function straight(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

function Routes.load()
    local saved = Storage.getBlob('routes')
    Routes.cache = type(saved) == 'table' and saved or {}
end

function Routes.distance(a, b, key)
    local fn = Config.Hooks and Config.Hooks.routeDistance
    if type(fn) == 'function' then
        local ok, m = pcall(fn, a, b)
        if ok and type(m) == 'number' then return m end
    end
    local line = straight(a, b)
    if key and Config.Routes and Config.Routes.useMeasured then
        local m = tonumber(Routes.cache[key])
        if m and m >= line and m <= line * 2.0 then return m end
    end
    return line * (Config.RoadFactor or 1.35)
end

local function pairsToMeasure(all)
    local froms = {}
    for _, r in ipairs(Config.Restaurants) do
        if not r.deleted then froms[#froms + 1] = { key = 'r:' .. r.id, c = r.front } end
    end
    for _, st in ipairs(Market.stores or {}) do froms[#froms + 1] = { key = 's:' .. st.key, c = st.coords } end
    local list = {}
    for _, f in ipairs(froms) do
        for _, d in ipairs(Doors) do
            local key = f.key .. '>' .. d.id
            if all or Routes.cache[key] == nil then
                list[#list + 1] = { key = key, a = { x = f.c.x, y = f.c.y, z = f.c.z }, b = { x = d.coords.x, y = d.coords.y, z = d.coords.z } }
                if #list >= MAX_PAIRS then return list end
            end
        end
    end
    return list
end

RPC.register('routePairs', { rateLimit = 2000, burst = 2, params = { { 'all', 'bool', false } } }, function(src, all)
    if not Bridge.isAdmin(src) then return nil end
    return pairsToMeasure(all == true)
end)

RPC.register('routeSave', { rateLimit = 2000, burst = 2, params = { { 'results', 'any' } } }, function(src, results)
    if not Bridge.isAdmin(src) or type(results) ~= 'table' then return { ok = false } end
    local valid = {}
    for _, p in ipairs(pairsToMeasure(true)) do valid[p.key] = p end
    local n = 0
    for key, raw in pairs(results) do
        local p = valid[key]
        local m = tonumber(raw)
        if p and m then
            local line = straight(p.a, p.b)
            if m >= line * 0.95 and m <= line * 3.0 then
                Routes.cache[key] = math.floor(m + 0.5)
                n = n + 1
            end
        end
    end
    Storage.setBlob('routes', Routes.cache)
    print(('[pure-delivery] %s (%s) measured %d routes'):format(Bridge.charName(src), src, n))
    return { ok = true, msg = L('rt_saved', n) }
end)

function Routes.forget(part, isSuffix)
    local n = 0
    for key in pairs(Routes.cache) do
        if (isSuffix and key:sub(-#part) == part) or (not isSuffix and key:sub(1, #part) == part) then
            Routes.cache[key] = nil
            n = n + 1
        end
    end
    if n > 0 then Storage.setBlob('routes', Routes.cache) end
end
