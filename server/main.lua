local P = Config.Pay
local OF = Config.Offers
local BA = Config.Batch
local MK = Config.Market
local RESOURCE = GetCurrentResourceName()

local sessions = {}
local seq = 0

Delivery = {}

local function notify(src, msg, ntype) Bridge.notify(src, msg, ntype) end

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

local function nextId(prefix)
    seq = seq + 1
    return ('%s%d-%d'):format(prefix, os.time(), seq)
end

local function between(range)
    return math.random(range[1], math.max(range[1], range[2]))
end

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

local function vehUsable(s)
    local veh = Bridge.scooter(s)
    return veh ~= nil and GetVehicleEngineHealth(veh) > 0.0
end

local function vehHealth(s)
    local veh = Bridge.scooter(s)
    return veh and (GetVehicleBodyHealth(veh) + math.max(0.0, GetVehicleEngineHealth(veh))) / 2.0 or 0.0
end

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

local function checkVisit(src, job)
    if job.visited then return true end
    if pedNear(src, job.market.store.coords, MK.visitRadius or 12.0) then job.visited = true end
    return job.visited == true
end

local function sessionOk(src, s) return sessions[src] == s and Bridge.sameCharacter(src, s) end

local function packageItem()
    if Bridge.inventory == 'none' then return nil end
    local item = Config.Package and Config.Package.item
    return item ~= '' and item or nil
end

local function removePackages(src, count)
    local item = packageItem()
    if not item then return end
    local n = math.min(Bridge.itemCount(src, item), count)
    if n > 0 then Bridge.removeItem(src, item, n) end
end

-- Retira as caixas que ficaram por entregar (cancelamento, tempo esgotado, fim de turno).
local function takeBackPackages(src, job)
    if not job or not job.packaged then return end
    local left = 0
    for _, o in ipairs(job.orders) do
        if not o.delivered then left = left + 1 end
    end
    job.packaged = nil
    removePackages(src, left)
end

local function atReturnSpot(coords)
    local radius = Config.Return and Config.Return.radius or 8.0
    local spots = { Config.JobCenter.scooter }
    for _, spot in ipairs(Config.ScooterSpots or {}) do spots[#spots + 1] = spot end
    for _, spot in ipairs(spots) do
        if #(coords.xy - spot.xy) <= radius then return true end
    end
    return false
end

-- Motas que ficaram com o jogador depois de terminar o turno.
local loans = {}

local function scooterSpots()
    local list = { Config.JobCenter.scooter }
    for _, spot in ipairs(Config.ScooterSpots or {}) do list[#list + 1] = spot end
    return list
end

local function spawnScooter(src, s)
    local V = Config.Vehicle
    local model = History.perks(s).vehicle
    if not model or model == '' then model = V.model end
    local prefix = (V.platePrefix or 'PD'):sub(1, 4)
    local function plate() return ('%s%0' .. (8 - #prefix) .. 'd'):format(prefix, math.random(0, 10 ^ (8 - #prefix) - 1)) end
    local ok, why
    for _, spot in ipairs(scooterSpots()) do
        ok, why = Bridge.spawnScooter(src, s, spot, model, plate)
        if ok then break end
    end
    if not ok then print(('^1[pure-delivery] scooter spawn failed for %s (model %s): %s^7'):format(who(src), model, tostring(why))) end
    return ok
end

local function scooterReturned(s)
    local veh = Bridge.scooter(s)
    if not veh then return false end
    local c = GetEntityCoords(veh)
    local r = Config.Deposit.returnRadius
    return atReturnSpot(c) or #(c.xy - Config.JobCenter.ped.xy) <= r or nearestRestaurant(c, r) ~= nil
end

local function depositBack(s)
    return vehUsable(s) and vehHealth(s) >= Config.Deposit.refundMinHealth and scooterReturned(s)
end

local function settleDeposit(src, s, refund, online)
    Bridge.settleDeposit(src, s, refund, online)
    s.deposit = nil
end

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
        mult = math.min(3.0, (mult or 1.0) * (1.0 + surge)),
        surge = zone,
        mood = mood,
    }
end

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
        from, fromKey = o.door.coords, nil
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

local function buildList(store)
    local pool = {}
    for _, it in ipairs(Market.itemsAt(store)) do pool[#pool + 1] = it end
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

local function rushFor(s)
    local rush, label = Bonus.rush()
    rush = rush * (s.premium and (1 + (Config.Ratings.premiumBonus or 0)) or 1.0) * (1 + History.perks(s).payBonus)
    return rush, label
end

local function buildMarketOffer(src, s)
    local store = pickStore(s)
    if not store then return nil end
    local rush, rushLabel = rushFor(s)
    local o = buildOrder(store.coords, usedDoors(s), 's:' .. store.key, rush * (MK.payMult or 1.0))
    if not o then return nil end
    local lines, estimate = buildList(store)
    if #lines == 0 then return nil end
    o.batchBonus = 0.0
    o.payMin = clampPay(o.base, o.mult)
    o.payMax = clampPay((o.base + P.tip[2]) * (1 + P.bonusCap), o.mult)
    local c = pedCoords(src)
    return {
        id = nextId('m'), kind = 'market',
        market = { store = store, lines = lines, estimate = estimate },
        orders = { o }, rush = rushLabel, premium = s.premium or nil,
        rideM = o.meters,
        pickupM = c and math.floor(routeDistance(c, store.coords)) or 0,
        parS = math.floor(o.meters / Config.ParSpeedMs + Config.ParBufferS),
        payMin = o.payMin, payMax = o.payMax,
        expiresAt = os.time() + OF.timeoutS,
    }
end

local function buildOffer(src, s)
    local perks = History.perks(s)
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
    local rush, rushLabel = rushFor(s)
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
        id = nextId('f'), rest = restIdx, orders = orders, rush = rushLabel, premium = s.premium or nil, posted = posted,
        rideM = math.floor(rideM),
        pickupM = c and math.floor(routeDistance(c, rest.front)) or 0,
        parS = math.floor(rideM / Config.ParSpeedMs + Config.ParBufferS * #orders),
        payMin = payMin, payMax = payMax,
        expiresAt = os.time() + OF.timeoutS,
    }
end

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
        id = f.id, rest = f.rest, restLabel = not isMarket(f) and placeLabel(f) or nil, kind = f.kind,
        market = publicMarket(f), orders = orders, rideM = f.rideM, rush = f.rush, premium = f.premium,
        pickupM = f.pickupM, parS = f.parS,
        payMin = f.payMin, payMax = f.payMax, left = math.max(0, f.expiresAt - os.time()), window = OF.timeoutS,
    }
end

local function publicJob(job)
    if not job then return nil end
    local now = os.time()
    local orders = {}
    local doorsOpen = job.phase == 'deliver' or isMarket(job)
    for i, o in ipairs(job.orders) do
        orders[i] = {
            id = o.id, label = o.door.label, at = o.door.coords.xy, meters = o.meters, payMin = o.payMin, payMax = o.payMax,
            items = o.items, delivered = o.delivered or nil, away = o.mood == 'away' or nil,
            door = (doorsOpen and not o.delivered) and o.door.coords or nil,
        }
    end
    return { awaitPhoto = job.awaitPhoto,
        id = job.id, rest = job.rest, restLabel = not isMarket(job) and placeLabel(job) or nil, kind = job.kind,
        market = publicMarket(job), visited = job.visited or nil,
        phase = job.phase, orders = orders, parS = job.parS,
        elapsed = job.pickedAt and (now - job.pickedAt) or nil,
        warmS = job.warmS,
        timeLeft = math.max(0, job.acceptedAt + job.timeoutS - now),
    }
end

local function payKey(src) return 'payto:' .. tostring(Bridge.identifier(src)) end

local function payAccount(src)
    local v = GetResourceKvpString(payKey(src))
    if v == 'cash' or v == 'bank' then return v end
    return Config.PayAccount
end

local function buildCore(src, stats)
    local s = sessions[src]
    local state = { onDuty = s ~= nil, deposit = Config.Deposit.amount }
    if stats then state.deliveries, state.today, state.total = stats.deliveries, stats.today, stats.earned end
    state.allowOwn = Config.Vehicle.allowOwn ~= false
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
local function buildState(src, stats)
    local st = buildCore(src, stats)
    st.payTo = payAccount(src)
    return st
end

function Delivery.togglePay(src)
    local to = payAccount(src) == 'cash' and 'bank' or 'cash'
    SetResourceKvp(payKey(src), to)
    Bridge.notify(src, L(to == 'cash' and 'pay_now_cash' or 'pay_now_bank'), 'success')
end

Delivery.buildState = buildState

local function route(src, s)
    local job = s and s.job
    if not job then
        World.dropBlip(src, 'route')
        for _, o in ipairs((s and s.lastRouteOrders) or {}) do World.dropBlip(src, 'stop:' .. o) end
        if s then s.lastRouteOrders = nil end
        return
    end
    local stops = {}
    local target, label
    if job.phase == 'pickup' then
        local r = Config.Restaurants[job.rest]
        target, label = r and r.front, r and r.label
    elseif isMarket(job) and job.phase == 'shop' then
        target, label = job.market.store.coords, job.market.store.label
        local o = job.orders[1]
        if o and not o.delivered then stops[#stops + 1] = { o = o, n = nil } end
    else
        local c = pedCoords(src)
        local best, bestD
        for i, o in ipairs(job.orders) do
            if not o.delivered then
                local d = c and #(c.xy - o.door.coords.xy) or 0
                if not bestD or d < bestD then best, bestD = { o = o, n = i }, d end
            end
        end
        if best then
            target = best.o.door.coords
            label = #job.orders > 1 and L('blip_stop', best.n, best.o.door.label or L('door_fallback')) or (best.o.door.label or L('title'))
            for i, o in ipairs(job.orders) do
                if not o.delivered and o ~= best.o then stops[#stops + 1] = { o = o, n = i } end
            end
        end
    end
    if target then
        World.blip(src, 'route', { coords = vector3(target.x + 0.0, target.y + 0.0, target.z + 0.0), label = label or L('title'),
            sprite = 1, route = true, scale = 0.9 })
    else
        World.dropBlip(src, 'route')
    end
    local shown = {}
    for _, st in ipairs(stops) do
        shown[#shown + 1] = st.o.id
        World.blip(src, 'stop:' .. st.o.id, { coords = vector3(st.o.door.coords.x, st.o.door.coords.y, st.o.door.coords.z),
            label = st.n and L('blip_stop', st.n, st.o.door.label or L('door_fallback')) or (st.o.door.label or L('door_fallback')),
            sprite = 1, scale = 0.75 })
    end
    for _, id in ipairs(s.lastRouteOrders or {}) do
        local still = false
        for _, x in ipairs(shown) do if x == id then still = true end end
        if not still then World.dropBlip(src, 'stop:' .. id) end
    end
    s.lastRouteOrders = shown
end

local function push(src)
    local s = sessions[src]
    local state = buildState(src)
    TriggerClientEvent('pure-delivery:client:state', src, state)
    Phone.push(src, state)
    if IsWhip then route(src, s) end
end
Delivery.push = push

local function pushSoon(src) CreateThread(function() push(src) end) end

local function scheduleNext(s, extraS)
    s.nextOfferAt = os.time() + between(OF.intervalS) + (extraS or 0)
end

local function sendOffer(src, s)
    local f = buildOffer(src, s)
    if not f then
        scheduleNext(s)
        return
    end
    s.offer = f
    push(src)
    hook('onOffer', src, publicOffer(f))
    Phone.offer(src, publicOffer(f), isMarket(f) and L('ph_title_market') or L('ph_title'),
        L('ph_body', placeLabel(f), f.payMin, f.payMax))
    debug(('%s offer %s: %s, %d order(s), $%d-%d'):format(who(src), f.id, placeLabel(f), #f.orders, f.payMin, f.payMax))
end

local function dropOffer(src, s, why)
    local f = s.offer
    if not f then return end
    s.offer = nil
    Phone.offerGone(src)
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

local function active()
    local list = {}
    for src, s in pairs(sessions) do list[#list + 1] = { src = src, s = s } end
    return list
end

local function requeuePosted(s)
    if s.job and s.job.posted and not s.job.posted.paid then PlayerOrders.requeue(s.job.posted) end
    if s.offer and s.offer.posted then PlayerOrders.requeue(s.offer.posted) end
end

local function endShift(src, reason)
    local s = sessions[src]
    if not s then return end
    sessions[src] = nil
    local stopping = reason == 'restart'
    Market.closeLedger(src)
    World.clearCourier(src)
    Bridge.clockOff(src)
    local online = reason ~= 'drop' and GetPlayerName(src) ~= nil
    if online then
        takeBackPackages(src, s.job)
        if Bridge.removeEats then Bridge.removeEats(src) end
    end
    if online and not stopping then Bridge.dropBag(src) end

    local keep = reason == 'manual' and online and s.mode == 'scooter' and not s.spawning and vehUsable(s)
    if keep then
        loans[src] = s
        s.awayS = 0
    end

    local held, refund = (not keep) and s.deposit or nil, false
    if held then
        refund = stopping or s.spawning or (reason ~= 'abandon' and depositBack(s))
        if not (stopping and IsWhip) then settleDeposit(src, s, refund, online) end
    end
    if not keep and not (stopping and IsWhip) then Bridge.deleteScooter(s, online and src or nil) end

    if online then
        TriggerClientEvent('pure-delivery:client:ended', src)
        if keep then
            TriggerClientEvent('pure-delivery:client:loan', src, s.netId)
            notify(src, L('scooter_kept', Config.KeepScooter.radius, Config.KeepScooter.seconds), 'success')
        end
        Phone.push(src, { onDuty = false })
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
            if held then notify(src, refund and L('refund', held) or L('no_refund'), refund and 'success' or 'error') end
        end
    end
    hook('onShiftEnd', src, { reason = reason, orders = s.orders, earned = s.earned, identifier = s.id, charId = IsWhip and s.id or nil })
    requeuePosted(s)
    if online and not stopping then Bridge.log(src, 'delivery_shift_end', ('%s: %d orders, $%d'):format(reason, s.orders, s.earned)) end
    Discord.log('shifts', ('%s signed off (%s): %d orders, $%d'):format(who(src), reason, s.orders, s.earned))
    debug(('%s shift ended (%s): %d orders, $%d'):format(who(src), reason, s.orders, s.earned))
end
Delivery.endShift = endShift

RPC.register('state', { rateLimit = 300, burst = 4, whileDead = true }, function(src)
    local id = Bridge.identifier(src)
    if not id then return nil end
    return buildState(src, Storage.getStats(id))
end)

local function clockOn(src, mode)
    if sessions[src] then return { ok = false, err = L('already_on') } end
    if loans[src] then mode = 'scooter' end -- ainda tem a mota: continua com ela
    if mode == 'own' and Config.Vehicle.allowOwn == false then return { ok = false, err = L('own_not_allowed') } end
    local id = Bridge.identifier(src)
    if not id then return { ok = false } end
    if not pedNear(src, Config.JobCenter.ped, Config.JobCenter.radius) then return { ok = false, err = L('too_far_center') } end
    local allowed, why = Bridge.canWork(src)
    if not allowed then return { ok = false, err = why } end
    if sessions[src] then return { ok = false, err = L('already_on') } end

    local s = { id = id, mode = mode, streak = 0, earned = 0, orders = 0, deliveries = 0, awayS = 0, missed = 0, spawning = true }
    sessions[src] = s
    Bridge.startSession(src, s)

    local function cancel(err)
        if sessions[src] == s then sessions[src] = nil end
        Bridge.deleteScooter(s, src)
        if s.deposit then settleDeposit(src, s, true, GetPlayerName(src) ~= nil) end
        return { ok = false, err = err }
    end

    removePackages(src, 100) -- sobras de um turno anterior (ex.: desconexão)

    local loan = loans[src]
    if loan and loan.id ~= id then loan = nil end

    if mode == 'scooter' and not loan then
        local ok, depositWhy = Bridge.takeDeposit(src, s)
        if not ok then return cancel(depositWhy) end
        if not sessionOk(src, s) then return cancel() end
    end

    s.deliveries = Storage.getStats(id).deliveries
    local prof = Storage.getProfile(id)
    s.xp, s.startedAt, s.tips, s.starSum, s.starCount, s.best = prof.xp, os.time(), 0, 0, 0, 0
    if Config.Ratings and Config.Ratings.enabled and prof.count > 0 then
        s.rating, s.premium = prof.rating, prof.rating >= (Config.Ratings.premiumAt or 5)
    end

    if loan and loans[src] == loan then
        if not sessionOk(src, s) then return cancel() end
        loans[src] = nil
        for _, k in ipairs({ 'veh', 'netId', 'plate', 'vehicleId', 'deposit', 'holds', 'holdRefundable' }) do s[k] = loan[k] end
        TriggerClientEvent('pure-delivery:client:loan', src, nil)
        notify(src, L('scooter_reused'), 'success')
    elseif mode == 'scooter' then
        local spawned = sessionOk(src, s) and spawnScooter(src, s)
        if not sessionOk(src, s) then return cancel() end
        if not spawned then return cancel(L('scooter_failed')) end
        notify(src, s.deposit and L('clocked_on_scooter', s.deposit) or L('clocked_on_scooter_free'), 'success')
    else
        if not sessionOk(src, s) then return cancel() end
        notify(src, L('clocked_on_own'), 'success')
    end
    s.spawning = false
    s.tookScooter = mode == 'scooter'
    s.nextOfferAt = os.time() + between(OF.firstS)
    Bridge.clockOn(src)
    if sessions[src] ~= s then return { ok = false } end
    Bridge.wearBag(src)
    if Bridge.giveEats then Bridge.giveEats(src, s) end
    hook('onShiftStart', src, mode)
    Bridge.log(src, 'delivery_shift_start', mode)
    Discord.log('shifts', ('%s signed on (%s)'):format(who(src), mode))
    pushSoon(src)
    return { ok = true, state = buildState(src, Storage.getStats(id)) }
end

RPC.register('clockOn', { rateLimit = 2000, params = { { 'mode', 'enum', { 'scooter', 'own' } } } }, clockOn)

RPC.register('returnScooter', { rateLimit = 1000 }, function(src)
    local s = sessions[src]
    local offDuty = s == nil
    if offDuty then
        s = loans[src]
        if s and not Bridge.sameCharacter(src, s) then s = nil end
    end
    if not s or s.mode ~= 'scooter' or s.spawning then return { ok = false } end
    if s.job and not offDuty then return { ok = false, err = L('return_busy') } end
    local veh = vehUsable(s) and Bridge.scooter(s)
    if not veh then return { ok = false } end
    local c = GetEntityCoords(veh)
    if not atReturnSpot(c) or not pedNear(src, c, 6.0) then return { ok = false, err = L('return_scooter') } end
    local held = s.deposit
    if held then
        local refund = vehHealth(s) >= Config.Deposit.refundMinHealth
        settleDeposit(src, s, refund, true)
        notify(src, refund and L('refund', held) or L('no_refund'), refund and 'success' or 'error')
    end
    Bridge.deleteScooter(s, src)
    if IsWhip then World.dropBlip(src, 'scooter') end
    if offDuty then
        loans[src] = nil
        TriggerClientEvent('pure-delivery:client:loan', src, nil)
        notify(src, L('scooter_stored'), 'success')
        return { ok = true }
    end
    s.mode, s.awayS, s.paused = 'own', 0, true
    dropOffer(src, s, 'pause')
    notify(src, L('scooter_stored'), 'success')
    pushSoon(src)
    return { ok = true, state = buildState(src) }
end)

RPC.register('boxPlaced', { rateLimit = 500, params = { { 'orderId', 'string', 40 } } }, function(src, orderId)
    local s = sessions[src]
    local job = s and s.job
    if not job or not job.handover or job.handover.id ~= orderId then return { ok = false } end
    if not Phone.hasCourierApp() then return { ok = true, useApp = false } end
    job.awaitPhoto = orderId
    pushSoon(src)
    return { ok = true, useApp = true }
end)

function Delivery.newScooter(src)
    local s = sessions[src]
    if not s or s.mode ~= 'own' or s.spawning then return { ok = false, err = L('scooter_already') } end
    if not pedNear(src, Config.JobCenter.ped, 45.0) then
        Bridge.waypoint(src, Config.JobCenter.ped)
        return { ok = false, err = L('too_far_center') }
    end
    s.spawning = true
    local ok, why = Bridge.takeDeposit(src, s)
    if not ok then s.spawning = false return { ok = false, err = why } end
    local spawned = sessionOk(src, s) and spawnScooter(src, s)
    if not spawned or not sessionOk(src, s) then
        Bridge.deleteScooter(s, src)
        if s.deposit then settleDeposit(src, s, true, GetPlayerName(src) ~= nil) end
        s.spawning = false
        return { ok = false, err = L('scooter_failed') }
    end
    s.mode, s.tookScooter, s.spawning, s.awayS = 'scooter', true, false, 0
    s.paused, s.missed = nil, 0
    s.nextOfferAt = os.time() + between(OF.firstS)
    notify(src, s.deposit and L('clocked_on_scooter', s.deposit) or L('clocked_on_scooter_free'), 'success')
    pushSoon(src)
    return { ok = true, state = buildState(src) }
end

RPC.register('newScooter', { rateLimit = 2000 }, function(src) return Delivery.newScooter(src) end)

RPC.register('payTo', { rateLimit = 500 }, function(src)
    Delivery.togglePay(src)
    return { ok = true, state = buildState(src) }
end)

RPC.register('clockOff', { rateLimit = 1000, whileDead = true }, function(src)
    local s = sessions[src]
    if not s then return { ok = false, err = L('not_on') } end
    if s.job then remember(s, s.job) end
    endShift(src, 'manual')
    return { ok = true }
end)

RPC.register('accept', { rateLimit = 250, params = { { 'offerId', 'string', 40 } } }, function(src, offerId) return Delivery.accept(src, offerId) end)
RPC.register('decline', { rateLimit = 250, params = { { 'offerId', 'string', 40 } } }, function(src, offerId) return Delivery.decline(src, offerId) end)
RPC.register('pause', { rateLimit = 500 }, function(src) return Delivery.pause(src) end)
RPC.register('abandon', { rateLimit = 500 }, function(src) return Delivery.abandon(src) end)

RPC.register('marketReady', { rateLimit = 2000 }, function(src)
    local s = sessions[src]
    local job = s and s.job
    if not isMarket(job) or job.phase ~= 'shop' then return { ok = false } end
    if not checkVisit(src, job) then return { ok = false } end
    if #Market.missing(src, job.market.lines) > 0 then return { ok = false } end
    if s.job ~= job or job.phase ~= 'shop' then return { ok = false } end
    job.phase, job.pickedAt = 'deliver', os.time()
    notify(src, L('market_ready'), 'success')
    pushSoon(src)
    return { ok = true, state = buildState(src) }
end)

function Delivery.accept(src, offerId)
    local s = sessions[src]
    if not s then return { ok = false } end
    if s.job then return { ok = false, err = L('order_busy') } end
    local f = s.offer
    if not f or f.id ~= offerId or os.time() > f.expiresAt + 2 then return { ok = false, err = L('order_unknown') } end
    s.offer, s.missed, s.lastOfferRest, s.lastOfferStore = nil, 0, nil, nil
    Phone.offerGone(src)
    local now = os.time()
    if isMarket(f) then
        s.job = {
            id = f.id, kind = 'market', market = f.market, orders = f.orders, parS = f.parS, phase = 'shop',
            acceptedAt = now, timeoutS = Config.OrderTimeoutS + (MK.extraTimeoutS or 0),
        }
        Market.openLedger(src)
        World.doorPrompts(src, f.orders[1])
        notify(src, L('order_taken_market', placeLabel(f)), 'success')
    else
        if f.posted then PlayerOrders.accepted(f.posted) end
        s.job = {
            id = f.id, rest = f.rest, orders = f.orders, parS = f.parS, phase = 'pickup', posted = f.posted,
            acceptedAt = now, timeoutS = Config.OrderTimeoutS + BA.extraTimeoutS * (#f.orders - 1),
        }
        World.collectPrompt(src, f.rest)
        if #f.orders > 1 then
            notify(src, L('order_taken_batch', #f.orders, placeLabel(f)), 'success')
        else
            notify(src, L('order_taken', placeLabel(f)), 'success')
        end
    end
    pushSoon(src)
    return { ok = true, state = buildState(src) }
end

function Delivery.decline(src, offerId)
    local s = sessions[src]
    if not s or not s.offer or s.offer.id ~= offerId then return { ok = false } end
    dropOffer(src, s, 'decline')
    pushSoon(src)
    return { ok = true, state = buildState(src) }
end

function Delivery.pause(src)
    local s = sessions[src]
    if not s then return { ok = false } end
    if s.paused then
        s.paused, s.missed = nil, 0
        s.nextOfferAt = os.time() + between(OF.firstS)
        notify(src, L('offers_resumed'), 'success')
    else
        s.paused = true
        dropOffer(src, s, 'pause')
        notify(src, L('offers_paused_manual'))
    end
    pushSoon(src)
    return { ok = true, state = buildState(src) }
end

local function clearJobPrompts(src, job)
    World.dropPrompt(src, 'collect')
    for _, o in ipairs(job.orders) do
        World.dropPrompt(src, 'door:' .. o.id)
        World.dropPrompt(src, 'kerb:' .. o.id)
    end
end

function Delivery.abandon(src)
    local s = sessions[src]
    if not s or not s.job then return { ok = false } end
    local job = s.job
    s.job, s.streak = nil, 0
    remember(s, job)
    clearJobPrompts(src, job)
    takeBackPackages(src, job)
    PlayerOrders.requeue(job.posted)
    Market.closeLedger(src)
    scheduleNext(s, OF.declineCooldownS)
    notify(src, isMarket(job) and L('market_abandoned') or L('order_abandoned'), 'error')
    pushSoon(src)
    return { ok = true, state = buildState(src) }
end

local function pickup(src)
    local s = sessions[src]
    local job = s and s.job
    if not job or job.phase ~= 'pickup' then return false end
    local rest = Config.Restaurants[job.rest]
    if not rest or not pedNear(src, rest.front, Config.FrontRadius) then
        return false, L('wrong_restaurant', rest and rest.label or '?')
    end
    local item = packageItem()
    if item then
        local added
        if Bridge.addPackages then
            added = Bridge.addPackages(src, s, item, #job.orders)
        else
            added = Bridge.addItem(src, item, #job.orders)
        end
        if not added then return false, L('package_full') end
        job.packaged = true
    end
    job.phase, job.pickedAt = 'deliver', os.time()
    local F = Config.Food
    if F and F.enabled then
        local thermal = F.dutyBagKeepsWarm and Config.DutyBag and Config.DutyBag.enabled
        if not thermal and F.thermalItem and F.thermalItem ~= '' then thermal = Bridge.itemCount(src, F.thermalItem) > 0 end
        job.warmS = (F.warmS or 480) + (thermal and (F.thermalExtraS or 0) or 0)
    end
    World.dropPrompt(src, 'collect')
    for _, o in ipairs(job.orders) do World.doorPrompts(src, o) end
    if #job.orders > 1 then
        notify(src, L('picked_batch', #job.orders), 'success')
    else
        notify(src, L('picked'), 'success')
    end
    return true
end

function Delivery.collect(src)
    local ok, why = pickup(src)
    if not ok then
        if why then notify(src, why, 'error') end
        return false, why
    end
    TriggerClientEvent('pure-delivery:client:sound', src, 'pickup')
    push(src)
    return true
end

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

local function canHand(src, orderId)
    local s = sessions[src]
    local job = s and s.job
    if not doorOpen(job) then return nil end
    local o = findOrder(job, orderId)
    if not o or o.delivered then return nil end
    if not pedNear(src, o.door.coords, doorReach(src)) then return nil, L('too_far') end
    if isMarket(job) then
        if not checkVisit(src, job) then return nil, L('market_visit_first') end
        local miss = Market.missing(src, job.market.lines)
        if #miss > 0 then return nil, missingText(miss) end
    end
    if job.packaged and Bridge.itemCount(src, packageItem()) < 1 then return nil, L('package_missing') end
    return s, job, o
end

local function completeOrder(src, s, job, o)
    o.delivered = true
    job.handover, job.awaitPhoto = nil, nil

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
    if job.packaged and not Bridge.removeItem(src, packageItem(), 1) then
        o.delivered = nil
        return false, L('package_missing')
    end
    World.dropPrompt(src, 'door:' .. o.id)
    World.dropPrompt(src, 'kerb:' .. o.id)

    local elapsed = math.max(1, os.time() - job.pickedAt)
    local timeFrac = math.max(0.0, math.min(1.0, (job.parS - elapsed) / math.max(job.parS, 1) / 0.5))
    local timeBonus = timeFrac * P.timeBonusMax
    if o.meters / elapsed > Config.MaxPlausibleSpeedMs then
        print(('[pure-delivery] SUSPECT %s id=%s: %dm in %ds, time bonus voided'):format(who(src), s.id, o.meters, elapsed))
        Discord.log('suspect', ('SUSPECT %s: %dm in %ds'):format(who(src), o.meters, elapsed))
        Bridge.log(src, 'delivery_suspect', ('%dm in %ds'):format(o.meters, elapsed))
        timeBonus = 0.0
    end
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

    local place = placeLabel(job)
    if pay > 0 and not Bridge.addMoney(src, payAccount(src), pay, ('Courier delivery: %s'):format(place)) then
        print(('^1[pure-delivery] payout failed %s id=%s $%d^7'):format(who(src), s.id, pay))
        notify(src, L('pay_failed'), 'error')
    end
    if refund > 0 and not Bridge.addMoney(src, MK.refundAccount or 'cash', refund, ('Market order refund: %s'):format(place)) then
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
    History.record(src, s, { pay = pay, tip = tip, refund = refund, place = place, stars = rated })

    local rest = job.rest and Config.Restaurants[job.rest]
    local cut = 0
    if job.posted and not job.posted.paid then
        job.posted.paid = true
        cut = PlayerOrders.delivered(job.posted, pay, s.id)
    end
    Bridge.log(src, 'delivery_paid', ('%s: $%d%s'):format(place, pay, refund > 0 and (' + $%d refund'):format(refund) or ''))
    Discord.log('payouts', ('%s delivered %s: $%d%s%s'):format(who(src), place, pay,
        refund > 0 and (' + $%d refund'):format(refund) or '', cut > 0 and (' (business $%d)'):format(cut) or ''))
    hook('onDelivered', src, {
        pay = pay, tip = tip, refund = refund, identifier = s.id, charId = IsWhip and s.id or nil, market = isMarket(job),
        restaurant = rest and rest.id or nil, store = isMarket(job) and job.market.store.label or nil,
    })

    if isMarket(job) then
        notify(src, capped and L('delivered_market_capped', pay, refund)
            or L('delivered_market', pay, refund, tip, math.floor(bonus * 100 + 0.5)), 'success')
    else
        notify(src, capped and L('delivered_capped', pay) or L('delivered', pay, tip, math.floor(bonus * 100 + 0.5)), 'success')
    end
    if #notes > 0 then notify(src, table.concat(notes, ' ')) end
    debug(('%s delivered %s: $%d + refund $%d (%ds / par %ds)'):format(who(src), place, pay, refund, elapsed, job.parS))
    return true
end

if IsWhip then
    function Delivery.hand(src, orderId)
        local s, job, o = canHand(src, orderId)
        if not s then
            if job then notify(src, job, 'error') end
            return false
        end
        job.handover = { id = o.id, at = GetGameTimer() }
        TriggerClientEvent('pure-delivery:client:dropoff', src, o.id)
        return true
    end
else
    RPC.register('pickup', { rateLimit = 250 }, function(src)
        local ok, why = pickup(src)
        if not ok then return { ok = false, err = why } end
        pushSoon(src)
        return { ok = true, state = buildState(src) }
    end)

    RPC.register('handover', { rateLimit = 250, params = { { 'orderId', 'string', 40 } } }, function(src, orderId)
        local s, job, o = canHand(src, orderId)
        if not s then return { ok = false, err = job } end
        if s.job ~= job or o.delivered then return { ok = false } end
        job.handover = { id = o.id, at = GetGameTimer() }
        return { ok = true }
    end)
end

RPC.register('deliver', { rateLimit = 250, params = { { 'orderId', 'string', 40 } } }, function(src, orderId)
    local s = sessions[src]
    local job = s and s.job
    if not doorOpen(job) or not job.handover then return { ok = false } end
    local o = findOrder(job, orderId)
    if not o or o.delivered or job.handover.id ~= o.id then return { ok = false } end
    if GetGameTimer() - job.handover.at < Config.HandoverMs * 0.75 then return { ok = false } end
    if not pedNear(src, o.door.coords, doorReach(src)) then return { ok = false } end
    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return { ok = false } end
    local done, err = completeOrder(src, s, job, o)
    if not done then return { ok = false, err = err } end
    if sessions[src] then pushSoon(src) end
    return { ok = true, state = sessions[src] and buildState(src) or nil }
end)

if not IsWhip then
    RPC.register('marketCounts', { rateLimit = 2000 }, function(src)
        local s = sessions[src]
        local job = s and s.job
        if not isMarket(job) then return nil end
        local out = {}
        for _, l in ipairs(job.market.lines) do out[l.name] = Bridge.itemCount(src, l.name) end
        return out
    end)
end

local lastSurge
CreateThread(function()
    while true do
        Wait(1000)
        local now = os.time()
        for _, a in ipairs(active()) do
            local src, s = a.src, a.s
            if sessions[src] == s and not s.spawning and not s.job then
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

        local zones = Bonus.surgeZones()
        local names = {}
        for i, z in ipairs(zones) do names[i] = z.label end
        local key = table.concat(names, ',')
        if key ~= lastSurge then
            lastSurge = key
            if IsWhip then
                World.surge(zones)
            else
                for _, a in ipairs(active()) do pushSoon(a.src) end
            end
        end
    end
end)

local TICK = 4

CreateThread(function()
    while true do
        Wait(TICK * 1000)
        local now = os.time()
        for _, a in ipairs(active()) do
            local src, s = a.src, a.s
            if sessions[src] == s and not s.spawning then
                if Bridge.bagMissing(src) then Bridge.wearBag(src) end
                local job = s.job
                if job and not (job.handover and GetGameTimer() - job.handover.at < 180000) and now - job.acceptedAt > job.timeoutS then
                    s.job, s.streak = nil, 0
                    remember(s, job)
                    clearJobPrompts(src, job)
                    takeBackPackages(src, job)
                    PlayerOrders.requeue(job.posted)
                    Market.closeLedger(src)
                    scheduleNext(s, OF.declineCooldownS)
                    notify(src, isMarket(job) and L('market_timeout') or L('order_timeout'), 'error')
                    push(src)
                elseif isMarket(job) and job.phase == 'shop' and not job.visited and checkVisit(src, job) then
                    push(src)
                elseif IsWhip and job and job.phase == 'deliver' and #job.orders > 1 then
                    route(src, s)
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

                if s.mode == 'scooter' and sessions[src] == s then
                    Bridge.trackDeposit(s, s.deposit ~= nil and depositBack(s))
                    if not vehUsable(s) then
                        if not s.lostNotified then
                            s.lostNotified = true
                            notify(src, L('scooter_lost', Config.Commands.panel), 'error')
                        end
                    else
                        local ped = GetPlayerPed(src)

                        if IsWhip then
                            if ped ~= 0 and GetVehiclePedIsIn(ped, false) ~= s.veh then
                                local c = GetEntityCoords(s.veh)
                                World.blip(src, 'scooter', { coords = vector3(c.x, c.y, c.z), label = L('blip_scooter'),
                                    sprite = 226, color = 2, scale = 0.85 })
                                s.blipShown = true
                            elseif s.blipShown then
                                World.dropBlip(src, 'scooter')
                                s.blipShown = nil
                            end
                        end
                        local away = ped == 0 or GetEntityHealth(ped) <= 0 or Bridge.isDead(src)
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

Bridge.command(Config.Commands.admin, { console = false }, function(src)
    if src == 0 then return end
    if not Bridge.isAdmin(src) then return notify(src, L('adm_denied'), 'error') end
    TriggerClientEvent('pure-delivery:client:adminMenu', src, Locations.adminData())
end)

Bridge.command(Config.Commands.info, {}, function(src)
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
end)

exports('IsOnShift', function(src) return sessions[src] ~= nil end)
exports('EndShift', function(src)
    if not sessions[src] then return false, 'Not on a shift' end
    endShift(src, 'manual')
    return true
end)

function Delivery.session(src) return sessions[src] end

-- Fora de turno: mota guardada (devolve a caução) ou abandonada (perde a caução).
local function endLoan(src, refund, online)
    local s = loans[src]
    if not s then return end
    loans[src] = nil
    if s.deposit then settleDeposit(src, s, refund, online) end
    Bridge.deleteScooter(s, online and src or nil)
    if online then TriggerClientEvent('pure-delivery:client:loan', src, nil) end
end

CreateThread(function()
    local STEP = 2
    while true do
        Wait(STEP * 1000)
        local list = {}
        for src in pairs(loans) do list[#list + 1] = src end
        for _, src in ipairs(list) do
            local s = loans[src]
            if s then
                if not vehUsable(s) then
                    endLoan(src, false, true)
                    notify(src, L('scooter_lost_loan'), 'error')
                else
                    Bridge.trackDeposit(s, s.deposit ~= nil and depositBack(s))
                    local ped = GetPlayerPed(src)
                    local away = ped == 0 or #(GetEntityCoords(ped) - GetEntityCoords(Bridge.scooter(s))) > Config.KeepScooter.radius
                    if not away then
                        s.awayS = 0
                    else
                        if s.awayS == 0 then notify(src, L('scooter_far', Config.KeepScooter.seconds), 'error') end
                        s.awayS = s.awayS + STEP
                        if s.awayS >= Config.KeepScooter.seconds then
                            endLoan(src, false, true)
                            notify(src, L('scooter_removed'), 'error')
                        end
                    end
                end
            end
        end
    end
end)

local function dropLoan(src)
    local s = loans[src]
    if s then endLoan(src, depositBack(s), false) end
end

AddEventHandler('playerDropped', function()
    local src = source
    endShift(src, 'drop')
    dropLoan(src)
end)

Bridge.onUnloaded(function(src)
    endShift(src, 'drop')
    dropLoan(src)
end)
Bridge.onOffDuty(function(src) endShift(src, 'manual') end)

AddEventHandler('onResourceStop', function(name)
    if name ~= RESOURCE then return end
    for _, a in ipairs(active()) do endShift(a.src, 'restart') end
    for src, s in pairs(loans) do
        if IsWhip then
            Bridge.trackDeposit(s, true) -- o whip_core devolve o dinheiro quando o recurso pára
        else
            endLoan(src, true, true)
        end
    end
end)

local function boot()
    Storage.init()
    Settings.load()
    Bridge.init()
    Locations.load()
    Routes.load()
    History.init()
    Market.init()
    RPC.start()
    Phone.start()
    World.build()
end

if IsWhip then
    Whip.register(boot)
    Whip.onCoreLost(function()
        for _, a in ipairs(active()) do
            sessions[a.src] = nil
            Market.closeLedger(a.src)
            requeuePosted(a.s)
            TriggerClientEvent('pure-delivery:client:ended', a.src)
        end
        lastSurge = nil
        World.lost()
    end)
    Whip.sayStarted()
else
    CreateThread(boot)
end
