fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'x_clothing'
description 'Framework-independent clothing system'
version   '1.0.0'

shared_scripts {
    'shared/config.lua',
    'shared/components.lua',
    'shared/props.lua',
    'shared/shops.lua',
    'shared/prices.lua',
    'shared/blacklist.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/logs.lua',
    'server/bridge.lua',
    'server/clothing.lua',
    'server/outfits.lua',
    'server/wardrobe.lua',
    'server/uniforms.lua',
    'server/sessions.lua',
    'server/shops.lua',
    'server/commands.lua',
    'server/zones.lua',
    'server/main.lua',
}

client_scripts {
    'client/preview.lua',
    'client/camera.lua',
    'client/freecam.lua',
    'client/clothing.lua',
    'client/shops.lua',
    'client/main.lua',
}

dependencies {
    'x_core',
    'x_ui',
}
