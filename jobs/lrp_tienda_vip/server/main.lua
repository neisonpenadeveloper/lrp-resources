-- ─────────────────────────────────────────────────────────────
-- Tiendas VIP (2026-08-07) -- propiedad asignada por admin (perk de
-- donación real, ver /asignartiendavip), el dueño reabastece manejando
-- una furgoneta hasta el punto de abastecimiento, y cualquier cliente
-- compra en el mostrador -- la plata va DIRECTO al banco del dueño.
-- Server-side: SIEMPRE valida distancia, dueño real, stock y plata --
-- nunca confía en lo que mande el cliente.
-- ─────────────────────────────────────────────────────────────

-- Estado[tienda.id] = { character_id = X o nil, productos = { [producto] =
-- { stock, precio_venta, cajas_pendientes } } } -- copia en memoria de las
-- tablas lrp_tiendas_vip / lrp_tiendas_vip_stock, cargada al iniciar y
-- mantenida en sync con cada UPDATE.
local Estado = {}

-- Caja que cada jugador tiene en las manos ahora mismo (server-autoritativo
-- -- nunca se confía en el cliente para saber si "está cargando algo").
-- cajaEnMano[source] = { tiendaId = X, producto = 'burger' }
local cajaEnMano = {}

local function tiendaPorId(id)
    for _, t in ipairs(Config.Tiendas) do
        if t.id == id then return t end
    end
    return nil
end

local function cercaDe(source, punto)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end
    local pos = GetEntityCoords(ped)
    return #(pos - vector3(punto.x, punto.y, punto.z)) < (Config.RadioInteraccion + 2.0)
end

-- Mismo patrón de cobro que lrp_dealership/lrp_gasolina -- nunca confiar en
-- el monto que calcule el cliente, siempre se recalcula acá.
local function cobrar(source, player, monto, metodo)
    if metodo == 'efectivo' then
        local plata = exports.ox_inventory:GetItemCount(source, 'money')
        if plata < monto then return false, 'No tenés suficiente efectivo.' end
        exports.ox_inventory:RemoveItem(source, 'money', monto)
        return true
    elseif metodo == 'banco' then
        local saldo = MySQL.scalar.await(
            'SELECT balance FROM accounts WHERE owner = ? AND isDefault = 1', { player.charId }
        ) or 0
        if saldo < monto then return false, 'No tenés suficiente saldo en el banco.' end
        MySQL.update.await(
            'UPDATE accounts SET balance = balance - ? WHERE owner = ? AND isDefault = 1 AND balance >= ?',
            { monto, player.charId, monto }
        )
        pcall(function() exports['minimal-hud']:actualizarDinero(source, player.charId) end)
        return true
    end
    return false, 'Método de pago inválido.'
end

CreateThread(function()
    for _, tienda in ipairs(Config.Tiendas) do
        local fila = MySQL.single.await('SELECT character_id FROM lrp_tiendas_vip WHERE id = ?', { tienda.id })
        local productos = {}
        local filasStock = MySQL.query.await(
            'SELECT producto, stock, precio_venta, cajas_pendientes FROM lrp_tiendas_vip_stock WHERE tienda_id = ?',
            { tienda.id }
        )
        for _, fp in ipairs(filasStock or {}) do
            productos[fp.producto] = {
                stock = fp.stock,
                precio_venta = fp.precio_venta,
                cajas_pendientes = fp.cajas_pendientes,
            }
        end
        Estado[tienda.id] = {
            character_id = fila and fila.character_id or nil,
            productos = productos,
        }
    end
end)

AddEventHandler('playerDropped', function()
    -- Si se desconecta cargando una caja, esa unidad queda perdida (ya se
    -- descontó de cajas_pendientes pero nunca llegó a sumarse al stock) --
    -- a propósito así: el jugador pierde algo, nadie gana de más, no hace
    -- falta lógica extra para "devolverla".
    cajaEnMano[source] = nil
end)

lib.callback.register('lrp_tienda_vip:infoTienda', function(source, tiendaId)
    local estado = Estado[tiendaId]
    if not estado then return nil end

    local player = Ox.GetPlayer(source)
    local esDueno = player ~= nil and estado.character_id ~= nil and estado.character_id == player.charId

    return {
        tieneDueno = estado.character_id ~= nil,
        esDueno = esDueno,
        cargando = cajaEnMano[source] ~= nil,
        productos = estado.productos,
    }
end)

lib.callback.register('lrp_tienda_vip:comprarMercancia', function(source, tiendaId, producto, cajas, metodo)
    local tienda = tiendaPorId(tiendaId)
    if not tienda then return false, 'Tienda inválida.' end

    local player = Ox.GetPlayer(source)
    local estado = Estado[tiendaId]
    if not player or not estado or estado.character_id ~= player.charId then
        return false, 'No sos el dueño de esta tienda.'
    end

    local prod = Config.Productos[producto]
    if not prod then return false, 'Producto inválido.' end

    cajas = tonumber(cajas)
    if not cajas or cajas < 1 or cajas > Config.CajasMaxPorViaje then
        return false, ('Podés comprar entre 1 y %d cajas por viaje.'):format(Config.CajasMaxPorViaje)
    end

    if not cercaDe(source, tienda.puntoAbastecimiento) then
        return false, 'Tenés que estar en el punto de abastecimiento.'
    end

    local costo = prod.precioCaja * cajas
    local ok, motivo = cobrar(source, player, costo, metodo)
    if not ok then return false, motivo end

    estado.productos[producto].cajas_pendientes = estado.productos[producto].cajas_pendientes + cajas
    MySQL.update.await(
        'UPDATE lrp_tiendas_vip_stock SET cajas_pendientes = cajas_pendientes + ? WHERE tienda_id = ? AND producto = ?',
        { cajas, tiendaId, producto }
    )

    return true, nil, cajas, prod.label
end)

lib.callback.register('lrp_tienda_vip:descargarCaja', function(source, tiendaId)
    local tienda = tiendaPorId(tiendaId)
    if not tienda then return false, 'Tienda inválida.' end

    local player = Ox.GetPlayer(source)
    local estado = Estado[tiendaId]
    if not player or not estado or estado.character_id ~= player.charId then
        return false, 'No sos el dueño de esta tienda.'
    end

    if not cercaDe(source, tienda.puntoCamioneta) then
        return false, 'Tenés que estar al lado de la camioneta.'
    end

    if cajaEnMano[source] then
        return false, 'Ya estás cargando una caja -- andá a la bodega primero.'
    end

    -- Elige el producto con más cajas pendientes -- normalmente solo hay
    -- uno (un viaje = un solo producto), pero si por algún motivo quedaron
    -- pendientes de 2 productos a la vez, no se traba, agarra el que más
    -- tenga esperando.
    local productoElegido, max = nil, 0
    for prod, datos in pairs(estado.productos) do
        if datos.cajas_pendientes > max then
            productoElegido, max = prod, datos.cajas_pendientes
        end
    end

    if not productoElegido then
        return false, 'No tenés cajas esperando para descargar.'
    end

    estado.productos[productoElegido].cajas_pendientes = estado.productos[productoElegido].cajas_pendientes - 1
    MySQL.update.await(
        'UPDATE lrp_tiendas_vip_stock SET cajas_pendientes = cajas_pendientes - 1 WHERE tienda_id = ? AND producto = ? AND cajas_pendientes > 0',
        { tiendaId, productoElegido }
    )

    cajaEnMano[source] = { tiendaId = tiendaId, producto = productoElegido }

    return true, nil, productoElegido, Config.Productos[productoElegido].label
end)

lib.callback.register('lrp_tienda_vip:surtir', function(source, tiendaId)
    local tienda = tiendaPorId(tiendaId)
    if not tienda then return false, 'Tienda inválida.' end

    local carga = cajaEnMano[source]
    if not carga or carga.tiendaId ~= tiendaId then
        return false, 'No estás cargando ninguna caja.'
    end

    if not cercaDe(source, tienda.puntoBodega) then
        return false, 'Tenés que estar en la bodega.'
    end

    local estado = Estado[tiendaId]
    local producto = carga.producto

    estado.productos[producto].stock = estado.productos[producto].stock + Config.UnidadesPorCaja
    MySQL.update.await(
        'UPDATE lrp_tiendas_vip_stock SET stock = stock + ? WHERE tienda_id = ? AND producto = ?',
        { Config.UnidadesPorCaja, tiendaId, producto }
    )

    cajaEnMano[source] = nil

    return true, nil, producto, Config.Productos[producto].label, estado.productos[producto].stock
end)

-- Traba anti-carrera (2026-08-09, auditoría de seguridad) -- entre el
-- chequeo de stock (`datos.stock < cantidad`) y el descuento real hay un
-- `await` de por medio (el pago por banco, `cobrar` más abajo) donde el
-- código se puede "pausar" -- si 2 compras del MISMO producto en la
-- MISMA tienda llegan casi juntas, las dos podían pasar el chequeo antes
-- de que ninguna descontara todavía, dejando el stock en negativo. Mismo
-- patrón de traba ya usado en lrp_drogas (`procesando[src]`), acá por
-- tienda+producto en vez de por jugador, porque el stock es compartido
-- entre TODOS los compradores, no algo individual de cada uno.
local comprando = {} -- ['tiendaId:producto'] = true mientras hay una compra de ESE producto en curso

lib.callback.register('lrp_tienda_vip:comprarProducto', function(source, tiendaId, producto, cantidad, metodo)
    local tienda = tiendaPorId(tiendaId)
    if not tienda then return false, 'Tienda inválida.' end

    local estado = Estado[tiendaId]
    if not estado or not estado.character_id then
        return false, 'Esta tienda no tiene dueño todavía.'
    end

    local prod = Config.Productos[producto]
    local datos = estado.productos[producto]
    if not prod or not datos then return false, 'Producto inválido.' end

    cantidad = tonumber(cantidad)
    if not cantidad or cantidad < 1 or cantidad > 20 then
        return false, 'Cantidad inválida.'
    end

    if not cercaDe(source, tienda.puntoMostrador) then
        return false, 'Tenés que estar en el mostrador.'
    end

    local llave = tiendaId .. ':' .. producto
    if comprando[llave] then return false, 'Alguien más está comprando esto ahora mismo, esperá un segundo.' end
    comprando[llave] = true

    if datos.stock < cantidad then
        comprando[llave] = nil
        return false, 'No hay suficiente stock.'
    end

    local player = Ox.GetPlayer(source)
    if not player then
        comprando[llave] = nil
        return false, 'Error interno.'
    end

    local total = datos.precio_venta * cantidad
    local ok, motivo = cobrar(source, player, total, metodo)
    if not ok then
        comprando[llave] = nil
        return false, motivo
    end

    datos.stock = datos.stock - cantidad
    MySQL.update.await(
        'UPDATE lrp_tiendas_vip_stock SET stock = stock - ? WHERE tienda_id = ? AND producto = ?',
        { cantidad, tiendaId, producto }
    )

    exports.ox_inventory:AddItem(source, prod.item, cantidad)

    -- La plata va DIRECTO al banco del dueño (decisión explícita del
    -- usuario) -- funciona esté o no conectado en este momento.
    MySQL.update.await(
        'UPDATE accounts SET balance = balance + ? WHERE owner = ? AND isDefault = 1',
        { total, estado.character_id }
    )
    local duenioPlayer = Ox.GetPlayerFromCharId(estado.character_id)
    if duenioPlayer then
        pcall(function() exports['minimal-hud']:actualizarDinero(duenioPlayer.source, estado.character_id) end)
    end

    comprando[llave] = nil
    return true, nil, datos.stock
end)

lib.callback.register('lrp_tienda_vip:ajustarPrecio', function(source, tiendaId, producto, nuevoPrecio)
    local tienda = tiendaPorId(tiendaId)
    if not tienda then return false, 'Tienda inválida.' end

    local player = Ox.GetPlayer(source)
    local estado = Estado[tiendaId]
    if not player or not estado or estado.character_id ~= player.charId then
        return false, 'No sos el dueño de esta tienda.'
    end

    local prod = Config.Productos[producto]
    if not prod then return false, 'Producto inválido.' end

    nuevoPrecio = tonumber(nuevoPrecio)
    if not nuevoPrecio or nuevoPrecio < prod.precioVentaMin or nuevoPrecio > prod.precioVentaMax then
        return false, ('El precio tiene que estar entre $%d y $%d.'):format(prod.precioVentaMin, prod.precioVentaMax)
    end

    estado.productos[producto].precio_venta = nuevoPrecio
    MySQL.update.await(
        'UPDATE lrp_tiendas_vip_stock SET precio_venta = ? WHERE tienda_id = ? AND producto = ?',
        { nuevoPrecio, tiendaId, producto }
    )

    return true
end)

-- /asignartiendavip [id_jugador] [tiendaId=1] -- solo admins. NO usa
-- lib.addCommand por el mismo motivo que /darvehiculo (ver lrp_garages):
-- su tipo de parámetro 'playerId' crashea en esta versión de ox_lib.
RegisterCommand('asignartiendavip', function(source, args)
    if source == 0 then return end

    local admin = Ox.GetPlayer(source)
    if not admin or (admin.getGroup('admin') or 0) <= 0 then
        return TriggerClientEvent('ox_lib:notify', source, {
            type = 'error', description = 'No tenés permisos para usar este comando.'
        })
    end

    local targetId = tonumber(args[1])
    local tiendaId = tonumber(args[2]) or 1
    if not targetId then
        return TriggerClientEvent('ox_lib:notify', source, {
            type = 'error', description = 'Uso: /asignartiendavip [id] [tiendaId=1]'
        })
    end

    local target = Ox.GetPlayer(targetId)
    if not target then
        return TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = 'Jugador no encontrado.' })
    end

    local estado = Estado[tiendaId]
    if not estado then
        return TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = 'Esa tienda no existe.' })
    end

    estado.character_id = target.charId
    MySQL.update.await('UPDATE lrp_tiendas_vip SET character_id = ? WHERE id = ?', { target.charId, tiendaId })

    TriggerClientEvent('ox_lib:notify', source, {
        type = 'success', description = ('Tienda %d asignada al jugador %d.'):format(tiendaId, targetId)
    })
    TriggerClientEvent('ox_lib:notify', targetId, {
        type = 'success', description = 'Ahora sos dueño de una tienda VIP.'
    })
end, false) -- false: el chequeo lo hace getGroup('admin') arriba, no el motor via ACE

-- /quitartiendavip [tiendaId=1] -- solo admins, para pruebas o reasignar.
RegisterCommand('quitartiendavip', function(source, args)
    if source == 0 then return end

    local admin = Ox.GetPlayer(source)
    if not admin or (admin.getGroup('admin') or 0) <= 0 then
        return TriggerClientEvent('ox_lib:notify', source, {
            type = 'error', description = 'No tenés permisos para usar este comando.'
        })
    end

    local tiendaId = tonumber(args[1]) or 1
    local estado = Estado[tiendaId]
    if not estado then
        return TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = 'Esa tienda no existe.' })
    end

    estado.character_id = nil
    MySQL.update.await('UPDATE lrp_tiendas_vip SET character_id = NULL WHERE id = ?', { tiendaId })

    TriggerClientEvent('ox_lib:notify', source, {
        type = 'success', description = ('Tienda %d ahora no tiene dueño.'):format(tiendaId)
    })
end, false) -- false: el chequeo lo hace getGroup('admin') arriba, no el motor via ACE
