fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'Project 5'
description 'Nametag / Player Identity Overlay - isim+ID+polis rutbesi+smooth health bar (native render, NUI yok)'
version   '1.0.0'

shared_scripts {
    'shared/config.lua',
}

server_scripts {
    'server/bridge.lua',
    'server/logs.lua',
    'server/nametag.lua',
    'server/main.lua',
}

client_scripts {
    'client/healthbar.lua',
    'client/main.lua',
}

dependencies {
    'x_core',
}
