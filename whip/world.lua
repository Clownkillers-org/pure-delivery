if not IsWhip then return end

World = {}

local npcs = {}
local fixedPoints = {}
local courierPoints = {}
local courierBlips = {}
local bays, bayVersion = {}, 0

local function v3(c) return vector3(c.x + 0.0, c.y + 0.0, c.z + 0.0) end

local function despawnAll()
    for _, n in pairs(npcs) do Whip.core:DespawnNpc(n.npcId) end
    npcs = {}
    for _, id in ipairs(fixedPoints) do Whip.core:RemovePoint(id) end
    fixedPoints = {}
end

local function spawnClerk(key, model, at)
    local npcId, netId = Whip.core:SpawnNpc({
        model = model, coords = vector4(at.x, at.y, at.z, at.w or 0.0), behaviour = 'stand',
        conditions = { invincible = true, canMove = false },
    })
    if not npcId then
        print(('^3[pure-delivery] clerk %s not made: %s^7'):format(key, tostring(netId)))
        return nil
    end
    npcs[key] = { npcId = npcId, netId = netId }
    return netId
end

local function addFixedPoint(def)
    local id, why = Whip.core:AddPoint(def)
    if id then fixedPoints[#fixedPoints + 1] = id else print(('^3[pure-delivery] prompt refused: %s^7'):format(tostring(why))) end
end

local function hubBlip()
    local jc, bl = Config.JobCenter, Config.JobCenter.blip
    if bl and bl.enabled ~= false then
        Whip.core:ShowBlip('everyone', 'hub', { coords = v3(jc.ped), label = jc.label or L('ui_center'),
            sprite = bl.sprite or 478, color = bl.colour or 0, shortRange = true, scale = 0.8 })
    else
        Whip.core:HideBlip('hub')
    end
end

local function restaurantBlips()
    local rb = Config.Blips.restaurants
    for i, r in ipairs(Config.Restaurants) do
        local want = r.blip
        if want == nil then want = rb and rb.enabled end
        if want and not r.removed then
            Whip.core:ShowBlip('everyone', 'rest:' .. i, { coords = v3(r.front), label = r.label,
                sprite = rb.sprite or 52, color = rb.colour or 2, shortRange = true, scale = 0.7 })
        else
            Whip.core:HideBlip('rest:' .. i)
        end
    end
end

function World.build()
    despawnAll()
    local jc = Config.JobCenter
    local hubNet = spawnClerk('hub', jc.model or Config.ClerkModel, jc.ped)
    if hubNet then
        addFixedPoint({
            at = { netId = hubNet, offset = vector3(0.0, 0.0, 0.2) }, label = jc.label or L('ui_center'), icon = 'bag',
            reach = 2.5, focusMode = 'near',
            onUse = function(source) TriggerClientEvent('pure-delivery:client:openBoard', source, 'center') end,
        })
    end
    local PR = Config.PlayerRestaurants
    for i, r in ipairs(Config.Restaurants) do
        if not r.removed then
            local net = spawnClerk('r:' .. i, Config.ClerkModel, r.front)
            if net and PR.enabled and r.job and r.job ~= '' then
                local idx = i
                addFixedPoint({
                    at = { netId = net, offset = vector3(0.0, 0.0, 0.2) }, label = L('t_post'), icon = 'pickup',
                    reach = 2.5, audience = { job = r.job, onDuty = PR.requireOnDuty == true or nil },
                    onUse = function(source)
                        local ok, msg = PlayerOrders.postAtClerk(source, idx)
                        Bridge.notify(source, msg, ok and 'success' or 'error')
                    end,
                })
            end
        end
    end
    hubBlip()
    restaurantBlips()
    bayVersion = bayVersion + 1
end

function World.clerkNet(restIdx)
    local n = npcs['r:' .. restIdx]
    return n and n.netId or nil
end

local function setPoint(src, name, def)
    local list = courierPoints[src] or {}
    courierPoints[src] = list
    if list[name] then Whip.core:RemovePoint(list[name]) list[name] = nil end
    if not def then return end
    def.audience = { people = { src } }
    local id, why = Whip.core:AddPoint(def)
    if id then list[name] = id else print(('^3[pure-delivery] prompt %s refused: %s^7'):format(name, tostring(why))) end
end

function World.collectPrompt(src, restIdx)
    local net = World.clerkNet(restIdx)
    if not net then return end
    setPoint(src, 'collect', {
        at = { netId = net, offset = vector3(0.0, 0.0, 0.2) }, label = L('t_collect'), icon = 'bag', reach = 2.5,
        onUse = function(source) return Delivery.collect(source) end,
    })
end

function World.doorPrompts(src, order)
    local at = v3(order.door.coords) + vector3(0.0, 0.0, 0.3)
    local box = Config.DropOff.enabled
    local label, icon = order.mood == 'away' and L('t_leave') or L('t_deliver'), 'give'
    if box then
        label, icon = L(order.placedAt and 't_photo' or 't_place'), order.placedAt and 'camera' or 'box'
    end
    local function use(source)
        if not Config.DropOff.enabled then return Delivery.hand(source, order.id) end
        TriggerClientEvent('pure-delivery:client:dropoff', source, order.id)
    end
    setPoint(src, 'door:' .. order.id, { at = { coords = at }, label = label, icon = icon, reach = 2.5, onUse = use })
    local CU = Config.Customers
    if not box and CU.enabled and CU.kerbside and order.mood ~= 'away' then
        setPoint(src, 'kerb:' .. order.id, {
            at = { coords = at }, label = label, icon = 'car', reach = 7.0, require = { vehicle = 'in' }, onUse = use,
        })
    end
end

function World.bays(src, label)
    local old = bays[src]
    if (old and old.label) == label and (not old or old.version == bayVersion) then return end
    local spots = label and Locations.bays() or {}
    for i = 1, math.max(old and old.count or 0, #spots) do
        setPoint(src, 'bay:' .. i, spots[i] and {
            at = { coords = v3(spots[i]) + vector3(0.0, 0.0, 0.5) }, label = label, icon = 'garage', reach = 3.0,
            onUse = function(source)
                CreateThread(function() Delivery.scooter(source, i) end)
            end,
        })
    end
    bays[src] = label and { label = label, count = #spots, version = bayVersion } or nil
end

function World.dropPrompt(src, name) setPoint(src, name, nil) end

function World.blip(src, id, spec)
    courierBlips[src] = courierBlips[src] or {}
    local full = ('c%d:%s'):format(src, id)
    courierBlips[src][full] = true
    spec.color = spec.color or Config.Blips.routeColour or 5
    Whip.core:ShowBlip({ people = { src } }, full, spec)
end

function World.dropBlip(src, id)
    local full = ('c%d:%s'):format(src, id)
    if courierBlips[src] then courierBlips[src][full] = nil end
    Whip.core:HideBlip(full)
end

function World.clearCourier(src)
    for _, id in pairs(courierPoints[src] or {}) do Whip.core:RemovePoint(id) end
    courierPoints[src], bays[src] = nil, nil
    for id in pairs(courierBlips[src] or {}) do Whip.core:HideBlip(id) end
    courierBlips[src] = nil
end

local shownSurge = {}
function World.surge(zones)
    local want = {}
    if Config.Surge.enabled then
        for _, z in ipairs(zones or {}) do
            local id = 'surge:' .. z.label
            want[id] = true
            Whip.core:ShowBlip({ job = Config.WhipJob.key, onDuty = true }, id, {
                coords = vector3(z.center.x + 0.0, z.center.y + 0.0, 0.0),
                label = L('b_surge', z.label, math.floor((Config.Surge.bonus or 0) * 100 + 0.5)),
                sprite = 1, color = 1, scale = 1.1, shortRange = false,
            })
        end
    end
    for id in pairs(shownSurge) do if not want[id] then Whip.core:HideBlip(id) end end
    shownSurge = want
end

AddEventHandler('playerDropped', function() World.clearCourier(source) end)

local function rebuildSoon()
    if World._pending then return end
    World._pending = true
    SetTimeout(500, function() World._pending = false World.build() end)
end
Whip.onConfigChanged('Blips', rebuildSoon)
Whip.onConfigChanged('JobCenter', rebuildSoon)
Whip.onConfigChanged('PlayerRestaurants', rebuildSoon)
Whip.onConfigChanged('ScooterBays', function() bayVersion = bayVersion + 1 end)
World.rebuildSoon = function()
    if Locations.ready then rebuildSoon() end
end

function World.lost()
    npcs, fixedPoints, courierPoints, courierBlips, shownSurge, bays = {}, {}, {}, {}, {}, {}
end
