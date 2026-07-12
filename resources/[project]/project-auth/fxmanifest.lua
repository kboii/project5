fx_version 'cerulean'
games { 'gta5' }

author 'project5'
description 'SMF Forum Authentication'
version '1.0.0'

shared_scripts { 'config.lua' }
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}
client_scripts { 'client/main.lua' }

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}
