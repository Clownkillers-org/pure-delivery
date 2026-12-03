-- RPC.await('name', ...) calls the server and returns its reply (nil after 10 s without one).

RPC = {}

local EVENT = 'pure-delivery:rpc'
local seq, waiting = 0, {}

RegisterNetEvent(EVENT .. ':reply', function(id, result)
    local p = waiting[id]
    if not p then return end
    waiting[id] = nil
    p:resolve(result)
end)

function RPC.await(name, ...)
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
    return Citizen.Await(p)
end
