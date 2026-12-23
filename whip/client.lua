if not IsWhip then return end

local KINDS = { inform = 'info', success = 'success', error = 'error', warning = 'warning' }

function Bridge.init() Bridge.framework, Bridge.target = 'whip', 'whip' end

function Bridge.notify(text, kind)
    if type(text) ~= 'string' or text == '' then return end
    Whip.core:Notify(text, KINDS[kind] or 'info')
end

function Bridge.identifier() return Whip.core:GetCharId() or nil end

function Bridge.itemCount(name) return tonumber((Whip.core:GetItemCount(name))) or 0 end

function Bridge.inputFree() return Whip.core:IsGameInputFree() == true end

function Bridge.screenOpen(on, key) Whip.core:SetScreenOpen(on, key) end

function Bridge.onLogout(fn)
    AddEventHandler('whip_core:player:logout', fn)
    Whip.onCoreLost(fn)
end

function Bridge.onLogin(fn) AddEventHandler('whip_core:player:loaded', fn) end

function Cinema.start()
    Whip.core:BlockControls('pd_intro', { all = true })
    Whip.core:SetScreenOpen(true, 'intro')
end

function Cinema.still(pos, rot, fov)
    Whip.core:PlayCamera({ pos = pos, rot = rot, fov = fov, exitKey = false, async = true })
end

function Cinema.path(from, to, durationMs)
    Whip.core:PlayCameraPath({ points = { from, to }, duration = durationMs, easing = 'smooth', async = true, transitionOut = 900 })
end

function Cinema.stop()
    Whip.core:StopCamera()
    Whip.core:UnblockControls('pd_intro')
    Whip.core:SetScreenOpen(false, 'intro')
end

Whip.playerSetting({
    key = 'pure-delivery.sounds', group = 'Other', type = 'toggle', default = true,
    label = L('sounds_setting'), help = L('sounds_help'),
    get = function() return Sounds.on() end,
    set = function(on) Sounds.set(on == true) end,
})

--AddEventHandler('whip_core:ui:stateChanged', function(e)
    --if type(e) == 'table' and e.open and not Screen.any() then DutyBag.suspend() end
--end)
AddEventHandler('whip_core:appearance:modelChanged', function() DutyBag.suspend() end)
