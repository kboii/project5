fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'x_animations'
description 'Heavy text RP animation system'
version     '1.0.0'
author      'project'

shared_scripts {
    'shared/config.lua',
    'shared/props.lua',
    'shared/animations.lua',
    'shared/walkstyles.lua',
    'shared/expressions.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/logs.lua',
    'server/favorites.lua',
    'server/sync.lua',
    'server/main.lua',
    'server/commands.lua',
}

client_scripts {
    'client/props.lua',
    'client/walkstyles.lua',
    'client/expressions.lua',
    'client/animations.lua',
    'client/interactions.lua',
    'client/controls.lua',
    'client/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

dependencies {
    'x_core',
}
