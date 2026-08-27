-- ─────────────────────────────────────────────────────────────
-- Trabajo de camionero -- adaptado de "truckerjob" (Djonza, GitHub) a
-- ox_core/ox_lib. Diferencia principal respecto al original: el menú de
-- misiones NO usa una página NUI propia (HTML/JS) -- se abandonó esa idea
-- para todo este server tras el bug sin resolver del panel de tuning del
-- mecánico (ver memoria del proyecto). Acá se usa directo
-- lib.registerContext/lib.showContext, mismo patrón ya confirmado
-- funcionando en el resto de los trabajos.
--
-- Sistema de EQUIPO (2026-07-21, pedido del usuario): solo o en pareja,
-- con invitación a los jugadores cercanos -- mismo patrón que
-- lrp_basura/lrp_pizza. Solo el LÍDER (`esLider`) maneja el menú de
-- rutas, saca el camión y cobra; cualquier miembro puede entregar la
-- mercancía (el reparto real de plata pasa por el server, ver
-- server/main.lua).
--
-- Entregas múltiples (2026-07-21, pedido del usuario): cada misión ahora
-- usa TODOS los puntos de Config.DestinosEntrega[dificultad] (5 en vez de
-- 1 al azar). Como el líder y cualquier miembro tienen el MISMO Config
-- local, no hace falta mandar coordenadas por evento de red (eso fue lo
-- que rompía el mapa del compañero antes) -- cada cliente arma sus
-- propias zonas a partir de su propio Config, el servidor solo avisa
-- "la misión empezó, con esta dificultad".
-- ─────────────────────────────────────────────────────────────

local trabajoIniciado    = false
local esLider            = false
local camionActual       = nil
local vehNetIdActual     = nil
local entregado          = false
local misionActual       = nil
local finMisionTimer     = nil -- GetGameTimer() en el que se cancela la misión actual
local entregasActuales   = {} -- [indice] = { coords, blipId, hecha }
local entregasRestantes  = 0

local function dibujarTexto(x, y, texto, escala, r, g, b)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextScale(escala, escala)
    SetTextColour(r or 255, g or 255, b or 255, 215)
    SetTextEdge(2, 0, 0, 0, 150)
    SetTextEntry('STRING')
    AddTextComponentString(texto)
    DrawText(x, y)
end

local function limpiarEntregas()
    for _, e in ipairs(entregasActuales) do
        if e.blipId then RemoveBlip(e.blipId) end
    end
    entregasActuales  = {}
    entregasRestantes = 0
end

-- Limpieza puramente LOCAL (sin avisar al servidor) -- se usa cuando el
-- servidor ya avisó que la misión terminó/se canceló para este cliente
-- puntual (turnoFinalizado, timeout de un miembro que no es el líder).
local function limpiarEstadoLocal()
    if camionActual and DoesEntityExist(camionActual) then
        DeleteEntity(camionActual)
    end
    limpiarEntregas()

    camionActual, vehNetIdActual, trabajoIniciado, esLider, entregado, misionActual, finMisionTimer =
        nil, nil, false, false, false, nil, nil
end

-- Cancela la misión actual sin pagar nada -- SOLO la dispara el líder
-- (se acaba el tiempo, o decide cancelar). Avisa al servidor para que
-- limpie su lado y notifique al resto del equipo.
local function cancelarMision(motivo)
    limpiarEstadoLocal()
    TriggerServerEvent('lrp_trucker:cancelarMision')
    lib.notify({ type = 'error', description = motivo or 'Misión cancelada.' })
end

-- Temporizador en pantalla -- visible para cualquier miembro con el
-- turno activo, no solo el líder.
CreateThread(function()
    while true do
        if trabajoIniciado and finMisionTimer then
            local restante = math.ceil((finMisionTimer - GetGameTimer()) / 1000)
            if restante <= 0 then
                if esLider then
                    cancelarMision('Se acabó el tiempo -- misión cancelada.')
                else
                    limpiarEstadoLocal()
                    lib.notify({ type = 'error', description = 'Se acabó el tiempo del turno.' })
                end
            else
                local minutos = math.floor(restante / 60)
                local segundos = restante % 60
                local urgente = restante <= 30
                dibujarTexto(0.5, 0.04, ('⏱ %d:%02d'):format(minutos, segundos), 0.6,
                    urgente and 255 or 255, urgente and 60 or 255, urgente and 60 or 255)
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

local function spawnearCamion()
    local hash = GetHashKey(Config.Camion)
    RequestModel(hash)

    local intentos = 0
    while not HasModelLoaded(hash) and intentos < 100 do
        Wait(100)
        intentos = intentos + 1
    end
    if not HasModelLoaded(hash) then
        return lib.notify({ type = 'error', description = 'El camión no está instalado en el server.' })
    end

    -- BUG encontrado y corregido (2026-07-20, mismo caso en lrp_basura):
    -- sin esto, `lrp_carlock` traba el camión solo apenas lo dejás parado
    -- y vacío para entregar a pie -- mismo aviso que ya usan
    -- lrp_police/lrp_ems/lrp_gangs para marcarlo "vehículo de trabajo".
    TriggerServerEvent('lrp_carlock:avisarVehiculoTrabajo', hash)

    local veh = CreateVehicle(hash, Config.PuntoSpawnCamion.x, Config.PuntoSpawnCamion.y, Config.PuntoSpawnCamion.z, Config.HeadingSpawnCamion, true, false)
    -- Vehículo de trabajo (2026-08-04): siempre sale con el tanque lleno,
    -- no persiste combustible entre usos -- ver lrp_gasolina.
    SetVehicleFuelLevel(veh, GetVehicleHandlingFloat(veh, 'CHandlingData', 'fPetrolTankVolume'))
    SetModelAsNoLongerNeeded(hash)

    -- Frenado más fuerte/realista (2026-07-21, pedido del usuario) -- a
    -- diferencia del torque/potencia (ver más abajo), esto SÍ queda
    -- aplicado solo mientras exista el vehículo, no hace falta reforzarlo
    -- en loop.
    SetVehicleHandlingFloat(veh, 'CHandlingData', 'fBrakeForce', Config.FrenoCamion)

    TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
    return veh
end

-- Aceleración más fuerte (pedido del usuario, 2026-07-21) -- solo afecta
-- a ESTE camión puntual, no al 'mule' en general. Estos 2 natives NO se
-- quedan aplicados solos -- hay que reforzarlos mientras el vehículo
-- exista, si no el juego los va reseteando y no se siente ningún cambio.
CreateThread(function()
    while true do
        if camionActual and DoesEntityExist(camionActual) then
            SetVehicleEngineTorqueMultiplier(camionActual, Config.MultiplicadorAceleracion)
            SetVehicleEnginePowerMultiplier(camionActual, Config.MultiplicadorAceleracion)
            Wait(500)
        else
            Wait(2000)
        end
    end
end)

-- Rediseño (2026-07-20, pedido del usuario): se sacó el ped de la misión
-- por completo (quedaba flotando en el aire en algunos destinos, sin
-- arreglo confiable) -- ahora cada punto de entrega es un ÁREA en el piso.
-- El camión tiene que estar cerca de la zona, pero el jugador se tiene que
-- BAJAR y entrar caminando al área para entregar -- no alcanza con acercar
-- el camión solo.
--
-- Cambiado de ox_target (menú con ALT) a marcador + tecla [E] directa
-- (2026-07-22, pedido del usuario) -- mismo estilo ya confirmado
-- funcionando en el ascensor/vestier/armería de policía.
local function crearZonaEntrega(indice, coords)
    -- BUG encontrado (2026-07-22, reportado por el usuario): el sprite 477
    -- (ícono grande de camión) solo se veía en el mapa grande (M/P), nunca
    -- en el minimapa. Cambiado al mismo sprite chico (1, punto simple) que
    -- ya usan lrp_pizza/lrp_basura -- confirmado que ESE sí se ve en los
    -- dos lados. ShortRange en false para que se vea siempre, sin importar
    -- la distancia (mismo criterio que lrp_pizza).
    local blip = AddBlipForCoord(coords)
    SetBlipSprite(blip, 1)
    SetBlipColour(blip, 5)
    SetBlipScale(blip, 0.8)
    SetBlipAsShortRange(blip, false)

    entregasActuales[indice] = { coords = coords, blipId = blip, hecha = false }
end

local function crearTodasLasZonas(puntos)
    limpiarEntregas()
    for i, coords in ipairs(puntos) do
        crearZonaEntrega(i, coords)
    end
    entregasRestantes = #puntos
end

-- Marcadores visibles en el piso de las entregas pendientes (reemplaza al
-- ped como referencia visual de "acá es") + interacción con tecla [E]
-- directa cuando estás parado adentro (2026-07-22, sin menú de ALT).
--
-- BUG encontrado (2026-07-22, reportado por el usuario) en el punto
-- 907.52, -1724.65, 32.16: el camión no siempre puede acercarse a 20m de
-- ESE punto puntual (geometría del lugar) -- subido el radio permitido a
-- 35m para que no vuelva a bloquear la entrega ahí.
CreateThread(function()
    while true do
        local sleep = 1000
        if entregasRestantes > 0 then
            sleep = 0
            local ped       = PlayerPedId()
            local pedCoords = GetEntityCoords(ped)
            local veh       = vehNetIdActual and NetworkGetEntityFromNetworkId(vehNetIdActual)
            local vehExiste = veh and DoesEntityExist(veh)

            for indice, entrega in pairs(entregasActuales) do
                if not entrega.hecha then
                    local dist = #(pedCoords - entrega.coords)

                    if dist <= 30.0 then
                        DrawMarker(1, entrega.coords.x, entrega.coords.y, entrega.coords.z - 1.0,
                            0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 3.0, 3.0, 1.0,
                            255, 194, 14, 150, false, false, 2, false, nil, nil, false)
                    end

                    -- BUG encontrado (2026-07-22, reportado por el usuario): el
                    -- enfriamiento duraba lo MISMO que la barra de progreso, así
                    -- que justo cuando terminaba ya se podía volver a presionar
                    -- [E] de nuevo para el mismo punto (mientras se esperaba la
                    -- confirmación del servidor). Fix: bloqueo por ESTADO
                    -- ('entrega.enProceso'), no por tiempo -- no se libera hasta
                    -- que se cancela la barra, o (por seguridad, si el paquete de
                    -- red se perdiera) a los 5s como máximo.
                    if dist <= 3.0 and trabajoIniciado and vehExiste
                        and not entrega.enProceso
                        and not IsPedInAnyVehicle(ped, false)
                        and #(pedCoords - GetEntityCoords(veh)) <= 35.0 then
                        dibujarTexto(0.5, 0.85, '[E] 📦 Entregar mercancía', 0.35)

                        if IsDisabledControlJustReleased(0, 38) then
                            entrega.enProceso = true
                            local completo = lib.progressCircle({
                                duration  = 2000,
                                position  = 'bottom',
                                canCancel = true,
                                disable   = { move = true },
                            })

                            if completo then
                                TriggerServerEvent('lrp_trucker:avisarEntrega', indice)
                                SetTimeout(5000, function()
                                    if entregasActuales[indice] then
                                        entregasActuales[indice].enProceso = false
                                    end
                                end)
                            else
                                entrega.enProceso = false
                            end
                        end
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

local function empezarMision(mision)
    camionActual   = spawnearCamion()
    vehNetIdActual = NetworkGetNetworkIdFromEntity(camionActual)
    trabajoIniciado = true
    entregado       = false
    misionActual    = mision
    finMisionTimer  = GetGameTimer() + Config.TiempoLimiteMision * 1000

    -- Avisa al servidor que esta misión está en curso -- necesario para
    -- que 'completarMision' pueda validar el pago después (ver auditoría
    -- de seguridad en server/main.lua). El servidor, en ese mismo evento,
    -- ya avisa también al resto del equipo (ver server/main.lua -- antes
    -- eran 2 eventos separados y llegaban a veces fuera de orden, bug
    -- encontrado y corregido 2026-07-22).
    TriggerServerEvent('lrp_trucker:iniciarMision', mision.nombre, vehNetIdActual)

    local puntos = Config.DestinosEntrega[mision.dificultad]
    if not puntos or #puntos == 0 then
        lib.notify({ type = 'error', description = 'No hay destinos configurados para esta ruta.' })
        return
    end

    crearTodasLasZonas(puntos)
    lib.notify({ type = 'success', description = ('Camión listo. Entregá en los %d puntos marcados en el mapa.'):format(#puntos) })
end

local function abrirMenuMisiones()
    lib.callback('lrp_trucker:obtenerMisiones', false, function(data)
        if not data or not data.misiones or #data.misiones == 0 then
            return lib.notify({ type = 'inform', description = 'No hay rutas disponibles por ahora.' })
        end

        -- Casilla informativa (2026-07-20, pedido del usuario): nivel y
        -- experiencia actual, arriba del listado de rutas. Se actualiza
        -- sola cada vez que se abre este menú (ej. después de cada viaje,
        -- al volver a la empresa a buscar la próxima ruta).
        local opciones = {}
        local requerido = Config.Niveles[data.nivel + 1]
        table.insert(opciones, {
            title       = ('⭐ Nivel %d'):format(data.nivel),
            description = requerido
                and ('Experiencia: %d / %d XP para el próximo nivel'):format(data.experiencia, requerido)
                or ('Experiencia: %d XP (nivel máximo)'):format(data.experiencia),
            icon        = 'fas fa-star',
            disabled    = true,
        })

        for _, mision in ipairs(data.misiones) do
            local cantidadPuntos = #(Config.DestinosEntrega[mision.dificultad] or {})
            table.insert(opciones, {
                title       = mision.nombre,
                description = ('%s  ·  💰 $%d x %d entregas  ·  ⭐ %d-%d XP'):format(
                    mision.descripcion, Config.PagoPorEntrega, cantidadPuntos,
                    mision.recompensa.exp.min, mision.recompensa.exp.max
                ),
                icon     = 'fas fa-truck',
                onSelect = function() empezarMision(mision) end,
            })
        end

        lib.registerContext({ id = 'lrp_trucker_misiones', title = ('Rutas disponibles (Nivel %d)'):format(data.nivel), options = opciones })
        lib.showContext('lrp_trucker_misiones')
    end)
end

-- ─────────────────────────────────────────────────────────────
-- Equipo (2026-07-21) -- mismo patrón que lrp_basura/lrp_pizza.
-- ─────────────────────────────────────────────────────────────
local function abrirMenuInvitar(cercanos)
    local opciones = {}
    for _, p in ipairs(cercanos) do
        table.insert(opciones, {
            title    = p.nombre,
            icon     = 'fas fa-user-plus',
            onSelect = function()
                TriggerServerEvent('lrp_trucker:invitar', p.src)
            end,
        })
    end
    if #opciones == 0 then
        table.insert(opciones, { title = 'No hay nadie cerca para invitar.', icon = 'fas fa-user-slash', disabled = true })
    end

    lib.registerContext({ id = 'lrp_trucker_invitar', title = 'Invitar al equipo', options = opciones })
    lib.showContext('lrp_trucker_invitar')
end

local function elegirTamano(tamano)
    lib.callback('lrp_trucker:elegirTamano', false, function(data)
        if not data then
            return lib.notify({ type = 'error', description = 'No se pudo empezar (¿ya tenés uno activo?).' })
        end

        if data.solo then
            esLider = true
            abrirMenuMisiones()
        else
            abrirMenuInvitar(data.cercanos)
        end
    end, tamano)
end

local function abrirMenuTamano()
    lib.registerContext({
        id      = 'lrp_trucker_tamano',
        title   = 'Trabajo de camionero',
        options = {
            { title = '🧍 Trabajo solitario', description = 'Cobrás todo vos.',                        icon = 'fas fa-user',       onSelect = function() elegirTamano(1) end },
            { title = '👥 Trabajo en pareja',  description = 'Plata dividida entre 2.',                  icon = 'fas fa-user-group', onSelect = function() elegirTamano(2) end },
        },
    })
    lib.showContext('lrp_trucker_tamano')
end

-- BUG conocido de este server: `lib.alertDialog` no funciona bien (ya
-- documentado en lrp_wardrobe/lrp_basura/lrp_pizza) -- se usa un menú de
-- confirmación normal en su lugar.
RegisterNetEvent('lrp_trucker:invitacion')
AddEventHandler('lrp_trucker:invitacion', function(nombreLider)
    lib.registerContext({
        id      = 'lrp_trucker_invitacion',
        title   = '🚛 Invitación al trabajo de camionero',
        options = {
            {
                title       = ('%s te invitó a trabajar en equipo.'):format(nombreLider),
                description = 'Elegí una opción',
                disabled    = true,
            },
            {
                title    = '✅ Aceptar',
                icon     = 'fas fa-check',
                onSelect = function() TriggerServerEvent('lrp_trucker:responderInvitacion', true) end,
            },
            {
                title    = '❌ Rechazar',
                icon     = 'fas fa-xmark',
                onSelect = function() TriggerServerEvent('lrp_trucker:responderInvitacion', false) end,
            },
        },
    })
    lib.showContext('lrp_trucker_invitacion')
end)

-- Le llega SOLO al líder cuando el equipo se completó -- ahí recién elige
-- la ruta.
RegisterNetEvent('lrp_trucker:equipoListo')
AddEventHandler('lrp_trucker:equipoListo', function()
    esLider = true
    abrirMenuMisiones()
end)

-- Le llega al resto del equipo cuando el líder ya eligió ruta y sacó el
-- camión -- arma sus propias zonas a partir de SU propio Config (mismos
-- datos que el líder, no hace falta mandarlos por red).
RegisterNetEvent('lrp_trucker:destinoAsignado')
AddEventHandler('lrp_trucker:destinoAsignado', function(nombreMision, vehNetId, dificultad)
    trabajoIniciado = true
    entregado       = false
    vehNetIdActual  = vehNetId
    misionActual    = { nombre = nombreMision, dificultad = dificultad }
    finMisionTimer  = GetGameTimer() + Config.TiempoLimiteMision * 1000

    local puntos = Config.DestinosEntrega[dificultad]
    if puntos then crearTodasLasZonas(puntos) end
    lib.notify({ type = 'success', description = 'Ayudá a entregar la mercancía en los puntos marcados.' })
end)

-- Le llega a TODO el equipo cuando cualquier miembro entrega un punto --
-- el segundo parámetro indica si ESTE cliente es el líder (solo el líder
-- necesita el waypoint de vuelta al terminar todas las entregas).
RegisterNetEvent('lrp_trucker:entregaConfirmada')
AddEventHandler('lrp_trucker:entregaConfirmada', function(indice, esEsteElLider)
    local entrega = entregasActuales[indice]
    if entrega and not entrega.hecha then
        entrega.hecha = true
        if entrega.blipId then RemoveBlip(entrega.blipId); entrega.blipId = nil end
        entregasRestantes = math.max(0, entregasRestantes - 1)
    end

    if entregasRestantes <= 0 then
        entregado = true
        lib.notify({ type = 'success', description = 'Todas las entregas hechas. Volvé al camión y llevalo de vuelta a la empresa.' })
        if esEsteElLider then
            SetNewWaypoint(Config.PuntoTrabajo.x, Config.PuntoTrabajo.y)
        end
    else
        lib.notify({ type = 'success', description = ('Entrega hecha -- quedan %d.'):format(entregasRestantes) })
    end
end)

-- El líder canceló o se desconectó -- resetea el estado local sin
-- volver a avisarle al servidor (ya lo sabe).
RegisterNetEvent('lrp_trucker:turnoFinalizado')
AddEventHandler('lrp_trucker:turnoFinalizado', function()
    limpiarEstadoLocal()
end)

-- Borrado del camión avisado por el servidor al cobrar (mismo patrón que
-- lrp_carlock/lrp_basura -- la propiedad de red a veces queda del lado
-- de un cliente puntual, así que se pide a todos que lo borren si existe
-- en su pantalla).
RegisterNetEvent('lrp_trucker:borrarCamion')
AddEventHandler('lrp_trucker:borrarCamion', function(vehNetId)
    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    if DoesEntityExist(veh) then DeleteEntity(veh) end
end)

local function terminarTurno()
    if not camionActual or not DoesEntityExist(camionActual) then
        limpiarEstadoLocal()
        return
    end

    local distancia = #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(camionActual))
    if distancia > 20.0 then
        return lib.notify({ type = 'error', description = 'El camión tiene que estar cerca de la empresa.' })
    end
    if not entregado then
        return lib.notify({ type = 'error', description = 'Todavía no entregaste toda la mercancía.' })
    end

    -- El camión ya NO se borra acá -- lo borra el servidor después de leer
    -- su vida real (penalización por daño, ver server/main.lua). Mandamos
    -- el netId para que lo pueda encontrar.
    local kilometros = math.random(10, 100) -- solo estadística, el server topea el valor igual
    TriggerServerEvent('lrp_trucker:completarMision', misionActual.nombre, kilometros, vehNetIdActual)

    camionActual, vehNetIdActual, trabajoIniciado, esLider, entregado, misionActual, finMisionTimer =
        nil, nil, false, false, false, nil, nil
end

CreateThread(function()
    local blipEmpresa = AddBlipForCoord(Config.PuntoTrabajo)
    SetBlipSprite(blipEmpresa, 478)
    SetBlipColour(blipEmpresa, 3)
    SetBlipScale(blipEmpresa, 0.9)
    SetBlipAsShortRange(blipEmpresa, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Empresa de transportes')
    EndTextCommandSetBlipName(blipEmpresa)

    exports.ox_target:addSphereZone({
        coords  = Config.PuntoTrabajo,
        radius  = Config.RadioPuntoTrabajo,
        options = {
            {
                name        = 'lrp_trucker_empezar',
                icon        = 'fas fa-truck-ramp-box',
                label       = '🚛 Empezar reparto',
                canInteract = function() return not trabajoIniciado end,
                onSelect    = abrirMenuTamano,
            },
            {
                name        = 'lrp_trucker_terminar',
                icon        = 'fas fa-flag-checkered',
                label       = '🏁 Terminar turno',
                canInteract = function() return trabajoIniciado and entregado and esLider end,
                onSelect    = terminarTurno,
            },
            {
                name        = 'lrp_trucker_cancelar',
                icon        = 'fas fa-ban',
                label       = '❌ Cancelar trabajo',
                canInteract = function() return trabajoIniciado and esLider end,
                onSelect    = function() cancelarMision('Trabajo cancelado -- no se cobró nada.') end,
            },
        },
    })
end)
