if not IsWhip then return end

local RESOURCE = GetCurrentResourceName()
local offDutyFns = {}
local unloadedFns = {}

local ANY_METADATA
if Whip.versionAtLeast(GetResourceMetadata('whip_core', 'version', 0), '1.6.2') then ANY_METADATA = false end

local function jobKey() return Config.WhipJob.key end

local function fire(list, src)
    for _, fn in ipairs(list) do pcall(fn, src) end
end

function Bridge.identifier(src) return Whip.core:GetCharId(src) or nil end

function Bridge.charName(src) return Whip.core:GetPlayerFullName(src) or GetPlayerName(src) or '?' end

function Bridge.sameCharacter(src, s) return Whip.core:IsSessionCurrent(src, s.session) == true end

function Bridge.startSession(src, s)
    local player = Whip.core:GetPlayer(src)
    s.session = player and player.session
end

function Bridge.notify(src, text, kind)
    if type(text) ~= 'string' or text == '' then return end
    Whip.core:NotifyPlayer(src, text, (kind == nil or kind == 'inform') and 'info' or kind)
end

function Bridge.log(src, event, detail)
    CreateThread(function() Whip.core:LogActivity(src, event, { detail = detail }) end)
end

function Bridge.isAdmin(src) return src ~= 0 and Whip.core:HasPermission(src, Config.Admin.permission) == true end

function Bridge.isDead(src) return Whip.core:IsPlayerDead(src) == true end

function Bridge.waypoint(src, c) Whip.core:SetPlayerWaypoint(src, vector3(c.x, c.y, c.z)) end

function Bridge.command(name, opts, fn) Whip.command(name, opts, fn) end

function Bridge.gameClock()
    local hour = Whip.core:GetTime()
    if tonumber(hour) then return tonumber(hour), Whip.core:GetWeather() end
end

function Bridge.hasMoney() return true end

function Bridge.addMoney(src, account, amount, reason)
    if amount <= 0 then return true end
    local r, why = Whip.core:PayPlayer(src, math.floor(amount), { method = account, reason = reason })
    if not r then print(('^1[pure-delivery] payout failed %s $%d: %s^7'):format(Bridge.charName(src), amount, tostring(why))) end
    return r ~= false and r ~= nil
end

-- Caução: primeiro o dinheiro que tem em mão, o que faltar sai do banco. O reembolso volta à origem.
function Bridge.takeDeposit(src, s)
    local total = Config.Deposit.amount
    if total <= 0 then return true end
    local cash = math.min(math.floor(tonumber(Whip.core:GetSpendableCash(src)) or 0), total)
    local holds = {}
    local function hold(method, amount)
        if amount <= 0 then return true end
        local id, why = Whip.core:HoldMoney(src, amount, { method = method, reason = 'Courier scooter deposit' })
        if not id then return false, why end
        holds[#holds + 1] = { id = id, amount = amount }
        return true
    end
    local ok, why = hold('cash', cash)
    if ok then ok, why = hold('bank', total - cash) end
    if not ok then
        for _, h in ipairs(holds) do Whip.core:SettleMoneyHold(h.id, 0) end
        return false, why or L('no_money', total, 'bank')
    end
    s.deposit, s.holds, s.holdRefundable = total, holds, nil
    return true
end

function Bridge.settleDeposit(src, s, refund)
    local holds = s.holds or {}
    s.holds = nil
    CreateThread(function()
        for _, h in ipairs(holds) do
            if not Whip.core:SettleMoneyHold(h.id, refund and 0 or h.amount) then
                print(('^3[pure-delivery] deposit hold of %s already settled^7'):format(GetPlayerName(src) or src))
            end
        end
    end)
end

function Bridge.trackDeposit(s, refundable)
    if not s.holds or refundable == s.holdRefundable then return end
    s.holdRefundable = refundable
    for _, h in ipairs(s.holds) do
        Whip.core:SpendMoneyHold(h.id, refundable and 0 or h.amount)
    end
end

-- Mochila Eats: um item com inventário próprio onde vão as encomendas.
local EATS = 'pure-delivery_eats'

local function eatsSlots() return Config.EatsItem and Config.EatsItem.slots or 8 end

local function giveEats(src, s)
    s.eatsTag = s.eatsTag or ('eats-%s-%d'):format(tostring(Whip.core:GetCharId(src)), os.time())
    local addr = Whip.core:FindItemByMetadata('eatsTag', s.eatsTag)
    if addr and Whip.core:GetItemCount(src, EATS) > 0 then return addr end
    if not Whip.core:AddItem(src, EATS, 1, { eatsTag = s.eatsTag, slots = {} }, { noDrop = true }) then return nil end
    return Whip.core:FindItemByMetadata('eatsTag', s.eatsTag)
end

-- A mochila aparece nas costas enquanto o jogador tiver o item.
local hasEats = {}
CreateThread(function()
    while true do
        Wait(2000)
        for _, id in ipairs(GetPlayers()) do
            local src = tonumber(id)
            local has = (tonumber((Whip.core:GetItemCount(src, EATS))) or 0) > 0
            if has or hasEats[src] then TriggerClientEvent('pure-delivery:client:eatsbag', src, has) end
            hasEats[src] = has or nil
        end
    end
end)
AddEventHandler('playerDropped', function() hasEats[source] = nil end)

function Bridge.removeEats(src)
    local n = Whip.core:GetItemCount(src, EATS)
    if n and n > 0 then Whip.core:RemoveItem(src, EATS, n) end
end

function Bridge.giveEats(src, s)
    Bridge.removeEats(src) -- sobras de turnos anteriores
    if not giveEats(src, s) then Bridge.notify(src, L('eats_full'), 'error') end
end

function Bridge.addPackages(src, s, item, count)
    local addr = giveEats(src, s)
    local data = addr and Whip.core:GetItemAt(addr)
    if data then
        local slots, target = {}, nil
        for k, v in pairs(data.metadata and data.metadata.slots or {}) do
            local i = tonumber(k) or k
            slots[i] = v
            if v.item == item then target = i end
        end
        if target then
            slots[target].amount = (slots[target].amount or 1) + count
        else
            for i = 1, eatsSlots() do
                if not slots[i] then target = i break end
            end
            if target then slots[target] = { item = item, amount = count, metadata = {} } end
        end
        if target and Whip.core:SetItemMetadata(addr, { slots = slots }) then return true end
    end
    return Bridge.addItem(src, item, count) -- sem mochila: vai para os bolsos
end

function Bridge.spawnScooter(src, s, spot, model, plate)
    local function spawn(at)
        return Whip.core:SpawnTempVehicle(model, at, { forSource = src, plate = plate(), idleDespawn = false, locked = false })
    end
    local id, why = spawn(spot)
    if not id and type(why) == 'string' and why:find('parked in that spot', 1, true) then
        id, why = spawn(Bridge.nextSpot(spot))
    end
    if not id then return false, why end
    s.vehicleId = id
    Bridge.scooter(s)
    local v = Whip.core:GetVehicle(id)
    s.netId = v and v.netId or (s.veh and NetworkGetNetworkIdFromEntity(s.veh)) or nil
    local V = Config.Vehicle
    local col = V.colours
    if col and col.primary then
        Whip.core:SetVehicleAppearance(id, {
            customColor1 = { r = col.primary[1], g = col.primary[2], b = col.primary[3] },
            customColor2 = col.secondary and { r = col.secondary[1], g = col.secondary[2], b = col.secondary[3] } or nil,
        })
    end
    if GetResourceState('whip_fuel') == 'started' then Whip.core:SetVehicleStat(id, 'fuel', V.fuel or 100.0) end
    return true
end

function Bridge.scooter(s)
    if s.veh and s.veh ~= 0 and DoesEntityExist(s.veh) then return s.veh end
    if not s.vehicleId then return nil end
    local v = Whip.core:GetVehicle(s.vehicleId)
    s.veh = v and v.spawned and v.entity or nil
    return s.veh
end

function Bridge.deleteScooter(s)
    if s.vehicleId then Whip.core:DeleteVehicle(s.vehicleId) end
    s.vehicleId, s.veh, s.netId = nil, nil, nil
end

function Bridge.canWork(src)
    if not Whip.core:GetPlayerRole(src, jobKey()) then
        if not Config.WhipJob.autoHire then return false, L('wrong_job') end
        local roles = Whip.core:GetJobRoles(jobKey()) or {}
        local lowest = roles[#roles]
        local ok, why = Whip.core:HirePlayer(src, jobKey(), lowest and lowest.name or nil)
        if not ok and why ~= 'They already work there' then return false, why end
    end
    local hook = Config.Hooks and Config.Hooks.canWork
    if hook then
        local ok, allowed, msg = pcall(hook, src)
        if ok and allowed == false then return false, msg end
    end
    return true
end

function Bridge.clockOn(src)
    local ok, why = Whip.core:ClockOn(src, jobKey())
    if not ok then print(('^3[pure-delivery] could not clock %s on: %s^7'):format(Bridge.charName(src), tostring(why))) end
end

function Bridge.clockOff(src)
    if Whip.core:IsPlayerClockedOn(src, jobKey()) == true then Whip.core:ClockOff(src, jobKey()) end
end

function Bridge.levelUp(src, label)
    if not Config.Levels.enabled then return end
    local role = Whip.core:GetPlayerRole(src, jobKey())
    if role and role.name ~= label and (role.level or 0) < 50 then Whip.core:SetPlayerRole(src, jobKey(), label) end
    Bridge.log(src, 'delivery_level_up', label)
end

function Bridge.isStaff(src, job)
    if Config.PlayerRestaurants.requireOnDuty then
        if Whip.core:IsPlayerClockedOn(src, job) == true then return true end
        return false, L('not_on_duty')
    end
    if Whip.core:GetPlayerRole(src, job) then return true end
    return false, L('pr_not_staff')
end

function Bridge.societyPay(job, amount, charId, label)
    local hook = Config.Hooks and Config.Hooks.societyPay
    if type(hook) == 'function' and pcall(hook, job, amount) then return true end
    local accounts = Whip.core:GetJobBankAccounts(job) or {}
    local acc = accounts[1]
    if not acc then
        print(('^3[pure-delivery] %s has no business account (no owner): its cut of $%d went nowhere^7'):format(job, amount))
        return false
    end
    return Whip.core:BankSystemDeposit(acc.accountId, amount, { reason = ('Delivery order: %s'):format(label or job), actorCharId = charId }) == true
end

function Bridge.itemCount(src, name) return tonumber((Whip.core:GetItemCount(src, name))) or 0 end

function Bridge.removeItem(src, name, count)
    return Whip.core:RemoveItem(src, name, count, ANY_METADATA, { reason = 'Market order handed over' }) and true or false
end

function Bridge.addItem(src, name, count)
    return Whip.core:AddItem(src, name, count, ANY_METADATA, { reason = 'Market order not handed over' }) and true or false
end

function Bridge.itemLabel(name)
    local def = Whip.core:GetItemDef(name)
    return def and def.name or nil
end

local BAG_TAG = 'eatsbag'
local FULL_TAG = RESOURCE .. ':' .. BAG_TAG

function Bridge.wearBag(src)
    local B = Config.EatsBag
    if not B or not B.enabled then return end
    local ok, why = Whip.core:HoldProps(src, { { model = B.model, bone = B.bone, offset = B.offset, rot = B.rot } }, BAG_TAG)
    if not ok then print(('^3[pure-delivery] eats bag not put on %s: %s^7'):format(Bridge.charName(src), tostring(why))) end
end

function Bridge.dropBag(src)
    if Whip.core:GetHeldPropsTag(src) == FULL_TAG then Whip.core:DropHeldProps(src, BAG_TAG) end
end

function Bridge.bagMissing(src)
    return Config.EatsBag and Config.EatsBag.enabled and Whip.core:GetHeldPropsTag(src) == nil
end

Whip.command('eatsbag', { dev = true, console = false }, function(src, args)
    local n = {}
    for i = 1, 6 do n[i] = tonumber(args[i]) end
    local B = Config.EatsBag
    if args[1] == 'turn' then
        B.rot = { B.rot[1], B.rot[2], (B.rot[3] + 90.0) % 360.0 }
    elseif n[6] then
        B.offset, B.rot = { n[1], n[2], n[3] }, { n[4], n[5], n[6] }
    end
    Bridge.wearBag(src)
    local line = ('offset = { %.3f, %.3f, %.3f }, rot = { %.1f, %.1f, %.1f },'):format(
        B.offset[1], B.offset[2], B.offset[3], B.rot[1], B.rot[2], B.rot[3])
    print('[pure-delivery] Config.EatsBag ' .. line)
    Bridge.notify(src, line)
end)

local function ensureJob()
    local roles = {}
    for i, lv in ipairs(Config.Levels.levels or {}) do
        if type(lv.label) == 'string' and lv.label ~= '' then
            roles[#roles + 1] = { name = lv.label, level = math.min(40, i) }
        end
    end
    if #roles == 0 then roles[1] = { name = 'Courier', level = 1 } end
    roles[#roles + 1] = { name = 'Dispatcher', level = 50,
        permissions = { canHire = true, canFire = true, canPromote = true, canDemote = true } }
    Whip.core:EnsureJob(jobKey(), {
        name = Config.WhipJob.name, icon = Config.WhipJob.icon, selfClockOn = false, roles = roles,
    })
end

local function registerItems()
    Whip.core:RegisterPermission(Config.Admin.permission, {
        label = 'Pure Delivery places editor',
        description = 'Move, add and remove the courier hub, restaurants and customer doors (/deliveryadmin).',
    })
    local package = Config.Package and Config.Package.item
    if package and package ~= '' then
        Whip.core:RegisterItem(package, {
            name = 'Delivery Package', desc = 'A customer order.',
            weight = 0.5, type = 'tool', stack = true, prop = Config.Package.prop, pureEats = true,
        })
        Whip.core:RegisterItem('pure-delivery_eats', {
            name = 'Eats Bag', desc = 'Holds your delivery orders.',
            weight = 0.5, type = 'tool', stack = false, maxStack = 1, usable = false,
            defaultAction = 'open_pure_eats', prop = Config.EatsItem.prop,
            contextOptions = {
                { action = 'open_pure_eats', label = 'Open', icon = '&#128092;' },
                { action = 'close_pure_eats', label = 'Close', icon = '&#10006;' },
            },
        })
        Whip.core:RegisterContextAction('close_pure_eats', function(source) Whip.core:ClosePanel(source) end)
        Whip.core:RegisterPanelItem('pure-delivery_eats', {
            label = 'Eats Bag', slots = Config.EatsItem.slots, storageKey = 'slots',
            action = 'open_pure_eats', allowedItems = { package }, allowedFlag = 'pureEats',
        })
    end
    local item = Config.Food.thermalItem
    if item and item:sub(1, #RESOURCE) == RESOURCE then
        Whip.core:RegisterItem(item, {
            name = 'Insulated Food Box', desc = 'Carried on a delivery, the food stays warm longer.',
            weight = 1.0, type = 'tool', stack = false, prop = 'h4_prop_h4_box_delivery_01a',
            image = '@whip_media_props/img/props/h4_prop_h4_box_delivery_01a.webp',
        })
    end
end

function Bridge.init()
    Bridge.framework, Bridge.inventory, Bridge.keys = 'whip', 'whip', 'whip'
    ensureJob()
    registerItems()
end

function Bridge.onLoaded() end
function Bridge.onUnloaded(fn) unloadedFns[#unloadedFns + 1] = fn end
function Bridge.onOffDuty(fn) offDutyFns[#offDutyFns + 1] = fn end

AddEventHandler('whip_core:player:logout', function(e)
    if type(e) == 'table' and e.source then fire(unloadedFns, e.source) end
end)

local function offTheJob(e)
    if type(e) == 'table' and e.key == jobKey() and e.source then fire(offDutyFns, e.source) end
end
AddEventHandler('whip_core:job:clockedOff', offTheJob)
AddEventHandler('whip_core:job:fired', offTheJob)
