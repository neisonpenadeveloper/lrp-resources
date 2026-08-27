fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_dealership'
description 'Concesionario de coches -- La Realeza RP'
version     '1.0.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
    'oxmysql',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/img/*.png',
}

shared_scripts {
    '@ox_lib/init.lua',
    '@ox_core/lib/init.lua',
    'shared/config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}
