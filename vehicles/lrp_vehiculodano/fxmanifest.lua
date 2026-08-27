fx_version 'cerulean'
game      'gta5'
lua54     'yes'

name        'lrp_vehiculodano'
description 'Daño realista de vehículos — vida 0-100%, fallas de motor y avería total reparable solo por mecánico — La Realeza RP'
version     '1.0.0'

dependencies { 'ox_lib' }

shared_scripts {
    '@ox_lib/init.lua',
    'shared/config.lua',
}

client_scripts { 'client/main.lua' }
server_scripts { 'server/main.lua' }
