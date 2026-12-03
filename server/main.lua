-- pure-delivery server. Couriers sign on at the job center. While on duty and free, the server sends order offers at
-- random moments: a random restaurant (never the previous order's, nor the offer just passed on), one order or a batch
-- of 2-3 for different doors, with the distance and the estimated pay. Accept = the restaurant is marked; its clerk
-- hands the bag over at once; every door is then marked and each order is paid on its own at its door. Some offers are
-- market orders: a shopping list from a store, refunded at the door.
--
-- The server is the only authority: the shift, the lent scooter (spawned here), the offer, the job, the doors, every
-- timer, the route lengths and the pay. Clients only report "I am here, I pressed X"; every report is rate-limited and
-- checked against the server-side ped position and the order's state.

local P = Config.Pay
local OF = Config.Offers
local BA = Config.Batch
local MK = Config.Market
local RESOURCE = GetCurrentResourceName()

local sessions = {} -- [src] = session
local lastAct = {}  -- [src] = GetGameTimer() of the last action
local seq = 0

-- Helpers --------------------------------------------------------------------------------------------------

local function notify(src, msg, ntype)
    TriggerClientEvent('pure-delivery:client:notify', src, msg, ntype or 'inform')
end

local function debug(...)
    if Config.Debug then print('[pure-delivery]', ...) end
end

local function hook(name, ...)
    local fn = Config.Hooks and Config.Hooks[name]
    if type(fn) ~= 'function' then return end
    local ok, err = pcall(fn, ...)
    if not ok then print(('^1[pure-delivery] hook %s failed: %s^7'):format(name, tostring(err))) end
end

local function who(src) return ('%s (%s)'):format(GetPlayerName(src) or '?', src) end

local function rateOk(src)
    local now = GetGameTimer()
    if lastAct[src] and now - lastAct[src] < 250 then return false end
    lastAct[src] = now
    return true
end

local function nextId(prefix)
    seq = seq + 1
    return ('%s%d-%d'):format(prefix, os.time(), seq)
end

local function between(range)
    return math.random(range[1], math.max(range[1], range[2]))
end

-- 2D distance with a loose height check
local function within(coords, point, radius)
    local dx, dy = coords.x - point.x, coords.y - point.y
    return dx * dx + dy * dy <= radius * radius and math.abs(coords.z - point.z) < 4.0
end

local function pedCoords(src)
    local ped = GetPlayerPed(src)
    return ped ~= 0 and GetEntityCoords(ped) or nil
end

local function pedNear(src, point, radius)
    local c = pedCoords(src)
    return c ~= nil and within(c, point, radius)
end

local function routeDistance(a, b, key) return Routes.distance(a, b, key) end

local function nearestRestaurant(coords, radius)
    for i, r in ipairs(Config.Restaurants) do
        if not r.removed and #(coords.xy - r.front.xy) <= radius then return i end
    end
end

local function vehExists(s) return s.veh and s.veh ~= 0 and DoesEntityExist(s.veh) end
local function vehUsable(s) return vehExists(s) and GetVehicleEngineHealth(s.veh) > 0.0 end

local function vehHealth(s)
    if not vehExists(s) then return 0.0 end
    return (GetVehicleBodyHealth(s.veh) + math.max(0.0, GetVehicleEngineHealth(s.veh))) / 2.0
end

-- mult: market orders pay x payMult, and their min / max move with it
local function clampPay(value, mult)
    mult = mult or 1.0
    return math.floor(math.max(P.min * mult, math.min(P.max * mult, value * mult)) + 0.5)
end

local function isMarket(x) return x ~= nil and x.kind == 'market' end

local function placeLabel(x)
    if isMarket(x) then return x.market.store.label end
    local r = Config.Restaurants[x.rest]
    return r and r.label or '?'
end

-- market order: the store visit is seen here only, from the server-side ped position
local function checkVisit(src, job)
    if job.visited then return true end
    if pedNear(src, job.market.store.coords, MK.visitRadius or 12.0) then job.visited = true end
    return job.visited == true
end

-- Deposit refunds: an online player is paid at once; one who left gets it on their next load.
local function refundDeposit(src, id, online)
    local dep = Config.Deposit
    if online and Bridge.addMoney(src, dep.account, dep.amount, 'pure-delivery deposit refund') then return true end
    if id then Storage.addRefund(id, dep.amount) end
    return false
end

local function payPendingRefund(src)
    local id = Bridge.identifier(src)
    if not id then return end
    local amount = Storage.takeRefund(id)
    if amount <= 0 then return end
    if Bridge.addMoney(src, Config.Deposit.account, amount, 'pure-delivery deposit refund') then
        notify(src, L('refund', amount), 'success')
    else
        Storage.addRefund(id, amount)
    end
end

-- Scooter --------------------------------------------------------------------------------------------------

local function spotClear(spot)
    for _, veh in ipairs(GetAllVehicles()) do
        local c = GetEntityCoords(veh)
        if (c.x - spot.x) ^ 2 + (c.y - spot.y) ^ 2 < 4.0 then return false end
    end
    return true
end

local function spawnScooter(src, s, spot)
    if not spotClear(spot) then
        local rad = math.rad(spot.w)
        spot = vec4(spot.x - math.sin(rad) * 2.5, spot.y + math.cos(rad) * 2.5, spot.z, spot.w)
        if not spotClear(spot) then return false end
    end
    local V = Config.Vehicle
    local model = History.perks(s).vehicle
    if not model or model == '' then model = V.model end
    local veh = CreateVehicleServerSetter(joaat(model), V.type or 'bike', spot.x, spot.y, spot.z, spot.w)
    local deadline = GetGameTimer() + 3000
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and GetGameTimer() < deadline do Wait(50) end
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        print(('^1[pure-delivery] scooter spawn failed for %s (model %s)^7'):format(who(src), V.model))
        return false
    end
    local prefix = (V.platePrefix or 'PD'):sub(1, 4)
    local plate = ('%s%0' .. (8 - #prefix) .. 'd'):format(prefix, math.random(0, 10 ^ (8 - #prefix) - 1))
    SetEntityRoutingBucket(veh, GetPlayerRoutingBucket(src))
    SetVehicleNumberPlateText(veh, plate)
    local state = Entity(veh).state
    state:set('fuel', V.fuel or 100.0, true)
    state:set('pureDelivery', src, true)
    s.veh, s.netId, s.plate = veh, NetworkGetNetworkIdFromEntity(veh), plate
    if not Bridge.giveKeys(src, veh, plate) then
        DeleteEntity(veh)
        s.veh, s.netId, s.plate = nil, nil, nil
        return false
    end
    return true
end

local function despawnScooter(s, src)
    if vehExists(s) then
        if src and GetPlayerName(src) then Bridge.removeKeys(src, s.veh, s.plate) end
        DeleteEntity(s.veh)
    end
    s.veh, s.netId, s.plate = nil, nil, nil
end

local function scooterReturned(s)
    if not vehExists(s) then return false end
    local c = GetEntityCoords(s.veh)
    local r = Config.Deposit.returnRadius
    return #(c.xy - Config.JobCenter.ped.xy) <= r or nearestRestaurant(c, r) ~= nil
end

-- Orders ---------------------------------------------------------------------------------------------------

-- the last job's restaurant, store and doors are remembered; the next offer skips them
local function remember(s, job)
    s.lastRest = job.rest
    s.lastStore = isMarket(job) and job.market.store.key or nil
    s.lastDoors = {}
    for _, o in ipairs(job.orders) do s.lastDoors[o.door.id] = true end
end

local function pickRestaurant(s)
    local function candidates(skipA, skipB)
        local list = {}
        for i, r in ipairs(Config.Restaurants) do
            if not r.removed and i ~= skipA and i ~= skipB then list[#list + 1] = i end
        end
        return list
    end
    local list = candidates(s.lastRest, s.lastOfferRest)
    if #list == 0 then list = candidates(s.lastRest, nil) end
    if #list == 0 then list = candidates(nil, nil) end
    if #list == 0 then return nil end
    return list[math.random(#list)]
end

-- a few dishes from the restaurant's menu for one order ('2x Fries, Cola'), nil without a menu
local function pickItems(rest)
    local menu = rest and rest.menu
    if type(menu) ~= 'table' or #menu == 0 then return nil end
    local parts, used = {}, {}
    for _ = 1, math.random(1, math.min(3, #menu)) do
        local item = menu[math.random(#menu)]
        if not used[item] then
            used[item] = true
            local qty = math.random(1, 3) == 1 and 2 or 1
            parts[#parts + 1] = qty > 1 and ('%dx %s'):format(qty, item) or item
        end
    end
    return table.concat(parts, ', ')
end

-- from = where the order is collected, fromKey = its route key ('r:<id>' or 's:<store key>'). Aims at a random length
-- in the range and keeps the door whose route comes closest to it, so short and long trips both turn up. Each order
-- carries its pay multiplier (restaurant x rush x surge; market orders add Config.Market.payMult) and its labels.
local function buildOrder(from, used, fromKey, mult)
    if #Doors == 0 then return nil end
    local lo, hi = Config.DoorRouteM[1], Config.DoorRouteM[2]
    local target = lo + math.random() * (hi - lo)
    local best, meters, miss
    for _ = 1, math.min(40, #Doors * 2) do
        local d = Doors[math.random(#Doors)]
        if not used[d.id] then
            local m = routeDistance(from, d.coords, fromKey and (fromKey .. '>' .. d.id))
            local score = math.abs(m - target) + ((m < lo or m > hi) and 100000 or 0)
            if not miss or score < miss then best, meters, miss = d, m, score end
        end
    end
    if not best then return nil end
    used[best.id] = true
    local surge, zone = Bonus.surgeAt(best.coords)
    local mood
    local CU = Config.Customers
    if CU and CU.enabled then
        local roll = math.random()
        if roll < (CU.away or 0) then mood = 'away'
        elseif roll < (CU.away or 0) + (CU.generous or 0) then mood = 'generous'
        elseif roll < (CU.away or 0) + (CU.generous or 0) + (CU.rude or 0) then mood = 'rude' end
    end
    return {
        id = nextId('o'),
        door = { id = best.id, label = best.label, coords = best.coords },
        meters = math.floor(meters),
        base = P.base + meters / 1000.0 * P.perKm,
        tip = math.random(P.tip[1], math.max(P.tip[1], P.tip[2])),
        mult = math.min(3.0, (mult or 1.0) * (1.0 + surge)), -- every multiplier together, capped
        surge = zone,
        mood = mood,
    }
end

-- nearest-neighbour stop order; returns the ride length through every door
local function orderStops(from, orders, fromKey)
    local left, sorted, total = {}, {}, 0.0
    for i, o in ipairs(orders) do left[i] = o end
    while #left > 0 do
        local bestK, bestM
        for k, o in ipairs(left) do
            local m = routeDistance(from, o.door.coords, fromKey and (fromKey .. '>' .. o.door.id))
            if not bestM or m < bestM then bestK, bestM = k, m end
        end
        local o = table.remove(left, bestK)
        sorted[#sorted + 1] = o
        total = total + bestM
        from, fromKey = o.door.coords, nil -- door to door: no measured key
    end
    return sorted, total
end

local function usedDoors(s)
    local used = {}
    for id in pairs(s.lastDoors or {}) do used[id] = true end
    return used
end

local function pickStore(s)
    local function candidates(skipA, skipB)
        local list = {}
        for _, st in ipairs(Market.stores) do
            if st.key ~= skipA and st.key ~= skipB then list[#list + 1] = st end
        end
        return list
    end
    local list = candidates(s.lastStore, s.lastOfferStore)
    if #list == 0 then list = candidates(s.lastStore, nil) end
    if #list == 0 then list = candidates(nil, nil) end
    if #list == 0 then return nil end
    return list[math.random(#list)]
end

local function buildList()
    local pool = {}
    for i, it in ipairs(Market.items) do pool[i] = it end
    for i = #pool, 2, -1 do
        local j = math.random(i)
        pool[i], pool[j] = pool[j], pool[i]
    end
    local lines, estimate = {}, 0
    for i = 1, math.min(between(MK.lines), #pool) do
        local it = pool[i]
        local qty = between(MK.qty)
        lines[i] = { name = it.name, label = it.label, qty = qty, price = it.price }
        estimate = estimate + qty * it.price
    end
    return lines, estimate
end

local function buildMarketOffer(src, s)
    local store = pickStore(s)
    if not store then return nil end
    local rush, rushLabel = Bonus.rush()
    rush = rush * (s.premium and (1 + (Config.Ratings.premiumBonus or 0)) or 1.0) * (1 + History.perks(s).payBonus)
    local o = buildOrder(store.coords, usedDoors(s), 's:' .. store.key, rush * (MK.payMult or 1.0))
    if not o then return nil end
    local lines, estimate = buildList()
    if #lines == 0 then return nil end
    o.batchBonus = 0.0
    o.payMin = clampPay(o.base, o.mult)
    o.payMax = clampPay((o.base + P.tip[2]) * (1 + P.bonusCap), o.mult)
    local c = pedCoords(src)
    return {
        id = nextId('m'),
        kind = 'market',
        market = { store = store, lines = lines, estimate = estimate },
        orders = { o },
        rush = rushLabel,
        premium = s.premium or nil,
        rideM = o.meters,
        pickupM = c and math.floor(routeDistance(c, store.coords)) or 0,
        parS = math.floor(o.meters / Config.ParSpeedMs + Config.ParBufferS),
        payMin = o.payMin,
        payMax = o.payMax,
        expiresAt = os.time() + OF.timeoutS,
    }
end

local function buildOffer(src, s)
    local perks = History.perks(s)
    -- posted player orders go first, so no market roll while one waits
    if MK.enabled and Market.ready and perks.market and #PlayerOrders.queue == 0 and math.random() < MK.chance then
        local f = buildMarketOffer(src, s)
        if f then return f end
    end

    local posted = PlayerOrders.take()
    local restIdx = posted and posted.rest or pickRestaurant(s)
    if not restIdx then return nil end
    local rest = Config.Restaurants[restIdx]

    local count = 1
    if not posted and BA.enabled and perks.batch and BA.max >= 2 and math.random() < BA.chance then count = math.random(2, BA.max) end
    local used = usedDoors(s)
    local rush, rushLabel = Bonus.rush()
    rush = rush * (s.premium and (1 + (Config.Ratings.premiumBonus or 0)) or 1.0) * (1 + History.perks(s).payBonus)
    local orders = {}
    for _ = 1, count do
        local o = buildOrder(rest.front, used, 'r:' .. rest.id, rush * (tonumber(rest.payMult) or 1.0))
        if o then
            o.items = posted and posted.items or pickItems(rest)
            orders[#orders + 1] = o
        end
    end
    if #orders == 0 then
        PlayerOrders.requeue(posted)
        return nil
    end

    local rideM
    orders, rideM = orderStops(rest.front, orders, 'r:' .. rest.id)
    local batch = #orders > 1
    local payMin, payMax = 0, 0
    for _, o in ipairs(orders) do
        o.batchBonus = batch and BA.bonus or 0.0
        o.payMin = clampPay(o.base * (1 + o.batchBonus), o.mult)
        o.payMax = clampPay((o.base + P.tip[2]) * (1 + P.bonusCap), o.mult)
        payMin, payMax = payMin + o.payMin, payMax + o.payMax
    end

    local c = pedCoords(src)
    return {
        id = nextId('f'),
        rest = restIdx,
        orders = orders,
        rush = rushLabel,
        premium = s.premium or nil,
        posted = posted,
        rideM = math.floor(rideM),
        pickupM = c and math.floor(routeDistance(c, rest.front)) or 0,
        parS = math.floor(rideM / Config.ParSpeedMs + Config.ParBufferS * #orders),
        payMin = payMin,
        payMax = payMax,
        expiresAt = os.time() + OF.timeoutS,
    }
end

-- Public state ---------------------------------------------------------------------------------------------

local function publicMarket(x)
    if not isMarket(x) then return nil end
    local m = x.market
    local lines = {}
    for i, l in ipairs(m.lines) do lines[i] = { name = l.name, label = l.label, qty = l.qty, price = l.price } end
    return { store = m.store.label, coords = m.store.coords, lines = lines, estimate = m.estimate }
end

local function publicOffer(f)
    if not f then return nil end
    local orders = {}
    for i, o in ipairs(f.orders) do
        orders[i] = {
            id = o.id, label = o.door.label, at = o.door.coords.xy, meters = o.meters, payMin = o.payMin, payMax = o.payMax,
            items = o.items, surge = o.surge,
        }
    end
    return {
        id = f.id, rest = f.rest, kind = f.kind, market = publicMarket(f), orders = orders, rideM = f.rideM, rush = f.rush,
        premium = f.premium,
        pickupM = f.pickupM, parS = f.parS,
        payMin = f.payMin, payMax = f.payMax, left = math.max(0, f.expiresAt - os.time()), window = OF.timeoutS,
    }
end

local function publicJob(job)
    if not job then return nil end
    local now = os.time()
    local orders = {}
    -- a market order's door is known from the start (the courier may go there once the list is complete)
    local doorsOpen = job.phase == 'deliver' or isMarket(job)
    for i, o in ipairs(job.orders) do
        orders[i] = {
            id = o.id, label = o.door.label, at = o.door.coords.xy, meters = o.meters, payMin = o.payMin, payMax = o.payMax,
            items = o.items, delivered = o.delivered or nil, away = o.mood == 'away' or nil,
            door = (doorsOpen and not o.delivered) and o.door.coords or nil,
        }
    end
    return {
        id = job.id, rest = job.rest, kind = job.kind, market = publicMarket(job), visited = job.visited or nil,
        phase = job.phase, orders = orders, parS = job.parS,
        elapsed = job.pickedAt and (now - job.pickedAt) or nil,
        warmS = job.warmS,
        timeLeft = math.max(0, job.acceptedAt + job.timeoutS - now),
    }
end

local function buildState(src, stats)
    local s = sessions[src]
    local state = { onDuty = s ~= nil, deposit = Config.Deposit.amount }
    if stats then state.deliveries, state.today, state.total = stats.deliveries, stats.today, stats.earned end
    if s then
        state.mode = s.mode
        state.netId = s.netId
        state.streak = s.streak
        state.earned = s.earned
        state.orders = s.orders
        state.paused = s.paused or nil
        state.deliveries = s.deliveries + s.orders
        state.job = publicJob(s.job)
        state.offer = publicOffer(s.offer)
        state.surge = Bonus.surgeLabels()
        state.rating = s.rating
        if Config.Levels and Config.Levels.enabled then
            local _, lv = History.level(s.xp or 0)
            state.level = lv and lv.label or nil
        end
    end
    return state
end

local function push(src)
    if sessions[src] then TriggerClientEvent('pure-delivery:client:state', src, buildState(src)) end
end

local function scheduleNext(s, extraS)
    s.nextOfferAt = os.time() + between(OF.intervalS) + (extraS or 0)
end

-- Offers ---------------------------------------------------------------------------------------------------

local function sendOffer(src, s)
    local f = buildOffer(src, s)
    if not f then
        scheduleNext(s)
        return
    end
    s.offer = f
    push(src)
    hook('onOffer', src, publicOffer(f))
    PhoneNotify(src, isMarket(f) and L('ph_title_market') or L('ph_title'), L('ph_body', placeLabel(f), f.payMin, f.payMax))
    debug(('%s offer %s: %s, %d order(s), $%d-%d'):format(who(src), f.id, placeLabel(f), #f.orders, f.payMin, f.payMax))
end

local function dropOffer(src, s, why)
    local f = s.offer
    if not f then return end
    s.offer = nil
    PlayerOrders.requeue(f.posted)
    s.lastOfferRest = f.rest
    s.lastOfferStore = isMarket(f) and f.market.store.key or nil
    if why == 'timeout' then
        s.missed = (s.missed or 0) + 1
        if OF.pauseAfterMissed > 0 and s.missed >= OF.pauseAfterMissed then
            s.paused, s.missed = true, 0
            notify(src, L('offers_paused', OF.pauseAfterMissed, Config.Commands.panel), 'error')
        else
            notify(src, L('offer_missed'))
        end
        scheduleNext(s, OF.declineCooldownS)
    elseif why == 'decline' then
        s.missed = 0
        notify(src, L('offer_declined'))
        scheduleNext(s, OF.declineCooldownS)
    end
end

-- Shift ----------------------------------------------------------------------------------------------------

local function endShift(src, reason)
    local s = sessions[src]
    if not s then return end
    sessions[src] = nil
    Market.closeLedger(src)

    local refund = false
    if s.depositPaid then
        refund = reason == 'restart' or s.spawning
            or (reason ~= 'abandon' and vehUsable(s) and vehHealth(s) >= Config.Deposit.refundMinHealth and scooterReturned(s))
    end
    local online = reason ~= 'drop' and GetPlayerName(src) ~= nil
    despawnScooter(s, online and src or nil)
    if refund then refundDeposit(src, s.id, online) end

    if online then
        TriggerClientEvent('pure-delivery:client:ended', src)
        if Config.Summary and Config.Summary.enabled and s.orders > 0 then
            TriggerClientEvent('pure-delivery:client:summary', src, {
                orders = s.orders, earned = s.earned, tips = s.tips or 0, best = s.best or 0,
                minutes = math.floor((os.time() - (s.startedAt or os.time())) / 60 + 0.5),
                stars = (s.starCount or 0) > 0 and math.floor(s.starSum / s.starCount * 10 + 0.5) / 10 or nil,
            })
        end
        if reason == 'abandon' then
            notify(src, L('abandon_end'), 'error')
        else
            notify(src, L('clocked_off', s.orders, s.earned), 'success')
            if s.depositPaid then
                notify(src, refund and L('refund', Config.Deposit.amount) or L('no_refund'), refund and 'success' or 'error')
            end
        end
    end
    hook('onShiftEnd', src, { reason = reason, orders = s.orders, earned = s.earned, identifier = s.id })
    if s.job and s.job.posted and not s.job.posted.paid then PlayerOrders.requeue(s.job.posted) end
    if s.offer and s.offer.posted then PlayerOrders.requeue(s.offer.posted) end
    Discord.log('shifts', ('%s signed off (%s): %d orders, $%d'):format(who(src), reason, s.orders, s.earned))
    debug(('%s shift ended (%s): %d orders, $%d'):format(who(src), reason, s.orders, s.earned))
end

RPC.register('state', function(src)
    local id = Bridge.identifier(src)
    if not id then return nil end
    return buildState(src, Storage.getStats(id))
end)

RPC.register('clockOn', function(src, mode)
    if not rateOk(src) then return { ok = false } end
    if sessions[src] then return { ok = false, err = L('already_on') } end
    if mode ~= 'scooter' and mode ~= 'own' then return { ok = false } end
    local id = Bridge.identifier(src)
    if not id then return { ok = false } end
    local allowed, why = Bridge.canWork(src)
    if not allowed then return { ok = false, err = why } end
    if not pedNear(src, Config.JobCenter.ped, Config.JobCenter.radius) then return { ok = false, err = L('too_far_center') } end

    -- the session exists before anything yields, so a second sign-on can't take a second deposit
    local s = { id = id, mode = mode, streak = 0, earned = 0, orders = 0, deliveries = 0, awayS = 0, missed = 0, spawning = true }
    sessions[src] = s

    local dep = Config.Deposit
    if mode == 'scooter' and dep.amount > 0 and Bridge.hasMoney() then
        if Bridge.getMoney(src, dep.account) < dep.amount
            or not Bridge.removeMoney(src, dep.account, dep.amount, 'pure-delivery deposit') then
            if sessions[src] == s then sessions[src] = nil end
            return { ok = false, err = L('no_money', dep.amount, dep.account) }
        end
        s.depositPaid = true
    end

    s.deliveries = Storage.getStats(id).deliveries
    local prof = Storage.getProfile(id)
    s.xp, s.startedAt, s.tips, s.starSum, s.starCount, s.best = prof.xp, os.time(), 0, 0, 0, 0
    if Config.Ratings and Config.Ratings.enabled and prof.count > 0 then
        s.rating, s.premium = prof.rating, prof.rating >= (Config.Ratings.premiumAt or 5)
    end

    if mode == 'scooter' then
        local spawned = false
        if sessions[src] == s then spawned = spawnScooter(src, s, Config.JobCenter.scooter) end
        s.spawning = false
        if sessions[src] ~= s then
            despawnScooter(s)
            return { ok = false }
        end
        if not spawned then
            sessions[src] = nil
            if s.depositPaid then refundDeposit(src, id, true) end
            return { ok = false, err = L('scooter_failed') }
        end
        notify(src, s.depositPaid and L('clocked_on_scooter', dep.amount) or L('clocked_on_scooter_free'), 'success')
    else
        s.spawning = false
        if sessions[src] ~= s then return { ok = false } end
        notify(src, L('clocked_on_own'), 'success')
    end
    s.nextOfferAt = os.time() + between(OF.firstS)
    hook('onShiftStart', src, mode)
    Discord.log('shifts', ('%s signed on (%s)'):format(who(src), mode))
    return { ok = true, state = buildState(src, Storage.getStats(id)) }
end)

RPC.register('clockOff', function(src)
    local s = sessions[src]
    if not s then return { ok = false, err = L('not_on') } end
    if s.job then remember(s, s.job) end
    endShift(src, 'manual')
    return { ok = true }
end)

-- Offer actions --------------------------------------------------------------------------------------------

RPC.register('accept', function(src, offerId)
    local s = sessions[src]
    if not s or not rateOk(src) then return { ok = false } end
    if s.job then return { ok = false, err = L('order_busy') } end
    local f = s.offer
    -- a 2 s grace for the key press travelling while the timer ran out
    if not f or f.id ~= offerId or os.time() > f.expiresAt + 2 then return { ok = false, err = L('order_unknown') } end
    s.offer, s.missed, s.lastOfferRest, s.lastOfferStore = nil, 0, nil, nil
    local now = os.time()
    if isMarket(f) then
        s.job = {
            id = f.id, kind = 'market', market = f.market, orders = f.orders, parS = f.parS, phase = 'shop',
            acceptedAt = now, timeoutS = Config.OrderTimeoutS + (MK.extraTimeoutS or 0),
        }
        Market.openLedger(src)
        notify(src, L('order_taken_market', placeLabel(f)), 'success')
        return { ok = true, state = buildState(src) }
    end
    if f.posted then PlayerOrders.accepted(f.posted) end
    s.job = {
        id = f.id, rest = f.rest, orders = f.orders, parS = f.parS, phase = 'pickup', posted = f.posted,
        acceptedAt = now, timeoutS = Config.OrderTimeoutS + BA.extraTimeoutS * (#f.orders - 1),
    }
    if #f.orders > 1 then
        notify(src, L('order_taken_batch', #f.orders, placeLabel(f)), 'success')
    else
        notify(src, L('order_taken', placeLabel(f)), 'success')
    end
    return { ok = true, state = buildState(src) }
end)

RPC.register('decline', function(src, offerId)
    local s = sessions[src]
    if not s or not s.offer or s.offer.id ~= offerId or not rateOk(src) then return { ok = false } end
    dropOffer(src, s, 'decline')
    return { ok = true, state = buildState(src) }
end)

RPC.register('pause', function(src)
    local s = sessions[src]
    if not s or not rateOk(src) then return { ok = false } end
    if s.paused then
        s.paused, s.missed = nil, 0
        s.nextOfferAt = os.time() + between(OF.firstS)
        notify(src, L('offers_resumed'), 'success')
    else
        s.paused = true
        dropOffer(src, s, 'pause')
        notify(src, L('offers_paused_manual'))
    end
    return { ok = true, state = buildState(src) }
end)

-- Job actions ----------------------------------------------------------------------------------------------

RPC.register('abandon', function(src)
    local s = sessions[src]
    if not s or not s.job or not rateOk(src) then return { ok = false } end
    local job = s.job
    s.job, s.streak = nil, 0
    remember(s, job)
    PlayerOrders.requeue(job.posted)
    Market.closeLedger(src)
    scheduleNext(s, OF.declineCooldownS)
    notify(src, isMarket(job) and L('market_abandoned') or L('order_abandoned'), 'error')
    return { ok = true, state = buildState(src) }
end)

RPC.register('marketReady', function(src)
    local s = sessions[src]
    local job = s and s.job
    if not isMarket(job) or job.phase ~= 'shop' or not rateOk(src) then return { ok = false } end
    if not checkVisit(src, job) then return { ok = false } end
    if #Market.missing(src, job.market.lines) > 0 then return { ok = false } end
    job.phase, job.pickedAt = 'deliver', os.time()
    notify(src, L('market_ready'), 'success')
    return { ok = true, state = buildState(src) }
end)

-- the shopping list's counts for clients whose inventory can't be read client side (display only)
local countsAt = {}
RPC.register('marketCounts', function(src)
    local s = sessions[src]
    local job = s and s.job
    if not isMarket(job) then return nil end
    local now = GetGameTimer()
    if countsAt[src] and now - countsAt[src] < 2000 then return nil end
    countsAt[src] = now
    local out = {}
    for _, l in ipairs(job.market.lines) do out[l.name] = Bridge.itemCount(src, l.name) end
    return out
end)

RPC.register('pickup', function(src)
    local s = sessions[src]
    local job = s and s.job
    if not job or job.phase ~= 'pickup' or not rateOk(src) then return { ok = false } end
    local rest = Config.Restaurants[job.rest]
    if not rest or not pedNear(src, rest.front, Config.FrontRadius) then
        return { ok = false, err = L('wrong_restaurant', rest and rest.label or '?') }
    end
    job.phase, job.pickedAt = 'deliver', os.time()
    local F = Config.Food
    if F and F.enabled then
        local thermal = F.dutyBagKeepsWarm and Config.DutyBag and Config.DutyBag.enabled
        if not thermal and F.thermalItem and F.thermalItem ~= '' then thermal = Bridge.itemCount(src, F.thermalItem) > 0 end
        job.warmS = (F.warmS or 480) + (thermal and (F.thermalExtraS or 0) or 0)
    end
    if #job.orders > 1 then
        notify(src, L('picked_batch', #job.orders), 'success')
    else
        notify(src, L('picked'), 'success')
    end
    return { ok = true, state = buildState(src) }
end)

-- how close to the door counts: farther from the driver's seat with kerbside hand-off on
local function doorReach(src)
    local CU = Config.Customers
    if CU and CU.enabled and CU.kerbside then
        local ped = GetPlayerPed(src)
        if ped ~= 0 and GetVehiclePedIsIn(ped, false) ~= 0 then return Config.DoorRadius + 5.0 end
    end
    return Config.DoorRadius
end

local function findOrder(job, orderId)
    if not job or type(orderId) ~= 'string' then return nil end
    for _, o in ipairs(job.orders) do
        if o.id == orderId then return o end
    end
end

local function doorOpen(job)
    return job ~= nil and (job.phase == 'deliver' or (isMarket(job) and job.phase == 'shop'))
end

local function missingText(miss) return L('market_missing', table.concat(miss, ', ')) end

-- the handover starts at the door (the progress bar); `deliver` must come most of HandoverMs later
RPC.register('handover', function(src, orderId)
    local s = sessions[src]
    local job = s and s.job
    if not doorOpen(job) or not rateOk(src) then return { ok = false } end
    local o = findOrder(job, orderId)
    if not o or o.delivered then return { ok = false } end
    if not pedNear(src, o.door.coords, doorReach(src)) then return { ok = false, err = L('too_far') } end
    if isMarket(job) then
        if not checkVisit(src, job) then return { ok = false, err = L('market_visit_first') } end
        local miss = Market.missing(src, job.market.lines)
        if #miss > 0 then return { ok = false, err = missingText(miss) } end
    end
    job.handover = { id = o.id, at = GetGameTimer() }
    return { ok = true }
end)

local function completeOrder(src, s, job, o)
    -- settle before anything yields, so a second report finds the order delivered
    o.delivered = true
    job.handover = nil

    local refund = 0
    if isMarket(job) then
        if not job.visited then
            o.delivered = nil
            return false, L('market_visit_first')
        end
        local miss = Market.missing(src, job.market.lines)
        if #miss > 0 then
            o.delivered = nil
            return false, missingText(miss)
        end
        local taken, failed = Market.take(src, job.market.lines)
        if not taken then
            o.delivered = nil
            return false, missingText({ ('%dx %s'):format(failed.qty, failed.label) })
        end
        refund = Market.refund(src, job.market.lines)
        Market.closeLedger(src)
        if not job.pickedAt then job.pickedAt = job.acceptedAt end
    end

    local elapsed = math.max(1, os.time() - job.pickedAt)
    local timeFrac = math.max(0.0, math.min(1.0, (job.parS - elapsed) / math.max(job.parS, 1) / 0.5))
    local timeBonus = timeFrac * P.timeBonusMax
    if o.meters / elapsed > Config.MaxPlausibleSpeedMs then
        print(('[pure-delivery] SUSPECT %s id=%s: %dm in %ds, time bonus voided'):format(who(src), s.id, o.meters, elapsed))
        Discord.log('suspect', ('SUSPECT %s: %dm in %ds'):format(who(src), o.meters, elapsed))
        timeBonus = 0.0
    end
    -- order quality: cold food, careless ride, the customer's mood change the tip; each also costs a star
    local tip, notes, stars = o.tip, {}, 5
    local F, C, CU = Config.Food, Config.Care, Config.Customers
    if F and F.enabled and not isMarket(job) and job.warmS and elapsed > job.warmS then
        tip = tip * (1 - (F.coldTipLoss or 0))
        notes[#notes + 1] = L('q_cold')
        stars = stars - 1
    end
    if C and C.enabled and job.rideTracked then
        if (job.damage or 0) >= (C.damageThreshold or 25) then
            tip = tip * (1 - (C.penalty or 0))
            notes[#notes + 1] = L('q_careless')
            stars = stars - 1
        elseif (job.damage or 0) <= 0 then
            tip = tip * (1 + (C.cleanBonus or 0))
            notes[#notes + 1] = L('q_clean')
        end
    end
    if o.mood == 'generous' then tip, notes[#notes + 1] = tip * 2, L('q_generous')
    elseif o.mood == 'rude' then tip, notes[#notes + 1], stars = 0, L('q_rude'), stars - 0.5
    elseif o.mood == 'away' then tip, notes[#notes + 1] = 0, L('q_away') end
    if elapsed > job.parS * 2 then stars = stars - 2 elseif elapsed > job.parS * 1.5 then stars = stars - 1 end
    tip = math.floor(tip + 0.5)

    local streakBonus = math.min(s.streak * P.streakStep, P.streakCap)
    local bonus = math.min(timeBonus + streakBonus + (o.batchBonus or 0.0), P.bonusCap)
    local pay = clampPay((o.base + tip) * (1 + bonus), o.mult)

    local capped = false
    if (P.dailyCap or 0) > 0 then
        local allowed = math.max(0, P.dailyCap - Storage.getStats(s.id).today)
        if pay > allowed then pay, capped = allowed, true end
    end

    s.streak = s.streak + 1
    s.earned = s.earned + pay
    s.orders = s.orders + 1

    local done = true
    for _, other in ipairs(job.orders) do
        if not other.delivered then done = false break end
    end
    if done and s.job == job then
        s.job = nil
        remember(s, job)
        scheduleNext(s)
    end

    if pay > 0 and not Bridge.addMoney(src, Config.PayAccount, pay, 'pure-delivery order') then
        print(('^1[pure-delivery] payout failed %s id=%s $%d^7'):format(who(src), s.id, pay))
        notify(src, L('pay_failed'), 'error')
    end
    if refund > 0 and not Bridge.addMoney(src, MK.refundAccount or 'cash', refund, 'pure-delivery market refund') then
        print(('^1[pure-delivery] market refund failed %s id=%s $%d^7'):format(who(src), s.id, refund))
        notify(src, L('pay_failed'), 'error')
    end
    Storage.addDelivery(s.id, pay)
    local R = Config.Ratings
    local rated
    if R and R.enabled then
        stars = math.max(1, math.min(5, stars))
        local cur = Storage.getProfile(s.id)
        local w = R.weight or 0.15
        local rating = cur.count > 0 and (cur.rating * (1 - w) + stars * w) or stars
        cur.rating, cur.count = math.floor(rating * 100 + 0.5) / 100, cur.count + 1
        Storage.setProfile(s.id, cur)
        s.rating, s.premium = cur.rating, cur.rating >= (R.premiumAt or 5)
        s.starSum, s.starCount = (s.starSum or 0) + stars, (s.starCount or 0) + 1
        notes[#notes + 1] = L('q_stars', stars)
        rated = stars
    end
    s.tips = (s.tips or 0) + tip
    s.best = math.max(s.best or 0, s.streak)
    History.record(src, s, { pay = pay, tip = tip, refund = refund, place = placeLabel(job), stars = rated })

    local rest = job.rest and Config.Restaurants[job.rest]
    local cut = 0
    if job.posted and not job.posted.paid then
        job.posted.paid = true
        cut = PlayerOrders.delivered(job.posted, pay)
    end
    Discord.log('payouts', ('%s delivered %s: $%d%s%s'):format(who(src), placeLabel(job), pay,
        refund > 0 and (' + $%d refund'):format(refund) or '', cut > 0 and (' (business $%d)'):format(cut) or ''))
    hook('onDelivered', src, {
        pay = pay, tip = o.tip, refund = refund, identifier = s.id, market = isMarket(job),
        restaurant = rest and rest.id or nil, store = isMarket(job) and job.market.store.label or nil,
    })

    if isMarket(job) then
        notify(src, capped and L('delivered_market_capped', pay, refund)
            or L('delivered_market', pay, refund, tip, math.floor(bonus * 100 + 0.5)), 'success')
    else
        notify(src, capped and L('delivered_capped', pay) or L('delivered', pay, tip, math.floor(bonus * 100 + 0.5)), 'success')
    end
    if #notes > 0 then notify(src, table.concat(notes, ' ')) end
    debug(('%s delivered %s: $%d + refund $%d (%ds / par %ds)'):format(who(src), placeLabel(job), pay, refund, elapsed, job.parS))
    return true
end

RPC.register('deliver', function(src, orderId)
    local s = sessions[src]
    local job = s and s.job
    if not doorOpen(job) or not job.handover or not rateOk(src) then return { ok = false } end
    local o = findOrder(job, orderId)
    if not o or o.delivered or job.handover.id ~= o.id then return { ok = false } end
    if GetGameTimer() - job.handover.at < Config.HandoverMs * 0.75 then return { ok = false } end
    if not pedNear(src, o.door.coords, doorReach(src)) then return { ok = false } end
    local done, err = completeOrder(src, s, job, o)
    if not done then return { ok = false, err = err } end
    return { ok = true, state = sessions[src] and buildState(src) or nil }
end)

-- Offer clock (every second) ---------------------------------------------------------------------------------

CreateThread(function()
    while true do
        Wait(1000)
        local now = os.time()
        for src, s in pairs(sessions) do
            if not s.spawning and not s.job then
                if s.offer then
                    if now > s.offer.expiresAt then
                        dropOffer(src, s, 'timeout')
                        push(src)
                    end
                elseif not s.paused and now >= (s.nextOfferAt or 0) then
                    sendOffer(src, s)
                end
            end
        end
    end
end)

-- Watcher: job timeout, store visit, scooter state, return-to-scooter timer (every 4 s) ---------------------

local TICK = 4

CreateThread(function()
    while true do
        Wait(TICK * 1000)
        local now = os.time()
        for src, s in pairs(sessions) do
            if not s.spawning then
                local job = s.job
                if job and now - job.acceptedAt > job.timeoutS then
                    s.job, s.streak = nil, 0
                    remember(s, job)
                    PlayerOrders.requeue(job.posted)
                    Market.closeLedger(src)
                    scheduleNext(s, OF.declineCooldownS)
                    notify(src, isMarket(job) and L('market_timeout') or L('order_timeout'), 'error')
                    push(src)
                elseif isMarket(job) and job.phase == 'shop' and not job.visited and checkVisit(src, job) then
                    push(src)
                end
                if job and s.job == job and job.phase == 'deliver' and Config.Care and Config.Care.enabled then
                    local ped = GetPlayerPed(src)
                    local veh = ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
                    if veh ~= 0 then
                        local body = GetVehicleBodyHealth(veh)
                        if job.lastVeh == veh and job.lastBody and body < job.lastBody then
                            job.damage = (job.damage or 0) + (job.lastBody - body)
                        end
                        job.lastVeh, job.lastBody, job.rideTracked = veh, body, true
                    end
                end

                if s.mode == 'scooter' then
                    if not vehUsable(s) then
                        if not s.lostNotified then
                            s.lostNotified = true
                            notify(src, L('scooter_lost', Config.Commands.panel), 'error')
                        end
                    else
                        local ped = GetPlayerPed(src)
                        local away = ped == 0 or GetEntityHealth(ped) <= 0 or Player(src).state.isDead == true
                            or #(GetEntityCoords(ped) - GetEntityCoords(s.veh)) > Config.Abandon.radius
                        if away then
                            s.awayS = s.awayS + TICK
                            if s.awayS >= Config.Abandon.seconds then
                                endShift(src, 'abandon')
                            else
                                TriggerClientEvent('pure-delivery:client:away', src, Config.Abandon.seconds - s.awayS)
                            end
                        elseif s.awayS > 0 then
                            s.awayS = 0
                            TriggerClientEvent('pure-delivery:client:away', src, nil)
                        end
                    end
                end
            end
        end
    end
end)

-- Commands ---------------------------------------------------------------------------------------------------

RegisterCommand(Config.Commands.admin, function(src)
    if src == 0 then return end
    if not Bridge.isAdmin(src) then return notify(src, L('adm_denied'), 'error') end
    TriggerClientEvent('pure-delivery:client:adminMenu', src, Locations.adminData())
end, false)

RegisterCommand(Config.Commands.info, function(src)
    if src ~= 0 and not Bridge.isAdmin(src) then return notify(src, L('adm_denied'), 'error') end
    local count = 0
    for id, s in pairs(sessions) do
        count = count + 1
        local what = '-'
        if s.job then
            local left = 0
            for _, o in ipairs(s.job.orders) do if not o.delivered then left = left + 1 end end
            what = ('%s%s, %d/%d left (%s)'):format(isMarket(s.job) and 'market ' or '', placeLabel(s.job), left, #s.job.orders, s.job.phase)
        elseif s.offer then
            what = ('offer %s'):format(placeLabel(s.offer))
        elseif s.paused then
            what = 'paused'
        end
        print(('[pure-delivery] %s (%s), streak %d, %d orders $%d, now: %s'):format(who(id), s.mode, s.streak, s.orders, s.earned, what))
    end
    if src ~= 0 then notify(src, L('info_count', count)) end
end, false)

exports('IsOnShift', function(src) return sessions[src] ~= nil end)
exports('EndShift', function(src) endShift(src, 'manual') end)

-- Lifecycle ------------------------------------------------------------------------------------------------

AddEventHandler('playerDropped', function()
    local src = source
    endShift(src, 'drop')
    lastAct[src] = nil
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= RESOURCE then return end
    for src in pairs(sessions) do endShift(src, 'restart') end
end)

CreateThread(function()
    Storage.init()
    Settings.load()
    Bridge.init()
    Market.init()
    Routes.load()
    History.init()
    Bridge.onLoaded(payPendingRefund)
    Bridge.onUnloaded(function(src) endShift(src, 'drop') end)
    if Bridge.framework == 'standalone' then
        AddEventHandler('playerJoining', function()
            local src = source
            SetTimeout(5000, function() payPendingRefund(src) end)
        end)
    end
end)
