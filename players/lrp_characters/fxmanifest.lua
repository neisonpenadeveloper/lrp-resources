fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_characters'
description 'Sistema de personajes de La Realeza RP'
version     '0.1.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
}

shared_scripts {
    '@ox_lib/init.lua',
    '@ox_core/lib/init.lua',
}

client_scripts {
    'client/charselect.lua',
    'client/spawn.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/characters.lua',
}
