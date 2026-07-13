fx_version 'cerulean'
game      'gta5'
lua54     'yes'
author    'x_ui'
description 'Paylaşılan NUI host — clothing/barber ve ileride bank/phone/union gibi sistemlerin bağlandığı tek ortak arayüz kaynağı'
version   '1.0.0'

shared_scripts {
    'shared/apps.lua',
}

client_scripts {
    'client/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/apps/clothing/style.css',
    'html/apps/clothing/app.js',
    'html/apps/barber/style.css',
    'html/apps/barber/app.js',
    'html/apps/bank/style.css',
    'html/apps/bank/app.js',
    'html/apps/atmeditor/style.css',
    'html/apps/atmeditor/app.js',
    'html/apps/business/style.css',
    'html/apps/business/app.js',
    'html/apps/dealership/style.css',
    'html/apps/dealership/app.js',
    'html/apps/property/style.css',
    'html/apps/property/app.js',
    'html/apps/faction/style.css',
    'html/apps/faction/app.js',
    'html/apps/mdc/style.css',
    'html/apps/mdc/app.js',
    'html/apps/paction/style.css',
    'html/apps/paction/app.js',
    'html/apps/phone/style.css',
    'html/apps/phone/app.js',
    'html/apps/scoreboard/style.css',
    'html/apps/scoreboard/app.js',
    'html/apps/tattoo/style.css',
    'html/apps/tattoo/app.js',
    'html/apps/fishing/style.css',
    'html/apps/fishing/app.js',
}
