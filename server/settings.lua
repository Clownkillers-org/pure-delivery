-- Settings edited in game (server). Only the changes from config.lua are kept (Storage blob 'settings'), applied onto
-- Config here and sent to clients through one GlobalState key (rows marked `server` never leave the server). Nothing
-- runs between edits: no thread, no polling.

local overrides = {}       -- [key] = value, the admin's changes
local defaults = {}        -- [key] = config.lua value, for reset and "changed" marks
local STATE_KEY = 'pure-delivery:settings'

local function snapshotDefaults()
    for _, row in ipairs(Settings.schema) do
        if row.type ~= 'preset' then
            local v = Settings.get(row.key)
            if type(v) ~= 'table' and type(v) ~= 'function' then defaults[row.key] = v end
        end
    end
end

local function publish()
    local public = {}
    for key, value in pairs(overrides) do
        local row = Settings.byKey[key]
        if row and not row.server then public[key] = value end
    end
    GlobalState[STATE_KEY] = public
end

local function save()
    Storage.setBlob('settings', next(overrides) and overrides or nil)
    publish()
    if Bonus then Bonus.reset() end
end

-- called by main.lua at start, after Storage.init and before Bridge.init (integration rows need it)
function Settings.load()
    snapshotDefaults()
    local saved = Storage.getBlob('settings')
    if type(saved) == 'table' then
        for key, value in pairs(saved) do
            local row = Settings.byKey[key]
            if row and row.type ~= 'preset' and Settings.clean(row, value) ~= nil then overrides[key] = value end
        end
        Settings.apply(overrides)
    end
    publish()
end

-- one row's value: a change from config.lua is saved, setting it back to the default drops the change
local function setValue(key, value)
    local row = Settings.byKey[key]
    if not row or row.type == 'preset' then return false end
    local v = Settings.clean(row, value)
    if v == nil then return false end
    local def = defaults[key]
    if row.type == 'text' and v == '' then v = nil end
    if v == def or (v == nil and def == nil) then overrides[key] = nil else overrides[key] = v == nil and '' or v end
    Settings.set(key, v)
    return true
end

-- what the panel shows: every row's value now and whether it differs from config.lua
function Settings.view()
    local values, changed = {}, {}
    for _, row in ipairs(Settings.schema) do
        if row.type == 'preset' then
            values[row.key] = Settings.presetIndex(row) or 0
        else
            local v = Settings.get(row.key)
            if v == nil and row.type == 'text' then v = '' end
            values[row.key] = v
            changed[row.key] = overrides[row.key] ~= nil or nil
        end
    end
    return { values = values, changed = changed }
end

local function log(src, what)
    print(('[pure-delivery] %s (%s) settings: %s'):format(GetPlayerName(src) or '?', src, what))
    if Discord then Discord.log('admin', ('%s settings: %s'):format(GetPlayerName(src) or src, what)) end
end

RPC.register('settingsData', function(src)
    if not Bridge.isAdmin(src) then return nil end
    return Settings.view()
end)

RPC.register('settingsSet', function(src, key, value)
    if not Bridge.isAdmin(src) then return { ok = false, err = L('adm_denied') } end
    local row = Settings.byKey[key]
    if not row then return { ok = false } end
    if row.type == 'preset' then
        local p = row.presets[tonumber(value) or 0]
        if not p then return { ok = false } end
        for k, v in pairs(p.values) do setValue(k, v) end
    elseif not setValue(key, value) then
        return { ok = false, err = L('set_bad_value') }
    end
    save()
    log(src, ('%s = %s'):format(key, row.server and '(hidden)' or tostring(value)))
    return { ok = true, view = Settings.view(), restart = row.restart or nil }
end)

RPC.register('settingsReset', function(src, key)
    if not Bridge.isAdmin(src) then return { ok = false, err = L('adm_denied') } end
    local keys = {}
    if type(key) == 'string' then keys[1] = key else for k in pairs(overrides) do keys[#keys + 1] = k end end
    for _, k in ipairs(keys) do
        if defaults[k] ~= nil or Settings.byKey[k] then
            overrides[k] = nil
            Settings.set(k, defaults[k])
        end
    end
    save()
    log(src, 'reset ' .. (type(key) == 'string' and key or 'all'))
    return { ok = true, view = Settings.view() }
end)

-- Import / export: settings and places in one code (JSON) -------------------------------------------------------

RPC.register('exportAll', function(src)
    if not Bridge.isAdmin(src) then return nil end
    local settings = {}
    for k, v in pairs(overrides) do
        if not Settings.byKey[k].server then settings[k] = v end -- secrets (webhooks) never leave in a code
    end
    return json.encode({ pureDelivery = 1, settings = settings, places = Locations.snapshot() })
end)

RPC.register('importAll', function(src, code)
    if not Bridge.isAdmin(src) then return { ok = false, err = L('adm_denied') } end
    if type(code) ~= 'string' or #code > 500000 then return { ok = false, err = L('imp_bad') } end
    local ok, data = pcall(json.decode, code)
    if not ok or type(data) ~= 'table' or data.pureDelivery ~= 1 then return { ok = false, err = L('imp_bad') } end
    local n = 0
    if type(data.settings) == 'table' then
        for k, v in pairs(data.settings) do
            if setValue(k, v) then n = n + 1 end
        end
        save()
    end
    if type(data.places) == 'table' then Locations.import(data.places) end
    log(src, ('import, %d settings'):format(n))
    return { ok = true, msg = L('imp_done', n), view = Settings.view(), data = Locations.adminData() }
end)
