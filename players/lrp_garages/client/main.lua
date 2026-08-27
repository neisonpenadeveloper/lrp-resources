local vehiculoActual = nil  -- entity del vehículo activo del jugador
local debounce       = 0

-- Texto dibujado nativo (no lib.showTextUI): esa función no renderiza nada
-- en esta versión de ox_lib pese a llamarse bien (mismo bug encontrado y
-- confirmado hoy en el casillero policial y el panel del Jefe).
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

-- El servidor no puede llamar IsModelInCdimage/IsModelAVehicle (son nativas
-- de cliente) -- /darvehiculo (server/main.lua) le pide esto al cliente del
-- propio admin que ejecuta el comando, para validar el modelo antes de
-- guardarlo en la base de datos.
lib.callback.register('lrp_garages:modeloValido', function(model)
    local hash = GetHashKey(model)
    return IsModelInCdimage(hash) and IsModelAVehicle(hash)
end)

-- Agrega un blip por cada garaje en la lista
CreateThread(function()
    for _, g in ipairs(Config.Garajes) do
        local blip = AddBlipForCoord(g.marker.x, g.marker.y, g.marker.z)
        SetBlipSprite(blip, 357)
        SetBlipColour(blip, 3)
        SetBlipScale(blip, 0.9)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString('Garaje')
        EndTextCommandSetBlipName(blip)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Loop de proximidad -- revisa contra TODOS los garajes de la lista,
-- se queda con el primero en el que estés parado adentro.
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        local ped  = PlayerPedId()
        local pos  = GetEntityCoords(ped)

        local g = nil
        for _, garaje in ipairs(Config.Garajes) do
            if #(pos - garaje.marker) < garaje.radio then
                g = garaje
                break
            end
        end

        if g then
            -- Marcador azul en el suelo (bajado 0.3 respecto al punto de
            -- detección para que el círculo quede pegado al piso, no flotando)
            DrawMarker(1, g.marker.x, g.marker.y, g.marker.z - 0.3,
                0, 0, 0, 0, 0, 0,
                g.radio * 2, g.radio * 2, 0.5,
                30, 120, 255, 120, false, false, 2, false, nil, nil, false)

            -- Si llegaste en un vehículo que NO es el tuyo (cualquier auto
            -- ajeno, una patrulla prestada, etc.), no se puede usar el
            -- garaje -- antes esto dejaba abandonado ese auto ajeno en la
            -- zona al sacar uno de los tuyos (que sí se reemplazaba bien).
            local enVehiculoAjeno = IsPedInAnyVehicle(ped, false)
                and GetVehiclePedIsIn(ped, false) ~= vehiculoActual

            if enVehiculoAjeno then
                mostrarAviso('Bajate del vehículo para usar el garaje')
            else
                mostrarAviso('[E] Garaje')

                if GetGameTimer() > debounce and IsControlJustPressed(0, 38) then
                    debounce = GetGameTimer() + 800
                    abrirMenuGaraje()
                end
            end

            Wait(0)
        else
            Wait(500)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Menú principal del garaje
-- ─────────────────────────────────────────────────────────────
function abrirMenuGaraje()
    local vehiculos = lib.callback.await('lrp_garages:obtenerVehiculos', false)

    if not vehiculos or #vehiculos == 0 then
        return lib.notify({ type = 'inform', description = 'No tenés vehículos registrados.' })
    end

    local opciones = {}

    -- Placa del vehículo que tenés activo ahora mismo, para saber cuál de la
    -- lista es "el mismo que traés puesto" y no cobrarte por ese. OJO: no
    -- alcanza con que el auto exista en el mundo (podés haberlo dejado
    -- parqueado y vuelto a pie) — hay que estar SENTADO en él ahora mismo,
    -- si no, el gratis debe desaparecer y ese auto pasa a ser "regresar $500".
    local placaActual = nil
    if vehiculoActual and DoesEntityExist(vehiculoActual)
        and IsPedInVehicle(PlayerPedId(), vehiculoActual, false) then
        placaActual = GetVehicleNumberPlateText(vehiculoActual):gsub('%s+', '')

        table.insert(opciones, {
            title       = 'Guardar mi vehículo',
            description = 'Devolver el vehículo al garaje (gratis)',
            icon        = 'fas fa-garage',
            onSelect    = function()
                -- No se manda la placa: el servidor ya sabe cuál es tu
                -- vehículo "afuera" y lo confirma por su NetworkId real.
                -- Sí se manda la personalización actual (pintura, rines,
                -- etc.) para que no se pierda al guardar el auto.
                local mods = exports['lrp_mechanic']:capturarModsVehiculo(vehiculoActual)
                -- Daño VISUAL (llantas, vidrios, puertas, abolladuras) --
                -- pcall por si lrp_vehiculodano no está corriendo, que el
                -- guardado no se caiga por la estética.
                local ok, danoVisual = pcall(function()
                    return exports['lrp_vehiculodano']:capturarDanoVisual(vehiculoActual)
                end)
                if ok then mods.danoVisual = danoVisual end
                -- Combustible (2026-08-03) -- mismo patrón, pcall por si
                -- lrp_gasolina no está corriendo.
                local okComb, combustible = pcall(function()
                    return exports['lrp_gasolina']:capturarCombustible(vehiculoActual)
                end)
                if okComb then mods.combustible = combustible end
                TriggerServerEvent('lrp_garages:guardarVehiculo', mods)
            end,
        })
    end

    -- Lista de vehículos del jugador
    for _, v in ipairs(vehiculos) do
        -- oxmysql puede devolver la columna tinyint(1) 'stored' como
        -- booleano (false/true) en vez de número (0/1) segun el driver.
        -- "false == 0" da falso en Lua (tipos distintos), asi que comparar
        -- solo contra 0 clasificaba mal los autos "en la calle" como "en
        -- el garaje". Se acepta cualquiera de las dos formas.
        local enCalle   = v.stored == 0 or v.stored == false
        local esElQueTraigo = enCalle and placaActual and v.plate == placaActual

        if esElQueTraigo then
            -- Es el vehículo que estás manejando ahora mismo: ya tiene su
            -- opción gratis arriba ("Guardar mi vehículo"). No se muestra acá
            -- para no ofrecer cobrarte $500 por un auto que sí tenés en mano.
        elseif enCalle then
            -- Vehículo perdido/olvidado en la calle (ej. tras reconectar, o
            -- lo dejaste en otro lado y volviste a pie): se puede pagar para
            -- "teletransportarlo" de vuelta al garaje. Esto elimina el
            -- vehículo físico esté donde esté, así nunca quedan dos unidades
            -- del mismo vehículo dando vueltas.
            table.insert(opciones, {
                title       = v.model:upper(),
                description = ('Placa: %s  |  🔴 En la calle — Regresar al garaje ($%s)'):format(v.plate, exports['lrp_core']:formatearDinero(Config.CostoRegreso)),
                icon        = 'fas fa-rotate-left',
                onSelect    = function()
                    TriggerServerEvent('lrp_garages:regresarVehiculo', v.id)
                end,
            })
        else
            table.insert(opciones, {
                title       = v.model:upper(),
                description = ('Placa: %s  |  🟢 En garaje'):format(v.plate),
                icon        = 'fas fa-car',
                onSelect    = function()
                    TriggerServerEvent('lrp_garages:sacarVehiculo', v.id)
                end,
            })
        end
    end

    lib.registerContext({
        id      = 'lrp_garaje_menu',
        title   = '🚗 Mi Garaje',
        options = opciones,
    })
    lib.showContext('lrp_garaje_menu')
end

-- ─────────────────────────────────────────────────────────────
-- Spawnear vehículo (orden del servidor, con el cajón YA decidido por él)
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_garages:spawnearVehiculo')
AddEventHandler('lrp_garages:spawnearVehiculo', function(model, plate, vehicleId, px, py, pz, modsJson, spawnH)
    -- Eliminar vehículo anterior si existe
    if vehiculoActual and DoesEntityExist(vehiculoActual) then
        DeleteEntity(vehiculoActual)
        vehiculoActual = nil
    end

    local hash = GetHashKey(model)

    -- Si el modelo no existe (ej. typo de un admin en /darvehiculo), sin este
    -- chequeo el while de abajo esperaría HasModelLoaded para siempre y el
    -- vehículo nunca aparecería, sin ningún aviso de qué pasó.
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then
        return lib.notify({
            type = 'error', description = 'El modelo de este vehículo no es válido. Avisale a un admin.'
        })
    end

    RequestModel(hash)
    while not HasModelLoaded(hash) do Wait(100) end

    local veh = CreateVehicle(hash, px, py, pz, spawnH, true, false)
    SetVehicleNumberPlateText(veh, plate)
    SetPedIntoVehicle(PlayerPedId(), veh, -1)
    SetModelAsNoLongerNeeded(hash)

    -- Reaplicar la personalización guardada (si tiene) -- si no, el auto
    -- siempre saldría de fábrica pese a lo que el jugador pagó.
    if modsJson and modsJson ~= '' then
        local datos = json.decode(modsJson)
        exports['lrp_mechanic']:aplicarModsVehiculo(veh, datos)

        -- Daño VISUAL persistido (llantas pinchadas, vidrios, puertas,
        -- abolladuras) -- se re-aplica ANTES que la vida, porque re-crear
        -- los golpes de chapa también baja las saludes del motor.
        if datos.danoVisual then
            pcall(function()
                exports['lrp_vehiculodano']:aplicarDanoVisual(veh, datos.danoVisual)
            end)
        end

        -- Combustible persistido (2026-08-03) -- mismo patrón que el daño
        -- visual, pcall por si lrp_gasolina no está corriendo.
        -- BUG corregido (2026-08-07): un auto guardado con el tanque casi
        -- vacío salía LLENO al volver a sacarlo -- SetVehicleModKit (arriba,
        -- dentro de aplicarModsVehiculo) tarda un instante en "asentar" del
        -- lado del motor del juego, y ese asentamiento pisaba el combustible
        -- de vuelta a lleno un frame después de aplicarlo acá. Se reaplica
        -- de nuevo medio segundo después como red de seguridad.
        if datos.combustible then
            local litrosGuardados = datos.combustible
            pcall(function()
                exports['lrp_gasolina']:aplicarCombustible(veh, litrosGuardados)
            end)

            CreateThread(function()
                Wait(500)
                if DoesEntityExist(veh) then
                    pcall(function()
                        exports['lrp_gasolina']:aplicarCombustible(veh, litrosGuardados)
                    end)
                end
            end)
        end

        -- Daño persistido (2026-08-02): el auto sale con la MISMA vida de
        -- motor/carrocería con la que se guardó (capturada server-side al
        -- guardar) -- la única forma de recuperarla es un mecánico. Si se
        -- guardó averiado, el statebag lo re-marca el servidor solo
        -- (entityCreated en lrp_garages/server) y lrp_vehiculodano lo hace
        -- cumplir; acá solo se arranca apagado para que se note de una.
        if datos.saludMotor then SetVehicleEngineHealth(veh, datos.saludMotor + 0.0) end
        if datos.saludBody then SetVehicleBodyHealth(veh, datos.saludBody + 0.0) end
        if datos.averiado then
            SetVehicleEngineOn(veh, false, true, true)
        end
    end

    vehiculoActual = veh

    -- El servidor detecta este vehículo solo (evento 'entityCreated'), no
    -- hace falta avisarle nada -- ver auditoría 2026-07-19 en server/main.lua.

    lib.notify({
        type        = 'success',
        description = ('Vehículo %s retirado del garaje.'):format(model:upper()),
        duration    = 5000,
    })
end)

-- ─────────────────────────────────────────────────────────────
-- Guardar confirmado por el servidor
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_garages:vehiculoGuardado')
AddEventHandler('lrp_garages:vehiculoGuardado', function()
    if vehiculoActual and DoesEntityExist(vehiculoActual) then
        DeleteEntity(vehiculoActual)
        vehiculoActual = nil
    end
    lib.notify({ type = 'success', description = 'Vehículo guardado en el garaje.' })
end)

-- ─────────────────────────────────────────────────────────────
-- Regresado al garaje (pagado) confirmado por el servidor
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_garages:vehiculoRegresado')
AddEventHandler('lrp_garages:vehiculoRegresado', function()
    -- Si el vehículo regresado era justo el que tenías activo, límpialo también
    if vehiculoActual and DoesEntityExist(vehiculoActual) then
        DeleteEntity(vehiculoActual)
        vehiculoActual = nil
    end
end)
