local CORE = 'whip_core'
local LIB = 'lib/satellite.lua'

local function running(res)
    local s = GetResourceState(res)
    return s == 'started' or s == 'starting'
end

local function loadSatellite()
    local wanted = Config.Framework or 'auto'
    if wanted ~= 'auto' and wanted ~= 'whip' then return false end
    if not running(CORE) then
        if wanted == 'whip' then
            print('^1[pure-delivery] Config.Framework is whip but whip_core is not running: ensure whip_core before pure-delivery^7')
        end
        return false
    end
    local source = LoadResourceFile(CORE, LIB)
    local chunk, why = load(source or '', ('@@%s/%s'):format(CORE, LIB), 't')
    if not source or not chunk then
        print(('^1[pure-delivery] %s/%s could not be read: %s^7'):format(CORE, LIB, tostring(why or 'file missing')))
        return false
    end
    chunk()
    return true
end

IsWhip = loadSatellite()

if IsWhip then
    for path, value in pairs(Config.OnWhip or {}) do Settings.set(path, value) end
end
