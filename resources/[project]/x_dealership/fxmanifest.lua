fx_version 'cerulean'
game 'gta5'

author 'Project 5'
description 'x_dealership — Araç galerisi / dealership core (katalog, stok, güvenli satın alma, x_vehicle + x_economy entegrasyonu)'
version '1.0.0'

lua54 'yes'

shared_scripts {
    'shared/config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/logs.lua',
    'server/dealerships.lua',
    'server/catalog.lua',
    'server/purchase.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/zones.lua',
    'client/preview.lua',
    'client/main.lua',
}

dependencies {
    'oxmysql',
    'x_core',
    'x_ui',
    'x_vehicle',
    'x_economy',
    'qb-target',
}
