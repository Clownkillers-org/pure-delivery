-- Integrations (server): Discord logs, phone notifications for offers, and player-run restaurants' posted orders.
-- Each one returns at once when it is turned off; Discord only sends when a webhook is set, in batches.

Discord = {}
PlayerOrders = { queue = {} }

-- Discord ---------------------------------------------------------------------------------------------------------

local buffer, flushing = {}, false

local function flush()
    flushing = false
    local D = Config.Discord
    if not D or not D.webhook or D.webhook == '' or #buffer == 0 then buffer = {} return end
    local text = table.concat(buffer, '\n')
    buffer = {}
    if #text > 3900 then text = text:sub(1, 3900) .. '\n...' end
    PerformHttpRequest(D.webhook, function() end, 'POST', json.encode({
        username = 'pure-delivery',
        embeds = { { description = text, color = 16618685, timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ') } },
    }), { ['Content-Type'] = 'application/json' })
end

-- kind: 'shifts' | 'payouts' | 'suspect' | 'admin' (each can be turned off)
function Discord.log(kind, text)
    local D = Config.Discord
    if not D or not D.webhook or D.webhook == '' or D[kind] == false then return end
    buffer[#buffer + 1] = text
    if not flushing then
        flushing = true
        SetTimeout(5000, flush)
    end
end

-- Phone -----------------------------------------------------------------------------------------------------------

function PhoneNotify(src, title, body)
    local PH = Config.Phone
    if not PH or not PH.enabled then return end
    local res = PH.resource or 'auto'
    if (res == 'auto' or res == 'pure-phone') and GetResourceState('pure-phone') == 'started' then
        pcall(function() exports['pure-phone']:notify(src, { app = PH.app or 'system', title = title, body = body }) end)
        return
    end
    -- qs-smartphone (V3): server export sendPhoneNotification (quasar-store.com/docs/smartphone/commands-and-exports)
    if (res == 'auto' or res == 'qs-smartphone') and GetResourceState('qs-smartphone') == 'started' then
        pcall(function()
            exports['qs-smartphone']:sendPhoneNotification(src, { appId = PH.qsApp or 'messages', title = title, text = body, closeTimeout = 5000 })
        end)
        return
    end
    TriggerClientEvent('pure-delivery:client:phone', src, title, body)
end

-- Player-run restaurants ------------------------------------------------------------------------------------------

local seq = 0

local function enabled() return Config.PlayerRestaurants and Config.PlayerRestaurants.enabled end

local function queuedFor(restIdx)
    local n = 0
    for _, e in ipairs(PlayerOrders.queue) do if e.rest == restIdx then n = n + 1 end end
    return n
end

-- drops orders past their time or of restaurants that lost their job / were removed
local function prune()
    local now, keep = os.time(), {}
    local life = (Config.PlayerRestaurants.expireMin or 20) * 60
    for _, e in ipairs(PlayerOrders.queue) do
        local r = Config.Restaurants[e.rest]
        if now - e.at < life and r and not r.removed and r.job then
            keep[#keep + 1] = e
        elseif e.by and GetPlayerName(e.by) then
            TriggerClientEvent('pure-delivery:client:notify', e.by, L('pr_expired', r and r.label or '?'), 'error')
        end
    end
    PlayerOrders.queue = keep
end

-- the oldest posted order, taken off the queue (nil when none)
function PlayerOrders.take()
    if not enabled() or #PlayerOrders.queue == 0 then return nil end
    prune()
    return table.remove(PlayerOrders.queue, 1)
end

-- a taken order that was not delivered goes back to the front
function PlayerOrders.requeue(e)
    if e and enabled() then table.insert(PlayerOrders.queue, 1, e) end
end

local function tellStaff(e, msg, kind)
    if e.by and GetPlayerName(e.by) then TriggerClientEvent('pure-delivery:client:notify', e.by, msg, kind or 'inform') end
end

function PlayerOrders.accepted(e) tellStaff(e, L('pr_taken')) end

-- delivered: the business gets its cut
function PlayerOrders.delivered(e, pay)
    local PR = Config.PlayerRestaurants
    local cut = math.floor(pay * (PR.cut or 0) + 0.5)
    if cut > 0 then Bridge.societyPay(e.job, cut) end
    tellStaff(e, L('pr_delivered', cut), 'success')
    return cut
end

-- staff post an order at their restaurant's clerk (or another script posts it for them)
local function post(src, restIdx, text, fromExport)
    if not enabled() then return false, L('pr_off') end
    local r = type(restIdx) == 'number' and Config.Restaurants[restIdx] or nil
    if not r or r.removed or not r.job then return false, L('pr_no_job') end
    -- another script calling the export vouches for its player (works without framework jobs too)
    if not fromExport then
        local job, onduty = Bridge.jobName(src)
        if job ~= r.job then return false, L('pr_not_staff') end
        if Config.PlayerRestaurants.requireOnDuty and onduty == false then return false, L('not_on_duty') end
        local ped = GetPlayerPed(src)
        if ped == 0 or #(GetEntityCoords(ped) - vec3(r.front.x, r.front.y, r.front.z)) > Config.FrontRadius * 2 then
            return false, L('too_far')
        end
    end
    prune()
    if queuedFor(restIdx) >= (Config.PlayerRestaurants.maxQueued or 5) then return false, L('pr_full') end
    seq = seq + 1
    PlayerOrders.queue[#PlayerOrders.queue + 1] = {
        id = seq, rest = restIdx, items = type(text) == 'string' and text:gsub('[%c<>]', ''):sub(1, 80) or nil,
        by = src, job = r.job, at = os.time(),
    }
    Discord.log('payouts', ('Order posted at %s by %s'):format(r.label, GetPlayerName(src) or src))
    return true, L('pr_posted')
end

local postAt = {}
RPC.register('postOrder', function(src, restIdx)
    local now = GetGameTimer()
    if postAt[src] and now - postAt[src] < 3000 then return { ok = false } end
    postAt[src] = now
    local r = Config.Restaurants[restIdx]
    local menu = r and r.menu
    local text
    if type(menu) == 'table' and #menu > 0 then text = menu[math.random(#menu)] end
    local ok, msg = post(src, restIdx, text, false)
    return { ok = ok, err = not ok and msg or nil, msg = ok and msg or nil }
end)

-- exports['pure-delivery']:PostOrder(src, 'burgershot', '2x Burger, Cola') -> ok, message
exports('PostOrder', function(src, restId, text)
    for i, r in ipairs(Config.Restaurants) do
        if r.id == restId then return post(src, i, text, true) end
    end
    return false, L('pr_no_job')
end)

AddEventHandler('playerDropped', function() postAt[source] = nil end)
