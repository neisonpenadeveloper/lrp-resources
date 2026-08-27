-- Sin "local": server/garaje.lua (mismo recurso, archivo distinto) también
-- las necesita, y los locales de nivel superior no cruzan entre archivos
-- de un mismo recurso en FiveM.
function esBanda(source)
    local player = Ox.GetPlayer(source)
    if not player then return nil end
    return (player.getGroup('banda') or 0) > 0 and player or nil
end

function esLiderBanda(source)
    local player = esBanda(source)
    return player and (player.getGroup('banda') or 0) >= 2 and player or nil
end

exports('estaEnServicio', function() return false end)

-- No hay "servicio"/turno para bandas (la membresía es permanente hasta
-- que te expulsan) -- no-op, existe solo para que /setjob de lrp_core
-- pueda llamarlo genéricamente al sacarte este trabajo sin romper.
exports('forzarSalidaServicio', function() end)

-- Busca el `source` de un charId si está conectado ahora mismo (para poder
-- expulsar tanto a alguien online como offline).
local function sourcePorCharId(charId)
    for _, playerSrc in ipairs(GetPlayers()) do
        local p = Ox.GetPlayer(tonumber(playerSrc))
        if p and p.charId == charId then return tonumber(playerSrc) end
    end
    return nil
end

-- Para el marcador en el piso de la base -- solo el líder lo tiene que ver,
-- así que el cliente pregunta (no se puede confiar en que decida solo).
lib.callback.register('lrp_gangs:soyLider', function(source)
    return esLiderBanda(source) ~= nil
end)

-- ─────────────────────────────────────────────────────────────
-- Menú F7 -- EXCLUSIVO del líder (miembros normales reciben un motivo
-- claro; quien ni siquiera es de la banda recibe nil sin motivo, para que
-- el cliente pueda quedarse callado si vino de F7 -- tecla compartida con
-- otros trabajos).
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_gangs:obtenerMenuLider', function(source)
    if not esLiderBanda(source) then
        if esBanda(source) then
            return nil, 'Solo el líder de la banda puede usar este panel.'
        end
        return nil
    end

    local miembros = MySQL.query.await([[
        SELECT cg.charId, cg.grade, c.firstname, c.lastname
        FROM character_groups cg
        JOIN characters c ON c.charId = cg.charId
        WHERE cg.name = 'banda'
        ORDER BY cg.grade DESC, c.firstname ASC
    ]])

    local cuenta = Ox.GetGroupAccount('banda')
    local saldo  = cuenta and cuenta.balance or 0

    return {
        miembros = miembros or {},
        cupo     = Config.CupoMaximo,
        nombre   = Config.NombreBanda,
        saldo    = saldo,
    }
end)

-- ─────────────────────────────────────────────────────────────
-- Jugadores conectados y cerca del líder, que todavía no son de la banda
-- -- mismo patrón que lrp_police:obtenerCercanosParaContratar (jefe.lua).
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_gangs:obtenerCercanosParaReclutar', function(source)
    local lider = esLiderBanda(source)
    if not lider then return nil, 'Solo el líder de la banda puede reclutar.' end

    local liderPed    = GetPlayerPed(source)
    local liderCoords = GetEntityCoords(liderPed)

    local candidatos = {}
    for _, targetSrc in ipairs(GetPlayers()) do
        targetSrc = tonumber(targetSrc)
        if targetSrc and targetSrc ~= source then
            local target = Ox.GetPlayer(targetSrc)
            if target and (target.getGroup('banda') or 0) <= 0 then
                local targetCoords = GetEntityCoords(GetPlayerPed(targetSrc))
                if #(liderCoords - targetCoords) <= Config.RadioReclutar then
                    table.insert(candidatos, { charId = target.charId, targetId = targetSrc })
                end
            end
        end
    end

    if #candidatos == 0 then return {} end

    local charIds    = {}
    local marcadores = {}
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

-- ─────────────────────────────────────────────────────────────
-- Reclutar -- solo el líder, respeta el cupo máximo, saca cualquier otro
-- trabajo que el reclutado ya tuviera (vía lrp_core:asignarTrabajo).
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_gangs:invitar')
AddEventHandler('lrp_gangs:invitar', function(targetId)
    local src = source
    if not esLiderBanda(src) then
        return lib.notify(src, { type = 'error', description = 'Solo el líder de la banda puede reclutar.' })
    end

    targetId = tonumber(targetId)
    local target = targetId and Ox.GetPlayer(targetId)
    if not target then
        return lib.notify(src, { type = 'error', description = ('Jugador con ID %s no encontrado.'):format(tostring(targetId)) })
    end

    if (target.getGroup('banda') or 0) > 0 then
        return lib.notify(src, { type = 'error', description = 'Ya es parte de la banda.' })
    end

    -- Re-valida la distancia acá también -- el panel se pudo haber abierto
    -- hace rato y el candidato pudo haberse ido lejos mientras tanto.
    local liderCoords  = GetEntityCoords(GetPlayerPed(src))
    local targetCoords = GetEntityCoords(GetPlayerPed(targetId))
    if #(liderCoords - targetCoords) > Config.RadioReclutar then
        return lib.notify(src, { type = 'error', description = 'Ese jugador ya no está cerca tuyo.' })
    end

    local cantidad = MySQL.scalar.await("SELECT COUNT(*) FROM character_groups WHERE name = 'banda'") or 0
    if cantidad >= Config.CupoMaximo then
        return lib.notify(src, { type = 'error', description = ('La banda ya tiene el cupo máximo (%d/%d).'):format(cantidad, Config.CupoMaximo) })
    end

    local ok, msg = exports['lrp_core']:asignarTrabajo(targetId, 'banda', 1)
    if ok then
        lib.notify(src, { type = 'success', description = 'Reclutaste a un nuevo miembro.' })
        lib.notify(targetId, { type = 'success', description = ('Fuiste reclutado en %s.'):format(Config.NombreBanda) })
    else
        lib.notify(src, { type = 'error', description = msg })
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Expulsar -- solo el líder, no puede expulsar a otro líder ni a sí mismo.
-- Funciona con miembros offline (borra la fila directo) igual que online.
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_gangs:expulsar')
AddEventHandler('lrp_gangs:expulsar', function(charId)
    local src   = source
    local lider = esLiderBanda(src)
    if not lider then
        return lib.notify(src, { type = 'error', description = 'Solo el líder de la banda puede expulsar.' })
    end

    if lider.charId == charId then
        return lib.notify(src, { type = 'error', description = 'No podés expulsarte a vos mismo.' })
    end

    local fila = MySQL.query.await("SELECT grade FROM character_groups WHERE charId = ? AND name = 'banda'", { charId })
    if not fila or not fila[1] then
        return lib.notify(src, { type = 'error', description = 'Esa persona no es de la banda.' })
    end
    if fila[1].grade >= 2 then
        return lib.notify(src, { type = 'error', description = 'No podés expulsar a otro líder.' })
    end

    local targetSrc = sourcePorCharId(charId)
    if targetSrc then
        exports['lrp_core']:asignarTrabajo(targetSrc, 'ninguno')
    else
        MySQL.query('DELETE FROM character_groups WHERE charId = ? AND name = ?', { charId, 'banda' })
    end

    lib.notify(src, { type = 'success', description = 'Miembro expulsado de la banda.' })
end)
