local horaActual   = 22
local minutoActual = 0

-- Ciclo día/noche real: cada 2 segundos reales avanza 1 minuto de juego
-- (un día completo de 1440 min tarda ~48 min reales). Cada cliente lo
-- calcula localmente para no depender de que el servidor mande el reloj
-- cada minuto -- el servidor solo resincroniza cada tanto (ver server/time.lua)
-- para que nadie se desfase mucho, y de inmediato cuando un admin la cambia
-- con /hora.
local SEGUNDOS_POR_MINUTO_JUEGO = 2

-- Thread que sobreescribe el reloj de GTA cada 500ms
CreateThread(function()
    while true do
        NetworkOverrideClockTime(horaActual, minutoActual, 0)
        Wait(500)
    end
end)

-- Avanza el reloj local en tiempo real
CreateThread(function()
    while true do
        Wait(SEGUNDOS_POR_MINUTO_JUEGO * 1000)
        minutoActual = minutoActual + 1
        if minutoActual >= 60 then
            minutoActual = 0
            horaActual = (horaActual + 1) % 24
        end
    end
end)

-- El servidor envía la hora (al conectarse, al resincronizar, o cuando un admin la cambia)
RegisterNetEvent('lrp_core:setTiempo')
AddEventHandler('lrp_core:setTiempo', function(hora, minuto)
    horaActual   = hora
    minutoActual = minuto or 0
end)

-- Al cargar el recurso, pedir la hora actual al servidor
AddEventHandler('onClientResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    TriggerServerEvent('lrp_core:pedirTiempo')
end)
