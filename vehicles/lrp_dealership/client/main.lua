-- ─────────────────────────────────────────────────────────────
-- Concesionario de coches (2026-07-23) -- pantalla propia (NUI) con el
-- auto real girando en 3D (cámara apuntando a un vehículo de exhibición
-- generado al lado del jugador, no una imagen plana) + estadísticas
-- reales sacadas de natives del propio juego (no inventadas).
-- ─────────────────────────────────────────────────────────────

local statsCalculadas = false
local vehiculoPreview = nil
local camaraPreview = nil
local catalogoAbierto = false
local colorSeleccionado = Config.ColoresBasicos[1].indice
local puntoActual = nil -- Config.Puntos[i] con el que se abrió el catálogo

-- Punto de exhibición (auto + cámara) -- offset LOCAL (derecha, adelante,
-- arriba) relativo a hacia dónde miraba el jugador cuando se confirmó el
-- punto (puntoActual.heading), no a los ejes fijos del mundo -- si no, en
-- un punto con otra orientación (ej. Benny's) el auto podía terminar
-- spawneando adentro de una pared en vez de en el espacio libre real.
local OFFSET_AUTO = vector3(0.0, 4.0, 0.0)
local OFFSET_CAM  = vector3(0.0, -2.0, 1.2)

-- Rota un offset local (derecha=dx, adelante=dy, arriba=dz) según el
-- heading del punto y lo suma a sus coords -- mismo criterio que
-- GetEntityForwardVector (heading 0 = mirando hacia +Y).
local function puntoConOffset(punto, offset)
    local rad = math.rad(punto.heading or 0.0)
    local fwdX, fwdY = -math.sin(rad), math.cos(rad)
    local rightX, rightY = math.cos(rad), math.sin(rad)
    return vector3(
        punto.punto.x + rightX * offset.x + fwdX * offset.y,
        punto.punto.y + rightY * offset.x + fwdY * offset.y,
        punto.punto.z + offset.z
    )
end

-- Blips de todos los concesionarios (2026-08-03/06) -- en el punto de
-- compra de cada uno, no en su puntoSalida (donde en el primero ya hay un
-- blip de garaje, ver lrp_garages/shared/config.lua -- quedan a ~64m de
-- distancia real, no se superponen). Sprite 523 = ícono de auto genérico
-- (radar_sports_car), distinto del 357 (radar_garage) que usa el garaje.
CreateThread(function()
    for _, p in ipairs(Config.Puntos) do
        local blip = AddBlipForCoord(p.punto.x, p.punto.y, p.punto.z)
        SetBlipSprite(blip, 523)
        SetBlipColour(blip, p.blipColor)
        SetBlipScale(blip, 0.9)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString('Concesionario')
        EndTextCommandSetBlipName(blip)
    end
end)

-- Cada punto tiene su propio catálogo (Config.Puntos[i].vehiculos) -- puede
-- repetirse la MISMA tabla entre puntos (ej. Benny's usa Config.Vehiculos
-- tal cual), así que se procesa cada lista distinta una sola vez.
local function listasDeVehiculosUnicas()
    local vistas, listas = {}, {}
    for _, p in ipairs(Config.Puntos) do
        if not vistas[p.vehiculos] then
            vistas[p.vehiculos] = true
            listas[#listas + 1] = p.vehiculos
        end
    end
    return listas
end

local function calcularStatsCrudas()
    local claves = { 'velocidad', 'aceleracion', 'frenado', 'manejo' }

    for _, lista in ipairs(listasDeVehiculosUnicas()) do
        for _, v in ipairs(lista) do
            local hash = GetHashKey(v.model)
            RequestModel(hash)
            local intentos = 0
            while not HasModelLoaded(hash) and intentos < 200 do
                Wait(10)
                intentos = intentos + 1
            end
            if HasModelLoaded(hash) then
                v.crudo = {
                    velocidad   = GetVehicleModelEstimatedMaxSpeed(hash),
                    aceleracion = GetVehicleModelAcceleration(hash),
                    frenado     = GetVehicleModelMaxBraking(hash),
                    manejo      = GetVehicleModelMaxTraction(hash),
                }
                SetModelAsNoLongerNeeded(hash)
            else
                v.crudo = { velocidad = 0, aceleracion = 0, frenado = 0, manejo = 0 }
            end
        end

        -- Normalizar cada estadística 0-100 EN RELACIÓN AL RESTO DE ESE
        -- MISMO catálogo (no hay una escala universal fija que tenga
        -- sentido mostrar tal cual, y mezclar catálogos de puntos distintos
        -- no tendría sentido -- un catálogo de 1 solo auto, como la playa
        -- ahora, cae directo al caso rango<=0 y muestra 50 en todo).
        local minimos, maximos = {}, {}
        for _, clave in ipairs(claves) do
            minimos[clave], maximos[clave] = math.huge, -math.huge
            for _, v in ipairs(lista) do
                local val = v.crudo[clave]
                if val < minimos[clave] then minimos[clave] = val end
                if val > maximos[clave] then maximos[clave] = val end
            end
        end

        for _, v in ipairs(lista) do
            v.stats = {}
            for _, clave in ipairs(claves) do
                local rango = maximos[clave] - minimos[clave]
                if rango <= 0 then
                    v.stats[clave] = 50
                else
                    v.stats[clave] = math.floor(((v.crudo[clave] - minimos[clave]) / rango) * 100)
                end
            end
        end
    end

    statsCalculadas = true
end

local function spawnearPreview(model)
    if vehiculoPreview and DoesEntityExist(vehiculoPreview) then
        DeleteEntity(vehiculoPreview)
        vehiculoPreview = nil
    end

    local hash = GetHashKey(model)
    RequestModel(hash)
    local intentos = 0
    while not HasModelLoaded(hash) and intentos < 200 do
        Wait(10)
        intentos = intentos + 1
    end
    if not HasModelLoaded(hash) then return end

    local base = puntoConOffset(puntoActual, OFFSET_AUTO)
    vehiculoPreview = CreateVehicle(hash, base.x, base.y, base.z, 0.0, false, false, false)
    SetEntityAlpha(vehiculoPreview, 255, false)
    SetVehicleDoorsLocked(vehiculoPreview, 2)
    SetEntityInvincible(vehiculoPreview, true)
    SetEntityCollision(vehiculoPreview, false, false)
    FreezeEntityPosition(vehiculoPreview, true)
    SetVehicleEngineOn(vehiculoPreview, false, true, true)
    SetVehicleColours(vehiculoPreview, colorSeleccionado, colorSeleccionado)
    SetModelAsNoLongerNeeded(hash)
end

local function abrirCatalogoNUI(punto)
    if not statsCalculadas then
        lib.notify({ type = 'error', description = 'Cargando catálogo, esperá un segundo...' })
        return
    end

    catalogoAbierto = true
    puntoActual = punto
    colorSeleccionado = Config.ColoresBasicos[1].indice
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, true)
    SetEntityCoords(ped, punto.punto.x, punto.punto.y, punto.punto.z)
    SetEntityVisible(ped, false, false)

    -- Concesionario sin stock (Config.Puntos[i].vehiculos vacío, ver la
    -- playa post-2026-08-06): se abre igual la NUI (queda "funcional",
    -- muestra "Sin resultados"), pero sin auto de exhibición ni cámara
    -- propia -- no hay nada que mostrar girando.
    if #punto.vehiculos > 0 then
        spawnearPreview(punto.vehiculos[1].model)

        local camPos = puntoConOffset(puntoActual, OFFSET_CAM)
        camaraPreview = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        SetCamCoord(camaraPreview, camPos.x, camPos.y, camPos.z)
        PointCamAtEntity(camaraPreview, vehiculoPreview, 0.0, 0.0, 0.5, true)
        SetCamActive(camaraPreview, true)
        RenderScriptCams(true, true, 500, true, true)
    end

    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'abrir', vehiculos = punto.vehiculos, colores = Config.ColoresBasicos })

    -- Giro lento tipo "vidriera" mientras esté abierto el catálogo.
    CreateThread(function()
        local heading = 0.0
        while catalogoAbierto do
            Wait(0)
            if vehiculoPreview and DoesEntityExist(vehiculoPreview) then
                heading = (heading + 0.3) % 360.0
                SetEntityHeading(vehiculoPreview, heading)
            end
        end
    end)
end

local function cerrarCatalogoNUI()
    catalogoAbierto = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'cerrar' })

    if camaraPreview then
        RenderScriptCams(false, true, 500, true, true)
        DestroyCam(camaraPreview, false)
        camaraPreview = nil
    end
    if vehiculoPreview and DoesEntityExist(vehiculoPreview) then
        DeleteEntity(vehiculoPreview)
        vehiculoPreview = nil
    end

    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    SetEntityVisible(ped, true, false)
end

-- Spawnea el auto recién comprado, manejable, en el puntoSalida del punto
-- donde se compró (puntoActual), con el jugador ya sentado adentro (mismo
-- patrón que lrp_garages al retirar uno).
local function entregarVehiculoComprado(model, placa, colorIndice)
    local hash = GetHashKey(model)
    RequestModel(hash)
    local intentos = 0
    while not HasModelLoaded(hash) and intentos < 200 do
        Wait(10)
        intentos = intentos + 1
    end
    if not HasModelLoaded(hash) then return end

    local s = puntoActual.puntoSalida
    local ped = PlayerPedId()
    SetEntityCoords(ped, s.x, s.y, s.z)

    local veh = CreateVehicle(hash, s.x, s.y, s.z, s.w, true, false)
    SetVehicleNumberPlateText(veh, placa)
    if colorIndice then SetVehicleColours(veh, colorIndice, colorIndice) end
    SetPedIntoVehicle(ped, veh, -1)
    SetModelAsNoLongerNeeded(hash)
end

RegisterNUICallback('cerrar', function(data, cb)
    cerrarCatalogoNUI()
    cb('ok')
end)

RegisterNUICallback('cambiarVehiculo', function(data, cb)
    spawnearPreview(data.model)
    cb('ok')
end)

RegisterNUICallback('cambiarColor', function(data, cb)
    -- Chequeo liviano del lado cliente (solo para no mandar cualquier cosa) --
    -- el server vuelve a validar contra la misma whitelist antes de cobrar y
    -- guardar, así que esto no es lo que garantiza la seguridad acá.
    for _, c in ipairs(Config.ColoresBasicos) do
        if c.indice == data.indice then
            colorSeleccionado = data.indice
            if vehiculoPreview and DoesEntityExist(vehiculoPreview) then
                SetVehicleColours(vehiculoPreview, colorSeleccionado, colorSeleccionado)
            end
            break
        end
    end
    cb('ok')
end)

RegisterNUICallback('comprar', function(data, cb)
    lib.callback('lrp_dealership:comprar', false, function(ok, motivo, model, placa, colorIndice)
        if ok then
            lib.notify({ type = 'success', description = 'Compraste el vehículo.' })
            cerrarCatalogoNUI()
            entregarVehiculoComprado(model, placa, colorIndice)
        else
            lib.notify({ type = 'error', description = motivo or 'No se pudo completar la compra.' })
        end
    end, data.model, data.metodo, colorSeleccionado)
    cb('ok')
end)

CreateThread(function()
    calcularStatsCrudas()
end)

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

local debounce = 0

-- Distancia desde la que ya se dibuja la zona en el piso (para verla venir
-- de lejos, no solo cuando ya se está encima) -- separada de
-- Config.RadioInteraccion, que sigue siendo la distancia real a la que
-- responde la tecla [E].
local RADIO_VISIBLE = 30.0

CreateThread(function()
    while true do
        local sleep = 1000
        local pedCoords = GetEntityCoords(PlayerPedId())

        for _, p in ipairs(Config.Puntos) do
            local dist = #(pedCoords - p.punto)

            if dist < RADIO_VISIBLE and not catalogoAbierto then
                sleep = 0

                -- Zona azul chata en el piso (cilindro, no el chevron
                -- flotante de antes que solo se veía de muy cerca) -- mismo
                -- radio que Config.RadioInteraccion, así la zona pintada
                -- coincide exactamente con donde responde la tecla [E].
                DrawMarker(1, p.punto.x, p.punto.y, p.punto.z - 0.98,
                    0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    Config.RadioInteraccion * 2.0, Config.RadioInteraccion * 2.0, 1.0,
                    40, 110, 230, 140, false, false, 2, false, nil, nil, false)

                if dist < Config.RadioInteraccion then
                    if GetGameTimer() > debounce then
                        mostrarAviso('[E] Ver catálogo')

                        if IsDisabledControlJustReleased(0, 38) then
                            debounce = GetGameTimer() + 1000
                            abrirCatalogoNUI(p)
                        end
                    end
                end
            end
        end

        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() and catalogoAbierto then
        cerrarCatalogoNUI()
    end
end)
