AddEventHandler('ox:playerLoaded', function(source, userId, charId)
    local player = Ox.GetPlayer(source)
    if not player then return end

    print(('[lrp_characters] %s cargó personaje charId=%s'):format(player.name or 'Jugador', charId))

    -- Cargar apariencia guardada usando charId como identificador único
    local apariencia = exports['ox-appearance']:load(source, tostring(charId))
    local esNuevo    = not apariencia or not next(apariencia)

    TriggerClientEvent('lrp_characters:cargarApariencia', source, apariencia, esNuevo)
end)

-- Límites del mapa de GTA V con margen
local MAP_X_MIN, MAP_X_MAX = -4500,  5000
local MAP_Y_MIN, MAP_Y_MAX = -4500,  8500
local MAP_Z_MIN, MAP_Z_MAX = -300,   2500

local function coordsValidas(x, y, z, heading)
    return type(x) == 'number' and type(y) == 'number'
       and type(z) == 'number' and type(heading) == 'number'
       and x >= MAP_X_MIN and x <= MAP_X_MAX
       and y >= MAP_Y_MIN and y <= MAP_Y_MAX
       and z >= MAP_Z_MIN and z <= MAP_Z_MAX
       and heading >= 0    and heading <= 360
end

local cooldownPosicion = {}

AddEventHandler('playerDropped', function()
    cooldownPosicion[source] = nil
end)

-- Guarda la posición del personaje con offset en Z para evitar clipping al cargar
RegisterNetEvent('lrp_characters:guardarPosicion')
AddEventHandler('lrp_characters:guardarPosicion', function(x, y, z, heading)
    local src    = source
    local ahora  = os.time()
    if cooldownPosicion[src] and (ahora - cooldownPosicion[src]) < 10 then return end
    cooldownPosicion[src] = ahora

    local player = Ox.GetPlayer(src)
    if not player then return end

    if not coordsValidas(x, y, z, heading) then return end

    MySQL.query('UPDATE characters SET x=?, y=?, z=?, heading=? WHERE charId=?',
        { x, y, z + 0.5, heading, player.charId })
end)
