fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_gasolina'
description 'Consumo de combustible y gasolineras -- La Realeza RP'
version     '1.0.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
    'oxmysql',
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
