-- ─────────────────────────────────────────────────────────────
-- Panel de búsqueda policial (F7 / "/buscar" en client/buscador.lua):
-- consulta directa a la base de datos, funciona con el jugador conectado
-- o desconectado. Solo para oficiales EN SERVICIO (estaEnServicio, la
-- misma fuente de verdad que usa el menú F5).
-- ─────────────────────────────────────────────────────────────

-- Lista completa de personajes (charId, nombre, apellido) para el
-- desplegable con búsqueda del cliente -- se filtra en pantalla mientras
-- escribís, sin pedirle nada al servidor por cada letra. Devuelve nil si
-- quien pregunta no es oficial en servicio.
lib.callback.register('lrp_police:obtenerRoster', function(source)
    if not exports['lrp_police']:estaEnServicio(source) then return nil end

    return MySQL.query.await(
        'SELECT charId, firstname, lastname FROM characters ORDER BY firstname ASC'
    ) or {}
end)

-- Ficha completa de un personaje por su charId (esté o no conectado).
lib.callback.register('lrp_police:obtenerFichaCompleta', function(source, charId)
    if not exports['lrp_police']:estaEnServicio(source) then return nil end

    charId = tonumber(charId)
    if not charId then return nil end

    local personaje = MySQL.query.await(
        'SELECT charId, firstname, lastname FROM characters WHERE charId = ?', { charId }
    )
    if not personaje or not personaje[1] then return nil end

    -- Trabajo: única fuente hoy es el grupo "police" en character_groups
    -- (ox_core) -- funciona aunque el personaje esté desconectado.
    local grupoPolicia = MySQL.query.await(
        'SELECT grade FROM character_groups WHERE charId = ? AND name = ?',
        { charId, 'police' }
    )
    local esPolicia = grupoPolicia and grupoPolicia[1] and (grupoPolicia[1].grade or 0) > 0
    local trabajo   = esPolicia and 'Policía' or 'Desempleado'

    local cuenta = MySQL.query.await(
        'SELECT balance FROM accounts WHERE owner = ? AND isDefault = 1', { charId }
    )
    local banco = cuenta and cuenta[1] and math.floor(cuenta[1].balance or 0) or 0

    local multas = MySQL.query.await(
        [[SELECT id, description, fine_amount, fine_paid, created_at FROM lrp_police_records
          WHERE character_id = ? AND type = 'fine' ORDER BY created_at DESC]],
        { charId }
    ) or {}

    -- Solo el Jefe de Policía (grado 12) puede eliminar multas -- se calcula
    -- acá sobre quien está PIDIENDO la ficha (el oficial), no sobre el
    -- personaje consultado.
    local solicitante = Ox.GetPlayer(source)
    local esJefe      = solicitante and (solicitante.getGroup('police') or 0) == 12 or false

    local licenciasDB = MySQL.query.await(
        'SELECT type FROM lrp_police_licenses WHERE character_id = ?', { charId }
    ) or {}

    local licSet = {}
    for _, l in ipairs(licenciasDB) do licSet[l.type] = true end

    -- Porte de armas real: la tabla `character_licenses` de ox_core es la
    -- que de verdad usa ox_inventory para dejar comprar armas -- no
    -- `lrp_police_licenses` (una tabla propia sin relación con esa
    -- restricción real). Se lee de ahí para que el panel muestre el estado
    -- verdadero, no uno separado que no significa nada en el juego.
    local licenciaArmaDB = MySQL.query.await(
        'SELECT 1 FROM character_licenses WHERE charId = ? AND name = ?', { charId, 'weapon' }
    )
    local licArma = licenciaArmaDB and licenciaArmaDB[1] ~= nil

    -- Vehículos registrados en lrp_garages (aunque el personaje esté
    -- desconectado y su auto siga afuera en la calle).
    local vehiculos = MySQL.query.await(
        'SELECT model, plate, stored FROM lrp_vehicles WHERE character_id = ? ORDER BY id ASC',
        { charId }
    ) or {}

    -- "Enviar a prisión" solo tiene sentido si está conectado Y esposado
    -- ahora mismo -- se lo informa al cliente para decidir si mostrar esa
    -- opción habilitada.
    local targetSrc = ObtenerSourcePorCharId(charId)
    local conectado = targetSrc ~= nil
    local esposado  = conectado and Player(targetSrc).state.isCuffed == true
    local enCelda   = conectado and estaEnCelda(targetSrc) or false

    return {
        charId        = charId,
        nombre        = personaje[1].firstname .. ' ' .. personaje[1].lastname,
        trabajo       = trabajo,
        banco         = banco,
        multas        = multas,
        licConduccion = licSet['conduccion'] or false,
        licArma       = licArma,
        vehiculos     = vehiculos,
        conectado     = conectado,
        esposado      = esposado,
        enCelda       = enCelda,
        esJefe        = esJefe,
    }
end)
