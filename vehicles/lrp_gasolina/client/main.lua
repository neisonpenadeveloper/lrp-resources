-- ─────────────────────────────────────────────────────────────
-- Consumo de combustible (2026-08-03) -- el NIVEL de combustible sí usa los
-- natives reales del juego (GetVehicleFuelLevel/SetVehicleFuelLevel,
-- GetVehicleHandlingFloat para la capacidad real del tanque), pero el
-- CONSUMO se calcula a mano acá abajo (`consumirCombustible`) en vez de
-- activar el sistema nativo por RPM de FiveM (SetFuelConsumptionState) --
-- esa fórmula por RPM es una caja negra difícil de calibrar a un ritmo
-- concreto en minutos reales sin muchísimas pruebas en vivo. Calculándolo
-- nosotros mismos por velocidad, el ritmo de consumo queda 100% predecible
-- y ajustable (ver Config.ConsumoInactivo/ConsumoPorVelocidad en
-- shared/config.lua). Por eso el estado nativo se deja APAGADO a propósito
-- (es el default de FiveM) -- si se prendiera además, el auto perdería
-- combustible por DOS sistemas a la vez, sin control real del ritmo final.
-- ─────────────────────────────────────────────────────────────

-- Tanque de respaldo (litros) para autos con 'fPetrolTankVolume' en 0 o
-- irrealmente chico en su handling.meta -- pasa con varios addons de los
-- packs exclusivos del VPS (nb_cars/dl_cars/RmodCustomsLegacyPack, nunca
-- probados en local con este sistema): sin este resguardo, el consumo se
-- calcula como % de un tanque de 0 litros y el auto prácticamente no gasta
-- nada. 65.0 es el valor default de GTA V vanilla para la mayoría de autos.
local TANQUE_MINIMO_VALIDO = 20.0
local TANQUE_RESPALDO      = 65.0

local function obtenerTanque(veh)
    local tanque = GetVehicleHandlingFloat(veh, 'CHandlingData', 'fPetrolTankVolume')
    if not tanque or tanque < TANQUE_MINIMO_VALIDO then
        return TANQUE_RESPALDO
    end
    return tanque
end

-- Texto dibujado nativo (no lib.showTextUI): esa función no renderiza nada
-- en esta versión de ox_lib (mismo bug ya confirmado en varios recursos del
-- proyecto -- ver lrp_garages/client/main.lua).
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

-- Blips de gasolinera -- sprite 361 (radar_jerry_can), mismo ícono que usa
-- la mayoría de los scripts de combustible de la comunidad FiveM.
CreateThread(function()
    for _, coords in ipairs(Config.Gasolineras) do
        local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
        SetBlipSprite(blip, 361)
        SetBlipColour(blip, 4)
        SetBlipScale(blip, 0.7)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString('Gasolinera')
        EndTextCommandSetBlipName(blip)
    end
end)

-- Resta el combustible correspondiente a este segundo de manejo -- ver
-- shared/config.lua para la explicación del cálculo y los valores.
local function consumirCombustible(veh)
    local velocidadKmh = GetEntitySpeed(veh) * 3.6
    local consumoPorc = Config.ConsumoInactivo + (velocidadKmh / Config.VelocidadReferencia) * Config.ConsumoPorVelocidad
    local tanque = obtenerTanque(veh)
    local litrosARestar = (consumoPorc / 100.0) * tanque
    local actual = GetVehicleFuelLevel(veh)
    SetVehicleFuelLevel(veh, math.max(0.0, actual - litrosARestar))
end

-- Consumo mientras se maneja -- una vez por segundo alcanza (no hace falta
-- Wait(0) acá, esto no depende de ningún control de teclado).
CreateThread(function()
    while true do
        local sleep = 2000
        local ped = PlayerPedId()

        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            if GetPedInVehicleSeat(veh, -1) == ped and DoesVehicleUseFuel(veh) and GetIsVehicleEngineRunning(veh) then
                consumirCombustible(veh)
                sleep = 1000
            end
        end

        Wait(sleep)
    end
end)

-- Autos AMBIENTALES (tráfico de NPCs, 2026-08-04) -- se les fija
-- Config.CombustibleAmbiental% mientras nadie real los maneje, sea que
-- estén parqueados o los maneje un NPC. `IsEntityAMissionEntity` distingue
-- confiablemente "auto scripteado" (comprado, de trabajo, del garaje --
-- SIEMPRE se crean con CreateVehicle) de "auto de tráfico ambiental"
-- (population del propio juego, nunca lo es) -- así este hilo nunca toca
-- combustible ya persistido de un jugador real. En cuanto un JUGADOR real
-- pasa a ser el conductor, este hilo deja de tocar ESE auto (el chequeo de
-- "conductorEsJugadorReal" lo excluye) y el hilo de consumo de arriba toma
-- la posta solo -- por eso siempre arranca a bajar desde exactamente este
-- mismo % fijo, nunca de otro valor.
CreateThread(function()
    while true do
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if DoesEntityExist(veh) and DoesVehicleUseFuel(veh) and not IsEntityAMissionEntity(veh) then
                local conductor = GetPedInVehicleSeat(veh, -1)
                local conductorEsJugadorReal = conductor ~= 0 and IsPedAPlayer(conductor)

                if not conductorEsJugadorReal then
                    local tanque = obtenerTanque(veh)
                    if tanque > 0 then
                        local objetivo = (Config.CombustibleAmbiental / 100.0) * tanque
                        -- Optimización: no llamar el native si ya está cerca
                        -- del objetivo -- con varios jugadores viendo el
                        -- mismo tráfico ambiental a la vez, cada cliente
                        -- corre este mismo hilo por separado; sin este
                        -- chequeo, todos reescriben el mismo valor cada 3s
                        -- sin necesidad (el valor es idempotente, pero el
                        -- native/sync de red no es gratis).
                        if math.abs(GetVehicleFuelLevel(veh) - objetivo) > 0.5 then
                            SetVehicleFuelLevel(veh, objetivo)
                        end
                    end
                end
            end
        end

        Wait(3000)
    end
end)

-- Auto sin combustible: motor forzado apagado CADA FRAME mientras el tanque
-- esté en 0 -- una sola vez no alcanza, el juego puede volver a prenderlo
-- solo un instante después (mismo patrón ya usado en el sistema de llaves de
-- vehículo -- "encendido siempre manual, se insiste cada frame").
CreateThread(function()
    while true do
        local sleep = 1000
        local ped = PlayerPedId()

        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            if GetPedInVehicleSeat(veh, -1) == ped and DoesVehicleUseFuel(veh) and GetVehicleFuelLevel(veh) <= 0.0 then
                sleep = 0
                SetVehicleEngineOn(veh, false, true, true)
                mostrarAviso('Sin combustible -- andá a una gasolinera')
            end
        end

        Wait(sleep)
    end
end)

-- Tapa de combustible (2026-08-04) -- gate puramente lógico, sin animación
-- de puerta real (GTA no tiene un índice de puerta dedicado a "tapa de
-- nafta" para la mayoría de los modelos). Estado 100% LOCAL a este cliente,
-- por vehículo -- no hace falta sincronizarlo con nadie más, solo le importa
-- al propio conductor tanqueando. Se indexa por NetworkId (no por el handle
-- crudo de la entidad): los handles se reciclan entre vehículos distintos,
-- el netId es estable mientras el vehículo exista en la red -- mismo
-- criterio que usa lrp_garages para rastrear vehículos. A PROPÓSITO no pasa
-- por el menú /vehiculo de lrp_carlock (ese exige tener la llave) -- acá
-- alcanza con ser el conductor, sin llave, mismo criterio que el resto de
-- lrp_gasolina.
local tapaAbierta = {}

local function gasolineraCercana(coords)
    for _, g in ipairs(Config.Gasolineras) do
        if #(coords - g) < Config.RadioInteraccion then
            return g
        end
    end
    return nil
end

local cargando = false

-- Barra de progreso dibujada a mano (DrawRect) -- NO se usa lib.progressBar
-- acá a propósito: esa función es para una acción de duración fija con
-- resultado todo-o-nada (éxito/cancelado), y acá hace falta lo contrario --
-- una carga que se puede cortar en cualquier punto y QUEDARSE con lo cargado
-- hasta ese momento (no "cancelar" del todo).
local function dibujarBarraCarga(porcentaje)
    local x, y, w, h = 0.5, 0.82, 0.22, 0.022
    DrawRect(x, y, w, h, 15, 15, 20, 180)
    local wRelleno = w * (porcentaje / 100)
    if wRelleno > 0 then
        DrawRect(x - (w / 2) + (wRelleno / 2), y, wRelleno, h, 240, 200, 105, 230)
    end

    SetTextFont(4)
    SetTextScale(0.32, 0.32)
    SetTextColour(255, 255, 255, 220)
    SetTextOutline()
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString(('⛽ Cargando combustible -- %d%%  |  [E] para detener'):format(math.floor(porcentaje)))
    DrawText(x, y - 0.028)
end

-- Carga en pasos chicos -- el SERVIDOR valida cada paso (que todavía pueda
-- pagar el total acumulado) pero NO cobra nada todavía en cada paso -- el
-- cobro real es UNO SOLO, al terminar (lleno o cancelado con E), vía
-- 'lrp_gasolina:terminarCarga'. Esto evita 2 problemas: (a) que
-- ox_inventory dispare su aviso propio de "plata sacada" una vez por cada
-- paso (antes lo hacía, ~50 veces por tanque lleno), y (b) que la barra
-- dependa del ritmo de red -- acá se dibuja TODOS los frames (Wait(0)), y el
-- pedido de paso al servidor es no-bloqueante (lib.callback normal, no
-- .await) para que nunca trabe el dibujado mientras espera respuesta.
local function empezarCarga(veh, metodo)
    cargando = true

    CreateThread(function()
        local proximoPaso = 0    -- pedir el primer paso ya mismo
        local esperandoPaso = false

        local function terminar(razon, porcentajeFinal)
            cargando = false
            lib.callback('lrp_gasolina:terminarCarga', false, function(totalCobrado)
                totalCobrado = totalCobrado or 0
                if razon == 'lleno' then
                    lib.notify({ type = 'success', description = ('Tanque lleno -- $%d cobrados.'):format(totalCobrado) })
                elseif razon == 'cancelado' then
                    lib.notify({ type = 'inform', description = ('Carga detenida en %d%% -- $%d cobrados.'):format(math.floor(porcentajeFinal), totalCobrado) })
                elseif razon == 'sinPlata' then
                    lib.notify({ type = 'error', description = ('No podés pagar más -- $%d cobrados hasta ahora.'):format(totalCobrado) })
                end
            end)
        end

        while cargando do
            local ped = PlayerPedId()
            local tanque = obtenerTanque(veh)
            local actual = GetVehicleFuelLevel(veh)
            local porcentajeActual = (actual / tanque) * 100

            local seguirValido = DoesEntityExist(veh)
                and GetPedInVehicleSeat(veh, -1) == ped
                and GetEntitySpeed(veh) <= 1.0

            if not seguirValido then
                terminar('cancelado', porcentajeActual)
                break
            end

            if porcentajeActual >= 99.5 then
                SetVehicleFuelLevel(veh, tanque)
                terminar('lleno', 100)
                break
            end

            dibujarBarraCarga(porcentajeActual)

            if IsControlJustReleased(0, 38) then -- E corta acá mismo
                terminar('cancelado', porcentajeActual)
                break
            end

            if not esperandoPaso and GetGameTimer() >= proximoPaso then
                esperandoPaso = true
                lib.callback('lrp_gasolina:cargarPaso', false, function(ok)
                    esperandoPaso = false
                    if not cargando then return end -- ya se cortó mientras esperaba la respuesta

                    if ok then
                        local tanqueAhora = obtenerTanque(veh)
                        local nivelAhora  = GetVehicleFuelLevel(veh)
                        SetVehicleFuelLevel(veh, math.min(tanqueAhora, nivelAhora + (Config.PorcentajePorPaso / 100.0) * tanqueAhora))
                        proximoPaso = GetGameTimer() + Config.IntervaloPasoMs
                    else
                        terminar('sinPlata', (GetVehicleFuelLevel(veh) / tanque) * 100)
                    end
                end, metodo)
            end

            Wait(0)
        end
    end)
end

-- Menú de pago -- elegir método arranca la carga de una, no hace una compra
-- de golpe (ver empezarCarga arriba).
local function abrirMenuCarga(veh)
    lib.registerContext({
        id = 'lrp_gasolina_menu',
        title = ('⛽ Cargar combustible -- $%d cada %d%%'):format(Config.PrecioPorPaso, Config.PorcentajePorPaso),
        options = {
            {
                title = '💵 Pagar en efectivo',
                onSelect = function() empezarCarga(veh, 'efectivo') end,
            },
            {
                title = '🏦 Pagar con banco',
                onSelect = function() empezarCarga(veh, 'banco') end,
            },
        },
    })
    lib.showContext('lrp_gasolina_menu')
end

CreateThread(function()
    while true do
        local sleep = 1000
        local ped = PlayerPedId()

        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            -- Solo el CONDUCTOR puede tanquear -- un acompañante no ve ni el
            -- aviso ni puede abrir el menú, aunque esté cerca del surtidor.
            if GetPedInVehicleSeat(veh, -1) == ped and DoesVehicleUseFuel(veh) and not cargando then
                local coords = GetEntityCoords(ped)
                local gasolinera = gasolineraCercana(coords)

                if gasolinera then
                    sleep = 0
                    local tanque = obtenerTanque(veh)
                    local actual = GetVehicleFuelLevel(veh)
                    local motorPrendido = GetIsVehicleEngineRunning(veh)
                    local netId = NetworkGetNetworkIdFromEntity(veh)

                    -- El motor prendido cierra la tapa sola (real: no vas a
                    -- dejar la tapa abierta y arrancar) -- se resuelve acá
                    -- mismo, es el único lugar donde el estado importa.
                    if motorPrendido then tapaAbierta[netId] = nil end

                    local detenido = GetEntitySpeed(veh) <= 1.0

                    if actual >= tanque - 0.5 then
                        mostrarAviso('Tanque lleno')
                    elseif not detenido then
                        mostrarAviso('Detené el vehículo para cargar combustible')
                    elseif motorPrendido then
                        -- Ya detenido, falta apagar el motor -- E lo apaga
                        -- acá mismo. A propósito NO pasa por el menú
                        -- /vehiculo de lrp_carlock (exige llave); para
                        -- tanquear alcanza con ser el conductor.
                        mostrarAviso('[E] Apagar el motor para cargar combustible')

                        if IsControlJustReleased(0, 38) then
                            SetVehicleEngineOn(veh, false, true, true)
                        end
                    elseif not tapaAbierta[netId] then
                        mostrarAviso('[E] Abrir tapa de combustible')

                        if IsControlJustReleased(0, 38) then
                            tapaAbierta[netId] = true
                        end
                    else
                        mostrarAviso('[E] Cargar combustible')

                        if IsControlJustReleased(0, 38) then
                            abrirMenuCarga(veh)
                        end
                    end
                end
            end
        end

        Wait(sleep)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Exports para lrp_garages: persistir el nivel de combustible al
-- guardar/sacar el vehículo -- mismo patrón que lrp_vehiculodano
-- (capturarDanoVisual/aplicarDanoVisual), llamados con pcall desde
-- lrp_garages para que un reinicio de este recurso no rompa el guardado.
-- ─────────────────────────────────────────────────────────────
exports('capturarCombustible', function(veh)
    if not veh or not DoesEntityExist(veh) then return nil end
    return GetVehicleFuelLevel(veh)
end)

exports('aplicarCombustible', function(veh, litros)
    if not litros or not veh or not DoesEntityExist(veh) then return end
    SetVehicleFuelLevel(veh, litros + 0.0)
end)
