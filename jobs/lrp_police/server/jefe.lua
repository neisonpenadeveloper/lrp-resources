-- ─────────────────────────────────────────────────────────────
-- Panel de administración del Jefe de Policía (grado 12 únicamente):
-- contratar civiles cercanos, ver todos los policías (conectados o no),
-- subir/bajar rango, expulsar.
-- ─────────────────────────────────────────────────────────────

-- Devuelve el player si es válido para usar el panel, o nil + un motivo
-- claro de por qué no (en vez de un genérico "no tenés permisos").
local function esJefe(source)
    local player = Ox.GetPlayer(source)
    if not player then return nil, 'Jugador inválido.' end
    if (player.getGroup('police') or 0) ~= 12 then
        return nil, 'Solo el Jefe de Policía puede usar este panel.'
    end
    if not exports['lrp_police']:estaEnServicio(source) then
        return nil, 'Tenés que estar en servicio para usar este panel.'
    end
    return player
end

-- Cambia el grado de un charId en la tabla character_groups sin pasar por
-- ox_core (necesario para personajes DESCONECTADOS, que no tienen un
-- OxPlayer vivo sobre el que llamar setGroup). grado = 0 expulsa (borra
-- la fila) -- mismo criterio que ya usa /setjob en main.lua.
local function setGrupoPolicialOffline(charId, grado)
    if grado <= 0 then
        MySQL.query('DELETE FROM character_groups WHERE charId = ? AND name = ?', { charId, 'police' })
    else
        MySQL.query(
            'INSERT INTO character_groups (charId, name, grade) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE grade = ?',
            { charId, 'police', grado, grado }
        )
    end
end

-- Aplica el cambio de grado tanto si el personaje está conectado (usa la
-- API real de ox_core, que sincroniza el objeto en memoria del propio
-- jugador) como si no (escribe directo en la base de datos).
local function aplicarGrado(charId, grado)
    local targetSrc = ObtenerSourcePorCharId(charId)
    if targetSrc then
        local target = Ox.GetPlayer(targetSrc)
        if target then
            target.setGroup('police', grado)
            return
        end
    end
    setGrupoPolicialOffline(charId, grado)
end

-- El cliente consulta esto ANTES de abrir siquiera el panel principal
-- (Contratar/Ver policías) -- si no, alguien fuera de servicio o que no
-- sea el Jefe podía ver igual el menú principal, aunque cada opción de
-- adentro ya estaba bloqueada por separado.
lib.callback.register('lrp_police:puedeAbrirPanelJefe', function(source)
    local jefe, motivo = esJefe(source)
    return jefe ~= nil, motivo
end)

-- ─────────────────────────────────────────────────────────────
-- Contratar: solo civiles conectados y físicamente cerca del Jefe ahora
-- mismo -- el radio se valida acá, server-side, con las coordenadas
-- reales de ambos peds (no confía en lo que diga el cliente).
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_police:obtenerCercanosParaContratar', function(source)
    local jefe, motivo = esJefe(source)
    if not jefe then return nil, motivo end

    local jefePed    = GetPlayerPed(source)
    local jefeCoords = GetEntityCoords(jefePed)

    local candidatos = {}
    for _, targetSrc in ipairs(GetPlayers()) do
        targetSrc = tonumber(targetSrc)
        if targetSrc and targetSrc ~= source then
            local target = Ox.GetPlayer(targetSrc)
            if target and (target.getGroup('police') or 0) <= 0 then
                local targetCoords = GetEntityCoords(GetPlayerPed(targetSrc))
                if #(jefeCoords - targetCoords) <= Config.RadioContratar then
                    table.insert(candidatos, { charId = target.charId, targetId = targetSrc })
                end
            end
        end
    end

    if #candidatos == 0 then return {} end

    local charIds       = {}
    local marcadores     = {}
    for i, c in ipairs(candidatos) do
        charIds[i]   = c.charId
        marcadores[i] = '?'
    end

    local nombres = MySQL.query.await(
        ('SELECT charId, firstname, lastname FROM characters WHERE charId IN (%s)'):format(table.concat(marcadores, ',')),
        charIds
    ) or {}

    local nombrePorCharId = {}
    for _, n in ipairs(nombres) do
        nombrePorCharId[n.charId] = n.firstname .. ' ' .. n.lastname
    end

    local resultado = {}
    for _, c in ipairs(candidatos) do
        table.insert(resultado, {
            targetId = c.targetId,
            charId   = c.charId,
            nombre   = nombrePorCharId[c.charId] or 'Desconocido',
        })
    end

    return resultado
end)

-- Callback (no evento fire-and-forget): el cliente necesita saber si salió
-- bien para volver a abrir el panel actualizado en el mismo momento, sin
-- que se sienta como que el menú "se cerró".
lib.callback.register('lrp_police:contratar', function(source, targetId)
    local src  = source
    local jefe, motivo = esJefe(src)
    if not jefe then return { ok = false, mensaje = motivo } end

    targetId = tonumber(targetId)
    if not targetId then return { ok = false, mensaje = 'Jugador inválido.' } end

    local target = Ox.GetPlayer(targetId)
    if not target then
        return { ok = false, mensaje = 'Ese jugador ya no está conectado.' }
    end
    if (target.getGroup('police') or 0) > 0 then
        return { ok = false, mensaje = 'Ese jugador ya es policía.' }
    end

    -- Re-valida la distancia acá también -- el panel se pudo haber abierto
    -- hace rato y el candidato pudo haberse ido lejos mientras tanto.
    local jefeCoords    = GetEntityCoords(GetPlayerPed(src))
    local targetCoords  = GetEntityCoords(GetPlayerPed(targetId))
    if #(jefeCoords - targetCoords) > Config.RadioContratar then
        return { ok = false, mensaje = 'Ese jugador ya no está cerca tuyo.' }
    end

    target.setGroup('police', 1) -- 1 = Cadete

    -- target.name siempre es nil en el objeto OxPlayer -- hay que consultar
    -- el nombre a la base de datos para el mensaje de confirmación.
    local personaje = MySQL.query.await(
        'SELECT firstname, lastname FROM characters WHERE charId = ?', { target.charId }
    )
    local nombre = (personaje and personaje[1])
        and (personaje[1].firstname .. ' ' .. personaje[1].lastname)
        or 'el jugador'

    lib.notify(targetId, { type = 'success', description = 'Fuiste contratado como Cadete en el Departamento de Policía.' })

    return { ok = true, mensaje = ('Contrataste a %s como Cadete.'):format(nombre) }
end)

-- ─────────────────────────────────────────────────────────────
-- Ver todos los policías (conectados o no) -- excluye al propio Jefe que
-- abrió el panel para evitar que se autoexpulse/degrade por error.
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_police:obtenerPoliciasParaAdmin', function(source)
    local jefe, motivo = esJefe(source)
    if not jefe then return nil, motivo end

    local filas = MySQL.query.await(
        [[SELECT c.charId, c.firstname, c.lastname, g.grade
          FROM character_groups g
          JOIN characters c ON c.charId = g.charId
          WHERE g.name = 'police' AND g.grade > 0 AND c.charId != ?
          ORDER BY g.grade DESC, c.firstname ASC]],
        { jefe.charId }
    ) or {}

    local resultado = {}
    for _, f in ipairs(filas) do
        table.insert(resultado, {
            charId    = f.charId,
            nombre    = f.firstname .. ' ' .. f.lastname,
            grado     = f.grade,
            conectado = ObtenerSourcePorCharId(f.charId) ~= nil,
        })
    end

    return resultado
end)

-- accion: 'subir' | 'bajar' | 'expulsar'. Devuelve el resultado (en vez de
-- ser un evento fire-and-forget) para que el cliente pueda re-pintar la
-- ficha con el grado nuevo en el momento, sin que el panel "se cierre".
lib.callback.register('lrp_police:accionJefe', function(source, charId, accion)
    local src  = source
    local jefe, motivo = esJefe(src)
    if not jefe then return { ok = false, mensaje = motivo } end

    charId = tonumber(charId)
    if not charId or charId == jefe.charId then return { ok = false, mensaje = 'Acción inválida.' } end

    local fila = MySQL.query.await(
        [[SELECT g.grade, c.firstname, c.lastname FROM character_groups g
          JOIN characters c ON c.charId = g.charId
          WHERE g.charId = ? AND g.name = 'police' AND g.grade > 0]],
        { charId }
    )
    if not fila or not fila[1] then
        return { ok = false, mensaje = 'Ese personaje ya no es policía.', expulsado = true }
    end

    local actual = fila[1].grade
    local nombre = fila[1].firstname .. ' ' .. fila[1].lastname
    local nuevo

    if accion == 'subir' then
        nuevo = math.min(12, actual + 1)
    elseif accion == 'bajar' then
        nuevo = math.max(1, actual - 1)
    elseif accion == 'expulsar' then
        nuevo = 0
    else
        return { ok = false, mensaje = 'Acción inválida.' }
    end

    if nuevo == actual then
        return { ok = false, mensaje = ('%s ya está en el grado máximo/mínimo.'):format(nombre) }
    end

    aplicarGrado(charId, nuevo)

    -- Si estaba de turno, sacarlo a la fuerza (expulsado) o sincronizar el
    -- grado cacheado (ascenso/descenso) -- sin esto, un policía echado
    -- mientras estaba de turno seguía cobrando sueldo, usando el buscador
    -- F7, mandando gente a prisión, etc. hasta que se desconectara solo.
    local targetSrcParaTurno = ObtenerSourcePorCharId(charId)
    if targetSrcParaTurno then
        if nuevo <= 0 then
            exports['lrp_police']:forzarSalidaServicio(targetSrcParaTurno)
        else
            exports['lrp_police']:actualizarGradoEnServicio(targetSrcParaTurno, nuevo)
        end
    end

    local msg = nuevo == 0
        and ('Expulsaste a %s de la policía.'):format(nombre)
        or  ('%s ahora es %s.'):format(nombre, Config.Grados[nuevo] or 'Desconocido')

    local targetSrc = ObtenerSourcePorCharId(charId)
    if targetSrc then
        local aviso = nuevo == 0
            and 'Fuiste expulsado del Departamento de Policía.'
            or  ('Tu rango cambió a %s.'):format(Config.Grados[nuevo] or 'Desconocido')
        lib.notify(targetSrc, { type = nuevo == 0 and 'error' or 'success', description = aviso })
    end

    return { ok = true, mensaje = msg, nuevoGrado = nuevo, expulsado = nuevo == 0 }
end)
