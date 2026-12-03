-- Location editor (admin, Config.Commands.admin). The server checks the permission and reads the admin's position
-- itself (server/locations.lua); this file shows the page, draws the point markers and forwards the clicks. While
-- the editor is open the keyboard still walks the ped (the mouse stays on the page), so you can walk to the next
-- spot with it open; typing in a name field hands the keyboard to the page.

Admin = {}

local SHOW_RANGE = 300.0
local open = false
local pinned = false
local drawing = false
local data = nil
local BLOCKED = { 1, 2, 24, 25, 37, 44, 68, 69, 70, 91, 92, 106, 140, 141, 142, 199, 200, 245, 257, 263, 322 }

function Admin.isOpen() return open end

Admin.harvesting = false
Admin.flagged = {}

-- the settings schema for the page, labels in the player's language (locale keys set_<key> / setd_<key> win)
local function tr(key, fallback)
    local s = L(key)
    return s ~= key and s or fallback
end

function Admin.schemaView()
    local cats = {}
    for i, c in ipairs(Settings.categories) do cats[i] = { id = c.id, label = tr('setc_' .. c.id, c.label) } end
    local rows = {}
    for i, r in ipairs(Settings.schema) do
        local row = {
            key = r.key, cat = r.cat, type = r.type, basic = r.basic or nil, restart = r.restart or nil,
            label = tr('set_' .. r.key, r.label), desc = r.desc and tr('setd_' .. r.key, r.desc) or nil,
            min = r.min, max = r.max, step = r.step, fmt = r.fmt,
        }
        if r.choices then
            row.choices = {}
            for j, c in ipairs(r.choices) do row.choices[j] = { value = c.value, label = c.label } end
        end
        if r.presets then
            row.choices = {}
            for j, p in ipairs(r.presets) do row.choices[j] = { value = j, label = p.label } end
        end
        rows[i] = row
    end
    return {
        cats = cats, rows = rows,
        t = {
            title = L('set_title'), basic = L('set_basic'), advanced = L('set_advanced'), custom = L('set_custom'),
            restart = L('set_restart'), reset = L('set_reset'), changed = L('set_changed'), on = L('set_on'), off = L('set_off'),
        },
    }
end

local function pos() return GetEntityCoords(PlayerPedId()) end
local function dist(c) return math.floor(#(pos() - vec3(c.x, c.y, c.z)) + 0.5) end
local function plain(c) return c and { x = c.x, y = c.y, z = c.z, w = c.w } or nil end

local streetCache = {}
local function street(c)
    local key = ('%.0f,%.0f'):format(c.x, c.y)
    if streetCache[key] then return streetCache[key] end
    local s = GetStreetNameAtCoord(c.x, c.y, c.z)
    local name = s and GetStreetNameFromHashKey(s) or ''
    if name == '' then name = GetLabelText(GetNameOfZone(c.x, c.y, c.z)) end
    streetCache[key] = name
    return name
end

-- every editable point: { cat, key, label, coords (feet), removed }
local function points()
    local list = {}
    if not data then return list end
    local jc = data.jobCenter
    if jc.ped then list[#list + 1] = { cat = 'center', key = 'center', label = L('lbl_center'), coords = vec3(jc.ped.x, jc.ped.y, jc.ped.z) } end
    if jc.scooter then
        list[#list + 1] = { cat = 'center', key = 'center_scooter', label = L('lbl_center_scooter'), coords = vec3(jc.scooter.x, jc.scooter.y, jc.scooter.z - 0.3) }
    end
    for _, r in ipairs(data.restaurants) do
        if not r.deleted then
            list[#list + 1] = { cat = 'restaurants', key = r.idx, label = L('lbl_front', r.label), coords = vec3(r.front.x, r.front.y, r.front.z), removed = r.removed }
        end
    end
    for i, d in ipairs(data.doors) do
        list[#list + 1] = { cat = 'doors', key = d.id, label = L('lbl_door', d.label or street(d.coords)), coords = vec3(d.coords.x, d.coords.y, d.coords.z - 1.0), n = i }
    end
    return list
end

-- the page's view: categories with their rows, distances fresh
local function view()
    local center = {
        { key = 'center', label = L('adm_center_ped'), desc = L('adm_center_ped_desc'), dist = dist(data.jobCenter.ped), coords = plain(data.jobCenter.ped) },
        { key = 'center_scooter', label = L('adm_center_scooter'), desc = L('adm_center_scooter_desc'), dist = dist(data.jobCenter.scooter), coords = plain(data.jobCenter.scooter) },
    }
    local rests, active = {}, 0
    for _, r in ipairs(data.restaurants) do
        if not r.deleted then
            if not r.removed then active = active + 1 end
            rests[#rests + 1] = {
                key = r.idx, label = r.label, dist = dist(r.front), coords = plain(r.front), removed = r.removed or nil,
                custom = r.custom or nil, desc = L('adm_front_desc'),
                payMult = r.payMult or 1.0, menu = r.menu or '', job = r.job or '',
                blip = r.blip == nil and L('adm_blip_default') or (r.blip and L('set_on') or L('set_off')),
                sub = r.removed and L('adm_disabled') or (r.custom and L('adm_custom') or L('adm_default')),
            }
        end
    end
    local doors = {}
    for i, d in ipairs(data.doors) do
        doors[#doors + 1] = {
            key = d.id, label = d.label or street(d.coords), rawLabel = d.label or '', dist = dist(d.coords), coords = plain(d.coords),
            custom = d.custom or nil, desc = L('adm_door_desc'), sub = L('adm_door_n', i),
        }
    end
    table.sort(doors, function(a, b) return a.dist < b.dist end)
    return {
        title = L('adm_title'),
        sub = L('adm_sub', active, #data.doors),
        hint = L('adm_hint'),
        markers = pinned,
        cats = {
            { id = 'center', label = L('adm_cat_center'), rows = center },
            { id = 'restaurants', label = L('adm_cat_restaurants'), rows = rests },
            { id = 'doors', label = L('adm_cat_doors'), rows = doors },
            { id = 'tools', label = L('adm_cat_tools') },
        },
        t = {
            move = L('adm_move'), tp = L('adm_tp'), mark = L('adm_mark'), rename = L('adm_rename'),
            remove = L('adm_remove'), restore = L('adm_restore'), delete = L('adm_delete'),
            addRest = L('adm_add_rest'), addDoor = L('adm_add_door'), nearest = L('adm_nearest'),
            nearestDesc = L('adm_nearest_desc'), markers = L('adm_markers'), markersOn = L('adm_markers_on'),
            markersOff = L('adm_markers_off'), copy = L('adm_copy'), copyDesc = L('adm_copy_desc'),
            reset = L('adm_reset'), resetDesc = L('adm_reset_desc'), resetConfirm = L('adm_reset_confirm'),
            deleteConfirm = L('adm_delete_confirm'), name = L('adm_name'), nameDoor = L('adm_name_door'),
            save = L('adm_save'), cancel = L('adm_cancel'), confirm = L('adm_confirm'), dist = L('adm_dist'),
            close = L('ui_close'), places = L('set_places'), settings = L('set_title'),
            harvest = L('hv_title'), harvestDesc = L('hv_desc'), check = L('ck_title'), checkDesc = L('ck_desc'),
            pay = L('adm_pay', 0):gsub('0%.00', '%%s'), payDesc = L('adm_pay_desc'), menu = L('adm_menu'), menuDesc = L('adm_menu_desc'),
            blip = L('adm_blip'), measure = L('rt_measure'), measureDesc = L('rt_measure_desc'),
            job = L('adm_job'), jobDesc = L('adm_job_desc'),
            export = L('imp_export'), exportDesc = L('imp_export_desc'), import = L('imp_import'),
            importDesc = L('imp_import_desc'), paste = L('imp_paste'), resetAll = L('set_reset_all'),
            resetAllConfirm = L('set_reset_all_confirm'),
        },
    }
end

local function render()
    if open and data then SendNUIMessage({ action = 'admin', view = view() }) end
end

-- GTA's on-screen font lacks some letters: the 3D labels are drawn in plain ASCII
local ASCII = { ['ğ'] = 'g', ['Ğ'] = 'G', ['ş'] = 's', ['Ş'] = 'S', ['ı'] = 'i', ['İ'] = 'I', ['ç'] = 'c', ['Ç'] = 'C', ['ö'] = 'o', ['Ö'] = 'O', ['ü'] = 'u', ['Ü'] = 'U' }
local function plainText(text)
    return (text:gsub('[\195\196\197][\128-\191]', function(ch) return ASCII[ch] or ch end))
end

local function drawLabel(c, text, removed)
    SetDrawOrigin(c.x, c.y, c.z + 1.1, 0)
    SetTextScale(0.0, 0.32)
    SetTextFont(4)
    SetTextCentre(true)
    SetTextOutline()
    if removed then SetTextColour(255, 107, 107, 255) else SetTextColour(255, 255, 255, 235) end
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

local function startDrawing()
    if drawing then return end
    drawing = true
    CreateThread(function()
        local near, nextScan = {}, 0
        while open or pinned or Admin.harvesting do
            local now = GetGameTimer()
            if now >= nextScan then
                nextScan = now + 500
                near = {}
                local p = pos()
                for _, pt in ipairs(points()) do
                    if #(p - pt.coords) <= SHOW_RANGE then
                        pt.text = plainText(pt.removed and (pt.label .. L('lbl_removed')) or pt.label)
                        near[#near + 1] = pt
                    end
                end
            end
            for i = 1, #near do
                local pt = near[i]
                local r, g, b = 255, 255, 255
                if pt.removed or Admin.flagged[pt.cat .. ':' .. tostring(pt.key)] then r, g, b = 255, 107, 107
                elseif pt.cat == 'doors' then r, g, b = 253, 148, 189 end
                DrawMarker(1, pt.coords.x, pt.coords.y, pt.coords.z - 0.02, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    0.9, 0.9, 0.35, r, g, b, 110, false, false, 2, false, nil, nil, false)
                drawLabel(pt.coords, pt.text, pt.removed)
            end
            Wait(0)
        end
        drawing = false
    end)
end

local typing = false

local function startWalking()
    CreateThread(function()
        local lastRender = 0
        while open do
            if not typing then
                if not IsNuiFocusKeepingInput() then SetNuiFocusKeepInput(true) end
                for i = 1, #BLOCKED do DisableControlAction(0, BLOCKED[i], true) end
            end
            -- distances follow the admin as they walk
            if GetGameTimer() - lastRender > 1500 then
                lastRender = GetGameTimer()
                render()
            end
            Wait(0)
        end
        SetNuiFocusKeepInput(false)
    end)
end

local function close()
    if not open then return end
    open, typing = false, false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'admin', view = nil })
end

local function teleport(c)
    local p = PlayerPedId()
    DoScreenFadeOut(250)
    while not IsScreenFadedOut() do Wait(0) end
    RequestCollisionAtCoord(c.x, c.y, c.z)
    SetEntityCoords(p, c.x, c.y, c.z + 0.5, false, false, false, false)
    local deadline = GetGameTimer() + 3000
    while not HasCollisionLoadedAroundEntity(p) and GetGameTimer() < deadline do Wait(0) end
    DoScreenFadeIn(250)
end

local function nearest()
    local best, bestD
    local p = pos()
    for _, pt in ipairs(points()) do
        local d = #(p - pt.coords)
        if d <= SHOW_RANGE and (not bestD or d < bestD) then best, bestD = pt, d end
    end
    return best
end

-- Door harvest: the editor closes, the admin walks a street and presses the harvest key at each front door; every
-- press saves a door where they stand (facing out). The same key held for a second, or /deliveryadmin, stops it.
local harvestCount = 0
function Admin.startHarvest()
    if Admin.harvesting then return end
    Admin.harvesting, harvestCount = true, 0
    SendNUIMessage({ action = 'prompt', key = 'G', label = L('hv_prompt') })
    Bridge.notify(L('hv_on'))
    startDrawing()
end

function Admin.stopHarvest()
    if not Admin.harvesting then return end
    Admin.harvesting = false
    SendNUIMessage({ action = 'prompt' })
    Bridge.notify(L('hv_off', harvestCount))
    CreateThread(function() Admin.measureRoutes(false) end)
end

local harvestDown = 0
RegisterCommand('+pure_delivery_harvest', function()
    if not Admin.harvesting then return end
    harvestDown = GetGameTimer()
end, false)
RegisterCommand('-pure_delivery_harvest', function()
    if not Admin.harvesting then return end
    if GetGameTimer() - harvestDown > 900 then return Admin.stopHarvest() end
    if IsPedInAnyVehicle(PlayerPedId(), false) then return end
    local r = RPC.await('admin', 'addDoor', {})
    if r and r.ok then
        harvestCount = harvestCount + 1
        if r.data then data = r.data end
        Bridge.notify(L('hv_saved', harvestCount), 'success')
    elseif r and r.err then
        Bridge.notify(r.err, 'error')
    end
end, false)
RegisterKeyMapping('+pure_delivery_harvest', L('hv_key'), 'keyboard', 'G')

-- Nearby check: a ped-sized capsule at every point within 150 m (collision only exists near the player); points
-- whose capsule hits the world are flagged red on the markers and named in a notice.
function Admin.checkNearby()
    Admin.flagged = {}
    local p = pos()
    local bad, names = 0, {}
    for _, pt in ipairs(points()) do
        if #(p - pt.coords) <= 150.0 then
            local c = pt.coords
            local handle = StartShapeTestCapsule(c.x, c.y, c.z + 0.45, c.x, c.y, c.z + 1.6, 0.3, 1 + 16, PlayerPedId(), 7)
            local status, hit = GetShapeTestResult(handle)
            local tries = 0
            while status == 1 and tries < 20 do
                Wait(0)
                status, hit = GetShapeTestResult(handle)
                tries = tries + 1
            end
            if hit == 1 or hit == true then
                bad = bad + 1
                Admin.flagged[pt.cat .. ':' .. tostring(pt.key)] = true
                if #names < 5 then names[#names + 1] = pt.label end
            end
        end
    end
    if bad > 0 then
        Bridge.notify(L('ck_bad', bad, table.concat(names, ', ')), 'error')
        pinned = true
        startDrawing()
    else
        Bridge.notify(L('ck_ok'), 'success')
    end
    return bad
end

-- road distances with the game's own path finder: every pickup point to every door (missing ones, or all when
-- `loud`). Path nodes for the whole map are loaded only while this runs.
local measuring = false
function Admin.measureRoutes(loud)
    if measuring then return end
    measuring = true
    local pairs_ = RPC.await('routePairs', false)
    if type(pairs_) ~= 'table' or #pairs_ == 0 then
        if loud then Bridge.notify(L('rt_none')) end
        measuring = false
        return
    end
    if loud then Bridge.notify(L('rt_measuring', #pairs_)) end
    LoadAllPathNodes(true)
    Wait(1500)
    local out = {}
    for i, p in ipairs(pairs_) do
        local m = CalculateTravelDistanceBetweenPoints(p.a.x, p.a.y, p.a.z, p.b.x, p.b.y, p.b.z)
        if m and m > 0 and m < 100000.0 then out[p.key] = math.floor(m + 0.5) end
        if i % 25 == 0 then Wait(0) end
    end
    LoadAllPathNodes(false)
    local r = RPC.await('routeSave', out)
    if r and r.ok and loud then Bridge.notify(r.msg, 'success') end
    measuring = false
end

RegisterNetEvent('pure-delivery:client:adminMenu', function(d)
    if type(d) ~= 'table' then return end
    if Admin.harvesting then Admin.stopHarvest() end
    data = d
    if open then return render() end
    open = true
    SetNuiFocus(true, true)
    render()
    startDrawing()
    startWalking()
end)

-- every click of the editor page lands here; the reply goes back to the page
RegisterNUICallback('admin', function(req, cb)
    CreateThread(function()
        local op = type(req) == 'table' and req.op or nil
        if op == 'close' then
            close()
            return cb({ ok = true })
        elseif op == 'typing' then
            typing = req.on == true
            SetNuiFocusKeepInput(not typing)
            return cb({ ok = true })
        elseif op == 'tp' and req.coords then
            teleport(req.coords)
            return cb({ ok = true })
        elseif op == 'mark' and req.coords then
            SetNewWaypoint(req.coords.x + 0.0, req.coords.y + 0.0)
            return cb({ ok = true })
        elseif op == 'markers' then
            pinned = not pinned
            if pinned then startDrawing() end
            render()
            return cb({ ok = true })
        elseif op == 'nearest' then
            local pt = nearest()
            if not pt then
                Bridge.notify(L('adm_nearest_none'), 'error')
                return cb({ ok = false })
            end
            return cb({ ok = true, cat = pt.cat, key = pt.key })
        elseif op == 'copy' then
            local p = PlayerPedId()
            local c = GetEntityCoords(p)
            local text = ('vec4(%.2f, %.2f, %.2f, %.1f)'):format(c.x, c.y, c.z - GetEntityHeightAboveGround(p), GetEntityHeading(p))
            print(('[pure-delivery] %s'):format(text))
            Bridge.notify(L('adm_pos_copied'))
            return cb({ ok = true, text = text })
        elseif op == 'settings' then
            -- loaded only when the Settings tab opens
            return cb({ ok = true, schema = Admin.schemaView(), data = RPC.await('settingsData') })
        elseif op == 'settingsSet' or op == 'settingsReset' then
            local r = op == 'settingsSet' and RPC.await('settingsSet', req.key, req.value) or RPC.await('settingsReset', req.key)
            if r and r.ok then
                Bridge.notify(r.restart and L('set_saved_restart') or L('set_saved'), 'success')
            elseif r and r.err then
                Bridge.notify(r.err, 'error')
            end
            return cb({ ok = r and r.ok or false, data = r and r.view })
        elseif op == 'export' then
            local code = RPC.await('exportAll')
            if code then Bridge.notify(L('imp_copied'), 'success') end
            return cb({ ok = code ~= nil, text = code })
        elseif op == 'import' and type(req.code) == 'string' then
            local r = RPC.await('importAll', req.code)
            if r and r.ok then
                Bridge.notify(r.msg, 'success')
                if r.data then data = r.data end
                render()
            elseif r and r.err then
                Bridge.notify(r.err, 'error')
            end
            return cb({ ok = r and r.ok or false, data = r and r.view })
        elseif op == 'harvest' then
            close()
            Admin.startHarvest()
            return cb({ ok = true })
        elseif op == 'check' then
            return cb({ ok = true, n = Admin.checkNearby() })
        elseif op == 'measure' then
            Admin.measureRoutes(true)
            return cb({ ok = true })
        elseif op == 'action' and type(req.action) == 'string' then
            local r = RPC.await('admin', req.action, type(req.args) == 'table' and req.args or {})
            if r and r.ok then
                Bridge.notify(r.msg, 'success')
                if r.data then data = r.data end
                render()
                -- a new or moved place: measure its routes now (only the missing ones)
                local a = req.action
                if a == 'addDoor' or a == 'moveDoor' or a == 'addRestaurant' or a == 'setFront' then
                    CreateThread(function() Admin.measureRoutes(false) end)
                end
            elseif r and r.err then
                Bridge.notify(r.err, 'error')
            end
            return cb({ ok = r and r.ok or false })
        end
        cb({ ok = false })
    end)
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() and open then
        SetNuiFocusKeepInput(false)
        SetNuiFocus(false, false)
    end
end)
