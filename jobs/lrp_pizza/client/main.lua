-- ─────────────────────────────────────────────────────────────
-- Trabajo de repartidor de pizza -- en equipo (1-2 jugadores, mismo
-- sistema de invitación que lrp_basura). El servidor decide todo lo
-- importante (puntos reales, pago, quién está en el equipo) -- este
-- archivo solo dibuja lo que el servidor manda.
-- ─────────────────────────────────────────────────────────────

local trabajoIniciado  = false
local esLider           = false
local motoActual        = nil
local entregasActuales  = {} -- [indice] = { coords, targetId, blip }
local finTurnoTimer     = nil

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
    for _, e in pairs(entregasActuales) do
        if e.targetId then exports.ox_target:removeZone(e.targetId) end
        if e.blip then RemoveBlip(e.blip) end
    end
    entregasActuales = {}
end

local function resetearEstadoLocal()
    limpiarEntregas()
    motoActual, trabajoIniciado, esLider, finTurnoTimer = nil, false, false, nil
end

local function spawnearMoto()
    local hash = GetHashKey(Config.Moto)
    RequestModel(hash)

    local intentos = 0
    while not HasModelLoaded(hash) and intentos < 100 do
        Wait(100)
        intentos = intentos + 1
    end
    if not HasModelLoaded(hash) then
        return lib.notify({ type = 'error', description = 'La moto no está instalada en el server.' })
    end

    -- Sin esto, `lrp_carlock` traba la moto sola apenas queda parada y
    -- vacía mientras entregás a pie.
    TriggerServerEvent('lrp_carlock:avisarVehiculoTrabajo', hash)

    local veh = CreateVehicle(hash, Config.PuntoSpawnMoto.x, Config.PuntoSpawnMoto.y, Config.PuntoSpawnMoto.z, Config.HeadingSpawnMoto, true, false)
    -- Vehículo de trabajo (2026-08-04): siempre sale con el tanque lleno,
    -- no persiste combustible entre usos -- ver lrp_gasolina.
    SetVehicleFuelLevel(veh, GetVehicleHandlingFloat(veh, 'CHandlingData', 'fPetrolTankVolume'))
    SetModelAsNoLongerNeeded(hash)
    TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
    return veh
end

local function crearZonaEntrega(indice, coords)
    local blip = AddBlipForCoord(coords)
    SetBlipSprite(blip, 1)
    SetBlipColour(blip, 46) -- naranja
    SetBlipScale(blip, 0.8)
    SetBlipAsShortRange(blip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(('Entrega de pizza #%d'):format(indice))
    EndTextCommandSetBlipName(blip)

    local targetId
    targetId = exports.ox_target:addSphereZone({
        coords  = coords,
        radius  = 2.0,
        options = {
            {
                name        = 'lrp_pizza_entregar',
                icon        = 'fas fa-pizza-slice',
                label       = '🍕 Entregar pizza',
                canInteract = function()
                    local ped = PlayerPedId()
                    return trabajoIniciado and motoActual and not IsPedInAnyVehicle(ped, false)
                        and #(GetEntityCoords(ped) - GetEntityCoords(motoActual)) <= 15.0
                end,
                onSelect    = function()
                    local completo = lib.progressCircle({
                        duration  = 2000,
                        position  = 'bottom',
                        canCancel = true,
                        disable   = { move = true },
                    })
                    if not completo then return end

                    TriggerServerEvent('lrp_pizza:entregarPizza', indice)
                end,
            },
        },
    })

    entregasActuales[indice] = { coords = coords, targetId = targetId, blip = blip }
end

local function crearTodasLasZonas(puntos)
    limpiarEntregas()
    for i, coords in ipairs(puntos) do
        crearZonaEntrega(i, coords)
    end
end

-- Marcador en el piso de cada entrega activa, visible desde cerca.
CreateThread(function()
    while true do
        local sleep = 1000
        local pedCoords = GetEntityCoords(PlayerPedId())
        for _, e in pairs(entregasActuales) do
            if #(pedCoords - e.coords) <= 30.0 then
                sleep = 0
                DrawMarker(1, e.coords.x, e.coords.y, e.coords.z - 1.0,
                    0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2.0, 2.0, 1.0,
                    255, 140, 0, 150, false, false, 2, false, nil, nil, false)
            end
        end
        Wait(sleep)
    end
end)

-- Temporizador en pantalla -- visible para cualquier miembro con el
-- turno activo, no solo el líder.
CreateThread(function()
    while true do
        if trabajoIniciado and finTurnoTimer then
            local restante = math.ceil((finTurnoTimer - GetGameTimer()) / 1000)
            if restante <= 0 then
                if esLider then
                    TriggerServerEvent('lrp_pizza:terminarTrabajo')
                end
                resetearEstadoLocal()
                lib.notify({ type = 'error', description = 'Se acabó el tiempo del turno.' })
            else
                local minutos  = math.floor(restante / 60)
                local segundos = restante % 60
                local urgente  = restante <= 30
                dibujarTexto(0.5, 0.04, ('⏱ %d:%02d'):format(minutos, segundos), 0.6,
                    255, urgente and 60 or 255, urgente and 60 or 255)
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Invitaciones (mismo patrón que lrp_basura)
-- ─────────────────────────────────────────────────────────────

local function abrirMenuInvitar(cercanos)
    local opciones = {}
    for _, p in ipairs(cercanos) do
        table.insert(opciones, {
            title    = p.nombre,
            icon     = 'fas fa-user-plus',
            onSelect = function()
                TriggerServerEvent('lrp_pizza:invitar', p.src)
            end,
        })
    end
    if #opciones == 0 then
        table.insert(opciones, { title = 'No hay nadie cerca para invitar.', icon = 'fas fa-user-slash', disabled = true })
    end

    lib.registerContext({ id = 'lrp_pizza_invitar', title = 'Invitar al equipo', options = opciones })
    lib.showContext('lrp_pizza_invitar')
end

local function elegirTamano(tamano)
    lib.callback('lrp_pizza:elegirTamano', false, function(data)
        if not data then
            return lib.notify({ type = 'error', description = 'No se pudo empezar el turno (¿ya tenés uno activo?).' })
        end

        if data.solo then
            esLider         = true
            trabajoIniciado = true
            finTurnoTimer   = GetGameTimer() + Config.TiempoLimiteTurno * 1000
            motoActual      = spawnearMoto()
            TriggerServerEvent('lrp_pizza:motoLista', NetworkGetNetworkIdFromEntity(motoActual))
            crearTodasLasZonas(data.puntos)
            lib.notify({ type = 'success', description = ('Moto lista -- tenés %d pizzas para entregar.'):format(#data.puntos) })
        else
            abrirMenuInvitar(data.cercanos)
        end
    end, tamano)
end

local function abrirMenuTamano()
    lib.registerContext({
        id      = 'lrp_pizza_tamano',
        title   = 'Trabajo de repartidor de pizza',
        options = {
            { title = '🧍 Trabajo solitario', description = 'Cobrás todo vos.',              icon = 'fas fa-user',       onSelect = function() elegirTamano(1) end },
            { title = '👥 Trabajo en pareja',  description = 'El doble de entregas -- plata dividida entre 2.', icon = 'fas fa-user-group', onSelect = function() elegirTamano(2) end },
        },
    })
    lib.showContext('lrp_pizza_tamano')
end

-- BUG conocido de este server: `lib.alertDialog` no funciona bien (ya
-- documentado en lrp_wardrobe/lrp_basura) -- se usa un menú de
-- confirmación normal en su lugar.
RegisterNetEvent('lrp_pizza:invitacion')
AddEventHandler('lrp_pizza:invitacion', function(nombreLider)
    lib.registerContext({
        id      = 'lrp_pizza_invitacion',
        title   = '🍕 Invitación al trabajo de repartidor',
        options = {
            {
                title       = ('%s te invitó a trabajar en equipo.'):format(nombreLider),
                description = 'Elegí una opción',
                disabled    = true,
            },
            {
                title    = '✅ Aceptar',
                icon     = 'fas fa-check',
                onSelect = function() TriggerServerEvent('lrp_pizza:responderInvitacion', true) end,
            },
            {
                title    = '❌ Rechazar',
                icon     = 'fas fa-xmark',
                onSelect = function() TriggerServerEvent('lrp_pizza:responderInvitacion', false) end,
            },
        },
    })
    lib.showContext('lrp_pizza_invitacion')
end)

-- Le llega SOLO al líder -- el equipo se completó, hay que sacar la moto.
RegisterNetEvent('lrp_pizza:equipoCompleto')
AddEventHandler('lrp_pizza:equipoCompleto', function(puntos)
    esLider         = true
    trabajoIniciado = true
    finTurnoTimer   = GetGameTimer() + Config.TiempoLimiteTurno * 1000
    motoActual      = spawnearMoto()
    TriggerServerEvent('lrp_pizza:motoLista', NetworkGetNetworkIdFromEntity(motoActual))
    crearTodasLasZonas(puntos)
    lib.notify({ type = 'success', description = ('Equipo completo. Moto lista -- %d pizzas para entregar.'):format(#puntos) })
end)

-- Le llega a los miembros que NO son el líder (el líder ya arma las zonas
-- en 'equipoCompleto').
RegisterNetEvent('lrp_pizza:puntosDeEntrega')
AddEventHandler('lrp_pizza:puntosDeEntrega', function(puntos)
    trabajoIniciado = true
    if not finTurnoTimer then finTurnoTimer = GetGameTimer() + Config.TiempoLimiteTurno * 1000 end
    crearTodasLasZonas(puntos)
end)

RegisterNetEvent('lrp_pizza:pizzaEntregada')
AddEventHandler('lrp_pizza:pizzaEntregada', function(indice, restantes)
    local e = entregasActuales[indice]
    if e then
        if e.targetId then exports.ox_target:removeZone(e.targetId) end
        if e.blip then RemoveBlip(e.blip) end
        entregasActuales[indice] = nil
    end

    if restantes <= 0 then
        lib.notify({ type = 'success', description = '¡Todas las pizzas entregadas! Volvé a la pizzería a cobrar.' })
        SetNewWaypoint(Config.PuntoTrabajo.x, Config.PuntoTrabajo.y)
    else
        lib.notify({ type = 'success', description = ('Pizza entregada -- quedan %d.'):format(restantes) })
    end
end)

-- Le llega a TODOS los miembros cuando el líder cobra o el turno se
-- cancela -- resetea la pantalla de cualquiera que no sea el líder.
RegisterNetEvent('lrp_pizza:turnoFinalizado')
AddEventHandler('lrp_pizza:turnoFinalizado', function()
    resetearEstadoLocal()
end)

-- Respaldo del borrado de la moto (mismo fix que lrp_basura/lrp_carlock).
RegisterNetEvent('lrp_pizza:borrarMoto')
AddEventHandler('lrp_pizza:borrarMoto', function(vehNetId)
    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    if DoesEntityExist(veh) then DeleteEntity(veh) end
end)

-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    local blipTrabajo = AddBlipForCoord(Config.PuntoTrabajo)
    SetBlipSprite(blipTrabajo, 1)
    SetBlipColour(blipTrabajo, 46)
    SetBlipScale(blipTrabajo, 0.9)
    SetBlipAsShortRange(blipTrabajo, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Pizzería')
    EndTextCommandSetBlipName(blipTrabajo)

    exports.ox_target:addSphereZone({
        coords  = Config.PuntoTrabajo,
        radius  = Config.RadioPuntoTrabajo,
        options = {
            {
                name        = 'lrp_pizza_aceptar',
                icon        = 'fas fa-pizza-slice',
                label       = '🍕 Aceptar trabajo',
                canInteract = function() return not trabajoIniciado end,
                onSelect    = abrirMenuTamano,
            },
            {
                name        = 'lrp_pizza_terminar',
                icon        = 'fas fa-flag-checkered',
                label       = '🏁 Terminar turno y cobrar',
                canInteract = function() return trabajoIniciado and esLider end,
                onSelect    = function()
                    resetearEstadoLocal()
                    TriggerServerEvent('lrp_pizza:terminarTrabajo')
                end,
            },
            {
                name        = 'lrp_pizza_cancelar',
                icon        = 'fas fa-ban',
                label       = '❌ Cancelar trabajo',
                canInteract = function() return trabajoIniciado and esLider end,
                onSelect    = function()
                    resetearEstadoLocal()
                    TriggerServerEvent('lrp_pizza:cancelarTrabajo')
                end,
            },
        },
    })
end)
