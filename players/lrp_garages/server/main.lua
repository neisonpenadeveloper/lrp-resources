-- Semilla del generador aleatorio: sin esto, math.random repite la MISMA
-- secuencia cada vez que el recurso arranca, generando la placa ya usada
-- en un intento anterior y haciendo fallar el INSERT por UNIQUE KEY.
math.randomseed(os.time())

-- Crear tabla al iniciar
MySQL.ready(function()
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS lrp_vehicles (
            id           INT AUTO_INCREMENT PRIMARY KEY,
            character_id INT UNSIGNED NOT NULL,
            model        VARCHAR(50) NOT NULL,
            plate        VARCHAR(15) NOT NULL,
            stored       TINYINT     NOT NULL DEFAULT 1,
            mods         LONGTEXT    NULL DEFAULT NULL,
            created_at   TIMESTAMP   DEFAULT CURRENT_TIMESTAMP,
            UNIQUE KEY uk_plate (plate),
            FOREIGN KEY (character_id) REFERENCES characters(charId) ON DELETE CASCADE
        )
    ]])

    -- La tabla ya existía sin esta columna en instalaciones previas (local y
    -- VPS) -- MariaDB 12.3 soporta ADD COLUMN IF NOT EXISTS, así que esto es
    -- seguro de correr siempre, tanto en instalaciones nuevas como viejas.
    MySQL.query('ALTER TABLE lrp_vehicles ADD COLUMN IF NOT EXISTS mods LONGTEXT NULL DEFAULT NULL')
end)

-- Sistema de llaves (2026-08-02): entrega 1 llave (item no apilable,
-- metadata.plate = la placa real) si el jugador todavía no tiene una
-- para ESTA placa -- evita duplicarla cada vez que saca/guarda el mismo
-- auto. Con la llave en el inventario, lrp_carlock deja entrar SIEMPRE,
-- tenga o no puesto el bloqueo manual. Exportada para que lrp_dealership
-- también la use al comprar un auto -- BUG corregido (2026-08-07): un
-- auto recién comprado nunca pasaba por "sacar del garaje", así que
-- nunca recibía la llave hasta guardarlo y volver a sacarlo una vez.
local function entregarLlave(src, plate, model)
    local yaTieneLlave = exports.ox_inventory:Search(src, 'slots', 'llaves_vehiculo', { plate = plate })
    if not yaTieneLlave or #yaTieneLlave == 0 then
        exports.ox_inventory:AddItem(src, 'llaves_vehiculo', 1, {
            plate = plate,
            label = 'Llaves — ' .. model:upper(),
        })
    end
end
exports('entregarLlave', entregarLlave)

-- Devuelve el índice del garaje donde está parado el jugador (chequeo
-- 100% server-side, nunca confiar en lo que "diga" el cliente), o nil si no
-- está en ninguno. Margen extra de 2.0 sobre el radio visual, para tolerar
-- el pequeño desfasaje de red entre la posición del cliente y la que ya
-- llegó al servidor.
local function garajeDondeEsta(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end

    local pos = GetEntityCoords(ped)
    for i, g in ipairs(Config.Garajes) do
        if #(pos - g.marker) < (g.radio + 2.0) then return i end
    end
    return nil
end

local function estaEnElGaraje(src)
    return garajeDondeEsta(src) ~= nil
end

local function generarPlaca()
    local letras = 'ABCDEFGHJKLMNPQRSTUVWXYZ'
    local nums   = '0123456789'
    local p = 'LRP'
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

-- Devuelve los vehículos del personaje activo
lib.callback.register('lrp_garages:obtenerVehiculos', function(source)
    local player = Ox.GetPlayer(source)
    if not player then return {} end

    return MySQL.query.await(
        'SELECT id, model, plate, stored FROM lrp_vehicles WHERE character_id = ? ORDER BY id ASC',
        { player.charId }
    ) or {}
end)

-- Recuerda, por cada vehículo (id de lrp_vehicles), el NetworkId real que el
-- propio servidor vio crear al sacarlo del garaje. Es la prueba real de "este
-- es EL vehículo", a diferencia de la placa (que cualquier cliente modificado
-- puede copiarle a otro vehículo cualquiera con SetVehicleNumberPlateText).
-- Se pierde en un reinicio del recurso: guardar/regresar cae de vuelta al
-- chequeo por placa como respaldo en ese caso puntual.
local vehiculoNetId = {}

-- ─────────────────────────────────────────────────────────────
-- AUDITORÍA 2026-07-19: antes esta tabla se llenaba con el NetworkId que el
-- propio CLIENTE reportaba (evento 'lrp_garages:registrarNetId'). Un cliente
-- modificado podía simplemente no mandar ese evento -- sin NetworkId
-- rastreado, guardar/regresar caían al respaldo por placa, y la placa se
-- puede copiar libremente a cualquier auto señuelo con
-- SetVehicleNumberPlateText. Eso permitía "guardar" un señuelo (marca el
-- original como disponible sin borrarlo) y sacar una segunda copia real:
-- duplicación completa. Ahora el SERVIDOR detecta el vehículo real solo, con
-- el evento nativo 'entityCreated' (dispara para cualquier entidad creada,
-- de cualquier recurso) correlacionado por dueño de red + modelo esperado --
-- ya no depende de que el cliente colabore ni reporte nada.
-- ─────────────────────────────────────────────────────────────
local pendienteSpawn = {}  -- [src] = { vehicleId, modeloHash, expira }

AddEventHandler('entityCreated', function(entity)
    -- entityCreated dispara para CUALQUIER entidad de CUALQUIER recurso
    -- (peds, objetos, tráfico ambiental muy efímero) -- a veces ya no
    -- existe para cuando el handler llega a leerla. Sin este chequeo,
    -- GetEntityType (el primer native que se llama) tira "Tried to access
    -- invalid entity" en consola. Bug encontrado 2026-07-20, sin relación
    -- con lrp_carlock (coincidencia de timing al reiniciarlo).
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

    -- Daño persistido: re-marcar la avería server-side sobre el auto real
    -- recién detectado -- lrp_vehiculodano la hace cumplir en el cliente
    -- (motor apagado a la fuerza hasta que un mecánico repare).
    if pendiente.averiado then
        Entity(entity).state:set('averiado', true, true)
    end

    -- BUG DE SEGURIDAD corregido (2026-08-02, auditoría): la vida parcial
    -- del motor/carrocería se reaplicaba SOLO con un native del lado del
    -- cliente al sacar el auto -- un cliente modificado podía sobreescribir
    -- a salud completa apenas spawneaba y guardar de nuevo: reparación
    -- gratis, sin pasar nunca por el mecánico. Fix: mismo patrón que
    -- 'averiado' -- un TOPE server-autoritativo en statebag, que
    -- lrp_vehiculodano hace cumplir del lado del cliente cada segundo (si
    -- alguien la fuerza más alta, se la vuelve a bajar sola).
    if pendiente.saludMotor and pendiente.saludMotor < 1000 then
        Entity(entity).state:set('capMotor', pendiente.saludMotor, true)
    end
    if pendiente.saludBody and pendiente.saludBody < 1000 then
        Entity(entity).state:set('capBody', pendiente.saludBody, true)
    end
end)

AddEventHandler('playerDropped', function()
    pendienteSpawn[source] = nil
end)

-- ─────────────────────────────────────────────────────────────
-- Borrado de llaves al desconectarse (2026-08-09, pedido explícito del
-- usuario, SIN excepción para ningún jugador): algunas llaves quedaban
-- pegadas en el inventario para siempre, incluso reiniciando el server
-- entero. Ahora CUALQUIER llave de auto (`llaves_vehiculo`) se borra del
-- personaje al desconectarse/salir -- para volver a tener llaves hay que
-- sacar el auto del garaje de nuevo.
--
-- No se usa 'playerDropped' directo -- ox_core TAMBIÉN escucha ese mismo
-- evento y ahí mismo cierra y GUARDA el inventario en ox_inventory; el
-- orden en que distintos recursos reciben un mismo evento no es algo
-- confiable de controlar, así que si ox_core guarda antes de que nos
-- toque el turno, la llave que borramos en vivo puede terminar
-- "reviviendo" con el guardado de después. En cambio se usa
-- 'ox:playerLogout' -- lo emite ox_core apenas el personaje se
-- descarga, ES el evento que dispara el guardado de ox_inventory -- y se
-- edita la fila de la base de datos directo un rato después (1.5s), para
-- garantizar que ese guardado ya haya terminado. Mismo patrón ya probado
-- más abajo para limpiar llaves prestadas de jugadores offline.
--
-- OJO: 'ox:playerLogout' también se dispara al usar /logout para volver
-- a la selección de personaje (no solo al desconectarse del todo) -- con
-- el pedido de "sin excepción" esto cuenta como perder las llaves igual.
-- ─────────────────────────────────────────────────────────────
AddEventHandler('ox:playerLogout', function(_, _, charId)
    if not charId then return end

    SetTimeout(1500, function()
        local filas = MySQL.query.await('SELECT inventory FROM character_inventory WHERE charId = ?', { charId })
        local fila  = filas and filas[1]
        if not fila or not fila.inventory then return end

        local ok, inv = pcall(json.decode, fila.inventory)
        if not ok or type(inv) ~= 'table' then return end

        local cambio = false
        local nuevo  = {}
        for _, it in ipairs(inv) do
            if it.name == 'llaves_vehiculo' then
                cambio = true -- se descarta, TODAS las llaves se pierden al desconectar
            else
                nuevo[#nuevo + 1] = it
            end
        end

        if cambio then
            MySQL.update('UPDATE character_inventory SET inventory = ? WHERE charId = ?', { json.encode(nuevo), charId })
        end
    end)
end)

-- ─────────────────────────────────────────────────────────────
-- Reserva de "cajones" del garaje: antes cada CLIENTE calculaba el lugar
-- libre mirando los autos que él ya veía en su pantalla -- si 2 jugadores
-- sacaban su vehículo casi al mismo tiempo, ninguno todavía veía el auto
-- del otro (recién se estaba creando) y los dos elegían el mismo cajón,
-- cayendo uno encima del otro. Ahora el SERVIDOR decide el cajón: procesa
-- los pedidos de a uno (sin ambigüedad posible) y le dice al cliente
-- exactamente dónde spawnear.
-- ─────────────────────────────────────────────────────────────
local NUM_CAJONES = 10
local cajonOcupadoPor = {}  -- [garajeIndex][indice] = vehicleId
local cajonDeVehiculo = {}  -- [vehicleId] = { garaje = garajeIndex, cajon = indice }

local function calcularPosicionCajon(garajeIndex, indice)
    local s   = Config.Garajes[garajeIndex].spawn
    local rad = math.rad(Config.Garajes[garajeIndex].spawnH)
    -- Vector "derecha" perpendicular al heading del auto: en GTA el vector
    -- de adelante es (sin(H), cos(H)) -- el perpendicular (90° rotado) es
    -- (cos(H), -sin(H)). La versión anterior sumaba 90° al ángulo pero
    -- seguía usando cos para X y sin para Y (la fórmula de "adelante", no
    -- la de "derecha"), lo que en la práctica separaba los autos A LO LARGO
    -- de su propio heading (de punta a punta) en vez de a los costados --
    -- por eso con 3.5m de separación igual quedaban superpuestos (un auto
    -- mide ~4.5m de largo).
    local dx, dy = math.cos(rad), -math.sin(rad)
    local separacion = 3.5

    local lado = (indice % 2 == 0) and (indice / 2) or -math.ceil(indice / 2)
    return s.x + dx * lado * separacion, s.y + dy * lado * separacion, s.z
end

-- Devuelve la posición del primer cajón libre DE ESE GARAJE y lo marca
-- ocupado por este vehículo. Si los 10 están ocupados (muy poco probable),
-- cae al punto original de siempre -- mejor que fallar del todo.
local function reservarCajon(garajeIndex, vehicleId)
    cajonOcupadoPor[garajeIndex] = cajonOcupadoPor[garajeIndex] or {}
    for i = 0, NUM_CAJONES - 1 do
        if not cajonOcupadoPor[garajeIndex][i] then
            cajonOcupadoPor[garajeIndex][i] = vehicleId
            cajonDeVehiculo[vehicleId] = { garaje = garajeIndex, cajon = i }
            return calcularPosicionCajon(garajeIndex, i)
        end
    end

    local s = Config.Garajes[garajeIndex].spawn
    return s.x, s.y, s.z
end

-- Libera el cajón cuando el vehículo vuelve al garaje (guardado o
-- regresado), para que otro jugador lo pueda usar después.
local function liberarCajon(vehicleId)
    local info = cajonDeVehiculo[vehicleId]
    if info then
        if cajonOcupadoPor[info.garaje] then
            cajonOcupadoPor[info.garaje][info.cajon] = nil
        end
        cajonDeVehiculo[vehicleId] = nil
    end
end

-- Sacar vehículo del garaje
RegisterNetEvent('lrp_garages:sacarVehiculo')
AddEventHandler('lrp_garages:sacarVehiculo', function(vehicleId)
    local src    = source
    local player = Ox.GetPlayer(src)
    if not player then return end

    local garajeIndex = garajeDondeEsta(src)
    if not garajeIndex then
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'Tenés que estar en el garaje para retirar un vehículo.'
        })
    end

    local rows = MySQL.query.await(
        'SELECT id, model, plate, stored, mods FROM lrp_vehicles WHERE id = ? AND character_id = ?',
        { vehicleId, player.charId }
    )

    if not rows or not rows[1] then return end

    -- Si ya tenés OTRO vehículo afuera (stored=0), bloquear. El cliente solo
    -- rastrea un `vehiculoActual` a la vez: sacar un segundo vehículo borra
    -- físicamente el primero de golpe sin avisarle al servidor, dejando su
    -- fila huérfana en stored=0 para siempre (un fantasma que ya no existe en
    -- ningún lado, pero que igual habría que "pagar" para liberar).
    local otroAfuera = MySQL.query.await(
        'SELECT id FROM lrp_vehicles WHERE character_id = ? AND stored = 0 AND id != ?',
        { player.charId, vehicleId }
    )
    if otroAfuera and otroAfuera[1] then
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'Ya tenés otro vehículo afuera. Guardalo o usá "Regresar al garaje" antes de sacar otro.'
        })
    end

    -- UPDATE atómico: la condición "AND stored = 1" va DENTRO del UPDATE, no en
    -- un SELECT previo. Así, si el evento se dispara dos veces muy rápido
    -- (doble clic o spam), la segunda ejecución ya no encuentra la fila en
    -- stored=1 (la primera ya la puso en 0) y affectedRows da 0 — no duplica
    -- el vehículo. Antes el SELECT y el UPDATE eran pasos separados y ambas
    -- ejecuciones podían leer stored=1 antes de que la primera terminara de
    -- escribir, generando dos vehículos idénticos.
    local resultado = MySQL.update.await(
        'UPDATE lrp_vehicles SET stored = 0 WHERE id = ? AND character_id = ? AND stored = 1',
        { vehicleId, player.charId }
    )

    if resultado == 0 then
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'Ese vehículo ya está en la calle.'
        })
    end

    -- Marca qué modelo se espera ver crear ESTE jugador en los próximos
    -- segundos -- lo confirma 'entityCreated' arriba, no el cliente.
    -- Daño persistido: si el auto se guardó AVERIADO, se arrastra acá para
    -- que 'entityCreated' re-marque el statebag apenas el server detecte el
    -- spawn real -- el cliente no participa, no puede "olvidarse" la avería.
    local datosMods = rows[1].mods and rows[1].mods ~= '' and json.decode(rows[1].mods) or nil
    pendienteSpawn[src] = {
        vehicleId  = rows[1].id,
        modeloHash = GetHashKey(rows[1].model),
        expira     = GetGameTimer() + 20000,
        averiado   = datosMods and datosMods.averiado or nil,
        saludMotor = datosMods and datosMods.saludMotor or nil,
        saludBody  = datosMods and datosMods.saludBody or nil,
    }

    -- Sistema de llaves (2026-08-02): al sacar el auto se entrega 1 llave
    -- si el jugador todavía no tiene una para ESTA placa (ver
    -- entregarLlave, exportada más abajo).
    entregarLlave(src, rows[1].plate, rows[1].model)

    local px, py, pz = reservarCajon(garajeIndex, rows[1].id)
    local spawnH = Config.Garajes[garajeIndex].spawnH
    TriggerClientEvent('lrp_garages:spawnearVehiculo', src, rows[1].model, rows[1].plate, rows[1].id, px, py, pz, rows[1].mods, spawnH)
end)

-- DEPRECADO (auditoría 2026-07-19): reemplazado por la detección server-side
-- vía 'entityCreated' de arriba -- un cliente modificado podía simplemente
-- no mandar este evento para forzar el respaldo por placa (ver comentario
-- de vehiculoNetId) y duplicar el vehículo. Ya no se registra nada acá.

-- Busca un vehículo en el mundo por placa (server-side, sin depender de qué
-- cliente lo tenga cerca) y lo elimina. Respaldo para cuando no tenemos un
-- NetworkId confiable rastreado (ej. el recurso se reinició mientras el auto
-- estaba afuera). Necesario porque el dueño puede estar desconectado o lejos
-- del vehículo que quiere regresar al garaje.
local function eliminarVehiculoPorPlaca(plate)
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) then
            local placaVeh = GetVehicleNumberPlateText(veh):gsub('%s+', '')
            if placaVeh == plate then
                DeleteEntity(veh)
                return true
            end
        end
    end
    return false
end

-- Resuelve el vehículo físico real de un registro, priorizando el NetworkId
-- rastreado (a prueba de placas falsificadas) y verificando que su placa
-- real siga coincidiendo con la registrada (por si el NetworkId quedó
-- apuntando a otra cosa por error). Devuelve nil si no se pudo confirmar.
local function resolverVehiculoReal(vehicleId, plateEsperada)
    local netId = vehiculoNetId[vehicleId]
    if not netId then return nil end

    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end

    local placaVeh = GetVehicleNumberPlateText(veh):gsub('%s+', '')
    if placaVeh ~= plateEsperada then return nil end

    return veh
end

-- Regresar al garaje un vehículo que está "en la calle" (perdido, olvidado,
-- o simplemente para liberar el registro) por un costo fijo en efectivo.
-- Costo: $500 (Config.CostoRegreso en shared/config.lua)
RegisterNetEvent('lrp_garages:regresarVehiculo')
AddEventHandler('lrp_garages:regresarVehiculo', function(vehicleId)
    local src    = source
    local player = Ox.GetPlayer(src)
    if not player then return end

    local rows = MySQL.query.await(
        'SELECT id, model, plate FROM lrp_vehicles WHERE id = ? AND character_id = ?',
        { vehicleId, player.charId }
    )
    if not rows or not rows[1] then return end

    -- UPDATE atómico primero (mismo patrón anti-duplicación que sacarVehiculo):
    -- si el evento se dispara dos veces, la segunda ya no encuentra stored=0.
    local resultado = MySQL.update.await(
        'UPDATE lrp_vehicles SET stored = 1 WHERE id = ? AND character_id = ? AND stored = 0',
        { vehicleId, player.charId }
    )

    if resultado == 0 then
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'Ese vehículo ya está en el garaje.'
        })
    end

    local costo = Config.CostoRegreso
    local efectivo = exports.ox_inventory:GetItemCount(src, 'money')

    if efectivo < costo then
        -- Revertir: no tiene el efectivo, el vehículo sigue "en la calle"
        MySQL.update('UPDATE lrp_vehicles SET stored = 0 WHERE id = ?', { vehicleId })
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = ('Necesitás $%s en efectivo para regresar el vehículo.'):format(exports['lrp_core']:formatearDinero(costo))
        })
    end

    -- Chequear que el cobro realmente se haya hecho antes de dar el vehículo
    -- por regresado: sin esto, si RemoveItem fallara en silencio, el jugador
    -- se quedaría con el auto "regresado" gratis.
    local cobrado = exports.ox_inventory:RemoveItem(src, 'money', costo)
    if not cobrado then
        MySQL.update('UPDATE lrp_vehicles SET stored = 0 WHERE id = ?', { vehicleId })
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'No se pudo cobrar el regreso. Probá de nuevo.'
        })
    end

    -- Prioridad: borrar el vehículo real por su NetworkId rastreado (a prueba
    -- de placas falsificadas). Solo si no hay uno rastreado (ej. reinicio del
    -- recurso mientras estaba afuera) se cae al respaldo por búsqueda de placa.
    local vehiculoReal = resolverVehiculoReal(vehicleId, rows[1].plate)
    if vehiculoReal then
        DeleteEntity(vehiculoReal)
    else
        eliminarVehiculoPorPlaca(rows[1].plate)
    end
    vehiculoNetId[vehicleId] = nil
    liberarCajon(vehicleId)

    TriggerClientEvent('ox_lib:notify', src, {
        type = 'success',
        description = ('%s regresado al garaje por $%s.'):format(rows[1].model:upper(), exports['lrp_core']:formatearDinero(costo)),
    })
    TriggerClientEvent('lrp_garages:vehiculoRegresado', src)
end)

-- Guardar vehículo en el garaje. NO recibe la placa del cliente -- se
-- determina server-side cuál es "tu vehículo afuera" (a lo sumo uno, por el
-- chequeo de sacarVehiculo) para que un cliente modificado no pueda inventar
-- una placa cualquiera y colarla.
RegisterNetEvent('lrp_garages:guardarVehiculo')
AddEventHandler('lrp_garages:guardarVehiculo', function(modsData)
    local src    = source
    local player = Ox.GetPlayer(src)
    if not player then return end

    if not estaEnElGaraje(src) then
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'Tenés que estar en el garaje para guardar tu vehículo.'
        })
    end

    local rows = MySQL.query.await(
        'SELECT id, plate FROM lrp_vehicles WHERE character_id = ? AND stored = 0',
        { player.charId }
    )
    if not rows or not rows[1] then
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'No tenés ningún vehículo afuera para guardar.'
        })
    end

    -- Prioridad: confirmar por NetworkId rastreado (a prueba de placas
    -- falsificadas) que estás sentado como conductor de ESE vehículo exacto.
    -- Solo si no hay uno rastreado (ej. reinicio del recurso) se cae al
    -- respaldo de chequear la placa real del auto donde estás sentado -- y en
    -- ese caso, el vehículo a borrar es SIEMPRE el que tenés físicamente
    -- debajo en este instante, nunca "lo que diga la placa" de otra cosa.
    local confirmado        = false
    local vehiculoParaBorrar = nil
    local vehiculoReal      = resolverVehiculoReal(rows[1].id, rows[1].plate)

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
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'Tenés que estar conduciendo tu vehículo real para guardarlo gratis.'
        })
    end

    -- Sin esto, un jugador podía ponerse mods caros en lrp_mechanic (se
    -- aplican en vivo apenas los elige, ANTES de que un mecánico confirme y
    -- cobre) y guardar el auto acá mismo antes de que llegue el mecánico --
    -- quedaba modificado gratis para siempre (la captura de mods de abajo
    -- no distingue confirmado de pendiente).
    local netIdActual = NetworkGetNetworkIdFromEntity(vehiculoParaBorrar)
    if exports['lrp_mechanic']:tienePendientes(netIdActual) then
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'Tenés modificaciones sin confirmar por un mecánico -- no podés guardar el auto todavía.'
        })
    end

    -- Persistencia de daño (2026-08-02): fotografiar el estado real del
    -- motor ACÁ, server-side, ANTES de borrar la entidad -- si estos datos
    -- los mandara el cliente, un cliente modificado podría "guardar sano"
    -- un auto fundido y lavarle el daño con guardar/sacar. La única forma
    -- de recuperar vida sigue siendo el mecánico (lrp_vehiculodano).
    local saludMotor = GetVehicleEngineHealth(vehiculoParaBorrar)
    local saludBody  = GetVehicleBodyHealth(vehiculoParaBorrar)
    local averiado   = Entity(vehiculoParaBorrar).state.averiado and true or nil

    -- Borrado ACÁ, en el servidor -- antes se confiaba en que el propio
    -- cliente se borrara el auto al recibir la confirmación de guardado, y
    -- un cliente modificado podía simplemente no hacerlo: quedaba "guardado"
    -- en la base de datos pero seguía existiendo y andando en el mundo,
    -- listo para sacar una segunda copia después (duplicación completa, sin
    -- necesidad de falsificar nada).
    if vehiculoParaBorrar and DoesEntityExist(vehiculoParaBorrar) then
        DeleteEntity(vehiculoParaBorrar)
    end

    -- Si el cliente no mandó datos de mods (ej. exports de lrp_mechanic no
    -- disponible por algún motivo), no tocar la columna -- mejor mantener
    -- la última personalización guardada que borrarla por error.
    if type(modsData) == 'table' then
        -- Estas claves las escribe SOLO el servidor -- pisar lo que sea
        -- que haya mandado el cliente.
        modsData.saludMotor = saludMotor
        modsData.saludBody  = saludBody
        modsData.averiado   = averiado
        MySQL.query('UPDATE lrp_vehicles SET stored = 1, mods = ? WHERE id = ?', { json.encode(modsData), rows[1].id })
    else
        MySQL.query('UPDATE lrp_vehicles SET stored = 1 WHERE id = ?', { rows[1].id })
    end
    vehiculoNetId[rows[1].id] = nil
    liberarCajon(rows[1].id)

    -- Sistema de llaves (2026-08-02): al guardar, la llave se saca del
    -- inventario de TODOS los que la tengan puesta (el dueño, y cualquier
    -- amigo al que se la haya prestado) -- el auto ya no está en el mundo,
    -- no tiene sentido seguir "teniendo acceso" a algo que no existe. Se
    -- vuelve a entregar una nueva, gratis, la próxima vez que se saque.
    -- BUG corregido (2026-08-02): RemoveItem con filtro de metadata no
    -- borraba nada -- la llave también guarda 'label' en su metadata y el
    -- match de RemoveItem parece exigir coincidencia exacta de TODOS los
    -- campos, no solo los que se pasan como filtro. Fix: usar Search (ya
    -- probado, funciona) para ubicar el SLOT exacto, y borrar por slot en
    -- vez de por metadata.
    local conectados = {} -- charId -> true, para no tocar dos veces ni pisar una sesión activa
    for _, playerId in ipairs(GetPlayers()) do
        local pid = tonumber(playerId)
        local p   = Ox.GetPlayer(pid)
        if p then conectados[p.charId] = true end
        pcall(function()
            local encontradas = exports.ox_inventory:Search(pid, 'slots', 'llaves_vehiculo', { plate = rows[1].plate })
            if encontradas then
                for _, item in ipairs(encontradas) do
                    exports.ox_inventory:RemoveItem(pid, 'llaves_vehiculo', item.count, nil, item.slot)
                end
            end
        end)
    end

    -- Hueco de seguridad corregido (2026-08-02): lo de arriba SOLO cubre
    -- jugadores CONECTADOS ahora -- si le prestaste la llave a un amigo que
    -- se desconectó antes de que guardaras, su copia vieja le quedaba
    -- guardada en character_inventory para siempre (la placa nunca cambia,
    -- esa llave vieja seguía sirviendo la próxima vez que sacaras el auto
    -- -- acceso permanente no deseado). Se recorre la tabla completa
    -- (filtro rápido por LIKE de la placa, exacto por metadata.plate real
    -- en Lua) salteando a los charId que YA están conectados (esos se
    -- tocan en vivo arriba -- editar su fila de la BD directo se perdería
    -- al guardar su sesión activa).
    local filas = MySQL.query.await(
        'SELECT charId, inventory FROM character_inventory WHERE inventory LIKE CONCAT(\'%\', ?, \'%\')',
        { rows[1].plate }
    )
    for _, fila in ipairs(filas or {}) do
        if not conectados[fila.charId] then
            local ok, inv = pcall(json.decode, fila.inventory)
            if ok and type(inv) == 'table' then
                local cambio = false
                local nuevo  = {}
                for _, it in ipairs(inv) do
                    if it.name == 'llaves_vehiculo' and it.metadata and it.metadata.plate == rows[1].plate then
                        cambio = true -- se descarta, no se copia
                    else
                        nuevo[#nuevo + 1] = it
                    end
                end
                if cambio then
                    MySQL.update('UPDATE character_inventory SET inventory = ? WHERE charId = ?', { json.encode(nuevo), fila.charId })
                end
            end
        end
    end

    TriggerClientEvent('lrp_garages:vehiculoGuardado', src)
end)

-- /darvehiculo [id] [modelo]  — solo admins
-- NO usa lib.addCommand: su tipo de parámetro 'playerId' crashea en esta
-- versión de ox_lib del VPS (native TriggerClientEventInternal con argumento
-- nulo). Se usa el mismo patrón ya probado en /tp y /ropa (lrp_core).
RegisterCommand('darvehiculo', function(source, args)
    if source == 0 then return end

    -- getGroup('admin') en vez de IsPlayerAceAllowed: confirmado que add_ace
    -- no funciona en este VPS (ver lrp_core/server/commands.lua para el
    -- mismo fix en /tp, /ropa, /giveitem).
    local admin = Ox.GetPlayer(source)
    if not admin or (admin.getGroup('admin') or 0) <= 0 then
        return TriggerClientEvent('ox_lib:notify', source, {
            type = 'error', description = 'No tenés permisos para usar este comando.'
        })
    end

    local targetId = tonumber(args[1])
    local model    = args[2]
    if not targetId or not model then
        return TriggerClientEvent('ox_lib:notify', source, {
            type = 'error', description = 'Uso: /darvehiculo [id] [modelo]'
        })
    end

    local target = Ox.GetPlayer(targetId)
    if not target then
        return TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = 'Jugador no encontrado.' })
    end

    -- Validar que el modelo sea un vehículo real de GTA V ANTES de guardarlo
    -- -- sin esto, un nombre inválido (ej. una marca real que no existe como
    -- tal en el juego, como "subaru") quedaba guardado igual en la base de
    -- datos, generando un vehículo "fantasma" que el jugador nunca podía
    -- sacar del garaje (siempre fallaba con "modelo inválido" al intentarlo).
    -- IsModelInCdimage/IsModelAVehicle son nativas CLIENTE, no existen del
    -- lado del servidor -- hay que pedirle al propio cliente del admin que
    -- las chequee y devuelva el resultado.
    local esValido = lib.callback.await('lrp_garages:modeloValido', source, model)
    if not esValido then
        return TriggerClientEvent('ox_lib:notify', source, {
            type = 'error', description = ('"%s" no es un modelo de vehículo válido de GTA V.'):format(model)
        })
    end

    local placa = generarPlaca()

    -- La tabla lrp_vehicles tiene una columna 'label' (ver migración 012)
    -- que este recurso no usa para nada mas -- solo hace falta llenarla para
    -- que el INSERT no falle. Se reusa el nombre del modelo.
    -- BUG corregido (2026-08-02): el mensaje de error decía "placa
    -- duplicada" pasara lo que pasara -- tapó durante toda una sesión el
    -- error real (columna 'label' faltante en la base local). Ahora se
    -- reporta el motivo real del pcall en la consola del server (para
    -- diagnosticar) y solo se le habla de "placa duplicada" al admin
    -- cuando la causa real es esa.
    local ok, err = pcall(function()
        MySQL.query.await(
            'INSERT INTO lrp_vehicles (character_id, model, plate, label) VALUES (?, ?, ?, ?)',
            { target.charId, model:lower(), placa, model:lower() }
        )
    end)

    if not ok then
        print(('[lrp_garages] /darvehiculo INSERT falló: %s'):format(tostring(err)))
        local esDuplicada = tostring(err):find('Duplicate entry') ~= nil
        return TriggerClientEvent('ox_lib:notify', source, {
            type        = 'error',
            description = esDuplicada
                and 'Error al registrar el vehículo (placa duplicada, reintentá).'
                or  'Error al registrar el vehículo -- revisá la consola del server.',
        })
    end

    -- target.name siempre es nil en el objeto OxPlayer -- hay que consultar
    -- el nombre a la base de datos para el mensaje de confirmación.
    local personaje = MySQL.query.await('SELECT firstname, lastname FROM characters WHERE charId = ?', { target.charId })
    local nombreObjetivo = (personaje and personaje[1])
        and (personaje[1].firstname .. ' ' .. personaje[1].lastname)
        or 'el jugador'

    TriggerClientEvent('ox_lib:notify', source, {
        type = 'success',
        description = ('Vehículo %s dado a %s | Placa: %s'):format(model, nombreObjetivo, placa),
    })
    TriggerClientEvent('ox_lib:notify', targetId, {
        type = 'success',
        description = ('Recibiste un %s. Retíralo en el garaje.'):format(model:upper()),
        duration = 8000,
    })
end, false) -- false: el chequeo lo hace getGroup('admin') arriba, no el motor via ACE

-- /limpiarautos — solo admins. Borra TODOS los vehículos del mapa (tráfico
-- y de jugadores) y devuelve al garaje (stored=1) cualquier auto de
-- lrp_vehicles que estuviera afuera -- sin esto esas filas quedarían como
-- "autos fantasma" (stored=0 sin vehículo real), el mismo bug que ya se
-- arregló en el flujo normal del garaje.
RegisterCommand('limpiarautos', function(source)
    if source == 0 then return end

    local admin = Ox.GetPlayer(source)
    if not admin or (admin.getGroup('admin') or 0) <= 0 then
        return TriggerClientEvent('ox_lib:notify', source, {
            type = 'error', description = 'No tenés permisos para usar este comando.'
        })
    end

    local borrados = 0
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) then
            DeleteEntity(veh)
            borrados = borrados + 1
        end
    end

    MySQL.update('UPDATE lrp_vehicles SET stored = 1 WHERE stored = 0')
    vehiculoNetId    = {}
    cajonOcupadoPor  = {}
    cajonDeVehiculo  = {}

    TriggerClientEvent('ox_lib:notify', source, {
        type        = 'success',
        description = ('%d vehículo(s) borrados. Los que estaban afuera del garaje volvieron a quedar guardados.'):format(borrados),
    })
end, false) -- false: el chequeo lo hace getGroup('admin') arriba, no el motor via ACE
