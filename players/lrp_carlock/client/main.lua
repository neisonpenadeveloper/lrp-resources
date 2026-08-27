-- ─────────────────────────────────────────────────────────────
-- Bloqueo de vehículos (2026-07-20) -- todo auto ambiental o civil
-- registrado nace TRABADO. El dueño real lo ve destrabado solo estando
-- cerca; cualquier otro necesita forzar la cerradura con una ganzúa
-- (lockpick) -- animación + barra de 10s. Autos de trabajo (policía/EMS/
-- banda) quedan afuera de este sistema por ahora.
-- ─────────────────────────────────────────────────────────────

local todasLasPlacas = {}
local misPlacas       = {}
local misLlaves       = {} -- placas para las que tengo llave AHORA en el inventario

local function refrescarPlacas()
    todasLasPlacas = lib.callback.await('lrp_carlock:obtenerTodasLasPlacas', false) or {}
    misPlacas       = lib.callback.await('lrp_carlock:obtenerMisPlacas', false) or {}
end

local function refrescarLlaves()
    misLlaves = lib.callback.await('lrp_carlock:obtenerMisLlaves', false) or {}
end

AddEventHandler('ox:playerLoaded', refrescarPlacas)
AddEventHandler('ox:playerLoaded', refrescarLlaves)
CreateThread(function()
    refrescarPlacas() -- de una, por si el recurso reinicia con el jugador ya cargado
    refrescarLlaves()
    while true do
        Wait(120000)
        refrescarPlacas()
    end
end)

-- Llaves: refrescar cada vez que cambia el inventario (recibir una llave
-- nueva del garaje, o perderla/tirarla) -- más ágil que esperar 120s, ya
-- que esto es justo lo que soluciona la desincronización de misPlacas.
AddEventHandler('ox_inventory:updateInventory', refrescarLlaves)

-- BUG encontrado y corregido (2026-07-20): si el vehículo apuntado con
-- ox_target desaparece justo en el instante de la consulta (un NPC que se
-- fue, un auto que despawneó), `GetVehicleNumberPlateText` devuelve nil y
-- rompía cualquier canInteract que llamara a `placaDe` -- protegido con
-- `DoesEntityExist` acá, una sola vez, para cubrir todos los usos.
local function placaDe(veh)
    if not DoesEntityExist(veh) then return '' end
    return GetVehicleNumberPlateText(veh):gsub('%s+', '')
end

-- true si este vehículo debe entrar al sistema de bloqueo -- tráfico
-- ambiental (con o sin conductor) o un auto civil registrado (está en
-- lrp_vehicles). Los de trabajo (policía/EMS/banda) se excluyen por la
-- bandera 'esVehiculoTrabajo' que cada job pone en su propio spawn -- ver
-- lrp_police/lrp_ems/lrp_gangs.
--
-- BUG encontrado y corregido (2026-07-20, primera vuelta): un auto
-- ambiental se "networkea" solo apenas el jugador está cerca -- chequear
-- SOLO `NetworkGetEntityIsNetworked` hacía que pareciera "de un jugador
-- real" y se salteaba del bloqueo.
--
-- BUG encontrado y corregido (2026-07-20, segunda vuelta): el chequeo de
-- arriba exigía un NPC manejando (`conductor ~= 0`) para contar como
-- ambiental -- un auto parqueado y VACÍO (el caso más común, decoración
-- de calle) no tiene conductor y no cumplía nada, así que nunca se
-- bloqueaba. Confirmado por el usuario probando en el juego: los autos
-- con NPC manejando sí quedaban 100% bloqueados, los parados solos no.
-- Fix: dar vuelta la lógica -- todo lo que NO sea una placa registrada y
-- NO sea un vehículo de trabajo se bloquea, tenga o no conductor. Solo se
-- deja afuera si hay un JUGADOR real manejándolo ahora mismo (para no
-- trabarle el auto en la cara a alguien que lo está usando de verdad).
--
-- BUG encontrado y corregido (2026-07-20, tercera vuelta): un auto
-- ambiental recién "streamea" (aparece en GetGamePool) cuando el jugador
-- se acerca -- justo el momento en que este hilo lo procesa por primera
-- vez. Si en ESE instante un NPC lo está manejando, trabarle la puerta a
-- mitad de viaje le rompe la tarea de IA y lo hace bajarse y abandonar el
-- auto a mitad de calle (confirmado por el usuario, se bajaban "apenas me
-- acerco"). Fix: devolver un segundo valor `decidido` -- si hay un NPC
-- manejando ahora mismo, no se decide nada todavía (no se marca como
-- procesado), se vuelve a evaluar en la próxima vuelta (3s) hasta que
-- quede realmente parado y vacío.
-- BUG encontrado y corregido (2026-07-20, cuarta vuelta): la rama de
-- "conductor real jugador" devolvía `decidido=true` (para SIEMPRE) -- si
-- justo en el momento en que ESTE cliente vio el auto por primera vez
-- había un jugador real manejándolo (ej. un ladrón todavía arriba de un
-- auto robado), este cliente lo excluía en forma DEFINITIVA, y aunque el
-- ladrón lo estacionara y bajara después, ese cliente en particular nunca
-- lo volvía a evaluar -- quedaba sin trabar para siempre en SU pantalla,
-- aunque en la de otros jugadores (que lo vieron ya vacío) sí funcionara
-- bien. Confirmado con jugadores reales: "a uno le funciona, a otro no".
-- Fix: mismo tratamiento que un NPC manejando -- no decidir nada todavía,
-- reevaluar en la próxima vuelta (3s) hasta que quede vacío de verdad.
local function esVehiculoRelevante(veh)
    local placa = placaDe(veh)
    if todasLasPlacas[placa] then return true, true end

    if Entity(veh).state.esVehiculoTrabajo then return false, true end

    local conductor = GetPedInVehicleSeat(veh, -1)
    if conductor ~= 0 then return false, false end

    return true, true
end

-- ─────────────────────────────────────────────────────────────
-- Bloqueo inicial -- UNA sola vez por vehículo (cuando se lo ve por
-- primera vez). Después de esto, el estado de la cerradura queda 100% en
-- manos de las acciones del jugador (forzar/destrabar/trabar) -- este
-- hilo nunca vuelve a tocar un vehículo ya procesado, para no pisar esas
-- acciones. Recorrido acotado + Wait() en cada vuelta (lección de esta
-- misma noche: cualquier loop sobre GetGamePool necesita ceder el hilo).
-- ─────────────────────────────────────────────────────────────
local yaProcesado      = {}
local vehiculosManejados = {} -- solo los que SÍ entran a nuestro sistema (relevantes)
local trabadoManual    = {} -- true = el dueño lo trabó a propósito, la comodidad de cercanía no lo toca

-- Hora (GetGameTimer) de la primera vez que vimos existir cada vehículo,
-- sea cual sea su estado (parado, con NPC, con jugador) -- se sella en el
-- hilo "anti romper vidrio" de más abajo, que ya barre TODOS los autos
-- cercanos cada 500ms. Es la señal que usa el sistema de "robado" para
-- distinguir un auto que ya existía de uno recién creado con el propio
-- jugador adentro (ver más abajo).
local primeraVezVisto = {}

CreateThread(function()
    while true do
        -- Limpieza: los handles de vehículo se RECICLAN al despawnear --
        -- sin esto, un handle viejo marcado en yaProcesado podía terminar
        -- perteneciendo a un auto nuevo real y saltearse su bloqueo.
        for veh in pairs(yaProcesado) do
            if not DoesEntityExist(veh) then
                yaProcesado[veh]        = nil
                vehiculosManejados[veh] = nil
                primeraVezVisto[veh]    = nil
            end
        end

        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if not yaProcesado[veh] and DoesEntityExist(veh) then
                local relevante, decidido = esVehiculoRelevante(veh)
                if decidido then
                    yaProcesado[veh] = true
                    if relevante then
                        vehiculosManejados[veh] = true
                        SetVehicleDoorsLocked(veh, 2)
                    end
                end
            elseif DoesEntityExist(veh) then
                -- Auto ambiental ya trabado por nosotros cuando estuvo
                -- estacionado, pero cuyo NPC volvió a manejarlo: destrabar
                -- (2026-08-02) para que en movimiento sea carjackeable como
                -- en GTA vanilla. El bloqueo es solo para autos parados.
                -- Los autos registrados de jugadores quedan afuera (un NPC
                -- no maneja autos de jugadores, pero se chequea igual).
                local conductor = GetPedInVehicleSeat(veh, -1)
                if conductor ~= 0 and not IsPedAPlayer(conductor)
                    and GetVehicleDoorLockStatus(veh) == 2
                    and not todasLasPlacas[placaDe(veh)] then
                    SetVehicleDoorsLocked(veh, 1)
                    -- Se saca de yaProcesado: cuando vuelva a quedar parado
                    -- y vacío, el hilo lo re-traba solo en la próxima vuelta.
                    yaProcesado[veh]        = nil
                    vehiculosManejados[veh] = nil
                end
            end
            Wait(0)
        end
        Wait(3000)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Robo de vehículos (2026-07-20, tercer rediseño): ahora cubre CUALQUIER
-- robo -- auto ambiental con NPC manejando O auto registrado de OTRO
-- jugador -- no solo el caso de carjack a un NPC. Pedido explícito del
-- usuario: "sea cual sea el robo" tiene que marcar en el mapa.
--
-- BUG encontrado y corregido (variante anterior, con `vistoConNpc`
-- decidido por el hilo de 3s): confirmado con jugadores reales -- un auto
-- carjackeado "al toque", recién aparecido delante del jugador, nunca
-- llegaba a pasar por una vuelta del hilo de bloqueo inicial (cada 3s)
-- antes de ser robado, así que `vistoConNpc` nunca se marcaba y el robo
-- no se reportaba. Fix: usar `primeraVezVisto` (sellado por el hilo
-- anti-vidrio, que corre cada 500ms sobre TODOS los autos cercanos, no
-- solo los ya "decididos") -- mucho más rápido en detectar.
--
-- Ahora "legítimo" (no reportar) es: el auto de TRABAJO, o TU PROPIO auto
-- registrado (`misPlacas`) -- el de OTRO jugador registrado ya NO cuenta
-- como legítimo, a diferencia de antes. Para no confundir un auto recién
-- creado (`/car`, admin) con un robo real, solo se reporta si el auto ya
-- existía hace más de 300ms antes de que el jugador quedara de conductor
-- (bajado de 1000ms, ver bug de más abajo).
-- ─────────────────────────────────────────────────────────────
local ultimoVehiculoDetectado = nil
local yaReportado             = {}

CreateThread(function()
    while true do
        Wait(500)
        local ped = PlayerPedId()
        local veh = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or nil

        if veh and veh ~= ultimoVehiculoDetectado and DoesEntityExist(veh) and GetPedInVehicleSeat(veh, -1) == ped then
            local placaVeh   = placaDe(veh)
            -- BUG corregido (2026-08-02): 'misPlacas' (dueño en la base)
            -- seguía exceptuando del robo aunque no tuvieras la llave
            -- encima -- soltabas la llave, entrabas igual (el auto quedaba
            -- destrabado de antes) y como "esMio" daba true nunca se
            -- marcaba 'forzado', así que arrancaba con solo la E. Ahora es
            -- 100% por llave, sin excepción ni para el dueño real -- el
            -- server revalida esto igual (autoridad real), esto de acá solo
            -- evita mandar el evento de más.
            local esMio      = misLlaves[placaVeh]
            local esTrabajo  = Entity(veh).state.esVehiculoTrabajo
            -- Bajado de 1000 a 300ms (2026-07-20): un robo "al toque",
            -- justo delante del policía, no llegaba a cumplir el margen
            -- de 1s y se perdía el reporte. 300ms sigue alcanzando de
            -- sobra para distinguir un auto recién creado por admin
            -- (edad 0, mismo instante) de un robo real.
            local existiaAntes = primeraVezVisto[veh] and (GetGameTimer() - primeraVezVisto[veh]) >= 300

            if not esMio and not esTrabajo and existiaAntes and not yaReportado[veh] then
                yaReportado[veh] = true
                TriggerServerEvent('lrp_carlock:marcarRobado', NetworkGetNetworkIdFromEntity(veh))
            end
        end

        ultimoVehiculoDetectado = veh
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Blip de "vehículo robado" -- solo lo arma un cliente que sea policía EN
-- SERVICIO ahora mismo (pregunta a lrp_police, no duplicamos el tracking
-- acá).
--
-- BUG encontrado y corregido (2026-07-20): la primera versión usaba
-- `AddBlipForEntity(veh)`, que solo funciona si el vehículo está
-- STREAMEADO en tu cliente (cargado porque estás relativamente cerca) --
-- si el policía estaba lejos, el auto ni existía en su pantalla y el blip
-- nunca se creaba ("no me aparece si está muy lejos"). Fix: el SERVIDOR
-- rastrea la posición real del auto (sin depender de streaming, ver
-- server/main.lua) y la manda cada 3s por evento -- acá se arma un blip
-- por COORDENADAS (`AddBlipForCoord`), que no necesita el auto cargado
-- para nada, y se le actualiza la posición cada vez que llega un aviso
-- nuevo. Visible en toda la ciudad, se mueve solo cada ~3s (no es
-- perfectamente fluido, pero es un GPS, no debería serlo tampoco).
--
-- Limitación conocida y aceptada: si un policía entra en servicio DESPUÉS
-- de que un auto ya quedó marcado robado, no ve el blip retroactivo hasta
-- el próximo aviso de posición (máximo 3s de espera) -- no vale la pena
-- una lista server-side solo para ese caso.
-- ─────────────────────────────────────────────────────────────
-- netId -> { blip = handle, tipo = 'entidad' | 'coord' }
-- Mejora de fluidez (2026-08-02): si el auto robado está STREAMEADO en este
-- cliente (el policía lo tiene cerca, el caso de una persecución), el blip
-- se pega a la ENTIDAD (`AddBlipForEntity`) y el juego lo mueve solo, 100%
-- fluido, sin esperar eventos. El blip por coordenadas queda solo para
-- cuando el auto está lejos/no cargado -- ahí un pequeño salto no se nota.
-- Cada aviso del servidor decide qué tipo corresponde y cambia de uno a
-- otro según el auto entre o salga del área streameada.
local blipsRobados = {}

local function estilarBlipRobado(blip)
    SetBlipSprite(blip, 225)
    SetBlipColour(blip, 1) -- rojo
    SetBlipScale(blip, 0.9)
    SetBlipAsShortRange(blip, false) -- visible en el mapa grande, no solo cerca
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Vehículo robado')
    EndTextCommandSetBlipName(blip)
end

local function quitarBlip(netId)
    local reg = blipsRobados[netId]
    if reg then
        if DoesBlipExist(reg.blip) then RemoveBlip(reg.blip) end
        blipsRobados[netId] = nil
    end
end

RegisterNetEvent('lrp_carlock:posicionRobado')
AddEventHandler('lrp_carlock:posicionRobado', function(netId, coords)
    if not exports.lrp_police:estaEnServicio() then
        -- Si salió de servicio con un blip vivo, limpiarlo acá mismo.
        quitarBlip(netId)
        return
    end

    local veh       = NetworkGetEntityFromNetworkId(netId)
    local streameado = veh ~= 0 and DoesEntityExist(veh)
    local reg       = blipsRobados[netId]

    if streameado then
        if not reg or reg.tipo ~= 'entidad' or not DoesBlipExist(reg.blip) then
            quitarBlip(netId)
            local blip = AddBlipForEntity(veh)
            estilarBlipRobado(blip)
            blipsRobados[netId] = { blip = blip, tipo = 'entidad' }
        end
        -- Tipo 'entidad': el juego lo mueve solo, nada más que hacer.
    else
        if reg and reg.tipo == 'coord' and DoesBlipExist(reg.blip) then
            SetBlipCoords(reg.blip, coords.x, coords.y, coords.z)
        else
            quitarBlip(netId)
            local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
            estilarBlipRobado(blip)
            blipsRobados[netId] = { blip = blip, tipo = 'coord' }
        end
    end
end)

RegisterNetEvent('lrp_carlock:quitarBlipRobado')
AddEventHandler('lrp_carlock:quitarBlipRobado', function(netId)
    quitarBlip(netId)
end)

-- El servidor nos pide esto cada 3s mientras seamos el dueño de red actual
-- del auto robado -- marcarlo "mission entity" lo exime de la limpieza
-- automática de tráfico ambiental abandonado (la causa real de que un auto
-- robado dejado lejos de todos desapareciera del mapa).
RegisterNetEvent('lrp_carlock:evitarLimpiezaRobado')
AddEventHandler('lrp_carlock:evitarLimpiezaRobado', function(netId)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if veh and veh ~= 0 and DoesEntityExist(veh) then
        SetEntityAsMissionEntity(veh, true, true)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Anti "romper vidrio" -- mantener apretado el botón de entrar en un auto
-- vacío TRABADO deja que el propio motor de GTA lo abra igual rompiendo el
-- vidrio (mecánica nativa, `SetVehicleDoorsLocked` solo no la frena).
-- `SetVehicleDoorsLockedForPlayer` sí -- niega la entrada a UN jugador
-- puntual sin importar cómo intente entrar. Se sincroniza solo con el
-- estado real del auto (si está trabado, me niega a MÍ; si se destraba
-- por cualquier motivo -- dueño cerca, ganzúa, trabar/destrabar manual --
-- se libera solo, sin código repetido en cada lugar que desbloquea).
--
-- BUG DE SEGURIDAD encontrado y corregido (2026-07-20): esto antes solo
-- recorría `vehiculosManejados` (los vehículos que el hilo de bloqueo
-- inicial ya "decidió", que corre cada 3s). Un auto recién trabado (por
-- ejemplo, apenas sale del garaje) podía tener hasta ~3s SIN esta
-- protección en los clientes de OTROS jugadores cercanos, aunque
-- `GetVehicleDoorLockStatus` ya marcara 2 (trabado) -- suficiente ventana
-- para romper el vidrio y entrar sin ganzúa. Fix: recorrer TODOS los
-- vehículos cercanos directamente (sin depender de `vehiculosManejados`),
-- así la protección se aplica apenas el auto aparece trabado, sin esperar
-- a que el otro hilo lo "decida".
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(500)
        local miId       = PlayerId()
        local pedCoords  = GetEntityCoords(PlayerPedId())

        -- Limpieza de trabadoManual por handles reciclados (vivía en el
        -- hilo de "comodidad del dueño", eliminado 2026-08-02 por ser un
        -- hueco de seguridad -- esta limpieza sí seguía haciendo falta).
        for veh in pairs(trabadoManual) do
            if not DoesEntityExist(veh) then trabadoManual[veh] = nil end
        end

        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if DoesEntityExist(veh) then
                primeraVezVisto[veh] = primeraVezVisto[veh] or GetGameTimer()
                -- Solo autos SIN conductor -- a uno ocupado (NPC o jugador)
                -- no se le puede "romper el vidrio" caminando igual, y
                -- tocar este native sobre un auto con un NPC manejando le
                -- rompe la tarea de IA (mismo bug ya visto antes, esta vez
                -- reintroducido al ampliar este hilo a todos los autos
                -- cercanos).
                if GetPedInVehicleSeat(veh, -1) == 0 and #(pedCoords - GetEntityCoords(veh)) <= 20.0 then
                    -- BUG corregido (2026-08-02, segunda vuelta): la primera
                    -- versión de este fix restringía TODO auto ajeno sin mirar
                    -- el estado de la cerradura -- un auto ya forzado con
                    -- ganzúa (estado 1) seguía negando la entrada igual.
                    -- Criterio final: se te niega la entrada si el auto está
                    -- TRABADO (estado 2, comportamiento original) O si el hilo
                    -- de bloqueo inicial todavía no lo procesó (cierra la
                    -- ventana de ~3s donde un auto recién streameado se podía
                    -- abrir rompiendo el vidrio antes de quedar trabado).
                    -- Un auto destrabado legítimamente (ganzúa, dueño) ya
                    -- pasó por yaProcesado y tiene estado 1 -> entrada libre.
                    --
                    -- Sistema de llaves (2026-08-02, CUARTA vuelta -- ahora
                    -- SÍ es obligatoria): la llave (misLlaves) es el ÚNICO
                    -- mecanismo real de acceso, ya no 'misPlacas' como
                    -- alternativa -- el pedido explícito del usuario fue "no
                    -- necesito las llaves para encender el coche", es decir:
                    -- ser el dueño registrado en la base NO debe alcanzar
                    -- por sí solo. Sin la llave física en el inventario
                    -- (aunque el auto figure a tu nombre), tenés que forzar
                    -- la cerradura con ganzúa igual que un desconocido.
                    -- 'misPlacas' se sigue usando para otras cosas (avisos,
                    -- comodidad de destrabado al acercarse), pero YA NO
                    -- concede entrada por sí sola.
                    -- Bloqueo manual (2026-08-02): si el dueño/tenedor de la
                    -- llave lo trabó a propósito por el menú ALT, eso pesa
                    -- MÁS que la llave -- ni él mismo entra hasta destrabarlo
                    -- explícitamente ("Destrabar vehículo"). Sin esto, la
                    -- llave siempre dejaba pasar y el botón "Trabar" no
                    -- servía de nada para su propio dueño.
                    local placa = placaDe(veh)
                    local restringir
                    if trabadoManual[veh] then
                        restringir = true
                    else
                        restringir = not misLlaves[placa]
                            and not Entity(veh).state.esVehiculoTrabajo
                            and (GetVehicleDoorLockStatus(veh) == 2 or not yaProcesado[veh])
                    end
                    SetVehicleDoorsLockedForPlayer(veh, miId, restringir)
                end
            end
            Wait(0)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- ELIMINADO (2026-08-02, auditoría de seguridad): esta "comodidad del
-- dueño" usaba SetVehicleDoorsLocked GLOBAL (destraba el auto para TODO
-- EL MUNDO, no solo para el tenedor de la llave) -- un jugador SIN llave
-- parado justo al lado se beneficiaba del destrabado ajeno y podía
-- subirse sin forzar nada. Contradice el diseño "100% por llave, sin
-- excepción" de hoy. Ya no hace falta: el hilo anti-vidrio (más abajo)
-- usa SetVehicleDoorsLockedForPlayer -- acceso PERSONAL por llave, cada
-- 500ms, sin tocar el estado real (nativo) del auto para nadie más. La
-- limpieza de `trabadoManual` por handles reciclados que vivía acá se
-- movió al hilo de arriba para no perderla.
-- ─────────────────────────────────────────────────────────────

RegisterNetEvent('lrp_carlock:aplicarDesbloqueo')
AddEventHandler('lrp_carlock:aplicarDesbloqueo', function(netId)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if DoesEntityExist(veh) then
        SetVehicleDoorsLocked(veh, 1)
    end
end)

RegisterNetEvent('lrp_carlock:aplicarTraba')
AddEventHandler('lrp_carlock:aplicarTraba', function(netId, trabar)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if DoesEntityExist(veh) then
        trabadoManual[veh] = trabar or nil
        SetVehicleDoorsLocked(veh, trabar and 2 or 1)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Encendido manual (2026-08-02) -- el motor NUNCA arranca solo al subirte,
-- ni siquiera en tu propio auto o uno prestado con llave: hay que
-- presionar E. Es aparte del puente (arriba) -- este es el caso NORMAL
-- (dueño/llave), el puente es el caso de robo (sin llave). Mientras el
-- auto esté en puente (forzado y no puenteado), este bloque no hace nada
-- -- el otro hilo ya se encarga de apagar/prender el motor.
-- ─────────────────────────────────────────────────────────────
local vehEsperandoEncendido = nil -- vehículo sentado con el motor apagado, esperando la E
local vehActualEncendido    = nil -- último vehículo detectado (para saber cuándo cambiaste de auto)

local function dibujarAvisoEncender()
    SetTextFont(4)
    SetTextScale(0.38, 0.38)
    SetTextColour(255, 255, 255, 220)
    SetTextOutline()
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString('Presioná ~INPUT_CONTEXT~ para encender el vehículo')
    DrawText(0.5, 0.88)
end

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local veh = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or nil
        local soyConductor = veh and DoesEntityExist(veh) and GetPedInVehicleSeat(veh, -1) == ped

        if soyConductor and veh ~= vehActualEncendido then
            -- Entrada nueva a un vehículo: si NO está en medio del puente
            -- (robo sin llave), apagar el motor y esperar la E. Si está en
            -- puente, no tocar nada -- ese hilo manda.
            local estado = Entity(veh).state
            if not (estado.forzado and not estado.puenteado) then
                SetVehicleEngineOn(veh, false, true, true)
                -- BUG corregido (2026-08-02): apagar el motor NO alcanza --
                -- acelerando (W) igual movía el auto un poco (GTA lo deja
                -- avanzar aunque el motor esté "apagado" a nivel script).
                -- SetVehicleUndriveable de verdad inmoviliza el vehículo,
                -- sin importar qué controles apriete el jugador.
                SetVehicleUndriveable(veh, true)
                vehEsperandoEncendido = veh
            else
                vehEsperandoEncendido = nil
            end
        elseif not soyConductor then
            vehEsperandoEncendido = nil
        end
        vehActualEncendido = soyConductor and veh or nil

        -- BUG corregido (2026-08-02): 'forzado' lo pone el SERVIDOR unos
        -- cientos de ms (o hasta 4s) después de detectar que manejás sin
        -- llave -- cuando eso pasaba DESPUÉS de ya estar mostrando este
        -- aviso (no en el instante de subir), este hilo nunca se enteraba y
        -- los 2 avisos (este + el del puente) quedaban superpuestos. Ahora
        -- se corta apenas el auto pasa a modo robo, y el hilo del puente
        -- toma la posta solo.
        if vehEsperandoEncendido and Entity(vehEsperandoEncendido).state.forzado
            and not Entity(vehEsperandoEncendido).state.puenteado then
            vehEsperandoEncendido = nil
        end

        if vehEsperandoEncendido and DoesEntityExist(vehEsperandoEncendido) then
            dibujarAvisoEncender()
            -- Control 38 = INPUT_PICKUP ("E" por defecto) -- MISMO control
            -- que usa el resto de los recursos del proyecto para la E
            -- (concesionario, gasolinera, garaje, drogas, policía, EMS,
            -- mecánico...). Corregido 2026-08-04: acá se usaba el control 51
            -- (INPUT_CONTEXT, también "E" por defecto pero un control
            -- DISTINTO e independiente en el motor de GTA) -- si a un
            -- jugador se le desincroniza justo el 51, la E le sigue
            -- funcionando en TODO el resto del server excepto acá. Usar
            -- siempre el mismo control en todo el proyecto para "E" evita
            -- este tipo de inconsistencia entre jugadores.
            if IsControlJustPressed(0, 38) then
                SetVehicleUndriveable(vehEsperandoEncendido, false)
                -- instantly=false (2026-08-04): con 'true' el motor pasaba a
                -- "andando" de un salto, sin el sonido/arranque real del
                -- juego -- con 'false' el motor arranca de verdad (mismo
                -- efecto de sonido que ya usa el crank del puente más abajo).
                SetVehicleEngineOn(vehEsperandoEncendido, true, false, false)
                vehEsperandoEncendido = nil
            else
                -- Insistir CADA FRAME (motor Y undriveable) hasta que se
                -- presiona la E -- si el motor arrancaba solo un instante
                -- después de entrar (animación de subida), o si el jugador
                -- aceleraba, un solo chequeo no bastaba.
                SetVehicleEngineOn(vehEsperandoEncendido, false, true, true)
                SetVehicleUndriveable(vehEsperandoEncendido, true)
            end
            Wait(0)
        else
            Wait(300)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Puente (hotwire) + alarma (2026-08-02) -- un auto forzado con ganzúa
-- (statebag 'forzado', lo pone el server) no arranca hasta hacer un
-- "puente" de 10s sentado de conductor. El motor se mantiene apagado a la
-- fuerza durante la barra; al completar, el SERVER valida y autoriza el
-- arranque ('arrancarForzado') -- recién ahí prende el motor y suena la
-- alarma del auto por 10s. Si cancela o se baja, queda pendiente y se
-- reintenta al volver a subirse.
--
-- AJUSTE (2026-08-02, segunda vuelta): antes el puente arrancaba SOLO al
-- sentarse -- ahora, mismo estilo que el encendido normal, hay que
-- presionar E primero ("Presioná E para intentar encender el coche"). Más
-- realista y consistente con el resto del sistema de llaves.
-- ─────────────────────────────────────────────────────────────
local puenteEnCurso = false
-- BUG corregido (2026-08-04): true desde que se manda 'puenteListo' hasta
-- que llega la confirmación del server ('arrancarForzado') o se cumple el
-- salvavidas de abajo. Sin esto, apenas la barra completaba y
-- 'puenteEnCurso' pasaba a false, el hilo de abajo volvía a entrar en
-- "esperando la E" en el mismo frame (el statebag 'puenteado' todavía no
-- había llegado del server) y forzaba el motor apagado DE NUEVO justo
-- cuando 'arrancarForzado' lo estaba prendiendo -- el auto quedaba
-- "sordo" al arranque hasta bajarse y volver a subir.
local esperandoConfirmacionPuente = false

local function dibujarAvisoPuente()
    SetTextFont(4)
    SetTextScale(0.38, 0.38)
    SetTextColour(255, 180, 60, 220)
    SetTextOutline()
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString('Presioná ~INPUT_CONTEXT~ para intentar encender el coche')
    DrawText(0.5, 0.88)
end

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local veh = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or nil
        local esperandoPuente = veh and not puenteEnCurso and not esperandoConfirmacionPuente
            and DoesEntityExist(veh)
            and GetPedInVehicleSeat(veh, -1) == ped
            and Entity(veh).state.forzado and not Entity(veh).state.puenteado

        if not esperandoPuente then
            Wait(500)
        else
            dibujarAvisoPuente()

            -- BUG corregido (2026-08-04): mientras se espera que se presione
            -- la E, este hilo no forzaba nada -- el propio GTA dispara su
            -- animación/arranque vanilla de "puentear" al forzar la entrada
            -- a un auto trabado (parte de la tarea nativa de entrar al
            -- vehículo, no algo que dispare este script), así que el motor
            -- se prendía solo antes de que el jugador llegara a apretar E.
            -- Mismo fix que ya tiene el encendido normal (arriba): insistir
            -- CADA FRAME también en esta espera, no solo durante el puente
            -- ya iniciado.
            SetVehicleEngineOn(veh, false, true, true)
            SetVehicleUndriveable(veh, true)

            if IsControlJustPressed(0, 38) then -- INPUT_PICKUP ("E"), mismo control que el resto del proyecto -- ver nota arriba
                puenteEnCurso = true
                local netId = NetworkGetNetworkIdFromEntity(veh)

                -- Inmovilizado de verdad durante todo el puente -- apagar
                -- el motor solo no bastaba, acelerando igual se movía un
                -- poco (mismo fix que el encendido normal).
                SetVehicleUndriveable(veh, true)

                -- Mantener el motor apagado durante el puente, PERO cada
                -- ~2.5s se deja "intentar arrancar" 700ms (crank real del
                -- motor con instantly=false) y se corta -- eso genera el
                -- sonido auténtico del arranque fallando, sin archivos de
                -- audio externos. Tope natural: corre solo mientras
                -- puenteEnCurso (máx. 10s de barra).
                local vehPuente = veh
                CreateThread(function()
                    local proximoIntento = GetGameTimer() + 2000
                    while puenteEnCurso and DoesEntityExist(vehPuente) do
                        if GetGameTimer() >= proximoIntento then
                            SetVehicleEngineOn(vehPuente, true, false, true) -- crank (arranque no instantáneo)
                            local finIntento = GetGameTimer() + 700
                            while puenteEnCurso and GetGameTimer() < finIntento do Wait(0) end
                            proximoIntento = GetGameTimer() + 2500
                        end
                        SetVehicleEngineOn(vehPuente, false, true, true)
                        SetVehicleUndriveable(vehPuente, true)
                        Wait(0)
                    end
                end)

                -- Animación sentado hurgando bajo el volante (flag 49 =
                -- loop + solo tren superior, compatible con ir sentado).
                -- Se valida que el dict exista ANTES: si no existe, se
                -- sigue sin animación en vez de reventar la barra.
                local anim = {
                    dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
                    clip = 'machinic_loop_mechandplayer',
                    flag = 49,
                }
                if not DoesAnimDictExist(anim.dict) then anim = nil end

                -- pcall: si progressBar tira error por cualquier motivo,
                -- puenteEnCurso quedaba trabado en true PARA SIEMPRE y el
                -- puente no volvía a intentarse nunca (bug 2026-08-02).
                local ok, completo = pcall(lib.progressBar, {
                    duration     = 10000,
                    label        = '🔌 Haciendo puente...',
                    useWhileDead = false,
                    canCancel    = true,
                    disable      = { move = true, car = true, combat = true },
                    anim         = anim,
                })

                puenteEnCurso = false
                completo = ok and completo

                if completo and DoesEntityExist(veh) and GetPedInVehicleSeat(veh, -1) == ped then
                    esperandoConfirmacionPuente = true
                    TriggerServerEvent('lrp_carlock:puenteListo', netId)

                    -- Salvavidas: si el server no contesta por lo que sea
                    -- (rechazo por revalidación, desconexión momentánea),
                    -- no dejar esto trabado en true para siempre -- mismo
                    -- espíritu que el pcall que ya evita que puenteEnCurso
                    -- quede pegado más arriba.
                    SetTimeout(5000, function()
                        esperandoConfirmacionPuente = false
                    end)
                end
            else
                Wait(0) -- todavía esperando que presione E -- ceder el hilo cada frame
            end
        end
    end
end)

RegisterNetEvent('lrp_carlock:arrancarForzado')
AddEventHandler('lrp_carlock:arrancarForzado', function(netId)
    local veh = NetworkGetEntityFromNetworkId(netId)
    esperandoConfirmacionPuente = false
    if not DoesEntityExist(veh) then return end

    SetVehicleUndriveable(veh, false)
    -- instantly=false (2026-08-04): mismo fix que el encendido normal --
    -- que el arranque final del puente también suene de verdad, no un
    -- salto instantáneo a "andando".
    SetVehicleEngineOn(veh, true, false, false)

    -- Alarma del propio auto por 10s -- el que hace el puente es el
    -- conductor (dueño de red), así que el estado de la alarma se replica
    -- solo a los demás clientes cercanos.
    SetVehicleAlarm(veh, true)
    StartVehicleAlarm(veh)
    SetTimeout(10000, function()
        if DoesEntityExist(veh) then
            SetVehicleAlarmTimeLeft(veh, 1)
        end
    end)
end)

-- ─────────────────────────────────────────────────────────────
-- ox_target
-- ─────────────────────────────────────────────────────────────
exports.ox_target:addGlobalVehicle({
    {
        name        = 'lrp_carlock_forzar',
        icon        = 'fas fa-user-secret',
        label       = '🔓 Forzar cerradura',
        distance    = 2.0,
        canInteract = function(entity)
            local placa = placaDe(entity)
            -- Con llave no hace falta forzar nada -- ni se ofrece la opción.
            if GetVehicleDoorLockStatus(entity) ~= 2 or misLlaves[placa] then return false end
            -- Solo mostrar la opción si el jugador realmente tiene la
            -- ganzúa -- si no, ni se ofrece, para no confundir con una
            -- acción que va a fallar igual (pedido explícito del usuario).
            return exports.ox_inventory:Search('count', Config.Lockpick.item) > 0
        end,
        onSelect    = function(data)
            local ped = PlayerPedId()
            local veh = data.entity

            lib.requestAnimDict(Config.Lockpick.dict)
            TaskPlayAnim(ped, Config.Lockpick.dict, Config.Lockpick.clip, 3.0, 3.0, -1, 1, 0, false, false, false)

            -- Clicks metálicos de ganzúa mientras dura la barra (2026-08-02):
            -- se reusa el sonido nativo "Drill_Pin_Break" del atraco a la
            -- Fleeca (un click de pin metálico) a intervalos irregulares --
            -- sin archivos de audio externos. Solo lo escucha este cliente
            -- (PlaySoundFromEntity no se replica por red).
            local sonando = true
            CreateThread(function()
                RequestScriptAudioBank('DLC_MPHEIST/HEIST_FLEECA_DRILL', false)
                while sonando and DoesEntityExist(veh) do
                    local idSonido = GetSoundId()
                    PlaySoundFromEntity(idSonido, 'Drill_Pin_Break', veh, 'DLC_HEIST_FLEECA_SOUNDS', true, 0)
                    ReleaseSoundId(idSonido)
                    Wait(math.random(700, 1400))
                end
                ReleaseScriptAudioBank()
            end)

            local completo = lib.progressBar({
                duration     = Config.Lockpick.duracion,
                label        = '🔓 Forzando la cerradura...',
                useWhileDead = false,
                canCancel    = true,
                disable      = { move = true, car = true, combat = true },
            })

            sonando = false
            ClearPedTasks(ped)

            if completo and DoesEntityExist(veh) then
                TriggerServerEvent('lrp_carlock:forzarCerradura', NetworkGetNetworkIdFromEntity(veh))
            end
        end,
    },
    {
        name        = 'lrp_carlock_trabar',
        icon        = 'fas fa-lock',
        label       = '🔒 Trabar vehículo',
        distance    = 2.0,
        canInteract = function(entity)
            -- 2026-08-02: solo con la llave -- ser el dueño en la base ya
            -- NO alcanza por sí solo (pedido explícito del usuario).
            return misLlaves[placaDe(entity)] == true and GetVehicleDoorLockStatus(entity) ~= 2
        end,
        onSelect    = function(data)
            TriggerServerEvent('lrp_carlock:alternarTraba', NetworkGetNetworkIdFromEntity(data.entity), true)
        end,
    },
    {
        name        = 'lrp_carlock_destrabar',
        icon        = 'fas fa-lock-open',
        label       = '🔓 Destrabar vehículo',
        distance    = 2.0,
        canInteract = function(entity)
            return misLlaves[placaDe(entity)] == true and GetVehicleDoorLockStatus(entity) == 2
        end,
        onSelect    = function(data)
            TriggerServerEvent('lrp_carlock:alternarTraba', NetworkGetNetworkIdFromEntity(data.entity), false)
        end,
    },
})

-- ─────────────────────────────────────────────────────────────
-- /vehiculo (2026-08-02) -- menú tipo "control remoto" del auto: encender,
-- apagar, ver % de motor, capó, puertas, maletero, trabar/destrabar. Mismo
-- criterio de seguridad que todo lo demás -- SOLO abre si tenés la llave.
-- Vehículo objetivo: SOLO el que estás manejando ahora mismo (2026-08-02,
-- corregido -- antes también funcionaba parado afuera con la llave
-- encima, a distancia; el usuario pidió que sea EXCLUSIVO de estar
-- sentado de conductor, como si el control fuera del propio tablero).
-- Requiere la llave igual -- si manejás un auto robado (forzado/
-- puenteado), no da acceso al menú.
-- ─────────────────────────────────────────────────────────────
local function vehiculoObjetivoMenu()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 and DoesEntityExist(veh) and GetPedInVehicleSeat(veh, -1) == ped and misLlaves[placaDe(veh)] then
        return veh
    end
    return nil
end

-- BUG corregido (2026-08-02): recorría siempre 0-3 a lo bruto -- en un auto
-- de 2 puertas (cupé, etc.) las traseras (2 y 3) no existen y nunca
-- "abren", así que el botón se quedaba pegado en "Abrir puertas" para
-- siempre en esos autos. GetNumberOfVehicleDoors devuelve las puertas
-- REALES de este modelo puntual; se limita a 4 igual (5 y 6 son capó/baúl,
-- no cuentan acá).
local function numeroDePuertasLaterales(veh)
    return math.min(GetNumberOfVehicleDoors(veh), 4)
end

local function todasLasPuertasAbiertas(veh)
    local n = numeroDePuertasLaterales(veh)
    if n == 0 then return true end
    for i = 0, n - 1 do
        if not IsVehicleDoorDamaged(veh, i) and GetVehicleDoorAngleRatio(veh, i) < 0.1 then
            return false -- hay al menos una cerrada (sin contar puertas ya rotas)
        end
    end
    return true
end

-- Nombre + índice estándar de GTA para las 4 puertas laterales.
local NOMBRES_PUERTA = {
    [0] = 'Delantera izquierda',
    [1] = 'Delantera derecha',
    [2] = 'Trasera izquierda',
    [3] = 'Trasera derecha',
}

local function abrirMenuVehiculo(mostrarSubmenuPuertas, mostrarSubmenuAsientos)
    local veh = vehiculoObjetivoMenu()
    if not veh then
        return lib.notify({ type = 'error', description = 'Tenés que estar manejando tu vehículo (con la llave) para usar este comando.' })
    end

    local placa      = placaDe(veh)
    local netId      = NetworkGetNetworkIdFromEntity(veh)
    local soyConductor = GetPedInVehicleSeat(veh, -1) == PlayerPedId()
    local motorPct    = math.max(0, math.min(100, math.floor(GetVehicleEngineHealth(veh) / 10)))
    local motorPrendido = GetIsVehicleEngineRunning(veh)
    local capoAbierto  = GetVehicleDoorAngleRatio(veh, 4) > 0.1
    local baulAbierto  = GetVehicleDoorAngleRatio(veh, 5) > 0.1
    local trabado      = GetVehicleDoorLockStatus(veh) == 2

    -- Combustible (2026-08-04) -- natives directos, no depende de
    -- lrp_gasolina (si no está corriendo, igual muestra el nivel real del
    -- vehículo, aunque no se consuma ni se pueda tanquear).
    local tanqueLitros = GetVehicleHandlingFloat(veh, 'CHandlingData', 'fPetrolTankVolume')
    local combustiblePct = tanqueLitros > 0
        and math.max(0, math.min(100, math.floor((GetVehicleFuelLevel(veh) / tanqueLitros) * 100)))
        or 0

    local options = {
        {
            title       = ('⚙️ Motor: %d%%'):format(motorPct),
            description = 'Estado del motor',
            icon        = 'fas fa-gauge-high',
            iconColor   = motorPct <= 30 and '#f87171' or (motorPct <= 60 and '#fbbf24' or '#4ade80'),
            disabled    = true,
        },
        {
            title       = ('⛽ Combustible: %d%%'):format(combustiblePct),
            description = 'Nivel del tanque',
            icon        = 'fas fa-gas-pump',
            iconColor   = combustiblePct <= 15 and '#f87171' or (combustiblePct <= 40 and '#fbbf24' or '#4ade80'),
            disabled    = true,
        },
    }

    -- Refresca el mismo menú con el estado actualizado en vez de cerrarlo
    -- -- pedido explícito del usuario ("que no se cierre cada vez que
    -- presiono un botón"). El Wait chico deja que el native (puerta,
    -- motor) o la ida y vuelta al servidor (trabar/destrabar) terminen de
    -- aplicarse ANTES de releer el estado -- si no, el toggle mostraba
    -- siempre la misma opción ("abrir" nunca pasaba a "cerrar").
    local function refrescar(ms)
        CreateThread(function()
            Wait(ms or 150)
            if DoesEntityExist(veh) then abrirMenuVehiculo() end
        end)
    end

    -- Igual que refrescar(), pero se queda en el submenú de puertas en vez
    -- de volver al principal -- lo usan los 4 botones de puerta individual.
    local function refrescarPuertas(ms)
        CreateThread(function()
            Wait(ms or 150)
            if DoesEntityExist(veh) then abrirMenuVehiculo(true, false) end
        end)
    end

    -- Igual, pero para el submenú de asientos.
    local function refrescarAsientos(ms)
        CreateThread(function()
            Wait(ms or 150)
            if DoesEntityExist(veh) then abrirMenuVehiculo(false, true) end
        end)
    end

    if soyConductor then
        local estado = Entity(veh).state
        local enPuente = estado.forzado and not estado.puenteado
        table.insert(options, {
            title       = motorPrendido and '🔴 Apagar motor' or '🟢 Encender motor',
            description = enPuente and 'Auto sin llave -- hacé el puente primero' or nil,
            icon        = 'fas fa-power-off',
            disabled    = enPuente,
            onSelect    = function()
                if motorPrendido then
                    SetVehicleEngineOn(veh, false, true, false)
                    -- Vuelve a pedir la E para prender de nuevo (mismo
                    -- criterio que el resto del sistema de encendido).
                    vehEsperandoEncendido = veh
                elseif vehEsperandoEncendido == veh then
                    -- Ya estaba en modo "esperando E" -- el propio hilo de
                    -- encendido normal se encarga de apagar/inmovilizar; acá
                    -- solo confirmamos el arranque real. instantly=false
                    -- (2026-08-04) para el sonido real de arranque, mismo
                    -- fix que el resto del sistema de encendido.
                    SetVehicleUndriveable(veh, false)
                    SetVehicleEngineOn(veh, true, false, false)
                    vehEsperandoEncendido = nil
                else
                    SetVehicleEngineOn(veh, true, false, false)
                end
                refrescar()
            end,
        })
    end

    table.insert(options, {
        title       = capoAbierto and '🔧 Cerrar capó' or '🔧 Abrir capó',
        icon        = 'fas fa-car-side',
        onSelect    = function()
            if capoAbierto then SetVehicleDoorShut(veh, 4, false) else SetVehicleDoorOpen(veh, 4, false, false) end
            refrescar()
        end,
    })

    -- Submenú de puertas (2026-08-02): antes era un solo botón que abría/
    -- cerraba las 4 juntas -- ahora una por una (pedido explícito).
    local opcionesPuertas = {}
    for i = 0, numeroDePuertasLaterales(veh) - 1 do
        local abierta = GetVehicleDoorAngleRatio(veh, i) > 0.1
        table.insert(opcionesPuertas, {
            title       = (abierta and '🚪 Cerrar: ' or '🚪 Abrir: ') .. (NOMBRES_PUERTA[i] or ('Puerta %d'):format(i + 1)),
            icon        = 'fas fa-door-open',
            onSelect    = function()
                if abierta then SetVehicleDoorShut(veh, i, false) else SetVehicleDoorOpen(veh, i, false, true) end
                refrescarPuertas()
            end,
        })
    end

    table.insert(options, {
        title       = '🚪 Puertas',
        description = todasLasPuertasAbiertas(veh) and 'Todas abiertas' or 'Elegir puerta',
        icon        = 'fas fa-door-open',
        menu        = 'lrp_carlock_menu_puertas',
        arrow       = true,
    })

    -- Submenú de asientos (2026-08-02): los 4 asientos estándar --
    -- conductor, copiloto, trasero izquierdo, trasero derecho. Solo tiene
    -- sentido si ya estás DENTRO del vehículo (no se teletransporta a
    -- alguien de afuera adentro de un auto ajeno/en movimiento).
    local NOMBRES_ASIENTO = {
        [-1] = '🚗 Conductor',
        [0]  = '🧍 Copiloto',
        [1]  = '💺 Trasero izquierdo',
        [2]  = '💺 Trasero derecho',
    }
    local miPed        = PlayerPedId()
    local estoyDentro   = IsPedInVehicle(miPed, veh, false)
    local opcionesAsientos = {}
    for _, seat in ipairs({ -1, 0, 1, 2 }) do
        local ocupante = GetPedInVehicleSeat(veh, seat)
        local esElMio  = ocupante == miPed
        local libre    = ocupante == 0

        table.insert(opcionesAsientos, {
            title       = NOMBRES_ASIENTO[seat],
            description = esElMio and 'Tu asiento actual' or (libre and 'Libre' or 'Ocupado'),
            icon        = 'fas fa-chair',
            iconColor   = esElMio and '#4ade80' or nil,
            disabled    = esElMio or not libre,
            onSelect    = function()
                TaskWarpPedIntoVehicle(miPed, veh, seat)
                refrescarAsientos()
            end,
        })
    end

    table.insert(options, {
        title       = '💺 Asientos',
        description = estoyDentro and 'Cambiar de asiento' or 'Subite primero al vehículo',
        icon        = 'fas fa-chair',
        disabled    = not estoyDentro,
        menu        = estoyDentro and 'lrp_carlock_menu_asientos' or nil,
        arrow       = estoyDentro,
    })

    table.insert(options, {
        title       = baulAbierto and '📦 Cerrar maletero' or '📦 Abrir maletero',
        icon        = 'fas fa-box',
        onSelect    = function()
            if baulAbierto then SetVehicleDoorShut(veh, 5, false) else SetVehicleDoorOpen(veh, 5, false, false) end
            refrescar()
        end,
    })

    table.insert(options, {
        title       = trabado and '🔓 Destrabar vehículo' or '🔒 Trabar vehículo',
        icon        = trabado and 'fas fa-lock-open' or 'fas fa-lock',
        onSelect    = function()
            -- Mismo evento que el ALT -- misma validación server-side.
            TriggerServerEvent('lrp_carlock:alternarTraba', netId, not trabado)
            refrescar(300) -- más margen: esto hace ida y vuelta al servidor
        end,
    })

    -- Sin puertas reales que mostrar (auto sin puertas modeladas, caso
    -- rarísimo): que el submenú no quede vacío y confuso.
    if #opcionesPuertas == 0 then
        table.insert(opcionesPuertas, { title = 'Este vehículo no tiene puertas laterales.', disabled = true })
    end

    lib.registerContext({
        {
            id      = 'lrp_carlock_menu_vehiculo',
            title   = '🚗 Control del vehículo',
            options = options,
        },
        {
            id      = 'lrp_carlock_menu_puertas',
            title   = '🚪 Puertas',
            menu    = 'lrp_carlock_menu_vehiculo',
            options = opcionesPuertas,
        },
        {
            id      = 'lrp_carlock_menu_asientos',
            title   = '💺 Asientos',
            menu    = 'lrp_carlock_menu_vehiculo',
            options = opcionesAsientos,
        },
    })

    if mostrarSubmenuPuertas then
        lib.showContext('lrp_carlock_menu_puertas')
    elseif mostrarSubmenuAsientos then
        lib.showContext('lrp_carlock_menu_asientos')
    else
        lib.showContext('lrp_carlock_menu_vehiculo')
    end
end

RegisterCommand('vehiculo', function() abrirMenuVehiculo(false, false) end, false)

-- Atajo de teclado (2026-08-04): Z abre Y CIERRA el mismo menú que
-- /vehiculo -- usa RegisterKeyMapping (no un hilo con IsControlJustPressed)
-- porque crea un bind propio sin pisar ningún control nativo de GTA, y de
-- paso el jugador lo puede rebindear solo desde Configuración > Teclado y
-- Mouse > FiveM si la tecla Z le molesta por algo. abrirMenuVehiculo() ya
-- avisa solo si no corresponde (no estás en tu vehículo con la llave), no
-- hace falta duplicar esa validación acá.
--
-- Toggle (2026-08-04, mejora pedida): si el menú (principal o cualquiera de
-- sus 2 submenús) ya está abierto, Z lo cierra en vez de volver a abrirlo --
-- sin esto, apretar Z de nuevo solo refrescaba el mismo menú sin cerrarlo.
local IDS_MENU_VEHICULO = {
    lrp_carlock_menu_vehiculo = true,
    lrp_carlock_menu_puertas  = true,
    lrp_carlock_menu_asientos = true,
}

RegisterCommand('lrp_carlock_atajo_vehiculo', function()
    if IDS_MENU_VEHICULO[lib.getOpenContextMenu()] then
        lib.hideContext()
    else
        abrirMenuVehiculo(false, false)
    end
end, false)
RegisterKeyMapping('lrp_carlock_atajo_vehiculo', 'Abrir/cerrar menú del vehículo', 'keyboard', 'Z')

-- BUG corregido (2026-08-04): el toggle de arriba nunca se disparaba para
-- CERRAR -- mientras el menú de ox_lib tiene el foco (NUI), el juego
-- bloquea los RegisterKeyMapping propios salvo que se le diga
-- explícitamente que los deje pasar (`SetNuiFocusKeepInput`), y
-- `lib.showContext` internamente lo resetea a "no dejar pasar" CADA VEZ que
-- se abre o se navega a un submenú (Puertas/Asientos también llaman
-- showContext por su cuenta, vía el callback NUI 'openContext' de ox_lib).
-- Fix: mientras cualquiera de nuestros 3 ids esté abierto, este hilo
-- reafirma `SetNuiFocusKeepInput(true)` todo el tiempo (no alcanza con
-- ponerlo una sola vez al abrir) -- native directo, no `lib.setNuiFocus`,
-- para no tocar el estado del cursor/foco que ya maneja ox_lib solo.
CreateThread(function()
    while true do
        if IDS_MENU_VEHICULO[lib.getOpenContextMenu()] then
            SetNuiFocusKeepInput(true)
            Wait(0)
        else
            Wait(250)
        end
    end
end)
