-- ─────────────────────────────────────────────────────────────
-- Trabajo de basurero -- en equipo (1 a 3 jugadores, 2026-07-20). El
-- servidor es la autoridad de todo (quién está en el equipo, cuántas
-- bolsas hay, cuánto se paga) -- ver server/main.lua. Este archivo solo
-- dibuja lo que el servidor le manda.
-- ─────────────────────────────────────────────────────────────

local trabajoIniciado  = false
local esLider          = false
local camionActual     = nil -- solo tiene sentido para el líder (es quien lo maneja)
local zonaBolsaTarget  = nil
local zonaBolsaBlip    = nil
local zonaBolsaCoords  = nil
local zonaRadioBlip    = nil
local targetTronco     = nil
local propBolsaActual  = nil
local cargandoBolsa    = false
local totalZonas       = 1
local zonaNumeroActual = 0
local finTurnoTimer    = nil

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

local function limpiarZonaBolsa()
    if zonaBolsaTarget then exports.ox_target:removeZone(zonaBolsaTarget); zonaBolsaTarget = nil end
    if zonaBolsaBlip then RemoveBlip(zonaBolsaBlip); zonaBolsaBlip = nil end
    if zonaRadioBlip then RemoveBlip(zonaRadioBlip); zonaRadioBlip = nil end
    zonaBolsaCoords = nil
end

local function limpiarTronco()
    if targetTronco then exports.ox_target:removeZone(targetTronco); targetTronco = nil end
end

local function limpiarPropBolsa()
    if propBolsaActual and DoesEntityExist(propBolsaActual) then DeleteEntity(propBolsaActual) end
    propBolsaActual = nil
end

-- Reset local completo -- se usa tanto al terminar el turno como al
-- cancelarlo (desconexión del líder, etc.). NO borra el camión -- eso lo
-- hace siempre el servidor (ver server/main.lua).
local function resetearEstadoLocal()
    limpiarZonaBolsa()
    limpiarTronco()
    limpiarPropBolsa()
    camionActual, trabajoIniciado, esLider, finTurnoTimer = nil, false, false, nil
    totalZonas, zonaNumeroActual = 1, 0
end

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

    -- Sin esto, `lrp_carlock` traba el camión solo apenas queda parado y
    -- vacío mientras el equipo junta bolsas a pie (mismo aviso que ya usan
    -- lrp_police/lrp_ems/lrp_gangs/lrp_trucker).
    TriggerServerEvent('lrp_carlock:avisarVehiculoTrabajo', hash)

    local veh = CreateVehicle(hash, Config.PuntoSpawnCamion.x, Config.PuntoSpawnCamion.y, Config.PuntoSpawnCamion.z, Config.HeadingSpawnCamion, true, false)
    -- Vehículo de trabajo (2026-08-04): siempre sale con el tanque lleno,
    -- no persiste combustible entre usos -- ver lrp_gasolina.
    SetVehicleFuelLevel(veh, GetVehicleHandlingFloat(veh, 'CHandlingData', 'fPetrolTankVolume'))
    SetModelAsNoLongerNeeded(hash)
    TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
    return veh
end

-- Espera a que el vehículo esté realmente cargado en ESTE cliente -- para
-- un miembro del equipo que no es el líder, el camión puede tardar un
-- instante en streamearse.
local function resolverVehiculo(vehNetId)
    local intentos = 0
    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    while not DoesEntityExist(veh) and intentos < 50 do
        Wait(100)
        veh = NetworkGetEntityFromNetworkId(vehNetId)
        intentos = intentos + 1
    end
    return DoesEntityExist(veh) and veh or nil
end

local function crearZonaTronco(veh)
    limpiarTronco()
    if not veh then return end

    targetTronco = exports.ox_target:addLocalEntity(veh, {
        {
            name        = 'lrp_basura_depositar',
            icon        = 'fas fa-hand',
            label       = '📦 Depositar bolsa',
            canInteract = function() return trabajoIniciado and propBolsaActual ~= nil end,
            onSelect    = function()
                local ped = PlayerPedId()
                lib.requestAnimDict('anim@heists@narcotics@trash')
                TaskPlayAnim(ped, 'anim@heists@narcotics@trash', 'throw_b', 1.0, -1.0, -1, 2, 0, false, false, false)
                Wait(1000)
                ClearPedTasksImmediately(ped)
                limpiarPropBolsa()

                TriggerServerEvent('lrp_basura:depositarBolsa')
                lib.notify({ type = 'success', description = 'Bolsa depositada.' })
            end,
        },
    })
end

local function crearZonaBolsa(coords)
    zonaBolsaCoords = coords

    zonaBolsaBlip = AddBlipForCoord(coords)
    SetBlipSprite(zonaBolsaBlip, 318)
    SetBlipColour(zonaBolsaBlip, 5)
    SetBlipScale(zonaBolsaBlip, 0.7)
    SetBlipAsShortRange(zonaBolsaBlip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Bolsa de basura')
    EndTextCommandSetBlipName(zonaBolsaBlip)

    zonaRadioBlip = AddBlipForRadius(coords.x, coords.y, coords.z, Config.RadioZona)
    SetBlipColour(zonaRadioBlip, 5)
    SetBlipAlpha(zonaRadioBlip, 100)

    zonaBolsaTarget = exports.ox_target:addSphereZone({
        coords  = coords,
        radius  = 1.5,
        options = {
            {
                name        = 'lrp_basura_recoger',
                icon        = 'fas fa-trash',
                label       = '🗑️ Recoger bolsa',
                canInteract = function() return trabajoIniciado and not cargandoBolsa and not propBolsaActual end,
                onSelect    = function()
                    cargandoBolsa = true
                    local ped = PlayerPedId()
                    TaskStartScenarioInPlace(ped, 'PROP_HUMAN_BUM_BIN', 0, true)
                    Wait(2000)
                    ClearPedTasks(ped)

                    -- El servidor valida distancia real a la zona y que
                    -- nadie más la haya reclamado antes -- si dice que no,
                    -- no se da el prop (auditoría de seguridad, ver
                    -- server/main.lua).
                    local ok = lib.callback.await('lrp_basura:recogerBolsa', false)
                    if not ok then
                        cargandoBolsa = false
                        return lib.notify({ type = 'error', description = 'No se pudo recoger la bolsa (¿ya la agarró otro?).' })
                    end

                    local propHash = GetHashKey('hei_prop_heist_binbag')
                    RequestModel(propHash)
                    while not HasModelLoaded(propHash) do Wait(10) end
                    local prop = CreateObject(propHash, coords.x, coords.y, coords.z, true, true, true)
                    AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, 57005), 0.12, 0.0, 0.0, 25.0, 270.0, 180.0, true, true, false, true, 1, true)
                    propBolsaActual = prop
                    SetModelAsNoLongerNeeded(propHash)

                    limpiarZonaBolsa()
                    cargandoBolsa = false
                end,
            },
        },
    })
end

-- Marcador en el piso de la bolsa activa, visible desde cerca.
CreateThread(function()
    while true do
        local sleep = 1000
        if zonaBolsaCoords then
            sleep = 0
            local pedCoords = GetEntityCoords(PlayerPedId())
            if #(pedCoords - zonaBolsaCoords) <= 30.0 then
                DrawMarker(1, zonaBolsaCoords.x, zonaBolsaCoords.y, zonaBolsaCoords.z - 1.0,
                    0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2.0, 2.0, 1.0,
                    50, 200, 80, 150, false, false, 2, false, nil, nil, false)
            end
        end
        Wait(sleep)
    end
end)

-- Temporizador en pantalla -- visible para CUALQUIER miembro con el turno
-- activo, no solo el líder.
CreateThread(function()
    while true do
        if trabajoIniciado and finTurnoTimer then
            local restante = math.ceil((finTurnoTimer - GetGameTimer()) / 1000)
            if restante <= 0 then
                if esLider then
                    TriggerServerEvent('lrp_basura:terminarTurno')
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
-- Invitaciones
-- ─────────────────────────────────────────────────────────────

local function abrirMenuInvitar(cercanos)
    local opciones = {}
    for _, p in ipairs(cercanos) do
        table.insert(opciones, {
            title    = p.nombre,
            icon     = 'fas fa-user-plus',
            onSelect = function()
                TriggerServerEvent('lrp_basura:invitar', p.src)
            end,
        })
    end
    if #opciones == 0 then
        table.insert(opciones, { title = 'No hay nadie cerca para invitar.', icon = 'fas fa-user-slash', disabled = true })
    end

    lib.registerContext({ id = 'lrp_basura_invitar', title = 'Invitar al equipo', options = opciones })
    lib.showContext('lrp_basura_invitar')
end

local function elegirTamano(tamano)
    lib.callback('lrp_basura:elegirTamano', false, function(data)
        if not data then
            return lib.notify({ type = 'error', description = 'No se pudo empezar el turno (¿ya tenés uno activo?).' })
        end

        if data.solo then
            esLider         = true
            trabajoIniciado = true
            totalZonas      = 1
            zonaNumeroActual = 0
            finTurnoTimer   = GetGameTimer() + Config.TiempoLimiteTurno * 1000
            camionActual    = spawnearCamion()
            TriggerServerEvent('lrp_basura:camionListo', NetworkGetNetworkIdFromEntity(camionActual))
            lib.notify({ type = 'success', description = 'Camión listo. Andá a la zona marcada en el mapa.' })
        else
            abrirMenuInvitar(data.cercanos)
        end
    end, tamano)
end

-- Rango de pago TOTAL del trabajo (1 bolsa por zona, tantas zonas como
-- integrantes) -- pedido del usuario: mostrar cuánto paga el trabajo
-- completo, no cuánto le toca a cada uno.
local function pagoTotal(tamano)
    return ('$%d-%d'):format(tamano * Config.PagoPorBolsa.min, tamano * Config.PagoPorBolsa.max)
end

local function abrirMenuTamano()
    lib.registerContext({
        id      = 'lrp_basura_tamano',
        title   = 'Trabajo de basurero',
        options = {
            { title = '🧍 Trabajo solitario',  description = ('1 zona -- paga %s'):format(pagoTotal(1)), icon = 'fas fa-user',       onSelect = function() elegirTamano(1) end },
            { title = '👥 Trabajo en pareja',   description = ('2 zonas -- paga %s'):format(pagoTotal(2)), icon = 'fas fa-user-group', onSelect = function() elegirTamano(2) end },
            { title = '👥👥 Trabajo en equipo', description = ('3 zonas -- paga %s'):format(pagoTotal(3)), icon = 'fas fa-users',      onSelect = function() elegirTamano(3) end },
        },
    })
    lib.showContext('lrp_basura_tamano')
end

-- BUG conocido de este server: `lib.alertDialog` no funciona bien (ya
-- documentado en lrp_wardrobe, mismo tipo de problema de foco NUI que el
-- panel de tuning) -- se usa un menú de confirmación normal en su lugar,
-- que sí está probado funcionando en todo el resto del proyecto.
RegisterNetEvent('lrp_basura:invitacion')
AddEventHandler('lrp_basura:invitacion', function(nombreLider)
    lib.registerContext({
        id      = 'lrp_basura_invitacion',
        title   = '🗑️ Invitación al trabajo de basurero',
        options = {
            {
                title       = ('%s te invitó a trabajar en equipo.'):format(nombreLider),
                description = 'Elegí una opción',
                disabled    = true,
            },
            {
                title    = '✅ Aceptar',
                icon     = 'fas fa-check',
                onSelect = function() TriggerServerEvent('lrp_basura:responderInvitacion', true) end,
            },
            {
                title    = '❌ Rechazar',
                icon     = 'fas fa-xmark',
                onSelect = function() TriggerServerEvent('lrp_basura:responderInvitacion', false) end,
            },
        },
    })
    lib.showContext('lrp_basura_invitacion')
end)

-- Le llega SOLO al líder -- el equipo se completó, hay que sacar el camión.
RegisterNetEvent('lrp_basura:equipoCompleto')
AddEventHandler('lrp_basura:equipoCompleto', function()
    esLider         = true
    trabajoIniciado = true
    finTurnoTimer   = GetGameTimer() + Config.TiempoLimiteTurno * 1000
    camionActual    = spawnearCamion()
    TriggerServerEvent('lrp_basura:camionListo', NetworkGetNetworkIdFromEntity(camionActual))
    lib.notify({ type = 'success', description = 'Equipo completo. Camión listo -- andá a la zona marcada.' })
end)

-- Le llega a TODOS los miembros (líder incluido) cada vez que hay una
-- zona/bolsa nueva.
RegisterNetEvent('lrp_basura:nuevaZona')
AddEventHandler('lrp_basura:nuevaZona', function(coords, vehNetId, totalZonasServ)
    trabajoIniciado  = true
    totalZonas       = totalZonasServ
    zonaNumeroActual = zonaNumeroActual + 1
    if not finTurnoTimer then finTurnoTimer = GetGameTimer() + Config.TiempoLimiteTurno * 1000 end

    limpiarZonaBolsa()
    limpiarTronco()
    limpiarPropBolsa()

    local veh = resolverVehiculo(vehNetId)
    crearZonaTronco(veh)
    crearZonaBolsa(coords)

    SetNewWaypoint(coords.x, coords.y)
    lib.notify({ type = 'inform', description = ('Zona %d/%d -- recolectá la bolsa.'):format(zonaNumeroActual, totalZonas) })
end)

RegisterNetEvent('lrp_basura:zonaCompleta')
AddEventHandler('lrp_basura:zonaCompleta', function()
    limpiarZonaBolsa()
    limpiarTronco()
    lib.notify({ type = 'success', description = 'Turno listo -- volvé al depósito a cobrar.' })
    SetNewWaypoint(Config.PuntoTrabajo.x, Config.PuntoTrabajo.y)
end)

-- Le llega a TODOS los miembros cuando el líder cobra (o el turno se
-- cancela) -- resetea la pantalla de cualquiera que no sea el líder.
RegisterNetEvent('lrp_basura:turnoFinalizado')
AddEventHandler('lrp_basura:turnoFinalizado', function()
    resetearEstadoLocal()
end)

-- Respaldo del borrado del camión (2026-07-20) -- el servidor ya lo borra
-- por su cuenta, pero con jugadores realmente montados adentro esa
-- propiedad de red a veces queda del lado del cliente que está adentro --
-- se le pide a TODOS los clientes que lo borren también, así no importa
-- quién esté arriba ni de qué lado quedó la propiedad de red.
RegisterNetEvent('lrp_basura:borrarCamion')
AddEventHandler('lrp_basura:borrarCamion', function(vehNetId)
    local veh = NetworkGetEntityFromNetworkId(vehNetId)
    if DoesEntityExist(veh) then DeleteEntity(veh) end
end)

-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    local blipDeposito = AddBlipForCoord(Config.PuntoTrabajo)
    SetBlipSprite(blipDeposito, 318)
    SetBlipColour(blipDeposito, 2)
    SetBlipScale(blipDeposito, 0.9)
    SetBlipAsShortRange(blipDeposito, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Depósito de basura')
    EndTextCommandSetBlipName(blipDeposito)

    exports.ox_target:addSphereZone({
        coords  = Config.PuntoTrabajo,
        radius  = Config.RadioPuntoTrabajo,
        options = {
            {
                name        = 'lrp_basura_empezar',
                icon        = 'fas fa-truck-ramp-box',
                label       = '🗑️ Empezar turno',
                canInteract = function() return not trabajoIniciado end,
                onSelect    = abrirMenuTamano,
            },
            {
                name        = 'lrp_basura_terminar',
                icon        = 'fas fa-flag-checkered',
                label       = '🏁 Terminar turno y cobrar',
                canInteract = function() return trabajoIniciado and esLider end,
                onSelect    = function()
                    resetearEstadoLocal()
                    TriggerServerEvent('lrp_basura:terminarTurno')
                end,
            },
            {
                name        = 'lrp_basura_cancelar',
                icon        = 'fas fa-ban',
                label       = '❌ Cancelar trabajo',
                canInteract = function() return trabajoIniciado and esLider end,
                onSelect    = function()
                    resetearEstadoLocal()
                    TriggerServerEvent('lrp_basura:cancelarTurno')
                end,
            },
        },
    })
end)
