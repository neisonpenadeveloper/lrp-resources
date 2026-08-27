fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_core'
description 'Sistema base de La Realeza RP'
version     '0.1.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
    'oxmysql',
    'ox-appearance',
}

shared_scripts {
    '@ox_lib/init.lua',
    '@ox_core/lib/init.lua',
    'shared/dinero.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
}

client_scripts {
    'client/cursor.lua',
    'client/blips.lua',
    'client/keybinds.lua',
    'client/menu_perfil.lua',
    'client/needs.lua',
    'client/caida.lua',
    'client/population.lua',
    'client/time.lua',
    'client/sinradio.lua',
    'client/headshot.lua',
    'client/superadmin.lua',
    'client/killfeed.lua',
}

server_scripts {
    'server/commands.lua',
    'server/perfil.lua',
    'server/time.lua',
    'server/onboarding.lua',
    'server/superadmin.lua',
}
