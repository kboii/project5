fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'x_position'
description 'Framework-independent character position persistence'
version   '1.0.0'

shared_scripts {
    'shared/config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/logs.lua',
    'server/bridge.lua',
    'server/position.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/position.lua',
    'client/interiors.lua',
    'client/main.lua',
}

dependencies {
    'qb-core',
    'oxmysql',
    'x_core',
}
