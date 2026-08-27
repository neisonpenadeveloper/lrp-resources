fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_armas_ilegales'
description 'NPC que vende armas ilegales -- La Realeza RP'
version     '0.1.0'

dependencies {
    'ox_lib',
    'ox_inventory',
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
