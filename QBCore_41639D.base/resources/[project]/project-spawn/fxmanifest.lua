fx_version 'cerulean'
games { 'gta5' }

author 'project5'
description 'Spawn Location Selection'
version '1.0.0'

client_scripts { 'client/main.lua' }
server_scripts { 'server/main.lua' }

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

dependency 'project-multichar'
