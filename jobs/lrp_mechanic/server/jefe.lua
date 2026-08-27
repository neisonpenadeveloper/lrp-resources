-- ─────────────────────────────────────────────────────────────
-- Panel de administración del Jefe de Mecánica (rango 2 únicamente):
-- contratar civiles cercanos (máximo Config.MaxEmpleados a la vez), ver
-- todos los empleados (conectados o no), expulsar, banco del taller.
-- Mismo patrón que lrp_police/server/jefe.lua.
-- ─────────────────────────────────────────────────────────────

local function money(monto) return exports['lrp_core']:formatearDinero(monto) end

-- Devuelve el player si es válido para usar el panel, o nil + un motivo
-- claro de por qué no (en vez de un genérico "no tenés permisos").
local function esJefe(source)
    local player = Ox.GetPlayer(source)
    if not player then return nil, 'Jugador inválido.' end
    if (player.getGroup('mechanic') or 0) ~= 2 then
        return nil, 'Solo el Jefe de Mecánica puede usar este panel.'
    end
    if not exports['lrp_mechanic']:estaEnServicio(source) then
        return nil, 'Tenés que estar en servicio para usar este panel.'
    end
    return player
end

-- El cliente consulta esto ANTES de abrir siquiera el panel principal.
lib.callback.register('lrp_mechanic:puedeAbrirPanelJefe', function(source)
    local jefe, motivo = esJefe(source)
    return jefe ~= nil, motivo
end)

-- ─────────────────────────────────────────────────────────────
-- Contratar: solo civiles conectados y físicamente cerca del Jefe ahora
-- mismo -- el radio se valida acá, server-side. Respeta el cupo máximo
-- de empleados (Config.MaxEmpleados, no cuenta al Jefe).
-- ─────────────────────────────────────────────────────────────
local function contarEmpleados()
    local fila = MySQL.query.await(
        "SELECT COUNT(*) AS total FROM character_groups WHERE name = 'mechanic' AND grade = 1"
    )
    return fila and fila[1] and fila[1].total or 0
end

lib.callback.register('lrp_mechanic:obtenerCercanosParaContratar', function(source)
    local jefe, motivo = esJefe(source)
    if not jefe then return nil, motivo end

    local jefePed    = GetPlayerPed(source)
    local jefeCoords  = GetEntityCoords(jefePed)

    local candidatos = {}
    for _, targetSrc in ipairs(GetPlayers()) do
        targetSrc = tonumber(targetSrc)
        if targetSrc and targetSrc ~= source then
            local target = Ox.GetPlayer(targetSrc)
            if target and (target.getGroup('mechanic') or 0) <= 0 then
                local targetCoords = GetEntityCoords(GetPlayerPed(targetSrc))
                if #(jefeCoords - targetCoords) <= Config.RadioContratar then
                    table.insert(candidatos, { charId = target.charId, targetId = targetSrc })
                end
            end
        end
    end

    if #candidatos == 0 then return {} end

    local charIds     = {}
    local marcadores  = {}
    for i, c in ipairs(candidatos) do
        charIds[i]    = c.charId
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

lib.callback.register('lrp_mechanic:contratar', function(source, targetId)
    local src = source
    local jefe, motivo = esJefe(src)
    if not jefe then return { ok = false, mensaje = motivo } end

    if contarEmpleados() >= Config.MaxEmpleados then
        return { ok = false, mensaje = ('Ya tenés el máximo de %d empleados.'):format(Config.MaxEmpleados) }
    end

    targetId = tonumber(targetId)
    if not targetId then return { ok = false, mensaje = 'Jugador inválido.' } end

    local target = Ox.GetPlayer(targetId)
    if not target then
        return { ok = false, mensaje = 'Ese jugador ya no está conectado.' }
    end
    if (target.getGroup('mechanic') or 0) > 0 then
        return { ok = false, mensaje = 'Ese jugador ya es mecánico.' }
    end

    -- Re-valida la distancia acá también -- el panel se pudo haber abierto
    -- hace rato y el candidato pudo haberse ido lejos mientras tanto.
    local jefeCoords   = GetEntityCoords(GetPlayerPed(src))
    local targetCoords = GetEntityCoords(GetPlayerPed(targetId))
    if #(jefeCoords - targetCoords) > Config.RadioContratar then
        return { ok = false, mensaje = 'Ese jugador ya no está cerca tuyo.' }
    end

    target.setGroup('mechanic', 1) -- 1 = Mecánico

    local personaje = MySQL.query.await(
        'SELECT firstname, lastname FROM characters WHERE charId = ?', { target.charId }
    )
    local nombre = (personaje and personaje[1])
        and (personaje[1].firstname .. ' ' .. personaje[1].lastname)
        or 'el jugador'

    lib.notify(targetId, { type = 'success', description = 'Fuiste contratado como Mecánico del taller.' })

    return { ok = true, mensaje = ('Contrataste a %s como Mecánico.'):format(nombre) }
end)

-- ─────────────────────────────────────────────────────────────
-- Ver todos los empleados (conectados o no) -- excluye al propio Jefe.
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_mechanic:obtenerEmpleados', function(source)
    local jefe, motivo = esJefe(source)
    if not jefe then return nil, motivo end

    local filas = MySQL.query.await(
        [[SELECT c.charId, c.firstname, c.lastname, g.grade
          FROM character_groups g
          JOIN characters c ON c.charId = g.charId
          WHERE g.name = 'mechanic' AND g.grade > 0 AND c.charId != ?
          ORDER BY g.grade DESC, c.firstname ASC]],
        { jefe.charId }
    ) or {}

    local resultado = {}
    for _, f in ipairs(filas) do
        table.insert(resultado, {
            charId    = f.charId,
            nombre    = f.firstname .. ' ' .. f.lastname,
            grado     = f.grade,
            conectado = sourcePorCharId(f.charId) ~= nil,
        })
    end

    return resultado
end)

-- Solo expulsa (a diferencia de policía, acá no hay subir/bajar rango --
-- únicamente 2 grados, y solo puede haber un Jefe a la vez).
lib.callback.register('lrp_mechanic:expulsarEmpleado', function(source, charId)
    local src = source
    local jefe, motivo = esJefe(src)
    if not jefe then return { ok = false, mensaje = motivo } end

    charId = tonumber(charId)
    if not charId or charId == jefe.charId then return { ok = false, mensaje = 'Acción inválida.' } end

    local fila = MySQL.query.await(
        [[SELECT c.firstname, c.lastname FROM character_groups g
          JOIN characters c ON c.charId = g.charId
          WHERE g.charId = ? AND g.name = 'mechanic' AND g.grade > 0]],
        { charId }
    )
    if not fila or not fila[1] then
        return { ok = false, mensaje = 'Ese personaje ya no es mecánico.', expulsado = true }
    end

    local nombre    = fila[1].firstname .. ' ' .. fila[1].lastname
    local targetSrc = sourcePorCharId(charId)

    if targetSrc then
        local target = Ox.GetPlayer(targetSrc)
        if target then target.setGroup('mechanic', 0) end
        exports['lrp_mechanic']:forzarSalidaServicio(targetSrc)
        lib.notify(targetSrc, { type = 'error', description = 'Fuiste expulsado del taller.' })
    else
        MySQL.query('DELETE FROM character_groups WHERE charId = ? AND name = ?', { charId, 'mechanic' })
    end

    return { ok = true, mensaje = ('Expulsaste a %s del taller.'):format(nombre), expulsado = true }
end)

-- ─────────────────────────────────────────────────────────────
-- Banco del taller -- SOLO el Jefe (rango 2) puede ver el saldo y
-- retirar de la cuenta compartida del grupo 'mechanic'.
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_mechanic:saldoTaller', function(source)
    local jefe = esJefe(source)
    if not jefe then return nil end
    local cuenta = Ox.GetGroupAccount('mechanic')
    return cuenta and cuenta.balance or 0
end)

RegisterNetEvent('lrp_mechanic:retirarTaller')
AddEventHandler('lrp_mechanic:retirarTaller', function(monto)
    local src = source
    local jefe, motivo = esJefe(src)
    if not jefe then
        return lib.notify(src, { type = 'error', description = motivo })
    end

    monto = tonumber(monto)
    if not monto or monto <= 0 then
        return lib.notify(src, { type = 'error', description = 'Monto inválido.' })
    end

    local cuenta = Ox.GetGroupAccount('mechanic')
    if not cuenta or (cuenta.balance or 0) < monto then
        return lib.notify(src, { type = 'error', description = 'No hay suficiente saldo en la cuenta del taller.' })
    end

    cuenta:removeBalance({ amount = monto, message = 'Retiro del Jefe de Mecánica' })

    MySQL.update.await(
        'UPDATE accounts SET balance = balance + ? WHERE owner = ? AND isDefault = 1',
        { monto, jefe.charId }
    )
    exports['minimal-hud']:actualizarDinero(src, jefe.charId)

    lib.notify(src, { type = 'success', description = ('Retiraste $%s de la cuenta del taller.'):format(money(monto)) })
end)
