fx_version 'cerulean'
games { 'gta5' }

author 'project5'
description 'Character Selection & Creation'
version '1.0.0'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua'
}

shared_scripts { 'config.lua' }

client_scripts {
    'client/camera.lua',
    'client/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

dependency 'project-auth'
-- Karakter oluşturunca seçilen kombin x_clothing'in kendi tablosuna da
-- yazılır (bkz. server/main.lua'daki CreateCharacter) — artık hard dependency.
dependencies { 'x_clothing' }
