fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'pure-delivery'
author 'fozen'
description 'Pure Delivery by PureFX: a food and market courier job with order offers, batched orders, shopping-list orders and an in-game location editor. Works on Qbox, QBCore, ESX, ox_core or standalone.'
version '1.0.0'
website 'https://purefx.dev'

shared_scripts {
    'config.lua',
    'shared/locale.lua',
    'locales/*.lua',
    'shared/settings.lua',
}

client_scripts {
    'client/rpc.lua',
    'client/ui.lua',
    'bridge/client.lua',
    'client/dutybag.lua',
    'client/admin.lua',
    'client/main.lua',
}

server_scripts {
    'server/rpc.lua',
    'bridge/server.lua',
    'server/storage.lua',
    'server/settings.lua',
    'server/market.lua',
    'server/bonus.lua',
    'server/locations.lua',
    'server/routes.lua',
    'server/history.lua',
    'server/integrations.lua',
    'server/main.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/style.css',
    'web/app.js',
    'web/fonts/Poppins-Medium.ttf',
    'web/fonts/Poppins-Bold.ttf',
}

-- No hard dependencies. Used when they run: qbx_core / qb-core / es_extended / ox_core, oxmysql, ox_inventory /
-- qs-inventory, ox_target / qb-target / qtarget, ox_lib (notices and progress, optional), vehicle keys and fuel resources.
