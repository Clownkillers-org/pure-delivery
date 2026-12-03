-- Rush hours and surge zones (server). Both are worked out when an offer is built; nothing runs between offers.

Bonus = {}

local BAD_WEATHER = { RAIN = true, THUNDER = true, CLEARING = true, SNOW = true, BLIZZARD = true, SNOWLIGHT = true, XMAS = true }

local function call(fn) local ok, r = pcall(fn) if ok then return r end end

-- the game hour (0-23) and weather name from the weather script when it shares them, else the real clock and no weather
local function clock()
    local R = Config.Rush
    if R.clock ~= 'real' then
        -- Renewed-Weathersync keeps both in GlobalState
        local t = GlobalState.currentTime
        if type(t) == 'table' and tonumber(t.hour) then
            local w = GlobalState.weather
            return tonumber(t.hour), type(w) == 'table' and w.weather or nil
        end
        if GetResourceState('qb-weathersync') == 'started' then
            local hour = call(function() return exports['qb-weathersync']:getTime() end)
            local weather = call(function() return exports['qb-weathersync']:getWeatherState() end)
            if tonumber(hour) then return tonumber(hour), weather end
        end
    end
    return tonumber(os.date('%H')), nil
end

local function inWindow(hour, w)
    if not w or not w.from or not w.to then return false end
    if w.from <= w.to then return hour >= w.from and hour < w.to end
    return hour >= w.from or hour < w.to -- a window over midnight
end

-- pay x for now (1.0 off rush), and a short label for the offer card or nil
function Bonus.rush()
    local R = Config.Rush
    if not R or not R.enabled then return 1.0, nil end
    local hour, weather = clock()
    local mult = 1.0
    if hour and inWindow(hour, R.lunch) then mult = mult * (R.lunch.mult or 1.0)
    elseif hour and inWindow(hour, R.dinner) then mult = mult * (R.dinner.mult or 1.0) end
    if weather and BAD_WEATHER[tostring(weather):upper()] then mult = mult * (R.weatherMult or 1.0) end
    if mult <= 1.0001 then return 1.0, nil end
    return mult, L('b_rush', math.floor((mult - 1) * 100 + 0.5))
end

-- the active surge zones: a pick that only depends on the clock slot, so every caller sees the same zones
local cacheSlot, cacheZones
function Bonus.surgeZones()
    local S = Config.Surge
    if not S or not S.enabled or type(S.zones) ~= 'table' or #S.zones == 0 then return {} end
    local slot = math.floor(os.time() / (math.max(1, S.rotateMin or 20) * 60))
    if slot == cacheSlot and cacheZones then return cacheZones end
    -- a small LCG seeded by the slot: no math.randomseed, so other random rolls are untouched
    local seed = (slot * 1103515245 + 12345) % 2147483648
    local idx = {}
    for i = 1, #S.zones do idx[i] = i end
    for i = #idx, 2, -1 do
        seed = (seed * 1103515245 + 12345) % 2147483648
        local j = seed % i + 1
        idx[i], idx[j] = idx[j], idx[i]
    end
    local out = {}
    for i = 1, math.min(S.count or 1, #idx) do out[i] = S.zones[idx[i]] end
    cacheSlot, cacheZones = slot, out
    return out
end

-- surge bonus for a door (0 when none) and the zone's label
function Bonus.surgeAt(coords)
    local S = Config.Surge
    if not S or not S.enabled then return 0.0, nil end
    for _, z in ipairs(Bonus.surgeZones()) do
        local dx, dy = coords.x - z.center.x, coords.y - z.center.y
        if dx * dx + dy * dy <= z.radius * z.radius then return S.bonus or 0.0, z.label end
    end
    return 0.0, nil
end

-- the surge zone names now, for the panel (nil when off)
function Bonus.surgeLabels()
    local S = Config.Surge
    if not S or not S.enabled then return nil end
    local names = {}
    for i, z in ipairs(Bonus.surgeZones()) do names[i] = z.label end
    return #names > 0 and { names = names, bonus = math.floor((S.bonus or 0) * 100 + 0.5) } or nil
end

-- settings changed (zone list, rotation): drop the cached pick
function Bonus.reset() cacheSlot, cacheZones = nil, nil end
