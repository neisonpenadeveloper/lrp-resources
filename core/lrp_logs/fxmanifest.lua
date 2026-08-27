fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_logs'
description 'Logs de dinero a Discord + vigía de saltos sospechosos -- La Realeza RP'
version     '0.1.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
    'oxmysql',
}

-- Recurso 100% server-only a propósito -- sin shared_scripts ni
-- client_scripts, así el webhook de Discord (server/config.lua) jamás
-- se carga del lado del cliente, ni por accidente.
server_scripts {
    '@ox_lib/init.lua',
    '@ox_core/lib/init.lua',
    '@oxmysql/lib/MySQL.lua',
    'server/config.lua',
    'server/main.lua',
    'server/aimwatch.lua',
}
