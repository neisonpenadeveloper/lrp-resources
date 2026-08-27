fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'lrp_mechanic'
description 'Trabajo de mecánico — La Realeza RP'
version     '0.1.0'

dependencies {
    'ox_lib',
    'ox_core',
    'ox_inventory',
    'oxmysql',
    'ox-appearance',
}

-- El menú de tuning en sí usa lib.registerContext (ox_lib) desde que la
-- página NUI propia vieja (html/tuning.html, descartada 2026-07-18) nunca
-- pudo recibir clics/ESC. La página NUI de acá (estadisticas.html,
-- agregada 2026-07-20) es SOLO DE LECTURA -- no recibe ningún clic ni
-- necesita foco, mismo patrón sin problemas que minimal-hud/ammo-hud -- no
-- corre riesgo de repetir aquel bug.
ui_page 'html/estadisticas.html'

files {
    'html/estadisticas.html',
}

shared_scripts {
    '@ox_lib/init.lua',
    '@ox_core/lib/init.lua',
    'shared/config.lua',
    'shared/colores_vehiculo.lua',
}

client_scripts {
    'client/main.lua',
    'client/jefe.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/jefe.lua',
}
