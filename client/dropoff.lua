Dropoff = {}

local ANIM = { dict = 'pickup_object', clip = 'putdown_low' }

local boxes = {}
local cam

local function putBox(id, at, heading)
    local model = joaat(Config.DropOff.prop)
    if not IsModelInCdimage(model) then return end
    RequestModel(model)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(model) and GetGameTimer() < deadline do Wait(0) end
    if not HasModelLoaded(model) then return end
    local box = CreateObject(model, at.x, at.y, at.z, false, false, false)
    SetEntityHeading(box, heading)
    PlaceObjectOnGroundProperly(box)
    FreezeEntityPosition(box, true)
    SetModelAsNoLongerNeeded(model)
    boxes[id] = box
end

function Dropoff.remove(id, later)
    local box = boxes[id]
    if not box then return end
    boxes[id] = nil
    if later then
        SetTimeout(20000, function() DeleteEntity(box) end)
    else
        DeleteEntity(box)
    end
end

function Dropoff.place(id, door)
    local ped = PlayerPedId()
    local from = GetEntityCoords(ped)
    local gap = #(from.xy - door.xy)
    if gap > 0.6 then
        TaskTurnPedToFaceCoord(ped, door.x, door.y, door.z, 400)
        Wait(400)
    end
    RequestAnimDict(ANIM.dict)
    local deadline = GetGameTimer() + 1000
    while not HasAnimDictLoaded(ANIM.dict) and GetGameTimer() < deadline do Wait(0) end
    TaskPlayAnim(ped, ANIM.dict, ANIM.clip, 6.0, -6.0, 1500, 0, 0, false, false, false)
    Wait(900)
    putBox(id, GetOffsetFromEntityInWorldCoords(ped, 0.0, gap > 0.6 and math.min(gap, 0.8) or 0.8, 0.0), GetEntityHeading(ped))
    Wait(600)
    RemoveAnimDict(ANIM.dict)
end

local function inFrame(at)
    local ok, x, y = GetScreenCoordFromWorldCoord(at.x, at.y, at.z)
    return ok and x > 0.2 and x < 0.8 and y > 0.2 and y < 0.8
end

local function finder(on, ready)
    SendNUIMessage({ action = 'photo', on = on, ready = ready, shoot = L('t_photo'), cancel = L('progress_cancel') })
end

local function closeCamera()
    if not cam then return end
    RenderScriptCams(false, false, 0, true, true)
    DestroyCam(cam, false)
    cam = nil
    finder(false)
    Bridge.screenOpen(false, 'photo')
    Screen.cover('photo', false)
end

function Dropoff.shoot(id, door, open)
    local ped = PlayerPedId()
    if not boxes[id] or not DoesEntityExist(boxes[id]) then putBox(id, door, door.w or 0.0) end
    local target = boxes[id] and GetEntityCoords(boxes[id]) or vec3(door.x, door.y, door.z)
    local pos = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0) + vec3(0.0, 0.0, 0.05)
    local rot = Cinema.look(pos, target)
    cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, 60.0, true, 2)
    RenderScriptCams(true, false, 0, true, true)
    Screen.cover('photo', true)
    Bridge.screenOpen(true, 'photo')

    local readyAt = GetGameTimer() + 700
    local pitch, yaw = rot.x, rot.z
    local ready, taken
    while cam and open() and not IsEntityDead(ped) and not IsPedRagdoll(ped) do
        DisableAllControlActions(0)
        HideHudAndRadarThisFrame()
        SetEntityLocallyInvisible(ped)
        pitch = math.max(-80.0, math.min(10.0, pitch - GetDisabledControlNormal(0, 2) * 5.0))
        yaw = yaw - GetDisabledControlNormal(0, 1) * 5.0
        SetCamRot(cam, pitch, 0.0, yaw, 2)
        local framed = inFrame(target)
        if framed ~= ready then
            ready = framed
            finder(true, ready)
        end
        if IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then break end
        if ready and GetGameTimer() >= readyAt and (IsDisabledControlJustPressed(0, 24) or IsDisabledControlJustPressed(0, 191)) then
            taken = true
            break
        end
        Wait(0)
    end
    if taken then
        PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)
        SendNUIMessage({ action = 'photo', flash = true })
    end
    closeCamera()
    local free = GetGameTimer() + 250
    while GetGameTimer() < free do
        DisableAllControlActions(0)
        Wait(0)
    end
    return taken
end

function Dropoff.stop()
    closeCamera()
    for id in pairs(boxes) do Dropoff.remove(id) end
end
