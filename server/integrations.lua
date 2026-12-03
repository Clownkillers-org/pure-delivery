Discord = {}
PlayerOrders = { queue = {} }

local buffer, flushing = {}, false

local function webhook()
    local url = GetConvar('pure_delivery_webhook', '')
    return url ~= '' and url or Config.Discord.webhook or ''
end

local function flush()
    flushing = false
    local url = webhook()
    if url == '' or #buffer == 0 then buffer = {} return end
    local text = table.concat(buffer, '\n')
    buffer = {}
    if #text > 3900 then text = text:sub(1, 3900) .. '\n...' end
    PerformHttpRequest(url, function() end, 'POST', json.encode({
        username = 'pure-delivery',
        embeds = { { description = text, color = 16618685, timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ') } },
    }), { ['Content-Type'] = 'application/json' })
end

function Discord.log(kind, text)
    if webhook() == '' or Config.Discord[kind] == false then return end
    buffer[#buffer + 1] = text
    if not flushing then
        flushing = true
        SetTimeout(5000, flush)
    end
end

local seq = 0

local function enabled() return Config.PlayerRestaurants and Config.PlayerRestaurants.enabled end

local function queuedFor(restIdx)
    local n = 0
    for _, e in ipairs(PlayerOrders.queue) do if e.rest == restIdx then n = n + 1 end end
    return n
end

local function tellStaff(e, msg, kind)
    if e.by and GetPlayerName(e.by) and Bridge.identifier(e.by) == e.byId then Bridge.notify(e.by, msg, kind) end
end

local function prune()
    local now, keep = os.time(), {}
    local life = (Config.PlayerRestaurants.expireMin or 20) * 60
    for _, e in ipairs(PlayerOrders.queue) do
        local r = Config.Restaurants[e.rest]
        if now - e.at < life and r and not r.removed and r.job then
            keep[#keep + 1] = e
        else
            tellStaff(e, L('pr_expired', r and r.label or '?'), 'error')
        end
    end
    PlayerOrders.queue = keep
end

function PlayerOrders.take()
    if not enabled() or #PlayerOrders.queue == 0 then return nil end
    prune()
    return table.remove(PlayerOrders.queue, 1)
end

function PlayerOrders.requeue(e)
    if e and enabled() then table.insert(PlayerOrders.queue, 1, e) end
end

function PlayerOrders.accepted(e) tellStaff(e, L('pr_taken')) end

function PlayerOrders.delivered(e, pay, courierId)
    local PR = Config.PlayerRestaurants
    local cut = math.floor(pay * (PR.cut or 0) + 0.5)
    if cut > 0 then
        local r = Config.Restaurants[e.rest]
        CreateThread(function() Bridge.societyPay(e.job, cut, courierId, r and r.label) end)
    end
    tellStaff(e, L('pr_delivered', cut), 'success')
    return cut
end

local function post(src, restIdx, text, fromExport)
    if not enabled() then return false, L('pr_off') end
    local r = type(restIdx) == 'number' and Config.Restaurants[restIdx] or nil
    if not r or r.removed or not r.job then return false, L('pr_no_job') end

    if not fromExport then
        local staff, why = Bridge.isStaff(src, r.job)
        if not staff then return false, why end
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
        by = src, byId = src and src > 0 and Bridge.identifier(src) or nil, job = r.job, at = os.time(),
    }
    if src and src > 0 then Bridge.log(src, 'delivery_order_posted', r.label) end
    Discord.log('payouts', ('Order posted at %s by %s'):format(r.label, src and GetPlayerName(src) or '?'))
    return true, L('pr_posted')
end

local postAt = {}
function PlayerOrders.postAtClerk(src, restIdx)
    local now = GetGameTimer()
    if postAt[src] and now - postAt[src] < 3000 then return false, L('pr_slow') end
    postAt[src] = now
    local r = Config.Restaurants[restIdx]
    local menu = r and r.menu
    local text
    if type(menu) == 'table' and #menu > 0 then text = menu[math.random(#menu)] end
    return post(src, restIdx, text, false)
end

if not IsWhip then
    RPC.register('postOrder', { rateLimit = 500, params = { { 'restIdx', 'number' } } }, function(src, restIdx)
        local ok, msg = PlayerOrders.postAtClerk(src, restIdx)
        return { ok = ok, err = not ok and msg or nil, msg = ok and msg or nil }
    end)
end

exports('PostOrder', function(src, restId, text)
    for i, r in ipairs(Config.Restaurants) do
        if r.id == restId then return post(src, i, text, true) end
    end
    return false, L('pr_no_job')
end)

AddEventHandler('playerDropped', function() postAt[source] = nil end)
