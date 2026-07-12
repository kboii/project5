fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'x_tattoo'
description 'Framework-independent kalıcı dövme (tattoo) sistemi'
version   '1.0.0'

shared_scripts {
    'shared/config.lua',
    'shared/zones.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/logs.lua',
    'server/gender.lua',
    'server/catalog.lua',
    'server/tattoo.lua',
    'server/shops.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/camera.lua',
    'client/preview.lua',
    'client/shops.lua',
    'client/tattoo.lua',
    'client/main.lua',
}

dependencies {
    'oxmysql',
    'x_core',
    'x_ui',
}
