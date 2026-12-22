-- Pousar a encomenda no chão e fotografá-la.
Dropoff = {}
local box, cam

local function cleanup(keepBox)
    if cam then
        RenderScriptCams(false, false, 0, true, true)
        DestroyCam(cam, false)
        cam = nil
    end
    if not keepBox and box and DoesEntityExist(box) then DeleteEntity(box) end
    if not keepBox then box = nil end
end

local function loadWithTimeout(request, loaded, asset)
    request(asset)
    local deadline = GetGameTimer() + 3000
    while not loaded(asset) and GetGameTimer() < deadline do Wait(0) end
    return loaded(asset)
end

local function placeBox()
    cleanup(false)
    local p = PlayerPedId()
    local model = joaat((Config.Package and Config.Package.prop) or 'prop_cs_cardbox_01')
    if not loadWithTimeout(RequestModel, HasModelLoaded, model) then return false end
    if loadWithTimeout(RequestAnimDict, HasAnimDictLoaded, 'pickup_object') then
        TaskPlayAnim(p, 'pickup_object', 'putdown_low', 8.0, -8.0, 1500, 0, 0, false, false, false)
    end
    Wait(900)
    local c = GetOffsetFromEntityInWorldCoords(p, 0.0, 0.8, 0.0)
    box = CreateObject(model, c.x, c.y, c.z, false, false, false)
    PlaceObjectOnGroundProperly(box)
    FreezeEntityPosition(box, true)
    SetModelAsNoLongerNeeded(model)
    Wait(600)
    return true
end

local function help(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, false, -1)
end

local function viewfinder()
    for _, l in ipairs({ { 0.5, 0.2, 0.6, 0.003 }, { 0.5, 0.8, 0.6, 0.003 },
        { 0.2, 0.5, 0.0017, 0.6 }, { 0.8, 0.5, 0.0017, 0.6 } }) do
        DrawRect(l[1], l[2], l[3], l[4], 255, 255, 255, 180)
    end
end

local function takePhoto()
    local p = PlayerPedId()
    local head = GetPedBoneCoords(p, 31086, 0.0, 0.0, 0.0)
    local pitch, yaw = -45.0, GetEntityHeading(p)
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, head.x, head.y, head.z + 0.05)
    SetCamRot(cam, pitch, 0.0, yaw, 2)
    SetCamFov(cam, 60.0)
    RenderScriptCams(true, false, 0, true, true)
    local readyAt = GetGameTimer() + 700

    while true do
        Wait(0)
        DisableAllControlActions(0)
        HideHudAndRadarThisFrame()
        SetEntityLocallyInvisible(p)
        yaw = yaw - GetDisabledControlNormal(0, 1) * 5.0
        pitch = math.max(-80.0, math.min(10.0, pitch - GetDisabledControlNormal(0, 2) * 5.0))
        SetCamRot(cam, pitch, 0.0, yaw, 2)
        viewfinder()
        help(L('photo_help'))

        if IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200)
            or IsEntityDead(p) or IsPedRagdoll(p) then
            return false
        end
        if GetGameTimer() >= readyAt and (IsDisabledControlJustPressed(0, 24) or IsDisabledControlJustPressed(0, 191)) then
            local c = GetEntityCoords(box)
            local seen, x, y = GetScreenCoordFromWorldCoord(c.x, c.y, c.z)
            if seen and x > 0.2 and x < 0.8 and y > 0.2 and y < 0.8 then
                PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)
                for a = 255, 0, -20 do
                    DrawRect(0.5, 0.5, 1.0, 1.0, 255, 255, 255, a)
                    Wait(0)
                end
                return true
            end
            PlaySoundFrontend(-1, 'ERROR', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
        end
    end
end

Dropoff.place = placeBox

function Dropoff.near()
    return box ~= nil and DoesEntityExist(box) and #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(box)) < 4.0
end

-- Devolve true se a foto foi tirada. A caixa fica no chão até a entrega ser confirmada.
function Dropoff.photo()
    local ok = takePhoto()
    cleanup(true)
    return ok
end

function Dropoff.clear(delay)
    local old = box
    box = nil
    if not old then return end
    SetTimeout(delay or 0, function()
        if DoesEntityExist(old) then DeleteEntity(old) end
    end)
end

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then cleanup(false) end
end)
