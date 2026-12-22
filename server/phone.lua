Phone = {}

local NS = 'pure-delivery:phone:'
local APP = 'courier'

local function running(res) return GetResourceState(res) == 'started' end
local function whipPhone() return IsWhip and Config.Phone.courierApp and running('whip_phone') end

local pureApp = false
local function purePhone() return pureApp and running('pure-phone') end

local function strings()
    local keys = {
        'ph_app', 'ui_center', 'ui_offduty_phone', 'ui_mark_hub', 'ui_earned', 'ui_deliveries', 'ui_streak', 'ui_rating',
        'ui_today', 'ui_total', 'ui_waiting_phone', 'ui_paused_note', 'ui_pause', 'ui_resume', 'ui_stop', 'ui_abandon',
        'o_accept', 'o_decline', 'o_pay', 'ui_tag_next', 'ui_tag_done', 'ui_history', 'hi_week', 'hi_best', 'hi_last',
        'hi_none', 'hi_leaders', 'ui_level', 'ph_route', 'ph_now', 'ph_offer', 'ph_order', 'ph_shop', 'ph_pickup',
        'ph_deliver', 'ph_list', 'ph_left', 'ph_refund', 'door_fallback', 'ph_signed_off', 'ui_back', 'ph_confirm_stop',
        'ph_confirm_abandon', 'ui_pay_into', 'ui_bank', 'ui_cash', 'ui_new_scooter', 't_photo', 'h_photo',
    }
    local t = {}
    for _, k in ipairs(keys) do t[k] = L(k) end
    return t
end

local function view(src, state)
    state = state or Delivery.buildState(src)
    state.t = strings()
    state.hub = Config.JobCenter.label
    state.streakPct = math.floor(math.min((state.streak or 0) * Config.Pay.streakStep, Config.Pay.streakCap) * 100 + 0.5)
    state.history = Config.History.enabled or nil
    return state
end

function Phone.push(src, state)
    if not whipPhone() and not purePhone() then return end
    local v = view(src, state)
    if whipPhone() then exports.whip_phone:Push(src, APP, 'state', v) end
    if purePhone() then exports['pure-phone']:pushToApp(src, APP, 'state', v) end
end

local function notifyWhipPhone(src, offer, title, body)
    exports.whip_phone:Notify(src, {
        app = APP, key = 'offer', title = title, text = body, kind = 'command',
        life = math.max(3, (offer.left or Config.Offers.timeoutS)) * 1000,
        actions = {
            { act = 'decline', label = L('o_decline'), tone = 'reject' },
            { act = 'accept', label = L('o_accept'), tone = 'accept' },
        },
        data = { id = offer.id },
    })
end

local function notifyPurePhone(src, offer, title, body)
    exports['pure-phone']:notify(src, {
        app = pureApp and APP or Config.Phone.app or 'system', title = title, body = body, data = { offer = offer.id },
    })
end

local function notifyQs(src, _, title, body)
    exports['qs-smartphone']:sendPhoneNotification(src, {
        appId = Config.Phone.qsApp or 'messages', title = title, text = body, closeTimeout = 5000,
    })
end

local SERVER_PHONES = {
    { 'whip_phone', notifyWhipPhone }, { 'pure-phone', notifyPurePhone }, { 'qs-smartphone', notifyQs },
}

function Phone.offer(src, offer, title, body)
    local PH = Config.Phone
    if not PH.enabled then return end
    local want = PH.resource or 'auto'
    local told = false
    for _, phone in ipairs(SERVER_PHONES) do
        local res = phone[1]
        if (want == 'auto' or want == res) and running(res) and (res ~= 'whip_phone' or whipPhone()) then
            local ok, why = pcall(phone[2], src, offer, title, body)
            if not ok then print(('^3[pure-delivery] %s notification failed: %s^7'):format(res, tostring(why))) end
            told = true
        end
    end
    if not told then TriggerClientEvent('pure-delivery:client:phone', src, title, body) end
end

function Phone.offerGone(src)
    if whipPhone() then exports.whip_phone:Push(src, APP, 'offerGone', {}) end
    if purePhone() then exports['pure-phone']:pushToApp(src, APP, 'offerGone', {}) end
end

local function idOf(args) return type(args) == 'table' and type(args.id) == 'string' and args.id:sub(1, 40) or nil end

local ACTIONS = {
    state = function(src, charId) return view(src, Delivery.buildState(src, Storage.getStats(charId))) end,
    accept = function(src, _, args)
        local r = Delivery.accept(src, idOf(args))
        if not r.ok then return false, r.err or L('order_unknown') end
        return view(src, r.state)
    end,
    decline = function(src, _, args)
        local r = Delivery.decline(src, idOf(args))
        if not r.ok then return false, r.err or L('order_unknown') end
        return view(src, r.state)
    end,
    pause = function(src)
        local r = Delivery.pause(src)
        if not r.ok then return false, L('not_on') end
        return view(src, r.state)
    end,
    abandon = function(src)
        local r = Delivery.abandon(src)
        if not r.ok then return false, L('not_on') end
        return view(src, r.state)
    end,
    signoff = function(src)
        if not Delivery.session(src) then return false, L('not_on') end
        Delivery.endShift(src, 'manual')
        return view(src, { onDuty = false })
    end,
    payto = function(src, _, args)
        local to = type(args) == 'table' and args.to
        if to ~= 'cash' and to ~= 'bank' then return false end
        local r = Delivery.payTo(src, to)
        if not r.ok then return false, L('not_on') end
        return view(src, r.state)
    end,
    scooter = function(src)
        if not Scooter.atHub(src) then
            Bridge.waypoint(src, Config.JobCenter.scooter)
            return false, L('bay_go')
        end
        local r = Delivery.scooter(src)
        if not r.ok then return false, r.err or L('not_on') end
        return view(src, r.state)
    end,
    photo = function(src, _, args)
        local id = idOf(args)
        local ready, why = Delivery.canPhoto(src, id)
        if not ready then return false, why or L('order_unknown') end
        if whipPhone() then exports.whip_phone:Close(src) end
        TriggerClientEvent('pure-delivery:client:dropoff', src, id)
        return true
    end,
    history = function(_, charId) return History.view(charId) or false, L('hi_none') end,
    route = function(src)
        if not Delivery.session(src) then
            Bridge.waypoint(src, Config.JobCenter.ped)
        else
            Delivery.push(src)
        end
        return true
    end,
}
local RATES = { state = 300, accept = 250, decline = 250, pause = 500, abandon = 500, signoff = 1000, history = 1000, route = 1000,
    payto = 300, scooter = 2000, photo = 1000 }

local lastAt = {}
local function pureRequest(name)
    return function(src, data)
        local charId = Bridge.identifier(src)
        if not charId then return { error = L('no_answer') } end
        local now = GetGameTimer()
        lastAt[src] = lastAt[src] or {}
        if lastAt[src][name] and now - lastAt[src][name] < RATES[name] then return { error = L('no_answer') } end
        lastAt[src][name] = now
        local r, why = ACTIONS[name](src, charId, data)
        if r == false or r == nil then return { error = why or L('no_answer') } end
        return r
    end
end
AddEventHandler('playerDropped', function() lastAt[source] = nil end)

local function registerPureApp()
    if not Config.Phone.courierApp or not running('pure-phone') then return end
    local ok, done, why = pcall(function()
        return exports['pure-phone']:registerApp({
            id = APP,
            name = { en = 'Courier', tr = 'Kurye' },
            icon = 'web/purephone/icon.png',
            page = 'web/purephone/index.html',
            category = 'productivity',
            default = true,
            author = 'PureFX',
            description = {
                en = 'Delivery offers, your current order, the route and your earnings, for couriers on Pure Delivery.',
                tr = 'Pure Delivery kuryeleri için teklifler, mevcut sipariş, rota ve kazançlar.',
            },
            api = 1,
        })
    end)
    pureApp = ok and done and true or false
    if not pureApp then
        print(('^3[pure-delivery] Courier app not added to pure-phone: %s^7'):format(tostring(ok and why or done)))
        return
    end
    for name in pairs(ACTIONS) do exports['pure-phone']:onAppRequest(name, pureRequest(name)) end
end

CreateThread(function() Wait(500) registerPureApp() end)
AddEventHandler('onResourceStart', function(res)
    if res == 'pure-phone' then SetTimeout(500, registerPureApp) end
end)

function Phone.start()
    if not IsWhip then return end
    for name, fn in pairs(ACTIONS) do
        Whip.core:SecureCallback(NS .. name, { rateLimit = RATES[name], burst = 3, params = { { 'args', 'any' } } },
            function(src, player, args) return fn(src, player.charId, args) end)
    end
end
