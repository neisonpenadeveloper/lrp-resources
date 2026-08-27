-- ─────────────────────────────────────────────────────────────
-- Trabajo de repartidor de pizza -- en equipo (1-2 jugadores, mismo
-- sistema de invitación que lrp_basura). El servidor lleva su propio
-- registro del turno (qué puntos hay que entregar, cuáles ya se
-- entregaron, quién está en el equipo) -- el cliente nunca decide el
-- pago ni "cuántas entregas hubo".
-- ─────────────────────────────────────────────────────────────

-- player.name SIEMPRE es nil en los objetos OxPlayer de esta versión de
-- ox_core -- hay que consultar el nombre a la base de datos.
local function nombreDePersonaje(charId)
    local fila = MySQL.query.await('SELECT firstname, lastname FROM characters WHERE charId = ?', { charId })
    return (fila and fila[1]) and (fila[1].firstname .. ' ' .. fila[1].lastname) or 'Desconocido'
end

local function distanciaEntreJugadores(srcA, srcB)
    local pedA, pedB = GetPlayerPed(srcA), GetPlayerPed(srcB)
    if pedA == 0 or pedB == 0 then return math.huge end
    return #(GetEntityCoords(pedA) - GetEntityCoords(pedB))
end

local function distanciaDeJugadorACoords(src, coords)
    local ped = GetPlayerPed(src)
    if ped == 0 then return math.huge end
    return #(GetEntityCoords(ped) - coords)
end

local function distanciaAlVehiculo(src, veh)
    local ped = GetPlayerPed(src)
    if ped == 0 then return math.huge end
    return #(GetEntityCoords(ped) - GetEntityCoords(veh))
end

-- equiposFormando[liderSrc] = { tamano, miembros = {liderSrc, ...}, expira }
-- invitacionesPendientes[targetSrc] = { liderSrc, expira }
-- turnosActivos[liderSrc]  = { miembros, entregas = {{coords, entregada}},
--                               motoNetId, inicio, ultimaEntrega }
-- jugadorEnTurno[src] = liderSrc
local equiposFormando        = {}
local invitacionesPendientes = {}
local turnosActivos          = {}
local jugadorEnTurno         = {}

local function limpiarFormacionExpirada(liderSrc)
    local equipo = equiposFormando[liderSrc]
    if equipo and os.time() > equipo.expira then
        equiposFormando[liderSrc] = nil
    end
end

-- Elige N puntos ÚNICOS (sin repetir) del pool de Config.PuntosEntrega.
local function elegirPuntos(cantidad)
    local pool = {}
    for i, c in ipairs(Config.PuntosEntrega) do pool[i] = c end

    local elegidos = {}
    for _ = 1, math.min(cantidad, #pool) do
        local idx = math.random(1, #pool)
        table.insert(elegidos, { coords = pool[idx], entregada = false })
        table.remove(pool, idx)
    end
    return elegidos
end

local function crearTurno(liderSrc, miembros)
    -- Siempre los 5 puntos de Config.PuntosEntrega, solo o en pareja.
    turnosActivos[liderSrc] = {
        miembros      = miembros,
        entregas      = elegirPuntos(#Config.PuntosEntrega),
        motoNetId     = nil,
        inicio        = os.time(),
        ultimaEntrega = 0,
    }
    for _, miembroSrc in ipairs(miembros) do
        jugadorEnTurno[miembroSrc] = liderSrc
    end
end

-- El jugador elige tamaño de equipo. 1 = crea el turno directo (solo, sin
-- invitar a nadie). 2 = abre la etapa de invitar, devuelve la lista de
-- jugadores MUY cerca para elegir.
lib.callback.register('lrp_pizza:elegirTamano', function(source, tamano)
    local src    = source
    local player = Ox.GetPlayer(src)
    if not player then return nil end
    if jugadorEnTurno[src] or equiposFormando[src] then return nil end
    tamano = tonumber(tamano)
    if not tamano or tamano < 1 or tamano > 2 then return nil end

    if tamano == 1 then
        crearTurno(src, { src })
        local coordsList = {}
        for _, e in ipairs(turnosActivos[src].entregas) do table.insert(coordsList, e.coords) end
        return { solo = true, puntos = coordsList }
    end

    equiposFormando[src] = { tamano = tamano, miembros = { src }, expira = os.time() + Config.TiempoFormacion }

    local cercanos = {}
    for _, otro in ipairs(GetPlayers()) do
        otro = tonumber(otro)
        if otro ~= src and not jugadorEnTurno[otro] and not equiposFormando[otro] then
            if distanciaEntreJugadores(src, otro) <= Config.RadioInvitar then
                local otroPlayer = Ox.GetPlayer(otro)
                if otroPlayer then
                    table.insert(cercanos, { src = otro, nombre = nombreDePersonaje(otroPlayer.charId) })
                end
            end
        end
    end

    return { solo = false, cercanos = cercanos }
end)

RegisterNetEvent('lrp_pizza:invitar')
AddEventHandler('lrp_pizza:invitar', function(targetSrc)
    local src = source
    targetSrc = tonumber(targetSrc)
    limpiarFormacionExpirada(src)

    local equipo = equiposFormando[src]
    if not equipo then return end
    if #equipo.miembros >= equipo.tamano then return end
    if not targetSrc or not GetPlayerName(targetSrc) then return end
    if jugadorEnTurno[targetSrc] or invitacionesPendientes[targetSrc] then return end
    if distanciaEntreJugadores(src, targetSrc) > Config.RadioInvitar then
        return lib.notify(src, { type = 'error', description = 'Esa persona ya no está cerca.' })
    end

    local player = Ox.GetPlayer(src)
    if not player then return end

    invitacionesPendientes[targetSrc] = { liderSrc = src, expira = os.time() + Config.TiempoInvitacion }
    TriggerClientEvent('lrp_pizza:invitacion', targetSrc, nombreDePersonaje(player.charId))
    lib.notify(src, { type = 'inform', description = 'Invitación enviada, esperando respuesta.' })
end)

RegisterNetEvent('lrp_pizza:responderInvitacion')
AddEventHandler('lrp_pizza:responderInvitacion', function(acepta)
    local src    = source
    local invite = invitacionesPendientes[src]
    if not invite then return end
    invitacionesPendientes[src] = nil
    if invite.expira < os.time() then return end

    local liderSrc = invite.liderSrc
    local equipo    = equiposFormando[liderSrc]
    if not equipo then
        return lib.notify(src, { type = 'error', description = 'Ese equipo ya no existe.' })
    end

    if not acepta then
        return lib.notify(liderSrc, { type = 'error', description = 'Rechazaron la invitación al equipo.' })
    end

    if jugadorEnTurno[src] or #equipo.miembros >= equipo.tamano then
        return lib.notify(src, { type = 'error', description = 'El equipo ya se completó.' })
    end

    table.insert(equipo.miembros, src)
    local player = Ox.GetPlayer(src)
    lib.notify(liderSrc, { type = 'success', description = (player and nombreDePersonaje(player.charId) or 'Alguien') .. ' se unió al equipo.' })

    if #equipo.miembros >= equipo.tamano then
        equiposFormando[liderSrc] = nil
        crearTurno(liderSrc, equipo.miembros)

        local coordsList = {}
        for _, e in ipairs(turnosActivos[liderSrc].entregas) do table.insert(coordsList, e.coords) end

        TriggerClientEvent('lrp_pizza:equipoCompleto', liderSrc, coordsList)
        for _, miembroSrc in ipairs(equipo.miembros) do
            if miembroSrc ~= liderSrc then
                TriggerClientEvent('lrp_pizza:puntosDeEntrega', miembroSrc, coordsList)
                lib.notify(miembroSrc, { type = 'success', description = 'Equipo completo -- esperá a que el líder saque la moto.' })
            end
        end
    end
end)

-- Se valida que la moto sea de verdad (modelo correcto + el líder sentado
-- de conductor ahí) antes de aceptarla como la moto del turno.
RegisterNetEvent('lrp_pizza:motoLista')
AddEventHandler('lrp_pizza:motoLista', function(vehNetId)
    local src   = source
    local turno = turnosActivos[src]
    if not turno then return end
    if turno.motoNetId then return end

    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    if not DoesEntityExist(veh) then return end
    if GetEntityModel(veh) ~= GetHashKey(Config.Moto) then return end
    if GetPedInVehicleSeat(veh, -1) ~= GetPlayerPed(src) then return end

    turno.motoNetId = vehNetId
end)

-- Cualquier MIEMBRO del equipo puede entregar (no solo el líder). Se
-- valida índice real, no entregada todavía, distancia real al punto y a
-- la propia moto.
RegisterNetEvent('lrp_pizza:entregarPizza')
AddEventHandler('lrp_pizza:entregarPizza', function(indice)
    local src      = source
    local liderSrc = jugadorEnTurno[src]
    local turno    = liderSrc and turnosActivos[liderSrc]
    if not turno or not turno.motoNetId then return end

    indice = tonumber(indice)
    local entrega = indice and turno.entregas[indice]
    if not entrega or entrega.entregada then return end

    local ahora = GetGameTimer()
    if ahora - turno.ultimaEntrega < 900 then return end
    turno.ultimaEntrega = ahora

    if distanciaDeJugadorACoords(src, entrega.coords) > 5.0 then return end

    local veh = NetworkGetEntityFromNetworkId(turno.motoNetId)
    if not DoesEntityExist(veh) then return end
    if distanciaAlVehiculo(src, veh) > 15.0 then return end

    entrega.entregada = true

    local restantes = 0
    for _, e in ipairs(turno.entregas) do
        if not e.entregada then restantes = restantes + 1 end
    end

    for _, miembroSrc in ipairs(turno.miembros) do
        TriggerClientEvent('lrp_pizza:pizzaEntregada', miembroSrc, indice, restantes)
    end
end)

-- Cancelar el trabajo (2026-07-20, pedido del usuario) -- disponible en
-- cualquier momento -- borra la moto y NO paga absolutamente nada. Solo
-- el LÍDER puede cancelar (la moto es suya).
RegisterNetEvent('lrp_pizza:cancelarTrabajo')
AddEventHandler('lrp_pizza:cancelarTrabajo', function()
    local src   = source
    local turno = turnosActivos[src]
    if not turno then return end
    turnosActivos[src] = nil

    for _, miembroSrc in ipairs(turno.miembros) do
        jugadorEnTurno[miembroSrc] = nil
        TriggerClientEvent('lrp_pizza:turnoFinalizado', miembroSrc)
        if miembroSrc ~= src then
            lib.notify(miembroSrc, { type = 'error', description = 'El líder canceló el trabajo -- no se cobró nada.' })
        end
    end

    if turno.motoNetId then
        local veh = NetworkGetEntityFromNetworkId(turno.motoNetId)
        if DoesEntityExist(veh) then DeleteEntity(veh) end
        TriggerClientEvent('lrp_pizza:borrarMoto', -1, turno.motoNetId)
    end

    lib.notify(src, { type = 'inform', description = 'Trabajo cancelado -- no se cobró nada.' })
end)

-- Solo el LÍDER puede terminar el turno (la moto es suya), y tiene que
-- estar cerca de la pizzería de verdad. Reparte la plata en partes
-- iguales entre los miembros TODAVÍA conectados.
RegisterNetEvent('lrp_pizza:terminarTrabajo')
AddEventHandler('lrp_pizza:terminarTrabajo', function()
    local src   = source
    local turno = turnosActivos[src]
    if not turno then return end
    if distanciaDeJugadorACoords(src, Config.PuntoTrabajo) > Config.RadioPuntoTrabajo + 3.0 then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar en la pizzería para cobrar.' })
    end

    turnosActivos[src] = nil
    for _, miembroSrc in ipairs(turno.miembros) do
        jugadorEnTurno[miembroSrc] = nil
        TriggerClientEvent('lrp_pizza:turnoFinalizado', miembroSrc)
    end

    local entregadas = 0
    for _, e in ipairs(turno.entregas) do
        if e.entregada then entregadas = entregadas + 1 end
    end

    local factorDanio = 1.0
    local veh = turno.motoNetId and NetworkGetEntityFromNetworkId(turno.motoNetId)
    if veh and DoesEntityExist(veh) then
        local salud = (GetVehicleBodyHealth(veh) + GetVehicleEngineHealth(veh)) / 2
        factorDanio = math.max(Config.FactorDanioMinimo, salud / 1000)
        DeleteEntity(veh)
        TriggerClientEvent('lrp_pizza:borrarMoto', -1, turno.motoNetId)
    end

    if entregadas <= 0 then
        return lib.notify(src, { type = 'error', description = 'No entregaron ninguna pizza, no hay nada que cobrar.' })
    end

    local dineroTotal = math.floor(entregadas * Config.PagoPorEntrega * factorDanio)

    local presentes = {}
    for _, miembroSrc in ipairs(turno.miembros) do
        if Ox.GetPlayer(miembroSrc) then table.insert(presentes, miembroSrc) end
    end
    if #presentes == 0 then return end

    local parte = math.floor(dineroTotal / #presentes)

    for _, miembroSrc in ipairs(presentes) do
        local player = Ox.GetPlayer(miembroSrc)
        MySQL.update.await(
            'UPDATE accounts SET balance = balance + ? WHERE owner = ? AND isDefault = 1',
            { parte, player.charId }
        )
        exports['minimal-hud']:actualizarDinero(miembroSrc, player.charId)

        local descripcion = #presentes > 1
            and ('Equipo: %d pizzas -- te tocaron $%s.'):format(entregadas, exports['lrp_core']:formatearDinero(parte))
            or ('Entregaste %d pizzas -- ganaste $%s.'):format(entregadas, exports['lrp_core']:formatearDinero(parte))
        if factorDanio < 1.0 then
            descripcion = descripcion .. (' (-%d%% por daño de la moto)'):format(math.floor((1 - factorDanio) * 100))
        end

        lib.notify(miembroSrc, { type = 'success', title = 'Turno terminado', description = descripcion })
    end
end)

-- Limpieza de desconexión: mismo criterio que lrp_basura.
AddEventHandler('playerDropped', function()
    local src = source

    if turnosActivos[src] then
        local turno = turnosActivos[src]
        turnosActivos[src] = nil
        for _, miembroSrc in ipairs(turno.miembros) do
            jugadorEnTurno[miembroSrc] = nil
            if miembroSrc ~= src then
                lib.notify(miembroSrc, { type = 'error', description = 'El líder del equipo se desconectó -- turno cancelado.' })
                TriggerClientEvent('lrp_pizza:turnoFinalizado', miembroSrc)
            end
        end
        if turno.motoNetId then
            local veh = NetworkGetEntityFromNetworkId(turno.motoNetId)
            if DoesEntityExist(veh) then DeleteEntity(veh) end
            TriggerClientEvent('lrp_pizza:borrarMoto', -1, turno.motoNetId)
        end
    elseif jugadorEnTurno[src] then
        local liderSrc = jugadorEnTurno[src]
        jugadorEnTurno[src] = nil
        local turno = turnosActivos[liderSrc]
        if turno then
            for i, m in ipairs(turno.miembros) do
                if m == src then table.remove(turno.miembros, i) break end
            end
        end
    end

    equiposFormando[src] = nil
    invitacionesPendientes[src] = nil
end)
