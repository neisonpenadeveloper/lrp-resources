-- ─────────────────────────────────────────────────────────────
-- Trabajo de basurero -- en equipo (1 a 3 jugadores, 2026-07-20).
-- Sigue el mismo principio de seguridad de siempre: el servidor lleva su
-- PROPIO registro de "turno activo" (por EQUIPO, no por jugador suelto)
-- -- el cliente nunca decide cuánto se cobra, ni cuántas bolsas "hubo".
--
-- AUDITORÍA DE SEGURIDAD (2026-07-20, pedida por el usuario) -- se
-- encontraron y corrigieron acá mismo:
--
-- 1) BUG FUNCIONAL: el modo "Trabajo solitario" nunca creaba una entrada
--    en `turnosActivos` -- el turno quedaba completamente roto (nunca
--    llegaba ninguna zona, nunca se podía cobrar). Fix: ahora crea el
--    turno igual que un equipo completo, solo que con un único miembro.
--
-- 2) BUG DE SEGURIDAD: 'camionListo' guardaba CUALQUIER netId que
--    mandara el cliente como "el camión del turno", sin validar nada --
--    un cliente modificado podía apuntar a cualquier vehículo (ni
--    siquiera un camión de basura) y usarlo para el resto del turno. Fix:
--    se valida que el vehículo exista, sea del modelo correcto
--    (Config.Camion) y que el LÍDER esté sentado de conductor ahí mismo.
--
-- 3) BUG DE SEGURIDAD (el más grave): 'depositarBolsa' no validaba que el
--    jugador hubiera recogido una bolsa de verdad -- se podía disparar el
--    evento directo, sin pasar nunca por la zona de recolección, y cobrar
--    bolsas que nunca existieron. Fix: nuevo callback 'recogerBolsa' que
--    valida distancia real a la zona activa y marca la bolsa como
--    "reclamada" por ESE jugador (server-side) -- 'depositarBolsa' ahora
--    exige que coincida con quien la reclamó. También evita que dos
--    miembros reclamen la misma bolsa a la vez.
--
-- 4) BUG DE SEGURIDAD: 'terminarTurno' no validaba que el líder estuviera
--    cerca del depósito -- se podía cobrar desde cualquier parte del
--    mapa. Fix: chequeo de distancia a Config.PuntoTrabajo.
-- ─────────────────────────────────────────────────────────────

-- player.name SIEMPRE es nil en los objetos OxPlayer de esta versión de
-- ox_core -- hay que consultar el nombre a la base de datos (mismo patrón
-- ya usado en lrp_police/server/main.lua).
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
-- turnosActivos[liderSrc]  = { miembros, bolsasRecolectadas, totalZonas,
--                               vehNetId, zonaActual (coords),
--                               bolsaClaimadaPor (src o nil), inicio,
--                               ultimoDeposito }
-- jugadorEnTurno[src] = liderSrc  -- para ubicar el turno de CUALQUIER
--                                    miembro (no solo el líder) rápido.
local equiposFormando        = {}
local invitacionesPendientes = {}
local turnosActivos          = {}
local jugadorEnTurno         = {}

local RADIO_INVITAR     = 10.0
local TIEMPO_FORMACION  = 90   -- segundos que dura abierta la formación de equipo
local TIEMPO_INVITACION = 30   -- segundos que tiene el invitado para responder

local function limpiarFormacionExpirada(liderSrc)
    local equipo = equiposFormando[liderSrc]
    if equipo and os.time() > equipo.expira then
        equiposFormando[liderSrc] = nil
    end
end

local function crearTurno(liderSrc, miembros, tamano)
    turnosActivos[liderSrc] = {
        miembros           = miembros,
        bolsasRecolectadas = 0,
        totalZonas         = tamano,
        vehNetId           = nil,
        zonaActual         = nil,
        bolsaClaimadaPor   = nil,
        inicio             = os.time(),
        ultimoDeposito     = 0,
    }
    for _, miembroSrc in ipairs(miembros) do
        jugadorEnTurno[miembroSrc] = liderSrc
    end
end

-- El jugador elige tamaño de equipo. 1 = crea el turno directo (solo, sin
-- invitar a nadie). 2 o 3 = abre la etapa de invitar, devuelve la lista
-- de jugadores MUY cerca para elegir.
lib.callback.register('lrp_basura:elegirTamano', function(source, tamano)
    local src    = source
    local player = Ox.GetPlayer(src)
    if not player then return nil end
    if jugadorEnTurno[src] or equiposFormando[src] then return nil end -- ya está en algo
    tamano = tonumber(tamano)
    if not tamano or tamano < 1 or tamano > 3 then return nil end

    if tamano == 1 then
        crearTurno(src, { src }, 1)
        return { solo = true }
    end

    equiposFormando[src] = { tamano = tamano, miembros = { src }, expira = os.time() + TIEMPO_FORMACION }

    local cercanos = {}
    for _, otro in ipairs(GetPlayers()) do
        otro = tonumber(otro)
        if otro ~= src and not jugadorEnTurno[otro] and not equiposFormando[otro] then
            if distanciaEntreJugadores(src, otro) <= RADIO_INVITAR then
                local otroPlayer = Ox.GetPlayer(otro)
                if otroPlayer then
                    table.insert(cercanos, { src = otro, nombre = nombreDePersonaje(otroPlayer.charId) })
                end
            end
        end
    end

    return { solo = false, cercanos = cercanos }
end)

RegisterNetEvent('lrp_basura:invitar')
AddEventHandler('lrp_basura:invitar', function(targetSrc)
    local src = source
    targetSrc = tonumber(targetSrc)
    limpiarFormacionExpirada(src)

    local equipo = equiposFormando[src]
    if not equipo then return end
    if #equipo.miembros >= equipo.tamano then return end
    if not targetSrc or not GetPlayerName(targetSrc) then return end
    if jugadorEnTurno[targetSrc] or invitacionesPendientes[targetSrc] then return end
    if distanciaEntreJugadores(src, targetSrc) > RADIO_INVITAR then
        return lib.notify(src, { type = 'error', description = 'Esa persona ya no está cerca.' })
    end

    local player = Ox.GetPlayer(src)
    if not player then return end

    invitacionesPendientes[targetSrc] = { liderSrc = src, expira = os.time() + TIEMPO_INVITACION }
    TriggerClientEvent('lrp_basura:invitacion', targetSrc, nombreDePersonaje(player.charId))
    lib.notify(src, { type = 'inform', description = 'Invitación enviada, esperando respuesta.' })
end)

RegisterNetEvent('lrp_basura:responderInvitacion')
AddEventHandler('lrp_basura:responderInvitacion', function(acepta)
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
        -- Equipo completo -- se convierte en turno activo. El camión lo
        -- spawnea el LÍDER (evento aparte, ver más abajo) apenas reciba
        -- este aviso.
        equiposFormando[liderSrc] = nil
        crearTurno(liderSrc, equipo.miembros, equipo.tamano)

        TriggerClientEvent('lrp_basura:equipoCompleto', liderSrc)
        for _, miembroSrc in ipairs(equipo.miembros) do
            if miembroSrc ~= liderSrc then
                lib.notify(miembroSrc, { type = 'success', description = 'Equipo completo -- esperá a que el líder saque el camión.' })
            end
        end
    end
end)

-- El líder ya spawneó el camión (client) -- se VALIDA que sea de verdad
-- (modelo correcto + el líder sentado de conductor) antes de aceptarlo
-- como el camión del turno, y se manda la primera zona a TODOS los
-- miembros.
RegisterNetEvent('lrp_basura:camionListo')
AddEventHandler('lrp_basura:camionListo', function(vehNetId)
    local src   = source
    local turno = turnosActivos[src]
    if not turno then return end -- solo el líder puede disparar esto (turnosActivos está indexado por líder)
    if turno.vehNetId then return end -- ya se registró un camión, no se puede pisar

    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    if not DoesEntityExist(veh) then return end
    if GetEntityModel(veh) ~= GetHashKey(Config.Camion) then return end
    if GetPedInVehicleSeat(veh, -1) ~= GetPlayerPed(src) then return end

    turno.vehNetId = vehNetId

    local centro = Config.ZonasCentro[math.random(1, #Config.ZonasCentro)]
    turno.zonaActual       = centro
    turno.bolsaClaimadaPor = nil

    for _, miembroSrc in ipairs(turno.miembros) do
        TriggerClientEvent('lrp_basura:nuevaZona', miembroSrc, centro, vehNetId, turno.totalZonas)
    end
end)

-- Recoger la bolsa -- valida distancia real a la zona activa del turno y
-- que nadie más la haya reclamado ya. Devuelve true/false (callback, para
-- que el cliente sepa si de verdad puede quedarse con el prop o no).
lib.callback.register('lrp_basura:recogerBolsa', function(source)
    local src      = source
    local liderSrc = jugadorEnTurno[src]
    local turno    = liderSrc and turnosActivos[liderSrc]
    if not turno or not turno.zonaActual then return false end
    if turno.bolsaClaimadaPor then return false end -- ya la agarró otro miembro

    if distanciaDeJugadorACoords(src, turno.zonaActual) > 3.0 then return false end

    turno.bolsaClaimadaPor = src
    return true
end)

-- Cualquier MIEMBRO del equipo puede depositar (no solo el líder) -- pero
-- solo si ÉL fue quien reclamó la bolsa de esta zona.
RegisterNetEvent('lrp_basura:depositarBolsa')
AddEventHandler('lrp_basura:depositarBolsa', function()
    local src      = source
    local liderSrc = jugadorEnTurno[src]
    local turno    = liderSrc and turnosActivos[liderSrc]
    if not turno or not turno.vehNetId then return end
    if turno.bolsaClaimadaPor ~= src then return end

    local ahora = GetGameTimer()
    if ahora - turno.ultimoDeposito < 900 then return end
    turno.ultimoDeposito = ahora

    local veh = NetworkGetEntityFromNetworkId(turno.vehNetId)
    if not DoesEntityExist(veh) then return end
    if distanciaAlVehiculo(src, veh) > 10.0 then return end

    turno.bolsaClaimadaPor   = nil
    turno.bolsasRecolectadas = math.min(turno.bolsasRecolectadas + 1, turno.totalZonas)

    if turno.bolsasRecolectadas >= turno.totalZonas then
        turno.zonaActual = nil
        for _, miembroSrc in ipairs(turno.miembros) do
            TriggerClientEvent('lrp_basura:zonaCompleta', miembroSrc)
        end
    else
        local centro = Config.ZonasCentro[math.random(1, #Config.ZonasCentro)]
        turno.zonaActual = centro
        for _, miembroSrc in ipairs(turno.miembros) do
            TriggerClientEvent('lrp_basura:nuevaZona', miembroSrc, centro, turno.vehNetId, turno.totalZonas)
        end
    end
end)

-- Cancelar el trabajo (2026-07-20, pedido del usuario) -- disponible en
-- cualquier momento (no hace falta haber juntado nada, ni estar en el
-- depósito) -- borra el camión y NO paga absolutamente nada. Solo el
-- LÍDER puede cancelar (el camión es suyo).
RegisterNetEvent('lrp_basura:cancelarTurno')
AddEventHandler('lrp_basura:cancelarTurno', function()
    local src   = source
    local turno = turnosActivos[src]
    if not turno then return end
    turnosActivos[src] = nil

    for _, miembroSrc in ipairs(turno.miembros) do
        jugadorEnTurno[miembroSrc] = nil
        TriggerClientEvent('lrp_basura:turnoFinalizado', miembroSrc)
        if miembroSrc ~= src then
            lib.notify(miembroSrc, { type = 'error', description = 'El líder canceló el trabajo -- no se cobró nada.' })
        end
    end

    if turno.vehNetId then
        local veh = NetworkGetEntityFromNetworkId(turno.vehNetId)
        if DoesEntityExist(veh) then DeleteEntity(veh) end
        TriggerClientEvent('lrp_basura:borrarCamion', -1, turno.vehNetId)
    end

    lib.notify(src, { type = 'inform', description = 'Trabajo cancelado -- no se cobró nada.' })
end)

-- Solo el LÍDER puede terminar el turno (el camión es suyo), y tiene que
-- estar cerca del depósito de verdad. Reparte la plata en partes iguales
-- entre todos los miembros TODAVÍA conectados.
RegisterNetEvent('lrp_basura:terminarTurno')
AddEventHandler('lrp_basura:terminarTurno', function()
    local src   = source
    local turno = turnosActivos[src]
    if not turno then return end
    if distanciaDeJugadorACoords(src, Config.PuntoTrabajo) > Config.RadioPuntoTrabajo + 3.0 then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar en el depósito para cobrar.' })
    end

    turnosActivos[src] = nil
    for _, miembroSrc in ipairs(turno.miembros) do
        jugadorEnTurno[miembroSrc] = nil
        -- Avisa a TODOS los miembros (no solo al líder) para que sus
        -- clientes se reseteen -- sin esto, un miembro que no es el líder
        -- se quedaba con `trabajoIniciado` pegado en true para siempre.
        TriggerClientEvent('lrp_basura:turnoFinalizado', miembroSrc)
    end

    local factorDanio = 1.0
    local veh = turno.vehNetId and NetworkGetEntityFromNetworkId(turno.vehNetId)
    if veh and DoesEntityExist(veh) then
        local salud = (GetVehicleBodyHealth(veh) + GetVehicleEngineHealth(veh)) / 2
        factorDanio = math.max(Config.FactorDanioMinimo, salud / 1000)
        DeleteEntity(veh)

        -- El borrado server-side solo no era 100% confiable con jugadores
        -- realmente montados arriba (la propiedad de red del vehículo a
        -- veces queda del lado del cliente que está adentro, no del
        -- servidor). Mismo fix ya probado con lrp_carlock: avisar a TODOS
        -- los clientes para que cada uno lo borre también por su cuenta.
        TriggerClientEvent('lrp_basura:borrarCamion', -1, turno.vehNetId)
    end

    if turno.bolsasRecolectadas <= 0 then
        return lib.notify(src, { type = 'error', description = 'No juntaron ninguna bolsa, no hay nada que cobrar.' })
    end

    local dineroTotal = 0
    for _ = 1, turno.bolsasRecolectadas do
        dineroTotal = dineroTotal + math.random(Config.PagoPorBolsa.min, Config.PagoPorBolsa.max)
    end
    dineroTotal = math.floor(dineroTotal * factorDanio)

    -- Reparto en partes iguales -- solo entre miembros TODAVÍA conectados
    -- (si alguien se desconectó a mitad de turno, no cobra, ver
    -- playerDropped más abajo, pero el resto del equipo sí sigue de pie).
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
            and ('Equipo: %d bolsas -- te tocaron $%s.'):format(turno.bolsasRecolectadas, exports['lrp_core']:formatearDinero(parte))
            or ('Juntaste %d bolsas -- ganaste $%s.'):format(turno.bolsasRecolectadas, exports['lrp_core']:formatearDinero(parte))
        if factorDanio < 1.0 then
            descripcion = descripcion .. (' (-%d%% por daño del camión)'):format(math.floor((1 - factorDanio) * 100))
        end

        lib.notify(miembroSrc, { type = 'success', title = 'Turno terminado', description = descripcion })
    end
end)

-- Limpieza de desconexión:
--   - Si se desconecta el LÍDER: se cancela el turno entero (nadie más
--     puede terminarlo ni cobrar, el camión es suyo) -- se borra el
--     camión y se avisa a los demás.
--   - Si se desconecta un miembro cualquiera: sigue el turno con el
--     resto, solo se lo saca de la lista (y se libera la bolsa si la
--     tenía reclamada, para que no quede bloqueada para siempre).
--   - También limpia equipos todavía en formación (invitando gente).
AddEventHandler('playerDropped', function()
    local src = source

    if turnosActivos[src] then
        local turno = turnosActivos[src]
        turnosActivos[src] = nil
        for _, miembroSrc in ipairs(turno.miembros) do
            jugadorEnTurno[miembroSrc] = nil
            if miembroSrc ~= src then
                lib.notify(miembroSrc, { type = 'error', description = 'El líder del equipo se desconectó -- turno cancelado.' })
                TriggerClientEvent('lrp_basura:turnoFinalizado', miembroSrc)
            end
        end
        if turno.vehNetId then
            local veh = NetworkGetEntityFromNetworkId(turno.vehNetId)
            if DoesEntityExist(veh) then DeleteEntity(veh) end
            TriggerClientEvent('lrp_basura:borrarCamion', -1, turno.vehNetId)
        end
    elseif jugadorEnTurno[src] then
        local liderSrc = jugadorEnTurno[src]
        jugadorEnTurno[src] = nil
        local turno = turnosActivos[liderSrc]
        if turno then
            for i, m in ipairs(turno.miembros) do
                if m == src then table.remove(turno.miembros, i) break end
            end
            if turno.bolsaClaimadaPor == src then
                turno.bolsaClaimadaPor = nil
            end
        end
    end

    equiposFormando[src] = nil
    invitacionesPendientes[src] = nil
end)
