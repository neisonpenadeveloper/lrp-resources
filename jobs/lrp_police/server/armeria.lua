-- ─────────────────────────────────────────────────────────────
-- Armería de policía (2026-07-22) -- usa la TIENDA nativa de ox_inventory
-- (misma grilla que el inventario F2, arrastrar/soltar) en vez de un menú
-- de lista propio. Precio $0 en todo (gratis), sin 'count' (sin límite de
-- stock, a diferencia de la armería de banda -- ver
-- lrp_gangs/server/armeria.lua), sin 'license' (a propósito, sin chequear
-- licencia de armas -- es el equipo oficial del cuerpo).
--
-- El 'groups' de la tienda (más abajo) solo bloquea a quien ni siquiera es
-- policía -- NO sabe si está en SERVICIO ahora mismo (eso es un estado en
-- memoria de main.lua, no un grupo persistente de ox_core). Por eso el
-- chequeo real de servicio se hace ACÁ, con el export ya existente
-- 'estaEnServicio', ANTES de dejar que el cliente abra la tienda.
-- ─────────────────────────────────────────────────────────────
local inventarioArmeria = {}
for _, def in ipairs(Config.ArmeriaItems) do
    local item = { name = def.item, price = 0 }

    -- Mismo criterio que la tienda policial de ejemplo que trae ox_inventory
    -- de fábrica: marcar las armas de fuego como "registradas" con serial
    -- 'POL' (entra en el sistema de evidencia ya existente). No aplica a
    -- linterna/bastón, no son armas de fuego.
    if def.item ~= 'WEAPON_NIGHTSTICK' and def.item ~= 'WEAPON_FLASHLIGHT' and def.item:find('^WEAPON_') then
        item.metadata = { registered = true, serial = 'POL' }
    end

    table.insert(inventarioArmeria, item)
end

exports.ox_inventory:RegisterShop('lrp_police_armeria', {
    name      = 'Armería MRPD',
    inventory = inventarioArmeria,
    groups    = 'police',
})

lib.callback.register('lrp_police:puedeUsarArmeria', function(source)
    return exports.lrp_police:estaEnServicio(source)
end)
