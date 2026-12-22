local RES = GetCurrentResourceName()
local state = {}
local scooterNet
local scooterBlip
local surgeBlips, surgeKey = {}, ''
local clerks = {}
local doors = {}
local extraBlips = {}
local restBlips = {}
local markerKey, markerAt, jobBlip
local bagObj
local awayLeft
local boardOpen = false
local boardContext = 'duty'
local hudShown = false
local offerShown = nil
local offerUntil = 0
local handing = false
local wasOnDuty = false
local actPending
local nextOrderId

local function ped() return PlayerPedId() end
local function inVehicle() return GetVehiclePedIsIn(PlayerPedId(), false) ~= 0 end

local function notify(text, ntype) Bridge.notify(text, ntype) end

local function ground(v)
    local ok, z = GetGroundZFor_3dCoord(v.x, v.y, v.z + 2.0, false)
    return ok and z or v.z
end

local function loadModel(model)
    model = type(model) == 'string' and joaat(model) or model
    if not IsModelInCdimage(model) then return nil end
    RequestModel(model)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(model) and GetGameTimer() < deadline do Wait(0) end
    return HasModelLoaded(model) and model or nil
end

local function job() return state.job end
local function offer() return state.offer end

local function since() return (GetGameTimer() - (state.receivedAt or GetGameTimer())) / 1000 end

local function restLabel(x)
    if x and x.restLabel then return x.restLabel end
    local r = x and Config.Restaurants[x.rest]
    return r and r.label or '?'
end

local function isMarket(x) return x ~= nil and x.kind == 'market' and x.market ~= nil end

local function placeLabel(x)
    if isMarket(x) then return x.market.store or '?' end
    return restLabel(x)
end

local streetCache = {}
local function doorLabel(o)
    if not o then return '-' end
    if o.label and o.label ~= '' then return o.label end
    local at = o.at or o.door
    if not at then return L('door_fallback') end
    local key = ('%.0f,%.0f'):format(at.x, at.y)
    if streetCache[key] then return streetCache[key] end
    local street = GetStreetNameAtCoord(at.x, at.y, 30.0)
    local name = street and GetStreetNameFromHashKey(street) or ''
    if name == '' then name = GetLabelText(GetNameOfZone(at.x, at.y, 30.0)) end
    if name == '' or name == 'NULL' then name = L('door_fallback') end
    streetCache[key] = name
    return name
end

local marketHave = {}

local function listSummary(m)
    local parts = {}
    for i, l in ipairs(m.lines) do parts[i] = ('%dx %s'):format(l.qty, l.label) end
    return table.concat(parts, ', ')
end

local function itemCount(m)
    local n = 0
    for _, l in ipairs(m.lines) do n = n + l.qty end
    return n
end

local sound = Sounds.play

RegisterCommand(Config.Commands.sounds, function()
    if not Config.Sounds.enabled then return notify(L('sounds_disabled'), 'error') end
    Sounds.set(not Sounds.on())
    notify(Sounds.on() and L('sounds_on') or L('sounds_off', Config.Commands.sounds))
    sound('accept')
end, false)

RegisterNetEvent('pure-delivery:client:sound', function(name)
    if type(name) == 'string' then sound(name) end
end)

local KEY_NAMES = { BACK = 'Backspace', RETURN = 'Enter', SPACE = 'Space' }

local function keyLabel(command, fallback)
    local ok, button = pcall(GetControlInstructionalButton, 0, joaat(command) | 0x80000000, true)
    if ok and type(button) == 'string' and button:sub(1, 2) == 't_' then return button:sub(3) end
    return KEY_NAMES[fallback] or fallback
end

local function acceptKey() return keyLabel('pure_delivery_accept', Config.Offers.acceptKey) end
local function declineKey() return keyLabel('pure_delivery_decline', Config.Offers.declineKey) end

local function hudView()
    if not state.onDuty then return nil end
    local j = job()
    local view = { title = L('h_title'), lines = {} }
    if not j then
        view.step = state.paused and L('h_paused', Config.Commands.panel) or L('h_idle')
        view.lines[1] = { label = L('h_shift'), value = ('$%d'):format(state.earned or 0) }
        view.lines[2] = { label = L('h_count'), value = tostring(state.orders or 0) }
        if state.level then view.sub = state.level end
    elseif isMarket(j) then
        local m = j.market
        view.sub = L('h_market')
        view.step = j.phase == 'shop' and L('h_go_market', m.store) or L('h_deliver', doorLabel(j.orders[1]))
        view.stops = {}
        for i, l in ipairs(m.lines) do
            local have = math.min(marketHave[l.name] or 0, l.qty)
            view.stops[i] = { check = have >= l.qty, text = ('%dx %s'):format(l.qty, l.label), value = ('%d/%d'):format(have, l.qty) }
        end
        view.lines[1] = { label = L('h_refund'), value = ('~$%d'):format(m.estimate or 0) }
        if j.elapsed then view.timer = { label = L('h_time'), elapsed = j.elapsed + since(), par = j.parS } end
        if j.timeLeft then view.countdown = { label = L('h_left'), left = j.timeLeft - since() } end
    else
        if #j.orders > 1 then view.sub = L('h_orders', #j.orders) end
        if j.phase == 'pickup' then
            view.step = L('h_go', restLabel(j))
        else
            local nextO
            view.stops = {}
            for i, o in ipairs(j.orders) do
                if o.id == nextOrderId then nextO = o end
                if #j.orders > 1 then
                    view.stops[i] = { n = i, text = doorLabel(o), state = o.delivered and 'done' or (o.id == nextOrderId and 'next' or '') }
                end
            end
            view.step = nextO and nextO.away and L('h_away') or L('h_deliver', doorLabel(nextO))
            if j.elapsed then view.timer = { label = L('h_time'), elapsed = j.elapsed + since(), par = j.parS } end
            if j.warmS and j.elapsed then
                view.food = { label = L('h_food'), warmS = j.warmS, elapsed = j.elapsed + since(),
                    hot = L('h_food_hot'), warm = L('h_food_warm'), cold = L('h_food_cold') }
            end
        end
        if j.timeLeft then view.countdown = { label = L('h_left'), left = j.timeLeft - since() } end
    end
    if awayLeft then view.warn = L('abandon_warn', awayLeft) end
    return view
end

local function refreshHud()
    local view = hudView()
    if view or hudShown then
        SendNUIMessage({ action = 'hud', hud = view })
        hudShown = view ~= nil
    end
end

local function offerView(f)
    local base = {
        id = f.id,
        payLabel = L('o_pay'),
        pay = L('ui_pay', f.payMin, f.payMax),
        left = f.left,
        window = f.window,
        secondsFmt = L('o_seconds'),
        accept = { key = acceptKey(), label = L('o_accept') },
        decline = { key = declineKey(), label = L('o_decline') },
        badges = {},
    }
    if f.rush then base.badges[#base.badges + 1] = f.rush end
    if f.premium then base.badges[#base.badges + 1] = L('b_premium', math.floor((Config.Ratings.premiumBonus or 0) * 100 + 0.5)) end
    local seen = {}
    for _, o in ipairs(f.orders) do
        if o.surge and not seen[o.surge] then
            seen[o.surge] = true
            base.badges[#base.badges + 1] = L('b_surge', o.surge, state.surge and state.surge.bonus or 0)
        end
    end
    local eta = L('ui_eta', math.max(1, math.floor((f.parS or 0) / 60 + 0.5)))
    if isMarket(f) then
        local m = f.market
        base.kind = 'market'
        base.eyebrow = L('o_eyebrow_market')
        base.title = m.store
        base.tag = L('ui_tag_items', itemCount(m))
        base.meta = { L('o_store', (f.pickupM or 0) / 1000.0), L('o_route', (f.rideM or 0) / 1000.0), eta }
        base.stops = {}
        for i, l in ipairs(m.lines) do
            base.stops[i] = { n = ('%dx'):format(l.qty), text = l.label, value = L('o_line_price', l.qty * (l.price or 0)) }
        end
        base.note = L('o_refund', m.estimate or 0)
        return base
    end
    base.kind = 'food'
    base.eyebrow = L('o_eyebrow')
    base.title = restLabel(f)
    base.tag = #f.orders > 1 and L('ui_tag_batch', #f.orders) or nil
    base.meta = { L('o_pickup', (f.pickupM or 0) / 1000.0), L('o_route', (f.rideM or 0) / 1000.0), eta }
    base.stops = {}
    for i, o in ipairs(f.orders) do
        base.stops[i] = { n = i, text = doorLabel(o), sub = o.items, value = L('ui_km', o.meters / 1000.0) }
    end
    return base
end

local function refreshOffer()
    local f = offer()
    if f and not job() then
        if offerShown ~= f.id then
            offerShown = f.id
            offerUntil = GetGameTimer() + (f.left or 0) * 1000
            sound('offer')
            SendNUIMessage({ action = 'offer', offer = offerView(f) })
        end
    elseif offerShown then
        offerShown, offerUntil = nil, 0
        SendNUIMessage({ action = 'offer', offer = nil })
        if not actPending and state.onDuty and not job() then sound(state.paused and 'pause' or 'miss') end
    end
end

local function removeJobBlip()
    if jobBlip and DoesBlipExist(jobBlip) then RemoveBlip(jobBlip) end
    jobBlip = nil
end

local function clearExtraBlips()
    for _, b in pairs(extraBlips) do
        if DoesBlipExist(b) then RemoveBlip(b) end
    end
    extraBlips = {}
end

local function clearMarker()
    removeJobBlip()
    clearExtraBlips()

    if markerKey and markerAt and IsWaypointActive() then
        local wp = GetBlipInfoIdCoord(GetFirstBlipInfoId(8))
        if #(vec2(wp.x, wp.y) - vec2(markerAt.x, markerAt.y)) < 5.0 then SetWaypointOff() end
    end
    markerKey, markerAt = nil, nil
end

local function nameBlip(blip, text)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandSetBlipName(blip)
end

local function routeBlip(coords, scale, number)
    local b = AddBlipForCoord(coords.x + 0.0, coords.y + 0.0, (coords.z or 0.0) + 0.0)
    SetBlipSprite(b, 1)
    SetBlipColour(b, Config.Blips.routeColour or 5)
    SetBlipScale(b, scale)
    if number then ShowNumberOnBlip(b, number) end
    nameBlip(b, L('title'))
    return b
end

local function setMarker(key, coords, number)
    if IsWhip then return end
    if markerKey == key and jobBlip and DoesBlipExist(jobBlip) then return end
    removeJobBlip()
    markerKey, markerAt = key, vec3(coords.x + 0.0, coords.y + 0.0, (coords.z or 0.0) + 0.0)
    jobBlip = routeBlip(markerAt, 0.9, number)
    SetBlipRoute(jobBlip, true)
    SetBlipRouteColour(jobBlip, Config.Blips.routeColour or 5)
    SetNewWaypoint(markerAt.x, markerAt.y)

    CreateThread(function()
        for _ = 1, 6 do
            Wait(1000)
            if markerKey ~= key or IsWaypointActive() then return end
            local p = GetEntityCoords(ped())
            if #(vec2(p.x, p.y) - vec2(markerAt.x, markerAt.y)) > 40.0 then SetNewWaypoint(markerAt.x, markerAt.y) end
        end
    end)
end

local function setExtraBlips(j)
    clearExtraBlips()
    if IsWhip or #j.orders < 2 then return end
    for i, o in ipairs(j.orders) do
        if o.door and not o.delivered and o.id ~= nextOrderId then extraBlips[o.id] = routeBlip(o.door, 0.75, i) end
    end
end

local function clearSurgeBlips()
    for _, b in ipairs(surgeBlips) do
        if DoesBlipExist(b) then RemoveBlip(b) end
    end
    surgeBlips, surgeKey = {}, ''
end

local function setSurgeBlips()
    if IsWhip then return end
    local zones = state.onDuty and state.surge and state.surge.zones or {}
    local names = {}
    for i, z in ipairs(zones) do names[i] = z.label end
    local key = table.concat(names, ',')
    if key == surgeKey then return end
    clearSurgeBlips()
    surgeKey = key
    for i, z in ipairs(zones) do
        local b = AddBlipForCoord(z.x, z.y, 0.0)
        SetBlipSprite(b, 1)
        SetBlipColour(b, 1)
        SetBlipScale(b, 1.1)
        nameBlip(b, L('b_surge', z.label, state.surge.bonus))
        surgeBlips[i] = b
    end
end

local function clearScooterBlip()
    if scooterBlip and DoesBlipExist(scooterBlip) then RemoveBlip(scooterBlip) end
    scooterBlip = nil
end

local function watchScooter(netId)
    CreateThread(function()
        while state.onDuty and scooterNet == netId do
            local veh = NetworkDoesNetworkIdExist(netId) and NetToVeh(netId) or 0
            if veh ~= 0 and DoesEntityExist(veh) then
                if GetVehiclePedIsIn(ped(), false) == veh then
                    clearScooterBlip()
                else
                    local c = GetEntityCoords(veh)
                    if scooterBlip then
                        SetBlipCoords(scooterBlip, c.x, c.y, c.z)
                    else
                        scooterBlip = AddBlipForCoord(c.x, c.y, c.z)
                        SetBlipSprite(scooterBlip, 226)
                        SetBlipColour(scooterBlip, 2)
                        SetBlipScale(scooterBlip, 0.85)
                        nameBlip(scooterBlip, L('blip_scooter'))
                    end
                end
            end
            Wait(1000)
        end
        clearScooterBlip()
    end)
end

local function removeBag()
    if bagObj and DoesEntityExist(bagObj) then DeleteEntity(bagObj) end
    bagObj = nil
end

local function attachBag()
    if bagObj or not Config.BagProp then return end
    local model = loadModel(Config.BagProp)
    if not model then return end
    local p = ped()
    local c = GetEntityCoords(p)
    bagObj = CreateObject(model, c.x, c.y, c.z, false, false, false)
    SetEntityCollision(bagObj, false, false)
    AttachEntityToEntity(bagObj, p, GetPedBoneIndex(p, 57005), 0.32, 0.0, -0.05, 0.0, 270.0, 60.0, true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(model)
end

local bagThread = false
local function watchBag()
    if bagThread then return end
    bagThread = true
    CreateThread(function()
        while job() and job().phase == 'deliver' and not (IsWhip and isMarket(job())) do
            if inVehicle() or handing then removeBag() else attachBag() end
            Wait(500)
        end
        removeBag()
        bagThread = false
    end)
end

local function deletePed(p)
    if p and DoesEntityExist(p) then DeleteEntity(p) end
end

local function removeDoor(id, fade)
    local d = doors[id]
    if not d then return end
    doors[id] = nil
    if not IsWhip then Bridge.removeZoneTarget('pd_door_' .. id) end
    if d.point then d.point.remove() end
    local p = d.ped
    if not p or not DoesEntityExist(p) then return end
    if not fade then return deletePed(p) end
    CreateThread(function()
        Wait(1500)
        for a = 255, 0, -25 do
            if not DoesEntityExist(p) then return end
            SetEntityAlpha(p, a, false)
            Wait(50)
        end
        deletePed(p)
    end)
end

local function removeAllDoors(fade)
    for id in pairs(doors) do removeDoor(id, fade) end
end

local act

local function jobOrder(id)
    local j = job()
    if not j then return nil end
    for _, o in ipairs(j.orders) do
        if o.id == id then return o end
    end
end

local function customerTakes(customer)
    RequestAnimDict('mp_common')
    local deadline = GetGameTimer() + 1000
    while not HasAnimDictLoaded('mp_common') and GetGameTimer() < deadline do Wait(0) end
    if DoesEntityExist(customer) then
        TaskPlayAnim(customer, 'mp_common', 'givetake1_b', 8.0, 8.0, 1500, 0, 0, false, false, false)
    end
end

local function kerbside()
    local CU = Config.Customers
    return false -- entrega só a pé: é preciso pousar a caixa
end

local photoBusy = false

local function takeDeliveryPhoto(id)
    if photoBusy then return end
    if inVehicle() or not Dropoff.near() then notify(L('photo_back'), 'error') return end
    photoBusy = true
    if Dropoff.photo() then
        local d = doors[id]
        if d and d.ped and DoesEntityExist(d.ped) then
            TaskTurnPedToFaceEntity(d.ped, ped(), 1000)
            customerTakes(d.ped)
        end
        if act('deliver', id) then Dropoff.clear(8000) end
    end
    photoBusy = false
end

-- apaga a caixa se o pedido for cancelado, expirar ou o turno acabar
local function watchBox(jobId)
    CreateThread(function()
        while job() and job().id == jobId do
            Wait(1000)
        end
        Dropoff.clear(8000)
    end)
end

local function dropOff(id, checked)
    if handing then return end
    if inVehicle() then notify(L('photo_on_foot'), 'error') return end
    handing = true
    if not checked and not act('handover', id) then handing = false return end
    removeBag()
    if Dropoff.place() then
        if job() then watchBox(job().id) end
        local r = RPC.await('boxPlaced', id)
        if r and r.ok and r.useApp then
            notify(L('photo_open_app'))
        elseif r and r.ok then
            takeDeliveryPhoto(id)
        end
    else
        notify(L('handover_cancel'), 'error')
    end
    handing = false
end

RegisterNetEvent('pure-delivery:client:dropoff', function(id) dropOff(id, true) end)

RegisterNetEvent('pure-delivery:client:photo', function(id)
    if GetResourceState('whip_phone') == 'started' then exports.whip_phone:Close() end
    Wait(700)
    takeDeliveryPhoto(id)
end)

local loanNet

RegisterNetEvent('pure-delivery:client:loan', function(netId)
    loanNet = netId
    if not netId then return end
    CreateThread(function()
        local blip
        while loanNet == netId do
            local veh = NetworkDoesNetworkIdExist(netId) and NetToVeh(netId) or 0
            if veh ~= 0 and DoesEntityExist(veh) then
                local p = GetEntityCoords(veh)
                if not blip then
                    blip = AddBlipForCoord(p.x, p.y, p.z)
                    SetBlipSprite(blip, 226)
                    SetBlipColour(blip, 2)
                    SetBlipScale(blip, 0.85)
                    BeginTextCommandSetBlipName('STRING')
                    AddTextComponentSubstringPlayerName(L('blip_scooter'))
                    EndTextCommandSetBlipName(blip)
                end
                SetBlipCoords(blip, p.x, p.y, p.z)
            end
            Wait(1000)
        end
        if blip then RemoveBlip(blip) end
    end)
end)

-- Devolver a mota num dos lugares de estacionamento.
CreateThread(function()
    while true do
        local wait = 1000
        local netId = loanNet
        if state.onDuty then netId = state.mode == 'scooter' and state.netId or nil end
        if netId and NetworkDoesNetworkIdExist(netId) then
            local veh = NetToVeh(netId)
            local me = GetEntityCoords(ped())
            local spots = { Config.JobCenter.scooter }
            for _, spot in ipairs(Config.ScooterSpots or {}) do spots[#spots + 1] = spot end
            for _, spot in ipairs(spots) do
                if veh ~= 0 and #(me - vec3(spot.x, spot.y, spot.z)) < 25.0 then
                    wait = 0
                    DrawMarker(1, spot.x, spot.y, spot.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.5, 1.5, 0.3,
                        22, 163, 74, 120, false, false, 2, false, nil, nil, false)
                    local parked = GetEntityCoords(veh)
                    if not inVehicle() and #(parked.xy - spot.xy) <= (Config.Return and Config.Return.radius or 8.0)
                        and #(me - parked) < 4.0 then
                        BeginTextCommandDisplayHelp('STRING')
                        AddTextComponentSubstringPlayerName(L('return_prompt'))
                        EndTextCommandDisplayHelp(0, false, false, -1)
                        if IsControlJustPressed(0, 38) and act('returnScooter') then scooterNet = nil end
                        break
                    end
                end
            end
        end
        Wait(wait)
    end
end)

local function deliverOptions(id)
    local o0 = jobOrder(id)
    return { {
        name = 'pd_deliver', icon = 'fa-solid fa-bag-shopping', label = o0 and o0.away and L('t_leave') or L('t_deliver'),
        distance = kerbside() and 7.0 or 2.0,
        canInteract = function()
            local j, o = job(), jobOrder(id)
            local open = j ~= nil and (j.phase == 'deliver' or (isMarket(j) and j.phase == 'shop'))
            local fromCar = inVehicle()
            if fromCar and not (kerbside() and o and not o.away) then return false end
            if not fromCar and o and #(GetEntityCoords(ped()) - vec3(o.door.x, o.door.y, o.door.z)) > 3.0 then return false end
            return not handing and open and o ~= nil and not o.delivered
        end,
        onSelect = function() dropOff(id) end,
    } }
end

local function spawnCustomer(id)
    local d = doors[id]
    if not d or d.ped then return end
    local o = jobOrder(id)
    if o and o.away then return end
    local model = loadModel(Config.CustomerModels[math.random(#Config.CustomerModels)])
    d = doors[id]
    if not model or not d or not d.near or d.ped then return end
    local door = d.coords
    local heading = door.w or 0.0
    if heading == 0.0 then

        local p = GetEntityCoords(ped())
        heading = GetHeadingFromVector_2d(p.x - door.x, p.y - door.y)
    end
    local cp = CreatePed(4, model, door.x, door.y, ground(door), heading, false, true)
    SetEntityInvincible(cp, true)
    SetBlockingOfNonTemporaryEvents(cp, true)
    FreezeEntityPosition(cp, true)
    SetModelAsNoLongerNeeded(model)
    d.ped = cp
end

local function addDoor(id, door)
    if doors[id] then return end
    local d = { coords = door }
    doors[id] = d
    if not IsWhip then Bridge.addZoneTarget('pd_door_' .. id, vec3(door.x, door.y, door.z), 1.2, deliverOptions(id)) end
    d.point = Points.new({
        coords = vec3(door.x, door.y, door.z), distance = 45.0,
        onEnter = function()
            d.near = true
            spawnCustomer(id)
        end,
        onExit = function()
            d.near = false
            deletePed(d.ped)
            d.ped = nil
        end,
    })
end

RegisterNetEvent('pure-delivery:client:handing', function(id, fromCar)
    local d = doors[id]
    local customer = d and d.ped
    if not customer or not DoesEntityExist(customer) then return end
    local veh = GetVehiclePedIsIn(ped(), false)
    if fromCar and veh ~= 0 then
        FreezeEntityPosition(customer, false)
        TaskGoToEntity(customer, veh, 6000, 1.5, 1.0, 0, 0)
    else
        TaskTurnPedToFaceEntity(customer, ped(), 1000)
    end
end)

RegisterNetEvent('pure-delivery:client:handed', function(id, ok)
    local d = doors[id]
    local customer = d and d.ped
    if ok and customer and DoesEntityExist(customer) then customerTakes(customer) end
    sound(ok and 'paid' or 'fail')
end)

local function readCounts(m)
    local changed = false
    for _, l in ipairs(m.lines) do
        local n = Bridge.itemCount(l.name)
        if n == nil then return nil end
        if marketHave[l.name] ~= n then marketHave[l.name], changed = n, true end
    end
    return changed
end

local function listComplete(m)
    for _, l in ipairs(m.lines) do
        if (marketHave[l.name] or 0) < l.qty then return false end
    end
    return true
end

local function serverCounts(m)
    local r = RPC.await('marketCounts')
    if type(r) ~= 'table' then return false end
    local changed = false
    for _, l in ipairs(m.lines) do
        local n = tonumber(r[l.name]) or 0
        if marketHave[l.name] ~= n then marketHave[l.name], changed = n, true end
    end
    return changed
end

local marketThread = false
local readyAskedAt = 0
local function watchMarket()
    if marketThread then return end
    marketThread = true
    readyAskedAt = GetGameTimer() - 3000
    CreateThread(function()
        local tick = 0
        while true do
            local j = job()
            if not isMarket(j) then break end
            tick = tick + 1
            local changed = readCounts(j.market)
            if changed == nil and tick % 3 == 1 then changed = serverCounts(j.market) end
            if changed then refreshHud() end
            local pos = GetEntityCoords(ped())
            local atStore = j.visited or #(vec2(pos.x, pos.y) - vec2(j.market.coords.x, j.market.coords.y)) <= (Config.Market.visitRadius or 12.0)
            if j.phase == 'shop' and atStore and listComplete(j.market) and GetGameTimer() - readyAskedAt > 4000 then
                readyAskedAt = GetGameTimer()
                act('marketReady')
            end
            Wait(1000)
        end
        marketHave = {}
        marketThread = false
    end)
end

local function setMarketDoorBlip(j)
    if IsWhip then return end
    local o = j.orders[1]
    if not o or not o.door or o.delivered then return clearExtraBlips() end
    if extraBlips[o.id] and DoesBlipExist(extraBlips[o.id]) then return end
    clearExtraBlips()
    extraBlips[o.id] = routeBlip(o.door, 0.75)
end

local function clearJob()
    clearMarker()
    removeAllDoors(false)
    removeBag()
    awayLeft = nil
    scooterNet = nil
    nextOrderId = nil
    clearSurgeBlips()
    clearScooterBlip()
end

local function pickNext(j)
    local cur = nextOrderId and jobOrder(nextOrderId)
    if cur and cur.door and not cur.delivered then return cur end
    local p = GetEntityCoords(ped())
    local best, bestD
    for _, o in ipairs(j.orders) do
        if o.door and not o.delivered then
            local dd = #(vec2(p.x, p.y) - vec2(o.door.x, o.door.y))
            if not bestD or dd < bestD then best, bestD = o, dd end
        end
    end
    return best
end

local function syncDoors(j)
    local open = {}
    for _, o in ipairs(j.orders) do
        if o.door and not o.delivered then
            open[o.id] = true
            addDoor(o.id, o.door)
        end
    end
    for id in pairs(doors) do
        if not open[id] then removeDoor(id, true) end
    end
end

local function prepareScooter(netId)
    CreateThread(function()
        local tries = 0
        while not NetworkDoesNetworkIdExist(netId) and tries < 50 do Wait(100) tries = tries + 1 end
        if not NetworkDoesNetworkIdExist(netId) then return end
        local veh = NetToVeh(netId)
        if veh == 0 then return end
        tries = 0
        while not NetworkHasControlOfEntity(veh) and tries < 20 do
            NetworkRequestControlOfEntity(veh)
            Wait(100)
            tries = tries + 1
        end
        local col = Config.Vehicle.colours
        if col and col.primary then SetVehicleCustomPrimaryColour(veh, col.primary[1], col.primary[2], col.primary[3]) end
        if col and col.secondary then SetVehicleCustomSecondaryColour(veh, col.secondary[1], col.secondary[2], col.secondary[3]) end
        SetVehicleOnGroundProperly(veh)
        Bridge.setFuel(veh, Config.Vehicle.fuel or 100.0)
    end)
end

local function applyState(newState)
    local prevJob = job()
    state = newState or {}
    state.receivedAt = GetGameTimer()
    if not state.onDuty then
        clearJob()
        refreshHud()
        refreshOffer()
        if wasOnDuty and not IsWhip then DutyBag.restore() end
        wasOnDuty = false
        return
    end
    if not wasOnDuty and not IsWhip then DutyBag.wear() end
    wasOnDuty = true

    setSurgeBlips()
    if not IsWhip and state.netId and state.netId ~= scooterNet then
        scooterNet = state.netId
        prepareScooter(state.netId)
        watchScooter(state.netId)
    end

    local j = job()
    if not actPending then
        if prevJob and not j and not (IsWhip and (prevJob.phase == 'deliver' or isMarket(prevJob))) then
            sound('fail')
        elseif j and prevJob and prevJob.id == j.id and isMarket(j) and j.phase == 'shop' and j.visited
            and not prevJob.visited and not listComplete(j.market) then
            sound('pickup')
        end
    end
    if not j then
        clearMarker()
        nextOrderId = nil
        local finished = prevJob and (prevJob.phase == 'deliver' or isMarket(prevJob))
        removeAllDoors(finished)
        removeBag()
    elseif j.phase == 'pickup' then
        removeAllDoors(false)
        nextOrderId = nil
        local rest = Config.Restaurants[j.rest]
        if rest then setMarker('rest:' .. j.id, rest.front) end
        clearExtraBlips()
    elseif isMarket(j) and j.phase == 'shop' then
        syncDoors(j)
        nextOrderId = j.orders[1] and j.orders[1].id or nil
        setMarker('store:' .. j.id, j.market.coords)
        setMarketDoorBlip(j)
        watchMarket()
    else
        syncDoors(j)
        if prevJob and prevJob.id ~= j.id then nextOrderId = nil end
        local n = pickNext(j)
        nextOrderId = n and n.id or nil
        if n then
            local number
            for i, o in ipairs(j.orders) do if o.id == n.id then number = i end end
            setMarker('door:' .. n.id, n.door, #j.orders > 1 and number or nil)
        end
        setExtraBlips(j)
        watchBag()
        if isMarket(j) then watchMarket() end
    end
    refreshHud()
    refreshOffer()
end

local ACT_SOUNDS = {
    clockOn = 'signon', clockOff = 'signoff', accept = 'accept', decline = 'decline', abandon = 'fail',
    pickup = 'pickup', marketReady = 'pickup', deliver = 'paid',
}

function act(name, ...)
    actPending = name
    local r, why = RPC.await(name, ...)
    if type(r) ~= 'table' then
        if name ~= 'marketReady' and why ~= 'busy' then notify(type(why) == 'string' and why or L('no_answer'), 'error') end
        r = nil
    end
    if r and r.err then notify(r.err, 'error') end
    if r and r.state then applyState(r.state) end
    actPending = nil
    if r and r.ok then
        local s = ACT_SOUNDS[name]
        if name == 'pause' then s = state.paused and 'pause' or 'resume' end
        if s then sound(s) end
    elseif r and r.err and (name == 'handover' or name == 'deliver') then
        sound('fail')
    end
    return r and r.ok
end

local function orderCard(o, tags)
    return {
        id = o.id,
        title = doorLabel(o),
        tags = tags or {},
        meta = { L('ui_km', (o.meters or 0) / 1000.0), L('ui_tip'), o.items },
        pay = L('ui_pay', o.payMin or 0, o.payMax or 0),
    }
end

local function streakPct()
    return math.floor(math.min((state.streak or 0) * Config.Pay.streakStep, Config.Pay.streakCap) * 100 + 0.5)
end

local function boardView()
    local view = {
        eyebrow = L('ui_eyebrow'), title = boardContext == 'center' and L('ui_center') or L('ui_title'),
        stats = {}, actions = {}, closeLabel = L('ui_close'),
    }

    if not state.onDuty then
        view.stats[1] = { label = L('ui_deliveries'), value = tostring(state.deliveries or 0) }
        view.stats[2] = { label = L('ui_today'), value = ('$%d'):format(state.today or 0) }
        view.stats[3] = { label = L('ui_total'), value = ('$%d'):format(state.total or 0) }
        view.empty = L('ui_offduty_note', state.deposit or 0)
        if state.allowOwn ~= false then view.actions[1] = { id = 'clockOnOwn', label = L('ui_start_own') } end
        view.actions[#view.actions + 1] = { id = 'clockOnScooter', label = L('ui_start_scooter'), main = true }
        view.actions[#view.actions + 1] = { id = 'payTo', label = L(state.payTo == 'cash' and 'ui_pay_cash' or 'ui_pay_bank') }
        return view
    end

    view.stats[1] = { label = L('ui_earned'), value = ('$%d'):format(state.earned or 0) }
    view.stats[2] = { label = L('ui_deliveries'), value = tostring(state.orders or 0) }
    view.stats[3] = { label = L('ui_streak'), value = ('+%d%%'):format(streakPct()) }
    if state.rating then view.stats[4] = { label = L('ui_rating'), value = ('%.1f ★'):format(state.rating) } end

    local j, f = job(), offer()
    if isMarket(j) then
        local o = j.orders[1] or {}
        local tag = j.phase == 'shop' and { text = L('ui_tag_shopping') } or { text = L('ui_tag_list_done'), warn = true }
        local card = orderCard(o, { tag })
        card.meta = { L('ui_km', (o.meters or 0) / 1000.0), L('ui_tip'), L('ui_refund', j.market.estimate or 0), listSummary(j.market) }
        view.sectionLabel = L('ui_current_market', placeLabel(j))
        view.cards = { card }
        view.actions[1] = { id = 'abandon', label = L('ui_abandon'), danger = true }
        view.actions[2] = { id = 'clockOff', label = L('ui_stop') }
    elseif isMarket(f) and not j then
        local o = f.orders[1] or {}
        local card = orderCard(o, { { text = L('ui_tag_items', itemCount(f.market)) } })
        card.meta = { L('ui_km', (o.meters or 0) / 1000.0), L('ui_tip'), L('ui_refund', f.market.estimate or 0), listSummary(f.market) }
        view.sectionLabel = L('ui_offer_market', placeLabel(f))
        view.cards = { card }
        view.actions[1] = { id = 'decline', label = L('ui_decline') }
        view.actions[2] = { id = 'accept', label = L('ui_accept'), main = true }
    elseif j then
        view.sectionLabel = L('ui_current', restLabel(j))
        view.cards = {}
        for i, o in ipairs(j.orders) do
            local tags = {}
            if o.delivered then tags[1] = { text = L('ui_tag_done') }
            elseif o.id == nextOrderId then tags[1] = { text = L('ui_tag_next'), warn = true } end
            view.cards[i] = orderCard(o, tags)
            view.cards[i].done = o.delivered or nil
        end
        view.actions[1] = { id = 'abandon', label = L('ui_abandon'), danger = true }
        view.actions[2] = { id = 'clockOff', label = L('ui_stop') }
    elseif f then
        view.sectionLabel = L('ui_offer', restLabel(f))
        view.cards = {}
        for i, o in ipairs(f.orders) do view.cards[i] = orderCard(o) end
        view.actions[1] = { id = 'decline', label = L('ui_decline') }
        view.actions[2] = { id = 'accept', label = L('ui_accept'), main = true }
    else
        view.empty = state.paused and L('ui_paused_note') or L('ui_waiting', acceptKey(), declineKey())
        if state.surge and not state.paused then
            view.empty = view.empty .. '\n\n' .. L('ui_surge', table.concat(state.surge.names, ', '), state.surge.bonus)
        end
        view.actions[1] = { id = 'clockOff', label = L('ui_stop') }
        view.actions[2] = { id = 'pause', label = state.paused and L('ui_resume') or L('ui_pause'), main = state.paused == true }
        view.actions[3] = state.mode == 'own' and { id = 'newScooter', label = L('ui_new_scooter') }
            or { id = 'payTo', label = L(state.payTo == 'cash' and 'ui_pay_cash' or 'ui_pay_bank') }
    end
    return view
end

local function historyView(h)
    local view = { eyebrow = L('ui_eyebrow'), title = L('ui_history'), stats = {}, actions = {}, closeLabel = L('ui_close'), history = {} }
    local hv = view.history
    local week = 0
    hv.chart = {}
    local top = 1
    for _, d in ipairs(h.days or {}) do top = math.max(top, d.value) week = week + d.value end
    for i, d in ipairs(h.days or {}) do hv.chart[i] = { label = d.label, value = ('$%d'):format(d.value), pct = d.value / top } end
    hv.chartTitle = L('hi_week')
    view.stats[1] = { label = L('hi_week'), value = ('$%d'):format(week) }
    view.stats[2] = { label = L('hi_best'), value = tostring(h.bestStreak or 0) }
    if h.rating then view.stats[3] = { label = L('ui_rating'), value = ('%.1f ★'):format(h.rating) } end
    if h.level then
        local lv = h.level
        hv.level = {
            label = ('%s · %s'):format(L('ui_level'), lv.label),
            text = lv.to and L('hi_xp', lv.xp, lv.to, lv.next) or L('hi_xp_max', lv.xp),
            pct = lv.to and math.max(0, math.min(1, (lv.xp - lv.from) / math.max(1, lv.to - lv.from))) or 1,
        }
    end
    hv.lastTitle = L('hi_last')
    hv.rows = {}
    for i, r in ipairs(h.rows or {}) do
        if i > 12 then break end
        hv.rows[i] = { title = r.place or '?', sub = r.stars and ('%g ★'):format(r.stars) or nil, value = ('$%d'):format(r.pay or 0) }
    end
    hv.none = L('hi_none')
    if h.leaders then
        hv.leadersTitle = L('hi_leaders')
        hv.leaders = {}
        for i, r in ipairs(h.leaders) do
            hv.leaders[i] = { rank = i, name = r.name or '?', sub = L('ui_deliveries') .. ' ' .. (r.count or 0), value = ('$%d'):format(r.earned or 0), me = r.me }
        end
    end
    view.actions[1] = { id = 'back', label = L('ui_back') }
    return view
end

local function closeBoard()
    boardOpen = false
    Screen.take('board', false)
    SendNUIMessage({ action = 'closeBoard' })
end

local historyOpen = false
local maybeTutorial
local function renderBoard()
    if boardOpen and not historyOpen then
        local v = boardView()
        if Config.History and Config.History.enabled then
            table.insert(v.actions, 1, { id = 'history', label = L('ui_history') })
        end
        SendNUIMessage({ action = 'board', view = v })
    end
end

local function openBoard(context)
    if boardOpen or Admin.isOpen() or not Bridge.inputFree() then return end
    local st = RPC.await('state')
    if type(st) ~= 'table' or st.ok == false or boardOpen then return end
    boardContext = context
    applyState(st)
    boardOpen = true
    Screen.take('board', true)
    renderBoard()
end

local function markCenter()
    local c = Config.JobCenter.ped
    SetNewWaypoint(c.x, c.y)
    notify(L('go_to_center'))
end

RegisterCommand(Config.Commands.panel, function()
    if state.onDuty then return openBoard('duty') end
    local p = GetEntityCoords(ped())
    if #(vec2(p.x, p.y) - Config.JobCenter.ped.xy) <= Config.JobCenter.radius then return openBoard('center') end
    markCenter()
end, false)

RegisterNetEvent('pure-delivery:client:openBoard', function(context)
    openBoard(context == 'center' and 'center' or 'duty')
end)

RegisterNetEvent('pure-delivery:client:waypoint', function(x, y)
    if type(x) == 'number' and type(y) == 'number' then SetNewWaypoint(x + 0.0, y + 0.0) end
end)

local function lookRot(from, to)
    local d = to - from
    local pitch = math.deg(math.atan(d.z, math.sqrt(d.x * d.x + d.y * d.y)))
    return vector3(pitch, 0.0, GetHeadingFromVector_2d(d.x, d.y))
end

local function rideOut(netId)
    if not Config.Vehicle.intro or not netId then return end
    local deadline = GetGameTimer() + 4000
    while not NetworkDoesNetworkIdExist(netId) and GetGameTimer() < deadline do Wait(100) end
    local veh = NetworkDoesNetworkIdExist(netId) and NetToVeh(netId) or 0
    if veh == 0 or not DoesEntityExist(veh) then return end
    local p = ped()
    Screen.cover('intro', true)
    Cinema.start()
    local vpos = GetEntityCoords(veh)

    if #(GetEntityCoords(p) - vpos) > 9.0 then
        local start = GetEntityCoords(p)
        local cam = GetOffsetFromEntityInWorldCoords(p, 1.4, 2.8, 0.5)
        TaskGoStraightToCoord(p, vpos.x, vpos.y, vpos.z, 1.0, 8000, GetHeadingFromVector_2d(vpos.x - start.x, vpos.y - start.y), 0.5)
        Cinema.still(cam, lookRot(cam, start + vector3(0.0, 0.0, 0.3)), 45.0)
        Wait(1800)
        DoScreenFadeOut(350)
        local fadeBy = GetGameTimer() + 2000
        while not IsScreenFadedOut() and GetGameTimer() < fadeBy do Wait(0) end
        local stand = GetOffsetFromEntityInWorldCoords(veh, -1.4, -2.4, 0.0)
        local ok, gz = GetGroundZFor_3dCoord(stand.x, stand.y, stand.z + 2.0, false)
        ClearPedTasksImmediately(p)
        SetEntityCoords(p, stand.x, stand.y, ok and gz or stand.z, false, false, false, false)
        SetEntityHeading(p, GetHeadingFromVector_2d(vpos.x - stand.x, vpos.y - stand.y))
    end

    local target = vpos + vector3(0.0, 0.0, 0.5)
    local a = GetOffsetFromEntityInWorldCoords(veh, 3.2, 3.4, 1.1)
    local b = GetOffsetFromEntityInWorldCoords(veh, 1.9, 2.3, 0.7)
    Cinema.path({ pos = a, rot = lookRot(a, target), fov = 42.0 }, { pos = b, rot = lookRot(b, target), fov = 36.0 }, 5000)
    if IsScreenFadedOut() then DoScreenFadeIn(400) end
    TaskEnterVehicle(p, veh, 8000, -1, 1.0, 1, 0)
    local untilAt = GetGameTimer() + 8000
    while GetGameTimer() < untilAt and not IsPedInVehicle(p, veh, false) do Wait(100) end
    Wait(500)
    Cinema.stop()
    Screen.cover('intro', false)
    if IsScreenFadedOut() then DoScreenFadeIn(300) end
end

RegisterNUICallback('action', function(data, cb)
    cb(1)
    local id = data and data.action
    if id == 'close' then historyOpen = false closeBoard() return end
    if id == 'history' then
        local h = RPC.await('history')
        if type(h) == 'table' and h.days then
            historyOpen = true
            SendNUIMessage({ action = 'board', view = historyView(h) })
        end
        return
    end
    if id == 'back' then historyOpen = false renderBoard() return end
    if id == 'clockOnScooter' then
        if act('clockOn', 'scooter') then
            closeBoard()
            CreateThread(function()
                rideOut(state.netId)
                maybeTutorial()
            end)
            return
        end
    elseif id == 'clockOnOwn' then
        if act('clockOn', 'own') then closeBoard() maybeTutorial() return end
    elseif id == 'clockOff' then
        if act('clockOff') then closeBoard() return end
    elseif id == 'accept' then
        local f = offer()
        if f and act('accept', f.id) then closeBoard() return end
    elseif id == 'decline' then
        local f = offer()
        if f then act('decline', f.id) end
    elseif id == 'newScooter' then
        act('newScooter')
    elseif id == 'payTo' then
        act('payTo')
    elseif id == 'pause' then
        act('pause')
    elseif id == 'abandon' then
        act('abandon')
    end
    renderBoard()
end)

RegisterCommand('pure_delivery_accept', function()
    local f = offer()
    if not f or job() or GetGameTimer() > offerUntil + 1500 then return end
    if not Bridge.inputFree() and not boardOpen then return end
    act('accept', f.id)
    renderBoard()
end, false)

RegisterCommand('pure_delivery_decline', function()
    local f = offer()
    if not f or job() then return end
    if not Bridge.inputFree() and not boardOpen then return end
    act('decline', f.id)
    renderBoard()
end, false)

local center = { ped = nil, point = nil, blip = nil, at = nil }

local function removeCenterPed()
    local p = center.ped
    center.ped = nil
    if p and DoesEntityExist(p) then
        Bridge.removeEntityTarget(p)
        DeleteEntity(p)
    end
end

local function spawnClerk(model, at)
    local p = CreatePed(4, model, at.x, at.y, ground(at), at.w or 0.0, false, true)
    FreezeEntityPosition(p, true)
    SetEntityInvincible(p, true)
    SetBlockingOfNonTemporaryEvents(p, true)
    TaskStartScenarioInPlace(p, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    SetModelAsNoLongerNeeded(model)
    return p
end

local function buildCenter()
    if IsWhip then return end
    local jc = Config.JobCenter
    local at = jc.ped
    if center.at and center.at == at and center.point then return end
    if center.point then center.point.remove() end
    removeCenterPed()
    if center.blip and DoesBlipExist(center.blip) then RemoveBlip(center.blip) end
    center.at = at

    local bl = jc.blip
    if bl and bl.enabled ~= false then
        local b = AddBlipForCoord(at.x, at.y, at.z)
        SetBlipSprite(b, bl.sprite or 478)
        SetBlipColour(b, bl.colour or 0)
        SetBlipScale(b, bl.scale or 0.8)
        SetBlipAsShortRange(b, true)
        nameBlip(b, jc.label or L('ui_center'))
        center.blip = b
    end

    local wanted = false
    center.point = Points.new({
        coords = vec3(at.x, at.y, at.z),
        distance = 70.0,
        onEnter = function()
            wanted = true
            if center.ped then return end
            local model = loadModel(jc.model or Config.ClerkModel)
            if not model or not wanted or center.ped or center.at ~= at then return end
            local p = spawnClerk(model, at)
            Bridge.addEntityTarget(p, { {
                name = 'pd_center', icon = 'fa-solid fa-motorcycle', label = L('t_center'), distance = 2.5,
                onSelect = function() openBoard('center') end,
            } })
            center.ped = p
        end,
        onExit = function()
            wanted = false
            removeCenterPed()
        end,
    })
end

local function clerkOptions(restIdx)
    return {
        {
            name = 'pd_collect', icon = 'fa-solid fa-bag-shopping', label = L('t_collect'), distance = 2.5,
            canInteract = function() local j = job() return j ~= nil and j.phase == 'pickup' and j.rest == restIdx end,
            onSelect = function() act('pickup') end,
        },
        {
            name = 'pd_post', icon = 'fa-solid fa-receipt', label = L('t_post'), distance = 2.5,
            canInteract = function()
                local PR = Config.PlayerRestaurants
                local r = Config.Restaurants[restIdx]
                return PR and PR.enabled and r and r.job ~= nil and Bridge.jobName() == r.job
            end,
            onSelect = function()
                local res = RPC.await('postOrder', restIdx)
                if res and res.ok then notify(res.msg, 'success') elseif res and res.err then notify(res.err, 'error') end
            end,
        },
        {
            name = 'pd_where', icon = 'fa-solid fa-circle-info', label = L('t_where'), distance = 2.5,
            canInteract = function() return not state.onDuty end,
            onSelect = markCenter,
        },
    }
end

local clerkWanted, restPoints = {}, {}

local function removeClerk(i)
    clerkWanted[i] = false
    local p = clerks[i]
    clerks[i] = nil
    if p and DoesEntityExist(p) then
        Bridge.removeEntityTarget(p)
        DeleteEntity(p)
    end
end

local function addRestaurantPoint(i, rest)
    restPoints[i] = Points.new({
        coords = vec3(rest.front.x, rest.front.y, rest.front.z),
        distance = 70.0,
        onEnter = function()
            clerkWanted[i] = true
            if clerks[i] then return end
            local model = loadModel(Config.ClerkModel)
            if not model or not clerkWanted[i] or clerks[i] then return end
            local p = spawnClerk(model, rest.front)
            Bridge.addEntityTarget(p, clerkOptions(i))
            clerks[i] = p
        end,
        onExit = function() removeClerk(i) end,
    })
end

local function buildRestaurants()
    if IsWhip then return end
    for i, point in pairs(restPoints) do
        point.remove()
        removeClerk(i)
    end
    restPoints = {}
    for _, b in ipairs(restBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    restBlips = {}
    local rb = Config.Blips.restaurants
    for i, rest in ipairs(Config.Restaurants) do
        if not rest.removed then
            addRestaurantPoint(i, rest)
            local wantBlip = rest.blip
            if wantBlip == nil then wantBlip = rb and rb.enabled end
            if wantBlip then
                local b = AddBlipForCoord(rest.front.x, rest.front.y, rest.front.z)
                SetBlipSprite(b, rb.sprite or 52)
                SetBlipColour(b, rb.colour or 2)
                SetBlipScale(b, rb.scale or 0.7)
                SetBlipAsShortRange(b, true)
                nameBlip(b, rest.label)
                restBlips[#restBlips + 1] = b
            end
        end
    end
end

local function takeLocations(data)
    if type(data) ~= 'table' or type(data.restaurants) ~= 'table' then return false end
    Config.Restaurants = data.restaurants
    if type(data.jobCenter) == 'table' and data.jobCenter.ped then
        Config.JobCenter.ped = data.jobCenter.ped
        Config.JobCenter.scooter = data.jobCenter.scooter or Config.JobCenter.scooter
    end
    return true
end

RegisterNetEvent('pure-delivery:client:locations', function(data)
    if not takeLocations(data) then return end
    buildRestaurants()
    buildCenter()
    if state.onDuty and job() then
        markerKey = nil
        local receivedAt = state.receivedAt
        applyState(state)
        state.receivedAt = receivedAt
        refreshHud()
    end
end)

RegisterNetEvent('pure-delivery:client:state', function(newState)
    applyState(newState)
    renderBoard()
end)

RegisterNetEvent('pure-delivery:client:phone', function(title, body)
    if type(title) == 'string' and type(body) == 'string' then Bridge.phoneNotify(title, body) end
end)

RegisterNetEvent('pure-delivery:client:notify', function(text, ntype)
    if type(text) == 'string' then notify(text, ntype) end
end)

local function ended(byServer)
    if byServer and state.onDuty and actPending ~= 'clockOff' then sound('fail') end
    state = {}
    clearJob()
    if boardOpen then closeBoard() end
    refreshHud()
    refreshOffer()
    DutyBag.restore()
    wasOnDuty = false
end

RegisterNetEvent('pure-delivery:client:ended', function() ended(true) end)

RegisterNetEvent('pure-delivery:client:summary', function(d)
    if type(d) ~= 'table' then return end
    local items = {
        { label = L('sum_orders'), value = tostring(d.orders or 0) },
        { label = L('sum_earned'), value = ('$%d'):format(d.earned or 0) },
        { label = L('sum_tips'), value = ('$%d'):format(d.tips or 0) },
        { label = L('sum_best'), value = tostring(d.best or 0) },
        { label = L('sum_time'), value = L('ui_eta', d.minutes or 0):gsub('~', '') },
    }
    if d.stars then items[#items + 1] = { label = L('sum_stars'), value = ('%.1f ★'):format(d.stars) } end
    SendNUIMessage({ action = 'summary', title = L('sum_title'), items = items, seconds = Config.Summary.seconds or 12 })
end)

maybeTutorial = function()
    if not Config.Tutorial or not Config.Tutorial.enabled or GetResourceKvpInt('tutorial_done') == 1 then return end
    Screen.take('tutorial', true)
    SendNUIMessage({ action = 'tutorial', next = L('tut_next'), done = L('tut_done'), steps = {
        { title = L('tut_1_t'), body = L('tut_1_b', acceptKey(), declineKey()) },
        { title = L('tut_2_t'), body = L('tut_2_b') },
        { title = L('tut_3_t'), body = L('tut_3_b') },
        { title = L('tut_4_t'), body = L('tut_4_b', Config.Commands.panel) },
    } })
end

RegisterNUICallback('tutorialDone', function(_, cb)
    cb(1)
    SetResourceKvpInt('tutorial_done', 1)
    Screen.take('tutorial', false)
end)

RegisterNetEvent('pure-delivery:client:away', function(left)
    awayLeft = type(left) == 'number' and left or nil
    refreshHud()
end)

CreateThread(function()
    while true do
        Wait(1000)
        if offerShown and GetGameTimer() > offerUntil + 3000 then
            offerShown, offerUntil = nil, 0
            SendNUIMessage({ action = 'offer', offer = nil })
            if not actPending and not job() then sound('miss') end
        end
    end
end)

if IsWhip then
    Whip.onConfigChanged('Locale', function()
        refreshHud()
        renderBoard()
    end)
else
    local configDefaults = Settings.snapshot()
    local function applySettings(map)
        Settings.restore(configDefaults)
        Settings.apply(map)
    end
    applySettings(GlobalState['pure-delivery:settings'])

    AddStateBagChangeHandler('pure-delivery:settings', 'global', function(_, _, value)
        applySettings(value)
        center.at = nil
        buildRestaurants()
        buildCenter()
        refreshHud()
        renderBoard()
    end)
end

local function refresh()
    takeLocations(RPC.await('locations'))
    buildRestaurants()
    buildCenter()
    local st = RPC.await('state')
    if type(st) == 'table' and st.onDuty then applyState(st) end
end

CreateThread(function()
    Bridge.init()
    RegisterKeyMapping('pure_delivery_accept', L('key_accept'), 'keyboard', Config.Offers.acceptKey)
    RegisterKeyMapping('pure_delivery_decline', L('key_decline'), 'keyboard', Config.Offers.declineKey)
    if Bridge.target == 'prompt' then
        RegisterKeyMapping('pure_delivery_interact', L('key_interact'), 'keyboard', 'E')
    end
    TriggerEvent('chat:addSuggestion', '/' .. Config.Commands.panel, L('panel_help'))
    TriggerEvent('chat:addSuggestion', '/' .. Config.Commands.sounds, L('sounds_help'))
    Bridge.onLogout(function() if state.onDuty then ended() end end)
    Bridge.onLogin(function()
        DutyBag.repair()
        if IsWhip then CreateThread(refresh) end
    end)
    DutyBag.repair()
    refresh()
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= RES then return end
    clearJob()
    for i, p in pairs(clerks) do
        deletePed(p)
        clerks[i] = nil
    end
    removeCenterPed()
    if center.blip and DoesBlipExist(center.blip) then RemoveBlip(center.blip) end
    for _, b in ipairs(restBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    DutyBag.restore()
    if Screen.has('intro') then Cinema.stop() end
    if Screen.any() then SetNuiFocus(false, false) end
end)
