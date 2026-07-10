fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'x_barber'
description 'Framework-independent berber (saç/sakal/kaş) sistemi'
version   '1.0.0'

shared_scripts {
    'shared/config.lua',
    'shared/categories.lua',
    'shared/prices.lua',
    'shared/blacklist.lua',
    'shared/shops.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/logs.lua',
    'server/bridge.lua',
    'server/barber.lua',
    'server/shops.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/camera.lua',
    'client/freecam.lua',
    'client/preview.lua',
    'client/shops.lua',
    'client/barber.lua',
    'client/main.lua',
}

dependencies {
    'oxmysql',
    'x_core',
    'x_ui',
}
