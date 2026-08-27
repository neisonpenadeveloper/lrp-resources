-- ─────────────────────────────────────────────────────────────
-- Trabajo de camionero -- adaptado de "truckerjob" (Djonza, GitHub) a
-- ox_core. Diferencias respecto al original (ESX):
--   - Jugador identificado por character_id (Ox.GetPlayer), no license.
--   - La paga se deposita al BANCO por SQL directo, mismo patrón que el
--     sueldo de lrp_police/lrp_ems -- no por un ítem "cash" de ox_inventory.
--   - Se sacó el evento 'truckerjob:updatePlayerData' del original: dejaba
--     que el CLIENTE mandara nivel/experiencia/plata a mano sin validar
--     que fuera el dueño de esos datos -- un jugador podía ponerse a sí
--     mismo el nivel/plata que quisiera. No hacía falta para nada del
--     flujo real (nunca se llama desde el cliente), así que se eliminó
--     entero en vez de arreglarlo.
--   - Se sacó la tabla espejo `trucker_levels` (config duplicada en DB) --
--     Config.Niveles ya es la única fuente de verdad.
--   - Sistema de EQUIPO (2026-07-21, pedido del usuario): solo o en
--     pareja, con invitación a los jugadores cercanos (mismo patrón que
--     lrp_basura/lrp_pizza) -- el LÍDER elige la ruta y maneja el camión,
--     cualquier miembro puede entregar la mercancía, la plata se reparte
--     entre los presentes al cobrar (la experiencia/nivel es solo del
--     líder, es el que "conduce" en las estadísticas).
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

local function obtenerOCrearStats(charId)
    local fila = MySQL.query.await('SELECT * FROM lrp_trucker_stats WHERE character_id = ?', { charId })
    if fila and fila[1] then return fila[1] end

    MySQL.insert.await(
        'INSERT INTO lrp_trucker_stats (character_id, nivel, experiencia, total_ganado, kilometros, misiones_completadas) VALUES (?, 1, 0, 0, 0, 0)',
        { charId }
    )
    return { nivel = 1, experiencia = 0, total_ganado = 0, kilometros = 0, misiones_completadas = 0 }
end

lib.callback.register('lrp_trucker:obtenerMisiones', function(source)
    local player = Ox.GetPlayer(source)
    if not player then return nil end

    local stats = obtenerOCrearStats(player.charId)

    local misionesDisponibles = {}
    for nivel, datosNivel in pairs(Config.NivelesMisiones) do
        if nivel <= stats.nivel then
            for _, mision in ipairs(datosNivel.misiones) do
                table.insert(misionesDisponibles, mision)
            end
        end
    end

    return { nivel = stats.nivel, experiencia = stats.experiencia, misiones = misionesDisponibles }
end)

lib.callback.register('lrp_trucker:obtenerStats', function(source)
    local player = Ox.GetPlayer(source)
    if not player then return nil end
    return obtenerOCrearStats(player.charId)
end)

local function buscarMisionYNivel(nombreMision)
    for nivel, datosNivel in pairs(Config.NivelesMisiones) do
        for _, mision in ipairs(datosNivel.misiones) do
            if mision.nombre == nombreMision then return mision, nivel end
        end
    end
    return nil, nil
end

-- ─────────────────────────────────────────────────────────────
-- Equipo (2026-07-21) -- mismo patrón que lrp_basura/lrp_pizza.
-- equiposFormando[liderSrc]    = { tamano, miembros = {liderSrc, ...}, expira }
-- invitacionesPendientes[targetSrc] = { liderSrc, expira }
-- jugadorEnTurno[src]          = liderSrc (incluye al propio líder)
-- equipoDeLider[liderSrc]      = miembros -- congelado al empezar la misión
-- ─────────────────────────────────────────────────────────────
local equiposFormando        = {}
local invitacionesPendientes = {}
local jugadorEnTurno         = {}
local equipoDeLider          = {}

local function limpiarFormacionExpirada(liderSrc)
    local equipo = equiposFormando[liderSrc]
    if equipo and os.time() > equipo.expira then
        equiposFormando[liderSrc] = nil
    end
end

lib.callback.register('lrp_trucker:elegirTamano', function(source, tamano)
    local src    = source
    local player = Ox.GetPlayer(src)
    if not player then return nil end
    if jugadorEnTurno[src] or equiposFormando[src] then return nil end
    tamano = tonumber(tamano)
    if not tamano or tamano < 1 or tamano > 2 then return nil end

    if tamano == 1 then
        -- No se marca "ocupado" todavía -- recién se confirma al elegir
        -- una ruta de verdad en 'iniciarMision' (si el jugador cierra el
        -- menú de rutas sin elegir nada, no debe quedar trabado).
        return { solo = true }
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

RegisterNetEvent('lrp_trucker:invitar')
AddEventHandler('lrp_trucker:invitar', function(targetSrc)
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
    TriggerClientEvent('lrp_trucker:invitacion', targetSrc, nombreDePersonaje(player.charId))
    lib.notify(src, { type = 'inform', description = 'Invitación enviada, esperando respuesta.' })
end)

RegisterNetEvent('lrp_trucker:responderInvitacion')
AddEventHandler('lrp_trucker:responderInvitacion', function(acepta)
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
        for _, miembroSrc in ipairs(equipo.miembros) do
            jugadorEnTurno[miembroSrc] = liderSrc
        end
        equipoDeLider[liderSrc] = equipo.miembros

        TriggerClientEvent('lrp_trucker:equipoListo', liderSrc)
        for _, miembroSrc in ipairs(equipo.miembros) do
            if miembroSrc ~= liderSrc then
                lib.notify(miembroSrc, { type = 'success', description = 'Equipo completo -- esperá a que el líder elija la ruta.' })
            end
        end
    end
end)

-- BUG DE SEGURIDAD encontrado y corregido (2026-07-20, auditoría pedida
-- por el usuario): 'completarMision' no validaba absolutamente nada --
-- cualquier cliente podía disparar el evento directo (consola/exploit),
-- las veces que quisiera, sin haber sacado un camión ni entregado nada de
-- verdad, y cobrar plata + experiencia infinitas. Fix: el servidor ahora
-- lleva su PROPIO registro de "misión activa" por LÍDER (misionesActivas),
-- creado en 'iniciarMision' (disparado al elegir la ruta) y consumido
-- acá -- 'completarMision' solo paga si hay una misión activa real que
-- coincida, y con un tiempo mínimo transcurrido (bloquea spam
-- instantáneo del evento). También valida que el nivel del jugador
-- alcance para esa ruta.
local misionesActivas = {} -- [liderSrc] = { nombre, inicio, vehNetId }
local TIEMPO_MINIMO_MISION = 15 -- segundos, tope defensivo anti-spam

-- BUG encontrado y corregido (2026-07-22, confirmado en pruebas reales con
-- 2 jugadores -- ver consola con [lrp_trucker DEBUG]): esto y
-- 'avisarInicioEquipo' eran 2 eventos de red SEPARADOS disparados uno
-- después del otro desde el cliente del líder. Se asumía que iban a
-- llegar al servidor EN ORDEN (mismo cliente, casi al mismo tiempo), pero
-- en la prueba real 'avisarInicioEquipo' llegó ANTES que este -- como acá
-- todavía no existía 'misionesActivas[src]', el aviso al equipo se
-- abortaba solo y el compañero nunca recibía 'destinoAsignado'. Fix: se
-- fusionaron los 2 en un solo evento -- ahora el aviso al equipo pasa dentro
-- de ESTA MISMA función, después de registrar la misión, así no puede
-- llegar nunca fuera de orden (ya no hay 2 eventos que ordenar).
RegisterNetEvent('lrp_trucker:iniciarMision')
AddEventHandler('lrp_trucker:iniciarMision', function(nombreMision, vehNetId)
    local src    = source
    local player = Ox.GetPlayer(src)
    if not player then return end
    -- Si es miembro de OTRO equipo (no líder de uno propio o vacío), no
    -- puede iniciar su propia misión.
    if jugadorEnTurno[src] and jugadorEnTurno[src] ~= src then return end
    if misionesActivas[src] then return end -- ya tiene una en curso, no se apila

    local mision, nivelRequerido = buscarMisionYNivel(nombreMision)
    if not mision then return end

    local stats = obtenerOCrearStats(player.charId)
    if stats.nivel < nivelRequerido then return end -- no desbloqueó ese nivel

    -- Confirma acá recién que el jugador es LÍDER de su propio turno --
    -- para solo, esto es la primera vez que se marca "ocupado" (ver
    -- 'elegirTamano'); para equipo, ya venía seteado desde
    -- 'responderInvitacion'.
    jugadorEnTurno[src] = src
    equipoDeLider[src]  = equipoDeLider[src] or { src }
    misionesActivas[src] = { nombre = nombreMision, inicio = os.time(), vehNetId = vehNetId, entregasHechas = {} }

    -- Avisa al resto del equipo YA, acá mismo -- arman sus propias zonas de
    -- entrega a partir de su PROPIO Config (misma dificultad), no hace
    -- falta mandar coordenadas por red.
    for _, miembroSrc in ipairs(equipoDeLider[src]) do
        if miembroSrc ~= src then
            TriggerClientEvent('lrp_trucker:destinoAsignado', miembroSrc, nombreMision, vehNetId, mision.dificultad)
        end
    end
end)

-- Cualquier MIEMBRO puede confirmar la entrega de un punto -- se avisa a
-- TODO el equipo con el índice (el líder necesita saber cuándo se puede
-- cobrar, el resto necesita sacar su zona/blip local de ESE punto).
RegisterNetEvent('lrp_trucker:avisarEntrega')
AddEventHandler('lrp_trucker:avisarEntrega', function(indice)
    local src    = source
    local liderSrc = jugadorEnTurno[src]
    local activa   = liderSrc and misionesActivas[liderSrc]
    if not activa then return end

    -- Auditoría (2026-07-22): nunca confiar solo en que el cliente no
    -- vuelva a mandar el mismo índice -- un cliente modificado (o el bug de
    -- doble tecla ya arreglado del lado del cliente) podía disparar esto
    -- varias veces para el mismo punto. No cambia la paga final (ya se
    -- calculaba fijo por la dificultad, no por cuántas veces se confirmó),
    -- pero evitaba notificaciones repetidas de más a todo el equipo.
    if activa.entregasHechas[indice] then return end
    activa.entregasHechas[indice] = true

    for _, miembroSrc in ipairs(equipoDeLider[liderSrc] or {}) do
        TriggerClientEvent('lrp_trucker:entregaConfirmada', miembroSrc, indice, miembroSrc == liderSrc)
    end
end)

-- Limpieza si el jugador se desconecta con el camión afuera, o si era
-- parte de un equipo (formando o ya en misión) -- sin esto quedaba
-- abandonado en el mundo para siempre (nadie lo borra), o el resto del
-- equipo se quedaba trabado sin poder empezar de nuevo.
AddEventHandler('playerDropped', function()
    local src = source

    local activa = misionesActivas[src]
    if activa then
        if activa.vehNetId then
            local veh = NetworkGetEntityFromNetworkId(activa.vehNetId)
            if DoesEntityExist(veh) then DeleteEntity(veh) end
        end
        misionesActivas[src] = nil
        for _, miembroSrc in ipairs(equipoDeLider[src] or {}) do
            jugadorEnTurno[miembroSrc] = nil
            if miembroSrc ~= src then
                lib.notify(miembroSrc, { type = 'error', description = 'El líder se desconectó -- misión cancelada.' })
                TriggerClientEvent('lrp_trucker:turnoFinalizado', miembroSrc)
            end
        end
        equipoDeLider[src] = nil
    elseif jugadorEnTurno[src] then
        local liderSrc = jugadorEnTurno[src]
        jugadorEnTurno[src] = nil
        local miembros = equipoDeLider[liderSrc]
        if miembros then
            for i, m in ipairs(miembros) do
                if m == src then table.remove(miembros, i) break end
            end
        end
    end

    equiposFormando[src]        = nil
    invitacionesPendientes[src] = nil
end)

-- Cancelación manual (se acabó el tiempo, o el líder decide cancelar) --
-- limpia el registro server-side para que el equipo pueda empezar de
-- nuevo, y avisa al resto del equipo.
RegisterNetEvent('lrp_trucker:cancelarMision')
AddEventHandler('lrp_trucker:cancelarMision', function()
    local src    = source
    local activa = misionesActivas[src]
    misionesActivas[src] = nil

    -- BUG encontrado (2026-07-22, reportado por el usuario): a diferencia
    -- de 'completarMision', esto nunca borraba el camión -- solo confiaba
    -- en que el cliente del líder lo borrara localmente (limpiarEstadoLocal
    -- en el cliente), lo cual no es confiable si la propiedad de red del
    -- vehículo ya migró a otro cliente (mismo tipo de problema ya
    -- documentado en lrp_garages/lrp_carlock). Fix: borrarlo acá en el
    -- servidor (funciona siempre gracias a OneSync, sin importar quién lo
    -- tenga streameado) y avisar a TODOS los clientes que lo saquen de su
    -- pantalla, igual que hace 'completarMision'.
    if activa and activa.vehNetId then
        local veh = NetworkGetEntityFromNetworkId(activa.vehNetId)
        if DoesEntityExist(veh) then DeleteEntity(veh) end
        TriggerClientEvent('lrp_trucker:borrarCamion', -1, activa.vehNetId)
    end

    for _, miembroSrc in ipairs(equipoDeLider[src] or { src }) do
        jugadorEnTurno[miembroSrc] = nil
        if miembroSrc ~= src then
            TriggerClientEvent('lrp_trucker:turnoFinalizado', miembroSrc)
            lib.notify(miembroSrc, { type = 'error', description = 'El líder canceló la misión -- no se cobró nada.' })
        end
    end
    equipoDeLider[src] = nil
end)

-- Recompensa validada acá: el cliente solo avisa QUÉ misión completó
-- (nombre), nunca los montos -- el exp/plata se recalcula server-side a
-- partir de Config.NivelesMisiones/Config.PagoPorEntrega para que un
-- cliente modificado no pueda mandar cifras infladas.
--
-- Pago (2026-07-21, pedido del usuario): $10 fijos por entrega
-- (Config.PagoPorEntrega), repartidos entre los miembros del equipo
-- TODAVÍA conectados -- la experiencia/nivel es solo para el LÍDER (es
-- el que figura como "el camionero" en las estadísticas).
RegisterNetEvent('lrp_trucker:completarMision')
AddEventHandler('lrp_trucker:completarMision', function(nombreMision, kilometros)
    local src    = source
    local player = Ox.GetPlayer(src)
    if not player then return end
    if jugadorEnTurno[src] ~= src then return end -- solo el LÍDER cobra

    local activa = misionesActivas[src]
    if not activa or activa.nombre ~= nombreMision then return end
    if os.time() - activa.inicio < TIEMPO_MINIMO_MISION then return end

    local misionEncontrada = buscarMisionYNivel(nombreMision)
    if not misionEncontrada then return end

    -- Cantidad de entregas de la ruta: se calcula acá del PROPIO Config
    -- del server (nunca del cliente).
    local totalEntregas = #(Config.DestinosEntrega[misionEncontrada.dificultad] or {})

    -- AUDITORÍA (2026-07-23): antes se pagaba el total fijo confiando en
    -- que "Terminar turno" solo se habilita en el cliente cuando se
    -- entregaron todos los puntos -- eso es un gate 100% del lado
    -- cliente, un cliente modificado podía disparar 'completarMision'
    -- directo sin entregar nada (esperar los 15s de TIEMPO_MINIMO_MISION
    -- y cobrar igual, en loop). Ahora se cuentan las entregas REALES
    -- confirmadas server-side (activa.entregasHechas, llenado en
    -- 'avisarEntrega') y se exige que coincidan con el total esperado.
    local entregasConfirmadas = 0
    for _ in pairs(activa.entregasHechas) do
        entregasConfirmadas = entregasConfirmadas + 1
    end
    if entregasConfirmadas < totalEntregas then
        return lib.notify(src, {
            type = 'error', description = 'Todavía no completaste todas las entregas.'
        })
    end

    misionesActivas[src] = nil

    local exp  = math.random(misionEncontrada.recompensa.exp.min, misionEncontrada.recompensa.exp.max)
    kilometros = math.min(tonumber(kilometros) or 0, 200) -- tope defensivo, es solo estadística

    -- Penalización por daño (leída DIRECTO del vehículo acá en el
    -- servidor, nunca confiando en un valor que mande el cliente). El
    -- netId también se toma del registro guardado al iniciar la misión
    -- (activa.vehNetId), NO del parámetro que mandaba el cliente -- antes
    -- se podía mandar cualquier netId falso para esquivar la penalización
    -- por daño real del camión.
    local factorDanio = 1.0
    local veh = activa.vehNetId and NetworkGetEntityFromNetworkId(activa.vehNetId)
    if veh and DoesEntityExist(veh) then
        local salud = (GetVehicleBodyHealth(veh) + GetVehicleEngineHealth(veh)) / 2 -- 0-1000 cada una
        factorDanio = math.max(Config.FactorDanioMinimo, salud / 1000)
        DeleteEntity(veh)
        TriggerClientEvent('lrp_trucker:borrarCamion', -1, activa.vehNetId)
    end

    local dineroTotal = math.floor(Config.PagoPorEntrega * totalEntregas * factorDanio)

    local miembros = equipoDeLider[src] or { src }
    local presentes = {}
    for _, miembroSrc in ipairs(miembros) do
        jugadorEnTurno[miembroSrc] = nil -- misión terminada, todos quedan libres para empezar otra
        if Ox.GetPlayer(miembroSrc) then table.insert(presentes, miembroSrc) end
    end
    if #presentes == 0 then return end

    local parte = math.floor(dineroTotal / #presentes)
    for _, miembroSrc in ipairs(presentes) do
        local p = Ox.GetPlayer(miembroSrc)
        MySQL.update.await(
            'UPDATE accounts SET balance = balance + ? WHERE owner = ? AND isDefault = 1',
            { parte, p.charId }
        )
        exports['minimal-hud']:actualizarDinero(miembroSrc, p.charId)
        lib.notify(miembroSrc, {
            type        = 'success',
            title       = 'Reparto completado',
            description = ('Cobraste $%s.'):format(exports['lrp_core']:formatearDinero(parte)),
        })
    end

    local stats             = obtenerOCrearStats(player.charId)
    local nivelActual       = stats.nivel
    local experienciaNueva  = stats.experiencia + exp

    local requerido = Config.Niveles[nivelActual + 1]
    if requerido and experienciaNueva >= requerido then
        nivelActual      = nivelActual + 1
        experienciaNueva = experienciaNueva - requerido
    end

    MySQL.update.await(
        'UPDATE lrp_trucker_stats SET nivel = ?, experiencia = ?, total_ganado = total_ganado + ?, kilometros = kilometros + ?, misiones_completadas = misiones_completadas + 1 WHERE character_id = ?',
        { nivelActual, experienciaNueva, parte, kilometros, player.charId }
    )

    lib.notify(src, { type = 'inform', description = ('Ganaste %d XP.'):format(exp) })
    equipoDeLider[src] = nil
end)
