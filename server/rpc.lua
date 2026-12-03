RPC = { open = false }

local handlers = {}
local EVENT = 'pure-delivery:rpc'
local NS = 'pure-delivery:'
local buckets = {}

function RPC.register(name, schema, fn) handlers[name] = { schema = schema, fn = fn } end

local CHECKS = {
    string = function(v, max) return type(v) == 'string' and #v <= max end,
    key = function(v, max) return type(v) == 'string' and #v > 0 and #v <= max and not v:find('[^%w_%-%.:]') end,
    number = function(v) return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge end,
    bool = function(v) return v == nil or type(v) == 'boolean' end,
    enum = function(v, list)
        for _, allowed in ipairs(list) do
            if v == allowed then return true end
        end
        return false
    end,
    any = function() return true end,
}

local function argsOk(params, args)
    for i, def in ipairs(params or {}) do
        if not CHECKS[def[2]](args[i], def[3]) then return false end
    end
    return true
end

local function allowed(src, name, schema)
    local every, burst = schema.rateLimit, schema.burst or 1
    local mine = buckets[src] or {}
    buckets[src] = mine
    local now = GetGameTimer()
    local b = mine[name] or { tokens = burst, at = now }
    mine[name] = b
    b.tokens = math.min(burst, b.tokens + (now - b.at) / every)
    b.at = now
    if b.tokens < 1 then return false end
    b.tokens = b.tokens - 1
    return true
end

local function debugRefusal(name, src, r)
    if Config.Debug and type(r) == 'table' and r.ok == false then
        print(('[pure-delivery] %s refused for %s: %s'):format(name, GetPlayerName(src) or src, tostring(r.err or 'no reason given')))
    end
end

function RPC.start()
    RPC.open = true
    if not IsWhip then return end
    for name, h in pairs(handlers) do
        Whip.core:SecureCallback(NS .. name, h.schema, function(src, _, ...)
            local r = h.fn(src, ...)
            debugRefusal(name, src, r)
            return r
        end)
    end
end

if not IsWhip then
    RegisterNetEvent(EVENT, function(id, name, args)
        local src = source
        local h = type(name) == 'string' and handlers[name]
        if not h or type(id) ~= 'number' then return end
        local function reply(r) TriggerClientEvent(EVENT .. ':reply', src, id, r) end
        if not allowed(src, name, h.schema) then return reply({ ok = false, busy = true }) end
        if type(args) ~= 'table' then args = {} end
        if not argsOk(h.schema.params, args) then return reply({ ok = false }) end
        local tries = 0
        while not RPC.open and tries < 100 do Wait(100) tries = tries + 1 end
        local ok, result = pcall(h.fn, src, table.unpack(args, 1, #(h.schema.params or {})))
        if not ok then
            print(('^1[pure-delivery] rpc %s failed: %s^7'):format(name, tostring(result)))
            result = nil
        end
        debugRefusal(name, src, result)
        reply(result)
    end)

    AddEventHandler('playerDropped', function() buckets[source] = nil end)
end
