fx_version 'cerulean'
game 'gta5'

author 'Project 5'
description 'x_admin — Admin & Report System (heavy text RP)'
version '1.0.0'

lua54 'yes'

shared_script 'shared/config.lua'

-- Yükleme sırası önemli: permissions (util+yetki) -> logs -> reports -> commands -> main
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/permissions.lua',
    'server/logs.lua',
    'server/reports.lua',
    'server/commands.lua',
    'server/bans.lua',
    'server/economy.lua',
    'server/characters.lua',
    'server/management.lua',
    'server/main.lua',
}

client_scripts {
    'client/main.lua',
    'client/admin.lua',
}

dependencies {
    'qb-core',
    'oxmysql',
}
