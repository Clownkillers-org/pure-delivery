-- Framework bridge, client side: login events, notices, the progress bar, interaction targets and fuel. Adapt this
-- file for a custom framework, target or fuel resource.
--
--   Bridge.framework / Bridge.target / Bridge.fuel   what was found
--   Bridge.onLogout(fn)                         fn() when the character unloads
--   Bridge.identifier()                         the character's id (for the duty bag's saved look)
--   Bridge.notify(text, type)                   'inform' | 'success' | 'error'
--   Bridge.progress(opts)                       { duration, label, anim = { dict, clip } } -> true when finished
--   Bridge.addEntityTarget(entity, options) / Bridge.removeEntityTarget(entity)
--   Bridge.addZoneTarget(name, coords, radius, options) / Bridge.removeZoneTarget(name)
--      options = { { name, label, icon, distance, canInteract = fn, onSelect = fn }, ... }
--   Bridge.setFuel(vehicle, amount)

Bridge = { framework = 'standalone', target = 'prompt', fuel = 'native' }

local core
local logoutFns, loginFns = {}, {}
local zones = {}

local function started(res) local s = GetResourceState(res) return s == 'started' or s == 'starting' end
local function call(fn, ...) local ok, r = pcall(fn, ...) if ok then return r end end

local function qb()
    core = core or call(function() return exports['qb-core']:GetCoreObject() end)
    return core
end

local function esx()
    core = core or call(function() return exports.es_extended:getSharedObject() end)
    return core
end

local function detect(setting, list, fallback)
    if setting and setting ~= 'auto' then return setting end
    for _, res in ipairs(list) do
        if started(res[1]) then return res[2] end
    end
    return fallback
end

function Bridge.init()
    Bridge.framework = detect(Config.Framework, {
        { 'qbx_core', 'qbx' }, { 'qb-core', 'qb' }, { 'es_extended', 'esx' }, { 'ox_core', 'ox' },
    }, 'standalone')
    Bridge.target = detect(Config.Target, {
        { 'ox_target', 'ox_target' }, { 'qb-target', 'qb-target' }, { 'qtarget', 'qtarget' },
    }, 'prompt')
    Bridge.fuel = detect(Config.Fuel, {
        { 'ox_fuel', 'ox_fuel' }, { 'LegacyFuel', 'LegacyFuel' }, { 'cdn-fuel', 'cdn-fuel' }, { 'ps-fuel', 'ps-fuel' },
        { 'lj-fuel', 'lj-fuel' }, { 'okokGasStation', 'okokGasStation' }, { 'Renewed-Fuel', 'Renewed-Fuel' },
    }, 'native')

    local f = Bridge.framework
    local function out() for _, fn in ipairs(logoutFns) do call(fn) end end
    local function inn() for _, fn in ipairs(loginFns) do call(fn) end end
    if f == 'qbx' or f == 'qb' then
        RegisterNetEvent('QBCore:Client:OnPlayerUnload', out)
        RegisterNetEvent('QBCore:Client:OnPlayerLoaded', inn)
    elseif f == 'esx' then
        RegisterNetEvent('esx:onPlayerLogout', out)
        RegisterNetEvent('esx:playerLoaded', inn)
    elseif f == 'ox' then
        RegisterNetEvent('ox:playerLogout', out)
        RegisterNetEvent('ox:playerLoaded', inn)
    else
        AddEventHandler('playerSpawned', inn)
    end
end

function Bridge.onLogout(fn) logoutFns[#logoutFns + 1] = fn end
function Bridge.onLogin(fn) loginFns[#loginFns + 1] = fn end

function Bridge.identifier()
    local f = Bridge.framework
    if f == 'qbx' then
        local pd = call(function() return exports.qbx_core:GetPlayerData() end)
        return pd and pd.citizenid
    elseif f == 'qb' then
        local pd = call(function() return qb().Functions.GetPlayerData() end)
        return pd and pd.citizenid
    elseif f == 'esx' then
        local pd = call(function() return esx().GetPlayerData() end)
        return pd and pd.identifier
    end
    return 'local'
end

-- the player's job name (player-run restaurants), nil without jobs
function Bridge.jobName()
    local f = Bridge.framework
    local pd
    if f == 'qbx' then pd = call(function() return exports.qbx_core:GetPlayerData() end)
    elseif f == 'qb' then pd = call(function() return qb().Functions.GetPlayerData() end)
    elseif f == 'esx' then pd = call(function() return esx().GetPlayerData() end) end
    return type(pd) == 'table' and pd.job and pd.job.name or nil
end

-- a phone notification for a new offer, per each phone's documentation:
--   npwd:      createNotification (projecterror.dev/docs/npwd/api/notification-api)
--   lb-phone:  SendNotification (docs.lbscripts.com/phone/exports/client-exports)
--   gksphone:  Notification, v2 (docs.gkshop.org/gksphone-v2/exports-and-events/client-exports)
--   cylex:     PhoneNotification (cylexdev.gitbook.io/docs/scripts/cylex-phone/exports-and-events/client-exports/notification)
-- pure-phone and qs-smartphone are sent from the server (server/integrations.lua).
local PHONES = {
    ['npwd'] = function(title, body)
        exports.npwd:createNotification({ notisId = 'pure-delivery:offer', appId = 'MESSAGES', content = body, secondaryTitle = title, keepOpen = false, duration = 5000, path = '/' })
    end,
    ['lb-phone'] = function(title, body)
        exports['lb-phone']:SendNotification({ app = 'Settings', title = title, content = body })
    end,
    ['cylex_phone'] = function(title, body)
        local PH = Config.Phone or {}
        exports.cylex_phone:PhoneNotification({
            title = title, text = body, icon = { name = PH.cylexIcon or 'app-icon/messages.png' }, timeout = 5,
            _data = { app = PH.cylexApp or 'messages', notification_sound = true, notification_3D = false },
        })
    end,
    ['gksphone'] = function(title, body)
        exports.gksphone:Notification({ title = title, message = body, icon = '/html/img/icons/messages.png', duration = 5000, type = 'success', buttonactive = false })
    end,
}

function Bridge.phoneNotify(title, body)
    local want = Config.Phone and Config.Phone.resource or 'auto'
    for name, fn in pairs(PHONES) do
        if (want == 'auto' and started(name)) or want == name then
            pcall(fn, title, body)
            return
        end
    end
end

-- Notices --------------------------------------------------------------------------------------------------

function Bridge.notify(text, ntype)
    ntype = ntype or 'inform'
    local mode = Config.Notify or 'nui'
    if mode == 'ox_lib' and started('ox_lib') then
        TriggerEvent('ox_lib:notify', { title = L('title'), description = text, type = ntype })
        return
    end
    if mode == 'framework' then
        local f = Bridge.framework
        if f == 'qbx' and call(function() exports.qbx_core:Notify(text, ntype) return true end) then return end
        if f == 'qb' and call(function() qb().Functions.Notify(text, ntype == 'inform' and 'primary' or ntype) return true end) then return end
        if f == 'esx' and call(function() esx().ShowNotification(text) return true end) then return end
    end
    if mode == 'native' then
        BeginTextCommandThefeedPost('STRING')
        AddTextComponentSubstringPlayerName(text)
        EndTextCommandThefeedPostTicker(false, false)
        return
    end
    UI.toast(text, ntype)
end

-- Progress bar ---------------------------------------------------------------------------------------------

function Bridge.progress(opts)
    if Config.Progress == 'ox_lib' and started('ox_lib') then
        local ok, done = pcall(function()
            return exports.ox_lib:progressBar({
                duration = opts.duration, label = opts.label, canCancel = true, useWhileDead = false,
                disable = { move = true, car = true, combat = true },
                anim = opts.anim and { dict = opts.anim.dict, clip = opts.anim.clip } or nil,
            })
        end)
        if ok then return done end
    end
    return UI.progress(opts)
end

-- Targets --------------------------------------------------------------------------------------------------

local function qbOptions(options)
    local list, dist = {}, 2.0
    for i, o in ipairs(options) do
        list[i] = {
            icon = o.icon, label = o.label,
            canInteract = o.canInteract and function() return o.canInteract() end or nil,
            action = function() o.onSelect() end,
        }
        dist = math.max(dist, o.distance or 2.0)
    end
    return { options = list, distance = dist }
end

function Bridge.addEntityTarget(entity, options)
    local t = Bridge.target
    if t == 'ox_target' then
        exports.ox_target:addLocalEntity(entity, options)
    elseif t == 'qb-target' or t == 'qtarget' then
        exports[t]:AddTargetEntity(entity, qbOptions(options))
    else
        Prompt.add('ent:' .. entity, { entity = entity, options = options })
    end
end

function Bridge.removeEntityTarget(entity)
    local t = Bridge.target
    if t == 'ox_target' then
        call(function() exports.ox_target:removeLocalEntity(entity) end)
    elseif t == 'qb-target' or t == 'qtarget' then
        call(function() exports[t]:RemoveTargetEntity(entity) end)
    else
        Prompt.remove('ent:' .. entity)
    end
end

function Bridge.addZoneTarget(name, coords, radius, options)
    local t = Bridge.target
    if t == 'ox_target' then
        zones[name] = exports.ox_target:addSphereZone({ coords = coords, radius = radius, debug = Config.Debug, options = options })
    elseif t == 'qb-target' or t == 'qtarget' then
        exports[t]:AddCircleZone(name, coords, radius, { name = name, debugPoly = Config.Debug, useZ = true }, qbOptions(options))
        zones[name] = name
    else
        Prompt.add('zone:' .. name, { coords = coords, radius = radius, options = options })
        zones[name] = name
    end
end

function Bridge.removeZoneTarget(name)
    local handle = zones[name]
    if not handle then return end
    zones[name] = nil
    local t = Bridge.target
    if t == 'ox_target' then
        call(function() exports.ox_target:removeZone(handle) end)
    elseif t == 'qb-target' or t == 'qtarget' then
        call(function() exports[t]:RemoveZone(handle) end)
    else
        Prompt.remove('zone:' .. name)
    end
end

-- Fuel -----------------------------------------------------------------------------------------------------

function Bridge.setFuel(veh, amount)
    local f = Bridge.fuel
    if f == 'LegacyFuel' or f == 'cdn-fuel' or f == 'ps-fuel' or f == 'lj-fuel' or f == 'okokGasStation' then
        if call(function() exports[f]:SetFuel(veh, amount) return true end) then return end
    elseif f == 'ox_fuel' or f == 'Renewed-Fuel' then
        Entity(veh).state:set('fuel', amount, true)
    end
    SetVehicleFuelLevel(veh, amount + 0.0)
end
