Config = {}

-- Achicado 2026-08-07 a pedido del usuario -- "del área de un jugador",
-- tiene que estar prácticamente encima del punto, no a varios metros.
Config.RadioInteraccion = 1.2

-- Furgoneta de reparto -- aparece gratis en Config.Tiendas[i].puntoCamioneta,
-- mismo patrón que los vehículos de trabajo de otros jefes (policía/EMS/
-- camionero/pizza/basura).
Config.Vehiculo = 'speedo'

-- Cada caja surte Config.UnidadesPorCaja unidades de UN producto. Por viaje
-- al punto de abastecimiento se puede comprar hasta Config.CajasMaxPorViaje
-- cajas de ese mismo producto (no se pueden mezclar productos en un mismo
-- viaje -- si hace falta reponer 2 productos, son 2 viajes).
Config.UnidadesPorCaja = 20
Config.CajasMaxPorViaje = 3

-- Catálogo de productos -- 'item' es el ítem real de ox_inventory que recibe
-- el cliente al comprar (burger/water ya existen en ox_inventory/data/
-- items.lua, con su propia animación de comer/tomar, no hizo falta crear
-- ítems nuevos). precioVenta{Min,Max}: rango dentro del cual el DUEÑO puede
-- ajustar el precio de reventa (ver lrp_tienda_vip:ajustarPrecio).
Config.Productos = {
    burger = {
        item            = 'burger',
        label           = 'Hamburguesa',
        precioCaja      = 150, -- costo de la caja de 20 al proveedor ($7.50/u)
        precioVentaMin  = 15,
        precioVentaMax  = 25,
    },
    water = {
        item            = 'water',
        label           = 'Agua',
        precioCaja      = 40, -- costo de la caja de 20 al proveedor ($2/u)
        precioVentaMin  = 4,
        precioVentaMax  = 6,
    },
}

-- Lista de tiendas VIP -- mismo patrón que Config.Puntos de lrp_dealership:
-- para agregar otra, sumar una fila con las coords reales confirmadas con
-- /coords y un 'id' nuevo (tiene que existir también una fila en
-- lrp_tiendas_vip de la base de datos con ese mismo id, ver database/
-- migrations/014_tienda_vip.sql).
Config.Tiendas = {
    {
        id = 1,
        nombre = 'Tienda VIP',
        -- Punto donde se compra mercancía (solo el dueño) -- confirmado con
        -- /coords por el usuario, 2026-08-07.
        puntoAbastecimiento = vector4(34.70, -2714.82, 2.14, 3.85),
        -- Mostrador -- donde CUALQUIER cliente compra productos ya
        -- surtidos. Si la tienda no tiene dueño todavía, acá se avisa que
        -- está sin asignar (no hay compra de la propiedad in-game).
        puntoMostrador = vector4(29.41, -1339.67, 29.50, 359.46),
        -- Bodega -- donde el dueño surte las cajas que trajo.
        puntoBodega = vector4(26.55, -1338.99, 29.50, 353.76),
        -- Dónde aparece la furgoneta Y donde se estaciona a descargar --
        -- mismo punto para las 2 cosas, a pedido del usuario.
        puntoCamioneta = vector4(15.87, -1341.04, 29.29, 178.41),
    },
}
