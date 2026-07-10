fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'x_core'
description 'Framework-independent paylaşımlı bridge/logs/session kütüphanesi'
version   '1.0.0'

shared_scripts {
    'shared/config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/logs.lua',
    'server/sessions.lua',
    'server/main.lua',
}

dependencies {
    'qb-core',
    'oxmysql',
}
