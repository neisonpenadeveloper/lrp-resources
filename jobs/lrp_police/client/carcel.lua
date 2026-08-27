-- ─────────────────────────────────────────────────────────────
-- Vive para el jugador que está CUMPLIENDO la condena: lo congela y le
-- muestra un temporizador en pantalla. El servidor es quien decide cuándo
-- se libera y a dónde se teletransporta (ver server/carcel.lua) -- acá
-- solo se refleja lo que el servidor ya decidió.
-- ─────────────────────────────────────────────────────────────

local enPrision = false

local function formatearMMSS(segundos)
    segundos = math.max(0, math.floor(segundos))
    return ('%02d:%02d'):format(segundos // 60, segundos % 60)
end

-- Texto dibujado nativo (no lib.showTextUI): en este build de ox_lib no
-- renderiza nada pese a llamarlo bien -- mismo hallazgo y mismo fix ya
-- aplicado en el panel del Jefe (client/jefe.lua).
local function mostrarAviso(texto)
    SetTextFont(4)
    SetTextScale(0.4, 0.4)
    SetTextColour(255, 255, 255, 215)
    SetTextOutline()
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString(texto)
    DrawText(0.5, 0.85)
end

-- El servidor manda los segundos de condena (no una hora absoluta): el
-- cliente de FiveM no tiene un os.time() confiable. La cuenta regresiva se
-- lleva con GetGameTimer() (reloj interno del juego, siempre disponible).
local function arrancarCondena(segundos)
    if enPrision then return end
    enPrision = true

    lib.notify({ type = 'error', description = 'Estás en prisión.', duration = 5000 })

    local inicio = GetGameTimer()

    CreateThread(function()
        while enPrision do
            local ped = PlayerPedId()

            DisableControlAction(0, 30,  true)  -- mover izq/der
            DisableControlAction(0, 31,  true)  -- mover adelante/atrás
            DisableControlAction(0, 36,  true)  -- agacharse
            DisableControlAction(0, 21,  true)  -- sprint
            DisableControlAction(0, 22,  true)  -- saltar
            DisableControlAction(0, 24,  true)  -- atacar / disparar
            DisableControlAction(0, 25,  true)  -- apuntar
            DisableControlAction(0, 37,  true)  -- rueda de armas
            DisableControlAction(0, 45,  true)  -- recargar
            DisableControlAction(0, 140, true)  -- melee ligero
            DisableControlAction(0, 141, true)  -- melee pesado
            DisableControlAction(0, 142, true)  -- melee alterno
            DisableControlAction(0, 263, true)  -- melee 1
            DisableControlAction(0, 264, true)  -- melee 2

            SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)

            local transcurridos = (GetGameTimer() - inicio) / 1000
            local restante = segundos - transcurridos
            mostrarAviso(('Tu condena finaliza en %s'):format(formatearMMSS(restante)))

            Wait(0)
        end
    end)
end

-- Disparador reactivo: cubre el caso en que el servidor escribe el state
-- bag DESPUÉS de que este cliente ya esté escuchando (condena nueva, con el
-- oficial en el mismo mapa, o reconexión donde este handler se registró
-- primero).
AddStateBagChangeHandler('enPrision', ('player:%s'):format(cache.serverId), function(_, _, value)
    if value and value > 0 then
        arrancarCondena(value)
    end
end)

-- Respaldo: si el servidor ya había escrito el state bag ANTES de que este
-- handler llegara a registrarse (puede pasar al reconectar -- el orden
-- exacto entre "el server reinicia la condena en ox:playerLoaded" y "este
-- recurso termina de cargar del lado del cliente" varía de una conexión a
-- otra), se revisa una vez el valor actual directamente, sin depender de
-- ningún evento.
CreateThread(function()
    Wait(1000)
    local valorActual = GetStateBagValue(('player:%s'):format(cache.serverId), 'enPrision')
    if valorActual and valorActual > 0 then
        arrancarCondena(valorActual)
    end
end)

RegisterNetEvent('lrp_police:liberarDePrision')
AddEventHandler('lrp_police:liberarDePrision', function(salida)
    enPrision = false

    local ped = PlayerPedId()
    SetEntityCoords(ped, salida.x, salida.y, salida.z, false, false, false, true)
    SetEntityHeading(ped, salida.h or 0.0)

    lib.notify({ type = 'success', description = 'Cumpliste tu condena. Quedás en libertad.', duration = 6000 })
end)
