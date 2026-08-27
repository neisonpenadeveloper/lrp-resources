fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_ems'
description 'Trabajo de EMS/Paramédico -- La Realeza RP'
version     '0.1.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
    'ox_target',
    'oxmysql',
    'ox-appearance',
    'lrp_police',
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
