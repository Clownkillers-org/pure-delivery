local REPO = 'fozenistaken/pure-delivery'
local API = ('https://api.github.com/repos/%s/releases/latest'):format(REPO)

local function numbers(version)
    local out = {}
    for n in tostring(version or ''):gmatch('%d+') do out[#out + 1] = tonumber(n) end
    return out
end

local function newer(latest, mine)
    local a, b = numbers(latest), numbers(mine)
    for i = 1, math.max(#a, #b) do
        local x, y = a[i] or 0, b[i] or 0
        if x ~= y then return x > y end
    end
    return false
end

Updates = { newer = newer }

if IsWhip or not Config.UpdateCheck then return end

CreateThread(function()
    Wait(5000)
    PerformHttpRequest(API, function(status, body)
        if status ~= 200 or not body then return end
        local ok, release = pcall(json.decode, body)
        local tag = ok and type(release) == 'table' and release.tag_name
        local mine = GetResourceMetadata(GetCurrentResourceName(), 'version', 0)
        if type(tag) == 'string' and newer(tag, mine) then
            print(('^3[pure-delivery] %s is out (this server runs %s): https://github.com/%s/releases/latest^7'):format(tag:gsub('[^%w%.%-]', ''), mine, REPO))
        end
    end, 'GET', '', { ['User-Agent'] = 'pure-delivery' })
end)
