Config = {}

-- Lista de puntos de venta -- cada uno spawnea su propio NPC independiente,
-- todos venden el mismo catálogo (Config.NombreShop). Para agregar otro,
-- sumar una fila con las coords reales confirmadas con /coords parado ahí
-- (x, y, z, heading) -- no hace falta tocar nada más de este recurso.
Config.Puntos = {
    vector4(-65.07, -1225.53, 28.81, 214.59), -- confirmado 2026-08-05
}

Config.PedModel = `g_m_y_armgoon_02`
Config.RadioInteraccion = 2.5

-- Nombre del shop registrado en resources/[ox]/ox_inventory/data/shops.lua
-- (entrada 'ArmasIlegales').
Config.NombreShop = 'ArmasIlegales'
