fx_version 'cerulean'
game 'gta5'

author 'Project 5'
description 'x_faction — Faction Core + Faz 2 (variant dashboard, /faction komutu, kasa, bölge, notlar, rütbe sırası) + Faz 3 (bölge talep/onay, hood haraç göstergesi, dünya bildirimi)'
version '2.1.0'

lua54 'yes'

shared_scripts {
    'shared/config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/logs.lua',
    'server/faction.lua',
    'server/ranks.lua',
    'server/members.lua',
    'server/invites.lua',
    'server/points.lua',
    'server/treasury.lua',
    'server/territory.lua',
    'server/notes.lua',
    'server/management.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/zones.lua',
    'client/territory.lua',
    'client/main.lua',
}

dependencies {
    'oxmysql',
    'x_core',
    'x_ui',
}
