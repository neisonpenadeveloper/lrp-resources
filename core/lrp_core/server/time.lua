local horaActual   = 22
local minutoActual = 0

-- Mismo ritmo que el cliente: 2 segundos reales = 1 minuto de juego.
local SEGUNDOS_POR_MINUTO_JUEGO = 2

-- Cada cuántos minutos de juego se resincroniza a TODOS los clientes (para
-- que nadie se desfase mucho con el paso del tiempo). 150 min de juego a
-- este ritmo son ~5 minutos reales.
local MINUTOS_ENTRE_RESYNC = 150

-- Avanza la hora server-side (fuente de verdad para quien se conecta
-- después) y resincroniza a todos cada tanto.
CreateThread(function()
    local minutosDesdeResync = 0
    while true do
        Wait(SEGUNDOS_POR_MINUTO_JUEGO * 1000)

        minutoActual = minutoActual + 1
        if minutoActual >= 60 then
            minutoActual = 0
            horaActual = (horaActual + 1) % 24
        end

        minutosDesdeResync = minutosDesdeResync + 1
        if minutosDesdeResync >= MINUTOS_ENTRE_RESYNC then
            minutosDesdeResync = 0
            TriggerClientEvent('lrp_core:setTiempo', -1, horaActual, minutoActual)
        end
    end
end)

-- Cliente pide la hora al conectarse
RegisterNetEvent('lrp_core:pedirTiempo')
AddEventHandler('lrp_core:pedirTiempo', function()
    TriggerClientEvent('lrp_core:setTiempo', source, horaActual, minutoActual)
end)

-- AUDITORÍA (2026-07-23): usaba SOLO IsPlayerAceAllowed -- el ACE nativo
-- de FiveM está confirmado roto en este VPS (ver lrp_core/server/commands.lua),
-- así que en la práctica NADIE podía usar este comando, ni admins reales.
-- Mismo criterio que el resto de comandos admin del server: getGroup('admin')
-- de ox_core (duplicado acá porque el esAdmin() de commands.lua es local a
-- ese archivo, no se puede reusar entre server_scripts distintos).
local function esAdminHora(source)
    if source == 0 then return true end
    local player = Ox.GetPlayer(source)
    -- El grupo 'admin' existe en ox_groups pero NO en las migraciones (en
    -- el VPS se creó a mano; en local se recreó el 2026-08-02) -- mismo
    -- chequeo que el resto de comandos admin del server.
    return player ~= nil and (player.getGroup('admin') or 0) > 0
end

-- /hora [0-23] [minutos] — solo admins o consola. El ciclo automático
-- sigue avanzando a partir de la hora que se fije acá.
RegisterCommand('hora', function(source, args)
    if not esAdminHora(source) then
        TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = 'Sin permisos.' })
        return
    end

    local h = tonumber(args[1])
    local m = tonumber(args[2]) or 0

    if not h or h < 0 or h > 23 then
        local uso = 'Uso: /hora [0-23] [minutos]'
        if source == 0 then print(uso)
        else TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = uso }) end
        return
    end

    horaActual   = h
    minutoActual = m

    TriggerClientEvent('lrp_core:setTiempo', -1, horaActual, minutoActual)

    local msg = ('Hora del servidor: %02d:%02d'):format(horaActual, minutoActual)
    if source == 0 then print(msg)
    else TriggerClientEvent('ox_lib:notify', source, { type = 'success', description = msg }) end
end, false)
