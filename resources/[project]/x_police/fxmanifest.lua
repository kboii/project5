fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'x_police'
description 'Heavy text-RP polis sistemi: görev/duty, MDC terminali (sorgu/sabıka/emir/BOLO/rapor/not/denetim), kelepçe-tutuklama-hapis akışı, 911/panik/destek dispatch, text telsiz. Kimlik kaynağı x_faction (police/sheriff tipli factionlar).'
version   '1.0.0'

shared_scripts {
    'shared/config.lua',
    'shared/penalcode.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/logs.lua',
    'server/duty.lua',
    'server/mdc.lua',
    'server/enforcement.lua',
    'server/dispatch.lua',
    'server/actions.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/main.lua',
    'client/enforcement.lua',
    'client/dispatch.lua',
    'client/actions.lua',
}

dependencies {
    'x_core',
    'x_faction',
    'x_economy',
    'x_ui',
}
