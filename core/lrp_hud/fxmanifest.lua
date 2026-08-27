fx_version 'cerulean'
game      'gta5'
lua54     'yes'

name        'lrp_hud'
description 'HUD minimalista — La Realeza RP'
version     '1.0.0'

dependencies { 'ox_lib', 'ox_core' }

shared_scripts {
    '@ox_lib/init.lua',
    '@ox_core/lib/init.lua',
}

client_scripts { 'client/main.lua' }

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

ui_page 'html/index.html'
