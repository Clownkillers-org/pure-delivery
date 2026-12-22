DutyBag = {}

local C = Config.DutyBag or {}
local COMPONENT = 5
local MALE, FEMALE = joaat('mp_m_freemode_01'), joaat('mp_f_freemode_01')

local saved
local worn
local wanted = false
local suspendSeq = 0
local suspended = false

local function enabled() return C.enabled == true end

local toldMissing = false

local function searchCollection(ped, localIndex)
    local want = C.collection:lower()
    for i = 0, GetNumberOfPedDrawableVariations(ped, COMPONENT) - 1 do
        local name = GetPedCollectionNameFromDrawable(ped, COMPONENT, i)
        if name and name:lower():find(want, 1, true) and GetPedCollectionLocalIndexFromDrawable(ped, COMPONENT, i) == localIndex then
            return i
        end
    end
end

local function variant(ped)
    local model = GetEntityModel(ped)
    local v = model == MALE and C.male or model == FEMALE and C.female or nil
    if not v then return nil end
    if not C.collection then return v end
    local index = GetPedDrawableGlobalIndexFromCollection(ped, COMPONENT, C.collection, v.drawable)
    if not index or index < 0 then index = searchCollection(ped, v.drawable) end
    if not index then
        if not toldMissing then
            toldMissing = true
            print(('^3[pure-delivery] duty bag: no drawable %d in clothing pack "%s"^7'):format(v.drawable, C.collection))
        end
        return nil
    end
    return { drawable = index, texture = v.texture }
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
    if suspended then return end
    if not worn or GetPedDrawableVariation(PlayerPedId(), COMPONENT) ~= worn.drawable then putOn() end
end

function DutyBag.restore()
    wanted, suspended = false, false
    suspendSeq = suspendSeq + 1
    if worn or saved then takeOff() end
end

local function suspend()
    if not enabled() or not wanted then return end
    suspended = true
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
        if mySeq == suspendSeq and wanted then
            suspended = false
            if not worn then putOn() end
        end
    end)
end

for _, name in ipairs(C.menuEvents or {}) do

    RegisterNetEvent(name, function() suspend() end)
end

DutyBag.suspend = suspend

RegisterNetEvent('pure-delivery:client:eatsbag', function(has)
    if has then DutyBag.wear() else DutyBag.restore() end
end)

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
