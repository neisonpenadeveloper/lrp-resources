-- Salario por trabajo (cada 30 minutos) — ampliar cuando se implemente lrp_economia
local Salarios = {
    civil    = 10,
    police   = 0,   -- pendiente definir en lrp_economia
    mechanic = 800,  -- Config.Salario.monto de lrp_mechanic (pago cada 20 min)
    banda    = 0,   -- sin economía ilegal todavía (pendiente lrp_drugs)
    ems      = 900,  -- Config.Salario.monto de lrp_ems (pago cada 20 min)
}

-- ─────────────────────────────────────────────────────────────
-- Mostrar documentos (2026-08-02) -- un jugador le muestra su DNI,
-- licencia de conducción o permiso de armas al que tiene en frente (caso
-- de uso: el policía se los pide para buscarlo en la base y multar por
-- ID). El que muestra también recibe su propia tarjeta (para validar que
-- se vio), y si targetId == src es una vista previa solo para uno mismo.
-- Validaciones server-side:
--   - tipo de documento whitelisteado
--   - distancia real entre ambos <= 3m (no confiar en el cliente)
--   - cooldown de 5s por jugador POR TIPO de documento -- así puede
--     mostrar los 3 documentos seguidos (salen en pantalla a la vez),
--     pero no spamear el mismo
--   - licencia/armas: se verifica en character_licenses que exista de
--     verdad -- el cliente jamás arma su propio documento
-- ─────────────────────────────────────────────────────────────
local cooldownDocs = {}

AddEventHandler('playerDropped', function()
    cooldownDocs[source] = nil
end)

local DOCS = {
    dni = {
        titulo   = '🪪 Documento de Identidad',
        color    = '#60a5fa',
        licencia = nil, -- no requiere licencia
    },
    licencia = {
        titulo   = '🚗 Licencia de Conducción',
        color    = '#4ade80',
        licencia = 'driver',
        sinDoc   = 'No tenés licencia de conducción.',
    },
    armas = {
        titulo   = '🔫 Permiso de Armas',
        color    = '#fbbf24',
        licencia = 'weapon',
        sinDoc   = 'No tenés permiso de armas.',
    },
}

RegisterNetEvent('lrp_core:mostrarDocumento')
AddEventHandler('lrp_core:mostrarDocumento', function(targetId, tipo)
    local src = source
    if type(targetId) ~= 'number' or type(tipo) ~= 'string' then return end

    local def = DOCS[tipo]
    if not def then return end

    local ahora = GetGameTimer()
    cooldownDocs[src] = cooldownDocs[src] or {}
    if cooldownDocs[src][tipo] and ahora < cooldownDocs[src][tipo] then
        return lib.notify(src, { type = 'error', description = 'Esperá un momento antes de mostrar ese documento de nuevo.' })
    end
    cooldownDocs[src][tipo] = ahora + 5000

    local player = Ox.GetPlayer(src)
    if not player then return end

    local esPreview = targetId == src
    if not esPreview then
        local target = Ox.GetPlayer(targetId)
        if not target then return end

        local pedSrc = GetPlayerPed(src)
        local pedTgt = GetPlayerPed(targetId)
        if pedSrc == 0 or pedTgt == 0 then return end
        -- 3m server-side (el cliente ya filtra a 2.5 -- margen chico por lag)
        if #(GetEntityCoords(pedSrc) - GetEntityCoords(pedTgt)) > 3.0 then return end
    end

    -- Licencia requerida (licencia/armas): verificar en la BD que exista
    if def.licencia then
        local pl = promise.new()
        exports['oxmysql']:query(
            'SELECT 1 FROM character_licenses WHERE charId = ? AND name = ?',
            { player.charId, def.licencia },
            function(result) pl:resolve(result) end
        )
        local tiene = Citizen.Await(pl)
        if not tiene or not tiene[1] then
            return lib.notify(src, { type = 'error', description = def.sinDoc })
        end
    end

    local p = promise.new()
    exports['oxmysql']:query(
        'SELECT firstName, lastName, gender, dateOfBirth, stateId FROM characters WHERE charId = ?',
        { player.charId },
        function(result) p:resolve(result) end
    )
    local resultado = Citizen.Await(p)
    local fila = resultado and resultado[1]
    if not fila then return end

    local generos    = { male = 'Masculino', female = 'Femenino' }
    local nacimiento = fila.dateOfBirth and tostring(fila.dateOfBirth):sub(1, 10) or 'Sin datos'

    local filas = {
        { etiqueta = 'Nombre',  valor = fila.firstName .. ' ' .. fila.lastName },
        { etiqueta = 'ID',      valor = tostring(src) },
        { etiqueta = 'Cédula',  valor = fila.stateId or 'Sin datos' },
    }
    if tipo == 'dni' then
        table.insert(filas, { etiqueta = 'Nacimiento', valor = nacimiento })
        table.insert(filas, { etiqueta = 'Género',     valor = generos[fila.gender] or fila.gender or 'Sin datos' })
    else
        table.insert(filas, { etiqueta = 'Estado', valor = 'VIGENTE' })
    end

    local doc = {
        tipo   = tipo,
        id     = src,
        titulo = def.titulo,
        color  = def.color,
        filas  = filas,
    }

    TriggerClientEvent('lrp_core:verDocumento', targetId, doc)
    if not esPreview then
        -- El que muestra también ve su propia tarjeta, para validar.
        TriggerClientEvent('lrp_core:verDocumento', src, doc)
        lib.notify(src, { type = 'success', description = 'Mostraste tu documento.' })
    end
end)

lib.callback.register('lrp_core:getPerfilInfo', function(source)
    local player = Ox.GetPlayer(source)
    if not player then return nil end

    local p = promise.new()
    exports['oxmysql']:query(
        'SELECT firstname, lastname FROM characters WHERE charId = ?',
        { player.charId },
        function(result) p:resolve(result) end
    )
    local resultado = Citizen.Await(p)

    local nombre = 'Desconocido'
    if resultado and resultado[1] then
        nombre = resultado[1].firstname .. ' ' .. resultado[1].lastname
    end

    local policiasOnline = GlobalState.policiasEnServicio or 0

    local gradoPolicia = player.getGroup('police')
    local esPolicia    = gradoPolicia and gradoPolicia > 0 or false

    local gradoMecanico = player.getGroup('mechanic')
    local esMecanico    = gradoMecanico and gradoMecanico > 0 or false

    local gradoBanda = player.getGroup('banda')
    local esBanda    = gradoBanda and gradoBanda > 0 or false

    local esEms = (player.getGroup('ems') or 0) > 0

    local enServicio = esPolicia and exports['lrp_police']:estaEnServicio(source)
        or esMecanico and exports['lrp_mechanic']:estaEnServicio(source)
        or esEms and exports['lrp_ems']:estaEnServicio(source)
        or false

    local p2 = promise.new()
    exports['oxmysql']:query(
        'SELECT name FROM character_licenses WHERE charId = ?',
        { player.charId },
        function(result) p2:resolve(result) end
    )
    local licenciasDB = Citizen.Await(p2)

    local nombresLicencias = {
        driver = 'Licencia de conducir',
        weapon = 'Porte de armas',
    }

    local licencias = {}
    if licenciasDB then
        for _, row in ipairs(licenciasDB) do
            table.insert(licencias, nombresLicencias[row.name] or row.name)
        end
    end

    local salario = esPolicia and Salarios.police
        or esMecanico and Salarios.mechanic
        or esEms and Salarios.ems
        or esBanda and Salarios.banda
        or Salarios.civil

    -- Multa con el interés por mora ya calculado (mismo cálculo que usa
    -- lrp_police para el cobro real) -- ver exports['lrp_police']:calcularMontoMulta.
    local p3 = promise.new()
    exports['oxmysql']:query(
        [[SELECT description, fine_amount, TIMESTAMPDIFF(HOUR, created_at, NOW()) AS horas
          FROM lrp_police_records WHERE character_id = ? AND type = ? AND fine_paid = 0
          ORDER BY created_at DESC]],
        { player.charId, 'fine' },
        function(result) p3:resolve(result) end
    )
    local multasDB = Citizen.Await(p3) or {}

    local multas = {}
    for _, m in ipairs(multasDB) do
        table.insert(multas, {
            description = m.description,
            monto       = exports['lrp_police']:calcularMontoMulta(m.fine_amount, m.horas),
        })
    end

    return {
        nombre         = nombre,
        trabajo        = esPolicia and 'Policía' or esMecanico and 'Mecánico' or esEms and 'EMS' or esBanda and 'Banda' or 'Civil',
        rango          = esPolicia and (exports['lrp_police']:nombreGrado(gradoPolicia) or 'Desconocido')
            or esBanda and (gradoBanda >= 2 and 'Líder' or 'Miembro')
            or nil,
        esPolicia      = esPolicia,
        esMecanico     = esMecanico,
        esEms          = esEms,
        esBanda        = esBanda,
        enServicio     = enServicio,
        policiasOnline = policiasOnline,
        salario        = salario,
        licencias      = licencias,
        multas         = multas,
    }
end)
