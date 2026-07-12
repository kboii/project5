fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'Project 5'
description 'TAB oyuncu listesi - SA-MP tarzi basili tut goruntule (x_ui app: scoreboard)'
version   '1.0.0'

shared_scripts {
    'shared/config.lua',
}

server_scripts {
    'server/bridge.lua',
    'server/main.lua',
}

client_scripts {
    'client/main.lua',
}

dependencies {
    'x_core',
    'x_ui',
}
