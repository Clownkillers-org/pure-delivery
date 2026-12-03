-- Built-in helpers so no library is needed: notices and the progress bar drawn by the page (UI), the [E] prompt used
-- when no target resource runs (Prompt), and proximity points that spawn peds only nearby (Points).

UI = {}
Prompt = {}
Points = {}

-- UI --------------------------------------------------------------------------------------------------------

function UI.toast(text, ntype)
    SendNUIMessage({ action = 'toast', text = text, kind = ntype or 'inform', title = L('title') })
end

local progressActive = false

-- a bar at the bottom, the animation on the ped, movement off; X (or Backspace) cancels. true when it finished.
function UI.progress(opts)
    if progressActive then return false end
    progressActive = true
    local ped = PlayerPedId()
    local anim = opts.anim
    if anim then
        RequestAnimDict(anim.dict)
        local deadline = GetGameTimer() + 2000
        while not HasAnimDictLoaded(anim.dict) and GetGameTimer() < deadline do Wait(0) end
        TaskPlayAnim(ped, anim.dict, anim.clip, 3.0, 3.0, opts.duration, 49, 0, false, false, false)
    end
    SendNUIMessage({ action = 'progress', label = opts.label, duration = opts.duration, cancel = L('progress_cancel') })
    local ends = GetGameTimer() + opts.duration
    local cancelled = false
    while GetGameTimer() < ends do
        DisableControlAction(0, 30, true)  -- move
        DisableControlAction(0, 31, true)
        DisableControlAction(0, 21, true)  -- sprint
        DisableControlAction(0, 22, true)  -- jump
        DisableControlAction(0, 24, true)  -- attack
        DisableControlAction(0, 25, true)
        DisableControlAction(0, 75, true)  -- leave vehicle
        if IsControlJustPressed(0, 73) or IsControlJustPressed(0, 177) or IsEntityDead(ped) then
            cancelled = true
            break
        end
        Wait(0)
    end
    if anim then StopAnimTask(ped, anim.dict, anim.clip, 1.0) RemoveAnimDict(anim.dict) end
    SendNUIMessage({ action = 'progress', label = nil })
    progressActive = false
    return not cancelled
end

-- Prompt ----------------------------------------------------------------------------------------------------

local prompts = {}
local promptThread = false
local shown

local function promptCoords(p)
    if p.entity then
        if not DoesEntityExist(p.entity) then return nil end
        return GetEntityCoords(p.entity)
    end
    return p.coords
end

local function promptKey()
    local ok, button = pcall(GetControlInstructionalButton, 0, joaat('pure_delivery_interact') | 0x80000000, true)
    if ok and type(button) == 'string' and button:sub(1, 2) == 't_' then return button:sub(3) end
    return 'E'
end

local function startPrompts()
    if promptThread then return end
    promptThread = true
    CreateThread(function()
        while next(prompts) do
            local pos = GetEntityCoords(PlayerPedId())
            local best, bestD
            for _, p in pairs(prompts) do
                local c = promptCoords(p)
                if c then
                    local d = #(pos - c)
                    for _, o in ipairs(p.options) do
                        local reach = p.radius and (p.radius + (o.distance or 1.0)) or (o.distance or 2.0)
                        if d <= reach and (not bestD or d < bestD) and (not o.canInteract or o.canInteract()) then
                            best, bestD = o, d
                            break
                        end
                    end
                end
            end
            if best ~= shown then
                shown = best
                SendNUIMessage({ action = 'prompt', key = best and promptKey() or nil, label = best and best.label or nil })
            end
            Wait(best and 100 or 400)
        end
        if shown then SendNUIMessage({ action = 'prompt' }) end
        shown = nil
        promptThread = false
    end)
end

function Prompt.add(id, p)
    prompts[id] = p
    startPrompts()
end

function Prompt.remove(id) prompts[id] = nil end

RegisterCommand('pure_delivery_interact', function()
    local o = shown
    if not o then return end
    if o.canInteract and not o.canInteract() then return end
    CreateThread(o.onSelect)
end, false)

-- Points ----------------------------------------------------------------------------------------------------

local points, pointSeq, pointThread = {}, 0, false

local function startPoints()
    if pointThread then return end
    pointThread = true
    CreateThread(function()
        while next(points) do
            local pos = GetEntityCoords(PlayerPedId())
            for id, p in pairs(points) do
                local inside = #(pos - p.coords) <= p.distance
                if inside ~= p.inside then
                    p.inside = inside
                    local fn = inside and p.onEnter or p.onExit
                    if fn then CreateThread(fn) end
                end
                if not points[id] then break end
            end
            Wait(500)
        end
        pointThread = false
    end)
end

-- { coords = vec3, distance, onEnter, onExit } -> handle with :remove()
function Points.new(p)
    pointSeq = pointSeq + 1
    local id = pointSeq
    p.inside = false
    points[id] = p
    startPoints()
    return {
        remove = function()
            local cur = points[id]
            points[id] = nil
            if cur and cur.inside and cur.onExit then CreateThread(cur.onExit) end
        end,
    }
end
