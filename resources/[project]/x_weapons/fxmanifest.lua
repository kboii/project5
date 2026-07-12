fx_version 'cerulean'
game 'gta5'
author 'Project 5'
description 'Heavy RP Weapon System'
version '1.0.0'

shared_scripts {
    'shared/config.lua',
    'shared/weapons.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/logs.lua',
    'server/serials.lua',
    'server/registry.lua',
    'server/ownership.lua',
    'server/equip.lua',
    'server/ammo.lua',
    'server/evidence.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/weapons.lua',
    'client/main.lua',
}

dependencies {
    'oxmysql',
    'x_core',
}
