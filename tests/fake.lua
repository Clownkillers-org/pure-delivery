local F = { now = 100000, exports = {}, states = {}, handlers = {}, commands = {}, sent = {}, convars = {}, kvp = {}, entities = {}, log = {} }

local V = {}
V.__index = function(v, k)
    if k == 'xy' then return setmetatable({ x = v.x, y = v.y }, V) end
end
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z and b.z and a.z - b.z }, V) end
V.__add = function(a, b) return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z and b.z and a.z + b.z }, V) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + (a.z or 0) ^ 2) end
V.__eq = function(a, b) return a.x == b.x and a.y == b.y and a.z == b.z and a.w == b.w end

local function vec(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end

local function quote(s) return '"' .. s:gsub('[%c"\\]', function(c) return ('\\u%04x'):format(c:byte()) end) .. '"' end

local function encode(v)
    local t = type(v)
    if t == 'table' then
        local out = {}
        if #v > 0 or next(v) == nil then
            for i = 1, #v do out[i] = encode(v[i]) end
            return '[' .. table.concat(out, ',') .. ']'
        end
        for k, x in pairs(v) do out[#out + 1] = quote(tostring(k)) .. ':' .. encode(x) end
        return '{' .. table.concat(out, ',') .. '}'
    end
    return t == 'string' and quote(v) or tostring(v)
end

local function decode(s)
    local pos = 1
    local value
    local function skip() pos = s:find('%S', pos) or #s + 1 end
    local function str()
        local out = {}
        pos = pos + 1
        while s:sub(pos, pos) ~= '"' do
            local c = s:sub(pos, pos)
            assert(c ~= '', 'bad json')
            if c == '\\' then
                local e = s:sub(pos + 1, pos + 1)
                if e == 'u' then
                    out[#out + 1] = utf8.char(tonumber(s:sub(pos + 2, pos + 5), 16))
                    pos = pos + 6
                else
                    out[#out + 1] = e == 'n' and '\n' or e
                    pos = pos + 2
                end
            else
                out[#out + 1] = c
                pos = pos + 1
            end
        end
        pos = pos + 1
        return table.concat(out)
    end
    function value()
        skip()
        local c = s:sub(pos, pos)
        if c == '"' then return str() end
        if c == '{' or c == '[' then
            local out, close = {}, c == '{' and '}' or ']'
            pos = pos + 1
            skip()
            while s:sub(pos, pos) ~= close do
                if c == '{' then
                    skip()
                    local k = str()
                    skip()
                    pos = pos + 1
                    out[k] = value()
                else
                    out[#out + 1] = value()
                end
                skip()
                if s:sub(pos, pos) == ',' then pos = pos + 1 end
                skip()
            end
            pos = pos + 1
            return out
        end
        for word, v in pairs({ ['true'] = true, ['false'] = false }) do
            if s:sub(pos, pos + #word - 1) == word then pos = pos + #word return v end
        end
        if s:sub(pos, pos + 3) == 'null' then pos = pos + 4 return nil end
        local num = s:match('^-?[%d%.eE+-]+', pos)
        assert(num, 'bad json')
        pos = pos + #num
        return tonumber(num)
    end
    return value()
end

local threads = {}

local function resume(co, ...)
    local ok, wake = coroutine.resume(co, ...)
    if not ok then error(debug.traceback(co, tostring(wake)), 0) end
    if coroutine.status(co) ~= 'dead' and type(wake) == 'number' then threads[#threads + 1] = { co = co, at = F.now + wake } end
end

local function thread(fn, ...) resume(coroutine.create(fn), ...) end

function F.run(ms)
    local stop = F.now + ms
    while true do
        table.sort(threads, function(a, b) return a.at < b.at end)
        local t = threads[1]
        if not t or t.at > stop then break end
        table.remove(threads, 1)
        F.now = math.max(F.now, t.at)
        resume(t.co)
    end
    F.now = stop
end

function F.fire(name, ...)
    for _, fn in ipairs(F.handlers[name] or {}) do thread(fn, ...) end
end

function F.env(files, resourceDir)
    local E = setmetatable({}, { __index = function(_, k)
        local v = _G[k]
        if v ~= nil and k ~= 'print' and k ~= 'load' then return v end
    end })
    E._G = E
    local self = 'pure-delivery'

    E.vec2, E.vec3, E.vec4, E.vector2, E.vector3, E.vector4 = vec, vec, vec, vec, vec, vec
    E.json = { encode = encode, decode = decode }
    E.print = function(...) F.log[#F.log + 1] = table.concat({ ... }, ' ') end
    E.load = function(src, name, mode, env) return load(src, name, mode, env or E) end
    E.Wait = function(ms) coroutine.yield(math.max(ms or 0, 10)) end
    E.CreateThread = function(fn) thread(fn) end
    E.SetTimeout = function(ms, fn) thread(function() coroutine.yield(ms) fn() end) end
    E.Citizen = {
        CreateThread = E.CreateThread, CreateThreadNow = E.CreateThread, SetTimeout = E.SetTimeout,
        Await = function(p)
            while p.state == 0 do coroutine.yield(10) end
            return p.value
        end,
    }
    E.promise = { new = function()
        return { state = 0, resolve = function(p, v) if p.state == 0 then p.state, p.value = 3, v end end }
    end }
    E.joaat = function(s) return s end
    E.GetGameTimer = function() return math.floor(F.now) end
    E.os = setmetatable({ time = function() return 1700000000 + math.floor(F.now / 1000) end }, { __index = os })
    E.GetCurrentResourceName = function() return self end
    E.GetInvokingResource = function() return F.invoking end
    E.GetResourceState = function(r) return F.states[r] or 'missing' end
    E.GetResourceMetadata = function(res, key) return key == 'version' and (res == 'whip_core' and F.coreVersion or '1.1.0') or nil end
    E.LoadResourceFile = function(res, path)
        local f = io.open((F.resources or {})[res] .. '/' .. path, 'rb')
        local s = f and f:read('a')
        if f then f:close() end
        return s
    end
    E.IsDuplicityVersion = function() return true end
    E.GetConvar = function(k, d) return F.convars[k] or d end
    E.GetResourceKvpString = function(k) return F.kvp[k] end
    E.SetResourceKvp = function(k, v) F.kvp[k] = v end
    E.DeleteResourceKvp = function(k) F.kvp[k] = nil end
    E.GlobalState = {}
    E.AddEventHandler = function(n, fn) F.handlers[n] = F.handlers[n] or {} table.insert(F.handlers[n], fn) end
    E.RegisterNetEvent = function(n, fn) if fn then E.AddEventHandler(n, fn) end end
    E.TriggerEvent = function(n, ...) F.fire(n, ...) end
    E.TriggerClientEvent = function(n, src, ...) F.sent[#F.sent + 1] = { name = n, src = src, args = { ... } } end
    E.RegisterCommand = function(n, fn) F.commands[n] = fn end
    E.IsPlayerAceAllowed = function(src) return F.players[src] and F.players[src].admin or false end
    E.GetPlayerIdentifiers = function(src) return { 'license:' .. src } end
    E.GetPlayerIdentifier = function(src) return 'license:' .. src end
    E.GetPlayerName = function(src) return F.players[src] and F.players[src].name or nil end
    E.GetPlayerPed = function(src) return F.players[src] and src or 0 end
    E.GetPlayerRoutingBucket = function() return 0 end
    E.SetEntityRoutingBucket = function() end
    E.GetEntityCoords = function(e) return (F.players[e] or F.entities[e]).coords end
    E.GetEntityHeading = function() return 90.0 end
    E.GetEntityHealth = function() return 200 end
    E.GetVehiclePedIsIn = function(p) return F.players[p].veh or 0 end
    E.GetAllVehicles = function() return {} end
    E.GetVehicleEngineHealth = function(v) return F.entities[v].health end
    E.GetVehicleBodyHealth = function(v) return F.entities[v].health end
    E.DoesEntityExist = function(e) return F.entities[e] ~= nil end
    E.DeleteEntity = function(e) F.entities[e] = nil end
    E.SetVehicleNumberPlateText = function() end
    E.NetworkGetNetworkIdFromEntity = function(e) return e end
    E.CreateVehicleServerSetter = function(_, _, x, y, z)
        F.entities[9001] = { coords = vec(x, y, z), health = 1000.0 }
        return 9001
    end
    E.Entity = function() return { state = { set = function() end } } end
    E.Player = function() return { state = {} } end
    E.PerformHttpRequest = function(url, cb) if F.http then F.http(url, cb) end end
    E.exports = setmetatable({}, {
        __call = function(_, n, fn) F.own = F.own or {} F.own[n] = fn end,
        __index = function(_, res)
            return setmetatable({}, { __index = function(_, n)
                local fn = F.exports[res] and F.exports[res][n]
                if not fn then error(('No such export %s in resource %s'):format(n, res), 2) end
                return function(_, ...) return fn(...) end
            end })
        end,
    })

    for _, file in ipairs(files) do
        local path = resourceDir .. '/' .. file
        local chunk = assert(loadfile(path, 't', E))
        chunk()
    end
    return E
end

F.vec, F.encode, F.decode = vec, encode, decode
return F
