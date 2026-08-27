-- ─────────────────────────────────────────────────────────────
-- Bloqueo de vehículos (2026-07-20) -- por ahora SOLO autos civiles
-- registrados (lrp_vehicles) + tráfico ambiental. Los de trabajo
-- (policía/EMS/banda) quedan afuera a propósito, tienen su propio sistema
-- de garaje/acceso ya probado -- sumarlos es trabajo aparte, para no
-- arriesgar romper algo que ya funciona.
-- ─────────────────────────────────────────────────────────────

-- Vehículos actualmente marcados "robado" -- netId -> entity handle.
-- Se llena en 'lrp_carlock:marcarRobado' y lo consume el hilo de rastreo
-- de posición de más abajo.
local vehiculosRobados = {}

-- Autoborrado de robados abandonados (2026-08-09, pedido explícito del
-- usuario): un auto ambiental de NPC robado y abandonado (nadie
-- manejándolo) se borra solo a los pocos minutos, para que el mapa no se
-- llene de íconos de "auto robado" viejos que nadie va a buscar. Un auto
-- REGISTRADO de un jugador real (existe en `lrp_vehicles`) NUNCA se borra
-- solo -- sigue igual que antes, persistente hasta que el dueño lo guarda
-- en su garaje (ahí se borra la entidad de la forma normal, ver
-- lrp_garages/server/main.lua:guardarVehiculo, y este mismo hilo de acá
-- abajo detecta que ya no existe y limpia el ícono).
-- [netId] = { esDeJugador = bool, vacioDesde = GetGameTimer() o nil }
local infoRobado = {}
local UMBRAL_ABANDONO_MS = 150000 -- 2.5 min (pedido: "puede ser 2 o 3 minutos")

-- Todas las placas registradas (de CUALQUIER dueño) -- el cliente las usa
-- para decidir si un auto ambiental/networked es "civil" (hay que
-- bloquearlo) o es de trabajo (se deja como está).
lib.callback.register('lrp_carlock:obtenerTodasLasPlacas', function()
    local filas  = MySQL.query.await('SELECT plate FROM lrp_vehicles')
    local placas = {}
    for _, fila in ipairs(filas or {}) do
        placas[fila.plate] = true
    end
    return placas
end)

-- Placas del propio jugador -- para destrabar solo cuando el dueño real
-- está cerca (mismo patrón ya usado hoy en lrp_mechanic).
lib.callback.register('lrp_carlock:obtenerMisPlacas', function(src)
    local player = Ox.GetPlayer(src)
    if not player then return {} end

    local filas  = MySQL.query.await('SELECT plate FROM lrp_vehicles WHERE character_id = ?', { player.charId })
    local placas = {}
    for _, fila in ipairs(filas or {}) do
        placas[fila.plate] = true
    end
    return placas
end)

-- Sistema de llaves (2026-08-02): placas para las que el jugador tiene
-- ACTUALMENTE una llave en su inventario -- se consulta ox_inventory
-- server-side de verdad (nunca confiar en lo que "diga" el cliente).
-- Complementa/reemplaza a 'obtenerMisPlacas': antes SOLO la placa
-- registrada en lrp_vehicles daba entrada libre, y esa lista puede quedar
-- desincronizada en el cliente (caché de 120s) justo después de sacar el
-- auto del garaje -- con la llave, la entrada no depende de esa caché.
lib.callback.register('lrp_carlock:obtenerMisLlaves', function(src)
    local items = exports.ox_inventory:GetInventoryItems(src)
    local placas = {}
    if items then
        for _, item in pairs(items) do
            if item.name == 'llaves_vehiculo' and item.metadata and item.metadata.plate then
                placas[item.metadata.plate] = true
            end
        end
    end
    return placas
end)

-- Distancia real entre el jugador y el vehículo -- sin esto, cualquiera
-- podría disparar estos eventos directo (sin pasar por ox_target) con el
-- netId de un auto lejano y forzarlo/tocarlo sin estar físicamente ahí.
local function distanciaAlVehiculo(src, veh)
    local ped = GetPlayerPed(src)
    if ped == 0 then return math.huge end
    return #(GetEntityCoords(ped) - GetEntityCoords(veh))
end

-- Forzar cerradura con lockpick -- el cliente ya hizo la animación/barra de
-- 10s antes de mandar este evento. Se valida y descuenta el ítem ACÁ (no
-- confiar en que el cliente diga que lo tiene).
RegisterNetEvent('lrp_carlock:forzarCerradura')
AddEventHandler('lrp_carlock:forzarCerradura', function(netId)
    local src = source
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(veh) then return end
    if distanciaAlVehiculo(src, veh) > 5.0 then return end

    local cantidad = exports.ox_inventory:GetItemCount(src, Config.Lockpick.item)
    if not cantidad or cantidad <= 0 then
        return lib.notify(src, { type = 'error', description = 'No tenés una ganzúa (lockpick).' })
    end

    local sacado = exports.ox_inventory:RemoveItem(src, Config.Lockpick.item, 1)
    if not sacado then
        return lib.notify(src, { type = 'error', description = 'No se pudo usar la ganzúa.' })
    end

    -- BUG encontrado y corregido (2026-07-20): se asumía que bastaba con
    -- aplicar el native en el cliente que forzó la cerradura y que el
    -- motor de red lo replicaba solo a los demás (funcionaba en pruebas
    -- con pocos jugadores) -- con varios jugadores reales cerca, si el que
    -- fuerza el auto no es el "dueño de red" de ese vehículo en ese
    -- momento, esa réplica no es confiable y el auto tardaba varios
    -- intentos en abrirse de verdad. Fix: el servidor le avisa a TODOS los
    -- clientes (`-1`) para que cada uno aplique el desbloqueo por su
    -- cuenta, sin depender de la réplica automática.
    TriggerClientEvent('lrp_carlock:aplicarDesbloqueo', -1, netId)

    -- Marca "forzado" (server-side, statebag): habilita la secuencia de
    -- puente + alarma en el cliente del que se suba a manejar. Se marca
    -- ACÁ y no en el cliente porque sv_stateBagStrictMode bloquea
    -- escrituras de cliente, y porque así nadie puede marcarse autos
    -- ajenos ni saltarse el puente.
    Entity(veh).state:set('forzado', true, true)

    lib.notify(src, { type = 'success', description = 'Cerradura forzada.' })
end)

-- ─────────────────────────────────────────────────────────────
-- Puente (hotwire) + alarma (2026-08-02) -- el cliente avisa que terminó
-- la barra de 10s. Se revalida acá: solo cuenta si el auto fue realmente
-- forzado con ganzúa (statebag 'forzado' puesto por este server) y quien
-- avisa está sentado de conductor AHORA -- un cliente modificado no puede
-- arrancar el motor sin hacer el puente completo.
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_carlock:puenteListo')
AddEventHandler('lrp_carlock:puenteListo', function(netId)
    local src = source
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(veh) then return end
    if not Entity(veh).state.forzado then return end
    if Entity(veh).state.puenteado then return end
    if GetPedInVehicleSeat(veh, -1) ~= GetPlayerPed(src) then return end

    Entity(veh).state:set('puenteado', true, true)
    TriggerClientEvent('lrp_carlock:arrancarForzado', src, netId)
end)

-- Marcar vehículo de trabajo (policía/EMS/banda) -- NO se puede hacer
-- desde el cliente con Entity(veh).state:set porque sv_stateBagStrictMode
-- está activo (bloquea StateBags escritos por el cliente, por seguridad).
-- Mismo patrón anti-trampa ya usado en lrp_garages/lrp_gangs: el cliente
-- solo avisa el MODELO que está por spawnear, y acá se correlaciona con el
-- vehículo real vía 'entityCreated' + dueño de red -- nunca se confía en
-- un netId que mande el cliente directo (alguien podría marcar como
-- "trabajo" el auto de otro para saltarse el bloqueo).
local pendienteVehiculoTrabajo = {}

RegisterNetEvent('lrp_carlock:avisarVehiculoTrabajo')
AddEventHandler('lrp_carlock:avisarVehiculoTrabajo', function(modeloHash)
    local src = source
    pendienteVehiculoTrabajo[src] = { modelo = modeloHash, expira = GetGameTimer() + 10000 }
end)

-- Hora de creación de cada vehículo (server-side) -- la usa la detección
-- de robo de respaldo para distinguir un auto que ya existía de uno recién
-- spawneado con el propio jugador adentro (garaje, /darvehiculo).
local creadoEn = {}

AddEventHandler('entityCreated', function(entity)
    -- Un vehículo ambiental puede ser tan efímero que ya no exista para
    -- cuando llegamos acá (mismo bug ya visto en lrp_garages/lrp_gangs) --
    -- sin este chequeo, GetEntityType/GetEntityModel tiran error de
    -- consola sobre una entidad inválida.
    if not DoesEntityExist(entity) then return end
    if GetEntityType(entity) ~= 2 then return end -- 2 = vehículo

    creadoEn[entity] = GetGameTimer()

    local owner = NetworkGetEntityOwner(entity)
    if not owner or owner == -1 then return end

    local pendiente = pendienteVehiculoTrabajo[owner]
    if pendiente and pendiente.expira > GetGameTimer() and GetEntityModel(entity) == pendiente.modelo then
        Entity(entity).state:set('esVehiculoTrabajo', true, true)
        pendienteVehiculoTrabajo[owner] = nil
    end
end)

AddEventHandler('entityRemoved', function(entity)
    creadoEn[entity] = nil
end)

-- Sistema de llaves (2026-08-02): true si el jugador tiene AHORA en su
-- inventario una llave con metadata.plate == placa. Consulta real a
-- ox_inventory server-side -- nunca confiar en lo que "diga" el cliente.
local function tieneLlave(src, placa)
    local encontradas = exports.ox_inventory:Search(src, 'slots', 'llaves_vehiculo', { plate = placa })
    return encontradas and #encontradas > 0
end

-- Trabar/destrabar manual -- SOLO con la llave física en el inventario
-- (2026-08-02: ya no alcanza con ser el dueño del registro -- pedido
-- explícito del usuario, la llave es el único mecanismo real. Así "prestar"
-- el auto funciona de verdad: si le doy la llave a un amigo, él también
-- puede trabarlo/destrabarlo, y si me la quedo yo sin ella, ni yo puedo).
RegisterNetEvent('lrp_carlock:alternarTraba')
AddEventHandler('lrp_carlock:alternarTraba', function(netId, trabar)
    local src = source
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(veh) then return end
    if distanciaAlVehiculo(src, veh) > 5.0 then return end

    local placa = GetVehicleNumberPlateText(veh):gsub('%s+', '')
    if not tieneLlave(src, placa) then
        return lib.notify(src, { type = 'error', description = 'No tenés las llaves de este vehículo.' })
    end

    -- Mismo fix que 'aplicarDesbloqueo': broadcast a todos, no confiar en
    -- la réplica automática del native.
    TriggerClientEvent('lrp_carlock:aplicarTraba', -1, netId, trabar)
end)

-- Marcar vehículo "robado" (2026-07-20) -- el cliente avisa apenas alguien
-- carjackea un auto ambiental que nuestro sistema todavía no había
-- decidido (tenía un NPC manejando). Se revalida acá antes de aplicar:
-- solo cuenta si quien reporta es de verdad quien está manejando ese auto
-- ahora mismo, y NUNCA si es un auto de trabajo o el propio auto
-- registrado del que reporta (evita spam/troleo marcando autos ajenos
-- como robados).
--
-- BUG encontrado y corregido (2026-07-20): la validación usaba
-- `NetworkGetEntityOwner(veh) == src` -- la propiedad de RED de un auto
-- recién carjackeado a un NPC puede tardar unos segundos en migrar al
-- jugador nuevo, así que este chequeo fallaba en silencio casi siempre
-- (confirmado con jugadores reales probando: nunca quedaba marcado).
-- Fix: chequear directamente que el jugador esté SENTADO como conductor
-- de ese auto ahora mismo (`GetPedInVehicleSeat`) -- mismo patrón ya
-- probado en `lrp_garages` para confirmar "es tu vehículo real", sin
-- depender de la propiedad de red.
-- Núcleo compartido de "marcar robado" -- lo usan tanto el aviso del
-- cliente (rápido, 300ms de precisión) como la detección server-side de
-- respaldo de más abajo. Devuelve true si quedó marcado.
local function marcarComoRobado(src, veh, netId)
    if not DoesEntityExist(veh) then return false end
    if vehiculosRobados[netId] then return false end -- ya marcado
    if Entity(veh).state.esVehiculoTrabajo then return false end

    local placa = GetVehicleNumberPlateText(veh):gsub('%s+', '')

    -- BUG corregido (2026-08-02): exceptuar por ser el DUEÑO registrado
    -- (ownerCharId) permitía arrancar sin puente con solo soltar la llave
    -- en el piso -- el dueño técnico seguía "exento" y 'forzado' nunca se
    -- ponía. Ahora es 100% por llave, sin excepción ni para el dueño real:
    -- sin la llave física encima, es indistinguible de un robo real, tanto
    -- para el puente como para el aviso a la policía.
    if tieneLlave(src, placa) then return false end -- tiene la llave (dueño o prestada), no es robo

    Entity(veh).state:set('robado', true, true)
    vehiculosRobados[netId] = veh
    infoRobado[netId] = {
        esDeJugador = MySQL.scalar.await('SELECT 1 FROM lrp_vehicles WHERE plate = ?', { placa }) ~= nil,
        vacioDesde  = nil,
    }

    -- Motor "sin puente" (2026-08-02): no es solo el caso de forzar la
    -- cerradura -- CUALQUIER robo (incluido encontrar el auto destrabado y
    -- manejarlo sin llave) exige hacer puente. Si ya venía forzado por
    -- ganzúa, esto es un no-op (idempotente).
    if not Entity(veh).state.forzado then
        Entity(veh).state:set('forzado', true, true)
    end

    return true
end

RegisterNetEvent('lrp_carlock:marcarRobado')
AddEventHandler('lrp_carlock:marcarRobado', function(netId)
    local src = source
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(veh) then return end
    if GetPedInVehicleSeat(veh, -1) ~= GetPlayerPed(src) then return end
    marcarComoRobado(src, veh, netId)
end)

-- ─────────────────────────────────────────────────────────────
-- Detección de robo SERVER-SIDE (2026-08-02) -- respaldo anti-cheat del
-- aviso del cliente: un cliente modificado puede simplemente no mandar
-- 'marcarRobado' y robar sin salir en el mapa. Acá el servidor revisa por
-- su cuenta quién está manejando qué (OneSync permite leerlo sin depender
-- del cliente) -- imposible de evadir desde el lado del jugador.
-- Solo se evalúa cuando CAMBIA el conductor de un vehículo (no en cada
-- vuelta), así la consulta de placa a la BD ocurre una sola vez por
-- transición y el costo con 32 jugadores es mínimo.
-- ─────────────────────────────────────────────────────────────
local conductorVisto = {} -- netId -> ped del último conductor evaluado

CreateThread(function()
    while true do
        Wait(4000)

        for _, srcStr in ipairs(GetPlayers()) do
            local src = tonumber(srcStr)
            local ped = GetPlayerPed(src)

            if ped and ped ~= 0 then
                local veh = GetVehiclePedIsIn(ped, false)

                if veh and veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
                    local netId = NetworkGetNetworkIdFromEntity(veh)

                    if conductorVisto[netId] ~= ped and not vehiculosRobados[netId] then
                        conductorVisto[netId] = ped

                        -- Margen de 5s desde la creación: un auto recién
                        -- spawneado con el jugador adentro (garaje propio,
                        -- /darvehiculo de admin) no es un robo -- mismo
                        -- criterio que el margen de 300ms del cliente,
                        -- adaptado al intervalo de 4s de este hilo.
                        local existiaAntes = creadoEn[veh] and (GetGameTimer() - creadoEn[veh]) >= 5000
                        if existiaAntes then
                            marcarComoRobado(src, veh, netId)
                        end
                    end
                end
            end
        end

        -- Limpieza de handles reciclados (mismo patrón que el cliente).
        for netId in pairs(conductorVisto) do
            local veh = NetworkGetEntityFromNetworkId(netId)
            if not veh or veh == 0 or not DoesEntityExist(veh) then
                conductorVisto[netId] = nil
            end
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Rastreo de posición del auto robado (2026-07-20) -- pedido del usuario:
-- que se vea "casi en toda la ciudad", no solo si el policía está cerca.
-- `AddBlipForEntity` (lo que se usaba antes en el cliente) NECESITA que el
-- vehículo esté streameado/cargado en la pantalla de ese jugador -- si el
-- policía está lejos, el auto ni existe en su cliente, así que nunca
-- podía ni crear el blip. Acá el SERVIDOR sí puede leer la posición de
-- CUALQUIER vehículo en cualquier parte del mapa sin depender de
-- streaming (ventaja de OneSync) -- se la manda a todos los clientes cada
-- pocos segundos, y cada cliente decide si dibuja el blip (solo si está
-- en servicio como policía, ver client/main.lua).
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        -- Bajado de 3000 a 1000ms (2026-08-02): con 3s el blip por
        -- coordenadas saltaba demasiado. El payload es mínimo (netId +
        -- coords por auto robado activo), 1s no pesa ni con 32 jugadores.
        Wait(1000)
        for netId, veh in pairs(vehiculosRobados) do
            if DoesEntityExist(veh) then
                TriggerClientEvent('lrp_carlock:posicionRobado', -1, netId, GetEntityCoords(veh))

                -- Evita que el juego lo borre solo por "tráfico ambiental
                -- abandonado lejos de todos" (limpieza automática normal del
                -- motor, nada que ver con nuestro código) -- se le pide al
                -- dueño de red ACTUAL que lo marque "mission entity" (exento
                -- de esa limpieza). Se repite cada vuelta porque el dueño de
                -- red migra solo entre clientes según quién esté más cerca.
                local owner = NetworkGetEntityOwner(veh)
                if owner and owner ~= -1 then
                    TriggerClientEvent('lrp_carlock:evitarLimpiezaRobado', owner, netId)
                end

                -- Autoborrado de robados de NPC abandonados -- solo para
                -- autos que NO son de un jugador real (ver infoRobado,
                -- calculado una sola vez al marcarlo robado). "Abandonado"
                -- = asiento del conductor vacío -- si alguien vuelve a
                -- subirse antes de cumplirse el umbral, se reinicia el
                -- conteo (sigue siendo un robo activo, no abandono).
                local info = infoRobado[netId]
                if info and not info.esDeJugador then
                    if GetPedInVehicleSeat(veh, -1) == 0 then
                        info.vacioDesde = info.vacioDesde or GetGameTimer()
                        if GetGameTimer() - info.vacioDesde >= UMBRAL_ABANDONO_MS then
                            DeleteEntity(veh) -- la vuelta siguiente de este mismo hilo limpia vehiculosRobados/infoRobado/blip, ver rama de abajo
                        end
                    else
                        info.vacioDesde = nil
                    end
                end
            else
                vehiculosRobados[netId] = nil
                infoRobado[netId]       = nil
                TriggerClientEvent('lrp_carlock:quitarBlipRobado', -1, netId)
            end
        end
    end
end)
