Config = {}

-- Lista de puntos de venta -- mismo patrón que lrp_armas_ilegales, un NPC
-- por cada fila, todos venden el mismo catálogo (Config.NombreShop).
Config.Puntos = {
    vector4(2329.63, 2571.60, 46.68, 89.43), -- confirmado 2026-08-05
}

Config.PedModel = `s_m_y_dealer_01`
Config.RadioInteraccion = 2.5

-- Nombre del shop registrado en resources/[ox]/ox_inventory/data/shops.lua
-- (entrada 'BolsaPlastica').
Config.NombreShop = 'BolsaPlastica'
