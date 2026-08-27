fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_drogas'
description 'Sistema de drogas (marihuana) -- La Realeza RP'
version     '0.1.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
    'lrp_police', -- exports.lrp_police:enviarAlertaPolicial (venta a NPCs)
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
    'server/main.lua',
}
