local dir = arg[1] or '.'
local whipCore = arg[2]

local FILES = {
    'config.lua', 'shared/locale.lua', 'locales/en.lua', 'locales/tr.lua', 'shared/settings.lua', 'shared/whip.lua', 'whip/settings.lua',
    'client/rpc.lua', 'client/ui.lua', 'bridge/client.lua', 'whip/client.lua', 'client/dutybag.lua', 'client/admin.lua',
    'client/main.lua', 'client/phone.lua',
}

local failed = 0
local function check(what, ok)
    if not ok then
        failed = failed + 1
        print('FAIL  ' .. what)
    end
end

local STATE = {
    onDuty = true, mode = 'scooter', netId = 5, streak = 2, earned = 10, orders = 1, deliveries = 3, deposit = 50, rating = 4.5, level = 'Rookie',
    surge = { names = { 'Davis' }, zones = { { label = 'Davis', x = 1.0, y = 2.0 } }, bonus = 25 },
}

local function order(F, id) return { id = id, label = 'Grove Street', at = F.vec(1.0, 2.0), meters = 900, payMin = 10, payMax = 20, door = F.vec(1.0, 2.0, 3.0, 4.0) } end

local function load(whip)
    local F = assert(loadfile(dir .. '/tests/fake.lua'))()
    F.players, F.nui, F.callbacks, F.blips = {}, {}, {}, 0
    if whip then
        F.states.whip_core = 'started'
        F.resources = { whip_core = whipCore }
        F.exports.whip_core = setmetatable({}, { __index = function(_, n)
            return function(name)
                F.whip = F.whip or {}
                F.whip[n] = true
                if n == 'Callback' then return F.reply(name:match('[^:]+$')) end
                return true
            end
        end })
    end
    local E
    local overrides = {
        IsDuplicityVersion = function() return false end,
        joaat = function(s) return #s end,
        PlayerPedId = function() return 1 end,
        GetEntityCoords = function() return F.vec(0.0, 0.0, 0.0) end,
        GetVehiclePedIsIn = function() return 0 end,
        GetResourceKvpInt = function() return 1 end,
        GetResourceKvpString = function() end,
        SetResourceKvpInt = function() end,
        SendNUIMessage = function(m) F.nui[#F.nui + 1] = m end,
        RegisterNUICallback = function(n, fn) F.callbacks[n] = fn end,
        AddBlipForCoord = function() F.blips = F.blips + 1 return F.blips end,
        TriggerServerEvent = function(_, id, name)
            E.CreateThread(function()
                E.Wait(10)
                F.fire('pure-delivery:rpc:reply', id, F.reply(name))
            end)
        end,
        IsModelInCdimage = function() return false end,
        NetworkDoesNetworkIdExist = function() return false end,
        IsWaypointActive = function() return true end,
        GetFirstBlipInfoId = function() return 1 end,
        GetBlipInfoIdCoord = function() return F.vec(0.0, 0.0) end,
        GetStreetNameAtCoord = function() return 1 end,
        GetStreetNameFromHashKey = function() return 'Grove Street' end,
        GetControlInstructionalButton = function() return 't_E' end,
        AddStateBagChangeHandler = function() end,
        RegisterNuiCallback = function() end,
        IsNuiFocused = function() return false end,
    }
    F.reply = function(name)
        if name == 'locations' then return { restaurants = E.Config.Restaurants, jobCenter = { ped = E.Config.JobCenter.ped, scooter = E.Config.JobCenter.scooter } } end
        if name == 'state' then return { onDuty = false, deposit = 50, allowOwn = true, deliveries = 0, today = 0, total = 0 } end
        if name == 'history' then
            return { days = { { label = 'Mon', value = 5 } }, rows = { { place = 'Burger Shot', pay = 10, stars = 4.5 } }, bestStreak = 2, xp = 15, rating = 4.5, leaders = {} }
        end
        return { ok = true, state = STATE }
    end
    E = F.env({}, dir)
    for k, v in pairs(overrides) do E[k] = v end
    local meta = getmetatable(E)
    local base = meta.__index
    meta.__index = function(t, k)
        local v = base(t, k)
        if v ~= nil then return v end
        if type(k) == 'string' and k:find('^%u%l+%u') then return function() return 0 end end
    end
    for _, file in ipairs(FILES) do assert(loadfile(dir .. '/' .. file, 't', E))() end
    return F, E
end

local function lastNui(F, action)
    for i = #F.nui, 1, -1 do
        if F.nui[i].action == action then return F.nui[i] end
    end
end

local function run(label, whip)
    local F, E = load(whip)
    if whip then F.fire('whip_core:onReady', { reason = 'coreStarted' }) end
    F.run(2000)
    check(label .. ': mode', E.IsWhip == whip and E.Bridge.framework == (whip and 'whip' or 'standalone'))

    F.fire('pure-delivery:client:openBoard', 'center')
    F.run(500)
    local board = lastNui(F, 'board')
    check(label .. ': the board opens with both sign-ons', board and #board.view.actions == 3 and E.Screen.any())
    E.CreateThread(function() F.callbacks.action({ action = 'history' }, function() end) end)
    F.run(500)
    local hist = lastNui(F, 'board').view.history
    check(label .. ': the history page takes half stars', hist and hist.rows[1].sub == '4.5 ★')
    E.CreateThread(function() F.callbacks.action({ action = 'close' }, function() end) end)
    F.run(500)
    check(label .. ': closing gives the screen back', not E.Screen.any())

    E.Config.Vehicle.intro = false
    STATE.job, STATE.offer = nil, {
        id = 'f1', rest = 1, restLabel = 'Burger Shot', orders = { order(F, 'a'), order(F, 'b') }, rideM = 900, pickupM = 100, parS = 60,
        payMin = 1, payMax = 2, left = 20, window = 20,
    }
    F.fire('pure-delivery:client:state', STATE)
    F.run(500)
    local offer = lastNui(F, 'offer')
    check(label .. ': an offer shows', offer and offer.offer and offer.offer.title == 'Burger Shot')

    STATE.offer = nil
    STATE.job = { id = 'f1', rest = 1, restLabel = 'Burger Shot', phase = 'pickup', orders = { order(F, 'a'), order(F, 'b') }, parS = 60, timeLeft = 100 }
    F.fire('pure-delivery:client:state', STATE)
    F.run(500)
    check(label .. ': the job shows on screen', lastNui(F, 'hud').hud.step:find('Burger Shot', 1, true) ~= nil)
    STATE.job.phase, STATE.job.elapsed = 'deliver', 5
    F.fire('pure-delivery:client:state', STATE)
    F.run(1000)
    check(label .. ': the stops show', #lastNui(F, 'hud').hud.stops == 2)
    check(label .. ': the client draws blips only off WHIP', (F.blips > 0) == not whip)

    STATE.job = {
        id = 'm1', kind = 'market', phase = 'shop', parS = 60, timeLeft = 100, orders = { order(F, 'c') },
        market = { store = '24/7', coords = F.vec(5.0, 5.0, 5.0), estimate = 9, lines = { { name = 'water', label = 'Water', qty = 2, price = 4 } } },
    }
    F.fire('pure-delivery:client:state', STATE)
    F.run(3000)
    check(label .. ': a market list shows', lastNui(F, 'hud').hud.stops[1].text == '2x Water')
    F.fire('pure-delivery:client:summary', { orders = 1, earned = 2, tips = 3, best = 4, minutes = 5, stars = 4.5 })
    F.fire('pure-delivery:client:away', 30)
    F.fire('pure-delivery:client:ended')
    F.run(500)
    check(label .. ': the end of the shift clears the screen', lastNui(F, 'hud').hud == nil)

    F.fire('pure-delivery:client:adminMenu', { restaurants = { { idx = 1, label = 'X', front = F.vec(1.0, 2.0, 3.0, 4.0) } }, doors = { { id = 'd1', coords = F.vec(1.0, 2.0, 3.0, 4.0) } },
        jobCenter = { ped = F.vec(1.0, 2.0, 3.0, 4.0), scooter = F.vec(1.0, 2.0, 3.0, 4.0) } })
    F.run(50)
    local admin = lastNui(F, 'admin')
    check(label .. ': the editor opens', admin and admin.view and admin.view.settingsHere == not whip)
    local answer
    E.CreateThread(function() F.callbacks.admin({ op = 'settings' }, function(r) answer = r end) end)
    F.run(100)
    check(label .. ': settings are in the editor only off WHIP', answer and answer.ok == not whip)
    E.CreateThread(function() F.callbacks.admin({ op = 'close' }, function() end) end)
    F.run(100)
    check(label .. ': the editor closes', not E.Screen.any())
end

run('standalone', false)
if whipCore then run('whip', true) end
print(failed == 0 and 'client ok' or (failed .. ' failed'))
os.exit(failed == 0 and 0 or 1)
