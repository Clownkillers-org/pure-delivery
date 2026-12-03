if not IsWhip then return end

local function register()
    if not Config.Phone.courierApp or GetResourceState('whip_phone') ~= 'started' then return end
    local ok, why = exports.whip_phone:RegisterModule({ id = 'courier', script = 'web/phone/courier.js', ns = 'pure-delivery:phone' })
    if not ok then print(('^3[pure-delivery] phone app not added: %s^7'):format(tostring(why))) end
end

CreateThread(register)
AddEventHandler('onResourceStart', function(res) if res == 'whip_phone' then register() end end)
