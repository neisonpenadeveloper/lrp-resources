local enServicio     = false
local aparenciaCivil = nil

-- Texto dibujado nativo (mismo bug de lib.showTextUI ya confirmado en el
-- resto del proyecto).
local function mostrarAviso(texto)
    SetTextFont(4)
    SetTextScale(0.35, 0.35)
    SetTextColour(255, 255, 255, 215)
    SetTextOutline()
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString(texto)
    DrawText(0.5, 0.85)
end

-- ─────────────────────────────────────────────────────────────
-- Casillero -- zona de proximidad (mismo patrón que lrp_mechanic)
-- ─────────────────────────────────────────────────────────────
local function abrirMenuLocker()
    lib.registerContext({
        id      = 'lrp_ems_locker',
        title   = 'Hospital -- Pillbox Hill',
        options = {
            {
                title       = 'Entrar en Servicio',
                description = 'Entra en servicio con el uniforme estándar de EMS',
                icon        = 'fas fa-user-nurse',
                onSelect    = function()
                    TriggerServerEvent('lrp_ems:toggleServicio')
                end,
            },
            {
                title       = 'Guardar como uniforme estándar',
                description = 'Solo un admin puede hacer esto -- define el uniforme con el que entran TODOS los paramédicos',
                icon        = 'fas fa-floppy-disk',
                onSelect    = function()
                    local apariencia = exports['ox-appearance']:getPedAppearance(PlayerPedId())
                    TriggerServerEvent('lrp_ems:guardarUniforme', apariencia)
                end,
            },
        },
    })
    lib.showContext('lrp_ems_locker')
end

local lockerPos      = vec3(Config.Locker.x, Config.Locker.y, Config.Locker.z)
local lockerDebounce = 0

CreateThread(function()
    while true do
        local pedCoords = GetEntityCoords(PlayerPedId())
        local dist      = #(pedCoords - lockerPos)

        if dist < 2.5 then
            if GetGameTimer() > lockerDebounce then
                local label = enServicio and '[E] Quitarse uniforme' or '[E] Casillero de EMS'
                mostrarAviso(label)

                if IsDisabledControlJustReleased(0, 38) then
                    lockerDebounce = GetGameTimer() + 2000
                    if enServicio then
                        TriggerServerEvent('lrp_ems:toggleServicio')
                    else
                        abrirMenuLocker()
                    end
                end
                Wait(0)
            else
                Wait(100)
            end
        else
            Wait(500)
        end
    end
end)

RegisterNetEvent('lrp_ems:autorizarServicio')
AddEventHandler('lrp_ems:autorizarServicio', function(apariencia)
    enServicio = true
    TriggerServerEvent('ox:setPlayerInService', 'ems')

    aparenciaCivil = exports['ox-appearance']:getPedAppearance(PlayerPedId())

    if apariencia and next(apariencia) then
        exports['ox-appearance']:setPlayerAppearance(apariencia)
    else
        lib.notify({
            type        = 'inform',
            description = 'No hay uniforme de EMS guardado todavía. Avisale a un admin.',
            duration    = 8000,
        })
    end

    lib.notify({ title = 'En servicio', description = 'Bienvenido al hospital.', type = 'success' })
    TriggerEvent('lrp_core:refrescarMenuPerfil')
end)

RegisterNetEvent('lrp_ems:salirServicio')
AddEventHandler('lrp_ems:salirServicio', function()
    enServicio = false
    TriggerServerEvent('ox:setPlayerInService', false)

    if aparenciaCivil then
        exports['ox-appearance']:setPlayerAppearance(aparenciaCivil)
        aparenciaCivil = nil
    end

    lib.notify({ type = 'inform', description = 'Saliste de servicio.' })
    TriggerEvent('lrp_core:refrescarMenuPerfil')
end)

RegisterNetEvent('lrp_ems:pagarSalario')
AddEventHandler('lrp_ems:pagarSalario', function(monto, intervalo)
    lib.notify({
        title       = 'Sueldo recibido',
        description = ('$%s depositados en tu cuenta bancaria por %d min de servicio.'):format(exports['lrp_core']:formatearDinero(monto), intervalo),
        type        = 'success',
        duration    = 8000,
        position    = 'top-right',
    })
end)

-- ─────────────────────────────────────────────────────────────
-- Reanimar / Curar -- ox_target sobre CUALQUIER jugador, solo EMS en
-- servicio. "Reanimar" solo aparece si el state isDead está activo (mismo
-- state bag que ya usa lrp_police para requisar cadáveres); "Curar" solo
-- si NO está en ese estado y le falta vida.
-- ─────────────────────────────────────────────────────────────
exports.ox_target:addGlobalPlayer({
    {
        name        = 'lrp_ems_reanimar',
        icon        = 'fas fa-kit-medical',
        label       = 'Reanimar',
        distance    = Config.DistanciaAccion,
        canInteract = function(entity)
            if not enServicio then return false end
            local serverId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity))
            return Player(serverId).state.isDead == true
        end,
        onSelect = function(data)
            local targetId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))

            local completo = lib.progressBar({
                duration    = 10000,
                label       = 'Reanimando al paciente...',
                useWhileDead = false,
                canCancel   = true,
                disable     = { move = true, car = true, combat = true },
                anim        = {
                    dict = 'mini@cpr@char_a@cpr_str',
                    clip = 'cpr_pumpchest',
                },
            })

            if not completo then
                lib.notify({ type = 'error', description = 'Cancelaste la reanimación.' })
                return
            end

            TriggerServerEvent('lrp_ems:reanimar', targetId)
        end,
    },
    {
        name        = 'lrp_ems_curar',
        icon        = 'fas fa-briefcase-medical',
        label       = 'Curar heridas',
        distance    = Config.DistanciaAccion,
        canInteract = function(entity)
            if not enServicio then return false end
            local serverId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity))
            if Player(serverId).state.isDead then return false end
            return GetEntityHealth(entity) < GetEntityMaxHealth(entity)
        end,
        onSelect = function(data)
            local targetId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))
            TriggerServerEvent('lrp_ems:curar', targetId)
        end,
    },
})

RegisterNetEvent('lrp_ems:aplicarCura')
AddEventHandler('lrp_ems:aplicarCura', function()
    local ped = PlayerPedId()
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
end)

-- ─────────────────────────────────────────────────────────────
-- Garaje de ambulancias -- un único punto: parado a pie saca una, subido a
-- una ambulancia (o con una estacionada cerca) la guarda. Mismo patrón que
-- el garaje policial, pero sin NPC ni menú (un solo modelo).
-- ─────────────────────────────────────────────────────────────
local vehiculoEms       = nil
local modelosAmbulancia = {}
for _, v in ipairs(Config.VehiculosGaraje) do
    modelosAmbulancia[GetHashKey(v.modelo)] = true
end

local function vehiculoAmbulanciaCercano(coords, radio)
    local vehiculos       = GetGamePool('CVehicle')
    local vehiculoCercano = nil
    local distanciaMinima = radio

    for i = 1, #vehiculos do
        if modelosAmbulancia[GetEntityModel(vehiculos[i])] then
            local distancia = #(coords - GetEntityCoords(vehiculos[i]))
            if distancia < distanciaMinima then
                vehiculoCercano = vehiculos[i]
                distanciaMinima = distancia
            end
        end
    end

    return vehiculoCercano
end

local function eliminarVehiculoEms()
    if vehiculoEms and DoesEntityExist(vehiculoEms) then
        DeleteEntity(vehiculoEms)
    end
    vehiculoEms = nil
end

-- Busca un lugar libre al costado del punto de spawn (cajones en línea),
-- mismo criterio que el garaje policial -- evita que varias ambulancias
-- aparezcan apiladas si dos paramédicos sacan al mismo tiempo.
local function buscarSlotLibreEms(s)
    local rad = math.rad(s.h + 90.0)
    local dx, dy = math.cos(rad), math.sin(rad)
    local separacion = 3.5

    for i = 0, 5 do
        local lado = (i % 2 == 0) and (i / 2) or -math.ceil(i / 2)
        local px = s.x + dx * lado * separacion
        local py = s.y + dy * lado * separacion
        local libre = true

        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if #(vec3(px, py, s.z) - GetEntityCoords(veh)) < 2.5 then
                libre = false
                break
            end
        end

        if libre then return px, py end
    end

    return s.x, s.y
end

local function sacarAmbulancia(modelo)
    eliminarVehiculoEms()

    local hash = GetHashKey(modelo)
    RequestModel(hash)

    -- Límite de espera: si el modelo no existe en el server (addon no
    -- instalado/sin ensure), HasModelLoaded nunca se pone true -- sin esto
    -- el jugador se queda trabado esperando para siempre.
    local intentos = 0
    while not HasModelLoaded(hash) and intentos < 100 do
        Wait(100)
        intentos = intentos + 1
    end

    if not HasModelLoaded(hash) then
        return lib.notify({ type = 'error', description = ('El vehículo "%s" no está instalado en el server.'):format(modelo) })
    end

    local s = Config.Garaje
    local px, py = buscarSlotLibreEms(s)
    TriggerServerEvent('lrp_carlock:avisarVehiculoTrabajo', hash)
    local veh = CreateVehicle(hash, px, py, s.z, s.h, true, false)
    -- Vehículo de trabajo (2026-08-04): siempre sale con el tanque lleno,
    -- no persiste combustible entre usos -- ver lrp_gasolina.
    SetVehicleFuelLevel(veh, GetVehicleHandlingFloat(veh, 'CHandlingData', 'fPetrolTankVolume'))
    SetVehRadioStation(veh, 'OFF')
    SetPedIntoVehicle(PlayerPedId(), veh, -1)
    SetModelAsNoLongerNeeded(hash)

    vehiculoEms = veh
end

local function abrirMenuGarajeEms()
    local opciones = {}
    for _, v in ipairs(Config.VehiculosGaraje) do
        table.insert(opciones, {
            title    = v.label,
            icon     = 'fas fa-truck-medical',
            onSelect = function() sacarAmbulancia(v.modelo) end,
        })
    end

    lib.registerContext({
        id      = 'lrp_ems_garaje',
        title   = 'Garaje de EMS',
        options = opciones,
    })
    lib.showContext('lrp_ems_garaje')
end

local garajePos       = vec3(Config.Garaje.x, Config.Garaje.y, Config.Garaje.z)
local garajeDebounce  = 0

CreateThread(function()
    while true do
        if enServicio then
            local pedCoords = GetEntityCoords(PlayerPedId())
            local dist       = #(pedCoords - garajePos)

            if dist < 15.0 then
                DrawMarker(1, garajePos.x, garajePos.y, garajePos.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    1.5, 1.5, 0.5, 34, 197, 94, 150, false, false, 2, false, nil, nil, false)

                if dist < Config.Garaje.radio then
                    local ped         = PlayerPedId()
                    local vehiculoPed = GetVehiclePedIsIn(ped, false)
                    local enAmbulancia = vehiculoPed ~= 0 and modelosAmbulancia[GetEntityModel(vehiculoPed)]

                    if enAmbulancia then
                        mostrarAviso('Salí del vehículo para guardarlo')
                    else
                        local ambulancia = vehiculoAmbulanciaCercano(pedCoords, Config.Garaje.radio + 2.0)

                        if ambulancia and GetGameTimer() > garajeDebounce then
                            mostrarAviso('[E] Guardar ambulancia')
                            if IsControlJustPressed(0, 38) then
                                garajeDebounce = GetGameTimer() + 2000
                                if ambulancia == vehiculoEms then
                                    eliminarVehiculoEms()
                                else
                                    DeleteEntity(ambulancia)
                                end
                                lib.notify({ type = 'success', description = 'Ambulancia devuelta al garaje.' })
                            end
                        elseif GetGameTimer() > garajeDebounce then
                            mostrarAviso('[E] Garaje de EMS')
                            if IsControlJustPressed(0, 38) then
                                garajeDebounce = GetGameTimer() + 2000
                                abrirMenuGarajeEms()
                            end
                        end
                    end
                end
                Wait(0)
            else
                Wait(1000)
            end
        else
            Wait(1000)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Ir directo al Hospital -- cualquier jugador desangrándose (no hace falta
-- ser EMS) puede adelantarse después de 2 minutos sin esperar los 5
-- minutos completos. Aparece el aviso de [E], y al presionarlo se carga
-- una barra de 10 segundos igual a la de Reanimar. Pierde el inventario
-- igual que si se le hubiera acabado el tiempo del todo (mismo camino:
-- ClearDeath en modo "hospital" dentro de ox_core).
-- ─────────────────────────────────────────────────────────────
local UMBRAL_HOSPITAL_MS = 120000  -- 2 minutos
local horaMuerte         = nil

CreateThread(function()
    while true do
        local miServerId = GetPlayerServerId(PlayerId())
        local muerto      = Player(miServerId).state.isDead

        if muerto then
            horaMuerte = horaMuerte or GetGameTimer()
            local transcurrido = GetGameTimer() - horaMuerte

            if transcurrido >= UMBRAL_HOSPITAL_MS then
                mostrarAviso('[E] Ir directo al Hospital (perderás tu inventario)')

                if IsDisabledControlJustPressed(0, 38) then
                    local completo = lib.progressBar({
                        duration     = 10000,
                        label        = 'Yendo al hospital...',
                        useWhileDead = true,
                        canCancel    = true,
                        disable      = { move = true, car = true, combat = true },
                    })

                    if completo and Player(miServerId).state.isDead then
                        TriggerEvent('lrp_ems:irHospitalAhora')
                    end
                end
                Wait(0)
            else
                Wait(200)
            end
        else
            horaMuerte = nil
            Wait(500)
        end
    end
end)
