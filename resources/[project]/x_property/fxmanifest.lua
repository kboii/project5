fx_version 'cerulean'
game 'gta5'

author 'Project 5'
description 'x_property — Property / Housing Core (mülk entity, sahiplik/resident/erişim, kilit, interior + instancing, güvenli satın alma)'
version '1.0.0'

lua54 'yes'

shared_scripts {
    'shared/config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/logs.lua',
    'server/property.lua',
    'server/residents.lua',
    'server/access.lua',
    'server/purchase.lua',
    'server/management.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/zones.lua',
    'client/interior.lua',
    'client/main.lua',
}

dependencies {
    'oxmysql',
    'x_core',
    'x_ui',
    'x_economy',
    'qb-target',
    -- qb-interior kasıtlı olarak sert bağımlılık DEĞİL: shell çağrıları
    -- GetResourceState kontrollü + pcall'lu — yoksa shell'siz mülkler çalışır.
}
