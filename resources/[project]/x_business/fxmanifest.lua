fx_version 'cerulean'
game 'gta5'

author 'Project 5'
description 'x_business — Business Core / İşletme omurgası (kimlik, sahiplik, çalışan/rol, noktalar, blip, yönetim paneli)'
version '1.0.0'

lua54 'yes'

shared_scripts {
    'shared/config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/logs.lua',
    'server/business.lua',
    'server/employees.lua',
    'server/points.lua',
    'server/management.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/zones.lua',
    'client/main.lua',
}

dependencies {
    'oxmysql',
    'x_core',
    'x_ui',
    'qb-target',
}
