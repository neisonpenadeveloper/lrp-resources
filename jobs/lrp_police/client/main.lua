local enServicio       = false

-- Export chico para que otros recursos (lrp_carlock, blip de "vehículo
-- robado") puedan preguntar si ESTE cliente es un policía en servicio,
-- sin duplicar el tracking de servicio en otro lado.
exports('estaEnServicio', function() return enServicio end)
local gradoPolicia     = 1
local aparenciaCivil   = nil  -- apariencia completa guardada antes de entrar en servicio
local vehiculoPolicial = nil  -- vehículo activo del agente
local escoltandoTarget = nil  -- server ID del detenido que escoltamos actualmente
local esposando        = false  -- evita disparar la animación de esposar varias veces
local restringidoEscolta = false  -- true mientras este oficial escolta: sin armas ni salto

-- Texto dibujado nativo (no lib.showTextUI): en esta versión de ox_lib esa
-- función no renderiza nada pese a llamarse bien (mismo bug encontrado y
-- confirmado hoy en el panel del Jefe) -- se usa en vez de eso acá también,
-- para el casillero y la zona de devolución del garaje.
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

-- Modelos válidos de patrulla (Config.VehiculosGaraje). Sin este filtro,
-- "Meter al coche" podía elegir por error el vehículo random más cercano al
-- esposado (tráfico ambiente, autos decorativos estacionados en MRPD, etc.)
-- en vez de una patrulla real -- si ese auto random tenía 0 asientos libres,
-- fallaba con "No hay asientos de pasajero libres" aunque la patrulla
-- verdadera, un poco más lejos, sí tuviera lugar. También se usa en la zona
-- de devolución, para reconocer CUALQUIER patrulla (no solo la propia).
local modelosPatrulla = {}
for _, v in ipairs(Config.VehiculosGaraje) do
    modelosPatrulla[GetHashKey(v.modelo)] = true
end

-- Escanea todos los vehículos existentes y devuelve la patrulla más cercana
-- a `coords` dentro de `radio`. Más confiable que GetClosestVehicle con
-- flags de modelo, que en la práctica fallaba en detectar vehículos cercanos.
local function vehiculoMasCercano(coords, radio)
    local vehiculos       = GetGamePool('CVehicle')
    local vehiculoCercano = nil
    local distanciaMinima = radio

    for i = 1, #vehiculos do
        if modelosPatrulla[GetEntityModel(vehiculos[i])] then
            local distancia = #(coords - GetEntityCoords(vehiculos[i]))
            if distancia < distanciaMinima then
                vehiculoCercano = vehiculos[i]
                distanciaMinima = distancia
            end
        end
    end

    return vehiculoCercano
end

-- Blip permanente de la comisaría en el mapa (pedido del usuario, 2026-07-22).
-- Sprite 60 = ícono oficial de "Estación de Policía" de GTA V.
CreateThread(function()
    local blip = AddBlipForCoord(626.88, 2.93, 82.74)
    SetBlipSprite(blip, 60)
    SetBlipColour(blip, 29) -- azul policial
    SetBlipScale(blip, 0.85)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Comisaría')
    EndTextCommandSetBlipName(blip)
end)

-- El Jefe de Policía puede ascender/degradar/expulsar en vivo (panel de
-- jefe.lua) o un admin con /setjob -- si este oficial está de turno en ese
-- momento, el servidor manda esto para que el garaje (que usa gradoPolicia
-- para decidir qué vehículos mostrar) no se quede con el grado viejo hasta
-- el próximo ciclo de entrar/salir de servicio.
RegisterNetEvent('lrp_police:actualizarGradoServicio')
AddEventHandler('lrp_police:actualizarGradoServicio', function(grado)
    gradoPolicia = grado
end)

-- ─────────────────────────────────────────────────────────────
-- Restricción del OFICIAL mientras escolta a un detenido: no puede disparar,
-- apuntar, cambiar de arma ni saltar -- solo caminar/correr llevándolo. Antes
-- solo se restringía al esposado (lrp_core/client/keybinds.lua); el oficial
-- quedaba totalmente libre y podía disparar/matar mientras "escoltaba".
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:iniciarEscoltaOficial')
AddEventHandler('lrp_police:iniciarEscoltaOficial', function()
    if restringidoEscolta then return end
    restringidoEscolta = true

    SetPedCanSwitchWeapon(PlayerPedId(), false)

    CreateThread(function()
        while restringidoEscolta do
            local ped = PlayerPedId()

            -- Forzar desarmado CADA FRAME (no solo al empezar): así no hay
            -- ninguna forma de tener un arma en mano para disparar, sea cual
            -- sea el control que la reequipe. Bloquear solo el input de
            -- disparar/apuntar no alcanzaba si el arma seguía en la mano.
            if GetSelectedPedWeapon(ped) ~= `WEAPON_UNARMED` then
                SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
            end

            DisableControlAction(0, 21,  true)  -- correr / sprint
            DisableControlAction(0, 22,  true)  -- saltar
            DisableControlAction(0, 44,  true)  -- cubrirse (Q)
            DisableControlAction(0, 24,  true)  -- atacar / disparar
            DisableControlAction(0, 25,  true)  -- apuntar
            DisableControlAction(0, 37,  true)  -- rueda de armas / sacar arma
            DisableControlAction(0, 45,  true)  -- recargar
            DisableControlAction(0, 137, true)  -- siguiente arma (scroll)
            DisableControlAction(0, 138, true)  -- arma anterior (scroll)
            DisableControlAction(0, 140, true)  -- melee ligero
            DisableControlAction(0, 141, true)  -- melee pesado
            DisableControlAction(0, 142, true)  -- melee alterno
            DisableControlAction(0, 263, true)  -- melee 1
            DisableControlAction(0, 264, true)  -- melee 2
            Wait(0)
        end
    end)
end)

RegisterNetEvent('lrp_police:detenerEscoltaOficial')
AddEventHandler('lrp_police:detenerEscoltaOficial', function()
    restringidoEscolta = false
    escoltandoTarget   = nil  -- sin esto, "Soltar escolta" seguía apareciendo
    -- en el menú aunque el servidor ya hubiera terminado la escolta por su
    -- cuenta (ej. al "Sacar del coche"), porque esta variable local del
    -- oficial solo se limpiaba al clickear "Soltar escolta" manualmente.
    SetPedCanSwitchWeapon(PlayerPedId(), true)
end)

-- ─────────────────────────────────────────────────────────────
-- Animación de esposar: la mitad del oficial en la animación sincronizada
-- de Rockstar mp_arrest_paired (la contraparte 'crook_p2_back_right' la
-- reproduce el detenido en lrp_core/client/keybinds.lua). Se adjunta
-- brevemente al detenido en el hueso/offset exacto que espera la animación
-- (igual que hace ox_police en client/cuff.lua) para que quede bien alineada.
-- ─────────────────────────────────────────────────────────────
local function reproducirAnimacionEsposar(targetPed)
    local ped = PlayerPedId()
    lib.requestAnimDict('mp_arrest_paired')

    AttachEntityToEntity(ped, targetPed, 11816, -0.07, -0.58, 0.0, 0.0, 0.0, 0.0, false, false, false, true, 2, true)
    TaskPlayAnim(ped, 'mp_arrest_paired', 'cop_p2_back_right', 8.0, -8.0, 3750, 2, 0.0, false, false, false)

    CreateThread(function()
        Wait(3750)
        DetachEntity(ped, true, false)
        RemoveAnimDict('mp_arrest_paired')
        esposando = false
    end)
end

-- ─────────────────────────────────────────────────────────────
-- Armas de servicio
-- ─────────────────────────────────────────────────────────────
local function darArmas()
    local ped = PlayerPedId()
    for _, arma in ipairs(Config.ArmasServicio) do
        GiveWeaponToPed(ped, GetHashKey(arma.nombre), arma.municion, false, false)
    end
end

local function quitarArmas()
    local ped = PlayerPedId()
    for _, arma in ipairs(Config.ArmasServicio) do
        RemoveWeaponFromPed(ped, GetHashKey(arma.nombre))
    end
end

-- ─────────────────────────────────────────────────────────────
-- Garaje policial
-- ─────────────────────────────────────────────────────────────
local function eliminarVehiculoPolicial()
    if vehiculoPolicial and DoesEntityExist(vehiculoPolicial) then
        exports.ox_target:removeLocalEntity(vehiculoPolicial)
        DeleteEntity(vehiculoPolicial)
    end
    vehiculoPolicial = nil
end

-- ─────────────────────────────────────────────────────────────
-- Punto único de garaje (sacar/guardar) -- comisaría nueva, 2026-07-22.
-- Reemplaza al NPC + menú de ALT de la comisaría vieja: ahora es un área
-- azul en el piso + tecla [E], mismo estilo que el resto del server.
-- 'abrirMenuGaraje' se declara acá arriba (forward declaration) porque la
-- función real se define más abajo, pero este hilo ya la necesita.
-- ─────────────────────────────────────────────────────────────
local abrirMenuGaraje
local devolucionDebounce = 0

CreateThread(function()
    while true do
        if not enServicio then
            Wait(1000)
            goto continuar
        end

        local d    = Config.Garaje.devolucion
        local ped  = PlayerPedId()
        local pos  = GetEntityCoords(ped)
        local dist = #(pos - vec3(d.x, d.y, d.z))

        -- Cilindro plano azul en el suelo -- SIEMPRE visible para
        -- cualquier policía en servicio, sin importar la distancia
        -- (pedido del usuario 2026-08-09: poder verlo desde lejos, no
        -- solo al estar parado encima). Separado a propósito del resto
        -- de acá abajo, que sigue exigiendo estar realmente cerca
        -- (`dist < d.radio`) para poder sacar/guardar un vehículo -- ver
        -- la marca no da acceso, solo indica dónde está.
        DrawMarker(1, d.x, d.y, d.z, 0, 0, 0, 0, 0, 0,
            d.radio * 2.0, d.radio * 2.0, 0.5,
            30, 144, 255, 120, false, false, 2, false, nil, nil, false)

        if dist < d.radio then
            local vehiculoDelPed = GetVehiclePedIsIn(ped, false)
            local enPatrulla     = vehiculoDelPed ~= 0 and modelosPatrulla[GetEntityModel(vehiculoDelPed)]

            if enPatrulla then
                -- Jugador dentro de una patrulla: guardar al bajar
                mostrarAviso('Salí del vehículo para guardarlo')
            else
                -- Cualquier policía puede guardar CUALQUIER patrulla cercana
                -- que esté estacionada acá, no solo la que él mismo sacó del
                -- garaje -- así un compañero puede devolver la tuya si la
                -- dejaste bien puesta y vos no estás.
                local patrulla = vehiculoMasCercano(pos, d.radio + 2.0)

                if patrulla and GetGameTimer() > devolucionDebounce then
                    mostrarAviso('[E] Guardar vehículo')
                    if IsControlJustPressed(0, 38) then
                        devolucionDebounce = GetGameTimer() + 2000
                        if patrulla == vehiculoPolicial then
                            eliminarVehiculoPolicial()
                        else
                            DeleteEntity(patrulla)
                        end
                        lib.notify({ type = 'success', description = 'Vehículo devuelto al garaje.' })
                    end
                elseif GetGameTimer() > devolucionDebounce then
                    -- No hay ninguna patrulla cerca para guardar -- ofrece
                    -- sacar una nueva en su lugar, mismo punto.
                    mostrarAviso('[E] Sacar vehículo')
                    if IsControlJustPressed(0, 38) then
                        devolucionDebounce = GetGameTimer() + 2000
                        abrirMenuGaraje(gradoPolicia)
                    end
                end
            end
        end

        -- Wait(0) siempre que esté en servicio -- antes solo corría rápido
        -- estando cerca (Wait(500) el resto del tiempo), pero ahora el
        -- marcador se dibuja todo el tiempo y necesita refrescarse todos
        -- los frames para que no titile.
        Wait(0)

        ::continuar::
    end
end)

-- Busca un lugar libre para spawnear, en línea al costado del punto de
-- spawn de siempre (perpendicular al heading, como cajones de
-- estacionamiento) -- sin esto, si varios oficiales sacaban patrulla al
-- mismo tiempo, todas aparecían apiladas en el mismo punto exacto.
local function buscarSlotLibre(s, heading)
    local rad = math.rad(heading + 90.0)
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

local function spawnVehiculo(modelo)
    eliminarVehiculoPolicial()

    local hash = GetHashKey(modelo)
    RequestModel(hash)
    while not HasModelLoaded(hash) do Wait(100) end

    local s = Config.Garaje.spawn
    local px, py = buscarSlotLibre(s, s.h)
    TriggerServerEvent('lrp_carlock:avisarVehiculoTrabajo', hash)
    local veh = CreateVehicle(hash, px, py, s.z, s.h, true, false)
    -- Vehículo de trabajo (2026-08-04): siempre sale con el tanque lleno,
    -- no persiste combustible entre usos -- ver lrp_gasolina.
    SetVehicleFuelLevel(veh, GetVehicleHandlingFloat(veh, 'CHandlingData', 'fPetrolTankVolume'))
    SetVehicleNumberPlateText(veh, 'POLICIA')
    SetVehRadioStation(veh, 'OFF')
    SetPedIntoVehicle(PlayerPedId(), veh, -1)
    SetModelAsNoLongerNeeded(hash)

    vehiculoPolicial = veh
end

-- Meter/sacar detenidos esposados de CUALQUIER vehículo (de tráfico, de
-- otro jugador, de una banda, etc. -- no solo patrullas). Antes "Meter al
-- coche" vivía en el panel del JUGADOR esposado y buscaba la patrulla más
-- cercana (filtrada a modelos de Config.VehiculosGaraje) -- eso rompía con
-- cualquier auto que no fuera patrulla. Ahora vive en el panel del propio
-- VEHÍCULO al que apuntás (mismo lugar que "Sacar del coche"): apuntás al
-- auto que quieras, sin importar el modelo, y mete ahí directo al detenido
-- que estás escoltando en ese momento. addGlobalVehicle se registra una
-- sola vez y aplica a todos los vehículos.
exports.ox_target:addGlobalVehicle({
    {
        name        = 'lrp_meter_coche',
        icon        = 'fas fa-car',
        label       = 'Meter al coche',
        distance    = 3.0,
        canInteract = function(entity)
            if not enServicio or not escoltandoTarget then return false end
            return Player(escoltandoTarget).state.isCuffed == true
        end,
        onSelect = function(data)
            local vehiculo = data.entity

            -- Calcular asientos de pasajero correctamente (nunca conductor = -1).
            -- Primero asientos traseros (índice 1+), luego copiloto/pillón (0).
            local maxPax  = GetVehicleMaxNumberOfPassengers(vehiculo)
            local asiento = nil
            for i = 1, maxPax - 1 do
                if IsVehicleSeatFree(vehiculo, i) then asiento = i; break end
            end
            if asiento == nil and IsVehicleSeatFree(vehiculo, 0) then
                asiento = 0
            end

            if asiento == nil then
                return lib.notify({ type = 'error', description = 'No hay asientos de pasajero libres.' })
            end

            local vehiculoNet = NetworkGetNetworkIdFromEntity(vehiculo)
            TriggerServerEvent('lrp_police:meterAlCoche', escoltandoTarget, vehiculoNet, asiento)
        end,
    },
    {
        name        = 'lrp_sacar_coche',
        icon        = 'fas fa-door-open',
        label       = 'Sacar del coche',
        distance    = 5.0,
        canInteract = function(entity)
            if not enServicio then return false end
            local maxSeats = GetVehicleMaxNumberOfPassengers(entity)
            for seat = -1, maxSeats - 1 do
                local pasajero = GetPedInVehicleSeat(entity, seat)
                if pasajero ~= 0 and pasajero ~= PlayerPedId() then
                    local sid = GetPlayerServerId(NetworkGetPlayerIndexFromPed(pasajero))
                    if sid > 0 and Player(sid).state.isCuffed then return true end
                end
            end
            return false
        end,
        onSelect = function(data)
            local maxSeats = GetVehicleMaxNumberOfPassengers(data.entity)
            for seat = -1, maxSeats - 1 do
                local pasajero = GetPedInVehicleSeat(data.entity, seat)
                if pasajero ~= 0 and pasajero ~= PlayerPedId() then
                    local sid = GetPlayerServerId(NetworkGetPlayerIndexFromPed(pasajero))
                    if sid > 0 and Player(sid).state.isCuffed then
                        TriggerServerEvent('lrp_police:sacarDelCoche', sid)
                        return
                    end
                end
            end
        end,
    },
})

abrirMenuGaraje = function(grado)
    local opciones = {}
    for _, v in ipairs(Config.VehiculosGaraje) do
        if grado >= v.grado then
            local opt = {
                title    = v.label,
                icon     = 'fas fa-car',
                onSelect = function()
                    spawnVehiculo(v.modelo)
                end,
            }
            if grado < v.grado then
                opt.description = ('Requiere grado %d'):format(v.grado)
                opt.disabled    = true
            end
            table.insert(opciones, opt)
        end
    end

    if #opciones == 0 then
        return lib.notify({ type = 'error', description = 'No tenés acceso a ningún vehículo.' })
    end

    lib.registerContext({
        id      = 'lrp_police_garaje',
        title   = 'Garaje Policial',
        options = opciones,
    })
    lib.showContext('lrp_police_garaje')
end

-- ─────────────────────────────────────────────────────────────
-- Vestier — varios puntos (Config.Lockers), área azul en el piso + tecla
-- [E], lista de uniformes guardados (2026-07-22, pedido del usuario).
-- ─────────────────────────────────────────────────────────────
local function abrirMenuVestier()
    local data      = lib.callback.await('lrp_police:obtenerUniformes', false)
    local uniformes = data and data.uniformes or {}
    local esJefe    = data and data.esJefe or false
    local opciones  = {}

    if not uniformes or #uniformes == 0 then
        table.insert(opciones, { title = 'No hay uniformes guardados todavía.', icon = 'fas fa-shirt', disabled = true })
    else
        for _, u in ipairs(uniformes) do
            table.insert(opciones, {
                title       = u.nombre,
                description = enServicio and 'Cambiarse a este uniforme' or 'Entrar en servicio con este uniforme',
                icon        = 'fas fa-shirt',
                onSelect    = function()
                    if enServicio then
                        TriggerServerEvent('lrp_police:cambiarUniforme', u.id)
                    else
                        TriggerServerEvent('lrp_police:entrarServicioConUniforme', u.id)
                    end
                end,
            })
        end
    end

    if enServicio then
        table.insert(opciones, {
            title       = 'Quitarse uniforme y salir de servicio',
            icon        = 'fas fa-right-from-bracket',
            iconColor   = '#f87171',
            onSelect    = function() TriggerServerEvent('lrp_police:toggleServicio') end,
        })
    end

    -- Guardar/borrar uniformes: solo visible para el Jefe de Policía (grado
    -- 12) -- el resto del cuerpo solo puede ponerse/quitarse uniformes.
    if esJefe then
        table.insert(opciones, {
            title       = 'Guardar uniforme actual como nuevo',
            description = 'Agrega tu ropa puesta ahora a la lista',
            icon        = 'fas fa-floppy-disk',
            onSelect    = function()
                local input = lib.inputDialog('Guardar uniforme', {
                    { type = 'input', label = 'Nombre del uniforme', required = true, max = 50 },
                })
                if not input or not input[1] then return end
                local apariencia = exports['ox-appearance']:getPedAppearance(PlayerPedId())
                TriggerServerEvent('lrp_police:guardarUniforme', apariencia, input[1])
            end,
        })

        if uniformes and #uniformes > 0 then
            local opcionesBorrar = {}
            for _, u in ipairs(uniformes) do
                table.insert(opcionesBorrar, {
                    title    = u.nombre,
                    icon     = 'fas fa-trash',
                    onSelect = function() TriggerServerEvent('lrp_police:eliminarUniforme', u.id) end,
                })
            end
            table.insert(opciones, {
                title       = 'Borrar un uniforme',
                icon        = 'fas fa-trash',
                menu        = 'lrp_police_vestier_borrar',
            })
            lib.registerContext({ id = 'lrp_police_vestier_borrar', title = 'Borrar uniforme', menu = 'lrp_police_vestier', options = opcionesBorrar })
        end
    end

    lib.registerContext({ id = 'lrp_police_vestier', title = 'Vestier', options = opciones })
    lib.showContext('lrp_police_vestier')
end

local lockerPuntos   = {}
local lockerDebounce = 0

CreateThread(function()
    while true do
        local sleep = 1000

        if #lockerPuntos > 0 then
            local ped       = PlayerPedId()
            local pedCoords = GetEntityCoords(ped)
            local cercano, distCercano = nil, 2.5

            for _, punto in ipairs(lockerPuntos) do
                local dist = #(pedCoords - punto)
                if dist < distCercano then
                    cercano, distCercano = punto, dist
                end
            end

            if cercano then
                sleep = 0
                -- Marcador azul en el piso, mismo estilo que el ascensor
                -- (mps-elevator) para que se sienta consistente.
                DrawMarker(2, cercano.x, cercano.y, cercano.z + 0.5,
                    0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.75, 0.75, 0.75,
                    30, 144, 255, 150, false, false, 2, false, nil, nil, false)

                if GetGameTimer() > lockerDebounce then
                    mostrarAviso('[E] Vestier')

                    if IsDisabledControlJustReleased(0, 38) then
                        lockerDebounce = GetGameTimer() + 2000
                        abrirMenuVestier()
                    end
                end
            end
        end

        Wait(sleep)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Pago de multas — zona de proximidad (CUALQUIER jugador, no solo policías)
-- ─────────────────────────────────────────────────────────────
local function abrirMenuMultas()
    local multas = lib.callback.await('lrp_police:obtenerMisMultas', false)
    local opciones = {}

    if not multas or #multas == 0 then
        table.insert(opciones, { title = 'No tenés multas pendientes.', icon = 'fas fa-circle-check', disabled = true })
    else
        for _, m in ipairs(multas) do
            table.insert(opciones, {
                title       = ('$%s'):format(exports['lrp_core']:formatearDinero(m.monto)),
                description = m.description .. (m.recargo > 0 and (' (incluye %d%% de interés por mora)'):format(math.floor(m.recargo * 100 + 0.5)) or ''),
                icon        = 'fas fa-triangle-exclamation',
                iconColor   = '#f87171',
                onSelect    = function()
                    TriggerServerEvent('lrp_police:pagarMulta', m.id)
                end,
            })
        end
    end

    lib.registerContext({ id = 'lrp_pago_multas', title = 'Pagar Multas', options = opciones })
    lib.showContext('lrp_pago_multas')
end

local pagoMultasPos      = nil
local pagoMultasDebounce = 0

CreateThread(function()
    while true do
        if pagoMultasPos then
            local ped       = PlayerPedId()
            local pedCoords = GetEntityCoords(ped)
            local dist      = #(pedCoords - pagoMultasPos)

            if dist < 2.0 then
                if GetGameTimer() > pagoMultasDebounce then
                    mostrarAviso('[E] Pagar Multas')

                    if IsDisabledControlJustReleased(0, 38) then
                        pagoMultasDebounce = GetGameTimer() + 2000
                        abrirMenuMultas()
                    end
                    Wait(0)
                else
                    Wait(100)
                end
            else
                Wait(500)
            end
        else
            Wait(1000)
        end
    end
end)

local function inicializar()
    lockerPuntos = {}
    for _, p in ipairs(Config.Lockers) do
        table.insert(lockerPuntos, vec3(p.x, p.y, p.z))
    end
    pagoMultasPos = vec3(Config.PagoMultas.x, Config.PagoMultas.y, Config.PagoMultas.z)
end

AddEventHandler('ox:playerLoaded', inicializar)

-- Al hacer ensure lrp_police con el jugador ya conectado,
-- ox:playerLoaded no vuelve a dispararse → inicializar manualmente
AddEventHandler('onClientResourceStart', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    CreateThread(function()
        Wait(500)
        inicializar()
    end)
end)

-- ─────────────────────────────────────────────────────────────
-- Servidor autoriza entrar en servicio → aplica uniforme
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:autorizarServicio')
AddEventHandler('lrp_police:autorizarServicio', function(grado, apariencia)
    enServicio   = true
    gradoPolicia = grado
    TriggerServerEvent('ox:setPlayerInService', 'police')

    -- Guardar apariencia civil completa antes de aplicar el uniforme
    aparenciaCivil = exports['ox-appearance']:getPedAppearance(PlayerPedId())

    if apariencia and next(apariencia) then
        exports['ox-appearance']:setPlayerAppearance(apariencia)
    else
        lib.notify({
            type        = 'inform',
            description = 'No tenés uniforme guardado. Vístete y usá "Guardar uniforme actual" en el casillero.',
            duration    = 8000,
        })
    end

    darArmas()
    lib.notify({
        title       = 'En servicio',
        description = ('Bienvenido, %s.'):format(Config.Grados[grado] or 'Oficial'),
        type        = 'success',
    })
    -- Local (no por red): si el menú F5 está abierto, que se actualice solo.
    TriggerEvent('lrp_core:refrescarMenuPerfil')
end)

-- ─────────────────────────────────────────────────────────────
-- Cambio de uniforme SIN salir de servicio (elegido desde el vestier
-- estando ya en servicio) -- no toca armas ni el estado de servicio.
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:aplicarUniforme')
AddEventHandler('lrp_police:aplicarUniforme', function(apariencia)
    if apariencia and next(apariencia) then
        exports['ox-appearance']:setPlayerAppearance(apariencia)
        lib.notify({ type = 'success', description = 'Uniforme cambiado.' })
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Servidor autoriza salir del servicio → restaura apariencia civil
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:salirServicio')
AddEventHandler('lrp_police:salirServicio', function()
    enServicio = false
    escoltandoTarget = nil
    TriggerServerEvent('ox:setPlayerInService', false)

    if aparenciaCivil then
        exports['ox-appearance']:setPlayerAppearance(aparenciaCivil)
        aparenciaCivil = nil
    end

    quitarArmas()
    eliminarVehiculoPolicial()
    gradoPolicia = 1
    lib.notify({ type = 'inform', description = 'Has salido del servicio.' })
    -- Local (no por red): si el menú F5 está abierto, que se actualice solo.
    TriggerEvent('lrp_core:refrescarMenuPerfil')
end)

-- ─────────────────────────────────────────────────────────────
-- Acciones policiales via ox_target (Multar / Meter al coche / Ver antecedentes)
-- ─────────────────────────────────────────────────────────────
exports.ox_target:addGlobalPlayer({
    {
        name        = 'lrp_multar',
        icon        = 'fas fa-file-invoice-dollar',
        label       = 'Multar',
        distance    = 3.0,
        canInteract = function()
            return enServicio
        end,
        onSelect = function(data)
            local input = lib.inputDialog('Emitir multa', {
                { type = 'number', label = 'Monto ($)', required = true, min = 1, step = 1 },
                { type = 'input',  label = 'Razón',     required = true },
            })
            if not input then return end

            local targetId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))
            TriggerServerEvent('lrp_police:multarTarget', targetId, tonumber(input[1]), input[2])
        end,
    },
    {
        name        = 'lrp_ficha_ciudadana',
        icon        = 'fas fa-id-card',
        label       = 'Ficha ciudadana',
        distance    = 3.0,
        canInteract = function()
            return enServicio
        end,
        onSelect = function(data)
            local targetId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))
            TriggerServerEvent('lrp_police:consultarCiudadano', targetId)
        end,
    },
    {
        name        = 'lrp_requisar',
        icon        = 'fas fa-search',
        label       = 'Requisar',
        distance    = 2.0,
        canInteract = function(entity)
            local serverId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity))
            local st       = Player(serverId).state

            -- Cadáver: cualquiera puede requisar, sin pedir esposas.
            if st.isDead then return true end

            if not st.isCuffed then return false end
            -- Policía siempre puede; civil solo si tiene handcuffs
            if enServicio then return true end
            return exports['ox_inventory']:GetItemCount('handcuffs') > 0
        end,
        onSelect = function(data)
            local targetServerId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))

            -- Animación de cacheo: "custom@police" asumía que rpemotes-reborn
            -- estaba instalado -- NUNCA lo estuvo, por eso tiraba error y
            -- cortaba toda la función (nunca llegaba a requisar de verdad).
            -- 'rcmjosh4'/'josh_search_loop' (primer reemplazo) resultó ser
            -- la animación de la persona SIENDO cacheada, no la de cachear
            -- -- se ve como si el policía tuviera las manos arriba en vez
            -- de estar revisando al detenido.
            -- Reemplazado por 'missbigscore2aig_7@driver'/'boot_r_loop':
            -- animación nativa de Rockstar de agacharse a revisar la bota/
            -- pierna, parte de la combinación de cacheo policial documentada
            -- por la comunidad (recurso StopThePed) -- esta vez SÍ es la
            -- persona haciendo la revisión, no la que la recibe.
            -- Envuelta en pcall: si algún día el nombre resultara inválido,
            -- que requisar funcione igual (sin animación) en vez de romper
            -- toda la función de nuevo.
            pcall(function()
                lib.requestAnimDict('missbigscore2aig_7@driver')
                TaskPlayAnim(PlayerPedId(), 'missbigscore2aig_7@driver', 'boot_r_loop', 8.0, -8.0, 3500, 1, 0, false, false, false)
            end)

            exports['ox_inventory']:openInventory('player', targetServerId)
        end,
    },
    {
        name        = 'lrp_esposar',
        icon        = 'fas fa-handcuffs',
        label       = 'Esposar',
        distance    = 2.5,
        canInteract = function(entity)
            if esposando then return false end
            local serverId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity))
            if Player(serverId).state.isCuffed then return false end
            -- Esposas físicas siempre requeridas, sea policía o civil.
            if exports['ox_inventory']:GetItemCount('handcuffs') <= 0 then return false end
            -- Policía en servicio: puede esposar a cualquiera (con esposas encima)
            if enServicio then return true end
            -- Civil: además necesita que el target tenga las manos arriba
            return Player(serverId).state.isHandsUp == true
        end,
        onSelect = function(data)
            esposando = true
            local targetId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))
            reproducirAnimacionEsposar(data.entity)
            TriggerServerEvent('lrp_police:esposarJugador', targetId)
        end,
    },
    {
        name        = 'lrp_desEsposar',
        icon        = 'fas fa-unlock',
        label       = 'Desesposar',
        distance    = 2.5,
        canInteract = function(entity)
            local serverId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity))
            if not Player(serverId).state.isCuffed then return false end
            if enServicio then return true end
            -- Civil: necesita llave de esposas en inventario
            return exports['ox_inventory']:GetItemCount('handcuffkey') > 0
        end,
        onSelect = function(data)
            local targetId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))
            TriggerServerEvent('lrp_police:desEsposarJugador', targetId)
        end,
    },
    {
        name        = 'lrp_escoltar',
        icon        = 'fas fa-person-walking-arrow-right',
        label       = 'Escoltar',
        distance    = 2.5,
        canInteract = function(entity)
            if not enServicio then return false end
            local serverId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity))
            return Player(serverId).state.isCuffed == true
                and not Player(serverId).state.isEscorted
        end,
        onSelect = function(data)
            local targetId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))
            escoltandoTarget = targetId
            TriggerServerEvent('lrp_police:escoltarJugador', targetId)
        end,
    },
    {
        -- IMPORTANTE: los peds que son jugadores SIEMPRE se resuelven contra
        -- addGlobalPlayer en ox_target (ver client/api.lua: options_mt:set ignora
        -- localEntities cuando IsPedAPlayer(entity) es true). Por eso "Soltar escolta"
        -- debe vivir acá y no como addLocalEntity sobre el ped esposado.
        name        = 'lrp_detener_escolta',
        icon        = 'fas fa-hand',
        label       = 'Soltar escolta',
        distance    = 3.0,
        canInteract = function(entity)
            if not escoltandoTarget then return false end
            local serverId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity))
            return serverId == escoltandoTarget
        end,
        onSelect = function()
            local target = escoltandoTarget
            escoltandoTarget = nil
            TriggerServerEvent('lrp_police:detenerEscolta', target)
        end,
    },
})



-- ─────────────────────────────────────────────────────────────
-- Recibir orden del servidor: meterse al vehículo policial
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:entrarAlCoche')
AddEventHandler('lrp_police:entrarAlCoche', function(vehiculoNet, asiento)
    local vehiculo = NetworkGetEntityFromNetworkId(vehiculoNet)
    if not DoesEntityExist(vehiculo) then return end
    -- lrp_core hace todo el trámite (cortar escolta a pie + sentar en el
    -- vehículo) en un solo hilo -- ver lrp_core/client/keybinds.lua para el
    -- por qué. Evento LOCAL (TriggerEvent, no por red): ambos recursos
    -- corren en el mismo cliente.
    TriggerEvent('lrp_core:meterEsposadoEnVehiculo', vehiculo, asiento)
end)

-- ─────────────────────────────────────────────────────────────
-- Sistema de alertas -- rediseñado 2026-07-22 a pedido del usuario:
--   1. Nunca se muestra el nombre de quien llama/comete el hecho, solo el
--      mensaje del incidente (ver server/main.lua -- ya no lo manda).
--   2. La lista real vive en el SERVIDOR -- acá solo se guarda una copia
--      local que se sincroniza por eventos + se refresca de cero cada vez
--      que se abre el panel (por si el oficial recién entró en servicio y
--      se perdió alertas que ya estaban activas).
--   3. Marcar una alerta en el mapa YA NO la saca de la lista -- varios
--      oficiales pueden responder a la misma. Se borra sola a los 15 min
--      (avisado por el servidor con 'alertaExpirada').
-- ─────────────────────────────────────────────────────────────
local ultimaAlertaCoords = nil
local alertas911         = {} -- [id] = { id, mensaje, x, y, z, calle, creada }

-- El servidor pide las coordenadas del llamante al cliente
RegisterNetEvent('lrp_police:pedirCoords911')
AddEventHandler('lrp_police:pedirCoords911', function()
    local coords = GetEntityCoords(PlayerPedId())
    local calle  = GetStreetNameFromHashKey(GetStreetNameAtCoord(coords.x, coords.y, coords.z))
    TriggerServerEvent('lrp_police:despachar911', coords.x, coords.y, coords.z, calle)
end)

-- Policías reciben la alerta -- ya NO arma el blip ni el waypoint acá, solo
-- avisa (sonido + notificación corta) y la guarda en la lista. El blip se
-- arma recién cuando el oficial la elige en el panel F3.
RegisterNetEvent('lrp_police:alertaNueva')
AddEventHandler('lrp_police:alertaNueva', function(alerta)
    alertas911[alerta.id] = alerta

    PlaySoundFrontend(-1, 'BACK', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)

    lib.notify({
        title       = '🚨  EMERGENCIA',
        description = 'Nueva alerta -- abrí el panel (F3) para verla y marcarla en el mapa.',
        type        = 'error',
        duration    = 8000,
        position    = 'top-right',
    })
end)

-- El servidor avisa que una alerta venció (15 min) -- se saca de la lista
-- de TODOS los oficiales en servicio a la vez.
RegisterNetEvent('lrp_police:alertaExpirada')
AddEventHandler('lrp_police:alertaExpirada', function(id)
    alertas911[id] = nil
end)

-- Panel de alertas -- solo con el oficial en servicio. Al elegir una
-- alerta: la marca en el mapa (blip + waypoint) y avisa por radio a los
-- demás -- pero NO la saca de la lista, cualquier otro oficial puede
-- marcarla también.
lib.addKeybind({
    name        = 'lrp_panel_alertas911',
    description = 'Panel de alertas (policía)',
    defaultKey  = 'F3',
    onPressed   = function()
        -- Sin esto, CUALQUIER jugador (desempleado incluido) recibía el
        -- aviso de "estar en servicio" al tocar F3 -- este keybind corre
        -- para todos los clientes, no solo policías. Ahora solo policías
        -- reales ven algún mensaje; el resto no ve nada.
        -- pcall: si el personaje todavía no cargó, getGroup puede tirar
        -- error -- en ese caso tampoco hay que mostrar nada.
        --
        -- IMPORTANTE: Ox.GetPlayer().getGroup(...) con PUNTO, nunca con dos
        -- puntos (:) -- lib/client/player.lua de ox_core cachea el método la
        -- primera vez que se accede vía un __index a medida ("Support for
        -- `player.method` rather than self (:) syntax", comentario textual
        -- del archivo). Llamado con ':' el propio objeto se pasa dos veces
        -- como 'self' y el argumento real ('police') se termina descartando
        -- -- getGroup devuelve nil SIEMPRE aunque el jugador sí tenga el
        -- grupo (confirmado con getGroups() y con exports.ox_core:CallPlayer
        -- directo, ambos SÍ devuelven el grado correcto). Bug encontrado y
        -- diagnosticado 2026-08-07 -- única ocurrencia de este patrón roto
        -- en todo el proyecto.
        local ok, grado = pcall(function() return Ox.GetPlayer().getGroup('police') end)
        if not ok or (grado or 0) <= 0 then return end

        if not enServicio then
            return lib.notify({ type = 'error', description = 'Tenés que estar en servicio para ver las alertas.' })
        end

        -- Refresco real desde el servidor -- garantiza ver la lista
        -- verdadera (por si recién entraste en servicio, o se perdió algún
        -- evento puntual).
        local okCb, lista, ahoraServidor = pcall(lib.callback.await, 'lrp_police:obtenerAlertas', false)
        if not okCb then
            return lib.notify({ type = 'error', description = 'Error al pedir las alertas al servidor (ver consola F8).' })
        end
        lista = lista or {}
        ahoraServidor = ahoraServidor or 0
        alertas911 = {}
        for _, a in ipairs(lista) do alertas911[a.id] = a end

        local ordenadas = {}
        for _, a in pairs(alertas911) do table.insert(ordenadas, a) end
        table.sort(ordenadas, function(a, b) return a.creada < b.creada end)

        if #ordenadas == 0 then
            return lib.notify({ type = 'inform', description = 'No hay alertas pendientes.' })
        end

        local opciones = {}
        for _, a in ipairs(ordenadas) do
            local minutos = math.floor((ahoraServidor - a.creada) / 60)
            table.insert(opciones, {
                title       = ('🚨 %s'):format(a.mensaje),
                description = ('📍 %s  ·  hace %d min'):format(a.calle ~= '' and a.calle or 'ubicación marcada', minutos),
                icon        = 'fas fa-triangle-exclamation',
                onSelect    = function()
                    ultimaAlertaCoords = vec3(a.x, a.y, a.z)

                    local blip = AddBlipForCoord(a.x, a.y, a.z)
                    SetBlipSprite(blip, 161)
                    SetBlipColour(blip, 1)
                    SetBlipScale(blip, 1.3)
                    SetBlipAsShortRange(blip, false)
                    BeginTextCommandSetBlipName('STRING')
                    AddTextComponentString(a.mensaje)
                    EndTextCommandSetBlipName(blip)
                    -- Bajado de 10 a 2 minutos (2026-07-20, pedido del
                    -- usuario) -- para no llenar el mapa de alertas viejas.
                    CreateThread(function()
                        Wait(120000)
                        if DoesBlipExist(blip) then RemoveBlip(blip) end
                    end)

                    SetNewWaypoint(a.x, a.y)
                    TriggerServerEvent('lrp_police:radioRespuesta', 'Respondiendo a: ' .. a.mensaje)

                    lib.notify({ type = 'success', description = 'Alerta marcada en el mapa.' })
                end,
            })
        end

        lib.registerContext({ id = 'lrp_panel_alertas911', title = ('Alertas activas (%d)'):format(#ordenadas), options = opciones })
        lib.showContext('lrp_panel_alertas911')
    end,
})

-- /responder [mensaje] -- se mantiene como atajo rápido por chat a la
-- última alerta MARCADA desde el panel (o recibida, si nunca se abrió el
-- panel) -- no reemplaza al panel, es un alias para no forzar a nadie a
-- usar F3 si prefiere texto.
RegisterCommand('responder', function(source, args)
    if not enServicio then
        return lib.notify({ type = 'error', description = 'Debes estar en servicio para responder alertas.' })
    end
    if not ultimaAlertaCoords then
        return lib.notify({ type = 'error', description = 'No hay ninguna alerta marcada -- abrí el panel (F3) primero.' })
    end

    SetNewWaypoint(ultimaAlertaCoords.x, ultimaAlertaCoords.y)

    local mensaje = #args > 0 and table.concat(args, ' ') or 'En camino'
    TriggerServerEvent('lrp_police:radioRespuesta', mensaje)
end, false)

-- Recibir respuesta de radio de otro oficial
RegisterNetEvent('lrp_police:recibirRespuesta')
AddEventHandler('lrp_police:recibirRespuesta', function(nombreOficial, mensaje)
    lib.notify({
        title       = '📻 Radio Policial',
        description = ('**%s:** %s'):format(nombreOficial, mensaje),
        type        = 'inform',
        duration    = 8000,
        position    = 'top-right',
    })
end)

-- ─────────────────────────────────────────────────────────────
-- Notificación de sueldo recibido
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:pagarSalario')
AddEventHandler('lrp_police:pagarSalario', function(monto, intervalo)
    lib.notify({
        title       = 'Sueldo recibido',
        description = ('$%s depositados en tu cuenta bancaria por %d min de servicio.'):format(exports['lrp_core']:formatearDinero(monto), intervalo),
        type        = 'success',
        duration    = 8000,
        position    = 'top-right',
    })
end)

-- ─────────────────────────────────────────────────────────────
-- Mostrar ficha ciudadana completa
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:mostrarFicha')
AddEventHandler('lrp_police:mostrarFicha', function(datos)
    if not datos then return end

    local opciones = {
        {
            title       = datos.nombre,
            description = ('ID #%d  |  Trabajo: %s'):format(datos.charId, datos.trabajo or 'Ciudadano'),
            icon        = 'fas fa-user',
            disabled    = true,
        },
        {
            title       = 'Licencias',
            description = ('Conducción: %s   Arma: %s'):format(
                datos.licConduccion and '✅ Vigente' or '❌ Sin licencia',
                datos.licArma       and '✅ Vigente' or '❌ Sin licencia'
            ),
            icon        = 'fas fa-id-card',
            disabled    = true,
        },
    }

    if not datos.registros or #datos.registros == 0 then
        table.insert(opciones, {
            title    = 'Sin antecedentes registrados',
            icon     = 'fas fa-check-circle',
            disabled = true,
        })
    else
        for _, r in ipairs(datos.registros) do
            local desc = r.description
            if r.fine_amount then
                desc = desc .. ('  |  $%s %s'):format(
                    exports['lrp_core']:formatearDinero(r.fine_amount),
                    r.fine_paid == 1 and '[pagada]' or '[pendiente]'
                )
            end
            table.insert(opciones, {
                title       = r.type:upper(),
                description = desc,
                icon        = 'fas fa-file-alt',
                disabled    = true,
            })
        end
    end

    lib.registerContext({
        id      = 'lrp_ficha_ciudadana',
        title   = 'Ficha Ciudadana',
        options = opciones,
    })
    lib.showContext('lrp_ficha_ciudadana')
end)
