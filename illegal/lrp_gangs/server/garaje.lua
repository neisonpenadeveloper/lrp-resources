-- ─────────────────────────────────────────────────────────────
-- Garaje compartido de la banda -- mismo patrón exacto que lrp_garages
-- (ciudadanos), adaptado a un pool COMPARTIDO por grupo en vez de por
-- personaje: cualquier miembro puede sacar/guardar, pero un vehículo ya
-- "afuera" no lo puede sacar OTRO miembro hasta que vuelva (mismo UPDATE
-- atómico stored=1→0 que ya prueba que funciona bien ahí).
-- ─────────────────────────────────────────────────────────────
math.randomseed(os.time() + 1) -- +1 para no repetir la misma secuencia que lrp_garages si arrancan el mismo segundo

MySQL.ready(function()
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS lrp_gang_vehicles (
            id         INT AUTO_INCREMENT PRIMARY KEY,
            grupo      VARCHAR(20)  NOT NULL,
            model      VARCHAR(50)  NOT NULL,
            plate      VARCHAR(15)  NOT NULL,
            stored     TINYINT      NOT NULL DEFAULT 1,
            mods       LONGTEXT     NULL DEFAULT NULL,
            created_at TIMESTAMP    DEFAULT CURRENT_TIMESTAMP,
            UNIQUE KEY uk_plate (plate)
        )
    ]])
end)

local function generarPlaca()
    local letras = 'ABCDEFGHJKLMNPQRSTUVWXYZ'
    local nums   = '0123456789'
    local p = 'BND'
    for i = 1, 3 do
        local r = math.random(1, #letras)
        p = p .. letras:sub(r, r)
    end
    for i = 1, 2 do
        local r = math.random(1, #nums)
        p = p .. nums:sub(r, r)
    end
    return p
end

local function estaEnElGaraje(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local pos = GetEntityCoords(ped)
    local g   = vec3(Config.Garaje.x, Config.Garaje.y, Config.Garaje.z)
    return #(pos - g) < (Config.RadioGaraje + 2.0)
end

-- Cajones (mismo criterio que lrp_garages, pero solo 2: el cupo máximo de
-- vehículos de una banda).
local NUM_CAJONES     = 2
local cajonOcupadoPor = {}
local cajonDeVehiculo = {}

local function calcularPosicionCajon(indice)
    local rad = math.rad(Config.Garaje.h)
    local dx, dy = math.cos(rad), -math.sin(rad)
    local separacion = 3.5
    local lado = (indice % 2 == 0) and (indice / 2) or -math.ceil(indice / 2)
    return Config.Garaje.x + dx * lado * separacion, Config.Garaje.y + dy * lado * separacion, Config.Garaje.z
end

local function reservarCajon(vehicleId)
    for i = 0, NUM_CAJONES - 1 do
        if not cajonOcupadoPor[i] then
            cajonOcupadoPor[i] = vehicleId
            cajonDeVehiculo[vehicleId] = i
            return calcularPosicionCajon(i)
        end
    end
    return Config.Garaje.x, Config.Garaje.y, Config.Garaje.z
end

local function liberarCajon(vehicleId)
    local indice = cajonDeVehiculo[vehicleId]
    if indice then
        cajonOcupadoPor[indice] = nil
        cajonDeVehiculo[vehicleId] = nil
    end
end

-- Igual que vehiculoNetId de lrp_garages -- prueba real de "este es EL
-- vehículo", a prueba de placas falsificadas por un cliente modificado.
local vehiculoNetId = {}

-- ─────────────────────────────────────────────────────────────
-- AUDITORÍA 2026-07-19: mismo fix que lrp_garages/server/main.lua -- antes
-- esto se llenaba con lo que el CLIENTE reportaba (registrarNetIdGaraje),
-- lo que permitía a un miembro modificado no reportarlo, forzar el respaldo
-- por placa, y "guardar" gratis un señuelo con la placa copiada mientras el
-- vehículo real de la banda queda abandonado e intacto -- listo para que
-- otro miembro lo saque de nuevo: duplicación. Ahora el servidor detecta el
-- vehículo real solo, vía 'entityCreated', sin depender del cliente.
-- ─────────────────────────────────────────────────────────────
local pendienteSpawn = {}  -- [src] = { vehicleId, modeloHash, expira }

AddEventHandler('entityCreated', function(entity)
    -- Ver comentario largo en lrp_garages/server/main.lua (mismo fix,
    -- mismo bug, mismo día) -- entityCreated puede llegar con una entidad
    -- ya inválida (tráfico ambiental muy efímero).
    if not DoesEntityExist(entity) then return end
    if GetEntityType(entity) ~= 2 then return end -- 2 = vehículo

    local owner = NetworkGetEntityOwner(entity)
    if owner == -1 then return end

    local pendiente = pendienteSpawn[owner]
    if not pendiente then return end
    if GetGameTimer() > pendiente.expira then
        pendienteSpawn[owner] = nil
        return
    end
    if GetEntityModel(entity) ~= pendiente.modeloHash then return end

    pendienteSpawn[owner] = nil
    vehiculoNetId[pendiente.vehicleId] = NetworkGetNetworkIdFromEntity(entity)
end)

AddEventHandler('playerDropped', function()
    pendienteSpawn[source] = nil
end)

-- Para el marcador del garaje -- lo ve CUALQUIER miembro (a diferencia del
-- de reclutar, que es solo del líder).
lib.callback.register('lrp_gangs:soyMiembro', function(source)
    return esBanda(source) ~= nil
end)

-- ─────────────────────────────────────────────────────────────
-- Lista de vehículos de la banda -- cualquier MIEMBRO puede verla (no solo
-- el líder), es información básica de la banda.
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_gangs:obtenerVehiculosGaraje', function(source)
    if not esBanda(source) then return nil end
    return MySQL.query.await(
        "SELECT id, model, plate, stored FROM lrp_gang_vehicles WHERE grupo = 'banda' ORDER BY id ASC"
    ) or {}
end)

RegisterNetEvent('lrp_gangs:sacarVehiculoGaraje')
AddEventHandler('lrp_gangs:sacarVehiculoGaraje', function(vehicleId)
    local src = source
    if not esBanda(src) then return end

    if not estaEnElGaraje(src) then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar en la base de la banda para retirar un vehículo.' })
    end

    local rows = MySQL.query.await(
        "SELECT id, model, plate, stored, mods FROM lrp_gang_vehicles WHERE id = ? AND grupo = 'banda'", { vehicleId }
    )
    if not rows or not rows[1] then return end

    -- UPDATE atómico -- mismo anti-duplicación que lrp_garages: si dos
    -- miembros lo piden casi al mismo tiempo, el segundo ya no encuentra
    -- la fila en stored=1.
    local resultado = MySQL.update.await(
        'UPDATE lrp_gang_vehicles SET stored = 0 WHERE id = ? AND stored = 1', { vehicleId }
    )
    if resultado == 0 then
        return lib.notify(src, { type = 'error', description = 'Ese vehículo ya está afuera -- otro miembro lo tiene.' })
    end

    -- Marca qué modelo se espera ver crear ESTE jugador en los próximos
    -- segundos -- lo confirma 'entityCreated' arriba, no el cliente.
    pendienteSpawn[src] = { vehicleId = rows[1].id, modeloHash = GetHashKey(rows[1].model), expira = GetGameTimer() + 20000 }

    local px, py, pz = reservarCajon(rows[1].id)
    TriggerClientEvent('lrp_gangs:spawnearVehiculoGaraje', src, rows[1].model, rows[1].plate, rows[1].id, px, py, pz, rows[1].mods)
end)

-- DEPRECADO (auditoría 2026-07-19): reemplazado por la detección server-side
-- vía 'entityCreated' de arriba -- ver comentario de vehiculoNetId.

local function eliminarVehiculoPorPlaca(plate)
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) then
            if GetVehicleNumberPlateText(veh):gsub('%s+', '') == plate then
                DeleteEntity(veh)
                return true
            end
        end
    end
    return false
end

local function resolverVehiculoReal(vehicleId, plateEsperada)
    local netId = vehiculoNetId[vehicleId]
    if not netId then return nil end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    if GetVehicleNumberPlateText(veh):gsub('%s+', '') ~= plateEsperada then return nil end
    return veh
end

-- Regresar (pagado) un vehículo de la banda que quedó en la calle.
RegisterNetEvent('lrp_gangs:regresarVehiculoGaraje')
AddEventHandler('lrp_gangs:regresarVehiculoGaraje', function(vehicleId)
    local src = source
    if not esBanda(src) then return end

    local rows = MySQL.query.await("SELECT id, model, plate FROM lrp_gang_vehicles WHERE id = ?", { vehicleId })
    if not rows or not rows[1] then return end

    local resultado = MySQL.update.await('UPDATE lrp_gang_vehicles SET stored = 1 WHERE id = ? AND stored = 0', { vehicleId })
    if resultado == 0 then
        return lib.notify(src, { type = 'error', description = 'Ese vehículo ya está en la base.' })
    end

    local costo    = Config.CostoRegresoGaraje
    local efectivo = exports.ox_inventory:GetItemCount(src, 'money')

    if efectivo < costo then
        MySQL.update('UPDATE lrp_gang_vehicles SET stored = 0 WHERE id = ?', { vehicleId })
        return lib.notify(src, { type = 'error', description = ('Necesitás $%s en efectivo para regresarlo.'):format(exports['lrp_core']:formatearDinero(costo)) })
    end

    local cobrado = exports.ox_inventory:RemoveItem(src, 'money', costo)
    if not cobrado then
        MySQL.update('UPDATE lrp_gang_vehicles SET stored = 0 WHERE id = ?', { vehicleId })
        return lib.notify(src, { type = 'error', description = 'No se pudo cobrar el regreso. Probá de nuevo.' })
    end

    local vehiculoReal = resolverVehiculoReal(vehicleId, rows[1].plate)
    if vehiculoReal then DeleteEntity(vehiculoReal) else eliminarVehiculoPorPlaca(rows[1].plate) end
    vehiculoNetId[vehicleId] = nil
    liberarCajon(vehicleId)

    lib.notify(src, { type = 'success', description = ('%s regresado por $%s.'):format(rows[1].model:upper(), exports['lrp_core']:formatearDinero(costo)) })
    TriggerClientEvent('lrp_gangs:vehiculoGuardadoGaraje', src)
end)

-- Guardar GRATIS: solo si estás sentado como conductor del vehículo real.
RegisterNetEvent('lrp_gangs:guardarVehiculoGaraje')
AddEventHandler('lrp_gangs:guardarVehiculoGaraje', function(modsData, vehicleId)
    local src = source
    if not esBanda(src) then return end

    if not estaEnElGaraje(src) then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar en la base de la banda para guardarlo gratis.' })
    end

    local rows = MySQL.query.await("SELECT id, plate FROM lrp_gang_vehicles WHERE id = ? AND stored = 0", { vehicleId })
    if not rows or not rows[1] then
        return lib.notify(src, { type = 'error', description = 'Ese vehículo no está afuera.' })
    end

    -- Igual que lrp_garages: si no hay NetworkId rastreado (respaldo, solo
    -- debería hacer falta tras un reinicio del recurso), el vehículo a
    -- borrar es SIEMPRE el que el jugador tiene físicamente debajo ahora
    -- mismo, nunca "lo que diga la placa" de otra cosa.
    local confirmado         = false
    local vehiculoParaBorrar = nil
    local vehiculoReal       = resolverVehiculoReal(rows[1].id, rows[1].plate)

    if vehiculoReal then
        if GetPedInVehicleSeat(vehiculoReal, -1) == GetPlayerPed(src) then
            confirmado         = true
            vehiculoParaBorrar = vehiculoReal
        end
    else
        local ped = GetPlayerPed(src)
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and DoesEntityExist(veh) and GetPedInVehicleSeat(veh, -1) == ped
            and GetVehicleNumberPlateText(veh):gsub('%s+', '') == rows[1].plate then
            confirmado         = true
            vehiculoParaBorrar = veh
        end
    end

    if not confirmado then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar conduciendo ese vehículo para guardarlo gratis.' })
    end

    -- Borrado ACÁ, en el servidor -- antes se confiaba en que el propio
    -- cliente se borrara el auto al recibir la confirmación, y un cliente
    -- modificado podía simplemente no hacerlo (ver auditoría 2026-07-19).
    if vehiculoParaBorrar and DoesEntityExist(vehiculoParaBorrar) then
        DeleteEntity(vehiculoParaBorrar)
    end

    if type(modsData) == 'table' then
        MySQL.query('UPDATE lrp_gang_vehicles SET stored = 1, mods = ? WHERE id = ?', { json.encode(modsData), rows[1].id })
    else
        MySQL.query('UPDATE lrp_gang_vehicles SET stored = 1 WHERE id = ?', { rows[1].id })
    end
    vehiculoNetId[rows[1].id] = nil
    liberarCajon(rows[1].id)
    lib.notify(src, { type = 'success', description = 'Vehículo guardado en la base.' })
    TriggerClientEvent('lrp_gangs:vehiculoGuardadoGaraje', src)
end)

-- ─────────────────────────────────────────────────────────────
-- /dargangvehiculo [modelo] -- admin. Cupo máximo Config.CupoMaximoAutos (2).
-- ─────────────────────────────────────────────────────────────
RegisterCommand('dargangvehiculo', function(source, args)
    if source == 0 then return end

    local admin = Ox.GetPlayer(source)
    if not admin or (admin.getGroup('admin') or 0) <= 0 then
        return lib.notify(source, { type = 'error', description = 'No tenés permisos para usar este comando.' })
    end

    local model = args[1]
    if not model then
        return lib.notify(source, { type = 'error', description = 'Uso: /dargangvehiculo [modelo]' })
    end

    local cantidad = MySQL.scalar.await("SELECT COUNT(*) FROM lrp_gang_vehicles WHERE grupo = 'banda'") or 0
    if cantidad >= Config.CupoMaximoAutos then
        return lib.notify(source, { type = 'error', description = ('La banda ya tiene el cupo máximo de vehículos (%d/%d).'):format(cantidad, Config.CupoMaximoAutos) })
    end

    local esValido = lib.callback.await('lrp_gangs:modeloValido', source, model)
    if not esValido then
        return lib.notify(source, { type = 'error', description = ('"%s" no es un modelo de vehículo válido de GTA V.'):format(model) })
    end

    local placa = generarPlaca()
    local ok = pcall(function()
        MySQL.query.await(
            'INSERT INTO lrp_gang_vehicles (grupo, model, plate) VALUES (?, ?, ?)',
            { 'banda', model:lower(), placa }
        )
    end)

    if not ok then
        return lib.notify(source, { type = 'error', description = 'Error al registrar el vehículo (placa duplicada, probá de nuevo).' })
    end

    lib.notify(source, { type = 'success', description = ('%s asignado a %s | Placa: %s'):format(model:upper(), Config.NombreBanda, placa) })
end, false)
