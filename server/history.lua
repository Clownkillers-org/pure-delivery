-- Courier profile, history and the weekly leaderboard (server). Written once per delivery; read only when a courier
-- opens the history tab. The leaderboard lives in memory (saved as one blob) so it never needs a big query.

History = {}

local board = { week = nil, rows = {} }  -- rows[identifier] = { name, earned, count }

local function weekKey() return os.date('%Y-%W') end

local function loadBoard()
    local saved = Storage.getBlob('leaderboard')
    if type(saved) == 'table' and saved.week == weekKey() and type(saved.rows) == 'table' then board = saved
    else board = { week = weekKey(), rows = {} } end
end

-- the courier's level from XP: index, level row, next level row (nil at the top)
function History.level(xp)
    local list = Config.Levels and Config.Levels.levels or {}
    local idx = 1
    for i, lv in ipairs(list) do
        if (xp or 0) >= (tonumber(lv.xp) or 0) then idx = i end
    end
    return idx, list[idx], list[idx + 1]
end

-- what a level allows, for offers and sign-on (everything allowed with levels off)
function History.perks(s)
    local LV = Config.Levels
    if not LV or not LV.enabled then return { payBonus = 0, batch = true, market = true } end
    local _, lv = History.level(s.xp or 0)
    lv = lv or {}
    return { payBonus = tonumber(lv.payBonus) or 0, batch = lv.batch ~= false, market = lv.market ~= false, vehicle = lv.vehicle }
end

-- one delivery: profile (xp, best streak), history row, leaderboard
function History.record(src, s, d)
    local LV, H = Config.Levels, Config.History
    local p = Storage.getProfile(s.id)
    local before = History.level(p.xp)
    if LV and LV.enabled then
        p.xp = p.xp + (LV.xpPerDelivery or 0) + (d.stars and (LV.xpPerStar or 0) * d.stars or 0)
    end
    p.bestStreak = math.max(p.bestStreak or 0, s.streak or 0)
    Storage.setProfile(s.id, p)
    s.xp = p.xp
    local after, lv = History.level(p.xp)
    if LV and LV.enabled and after > before and lv then
        TriggerClientEvent('pure-delivery:client:notify', src, L('lv_up', lv.label), 'success')
    end
    if not H or not H.enabled then return end
    Storage.addHistory(s.id, { at = os.time(), pay = d.pay, tip = d.tip, refund = d.refund, place = d.place, stars = d.stars }, H.keep or 30)
    if H.leaderboard then
        if board.week ~= weekKey() then board = { week = weekKey(), rows = {} } end
        local row = board.rows[s.id] or { earned = 0, count = 0 }
        row.name = Bridge.charName(src)
        row.earned = row.earned + d.pay
        row.count = row.count + 1
        board.rows[s.id] = row
        Storage.setBlob('leaderboard', board)
    end
end

-- the panel's history tab: last deliveries, earnings per day this week, profile, leaderboard
RPC.register('history', function(src)
    local id = Bridge.identifier(src)
    local H = Config.History
    if not id or not H or not H.enabled then return nil end
    local rows = Storage.getHistory(id)
    local days, today = {}, os.time()
    for i = 6, 0, -1 do
        local t = today - i * 86400
        days[#days + 1] = { key = os.date('%Y-%m-%d', t), label = os.date('%a', t), value = 0 }
    end
    local byKey = {}
    for _, d in ipairs(days) do byKey[d.key] = d end
    for _, r in ipairs(rows) do
        local d = byKey[os.date('%Y-%m-%d', r.at or 0)]
        if d then d.value = d.value + (r.pay or 0) end
    end
    local p = Storage.getProfile(id)
    local out = { rows = rows, days = days, bestStreak = p.bestStreak or 0, xp = p.xp, rating = p.count > 0 and p.rating or nil }
    if Config.Levels and Config.Levels.enabled then
        local idx, lv, nextLv = History.level(p.xp)
        out.level = { n = idx, label = lv and lv.label or '', xp = p.xp, from = lv and lv.xp or 0, to = nextLv and nextLv.xp or nil, next = nextLv and nextLv.label or nil }
    end
    if H.leaderboard then
        if board.week ~= weekKey() then board = { week = weekKey(), rows = {} } end
        local list = {}
        for rid, r in pairs(board.rows) do list[#list + 1] = { name = r.name, earned = r.earned, count = r.count, me = rid == id or nil } end
        table.sort(list, function(a, b) return a.earned > b.earned end)
        local top = {}
        for i = 1, math.min(H.leaderboardSize or 10, #list) do top[i] = list[i] end
        out.leaders = top
    end
    return out
end)

function History.init() loadBoard() end
