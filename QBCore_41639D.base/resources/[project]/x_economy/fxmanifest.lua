fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'x_economy'
description 'Level, EXP, Payday ve Sosyal Yardim sistemi'
version     '1.0.0'
author      'project'

-- x_inventory artık HARD dependency: cash = money_cash eşyasının envanterdeki
-- adedi (bkz. server/money.lua), bunsuz nakit hiç çalışamaz.
dependencies { 'x_core', 'x_inventory' }

shared_scripts { 'shared/config.lua' }

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/logs.lua',
    'server/bridge.lua',
    'server/accounts.lua',
    'server/ledger.lua',
    'server/level.lua',
    'server/experience.lua',
    'server/money.lua',
    'server/payday.lua',
    'server/welfare.lua',
    'server/main.lua',
    'server/commands.lua',
}

client_scripts { 'client/main.lua' }
