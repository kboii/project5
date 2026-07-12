fx_version 'cerulean'
game 'gta5'

author 'Project 5'
description 'x_inventory — Tarkov tarzı grid-based inventory'
version '1.0.0'

lua54 'yes'

shared_scripts {
    'shared/config.lua',
    'shared/items.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/logs.lua',
    'server/items.lua',
    'server/grid.lua',
    'server/inventory.lua',
    'server/containers.lua',
    'server/equipment.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/main.lua',
    'client/inventory.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/icons.js',
    'html/format.js',
    'html/app.js',
}

dependencies {
    'oxmysql',
    'x_core',
}
