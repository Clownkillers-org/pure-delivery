fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pure-delivery'
author 'fozen'
description 'Pure Delivery by PureFX: a food and market courier job with order offers, batched orders, shopping-list orders, a Courier phone app and an in-game places editor. Works on WHIP, Qbox, QBCore, ESX, ox_core or standalone.'
version '1.2.0'
website 'https://purefx.dev'

-- Read by WHIP only; they do nothing on other frameworks.
whip_requires '1.0'
whip_updates 'fozenistaken/pure-delivery'

shared_scripts {
    'config.lua',
    'shared/locale.lua',
    'locales/*.lua',
    'shared/settings.lua',
    'shared/whip.lua',                -- finds WHIP and loads its helper when whip_core runs
    'whip/settings.lua',              -- WHIP: /whip > Settings > Pure Delivery
}

client_scripts {
    'client/rpc.lua',
    'client/ui.lua',
    'bridge/client.lua',
    'whip/client.lua',
    'client/dutybag.lua',
    'client/dropoff.lua',
    'client/admin.lua',
    'client/main.lua',
    'client/phone.lua',
}

server_scripts {
    'server/rpc.lua',
    'bridge/server.lua',
    'bridge/eatsbag.lua',             -- Eats bag without WHIP: ox_inventory or qb-inventory
    'whip/server.lua',
    'whip/eatsbag.lua',
    'server/storage.lua',
    'server/settings.lua',
    'server/market.lua',
    'whip/market.lua',
    'server/bonus.lua',
    'server/locations.lua',
    'server/routes.lua',
    'server/history.lua',
    'server/integrations.lua',
    'server/scooter.lua',
    'server/parcels.lua',
    'whip/world.lua',
    'server/phone.lua',
    'server/main.lua',
    'server/updates.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/style.css',
    'web/app.js',
    'web/fonts/Poppins-Medium.ttf',
    'web/fonts/Poppins-Bold.ttf',
    'web/phone/courier.js',           -- the Courier app on whip_phone
    'web/purephone/index.html',       -- the Courier app on pure-phone (its page, script and icon)
    'web/purephone/courier.js',
    'web/purephone/icon.png',
    'meta/mp_m_freemode_01_pure_delivery.meta',
    'meta/mp_f_freemode_01_pure_delivery.meta',
}

-- The green courier bag (clothing pack 'pure_delivery', component 5; its models are in stream/).
data_file 'SHOP_PED_APPAREL_META_FILE' 'meta/mp_m_freemode_01_pure_delivery.meta'
data_file 'SHOP_PED_APPAREL_META_FILE' 'meta/mp_f_freemode_01_pure_delivery.meta'

-- No hard dependencies. Start it after your framework (whip_core included), inventory, target and database.
-- Used when they run: whip_core / qbx_core / qb-core / es_extended / ox_core, oxmysql, ox_inventory / qs-inventory,
-- ox_target / qb-target / qtarget, ox_lib (notices and progress, optional), vehicle keys and fuel resources,
-- whip_phone / pure-phone (Courier app), pure-247 (market orders on WHIP), whip_fuel, whip_media_props.
