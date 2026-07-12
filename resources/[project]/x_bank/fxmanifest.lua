fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'x_bank'
description 'Merkezi banka, ATM ve para yonetimi sistemi'
version   '1.0.0'

shared_scripts {
    'shared/config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/logs.lua',
    'server/bridge.lua',
    'server/sessions.lua',
    'server/atms.lua',
    'server/branches.lua',
    'server/transactions.lua',
    'server/bank.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/atms.lua',
    'client/branches.lua',
    'client/atmeditor.lua',
    'client/main.lua',
}

dependencies {
    'oxmysql',
    'x_core',
    'x_economy',
    'x_ui',
    'x_notify',
    'qb-target',
}
