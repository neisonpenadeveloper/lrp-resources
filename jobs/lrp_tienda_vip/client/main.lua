-- ─────────────────────────────────────────────────────────────
-- Tiendas VIP (2026-08-07) -- cliente: zonas de interacción, furgoneta de
-- reparto, caja cargable con animación (mismo patrón que la bolsa de
-- basura de lrp_basura), y los 4 menús (comprar mercancía / descargar /
-- surtir / mostrador). Todo lo que importa de verdad (plata, stock, quién
-- es el dueño) se valida en el server -- acá solo es UI y feedback visual.
-- ─────────────────────────────────────────────────────────────

local RADIO_VISIBLE = 30.0

local camionetaActual = nil
local cajaProp = nil
local cajaProducto = nil -- {producto=, label=} de la caja que se está cargando ahora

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

-- Zona azul chata en el piso -- mismo patrón (y misma lección aprendida)
-- que lrp_dealership: visible desde lejos (RADIO_VISIBLE), el [E] solo
-- responde dentro de Config.RadioInteraccion real.
local function dibujarZona(punto, r, g, b)
    DrawMarker(1, punto.x, punto.y, punto.z - 0.98,
        0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        Config.RadioInteraccion * 2.0, Config.RadioInteraccion * 2.0, 1.0,
        r, g, b, 140, false, false, 2, false, nil, nil, false)
end

-- ───────────── Blips (solo en el mostrador, visible a cualquiera) ─────────
CreateThread(function()
    for _, tienda in ipairs(Config.Tiendas) do
        local p = tienda.puntoMostrador
        local blip = AddBlipForCoord(p.x, p.y, p.z)
        SetBlipSprite(blip, 52)
        SetBlipColour(blip, 2)
        SetBlipScale(blip, 0.9)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(tienda.nombre)
        EndTextCommandSetBlipName(blip)
    end
end)

-- ───────────── Furgoneta ───────────────────────────────────────────────
local function spawnearCamioneta(tienda)
    if camionetaActual and DoesEntityExist(camionetaActual) then
        DeleteEntity(camionetaActual)
        camionetaActual = nil
    end

    local hash = GetHashKey(Config.Vehiculo)
    RequestModel(hash)
    local intentos = 0
    while not HasModelLoaded(hash) and intentos < 100 do
        Wait(100)
        intentos = intentos + 1
    end
    if not HasModelLoaded(hash) then
        return lib.notify({ type = 'error', description = 'La furgoneta no está instalada en el server.' })
    end

    -- Marca el próximo vehículo con este hash como "de trabajo" -- sin
    -- esto lrp_carlock lo traba apenas se baja vacío (mismo aviso que
    -- policía/EMS/camionero/pizza/basura).
    TriggerServerEvent('lrp_carlock:avisarVehiculoTrabajo', hash)

    local p = tienda.puntoCamioneta
    local veh = CreateVehicle(hash, p.x, p.y, p.z, p.w, true, false)
    SetVehicleFuelLevel(veh, GetVehicleHandlingFloat(veh, 'CHandlingData', 'fPetrolTankVolume'))
    SetModelAsNoLongerNeeded(hash)
    SetPedIntoVehicle(PlayerPedId(), veh, -1)

    camionetaActual = veh

    -- GPS al punto de abastecimiento apenas sale la furgoneta (mismo
    -- patrón que lrp_trucker/lrp_pizza) -- así no hay que memorizar coords.
    local pA = tienda.puntoAbastecimiento
    SetNewWaypoint(pA.x, pA.y)
    lib.notify({ type = 'inform', description = 'GPS puesto en el punto de abastecimiento.' })
end

-- ───────────── Caja cargable (mismo patrón que la bolsa de lrp_basura) ──
-- NOTA: offsets del prop/animación son un primer intento sin confirmar en
-- el juego todavía -- puede necesitar ajuste visual después de probarlo.
local function agarrarCaja(producto, label)
    local ped = PlayerPedId()
    local propHash = GetHashKey('prop_cs_cardbox_01')
    RequestModel(propHash)
    local intentos = 0
    while not HasModelLoaded(propHash) and intentos < 100 do
        Wait(10)
        intentos = intentos + 1
    end
    if not HasModelLoaded(propHash) then return end

    local coords = GetEntityCoords(ped)
    cajaProp = CreateObject(propHash, coords.x, coords.y, coords.z, true, true, true)
    AttachEntityToEntity(cajaProp, ped, GetPedBoneIndex(ped, 57005), 0.12, 0.0, 0.05, 25.0, 270.0, 180.0, true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(propHash)

    RequestAnimDict('anim@heists@box_carry@')
    local anims = 0
    while not HasAnimDictLoaded('anim@heists@box_carry@') and anims < 100 do
        Wait(10)
        anims = anims + 1
    end
    -- Flag 49: permite caminar mientras se reproduce la animación (mismo
    -- criterio que el hotwire de lrp_carlock).
    TaskPlayAnim(ped, 'anim@heists@box_carry@', 'idle', 8.0, -1.0, -1, 49, 0, false, false, false)

    cajaProducto = { producto = producto, label = label }
end

local function soltarCaja()
    ClearPedTasks(PlayerPedId())
    if cajaProp and DoesEntityExist(cajaProp) then
        DeleteEntity(cajaProp)
    end
    cajaProp = nil
    cajaProducto = nil
end

local function pedirCompraMercancia(tienda, producto, cajas, metodo)
    lib.callback('lrp_tienda_vip:comprarMercancia', false, function(ok, motivo, cajasCompradas, label)
        if ok then
            lib.notify({
                type = 'success',
                description = ('Compraste %d caja(s) de %s. Volvé a la tienda a entregarla.'):format(cajasCompradas, label)
            })
            -- GPS de vuelta al punto de la furgoneta -- ahí es donde hay
            -- que descargar, no en el mostrador ni la bodega.
            local pC = tienda.puntoCamioneta
            SetNewWaypoint(pC.x, pC.y)
        else
            lib.notify({ type = 'error', description = motivo or 'No se pudo comprar la mercancía.' })
        end
    end, tienda.id, producto, cajas, metodo)
end

local function pedirCompraProducto(tiendaId, producto, cantidad, metodo)
    lib.callback('lrp_tienda_vip:comprarProducto', false, function(ok, motivo)
        if ok then
            lib.notify({ type = 'success', description = 'Compraste ' .. Config.Productos[producto].label .. '.' })
        else
            lib.notify({ type = 'error', description = motivo or 'No se pudo completar la compra.' })
        end
    end, tiendaId, producto, cantidad, metodo)
end

-- ───────────── Menú: punto de abastecimiento (solo dueño) ──────────────
local function abrirMenuAbastecimiento(tienda)
    local opciones = {}
    for id, prod in pairs(Config.Productos) do
        opciones[#opciones + 1] = {
            title = prod.label,
            description = ('$%d la caja de %d unidades'):format(prod.precioCaja, Config.UnidadesPorCaja),
            icon = 'fas fa-box',
            menu = 'lrp_tienda_vip_cajas_' .. id,
        }

        local subopciones = {}
        for cajas = 1, Config.CajasMaxPorViaje do
            subopciones[#subopciones + 1] = {
                title = ('%d caja%s -- $%d'):format(cajas, cajas > 1 and 's' or '', prod.precioCaja * cajas),
                icon = 'fas fa-boxes-stacked',
                onSelect = function()
                    lib.registerContext({
                        id = 'lrp_tienda_vip_pago',
                        title = 'Método de pago',
                        menu = 'lrp_tienda_vip_cajas_' .. id,
                        options = {
                            {
                                title = '💵 Pagar en efectivo',
                                onSelect = function() pedirCompraMercancia(tienda, id, cajas, 'efectivo') end,
                            },
                            {
                                title = '🏦 Pagar con banco',
                                onSelect = function() pedirCompraMercancia(tienda, id, cajas, 'banco') end,
                            },
                        },
                    })
                    lib.showContext('lrp_tienda_vip_pago')
                end,
            }
        end
        lib.registerContext({
            id = 'lrp_tienda_vip_cajas_' .. id,
            title = prod.label,
            menu = 'lrp_tienda_vip_abastecimiento',
            options = subopciones,
        })
    end

    lib.registerContext({
        id = 'lrp_tienda_vip_abastecimiento',
        title = 'Comprar mercancía',
        options = opciones,
    })
    lib.showContext('lrp_tienda_vip_abastecimiento')
end

-- ───────────── Menú: mostrador -- comprar (clientes) ────────────────────
-- Separado del de gestión (ver abajo) a pedido del usuario -- antes
-- quedaban mezclados en la misma lista y confundía qué opción era cuál.
local function registrarMenuComprar(tienda, info, menuPadre)
    local opciones = {}
    for id, prod in pairs(Config.Productos) do
        local datos = info.productos[id]
        local stock = datos and datos.stock or 0
        local precio = datos and datos.precio_venta or prod.precioVentaMin

        opciones[#opciones + 1] = {
            title = prod.label,
            description = ('$%d c/u -- Stock: %d'):format(precio, stock),
            icon = 'fas fa-store',
            disabled = stock <= 0,
            onSelect = function()
                lib.registerContext({
                    id = 'lrp_tienda_vip_comprar_pago',
                    title = 'Método de pago',
                    menu = 'lrp_tienda_vip_comprar',
                    options = {
                        {
                            title = '💵 Pagar en efectivo',
                            onSelect = function() pedirCompraProducto(tienda.id, id, 1, 'efectivo') end,
                        },
                        {
                            title = '🏦 Pagar con banco',
                            onSelect = function() pedirCompraProducto(tienda.id, id, 1, 'banco') end,
                        },
                    },
                })
                lib.showContext('lrp_tienda_vip_comprar_pago')
            end,
        }
    end

    lib.registerContext({
        id = 'lrp_tienda_vip_comprar',
        title = tienda.nombre,
        menu = menuPadre,
        options = opciones,
    })
end

-- ───────────── Menú: mostrador -- gestionar (solo dueño) ────────────────
local function registrarMenuGestionar(tienda, info)
    local opciones = {}
    for id, prod in pairs(Config.Productos) do
        local datos = info.productos[id]
        opciones[#opciones + 1] = {
            title = ('Ajustar precio: %s'):format(prod.label),
            description = ('Actual: $%d -- Stock: %d -- Rango: $%d-$%d'):format(
                datos and datos.precio_venta or 0, datos and datos.stock or 0,
                prod.precioVentaMin, prod.precioVentaMax
            ),
            icon = 'fas fa-tag',
            onSelect = function()
                local input = lib.inputDialog('Nuevo precio de ' .. prod.label, {
                    {
                        type = 'number',
                        label = ('Precio ($%d - $%d)'):format(prod.precioVentaMin, prod.precioVentaMax),
                        min = prod.precioVentaMin,
                        max = prod.precioVentaMax,
                        required = true,
                    },
                })
                if not input then return end
                lib.callback('lrp_tienda_vip:ajustarPrecio', false, function(ok, motivo)
                    if ok then
                        lib.notify({ type = 'success', description = 'Precio actualizado.' })
                    else
                        lib.notify({ type = 'error', description = motivo or 'No se pudo ajustar el precio.' })
                    end
                end, tienda.id, id, input[1])
            end,
        }
    end

    lib.registerContext({
        id = 'lrp_tienda_vip_gestionar',
        title = 'Gestionar ' .. tienda.nombre,
        menu = 'lrp_tienda_vip_mostrador',
        options = opciones,
    })
end

-- ───────────── Menú: mostrador -- ver inventario (solo dueño, solo lectura) ─
local function registrarMenuInventario(tienda, info)
    local opciones = {}
    for id, prod in pairs(Config.Productos) do
        local datos = info.productos[id]
        opciones[#opciones + 1] = {
            title = prod.label,
            description = ('Stock: %d unidades -- Precio actual: $%d -- Cajas en camino: %d'):format(
                datos and datos.stock or 0,
                datos and datos.precio_venta or 0,
                datos and datos.cajas_pendientes or 0
            ),
            icon = 'fas fa-boxes-stacked',
            disabled = true,
        }
    end

    lib.registerContext({
        id = 'lrp_tienda_vip_inventario',
        title = 'Inventario -- ' .. tienda.nombre,
        menu = 'lrp_tienda_vip_mostrador',
        options = opciones,
    })
end

local function abrirMenuMostrador(tienda)
    lib.callback('lrp_tienda_vip:infoTienda', false, function(info)
        if not info then return end

        if not info.tieneDueno then
            lib.registerContext({
                id = 'lrp_tienda_vip_mostrador',
                title = tienda.nombre,
                options = {
                    { title = 'Esta tienda todavía no tiene dueño.', disabled = true },
                },
            })
            lib.showContext('lrp_tienda_vip_mostrador')
            return
        end

        -- Cliente normal (no dueño): va directo a la lista de compra, sin
        -- el paso extra del menú "elegir qué hacer".
        if not info.esDueno then
            registrarMenuComprar(tienda, info, nil)
            lib.showContext('lrp_tienda_vip_comprar')
            return
        end

        -- Dueño: NO ve la opción de comprar como cliente acá (a pedido del
        -- usuario, "no sirve" para el dueño) -- solo gestionar precios y
        -- ver el inventario actual.
        registrarMenuGestionar(tienda, info)
        registrarMenuInventario(tienda, info)

        lib.registerContext({
            id = 'lrp_tienda_vip_mostrador',
            title = tienda.nombre,
            options = {
                { title = '📋 Gestionar tienda', menu = 'lrp_tienda_vip_gestionar' },
                { title = '📦 Ver inventario', menu = 'lrp_tienda_vip_inventario' },
            },
        })
        lib.showContext('lrp_tienda_vip_mostrador')
    end, tienda.id)
end

-- ───────────── Loop principal de interacción ────────────────────────────
local debounceAbastecimiento, debounceCamioneta, debounceBodega, debounceMostrador = 0, 0, 0, 0

CreateThread(function()
    while true do
        local sleep = 1000
        local pedCoords = GetEntityCoords(PlayerPedId())

        for _, tienda in ipairs(Config.Tiendas) do
            -- Abastecimiento
            local pA = tienda.puntoAbastecimiento
            local distA = #(pedCoords - vector3(pA.x, pA.y, pA.z))
            if distA < RADIO_VISIBLE then
                sleep = 0
                dibujarZona(pA, 40, 160, 230)
                if distA < Config.RadioInteraccion and GetGameTimer() > debounceAbastecimiento then
                    mostrarAviso('[E] Comprar mercancía')
                    if IsDisabledControlJustReleased(0, 38) then
                        debounceAbastecimiento = GetGameTimer() + 1000
                        abrirMenuAbastecimiento(tienda)
                    end
                end
            end

            -- Camioneta (spawn o descargar, según si ya existe)
            local pC = tienda.puntoCamioneta
            local distC = #(pedCoords - vector3(pC.x, pC.y, pC.z))
            if distC < RADIO_VISIBLE then
                sleep = 0
                dibujarZona(pC, 230, 160, 40)
                if distC < Config.RadioInteraccion and GetGameTimer() > debounceCamioneta then
                    local hayCamioneta = camionetaActual and DoesEntityExist(camionetaActual)
                    local enVehiculo = IsPedInAnyVehicle(PlayerPedId(), false)
                    if not hayCamioneta then
                        mostrarAviso('[E] Sacar furgoneta')
                        if IsDisabledControlJustReleased(0, 38) then
                            debounceCamioneta = GetGameTimer() + 1000
                            spawnearCamioneta(tienda)
                        end
                    elseif enVehiculo then
                        -- No se puede sacar cajas sentado en la furgoneta --
                        -- hay que bajarse primero (pedido del usuario).
                        mostrarAviso('Bajate de la furgoneta para descargar')
                    elseif not cajaProducto then
                        mostrarAviso('[E] Descargar caja')
                        if IsDisabledControlJustReleased(0, 38) then
                            debounceCamioneta = GetGameTimer() + 1000
                            lib.callback('lrp_tienda_vip:descargarCaja', false, function(ok, motivo, producto, label)
                                if ok then
                                    agarrarCaja(producto, label)
                                    lib.notify({ type = 'success', description = 'Agarraste una caja de ' .. label .. '.' })
                                else
                                    lib.notify({ type = 'error', description = motivo or 'No se pudo descargar.' })
                                end
                            end, tienda.id)
                        end
                    end
                end
            end

            -- Bodega (solo si está cargando una caja)
            local pB = tienda.puntoBodega
            local distB = #(pedCoords - vector3(pB.x, pB.y, pB.z))
            if distB < RADIO_VISIBLE then
                sleep = 0
                dibujarZona(pB, 40, 230, 120)
                if distB < Config.RadioInteraccion and cajaProducto and GetGameTimer() > debounceBodega then
                    mostrarAviso('[E] Surtir ' .. cajaProducto.label)
                    if IsDisabledControlJustReleased(0, 38) then
                        debounceBodega = GetGameTimer() + 1000
                        lib.callback('lrp_tienda_vip:surtir', false, function(ok, motivo, producto, label, stockNuevo)
                            if ok then
                                soltarCaja()
                                lib.notify({
                                    type = 'success',
                                    description = ('Surtiste %s -- stock ahora: %d'):format(label, stockNuevo)
                                })
                            else
                                lib.notify({ type = 'error', description = motivo or 'No se pudo surtir.' })
                            end
                        end, tienda.id)
                    end
                end
            end

            -- Mostrador (clientes + dueño)
            local pM = tienda.puntoMostrador
            local distM = #(pedCoords - vector3(pM.x, pM.y, pM.z))
            if distM < RADIO_VISIBLE then
                sleep = 0
                dibujarZona(pM, 240, 200, 105)
                if distM < Config.RadioInteraccion and GetGameTimer() > debounceMostrador then
                    mostrarAviso('[E] ' .. tienda.nombre)
                    if IsDisabledControlJustReleased(0, 38) then
                        debounceMostrador = GetGameTimer() + 1000
                        abrirMenuMostrador(tienda)
                    end
                end
            end
        end

        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    soltarCaja()
end)
