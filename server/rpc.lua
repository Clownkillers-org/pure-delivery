-- Client -> server calls with a reply (no library needed). The client sends (id, name, args); the handler runs in
-- its own thread (it may yield) and the reply goes back to that client only. Unknown names are ignored.

RPC = {}

local handlers = {}
local EVENT = 'pure-delivery:rpc'

function RPC.register(name, fn) handlers[name] = fn end

RegisterNetEvent(EVENT, function(id, name, args)
    local src = source
    local fn = type(name) == 'string' and handlers[name]
    if not fn or type(id) ~= 'number' then return end
    if type(args) ~= 'table' then args = {} end
    CreateThread(function()
        local ok, result = pcall(fn, src, table.unpack(args, 1, 4))
        if not ok then
            print(('^1[pure-delivery] rpc %s failed: %s^7'):format(name, tostring(result)))
            result = nil
        end
        TriggerClientEvent(EVENT .. ':reply', src, id, result)
    end)
end)
