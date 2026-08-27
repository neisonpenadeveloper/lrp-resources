-- ─────────────────────────────────────────────────────────────
-- Garaje de la banda -- mismo funcionamiento que el garaje de ciudadanos
-- (lrp_garages), pero compartido: cualquier miembro ve la lista (desde
-- F7 → Vehículos), y solo puede sacar/guardar/regresar estando físicamente
-- en la base (mismo radio que reclutar).
-- ─────────────────────────────────────────────────────────────
local vehiculoActualGaraje   = nil
local vehiculoActualGarajeId = nil
local garajePos = vec3(Config.Garaje.x, Config.Garaje.y, Config.Garaje.z)

-- Texto dibujado nativo -- mismo bug de lib.showTextUI ya confirmado en
-- todo el resto del proyecto.
local function mostrarAvisoGaraje(texto)
    SetTextFont(4)
    SetTextScale(0.35, 0.35)
    SetTextColour(255, 255, 255, 215)
    SetTextOutline()
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString(texto)
    DrawText(0.5, 0.85)
end

lib.callback.register('lrp_gangs:modeloValido', function(model)
    local hash = GetHashKey(model)
    return IsModelInCdimage(hash) and IsModelAVehicle(hash)
end)

function abrirMenuGarajeBanda()
    local vehiculos = lib.callback.await('lrp_gangs:obtenerVehiculosGaraje', false)
    if not vehiculos then
        return lib.notify({ type = 'error', description = 'No sos parte de ninguna banda.' })
    end
    if #vehiculos == 0 then
        return lib.notify({ type = 'inform', description = 'La banda todavía no tiene vehículos asignados.' })
    end

    local opciones = {}

    -- Placa REAL de lo que estoy manejando ahora mismo (no una variable de
    -- "yo lo saqué" -- el garaje es compartido, cualquier miembro puede
    -- estar sentado en un auto que sacó OTRO, o haberse reconectado
    -- mientras lo manejaba).
    local placaActual = nil
    local miVehiculoActual = GetVehiclePedIsIn(PlayerPedId(), false)
    if miVehiculoActual ~= 0 and DoesEntityExist(miVehiculoActual)
        and GetPedInVehicleSeat(miVehiculoActual, -1) == PlayerPedId() then
        placaActual = GetVehicleNumberPlateText(miVehiculoActual):gsub('%s+', '')
    end

    for _, v in ipairs(vehiculos) do
        local enCalle        = v.stored == 0 or v.stored == false
        local esElQueTraigo  = enCalle and placaActual and v.plate == placaActual

        if esElQueTraigo then
            table.insert(opciones, {
                title       = 'Guardar ' .. v.model:upper(),
                description = 'Devolver a la base de la banda (gratis)',
                icon        = 'fas fa-warehouse',
                onSelect    = function()
                    local mods = exports['lrp_mechanic']:capturarModsVehiculo(miVehiculoActual)
                    -- Combustible (2026-08-04): el garaje de banda persiste
                    -- igual que el de jugador -- pcall por si lrp_gasolina
                    -- no está corriendo, ver lrp_garages/client/main.lua.
                    local okComb, combustible = pcall(function()
                        return exports['lrp_gasolina']:capturarCombustible(miVehiculoActual)
                    end)
                    if okComb then mods.combustible = combustible end
                    TriggerServerEvent('lrp_gangs:guardarVehiculoGaraje', mods, v.id)
                end,
            })
        elseif enCalle then
            table.insert(opciones, {
                title       = v.model:upper(),
                description = ('Placa: %s  |  🔴 Afuera — Regresar ($%s)'):format(v.plate, exports['lrp_core']:formatearDinero(Config.CostoRegresoGaraje)),
                icon        = 'fas fa-rotate-left',
                onSelect    = function()
                    TriggerServerEvent('lrp_gangs:regresarVehiculoGaraje', v.id)
                end,
            })
        else
            table.insert(opciones, {
                title       = v.model:upper(),
                description = ('Placa: %s  |  🟢 En la base'):format(v.plate),
                icon        = 'fas fa-car',
                onSelect    = function()
                    TriggerServerEvent('lrp_gangs:sacarVehiculoGaraje', v.id)
                end,
            })
        end
    end

    lib.registerContext({ id = 'lrp_gangs_garaje', title = 'Vehículos de la banda', options = opciones })
    lib.showContext('lrp_gangs_garaje')
end

RegisterNetEvent('lrp_gangs:spawnearVehiculoGaraje')
AddEventHandler('lrp_gangs:spawnearVehiculoGaraje', function(model, plate, vehicleId, px, py, pz, modsJson)
    if vehiculoActualGaraje and DoesEntityExist(vehiculoActualGaraje) then
        DeleteEntity(vehiculoActualGaraje)
        vehiculoActualGaraje = nil
    end

    local hash = GetHashKey(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then
        return lib.notify({ type = 'error', description = 'El modelo de este vehículo no es válido. Avisale a un admin.' })
    end

    RequestModel(hash)
    while not HasModelLoaded(hash) do Wait(100) end

    TriggerServerEvent('lrp_carlock:avisarVehiculoTrabajo', hash)
    local veh = CreateVehicle(hash, px, py, pz, Config.Garaje.h, true, false)
    SetVehicleNumberPlateText(veh, plate)
    SetPedIntoVehicle(PlayerPedId(), veh, -1)
    SetModelAsNoLongerNeeded(hash)

    if modsJson and modsJson ~= '' then
        local datos = json.decode(modsJson)
        exports['lrp_mechanic']:aplicarModsVehiculo(veh, datos)

        -- Combustible persistido (2026-08-04) -- mismo patrón que
        -- lrp_garages, pcall por si lrp_gasolina no está corriendo.
        if datos.combustible then
            pcall(function()
                exports['lrp_gasolina']:aplicarCombustible(veh, datos.combustible)
            end)
        end
    end

    vehiculoActualGaraje   = veh
    vehiculoActualGarajeId = vehicleId

    -- El servidor detecta este vehículo solo (evento 'entityCreated'), no
    -- hace falta avisarle nada -- ver auditoría 2026-07-19 en server/garaje.lua.

    lib.notify({ type = 'success', description = ('%s retirado de la base.'):format(model:upper()) })
end)

RegisterNetEvent('lrp_gangs:vehiculoGuardadoGaraje')
AddEventHandler('lrp_gangs:vehiculoGuardadoGaraje', function()
    -- Borrar lo que esté manejando ESTE cliente ahora mismo (no una
    -- referencia vieja de "yo lo saqué") -- así funciona sin importar quién
    -- lo haya sacado originalmente.
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 and DoesEntityExist(veh) and GetPedInVehicleSeat(veh, -1) == ped then
        DeleteEntity(veh)
    elseif vehiculoActualGaraje and DoesEntityExist(vehiculoActualGaraje) then
        DeleteEntity(vehiculoActualGaraje)
    end
    vehiculoActualGaraje   = nil
    vehiculoActualGarajeId = nil
end)

-- ─────────────────────────────────────────────────────────────
-- Ubicación física del garaje -- blip + marcador en el piso visible para
-- CUALQUIER miembro de la banda (a diferencia del de reclutar, que es solo
-- del líder), y tecla E directa acá -- no hace falta pasar por F7. El blip
-- se re-evalúa en vivo con 'ox:setGroup' (aparece/desaparece al toque si
-- te reclutan/expulsan, sin reconectar) -- antes se creaba sin chequeo,
-- visible en el mapa de cualquier jugador.
-- ─────────────────────────────────────────────────────────────
local blipGaraje = nil

local function actualizarBlipGaraje()
    local soyMiembro = lib.callback.await('lrp_gangs:soyMiembro', false) or false

    if soyMiembro and not blipGaraje then
        blipGaraje = AddBlipForCoord(garajePos.x, garajePos.y, garajePos.z)
        SetBlipSprite(blipGaraje, 357)
        SetBlipColour(blipGaraje, 1)
        SetBlipScale(blipGaraje, 0.8)
        SetBlipAsShortRange(blipGaraje, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString('Garaje de ' .. Config.NombreBanda)
        EndTextCommandSetBlipName(blipGaraje)
    elseif not soyMiembro and blipGaraje then
        RemoveBlip(blipGaraje)
        blipGaraje = nil
    end
end

CreateThread(actualizarBlipGaraje)

RegisterNetEvent('ox:setGroup')
AddEventHandler('ox:setGroup', function(groupName)
    if groupName == 'banda' then actualizarBlipGaraje() end
end)

local esBandaCache        = false
local proximoChequeoGaraje = 0
local debounceGaraje       = 0

CreateThread(function()
    while true do
        local pedCoords = GetEntityCoords(PlayerPedId())
        local dist       = #(pedCoords - garajePos)

        if dist < 15.0 then
            local ahora = GetGameTimer()
            if ahora > proximoChequeoGaraje then
                proximoChequeoGaraje = ahora + 5000
                esBandaCache = lib.callback.await('lrp_gangs:soyMiembro', false) or false
            end

            if esBandaCache then
                DrawMarker(1, garajePos.x, garajePos.y, garajePos.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    1.5, 1.5, 0.5, 0, 200, 120, 150, false, false, 2, false, nil, nil, false)

                if dist < 2.5 then
                    mostrarAvisoGaraje('[E] Garaje de ' .. Config.NombreBanda)
                    if GetGameTimer() > debounceGaraje and IsControlJustPressed(0, 38) then
                        debounceGaraje = GetGameTimer() + 800
                        CreateThread(abrirMenuGarajeBanda)
                    end
                end
            end
            Wait(0)
        else
            Wait(1000)
        end
    end
end)
