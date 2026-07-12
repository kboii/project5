fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'x_chat'
description 'Sistem chat yerine geçen, scrollback destekli özel chat NUI. Standart chat:addMessage/chat:addSuggestion/chatMessage API yüzeyini birebir korur — project-rpchat ve tüm x_* sistemlerinin mevcut chat entegrasyonu değişmeden çalışmaya devam eder.'
version   '1.0.0'

server_scripts {
    'server/main.lua',
}

client_scripts {
    'client/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}
