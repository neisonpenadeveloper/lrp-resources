fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_armeria_test'
description 'NPC de armas/munición gratis -- solo para pruebas del server, La Realeza RP'
version     '0.1.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
    'ox_target',
}

shared_scripts {
    '@ox_lib/init.lua',
    'shared/config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    'server/main.lua',
}
