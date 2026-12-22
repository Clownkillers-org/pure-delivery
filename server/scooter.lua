Scooter = {}

local WALK = 8.0

local loans = {}

local function flat(a, b) return #(a.xy - b.xy) end

function Scooter.usable(ride)
    local veh = ride and Bridge.scooter(ride)
    return veh ~= nil and GetVehicleEngineHealth(veh) > 0.0
end

local function health(veh)
    return (GetVehicleBodyHealth(veh) + math.max(0.0, GetVehicleEngineHealth(veh))) / 2.0
end

local function returned(veh)
    local c = GetEntityCoords(veh)
    local r = Config.Deposit.returnRadius
    if flat(c, Config.JobCenter.ped) <= r or flat(c, Config.JobCenter.scooter) <= r then return true end
    for _, rest in ipairs(Config.Restaurants) do
        if not rest.removed and flat(c, rest.front) <= r then return true end
    end
    return false
end

function Scooter.refundable(ride)
    if not Scooter.usable(ride) then return false end
    local veh = Bridge.scooter(ride)
    return health(veh) >= Config.Deposit.refundMinHealth and returned(veh)
end

function Scooter.release(src, ride, refund, online)
    local held = ride.deposit
    ride.deposit = nil
    if held then Bridge.settleDeposit(src, ride, held, refund, online) end
    Bridge.deleteScooter(ride, online and src or nil)
    return held
end

function Scooter.sayDeposit(src, held, refund)
    if held then Bridge.notify(src, refund and L('refund', held) or L('no_refund'), refund and 'success' or 'error') end
end

local function spawn(src, s, ride, bay)
    local V = Config.Vehicle
    local model = History.perks(s).vehicle
    if not model or model == '' then model = V.model end
    local prefix = (V.platePrefix or 'PD'):sub(1, 4)
    local function plate() return ('%s%0' .. (8 - #prefix) .. 'd'):format(prefix, math.random(0, 10 ^ (8 - #prefix) - 1)) end
    local spots = Config.ScooterBays.enabled and Locations.bays() or { Config.JobCenter.scooter }
    if bay and spots[bay] then table.insert(spots, 1, table.remove(spots, bay)) end
    spots[#spots + 1] = Bridge.nextSpot(spots[1])
    local ok, why = Bridge.spawnScooter(src, ride, spots, model, plate)
    if not ok then
        print(('^1[pure-delivery] scooter spawn failed for %s (%s) (model %s): %s^7'):format(GetPlayerName(src) or '?', src, model, tostring(why)))
    end
    return ok
end

function Scooter.lend(src, s, bay)
    local ride = { id = s.id, session = s.session }
    s.ride, s.spawning = ride, true
    local function current() return Delivery.session(src) == s and Bridge.sameCharacter(src, s) end
    local ok, why = Bridge.takeDeposit(src, ride)
    if ok and current() then
        ok = spawn(src, s, ride, bay)
        if not ok then why = L('scooter_failed') end
    end
    local here = current()
    s.spawning = false
    if ok and here then return true end
    if s.ride == ride then s.ride = nil end
    Scooter.release(src, ride, true, GetPlayerName(src) ~= nil and Bridge.sameCharacter(src, ride))
    return false, here and why or nil
end

function Scooter.atBay(src, ride)
    local veh = Bridge.scooter(ride)
    local ped = GetPlayerPed(src)
    if not veh or ped == 0 then return false end
    local at, me = GetEntityCoords(veh), GetEntityCoords(ped)
    if #(at - me) > WALK then return false end
    for _, bay in ipairs(Locations.bays()) do
        if flat(at, bay) <= Config.ScooterBays.radius and math.abs(at.z - bay.z) < 4.0 then return true end
    end
    return false
end

function Scooter.atHub(src)
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    local me = GetEntityCoords(ped)
    local jc = Config.JobCenter
    if #(me - jc.ped.xyz) <= jc.radius + 2.0 then return true end
    for _, bay in ipairs(Locations.bays()) do
        if #(me - bay.xyz) <= WALK then return true end
    end
    return false
end

function Scooter.away(src, ride, radius)
    local ped = GetPlayerPed(src)
    return ped == 0 or GetEntityHealth(ped) <= 0 or Bridge.isDead(src)
        or #(GetEntityCoords(ped) - GetEntityCoords(Bridge.scooter(ride))) > radius
end

function Scooter.blip(src, ride)
    if not IsWhip then return end
    local ped = GetPlayerPed(src)
    if ped ~= 0 and GetVehiclePedIsIn(ped, false) ~= ride.veh then
        local c = GetEntityCoords(ride.veh)
        World.blip(src, 'scooter', { coords = vector3(c.x, c.y, c.z), label = L('blip_scooter'), sprite = 226, color = 2, scale = 0.85 })
        ride.blipShown = true
    elseif ride.blipShown then
        World.dropBlip(src, 'scooter')
        ride.blipShown = nil
    end
end

function Scooter.prompts(src)
    local s = Delivery.session(src)
    local ride = s and s.ride or loans[src]
    local label
    if Config.ScooterBays.enabled and (s or ride) then
        label = L(Scooter.usable(ride) and 't_bay_store' or 't_bay_take')
    end
    World.bays(src, label)
end

function Scooter.loan(src) return loans[src] end

function Scooter.keep(src, ride)
    loans[src] = ride
    ride.awayS, ride.warned = 0, nil
    TriggerClientEvent('pure-delivery:client:loan', src, ride.netId)
    Bridge.notify(src, L('loan_kept', Config.KeepScooter.seconds) .. (ride.deposit and ' ' .. L('loan_deposit', ride.deposit) or ''))
    Scooter.prompts(src)
end

function Scooter.reuse(src, s)
    local ride = loans[src]
    if not ride or ride.id ~= s.id or not Scooter.usable(ride) then return false end
    loans[src] = nil
    ride.session = s.session
    s.ride = ride
    return true
end

function Scooter.endLoan(src, online, text)
    local ride = loans[src]
    if not ride then return end
    loans[src] = nil
    local refund = Scooter.refundable(ride)
    local held = Scooter.release(src, ride, refund, online)
    if not online then return end
    TriggerClientEvent('pure-delivery:client:loan', src, false)
    World.dropBlip(src, 'scooter')
    if text then Bridge.notify(src, text) end
    Scooter.sayDeposit(src, held, refund)
    Scooter.prompts(src)
end

function Scooter.tick(step)
    local K = Config.KeepScooter
    local list = {}
    for src in pairs(loans) do list[#list + 1] = src end
    for _, src in ipairs(list) do
        local ride = loans[src]
        if ride and not Bridge.sameCharacter(src, ride) then
            Scooter.endLoan(src, false)
        elseif ride and not Scooter.usable(ride) then
            Scooter.endLoan(src, true, L('loan_over'))
        elseif ride then
            Bridge.trackDeposit(ride, Scooter.refundable(ride))
            Scooter.blip(src, ride)
            if not Scooter.away(src, ride, K.radius) then
                ride.awayS, ride.warned = 0, nil
            else
                ride.awayS = ride.awayS + step
                if ride.awayS >= K.seconds then
                    Scooter.endLoan(src, true, L('loan_over'))
                elseif not ride.warned then
                    ride.warned = true
                    Bridge.notify(src, L('loan_away', K.seconds - ride.awayS), 'error')
                end
            end
        end
    end
end

function Scooter.stop()
    for src, ride in pairs(loans) do
        loans[src] = nil
        if IsWhip then Bridge.trackDeposit(ride, true) else Scooter.release(src, ride, true, true) end
    end
end

function Scooter.lost()
    for src in pairs(loans) do TriggerClientEvent('pure-delivery:client:loan', src, false) end
    loans = {}
end
