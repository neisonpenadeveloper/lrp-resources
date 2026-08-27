local MAX_ATUENDOS = 10

-- Crear tabla al iniciar el recurso
MySQL.ready(function()
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS `lrp_outfits` (
            `id`           INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `character_id` INT UNSIGNED NOT NULL,
            `name`         VARCHAR(50)  NOT NULL,
            `appearance`   LONGTEXT     NOT NULL DEFAULT '{}',
            PRIMARY KEY (`id`),
            UNIQUE KEY `unique_outfit` (`character_id`, `name`),
            CONSTRAINT `fk_outfit_char` FOREIGN KEY (`character_id`)
                REFERENCES `characters`(`charId`) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])
end)

-- Obtener lista de atuendos del personaje
lib.callback.register('lrp_wardrobe:getOutfits', function(source)
    local player = Ox.GetPlayer(source)
    if not player then return {} end

    local results = MySQL.query.await(
        'SELECT id, name FROM lrp_outfits WHERE character_id = ? ORDER BY name ASC',
        { player.charId }
    )
    return results or {}
end)

-- Guardar atuendo actual
lib.callback.register('lrp_wardrobe:saveOutfit', function(source, name, appearance)
    local player = Ox.GetPlayer(source)
    if not player then return false, 'Sin personaje activo' end

    -- Sanitizar nombre
    name = tostring(name):sub(1, 30)
    if #name < 1 then return false, 'Nombre inválido' end

    -- Verificar límite de atuendos
    local count = MySQL.scalar.await(
        'SELECT COUNT(*) FROM lrp_outfits WHERE character_id = ?',
        { player.charId }
    )
    if (count or 0) >= MAX_ATUENDOS then
        return false, ('Límite de %d atuendos alcanzado'):format(MAX_ATUENDOS)
    end

    -- INSERT o UPDATE si el nombre ya existe
    MySQL.query.await(
        'INSERT INTO lrp_outfits (character_id, name, appearance) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE appearance = VALUES(appearance)',
        { player.charId, name, json.encode(appearance) }
    )
    return true
end)

-- Cargar apariencia de un atuendo (valida que pertenece al personaje)
lib.callback.register('lrp_wardrobe:loadOutfit', function(source, outfitId)
    local player = Ox.GetPlayer(source)
    if not player then return nil end

    local result = MySQL.single.await(
        'SELECT appearance FROM lrp_outfits WHERE id = ? AND character_id = ?',
        { outfitId, player.charId }
    )
    if not result then return nil end
    return json.decode(result.appearance)
end)

-- Eliminar atuendo (valida que pertenece al personaje)
lib.callback.register('lrp_wardrobe:deleteOutfit', function(source, outfitId)
    local player = Ox.GetPlayer(source)
    if not player then return false end

    local result = MySQL.query.await(
        'DELETE FROM lrp_outfits WHERE id = ? AND character_id = ?',
        { outfitId, player.charId }
    )
    return result and result.affectedRows > 0
end)
