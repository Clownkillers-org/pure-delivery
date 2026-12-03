local dir = arg[1] or '.'
local whipCore = arg[2]

local SHARED = { 'config.lua', 'shared/locale.lua', 'locales/en.lua', 'locales/tr.lua', 'shared/settings.lua', 'shared/whip.lua', 'whip/settings.lua' }
local SERVER = {
    'server/rpc.lua', 'bridge/server.lua', 'whip/server.lua', 'server/storage.lua', 'server/settings.lua', 'server/market.lua',
    'whip/market.lua', 'server/bonus.lua', 'server/locations.lua', 'server/routes.lua', 'server/history.lua',
    'server/integrations.lua', 'whip/world.lua', 'server/phone.lua', 'server/main.lua', 'server/updates.lua',
}

local checks, failed = 0, 0
local function check(what, ok)
    checks = checks + 1
    if not ok then
        failed = failed + 1
        print('FAIL  ' .. what)
    end
end

local function files()
    local list = {}
    for _, f in ipairs(SHARED) do list[#list + 1] = f end
    for _, f in ipairs(SERVER) do list[#list + 1] = f end
    return list
end

local function fresh()
    local F = assert(loadfile(dir .. '/tests/fake.lua'))()
    F.players = {
        [1] = { name = 'Ann', coords = F.vec(-600.4, -929.9, 23.86), admin = true, bank = 500, cash = 100, items = {} },
        [2] = { name = 'Bob', coords = F.vec(0.0, 0.0, 0.0), bank = 10, cash = 0, items = {} },
    }
    return F
end

local rpcId = 0
local function eventCall(F, E, src, name, ...)
    rpcId = rpcId + 1
    local id = rpcId
    E.source = src
    F.fire('pure-delivery:rpc', id, name, { ... })
    for _ = 1, 400 do
        for i = #F.sent, 1, -1 do
            local e = F.sent[i]
            if e.name == 'pure-delivery:rpc:reply' and e.args[1] == id then return e.args[2] end
        end
        F.run(50)
    end
    error(name .. ': no reply')
end

local function standAt(F, src, c)
    F.players[src].coords = F.vec(c.x, c.y, c.z)
    if F.entities[9001] then F.entities[9001].coords = F.vec(c.x, c.y, c.z) end
end

local function waitOffer(F, E, src)
    for _ = 1, 300 do
        F.run(1000)
        local s = E.Delivery.session(src)
        if s and s.offer then return s.offer end
    end
end

local function shift(label, F, E, call, hand, refused)
    local s
    local far = call(2, 'clockOn', 'scooter')
    check(label .. ': sign-on far from the hub is refused', far.ok == false and far.err ~= nil)
    check(label .. ': an unknown mode is refused', not (call(1, 'clockOn', 'plane') or {}).ok)
    F.run(3000)
    local r = call(1, 'clockOn', 'scooter')
    check(label .. ': sign-on works (' .. tostring(r.err) .. ')', r.ok == true)
    s = E.Delivery.session(1)
    check(label .. ': the deposit is taken', s and s.deposit == 50)
    check(label .. ': the scooter is there', s and E.Bridge.scooter(s) ~= nil and s.netId ~= nil)
    F.run(3000)
    check(label .. ': a second sign-on is refused', call(1, 'clockOn', 'own').ok == false)

    for round = 1, 3 do
        E.Config.Market.chance = round == 2 and 1.0 or 0.0
        E.Config.Batch.chance = round == 3 and 1.0 or 0.0
        local offer = waitOffer(F, E, 1)
        check(label .. ': an offer comes', offer ~= nil)
        check(label .. ': a wrong offer id is refused', call(1, 'accept', 'nope').ok == false)
        F.run(500)
        check(label .. ': accept works', call(1, 'accept', offer.id).ok == true)
        local job = s.job
        check(label .. ': the job runs', job ~= nil)
        check(label .. ': round ' .. round .. ' is the kind asked for', (offer.kind == 'market') == (round == 2) and (#offer.orders > 1) == (round == 3))
        if offer.kind == 'market' then
            standAt(F, 1, job.orders[1].door.coords)
            F.run(1000)
            check(label .. ': a list cannot be handed over before the store', refused(job.orders[1]))
            standAt(F, 1, job.market.store.coords)
            F.run(5000)
            check(label .. ': the store visit is seen', job.visited == true)
            standAt(F, 1, job.orders[1].door.coords)
            F.run(1000)
            check(label .. ': a list cannot be handed over without its items', refused(job.orders[1]))
            for _, l in ipairs(job.market.lines) do F.players[1].items[l.name] = l.qty end
            standAt(F, 1, job.market.store.coords)
        else
            local rest = E.Config.Restaurants[job.rest]
            if not E.IsWhip then
                check(label .. ': pickup from far is refused', call(1, 'pickup').ok == false)
                F.run(500)
            end
            standAt(F, 1, rest.front)
            if E.IsWhip then check(label .. ': collect works', E.Delivery.collect(1) == true)
            else check(label .. ': pickup works', call(1, 'pickup').ok == true) end
        end
        for _, o in ipairs(job.orders) do
            standAt(F, 1, o.door.coords)
            F.run(60000)
            local before = F.players[1].bank
            hand(o)
            check(label .. ': the order is delivered', o.delivered == true)
            check(label .. ': the pay arrives', F.players[1].bank > before)
            for _, l in ipairs(job.market and job.market.lines or {}) do
                check(label .. ': the listed items are taken', F.players[1].items[l.name] == 0)
            end
        end
        check(label .. ': the job is done, round ' .. round, s.job == nil)
    end

    local state = call(1, 'state')
    check(label .. ': the state shows the work', state.onDuty == true and state.orders == s.orders and s.orders >= 3)
    F.run(2000)
    local hist = call(1, 'history')
    check(label .. ': the history has the deliveries', hist and #hist.rows == s.orders and #hist.leaders == 1 and hist.leaders[1].me == true)

    local veh = E.Bridge.scooter(s)
    F.entities[veh].coords = F.vec(-598.0, -928.0, 23.8)
    standAt(F, 1, E.Config.JobCenter.ped)
    local before = F.players[1].bank
    F.run(5000)
    check(label .. ': sign-off works', call(1, 'clockOff').ok == true)
    F.run(1000)
    check(label .. ': the deposit comes back', F.players[1].bank == before + 50)
    check(label .. ': the scooter is gone', F.entities[veh] == nil)

    F.run(5000)
    check(label .. ': own vehicle sign-on works', call(1, 'clockOn', 'own').ok == true)
    local bank = F.players[1].bank
    check(label .. ': no deposit for the own vehicle', E.Delivery.session(1).deposit == nil and bank == before + 50)
    local offer = waitOffer(F, E, 1)
    check(label .. ': decline works', call(1, 'decline', offer.id).ok == true)
    F.run(1000)
    check(label .. ': pause works', call(1, 'pause').ok == true and E.Delivery.session(1).paused == true)
    E.source = 1
    F.players[1] = nil
    F.fire('playerDropped')
    check(label .. ': a drop ends the shift', E.Delivery.session(1) == nil)
end

local function places(label, F, E, call)
    F.players[1] = { name = 'Ann', coords = F.vec(10.0, 20.0, 30.0), admin = true, bank = 500, cash = 100, items = {} }
    F.run(5000)
    check(label .. ': a player cannot edit places', call(2, 'admin', 'addRestaurant', { label = 'X' }).ok == false)
    local n = #E.Config.Restaurants
    check(label .. ': an admin adds a restaurant', call(1, 'admin', 'addRestaurant', { label = 'Test <b>Diner' }).ok == true)
    check(label .. ': its label is cleaned', E.Config.Restaurants[n + 1].label == 'Test bDiner')
    check(label .. ': a player gets no export', call(2, 'exportAll') == nil)
    F.run(3000)
    local code = call(1, 'exportAll')
    check(label .. ': export gives a code', type(code) == 'string')
    F.run(3000)
    check(label .. ': a broken code is refused', call(1, 'importAll', 'nonsense').ok == false)
    F.run(3000)
    local bad = F.encode({ pureDelivery = 1, places = { restaurants = { { id = 'x' }, 'junk', { id = 'y', label = 'Y', front = { x = 'a' } } }, doors = { 5, { id = 'd' } } } })
    check(label .. ': a code with broken rows changes nothing', call(1, 'importAll', bad).ok == true and #E.Config.Restaurants == n + 1 and #E.Doors > 10)
    F.run(3000)
    check(label .. ': its own code imports', call(1, 'importAll', code).ok == true)
end

local function noErrors(label, F)
    for _, line in ipairs(F.log) do
        if line:find('failed', 1, true) or line:find('SCRIPT ERROR', 1, true) or line:find('refused:', 1, true) then
            check(label .. ': console line: ' .. line, false)
        end
    end
end

do
    local F = fresh()
    local E = F.env(files(), dir)
    F.run(1000)
    check('standalone: found', E.Bridge.framework == 'standalone' and E.IsWhip == false)
    check('standalone: kvp storage', E.Storage.kind == 'kvp')
    E.Config.Deposit.amount = 0
    local r = eventCall(F, E, 1, 'clockOn', 'own')
    check('standalone: sign-on without money', r.ok == true)
    check('standalone: spam is refused', eventCall(F, E, 1, 'clockOn', 'own').busy == true)
    check('standalone: a huge id is refused', eventCall(F, E, 1, 'accept', ('x'):rep(500)).ok == false)
    local U = E.Updates.newer
    check('updates: compares numbers', U('v1.10.0', '1.9.9') and not U('v1.1.0', '1.1.0') and U('1.1.1', '1.1') and not U('1.0.9', '1.1.0'))
    noErrors('standalone', F)
end

do
    local F = fresh()
    F.http = function(url, cb) F.url = url cb(200, '{"tag_name":"v9.0.0"}') end
    F.states['qb-core'] = 'started'
    F.states['qb-inventory'] = 'started'
    local ITEMS = { water_bottle = { label = 'Water' }, sandwich = { label = 'Sandwich' }, tosti = { label = 'Tosti' } }
    local function player(src)
        local p = F.players[src]
        return p and {
            PlayerData = { citizenid = 'CID' .. src, money = { bank = p.bank, cash = p.cash }, charinfo = { firstname = p.name, lastname = 'T' }, job = { name = 'x', onduty = true } },
            Functions = {
                AddMoney = function(a, n) p[a] = p[a] + n return true end,
                RemoveMoney = function(a, n) if p[a] < n then return false end p[a] = p[a] - n return true end,
                GetItemsByName = function(n) return { { amount = p.items[n] or 0 } } end,
                RemoveItem = function(n, c) p.items[n] = (p.items[n] or 0) - c return true end,
                AddItem = function(n, c) p.items[n] = (p.items[n] or 0) + c return true end,
            },
        } or nil
    end
    local core = { Functions = { GetPlayer = player, HasPermission = function() return false end }, Shared = { Items = ITEMS } }
    F.exports['qb-core'] = { GetCoreObject = function() return core end }
    local E = F.env(files(), dir)
    F.run(1000)
    check('qb: found', E.Bridge.framework == 'qb' and E.Bridge.inventory == 'framework')
    check('qb: market ready', E.Market.ready and #E.Market.items == 3)
    for _, k in ipairs({ 'Food', 'Care', 'Customers', 'Ratings', 'Levels', 'Surge', 'Rush' }) do E.Config[k].enabled = true end
    for _, lv in ipairs(E.Config.Levels.levels) do lv.batch, lv.market = true, true end
    E.Config.Offers.pauseAfterMissed = 0
    local function call(src, ...) return eventCall(F, E, src, ...) end
    shift('qb', F, E, call, function(o)
        F.run(500)
        local h = call(1, 'handover', o.id)
        check('qb: handover starts (' .. tostring(h.err) .. ')', h.ok == true)
        check('qb: delivering at once is refused', call(1, 'deliver', o.id).ok == false)
        F.run(4000)
        local d = call(1, 'deliver', o.id)
        check('qb: deliver works (' .. tostring(d.err) .. ')', d.ok == true)
        F.run(500)
        check('qb: a second deliver is refused', call(1, 'deliver', o.id).ok == false)
    end, function(o) return call(1, 'handover', o.id).ok == false end)
    do
        local M = E.Market
        local lines = { { name = 'sandwich', label = 'Sandwich', qty = 2, price = 8 } }
        M.openLedger(9)
        check('qb: unknown purchases refund the listed price', M.refund(9, lines) == 16)
        M.bought(9, 'sandwich', 7, 2)
        check('qb: a purchase refunds what was paid', M.refund(9, lines) == 14)
        M.bought(9, 'sandwich', 1000000, 2)
        check('qb: an overpriced purchase is capped', M.refund(9, lines) == 24)
        M.bought(9, 'sandwich', -5, 2)
        M.bought(9, 'gun', 5, 2)
        check('qb: odd purchases are ignored', M.refund(9, lines) == 16)
        M.closeLedger(9)
    end
    places('qb', F, E, call)
    F.run(3000)
    check('qb: a player cannot change settings', call(2, 'settingsSet', 'Pay.base', 999).ok == false and E.Config.Pay.base == 20.0)
    check('qb: an admin changes a setting', call(1, 'settingsSet', 'Pay.base', 25).ok == true and E.Config.Pay.base == 25)
    check('qb: a bad value is refused', call(1, 'settingsSet', 'PayAccount', 'crypto').ok == false)
    check('qb: reset puts it back', call(1, 'settingsReset', 'Pay.base').ok == true and E.Config.Pay.base == 20.0)

    F.players[1].coords = F.vec(-600.4, -929.9, 23.86)
    F.players[1].bank = 500
    local slow = E.Bridge.removeMoney
    E.Bridge.removeMoney = function(...) E.Wait(500) return slow(...) end
    E.source = 1
    F.run(3000)
    F.fire('pure-delivery:rpc', 77001, 'clockOn', { 'scooter' })
    F.run(100)
    E.source = 1
    F.fire('playerDropped')
    F.players[1].name = nil
    F.run(3000)
    check('qb: leaving while the deposit is taken owes it back', E.Storage.takeRefund('CID1') == 50)
    local said = false
    for _, line in ipairs(F.log) do said = said or line:find('v9.0.0', 1, true) ~= nil end
    check('qb: the update check speaks', said and F.url:find('fozenistaken/pure%-delivery') ~= nil)
    noErrors('qb', F)
end

for _, version in ipairs(whipCore and { '1.6.1', '1.6.2' } or {}) do
    local F = fresh()
    F.coreVersion = version
    F.states.whip_core, F.states.oxmysql, F.states.whip_phone = 'started', 'started', 'started'
    F.resources = { whip_core = whipCore }
    local called, callbacks, holds, sql = {}, {}, {}, { kv = {}, history = {}, stats = {}, profiles = {} }
    local ready = false
    local W = setmetatable({}, { __index = function(_, name)
        return function(...)
            called[name] = (called[name] or 0) + 1
            return true
        end
    end })
    local function def(name, fn)
        W[name] = function(...)
            called[name] = (called[name] or 0) + 1
            return fn(...)
        end
    end
    def('IsReady', function() return ready end)
    def('GetCharId', function(src) return F.players[src] and src + 100 or nil end)
    def('GetPlayer', function(src) return F.players[src] and { session = 7 } or nil end)
    def('IsSessionCurrent', function(src, n) return F.players[src] ~= nil and n == 7 end)
    def('GetPlayerFullName', function(src) return F.players[src] and F.players[src].name end)
    def('IsPlayerDead', function() return false end)
    def('HasPermission', function(src) return F.players[src] and F.players[src].admin or false end)
    def('GetPlayerRole', function() return { name = 'Rookie', level = 1 } end)
    def('GetTime', function() return 12, 0 end)
    def('GetWeather', function() return 'RAIN' end)
    def('PayPlayer', function(src, n, o) F.players[src][o.method] = F.players[src][o.method] + n return { id = 1 } end)
    def('HoldMoney', function(src, n, o) F.players[src][o.method] = F.players[src][o.method] - n holds[5] = { src, n, o.method } return 5 end)
    def('SettleMoneyHold', function(id, spent)
        local h = holds[id]
        if not h then return false, 'gone' end
        holds[id] = nil
        F.players[h[1]][h[3]] = F.players[h[1]][h[3]] + h[2] - spent
        return { spent = spent, refunded = h[2] - spent }
    end)
    def('SpawnTempVehicle', function(_, at) F.entities[9001] = { coords = at, health = 1000.0 } return 33 end)
    def('GetVehicle', function() return F.entities[9001] and { spawned = true, entity = 9001, netId = 9001 } or nil end)
    def('DeleteVehicle', function() F.entities[9001] = nil return true end)
    def('IsPlayerClockedOn', function() return false end)
    def('GetShops', function()
        return { { key = 'pure-247_a', name = 'Store A', mode = 'npc', x = 25.0, y = -1347.0, z = 29.5, catalog = { water = 5, bread = { price = 6 }, gun = 9000 } } }
    end)
    def('GetItemDef', function(n) return { name = n:upper() } end)
    def('GetItemCount', function(src, n) return F.players[src].items[n] or 0 end)
    def('RemoveItem', function(src, n, c, meta)
        F.meta = { meta }
        F.players[src].items[n] = F.players[src].items[n] - c
        return true
    end)
    def('SpawnNpc', function() return 1, 2 end)
    def('AddPoint', function() return (called.AddPoint or 0) end)
    def('GetHeldPropsTag', function() return nil end)
    def('Progress', function() return true end)
    def('SecureCallback', function(name, schema, fn) callbacks[name] = { schema = schema, fn = fn } return true end)
    def('__RegisterSettings', function(page) F.page = page return true end)
    def('__OnSettingChanged', function(key, fn) F.onSetting = F.onSetting or {} F.onSetting[key] = fn return true end)
    def('__GetSetting', function(key) if key == 'Pay.base' then return 33 end end)
    F.exports.whip_core = W
    F.exports.whip_phone = { Push = function() return true end, Notify = function() F.phoned = true return true end }
    local function dispatch(query, p)
        F.badSql = F.badSql or (query:find('identifier', 1, true) and query)
        if query:find('INSERT INTO pure_delivery_history', 1, true) then table.insert(sql.history, 1, { data = p[2] }) return 1 end
        if query:find('SELECT data FROM pure_delivery_history', 1, true) then return sql.history end
        if query:find('INSERT INTO pure_delivery_kv', 1, true) then sql.kv[p[1]] = p[2] return 1 end
        if query:find('SELECT data FROM pure_delivery_kv', 1, true) then return sql.kv[p[1]] and { { data = sql.kv[p[1]] } } or {} end
        if query:find('INSERT INTO pure_delivery_locations', 1, true) then sql.loc = p[1] return 1 end
        if query:find('SELECT data FROM pure_delivery_locations', 1, true) then return sql.loc and { { data = sql.loc } } or {} end
        return {}
    end
    F.exports.oxmysql = {}
    for _, m in ipairs({ 'query', 'update', 'insert' }) do
        F.exports.oxmysql[m] = function(query, params, cb) cb(dispatch(query, params)) end
    end
    local E = F.env(files(), dir)
    check('whip: the runtime loader found it', E.IsWhip == true and E.Whip ~= nil)
    check('whip: nothing is declared before whip_core is ready', called.EnsureJob == nil)
    ready = true
    F.fire('whip_core:onReady', { reason = 'resourceStarted', resources = { 'someone-else' } })
    check('whip: another resource starting is not us', called.EnsureJob == nil)
    F.fire('whip_core:onReady', { reason = 'resourceStarted', resources = { 'pure-delivery' } })
    F.run(1000)
    check('whip: declared once ready', called.EnsureJob == 1 and called.EnsureTable == 5 and called.SpawnNpc == 6)
    check('whip: the settings page is declared', F.page and F.page.label == 'Pure Delivery')
    local pageKeys, missing = 0, {}
    for _, g in ipairs(F.page.groups) do
        for _, e in ipairs(g.settings) do
            pageKeys = pageKeys + 1
            if e.default == nil then missing[#missing + 1] = e.key end
        end
    end
    check('whip: every settings row has a value in config.lua: ' .. table.concat(missing, ', '), #missing == 0 and pageKeys > 100)
    check('whip: a saved setting reaches Config', E.Config.Pay.base == 33)
    F.onSetting['Pay.base'](21, 33, 'Pay.base')
    check('whip: a live setting reaches Config', E.Config.Pay.base == 21)
    check('whip: Config.OnWhip is applied', E.Config.Food.thermalItem == 'pure-delivery_thermal_bag' and E.Config.PlayerRestaurants.requireOnDuty == true)
    check('whip: market from WHIP shops, dear items out', E.Market.ready and #E.Market.items == 2)
    check('whip: no own net event', F.handlers['pure-delivery:rpc'] == nil)
    check('whip: no panel settings callbacks', callbacks['pure-delivery:settingsSet'] == nil and callbacks['pure-delivery:handover'] == nil)
    check('whip: the phone callbacks are there', callbacks['pure-delivery:phone:accept'] ~= nil)
    for name, cb in pairs(callbacks) do check('whip: ' .. name .. ' has a rate limit', type(cb.schema.rateLimit) == 'number') end

    local function call(src, name, ...)
        local cb = callbacks['pure-delivery:' .. name]
        for i, p in ipairs(cb.schema.params or {}) do
            if p[2] == 'enum' then
                local hit = false
                for _, v in ipairs(p[3]) do hit = hit or v == (select(i, ...)) end
                if not hit then return { ok = false } end
            end
        end
        local args, out, done = { ... }, nil, false
        E.CreateThread(function()
            out = cb.fn(src, { charId = src + 100, session = 7 }, table.unpack(args))
            done = true
        end)
        for _ = 1, 200 do
            if done then return out end
            F.run(50)
        end
        error(name .. ': no answer')
    end
    shift('whip', F, E, call, function(o)
        check('whip: hand over works', E.Delivery.hand(1, o.id) == true)
        F.run(1000)
    end, function(o)
        local ok, why = E.Delivery.hand(1, o.id)
        return not ok and type(why) == 'string'
    end)
    places('whip', F, E, call)
    check('whip: the skipped metadata fits whip_core ' .. version, (F.meta[1] == false) == (version == '1.6.2'))
    check('whip: offers reach the phone', F.phoned == true)
    check('whip: activity is logged', (called.LogActivity or 0) > 3)
    check('whip: no query names the other frameworks\' column', not F.badSql)

    F.players[1].coords = F.vec(E.Config.JobCenter.ped.x, E.Config.JobCenter.ped.y, E.Config.JobCenter.ped.z)
    F.run(3000)
    check('whip: sign-on before the restart', call(1, 'clockOn', 'scooter').ok == true)
    F.states.whip_core = 'stopped'
    F.fire('onResourceStop', 'whip_core')
    F.run(1000)
    check('whip: whip_core stopping ends the shifts', E.Delivery.session(1) == nil)
    local jobs, npcs = called.EnsureJob, called.SpawnNpc
    F.states.whip_core = 'started'
    F.fire('whip_core:onReady', { reason = 'coreStarted' })
    F.run(1000)
    check('whip: whip_core restarting declares everything again', called.EnsureJob == jobs + 1 and called.SpawnNpc > npcs)
    noErrors('whip', F)
end

print(('%d checks, %d failed'):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
