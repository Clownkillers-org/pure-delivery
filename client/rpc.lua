RPC = {}

local EVENT = 'pure-delivery:rpc'
local seq, waiting = 0, {}

if not IsWhip then
    RegisterNetEvent(EVENT .. ':reply', function(id, result)
        local p = waiting[id]
        if not p then return end
        waiting[id] = nil
        p:resolve(result)
    end)
end

function RPC.await(name, ...)
    if IsWhip then return Whip.core:Callback('pure-delivery:' .. name, ...) end
    seq = seq + 1
    local id = seq
    local p = promise.new()
    waiting[id] = p
    TriggerServerEvent(EVENT, id, name, { ... })
    SetTimeout(10000, function()
        if waiting[id] then
            waiting[id] = nil
            p:resolve(nil)
        end
    end)
    local r = Citizen.Await(p)
    if type(r) == 'table' and r.busy then return nil, 'busy' end
    return r
end
