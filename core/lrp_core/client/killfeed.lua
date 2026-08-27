-- ─────────────────────────────────────────────────────────────
-- Killfeed -- reporta a lrp_logs quién mató a quién y con qué (canal de
-- Discord SEPARADO al de dinero, ver lrp_logs/server/config.lua).
--
-- BUG encontrado y corregido (2026-08-09): un jugador reportó una muerte
-- real por un tiro en la cabeza que salió en el log como "Caída". Causa
-- real: `ox_core/dist/client.js` (OnPlayerDeath) NO detecta la muerte al
-- instante -- la revisa en un `setInterval` propio cada 200ms. En esos
-- hasta 200ms, el cuerpo cae al piso por el ragdoll de la propia muerte,
-- y GTA a veces PISA la causa real (`GetPedCauseOfDeath`) con la caída,
-- antes de que ox_core (y nosotros, enganchados a su evento) lleguemos a
-- leerla. El comentario viejo de acá ("en ese instante todavía devuelven
-- info válida") estaba mal -- no es instantáneo, tiene ese hueco de
-- hasta 200ms.
--
-- Fix: un hilo PROPIO, mucho más rápido (cada frame, no cada 200ms), que
-- detecta la transición a "muriendo" apenas pasa y captura
-- GetPedSourceOfDeath/GetPedCauseOfDeath ahí mismo -- mucho antes de que
-- el ragdoll tenga tiempo de caer y pisar el dato. Cuando después llega
-- el evento 'ox:playerDeath' de ox_core (con su demora de siempre), se
-- usa lo ya capturado en vez de volver a preguntarle al native en ese
-- momento más tardío (y ya posiblemente corrupto).
-- ─────────────────────────────────────────────────────────────
local capturado      = nil   -- { ped, atacante, causaHash } del último "muriendo" detectado
local yaEstabaMuriendo = false

CreateThread(function()
    while true do
        local ped       = PlayerPedId()
        local muriendo  = IsPedDeadOrDying(ped, true)

        if muriendo and not yaEstabaMuriendo then
            capturado = {
                ped       = ped,
                atacante  = GetPedSourceOfDeath(ped),
                causaHash = GetPedCauseOfDeath(ped),
            }
        end
        yaEstabaMuriendo = muriendo

        Wait(0)
    end
end)

RegisterNetEvent('ox:playerDeath', function()
    local ped = PlayerPedId()

    -- Preferir lo capturado por nuestro hilo (más rápido, más confiable)
    -- -- si por algún motivo no hay nada capturado para ESTE ped en
    -- particular (ej. el recurso recién arrancó), se cae al native
    -- directo como red de seguridad, aunque puede venir ya contaminado.
    local atacante, causaHash
    if capturado and capturado.ped == ped then
        atacante  = capturado.atacante
        causaHash = capturado.causaHash
    else
        atacante  = GetPedSourceOfDeath(ped)
        causaHash = GetPedCauseOfDeath(ped)
    end

    local fueSuicidio      = false
    local atacanteEsJugador = false
    local atacanteServerId  = nil
    local fueVehiculo      = false
    local fueNpc           = false
    local huboLineaDeVista = nil -- nil = no aplica (no fue jugador-vs-jugador)

    if not atacante or atacante == 0 then
        -- sin entidad (caída, ahogo, fuego, desangrado, etc.) -- queda
        -- como "desconocido/ambiental", solo se reporta la causa
    elseif atacante == ped then
        fueSuicidio = true
    elseif IsPedAPlayer(atacante) then
        atacanteEsJugador = true
        atacanteServerId  = GetPlayerServerId(NetworkGetPlayerIndexFromPed(atacante))

        -- Parte 2 del pedido de seguridad (2026-08-09) -- chequeo de
        -- línea de vista entre la víctima (yo, en este momento) y el
        -- atacante, justo al morir. El SERVIDOR no puede hacer esto (no
        -- tiene el mundo/colisión cargado, StartShapeTestLosProbe es un
        -- native de CLIENTE) -- por eso se calcula acá, del lado de la
        -- víctima, y se manda el resultado. Flags 27 = mundo(1) +
        -- vehículos(2) + objetos(8) + agua(16), A PROPÓSITO sin peds(4)
        -- -- un jugador/NPC parado en el medio no cuenta como "sin línea
        -- de vista" (da falsos positivos todo el tiempo en peleas
        -- grupales), solo geometría sólida real (paredes, autos, etc.).
        if DoesEntityExist(atacante) then
            -- BUG corregido (2026-08-09, mismo día que se agregó): el
            -- shape test es ASÍNCRONO -- pedirle el resultado apenas
            -- arrancado (sin esperar) devuelve el estado "todavía
            -- procesando", no el resultado real -- en la práctica esto
            -- daba `huboLineaDeVista = true` casi siempre, sin importar
            -- si había pared en el medio o no. Hay que esperar (Wait(0),
            -- un frame a la vez) hasta que el primer valor devuelto deje
            -- de ser 1 ("en progreso") antes de leer el resto.
            local miCoords = GetEntityCoords(ped) + vector3(0.0, 0.0, 0.5)
            local suCoords = GetEntityCoords(atacante) + vector3(0.0, 0.0, 0.5)
            local rayo = StartShapeTestLosProbe(miCoords.x, miCoords.y, miCoords.z, suCoords.x, suCoords.y, suCoords.z, 27, ped, 0)

            local estado, chocoAlgo = GetShapeTestResult(rayo)
            local intentos = 0
            while estado == 1 and intentos < 10 do
                Wait(0)
                estado, chocoAlgo = GetShapeTestResult(rayo)
                intentos = intentos + 1
            end

            huboLineaDeVista = chocoAlgo == 0
        end
    elseif IsEntityAVehicle(atacante) then
        fueVehiculo = true
    elseif IsEntityAPed(atacante) then
        fueNpc = true
    end

    TriggerServerEvent('lrp_logs:reportarMuerte', atacanteServerId, atacanteEsJugador, causaHash, fueSuicidio, fueVehiculo, fueNpc, huboLineaDeVista)
end)
