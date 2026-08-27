fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_police'
description 'Sistema de Policía — La Realeza RP'
version     '0.1.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
    'oxmysql',
    'ox-appearance',
}

files {
    'stream/prop_ballistic_shield.ydr',
    'stream/prop_cs_ld_police2.ytd',
}

shared_scripts {
    '@ox_lib/init.lua',
    '@ox_core/lib/init.lua',
    'shared/config.lua',
}

client_scripts {
    'client/main.lua',
    'client/buscador.lua',
    'client/carcel.lua',
    'client/jefe.lua',
    'client/armeria.lua',
    'client/escudo.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/carcel.lua',
    'server/buscador.lua',
    'server/jefe.lua',
    'server/armeria.lua',
}
