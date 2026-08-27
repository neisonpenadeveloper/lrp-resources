fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_robos'
description 'Robo de cajas registradoras -- La Realeza RP'
version     '1.0.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
    'ox_target',
    'lrp_police', -- exports.lrp_police:enviarAlertaPolicial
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
