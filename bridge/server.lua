Bridge = { framework = 'standalone', inventory = 'none', keys = 'none' }

local core
local loadedFns, unloadedFns = {}, {}

local function started(res) local s = GetResourceState(res) return s == 'started' or s == 'starting' end
local function call(fn, ...) local ok, r = pcall(fn, ...) if ok then return r end end
local function fire(list, src) for _, fn in ipairs(list) do call(fn, src) end end

local function detectFramework()
    local f = Config.Framework or 'auto'
    if f ~= 'auto' and f ~= 'whip' then return f end
    if started('qbx_core') then return 'qbx' end
    if started('qb-core') then return 'qb' end
    if started('es_extended') then return 'esx' end
    if started('ox_core') then return 'ox' end
    return 'standalone'
end

local function detectInventory()
    local i = Config.Inventory or 'auto'
    if i ~= 'auto' then return i end
    if started('ox_inventory') then return 'ox_inventory' end
    if started('qs-inventory') then return 'qs-inventory' end
    if Bridge.framework == 'qb' or Bridge.framework == 'qbx' or Bridge.framework == 'esx' then return 'framework' end
    return 'none'
end

local KEY_RESOURCES = { 'qbx_vehiclekeys', 'qb-vehiclekeys', 'wasabi_carlock', 'MrNewbVehicleKeys', 'Renewed-Vehiclekeys' }

local function detectKeys()
    local k = Config.VehicleKeys or 'auto'
    if k ~= 'auto' then return k end
    for _, res in ipairs(KEY_RESOURCES) do
        if started(res) then return res end
    end
    return 'none'
end

local function qb()
    core = core or call(function() return exports['qb-core']:GetCoreObject() end)
    return core
end

local function esx()
    core = core or call(function() return exports.es_extended:getSharedObject() end)
    return core
end

local function player(src)
    local f = Bridge.framework
    if f == 'qbx' then return call(function() return exports.qbx_core:GetPlayer(src) end) end
    if f == 'qb' then return call(function() return qb().Functions.GetPlayer(src) end) end
    if f == 'esx' then return call(function() return esx().GetPlayerFromId(src) end) end
end
Bridge.player = player

local function license(src)
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        if id:sub(1, 8) == 'license:' then return id end
    end
    return GetPlayerIdentifier(src, 0)
end

function Bridge.identifier(src)
    local f = Bridge.framework
    if f == 'qbx' or f == 'qb' then
        local p = player(src)
        return p and p.PlayerData.citizenid or nil
    elseif f == 'esx' then
        local p = player(src)
        return p and p.identifier or nil
    elseif f == 'ox' then
        local p = call(function() return exports.ox_core:GetPlayer(src) end)
        local charId = type(p) == 'table' and p.charId or nil
        return charId and ('char:%s'):format(charId) or nil
    end
    return license(src)
end

function Bridge.charName(src)
    local f = Bridge.framework
    local p = player(src)
    if (f == 'qbx' or f == 'qb') and p then
        local ci = p.PlayerData.charinfo or {}
        local n = ((ci.firstname or '') .. ' ' .. (ci.lastname or '')):gsub('^%s+', ''):gsub('%s+$', '')
        if n ~= '' then return n end
    elseif f == 'esx' and p then
        local n = call(function() return p.getName() end)
        if n and n ~= '' then return n end
    elseif f == 'ox' then
        local op = call(function() return exports.ox_core:GetPlayer(src) end)
        if type(op) == 'table' and op.firstName then return ('%s %s'):format(op.firstName, op.lastName or '') end
    end
    return GetPlayerName(src) or '?'
end

local function esxAccount(account) return account == 'cash' and 'money' or account end

local function oxBank(src)
    local p = call(function() return exports.ox_core:GetPlayer(src) end)
    local charId = type(p) == 'table' and p.charId or nil
    if not charId then return nil end
    local acc = call(function() return exports.ox_core:GetCharacterAccount(charId) end)
    return type(acc) == 'table' and acc.accountId or nil
end

local function oxCall(src, method, ...)
    local id = oxBank(src)
    if not id then return nil end
    local args = { ... }
    return call(function() return exports.ox_core:CallAccount(id, method, table.unpack(args)) end)
end

local function oxOk(r) return r ~= nil and r ~= false and (type(r) ~= 'table' or r.success ~= false) end

function Bridge.hasMoney()
    local f = Bridge.framework
    return f == 'qbx' or f == 'qb' or f == 'esx' or f == 'ox'
end

function Bridge.getMoney(src, account)
    local f = Bridge.framework
    if f == 'qbx' then return call(function() return exports.qbx_core:GetMoney(src, account) end) or 0 end
    if f == 'qb' then
        local p = player(src)
        return p and tonumber(p.PlayerData.money[account]) or 0
    end
    if f == 'esx' then
        local p = player(src)
        local acc = p and p.getAccount(esxAccount(account))
        return acc and tonumber(acc.money) or 0
    end
    if f == 'ox' then
        if account == 'bank' then return tonumber(oxCall(src, 'get', 'balance')) or 0 end
        return Bridge.itemCount(src, 'money')
    end
    return 0
end

function Bridge.addMoney(src, account, amount, reason)
    if amount <= 0 then return true end
    local f = Bridge.framework
    if f == 'qbx' then return call(function() return exports.qbx_core:AddMoney(src, account, amount, reason) end) == true end
    if f == 'qb' then
        local p = player(src)
        return p ~= nil and call(function() return p.Functions.AddMoney(account, amount, reason) end) ~= false
    end
    if f == 'esx' then
        local p = player(src)
        if not p then return false end
        return call(function() p.addAccountMoney(esxAccount(account), amount, reason) return true end) == true
    end
    if f == 'ox' then
        if account == 'bank' then return oxOk(oxCall(src, 'addBalance', { amount = amount, message = reason })) end
        return Bridge.addItem(src, 'money', amount)
    end
    return true
end

function Bridge.removeMoney(src, account, amount, reason)
    if amount <= 0 then return true end
    local f = Bridge.framework
    if f == 'qbx' then return call(function() return exports.qbx_core:RemoveMoney(src, account, amount, reason) end) == true end
    if f == 'qb' then
        local p = player(src)
        return p ~= nil and call(function() return p.Functions.RemoveMoney(account, amount, reason) end) == true
    end
    if f == 'esx' then
        local p = player(src)
        if not p or Bridge.getMoney(src, account) < amount then return false end
        return call(function() p.removeAccountMoney(esxAccount(account), amount, reason) return true end) == true
    end
    if f == 'ox' then
        if account == 'bank' then
            return oxOk(oxCall(src, 'removeBalance', { amount = amount, overdraw = false, message = reason }))
        end
        return Bridge.removeItem(src, 'money', amount)
    end
    return true
end

function Bridge.isAdmin(src)
    if IsPlayerAceAllowed(src, Config.Admin.ace) then return true end
    local f = Bridge.framework
    for _, g in ipairs(Config.Admin.groups or {}) do
        if IsPlayerAceAllowed(src, 'group.' .. g) then return true end
        if f == 'qb' and call(function() return qb().Functions.HasPermission(src, g) end) then return true end
        if f == 'esx' then
            local p = player(src)
            if p and call(function() return p.getGroup() end) == g then return true end
        end
    end
    return false
end

function Bridge.canWork(src)
    local want = Config.Job and Config.Job.name
    if want then
        local f = Bridge.framework
        local p = player(src)
        if f == 'qbx' or f == 'qb' then
            local job = p and p.PlayerData.job or {}
            if job.name ~= want then return false, L('wrong_job') end
            if Config.Job.requireOnDuty and not job.onduty then return false, L('not_on_duty') end
        elseif f == 'esx' then
            if not p or not p.job or p.job.name ~= want then return false, L('wrong_job') end
        end
    end
    local hook = Config.Hooks and Config.Hooks.canWork
    if hook then
        local ok, allowed, msg = pcall(hook, src)
        if ok and allowed == false then return false, msg end
    end
    return true
end

function Bridge.jobName(src)
    local f = Bridge.framework
    local p = player(src)
    if (f == 'qbx' or f == 'qb') and p then
        local job = p.PlayerData.job or {}
        return job.name, job.onduty
    elseif f == 'esx' and p and p.job then
        return p.job.name, true
    end
    return nil
end

function Bridge.isStaff(src, job)
    local name, onduty = Bridge.jobName(src)
    if name ~= job then return false, L('pr_not_staff') end
    if Config.PlayerRestaurants.requireOnDuty and onduty == false then return false, L('not_on_duty') end
    return true
end

function Bridge.societyPay(job, amount)
    local hook = Config.Hooks and Config.Hooks.societyPay
    if type(hook) == 'function' then
        local ok = pcall(hook, job, amount)
        if ok then return true end
    end
    local want = Config.PlayerRestaurants and Config.PlayerRestaurants.society or 'auto'
    local function use(res) return (want == 'auto' and started(res)) or want == res end
    if use('Renewed-Banking') then
        return call(function() return exports['Renewed-Banking']:addAccountMoney(job, amount) end) ~= false
    elseif use('qb-banking') then
        return call(function() return exports['qb-banking']:AddMoney(job, amount, 'pure-delivery order') end) ~= false
    elseif use('qb-management') then
        return call(function() return exports['qb-management']:AddMoney(job, amount) end) ~= false
    elseif use('esx_addonaccount') then
        TriggerEvent('esx_addonaccount:getSharedAccount', 'society_' .. job, function(account)
            if account then account.addMoney(amount) end
        end)
        return true
    end
    return false
end

function Bridge.onLoaded(fn) loadedFns[#loadedFns + 1] = fn end
function Bridge.onUnloaded(fn) unloadedFns[#unloadedFns + 1] = fn end

local function qbItems(src, name)
    local p = player(src)
    if not p then return 0 end
    local list = call(function() return p.Functions.GetItemsByName(name) end)
    if type(list) == 'table' then
        local n = 0
        for _, it in pairs(list) do n = n + (tonumber(it.amount or it.count) or 0) end
        return n
    end
    local it = call(function() return p.Functions.GetItemByName(name) end)
    return it and tonumber(it.amount or it.count) or 0
end

function Bridge.itemCount(src, name)
    local inv = Bridge.inventory
    if inv == 'ox_inventory' then return tonumber(call(function() return exports.ox_inventory:GetItemCount(src, name) end)) or 0 end
    if inv == 'qs-inventory' then return tonumber(call(function() return exports['qs-inventory']:GetItemTotalAmount(src, name) end)) or 0 end
    if inv == 'framework' then
        local f = Bridge.framework
        if f == 'qb' or f == 'qbx' then return qbItems(src, name) end
        if f == 'esx' then
            local p = player(src)
            local it = p and call(function() return p.getInventoryItem(name) end)
            return it and tonumber(it.count) or 0
        end
    end
    return 0
end

function Bridge.removeItem(src, name, count)
    if count <= 0 then return true end
    local inv = Bridge.inventory
    if inv == 'ox_inventory' then return call(function() return exports.ox_inventory:RemoveItem(src, name, count) end) and true or false end
    if inv == 'qs-inventory' then return call(function() return exports['qs-inventory']:RemoveItem(src, name, count) end) and true or false end
    if inv == 'framework' then
        if Bridge.itemCount(src, name) < count then return false end
        local p = player(src)
        if not p then return false end
        if Bridge.framework == 'esx' then return call(function() p.removeInventoryItem(name, count) return true end) == true end
        return call(function() return p.Functions.RemoveItem(name, count) end) and true or false
    end
    return false
end

function Bridge.addItem(src, name, count)
    local inv = Bridge.inventory
    if inv == 'ox_inventory' then return call(function() return exports.ox_inventory:AddItem(src, name, count) end) and true or false end
    if inv == 'qs-inventory' then return call(function() return exports['qs-inventory']:AddItem(src, name, count) end) and true or false end
    if inv == 'framework' then
        local p = player(src)
        if not p then return false end
        if Bridge.framework == 'esx' then return call(function() p.addInventoryItem(name, count) return true end) == true end
        return call(function() return p.Functions.AddItem(name, count) end) and true or false
    end
    return false
end

function Bridge.itemLabel(name)
    local inv = Bridge.inventory
    if inv == 'ox_inventory' then
        local data = call(function() return exports.ox_inventory:Items(name) end)
        return type(data) == 'table' and (data.label or name) or nil
    end
    if inv == 'qs-inventory' then
        local list = call(function() return exports['qs-inventory']:GetItemList() end)
        local it = type(list) == 'table' and list[name] or nil
        return it and (it.label or name) or nil
    end
    if inv == 'framework' then
        local f = Bridge.framework
        if f == 'qb' then
            local it = qb() and qb().Shared.Items[name]
            return it and (it.label or name) or nil
        elseif f == 'qbx' then
            local items = call(function() return exports.qbx_core:GetItems() end)
            local it = type(items) == 'table' and items[name] or nil
            return it and (it.label or name) or nil
        elseif f == 'esx' then
            local label = call(function() return esx().GetItemLabel(name) end)
            return label
        end
    end
    return nil
end

function Bridge.itemExists(name) return Bridge.itemLabel(name) ~= nil end

function Bridge.giveKeys(src, veh, plate)
    local k = Bridge.keys
    if k == 'qbx_vehiclekeys' then
        local ok, given = pcall(function() return exports.qbx_vehiclekeys:GiveKeys(src, veh) end)
        return not ok or given ~= false
    elseif k == 'qb-vehiclekeys' then
        TriggerClientEvent('vehiclekeys:client:SetOwner', src, plate)
    elseif k == 'wasabi_carlock' then
        call(function() exports.wasabi_carlock:GiveKey(src, plate) end)
    elseif k == 'MrNewbVehicleKeys' then
        call(function() exports.MrNewbVehicleKeys:GiveKeysByPlate(src, plate) end)
    elseif k == 'Renewed-Vehiclekeys' then
        call(function() exports['Renewed-Vehiclekeys']:addKey(src, plate) end)
    end
    return true
end

function Bridge.removeKeys(src, veh, plate)
    local k = Bridge.keys
    if k == 'qbx_vehiclekeys' then
        call(function() exports.qbx_vehiclekeys:RemoveKeys(src, veh, true) end)
    elseif k == 'wasabi_carlock' then
        call(function() exports.wasabi_carlock:RemoveKey(src, plate) end)
    elseif k == 'MrNewbVehicleKeys' then
        call(function() exports.MrNewbVehicleKeys:RemoveKeysByPlate(src, plate) end)
    elseif k == 'Renewed-Vehiclekeys' then
        call(function() exports['Renewed-Vehiclekeys']:removeKey(src, plate) end)
    end
end

local function nothing() end

function Bridge.notify(src, text, ntype)
    TriggerClientEvent('pure-delivery:client:notify', src, text, ntype or 'inform')
end

function Bridge.isDead(src) return Player(src).state.isDead == true end

function Bridge.waypoint(src, c) TriggerClientEvent('pure-delivery:client:waypoint', src, c.x, c.y) end

function Bridge.sameCharacter(src, s) return Bridge.identifier(src) == s.id end

Bridge.log, Bridge.clockOn, Bridge.clockOff, Bridge.levelUp, Bridge.startSession = nothing, nothing, nothing, nothing, nothing
Bridge.wearBag, Bridge.dropBag, Bridge.bagMissing = nothing, nothing, nothing
Bridge.trackDeposit, Bridge.onOffDuty, Bridge.takeEatsBag = nothing, nothing, nothing
function Bridge.packBag(_, _, count) return count end
function Bridge.giveEatsBag() return true end

World = setmetatable({}, { __index = function() return nothing end })

function Bridge.gameClock()
    local t = GlobalState.currentTime
    if type(t) == 'table' and tonumber(t.hour) then
        local w = GlobalState.weather
        return tonumber(t.hour), type(w) == 'table' and w.weather or nil
    end
    if started('qb-weathersync') then
        local hour = call(function() return exports['qb-weathersync']:getTime() end)
        return tonumber(hour), call(function() return exports['qb-weathersync']:getWeatherState() end)
    end
end

function Bridge.command(name, _, fn) RegisterCommand(name, fn, false) end

-- account = where this part was taken from (cash first only); nil = Config.Deposit.account
local function refundDeposit(src, id, amount, online, account)
    if online and Bridge.addMoney(src, account or Config.Deposit.account, amount, 'pure-delivery deposit refund') then return end
    Storage.addRefund(id, amount, account)
end

local function takeCashFirst(src, ride, amount)
    local cash = math.max(0, math.min(amount, math.floor(tonumber(Bridge.getMoney(src, 'cash')) or 0)))
    local bank = amount - cash
    if bank > 0 and Bridge.getMoney(src, 'bank') < bank then return false, L('no_money', bank, 'bank') end
    if cash > 0 and not Bridge.removeMoney(src, 'cash', cash, 'pure-delivery deposit') then
        return false, L('no_money', cash, 'cash')
    end
    if bank > 0 and not Bridge.removeMoney(src, 'bank', bank, 'pure-delivery deposit') then
        if cash > 0 then refundDeposit(src, ride.id, cash, true, 'cash') end
        return false, L('no_money', bank, 'bank')
    end
    ride.deposit, ride.parts = amount, { { 'cash', cash }, { 'bank', bank } }
    return true
end

function Bridge.takeDeposit(src, ride)
    local dep = Config.Deposit
    if dep.amount <= 0 or not Bridge.hasMoney() then return true end
    if dep.cashFirst then return takeCashFirst(src, ride, dep.amount) end
    if Bridge.getMoney(src, dep.account) < dep.amount
        or not Bridge.removeMoney(src, dep.account, dep.amount, 'pure-delivery deposit') then
        return false, L('no_money', dep.amount, dep.account)
    end
    ride.deposit = dep.amount
    return true
end

function Bridge.settleDeposit(src, ride, held, refund, online)
    local parts = ride.parts
    ride.parts = nil
    if not refund then return end
    if not parts then return refundDeposit(src, ride.id, held, online) end
    for _, part in ipairs(parts) do
        if part[2] > 0 then refundDeposit(src, ride.id, part[2], online, part[1]) end
    end
end

function Bridge.payPendingRefund(src)
    local id = Bridge.identifier(src)
    if not id then return end
    local amount = Storage.takeRefund(id)
    if amount <= 0 then return end
    local split = Storage.takeRefundSplit(id)
    local paid, left = 0, amount
    local function pay(part, account)
        if part <= 0 then return end
        if Bridge.addMoney(src, account or Config.Deposit.account, part, 'pure-delivery deposit refund') then
            paid = paid + part
        else
            Storage.addRefund(id, part, account)
        end
    end
    for _, account in ipairs({ 'cash', 'bank' }) do
        local part = math.min(left, tonumber(split[account]) or 0)
        left = left - part
        pay(part, account)
    end
    pay(left) -- owed without a recorded account
    if paid > 0 then Bridge.notify(src, L('refund', paid), 'success') end
end

local function spotClear(spot)
    for _, veh in ipairs(GetAllVehicles()) do
        local c = GetEntityCoords(veh)
        if (c.x - spot.x) ^ 2 + (c.y - spot.y) ^ 2 < 4.0 then return false end
    end
    return true
end

function Bridge.nextSpot(spot)
    local rad = math.rad(spot.w)
    return vec4(spot.x - math.sin(rad) * 2.5, spot.y + math.cos(rad) * 2.5, spot.z, spot.w)
end

local function firstClear(spots)
    for _, spot in ipairs(spots) do
        if spotClear(spot) then return spot end
    end
end

function Bridge.spawnScooter(src, ride, spots, model, plate)
    local spot = firstClear(spots)
    if not spot then return false, 'spot blocked' end
    local V = Config.Vehicle
    local veh = CreateVehicleServerSetter(joaat(model), V.type or 'bike', spot.x, spot.y, spot.z, spot.w)
    local deadline = GetGameTimer() + 3000
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and GetGameTimer() < deadline do Wait(50) end
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false, 'vehicle not made' end
    plate = plate()
    SetEntityRoutingBucket(veh, GetPlayerRoutingBucket(src))
    SetVehicleNumberPlateText(veh, plate)
    local state = Entity(veh).state
    state:set('fuel', V.fuel or 100.0, true)
    state:set('pureDelivery', src, true)
    if not Bridge.giveKeys(src, veh, plate) then
        DeleteEntity(veh)
        return false, 'no keys'
    end
    ride.veh, ride.netId, ride.plate = veh, NetworkGetNetworkIdFromEntity(veh), plate
    return true
end

function Bridge.scooter(ride)
    return ride.veh and DoesEntityExist(ride.veh) and ride.veh or nil
end

function Bridge.deleteScooter(ride, src)
    local veh = Bridge.scooter(ride)
    if veh then
        if src and GetPlayerName(src) then Bridge.removeKeys(src, veh, ride.plate) end
        DeleteEntity(veh)
    end
    ride.veh, ride.netId, ride.plate = nil, nil, nil
end

function Bridge.init()
    Bridge.framework = detectFramework()
    Bridge.inventory = detectInventory()
    Bridge.keys = detectKeys()
    Bridge.initEatsBag()

    local f = Bridge.framework
    if f == 'qbx' or f == 'qb' then
        AddEventHandler('QBCore:Server:PlayerLoaded', function(p)
            local src = p and p.PlayerData and p.PlayerData.source
            if src then fire(loadedFns, src) end
        end)
        AddEventHandler('QBCore:Server:OnPlayerUnload', function(src) fire(unloadedFns, src) end)
    elseif f == 'esx' then
        AddEventHandler('esx:playerLoaded', function(src) fire(loadedFns, src) end)
        AddEventHandler('esx:playerLogout', function(src) fire(unloadedFns, src) end)
    elseif f == 'ox' then
        AddEventHandler('ox:playerLoaded', function(src) fire(loadedFns, src) end)
        AddEventHandler('ox:playerLogout', function(src) fire(unloadedFns, src) end)
    end

    Bridge.onLoaded(Bridge.payPendingRefund)
    if f == 'standalone' then
        AddEventHandler('playerJoining', function()
            local src = source
            SetTimeout(5000, function() Bridge.payPendingRefund(src) end)
        end)
        if GetResourceState('whip_core') ~= 'missing' then
            print('^3[pure-delivery] whip_core was not running yet: ensure it before pure-delivery^7')
        end
    end

    print(('[pure-delivery] framework: %s, inventory: %s, vehicle keys: %s'):format(f, Bridge.inventory, Bridge.keys))
    if not Bridge.hasMoney() then
        print('^3[pure-delivery] no money system found: pay and deposits do not move money (see bridge/server.lua)^7')
    end
end
