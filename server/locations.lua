Locations = { ready = false }
Doors = {}

local function plain(v) return v and { x = v.x, y = v.y, z = v.z, w = v.w or 0.0 } or nil end
local function v4(t)
    if type(t) ~= 'table' and type(t) ~= 'vector4' and type(t) ~= 'vector3' then return nil end
    local x, y, z, w = tonumber(t.x), tonumber(t.y), tonumber(t.z), type(t) ~= 'vector3' and tonumber(t.w) or 0
    if not x or not y or not z then return nil end
    return vec4(x + 0.0, y + 0.0, z + 0.0, w + 0.0)
end

local function cleanLabel(s)
    if type(s) ~= 'string' then return nil end
    s = s:gsub('[%c<>]', ''):sub(1, 48)
    if s:gsub('%s', '') == '' then return nil end
    return s
end

local function cleanMenu(list)
    local menu = {}
    for _, raw in ipairs(type(list) == 'table' and list or {}) do
        if type(raw) == 'string' then
            local item = raw:gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 32)
            if item ~= '' and #menu < 20 then menu[#menu + 1] = item end
        end
    end
    return #menu > 0 and menu or nil
end

local function cleanJob(s)
    local job = type(s) == 'string' and s:gsub('[^%w_%-]', ''):sub(1, 32) or ''
    return job ~= '' and job or nil
end

local function cleanPay(m)
    m = tonumber(m)
    return m and math.max(0.1, math.min(5.0, math.floor(m * 100 + 0.5) / 100)) or nil
end

local function defaultDoors()
    local list = {}
    for i, d in ipairs(Config.Doors) do
        list[i] = { id = ('d%d'):format(i), label = d.label, coords = v4(d.coords) }
    end
    return list
end

local function snapshot()
    local rests = {}
    for _, r in ipairs(Config.Restaurants) do
        if not r.deleted then
            rests[#rests + 1] = {
                id = r.id, label = r.label, front = plain(r.front), removed = r.removed or nil, custom = r.custom or nil,
                payMult = r.payMult, menu = r.menu, blip = r.blip, job = r.job,
            }
        end
    end
    local doors = {}
    for i, d in ipairs(Doors) do doors[i] = { id = d.id, label = d.label, coords = plain(d.coords), custom = d.custom or nil } end
    local jc = Config.JobCenter
    return { restaurants = rests, doors = doors, jobCenter = { ped = plain(jc.ped), scooter = plain(jc.scooter) } }
end

local defaults = snapshot()
local hubScooter = Config.JobCenter.scooter
local defaultIds = {}
for _, r in ipairs(Config.Restaurants) do defaultIds[r.id] = true end

local function apply(data)
    if type(data.jobCenter) == 'table' then
        Config.JobCenter.ped = v4(data.jobCenter.ped) or Config.JobCenter.ped
        Config.JobCenter.scooter = v4(data.jobCenter.scooter) or Config.JobCenter.scooter
    end
    if type(data.restaurants) == 'table' then
        local byId = {}
        for _, r in ipairs(Config.Restaurants) do byId[r.id] = r end
        for _, r in ipairs(data.restaurants) do
            local front = type(r) == 'table' and v4(r.front)
            local cur = front and byId[r.id]
            if front and not cur and type(r.id) == 'string' and #r.id <= 40 then
                cur = { id = r.id, label = r.id, custom = true }
                byId[r.id] = cur
                Config.Restaurants[#Config.Restaurants + 1] = cur
            end
            if cur then
                cur.label = cleanLabel(r.label) or cur.label
                cur.front = front
                cur.removed = r.removed == true or nil
                cur.deleted = nil
                if r.payMult ~= nil then cur.payMult = cleanPay(r.payMult) end
                if type(r.menu) == 'table' then cur.menu = cleanMenu(r.menu) end
                if type(r.blip) == 'boolean' then cur.blip = r.blip else cur.blip = nil end
                cur.job = cleanJob(r.job)
            end
        end
    end
    if type(data.doors) == 'table' then
        local list = {}
        for _, d in ipairs(data.doors) do
            local at = type(d) == 'table' and v4(d.coords)
            if at and #list < 2000 then
                list[#list + 1] = { id = tostring(d.id):sub(1, 40), label = cleanLabel(d.label), coords = at, custom = d.custom == true or nil }
            end
        end
        if #list > 0 then Doors = list end
    end
end

function Locations.bays()
    local at = Config.JobCenter.scooter
    local list = { at }
    if #(at.xyz - hubScooter.xyz) < 0.5 then
        for _, spot in ipairs(Config.ScooterBays.spots or {}) do list[#list + 1] = v4(spot) end
    end
    return list
end

function Locations.public()
    local rests = {}
    for i, r in ipairs(Config.Restaurants) do
        rests[i] = { id = r.id, label = r.label, front = r.front, removed = r.removed, deleted = r.deleted, blip = r.blip, job = r.job }
    end
    return { restaurants = rests, jobCenter = { ped = Config.JobCenter.ped, scooter = Config.JobCenter.scooter, bays = Locations.bays() } }
end

function Locations.broadcast()
    TriggerClientEvent('pure-delivery:client:locations', -1, Locations.public())
    World.rebuildSoon()
end

local function save() Storage.saveLocations(snapshot()) end

Locations.snapshot = snapshot

function Locations.import(data)
    if type(data) ~= 'table' then return end
    apply(data)
    save()
    Locations.broadcast()
end

function Locations.load()
    Doors = defaultDoors()
    local data = Storage.loadLocations()
    if type(data) == 'table' then apply(data) end
    Locations.ready = true
    TriggerClientEvent('pure-delivery:client:locations', -1, Locations.public())
    print(('[pure-delivery] %d restaurants, %d customer doors'):format(#Config.Restaurants, #Doors))
end

RPC.register('locations', { rateLimit = 2000, burst = 2, whileDead = true }, function() return Locations.public() end)

local STAND = IsWhip and 1.0 or 0.0

local function here(src, lift)
    local ped = GetPlayerPed(src)
    if ped == 0 then return nil end
    local c = GetEntityCoords(ped)
    return vec4(c.x, c.y, c.z - 1.0 + (lift or 0.0), GetEntityHeading(ped))
end

local function restaurant(idx) return type(idx) == 'number' and Config.Restaurants[idx] or nil end

local function door(id)
    for i, d in ipairs(Doors) do
        if d.id == id then return d, i end
    end
end

local function activeCount()
    local n = 0
    for _, r in ipairs(Config.Restaurants) do if not r.removed then n = n + 1 end end
    return n
end

local actions = {}

actions.setCenterPed = function(src)
    Config.JobCenter.ped = here(src, STAND)
    return L('adm_center_moved')
end

actions.setCenterScooter = function(src)
    Config.JobCenter.scooter = here(src, 0.3)
    return L('adm_center_scooter_moved')
end

actions.setFront = function(src, args)
    local r = restaurant(args.idx)
    if not r or r.deleted then return nil end
    r.front = here(src, STAND)
    Routes.forget('r:' .. r.id .. '>')
    return L('adm_front', r.label)
end

actions.renameRestaurant = function(_, args)
    local r = restaurant(args.idx)
    if not r or r.deleted then return nil end
    local label = cleanLabel(args.label)
    if not label then return nil, L('adm_need_label') end
    r.label = label
    return L('adm_renamed', label)
end

actions.toggleRestaurant = function(_, args)
    local r = restaurant(args.idx)
    if not r or r.deleted then return nil end
    if r.removed then
        r.removed = nil
        return L('adm_rest_back', r.label)
    end
    if activeCount() <= 1 then return nil, L('adm_rest_last') end
    r.removed = true
    return L('adm_rest_removed', r.label)
end

actions.deleteRestaurant = function(_, args)
    local r = restaurant(args.idx)
    if not r or r.deleted then return nil end
    if defaultIds[r.id] then return nil, L('adm_default_no_delete') end
    if not r.removed and activeCount() <= 1 then return nil, L('adm_rest_last') end
    r.removed, r.deleted = true, true
    return L('adm_deleted', r.label)
end

actions.addRestaurant = function(src, args)
    local label = cleanLabel(args.label)
    if not label then return nil, L('adm_need_label') end
    Config.Restaurants[#Config.Restaurants + 1] = {
        id = ('c%d%03d'):format(os.time(), math.random(0, 999)), label = label, front = here(src, STAND), custom = true,
    }
    return L('adm_rest_added', label)
end

actions.setRestaurantPay = function(_, args)
    local r = restaurant(args.idx)
    local m = cleanPay(args.value)
    if not r or r.deleted or not m then return nil end
    r.payMult = m
    return L('adm_rest_pay', r.label, r.payMult)
end

actions.setRestaurantMenu = function(_, args)
    local r = restaurant(args.idx)
    if not r or r.deleted or type(args.value) ~= 'string' then return nil end
    local items = {}
    for item in args.value:gmatch('[^,]+') do items[#items + 1] = item end
    r.menu = cleanMenu(items)
    return L('adm_rest_menu', r.label, r.menu and #r.menu or 0)
end

actions.setRestaurantJob = function(_, args)
    local r = restaurant(args.idx)
    if not r or r.deleted or type(args.value) ~= 'string' then return nil end
    r.job = cleanJob(args.value)
    return L('adm_rest_job', r.label, r.job or '-')
end

actions.cycleRestaurantBlip = function(_, args)
    local r = restaurant(args.idx)
    if not r or r.deleted then return nil end
    if r.blip == nil then r.blip = true elseif r.blip == true then r.blip = false else r.blip = nil end
    return L('adm_saved')
end

actions.addDoor = function(src, args)
    Doors[#Doors + 1] = {
        id = ('c%d%03d'):format(os.time(), math.random(0, 999)), label = cleanLabel(args.label), coords = here(src, 1.0), custom = true,
    }
    return L('adm_door_added')
end

actions.moveDoor = function(src, args)
    local d = door(args.id)
    if not d then return nil end
    d.coords = here(src, 1.0)
    Routes.forget('>' .. d.id, true)
    return L('adm_door_moved')
end

actions.renameDoor = function(_, args)
    local d = door(args.id)
    if not d then return nil end
    d.label = cleanLabel(args.label)
    return L('adm_saved')
end

actions.deleteDoor = function(_, args)
    local d, i = door(args.id)
    if not d then return nil end
    if #Doors <= 1 then return nil, L('adm_door_last') end
    table.remove(Doors, i)
    return L('adm_door_deleted')
end

actions.reset = function()
    for _, r in ipairs(Config.Restaurants) do
        if not defaultIds[r.id] then r.removed, r.deleted = true, true end
    end
    apply(defaults)
    for _, r in ipairs(Config.Restaurants) do
        if defaultIds[r.id] then r.removed = nil end
    end
    Doors = defaultDoors()
    Storage.clearLocations()
    return L('adm_reset_done')
end

function Locations.adminData()
    local rests = {}
    for i, r in ipairs(Config.Restaurants) do
        rests[i] = {
            idx = i, id = r.id, label = r.label, front = r.front, removed = r.removed, deleted = r.deleted, custom = r.custom,
            payMult = r.payMult or 1.0, menu = r.menu and table.concat(r.menu, ', ') or '', blip = r.blip, job = r.job or '',
        }
    end
    local doors = {}
    for i, d in ipairs(Doors) do doors[i] = { id = d.id, label = d.label, coords = d.coords, custom = d.custom } end
    return { restaurants = rests, doors = doors, jobCenter = { ped = Config.JobCenter.ped, scooter = Config.JobCenter.scooter } }
end

RPC.register('adminData', { rateLimit = 500, burst = 3 }, function(src)
    if not Bridge.isAdmin(src) then return nil end
    return Locations.adminData()
end)

RPC.register('admin', { rateLimit = 150, burst = 6, params = { { 'action', 'key', 40 }, { 'args', 'any' } } }, function(src, action, args)
    if not Bridge.isAdmin(src) then return { ok = false, err = L('adm_denied') } end
    local fn = actions[action]
    if not fn or not Locations.ready then return { ok = false } end
    local msg, err = fn(src, type(args) == 'table' and args or {})
    if not msg then return { ok = false, err = err } end
    if action ~= 'reset' then save() end
    Locations.broadcast()
    print(('[pure-delivery] %s (%s) location edit: %s'):format(Bridge.charName(src), src, action))
    Bridge.log(src, 'delivery_place_edit', action)
    Discord.log('admin', ('%s edited places: %s'):format(Bridge.charName(src), action))
    return { ok = true, msg = msg, data = Locations.adminData() }
end)
