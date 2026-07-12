fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'x_phone'
description 'Item-bagli unique telefon sistemi: her telefon fiziksel bir envanter itemidir; device id, numara, mesajlar, rehber, galeri ve ayarlar cihaza baglidir. iOS-esintili NUI (x_ui host), pma-voice adapter, AirShare, 911 koprusu, admin yonetimi ve kapsamli log.'
version   '1.0.0'

shared_scripts {
    'shared/config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bridge.lua',
    'server/logs.lua',
    'server/devices.lua',
    'server/voice.lua',
    'server/calls.lua',
    'server/messages.lua',
    'server/contacts.lua',
    'server/gallery.lua',
    'server/airshare.lua',
    'server/emergency.lua',
    'server/commands.lua',
    'server/main.lua',
}

client_scripts {
    'client/main.lua',
}

dependencies {
    'x_core',
    'x_inventory',
    'x_ui',
}
