-- Duty bag (Config.DutyBag): a courier bag on the back (clothing component 5) while on duty. The player's own bag is
-- kept and put back on sign-off, when the shift ends any other way, on logout and on resource stop.
--
-- The bag must never end up in a saved outfit. Whenever a clothing / outfit menu opens (Config.DutyBag.menuEvents),
-- the own bag goes back on first and the duty bag stays off until no page has had the screen for 3 s. A KVP copy of
-- the own bag lets a crash mid-shift be repaired on the next login.

DutyBag = {}

local C = Config.DutyBag or {}
local COMPONENT = 5
local MALE, FEMALE = joaat('mp_m_freemode_01'), joaat('mp_f_freemode_01')

local saved      -- the player's own bag { drawable, texture, palette } while the duty bag is on
local worn       -- the duty bag { drawable, texture } on the ped
local wanted = false
local suspendSeq = 0

local function enabled() return C.enabled == true end

-- the duty bag for this ped as a global drawable (collection = local index in that add-on pack); nil if not streamed
local function variant(ped)
    local model = GetEntityModel(ped)
    local v = model == MALE and C.male or model == FEMALE and C.female or nil
    if not v then return nil end
    if not C.collection then return v end
    local global = GetPedDrawableGlobalIndexFromCollection(ped, COMPONENT, C.collection, v.drawable)
    if not global or global < 0 then return nil end
    return { drawable = global, texture = v.texture }
end

local function kvpKey()
    local id = Bridge.identifier()
    return id and ('dutybag:%s'):format(id) or nil
end

local function remember(own, duty)
    local key = kvpKey()
    if not key then return end
    if own then SetResourceKvp(key, json.encode({ own = own, duty = duty })) else DeleteResourceKvp(key) end
end

local function current(ped)
    return {
        drawable = GetPedDrawableVariation(ped, COMPONENT),
        texture = GetPedTextureVariation(ped, COMPONENT),
        palette = GetPedPaletteVariation(ped, COMPONENT),
    }
end

local function putOn()
    local ped = PlayerPedId()
    local v = variant(ped)
    if not v then return end
    if not saved then
        saved = current(ped)
        remember(saved, v)
    end
    SetPedComponentVariation(ped, COMPONENT, v.drawable, v.texture, 0)
    worn = v
end

local function takeOff()
    if saved then
        SetPedComponentVariation(PlayerPedId(), COMPONENT, math.max(0, saved.drawable), math.max(0, saved.texture), saved.palette or 0)
    end
    saved, worn = nil, nil
    remember(nil)
end

function DutyBag.wear()
    if not enabled() then return end
    wanted = true
    if not worn then putOn() end
end

function DutyBag.restore()
    wanted = false
    suspendSeq = suspendSeq + 1
    if worn or saved then takeOff() end
end

local function suspend()
    if not wanted then return end
    if worn or saved then takeOff() end
    suspendSeq = suspendSeq + 1
    local mySeq = suspendSeq
    CreateThread(function()
        local calm = 0
        while calm < 6 do
            Wait(500)
            if mySeq ~= suspendSeq or not wanted then return end
            if IsNuiFocused() or IsPlayerSwitchInProgress() or IsScreenFadedOut() then calm = 0 else calm = calm + 1 end
        end
        if mySeq == suspendSeq and wanted and not worn then putOn() end
    end)
end

for _, name in ipairs(C.menuEvents or {}) do
    -- server-sent and local triggers both arrive here; nothing is read from the arguments (idle while off duty)
    RegisterNetEvent(name, function() if enabled() then suspend() end end)
end

-- a duty bag left on by a crash: put the own bag back once, after the character is in
local function repair()
    if not enabled() then return end
    CreateThread(function()
        Wait(8000)
        local key = kvpKey()
        local raw = key and GetResourceKvpString(key)
        if not raw or worn then return end
        DeleteResourceKvp(key)
        local ok, data = pcall(json.decode, raw)
        if not ok or type(data) ~= 'table' or type(data.own) ~= 'table' or type(data.duty) ~= 'table' then return end
        local ped = PlayerPedId()
        if GetPedDrawableVariation(ped, COMPONENT) ~= data.duty.drawable then return end
        SetPedComponentVariation(ped, COMPONENT, math.max(0, data.own.drawable or 0), math.max(0, data.own.texture or 0), data.own.palette or 0)
    end)
end

DutyBag.repair = repair

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then DutyBag.restore() end
end)
