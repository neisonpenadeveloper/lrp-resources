fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_gangs'
description 'Sistema de bandas -- La Realeza RP'
version     '0.1.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
    'oxmysql',
    'lrp_core',
    'lrp_mechanic',
}

shared_scripts {
    '@ox_lib/init.lua',
    '@ox_core/lib/init.lua',
    'shared/config.lua',
}

client_scripts {
    'client/main.lua',
    'client/garaje.lua',
    'client/armeria.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/garaje.lua',
    'server/armeria.lua',
}
