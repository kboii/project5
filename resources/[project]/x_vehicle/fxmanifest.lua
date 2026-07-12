fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'x_vehicle'
description 'Vehicle ownership, keys, spawn, state, impound, insurance'
version     '1.0.0'
author      'project'

dependencies { 'x_notify', 'x_core' }

shared_scripts {
    'shared/config.lua',
    'shared/vehicles.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/logs.lua',
    'server/bridge.lua',
    'server/registry.lua',
    'server/ownership.lua',
    'server/keys.lua',
    'server/parking.lua',
    'server/garage.lua',
    'server/impound.lua',
    'server/insurance.lua',
    'server/state.lua',
    'server/spawn.lua',
    'server/locate.lua',
    'server/main.lua',
    'server/commands.lua',
}

client_scripts {
    'client/state.lua',
    'client/keys.lua',
    'client/vehicle.lua',
    'client/locate.lua',
    'client/main.lua',
}