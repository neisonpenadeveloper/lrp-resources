local function getCharId(source)
    local player = Ox.GetPlayer(source)
    return player and player.charId
end

-- ─── Envía el outfit guardado al cliente cuando conecta ───
RegisterNetEvent('lrp_clothing:solicitarOutfit')
AddEventHandler('lrp_clothing:solicitarOutfit', function()
    local src    = source
    local charId = getCharId(src)
    if not charId then return end

    local result = MySQL.query.await(
        'SELECT components, props FROM lrp_outfits WHERE character_id = ?',
        { charId }
    )

    if result and result[1] then
        TriggerClientEvent('lrp_clothing:aplicarOutfit', src,
            json.decode(result[1].components) or {},
            json.decode(result[1].props)      or {}
        )
    end
end)

-- ─── Guarda un componente/prop individual (cambiado en tienda) ───
RegisterNetEvent('lrp_clothing:guardarComponente')
AddEventHandler('lrp_clothing:guardarComponente', function(comp, drawable, texture, esProp)
    local src    = source
    local charId = getCharId(src)
    if not charId then return end

    local result = MySQL.query.await(
        'SELECT components, props FROM lrp_outfits WHERE character_id = ?',
        { charId }
    )

    local components = {}
    local props      = {}
    if result and result[1] then
        components = json.decode(result[1].components) or {}
        props      = json.decode(result[1].props)      or {}
    end

    if esProp then
        props[tostring(comp)] = { drawable = drawable, texture = texture }
    else
        components[tostring(comp)] = { drawable = drawable, texture = texture }
    end

    MySQL.query.await([[
        INSERT INTO lrp_outfits (character_id, components, props)
        VALUES (?, ?, ?)
        ON DUPLICATE KEY UPDATE components = VALUES(components), props = VALUES(props)
    ]], { charId, json.encode(components), json.encode(props) })
end)
