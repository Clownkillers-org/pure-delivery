Storage = { kind = 'kvp' }

local function sql(method, query, params)
    if IsWhip then query = query:gsub('identifier', 'charId') end
    local p = promise.new()
    exports.oxmysql[method](exports.oxmysql, query, params or {}, function(result) p:resolve(result) end)
    return Citizen.Await(p)
end

local function today() return os.date('%Y-%m-%d') end

local function kvpGet(key)
    local raw = GetResourceKvpString(key)
    if not raw then return nil end
    local ok, data = pcall(json.decode, raw)
    return ok and data or nil
end

local function kvpSet(key, value)
    if value == nil then DeleteResourceKvp(key) else SetResourceKvp(key, json.encode(value)) end
end

local OWNER = IsWhip and '`charId` INT UNSIGNED NOT NULL' or '`identifier` VARCHAR(64) NOT NULL'
local COL = IsWhip and 'charId' or 'identifier'

local TABLES = {
    { 'pure_delivery_stats', ([[
        CREATE TABLE IF NOT EXISTS `pure_delivery_stats` (
            %s PRIMARY KEY,
            `deliveries` INT UNSIGNED NOT NULL DEFAULT 0,
            `earned` INT UNSIGNED NOT NULL DEFAULT 0,
            `day` VARCHAR(10) NULL,
            `earned_today` INT UNSIGNED NOT NULL DEFAULT 0%s
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]]):format(OWNER, IsWhip and '' or ',\n            `refund` INT UNSIGNED NOT NULL DEFAULT 0') },
    { 'pure_delivery_profiles', ([[
        CREATE TABLE IF NOT EXISTS `pure_delivery_profiles` (
            %s PRIMARY KEY,
            `rating` FLOAT NOT NULL DEFAULT 0,
            `count` INT UNSIGNED NOT NULL DEFAULT 0,
            `xp` INT UNSIGNED NOT NULL DEFAULT 0,
            `best_streak` INT UNSIGNED NOT NULL DEFAULT 0
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]]):format(OWNER) },
    { 'pure_delivery_history', ([[
        CREATE TABLE IF NOT EXISTS `pure_delivery_history` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
            %s,
            `data` TEXT NOT NULL,
            KEY `%s` (`%s`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]]):format(OWNER, COL, COL) },
    { 'pure_delivery_kv', [[
        CREATE TABLE IF NOT EXISTS `pure_delivery_kv` (
            `name` VARCHAR(32) NOT NULL PRIMARY KEY,
            `data` LONGTEXT NOT NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]] },
    { 'pure_delivery_locations', [[
        CREATE TABLE IF NOT EXISTS `pure_delivery_locations` (
            `id` TINYINT UNSIGNED NOT NULL PRIMARY KEY,
            `data` LONGTEXT NOT NULL
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]] },
}

local function initWhip()
    Storage.kind = 'oxmysql'
    for _, t in ipairs(TABLES) do
        local ok, why = Whip.core:EnsureTable(t[1], t[2])
        if ok == false then Whip.startProblem('table %s: %s', t[1], tostring(why)) end
    end
    Storage.ready = true
end

function Storage.init()
    if IsWhip then return initWhip() end
    local want = Config.Database or 'auto'
    local hasSql = GetResourceState('oxmysql') == 'started'
    if want == 'oxmysql' or (want == 'auto' and hasSql) then
        if not hasSql then
            print('^1[pure-delivery] Config.Database is oxmysql but oxmysql is not running; using KVP^7')
        else
            Storage.kind = 'oxmysql'
            for _, t in ipairs(TABLES) do sql('query', t[2]) end
        end
    end
    Storage.ready = true
    print(('[pure-delivery] storage: %s'):format(Storage.kind))
end

function Storage.getStats(id)
    if Storage.kind == 'oxmysql' then
        local rows = sql('query', 'SELECT deliveries, earned, day, earned_today FROM pure_delivery_stats WHERE identifier = ?', { id })
        local r = rows and rows[1]
        return {
            deliveries = r and tonumber(r.deliveries) or 0,
            earned = r and tonumber(r.earned) or 0,
            today = (r and r.day == today()) and tonumber(r.earned_today) or 0,
        }
    end
    local s = kvpGet('stats:' .. id) or {}
    return { deliveries = s.deliveries or 0, earned = s.earned or 0, today = s.day == today() and (s.today or 0) or 0 }
end

function Storage.addDelivery(id, pay)
    local day = today()
    if Storage.kind == 'oxmysql' then
        sql('update', [[
            INSERT INTO pure_delivery_stats (identifier, deliveries, earned, day, earned_today) VALUES (?, 1, ?, ?, ?)
            ON DUPLICATE KEY UPDATE deliveries = deliveries + 1, earned = earned + VALUES(earned),
                earned_today = IF(day = VALUES(day), earned_today + VALUES(earned_today), VALUES(earned_today)),
                day = VALUES(day)
        ]], { id, pay, day, pay })
        return
    end
    local s = kvpGet('stats:' .. id) or {}
    s.deliveries = (s.deliveries or 0) + 1
    s.earned = (s.earned or 0) + pay
    s.today = (s.day == day and (s.today or 0) or 0) + pay
    s.day = day
    kvpSet('stats:' .. id, s)
end

-- Which account an unpaid refund goes back to (deposit taken cash first). The total stays in the stats row / record.
function Storage.takeRefundSplit(id)
    local split = kvpGet('refundto:' .. id)
    kvpSet('refundto:' .. id, nil)
    return split or {}
end

function Storage.addRefund(id, amount, account)
    if account then
        local split = kvpGet('refundto:' .. id) or {}
        split[account] = (split[account] or 0) + amount
        kvpSet('refundto:' .. id, split)
    end
    if Storage.kind == 'oxmysql' then
        sql('update', [[
            INSERT INTO pure_delivery_stats (identifier, refund) VALUES (?, ?)
            ON DUPLICATE KEY UPDATE refund = refund + VALUES(refund)
        ]], { id, amount })
        return
    end
    local s = kvpGet('stats:' .. id) or {}
    s.refund = (s.refund or 0) + amount
    kvpSet('stats:' .. id, s)
end

function Storage.takeRefund(id)
    if Storage.kind == 'oxmysql' then
        local rows = sql('query', 'SELECT refund FROM pure_delivery_stats WHERE identifier = ?', { id })
        local amount = rows and rows[1] and tonumber(rows[1].refund) or 0
        if amount <= 0 then return 0 end
        local affected = sql('update', 'UPDATE pure_delivery_stats SET refund = refund - ? WHERE identifier = ? AND refund >= ?', { amount, id, amount })
        return (tonumber(affected) or 0) == 1 and amount or 0
    end
    local s = kvpGet('stats:' .. id)
    local amount = s and s.refund or 0
    if amount <= 0 then return 0 end
    s.refund = 0
    kvpSet('stats:' .. id, s)
    return amount
end

function Storage.loadLocations()
    if Storage.kind == 'oxmysql' then
        local rows = sql('query', 'SELECT data FROM pure_delivery_locations WHERE id = 1')
        local raw = rows and rows[1] and rows[1].data
        if not raw then return nil end
        local ok, data = pcall(json.decode, raw)
        return ok and data or nil
    end
    return kvpGet('locations')
end

function Storage.saveLocations(data)
    if Storage.kind == 'oxmysql' then
        sql('update', 'INSERT INTO pure_delivery_locations (id, data) VALUES (1, ?) ON DUPLICATE KEY UPDATE data = VALUES(data)',
            { json.encode(data) })
        return
    end
    kvpSet('locations', data)
end

function Storage.clearLocations()
    if Storage.kind == 'oxmysql' then
        sql('update', 'DELETE FROM pure_delivery_locations WHERE id = 1')
        return
    end
    kvpSet('locations', nil)
end

function Storage.getBlob(name)
    if Storage.kind == 'oxmysql' then
        local rows = sql('query', 'SELECT data FROM pure_delivery_kv WHERE name = ?', { name })
        local raw = rows and rows[1] and rows[1].data
        if not raw then return nil end
        local ok, data = pcall(json.decode, raw)
        return ok and data or nil
    end
    return kvpGet('blob:' .. name)
end

function Storage.setBlob(name, data)
    if Storage.kind == 'oxmysql' then
        if data == nil then
            sql('update', 'DELETE FROM pure_delivery_kv WHERE name = ?', { name })
        else
            sql('update', 'INSERT INTO pure_delivery_kv (name, data) VALUES (?, ?) ON DUPLICATE KEY UPDATE data = VALUES(data)',
                { name, json.encode(data) })
        end
        return
    end
    kvpSet('blob:' .. name, data)
end

function Storage.getProfile(id)
    if Storage.kind == 'oxmysql' then
        local rows = sql('query', 'SELECT rating, count, xp, best_streak FROM pure_delivery_profiles WHERE identifier = ?', { id })
        local r = rows and rows[1] or {}
        return { rating = tonumber(r.rating) or 0, count = tonumber(r.count) or 0, xp = tonumber(r.xp) or 0, bestStreak = tonumber(r.best_streak) or 0 }
    end
    local r = kvpGet('profile:' .. id) or {}
    return { rating = r.rating or 0, count = r.count or 0, xp = r.xp or 0, bestStreak = r.bestStreak or 0 }
end

function Storage.setProfile(id, p)
    if Storage.kind == 'oxmysql' then
        sql('update', [[
            INSERT INTO pure_delivery_profiles (identifier, rating, count, xp, best_streak) VALUES (?, ?, ?, ?, ?)
            ON DUPLICATE KEY UPDATE rating = VALUES(rating), count = VALUES(count), xp = VALUES(xp), best_streak = VALUES(best_streak)
        ]], { id, p.rating, p.count, p.xp, p.bestStreak })
        return
    end
    kvpSet('profile:' .. id, p)
end

function Storage.getPayTo(id) return kvpGet('payto:' .. id) end

function Storage.setPayTo(id, account) kvpSet('payto:' .. id, account) end

function Storage.addHistory(id, row, keep)
    if Storage.kind == 'oxmysql' then
        sql('insert', 'INSERT INTO pure_delivery_history (identifier, data) VALUES (?, ?)', { id, json.encode(row) })
        sql('update', [[
            DELETE FROM pure_delivery_history WHERE identifier = ? AND id NOT IN (
                SELECT id FROM (SELECT id FROM pure_delivery_history WHERE identifier = ? ORDER BY id DESC LIMIT ?) AS keep_rows)
        ]], { id, id, keep })
        return
    end
    local list = kvpGet('history:' .. id) or {}
    table.insert(list, 1, row)
    while #list > keep do table.remove(list) end
    kvpSet('history:' .. id, list)
end

function Storage.getHistory(id)
    if Storage.kind == 'oxmysql' then
        local rows = sql('query', 'SELECT data FROM pure_delivery_history WHERE identifier = ? ORDER BY id DESC LIMIT 50', { id }) or {}
        local out = {}
        for _, r in ipairs(rows) do
            local ok, d = pcall(json.decode, r.data)
            if ok and type(d) == 'table' then out[#out + 1] = d end
        end
        return out
    end
    return kvpGet('history:' .. id) or {}
end
