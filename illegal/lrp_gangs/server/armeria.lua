-- ─────────────────────────────────────────────────────────────
-- Armería de la banda -- STOCK FINITO por item (a diferencia de las armas
-- de policía, que se dan/sacan directo sin límite mientras estás en
-- servicio). Cada vez que alguien retira 1, se descuenta del stock
-- compartido hasta llegar a 0 -- ahí nadie más puede sacar hasta que un
-- admin reponga con /darganguarma.
-- ─────────────────────────────────────────────────────────────
MySQL.ready(function()
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS lrp_gang_armory (
            id       INT AUTO_INCREMENT PRIMARY KEY,
            grupo    VARCHAR(20) NOT NULL,
            item     VARCHAR(50) NOT NULL,
            cantidad INT UNSIGNED NOT NULL DEFAULT 0,
            UNIQUE KEY uk_grupo_item (grupo, item)
        )
    ]])
end)

local function estaEnLaArmeria(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local pos = GetEntityCoords(ped)
    local a   = vec3(Config.Armeria.x, Config.Armeria.y, Config.Armeria.z)
    return #(pos - a) < (Config.RadioArmeria + 2.0)
end

-- Lista de items con stock > 0 -- cualquier MIEMBRO puede verla.
lib.callback.register('lrp_gangs:obtenerArmeria', function(source)
    if not esBanda(source) then return nil end
    return MySQL.query.await(
        "SELECT id, item, cantidad FROM lrp_gang_armory WHERE grupo = 'banda' AND cantidad > 0 ORDER BY item ASC"
    ) or {}
end)

RegisterNetEvent('lrp_gangs:sacarArma')
AddEventHandler('lrp_gangs:sacarArma', function(itemId)
    local src = source
    if not esBanda(src) then return end

    if not estaEnLaArmeria(src) then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar en la armería para retirar algo.' })
    end

    local rows = MySQL.query.await("SELECT item FROM lrp_gang_armory WHERE id = ? AND grupo = 'banda'", { itemId })
    if not rows or not rows[1] then return end

    -- UPDATE atómico -- mismo criterio anti-duplicación que el garaje: si
    -- dos miembros lo piden casi al mismo tiempo con 1 solo de stock, el
    -- segundo ya no encuentra cantidad > 0.
    local resultado = MySQL.update.await(
        'UPDATE lrp_gang_armory SET cantidad = cantidad - 1 WHERE id = ? AND cantidad > 0', { itemId }
    )
    if resultado == 0 then
        return lib.notify(src, { type = 'error', description = 'Ya no queda stock de eso.' })
    end

    local agregado = exports.ox_inventory:AddItem(src, rows[1].item, 1)
    if not agregado then
        -- No se pudo dar (ej. inventario lleno) -- revertir el descuento,
        -- que no quede el stock perdido por un error de espacio.
        MySQL.update('UPDATE lrp_gang_armory SET cantidad = cantidad + 1 WHERE id = ?', { itemId })
        return lib.notify(src, { type = 'error', description = 'No tenés espacio en el inventario.' })
    end

    lib.notify(src, { type = 'success', description = ('Retiraste 1x %s de la armería.'):format(rows[1].item) })
end)

-- ─────────────────────────────────────────────────────────────
-- /darganguarma [item] [cantidad] -- admin. Repone/agrega stock. El nombre
-- del item debe coincidir EXACTO con como está registrado en ox_inventory
-- (mayúsculas para armas -- WEAPON_PISTOL, minúsculas con guion para
-- munición -- ammo-9). No se fuerza mayúscula/minúscula automático: cada
-- categoría de item tiene su propia convención en este server.
-- ─────────────────────────────────────────────────────────────
RegisterCommand('darganguarma', function(source, args)
    if source == 0 then return end

    local admin = Ox.GetPlayer(source)
    if not admin or (admin.getGroup('admin') or 0) <= 0 then
        return lib.notify(source, { type = 'error', description = 'No tenés permisos para usar este comando.' })
    end

    local item     = args[1]
    local cantidad = tonumber(args[2]) or 1
    if not item then
        return lib.notify(source, { type = 'error', description = 'Uso: /darganguarma [item] [cantidad]' })
    end

    local itemInfo = exports.ox_inventory:Items(item)
    if not itemInfo then
        return lib.notify(source, { type = 'error', description = ('"%s" no es un item válido de ox_inventory (revisá mayúsculas/minúsculas).'):format(item) })
    end

    MySQL.query(
        'INSERT INTO lrp_gang_armory (grupo, item, cantidad) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE cantidad = cantidad + VALUES(cantidad)',
        { 'banda', item, cantidad }
    )

    lib.notify(source, { type = 'success', description = ('%dx %s agregado a la armería de %s.'):format(cantidad, item, Config.NombreBanda) })
end, false)
