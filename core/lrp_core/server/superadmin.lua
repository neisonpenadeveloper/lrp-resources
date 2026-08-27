-- ─────────────────────────────────────────────────────────────
-- Súper menú de administración (2026-08-07) -- exclusivo del grupo
-- 'owner' de ox_core (hoy en día, solo el dueño real del server lo
-- tiene, ver migración 007_owner_group.sql). TODAS las acciones de acá
-- validan esOwner de nuevo del lado del servidor -- el menú del cliente
-- es solo la interfaz, nunca la autoridad real.
-- ─────────────────────────────────────────────────────────────

local function esOwner(source)
    if source == 0 then return true end
    local ok, resultado = pcall(function() return exports['lrp_core']:esOwner(source) end)
    return ok and resultado or false
end

local function esStaff(source)
    if source == 0 then return true end
    local ok, resultado = pcall(function() return exports['lrp_core']:esStaff(source) end)
    return ok and resultado or false
end

-- 'owner' ve el panel completo (buscar/gestionar jugadores). 'staff' por
-- ahora solo ve el toggle de la etiqueta -- nil si no tiene ninguno de
-- los dos grupos.
local function miNivel(source)
    if esOwner(source) then return 'owner' end
    if esStaff(source) then return 'staff' end
    return nil
end

local function jugadorConectadoValido(targetId)
    return targetId ~= nil and GetPlayerName(targetId) ~= nil
end

local function denegado(src)
    lib.notify(src, { type = 'error', description = 'No tenés permisos para usar el súper menú.' })
end

local function consultar(sql, params)
    local p = promise.new()
    exports['oxmysql']:query(sql, params, function(result) p:resolve(result) end)
    return Citizen.Await(p)
end

local function nombreDePersonaje(charId)
    local filas = consultar('SELECT fullName FROM characters WHERE charId = ?', { charId })
    return filas and filas[1] and filas[1].fullName
end

-- Sesiones activas de inventario (tanto "Abrir inventario" online como
-- "Ver inventario" offline, más abajo) -- [adminSrc] = { modo =
-- 'online'|'offline', charId = n, nombre = 'string', invId = 'string'
-- (targetId si es online, stashId si es offline) }. La usa también el
-- hook de borrado (ver sección "Botón de borrar" más abajo).
local sesionesAdmin = {}

-- ─────────────────────────────────────────────────────────────
-- Nivel del que abre el menú -- decide qué botones arma el cliente
-- ('owner' = panel completo, 'staff' = solo el toggle de etiqueta, nil =
-- ninguno). El cliente NO decide nada por su cuenta: cada acción vuelve
-- a validar esOwner/esStaff server-side de nuevo, esto es solo para
-- armar el menú correcto de entrada.
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_core:sa_miNivel', function(source)
    local nivel = miNivel(source)
    if not nivel then denegado(source) end
    return nivel
end)

-- ─────────────────────────────────────────────────────────────
-- Roster completo (conectados y desconectados) -- se trae UNA vez y el
-- cliente arma un desplegable con búsqueda local (searchable = true,
-- mismo patrón que lrp_police:obtenerRoster en buscador.lua), sin pedir
-- nada al servidor por cada letra tipeada.
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_core:sa_obtenerRoster', function(source)
    if not esOwner(source) then
        denegado(source)
        return nil
    end

    local onlinePorCharId = {}
    for _, playerId in ipairs(GetPlayers()) do
        local id     = tonumber(playerId)
        local player = Ox.GetPlayer(id)
        -- player.charId es nil mientras el jugador todavía está en la
        -- pantalla de selección de personaje (conectado, sin charId
        -- asignado todavía) -- sin este chequeo, indexar la tabla con nil
        -- tiraba "table index is nil" y cortaba TODO el roster antes de
        -- devolver nada (rompía la búsqueda del F10 entero).
        if player and player.charId then onlinePorCharId[player.charId] = id end
    end

    local filas  = consultar('SELECT charId, fullName FROM characters ORDER BY fullName ASC', {})
    local roster = {}
    for _, fila in ipairs(filas or {}) do
        table.insert(roster, {
            charId = fila.charId,
            nombre = fila.fullName,
            id     = onlinePorCharId[fila.charId],
            online = onlinePorCharId[fila.charId] ~= nil,
        })
    end
    return roster
end)

-- ─────────────────────────────────────────────────────────────
-- Congelar / descongelar -- estado guardado server-side para que el
-- menú sepa qué mostrar (Congelar vs Descongelar) sin depender del
-- cliente, y para poder limpiarlo si el jugador se desconecta congelado.
-- Solo tiene sentido con el jugador CONECTADO.
-- ─────────────────────────────────────────────────────────────
local congelados = {}

lib.callback.register('lrp_core:sa_estaCongelado', function(source, targetId)
    if not esOwner(source) then return false end
    return congelados[tonumber(targetId)] or false
end)

RegisterNetEvent('lrp_core:sa_congelar')
AddEventHandler('lrp_core:sa_congelar', function(targetId)
    local src = source
    if not esOwner(src) then return denegado(src) end

    targetId = tonumber(targetId)
    if not jugadorConectadoValido(targetId) then return end

    local nuevoEstado = not congelados[targetId]
    congelados[targetId] = nuevoEstado or nil
    TriggerClientEvent('lrp_core:sa_aplicarCongelado', targetId, nuevoEstado)
    lib.notify(src, {
        type        = 'success',
        description = nuevoEstado and 'Jugador congelado.' or 'Jugador descongelado.',
    })
end)

-- Avisa a todos los 'owner' conectados si alguien se desconecta estando
-- congelado (F8 quit, Alt+F4, cerrar el juego, lo que sea) -- no se
-- puede impedir que se vaya, pero sí enterarse al instante de que pasó
-- (señal típica de alguien evadiendo una revisión).
local function avisarFugaCongelado(nombre)
    for _, playerId in ipairs(GetPlayers()) do
        local id = tonumber(playerId)
        if esOwner(id) then
            lib.notify(id, {
                type        = 'error',
                title       = 'Se desconectó estando congelado',
                description = ('%s se fue del server mientras lo tenías congelado.'):format(nombre),
                duration    = 10000,
            })
        end
    end
end

AddEventHandler('playerDropped', function()
    if congelados[source] then
        avisarFugaCongelado(GetPlayerName(source) or ('Jugador %d'):format(source))
    end
    congelados[source] = nil
end)

-- ─────────────────────────────────────────────────────────────
-- Abrir el inventario de otro jugador -- rediseñado (2026-08-09, pedido
-- explícito del usuario: "el panel de Super admin sea algo super
-- especial... sin necesidad de yo tp o estar cerca"). Versión anterior
-- teletransportaba al admin (ox_inventory exige <1.8m por defecto) y
-- fingía el state bag 'canSteal' -- funcionaba, pero movía físicamente
-- al admin y dependía de un workaround.
-- `exports.ox_inventory:forceOpenInventory` es un export propio de
-- ox_inventory (server.lua) pensado justo para esto: llama a la misma
-- función interna de abrir inventario pero con `ignoreSecurityChecks =
-- true`, que salta TANTO el chequeo de distancia como el de 'canSteal'
-- (ver ox_inventory/server.lua línea ~276: con ignoreSecurityChecks en
-- true ni siquiera calcula las coords del objetivo para comparar). El
-- admin puede estar en cualquier lado del mapa.
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_core:sa_abrirInventario')
AddEventHandler('lrp_core:sa_abrirInventario', function(targetId)
    local src = source
    if not esOwner(src) then return denegado(src) end

    targetId = tonumber(targetId)
    if not jugadorConectadoValido(targetId) then return end

    local ok = exports.ox_inventory:forceOpenInventory(src, 'player', targetId)
    if not ok then
        return lib.notify(src, { type = 'error', description = 'No se pudo abrir el inventario (¿ya lo tiene abierto otra persona?).' })
    end

    local target = Ox.GetPlayer(targetId)
    sesionesAdmin[src] = {
        modo   = 'online',
        charId = target and target.charId,
        nombre = (target and target.charId and nombreDePersonaje(target.charId)) or GetPlayerName(targetId) or ('ID ' .. targetId),
        invId  = tostring(targetId),
    }
end)

-- ─────────────────────────────────────────────────────────────
-- Ver/editar el inventario de un jugador DESCONECTADO (2026-08-09,
-- pedido explícito del usuario). ox_inventory no tiene ningún concepto
-- de "inventario de alguien offline" -- lo guardado es solo un JSON en
-- character_inventory, no existe como inventario "abierto" hasta que la
-- persona reconecta.
--
-- Se resuelve con un STASH TEMPORAL (`Inventory.CreateTemporaryStash`,
-- exportado por ox_inventory) precargado con esos mismos ítems -- es un
-- inventario REAL de ox_inventory (arrastrar/mover/tirar funciona
-- normal), pero al ser `type = 'temp'` ox_inventory NUNCA lo guarda solo
-- (`datastore = true`, ver Inventory.Save) -- el guardado real a
-- character_inventory se hace a mano acá, al cerrarlo.
--
-- Riesgo cuidado (pedido explícito del usuario): si el jugador se
-- reconecta MIENTRAS el admin tiene el stash temporal abierto, su sesión
-- real ya recargó su inventario fresco de la base -- guardar la copia
-- vieja del admin encima lo pisaría (perdería lo que ya esté cambiando
-- en vivo). Por eso se chequea "¿está conectado ahora?" tanto al ABRIR
-- (si ya está online, se lo manda a usar 'Abrir inventario' normal) como
-- al CERRAR (si se conectó en el medio, NO se guarda nada).
--
-- Efecto colateral a tener en cuenta: si el personaje tenía guardado
-- algún ítem que ya no existe en el catálogo actual de ox_inventory (por
-- ejemplo, un arma que se sacó del server), ese ítem se descarta
-- silenciosamente al pasar por este panel (no se puede mostrar algo que
-- no existe) -- una limpieza que puede ser deseable, pero no es obvia.
-- ─────────────────────────────────────────────────────────────
local function sourceDeCharId(charId)
    for _, playerId in ipairs(GetPlayers()) do
        local id     = tonumber(playerId)
        local player = Ox.GetPlayer(id)
        if player and player.charId == charId then return id end
    end
    return nil
end

RegisterNetEvent('lrp_core:sa_verInventarioOffline')
AddEventHandler('lrp_core:sa_verInventarioOffline', function(charId)
    local src = source
    if not esOwner(src) then return denegado(src) end

    charId = tonumber(charId)
    if not charId then return end

    if sourceDeCharId(charId) then
        return lib.notify(src, { type = 'error', description = 'Ese jugador está conectado -- usá "Abrir inventario" en vez de esto.' })
    end

    local filas = consultar(
        'SELECT c.fullName AS fullName, ci.inventory AS inventory FROM characters c LEFT JOIN character_inventory ci ON ci.charId = c.charId WHERE c.charId = ?',
        { charId }
    )
    local fila = filas and filas[1]
    if not fila then
        return lib.notify(src, { type = 'error', description = 'Personaje no encontrado.' })
    end

    local itemsGuardados = {}
    if fila.inventory then
        local ok, decoded = pcall(json.decode, fila.inventory)
        if ok and type(decoded) == 'table' then itemsGuardados = decoded end
    end

    -- CreateTemporaryStash espera tuplas {nombre, cantidad, metadata} --
    -- no el formato {name=, count=, slot=} que se guarda en la base.
    local itemsParaStash = {}
    for _, it in ipairs(itemsGuardados) do
        table.insert(itemsParaStash, { it.name, it.count, it.metadata })
    end

    local nombre  = fila.fullName or ('charId ' .. charId)
    local stashId = exports.ox_inventory:CreateTemporaryStash({
        label     = 'Inventario offline -- ' .. nombre,
        slots     = 200,
        maxWeight = 100000000,
        owner     = false,
        items     = itemsParaStash,
    })

    if not stashId then
        return lib.notify(src, { type = 'error', description = 'No se pudo crear el inventario temporal.' })
    end

    sesionesAdmin[src] = { modo = 'offline', charId = charId, nombre = nombre, invId = tostring(stashId) }
    exports.ox_inventory:forceOpenInventory(src, 'stash', stashId)
end)

-- Guarda (si hace falta) y limpia una sesión de inventario -- la dispara
-- tanto el cierre normal del inventario (evento de ox_inventory) como la
-- desconexión del propio admin (para no dejar la sesión colgada en
-- memoria si se va sin cerrar bien el panel). Para 'online' no hace
-- falta guardar nada a mano -- ox_inventory ya persiste solo los
-- inventarios de jugadores reales.
local function cerrarSesionAdmin(adminSrc)
    local sesion = sesionesAdmin[adminSrc]
    if not sesion then return end
    sesionesAdmin[adminSrc] = nil

    if sesion.modo ~= 'offline' then return end

    if sourceDeCharId(sesion.charId) then
        if GetPlayerName(adminSrc) then
            lib.notify(adminSrc, {
                type        = 'error',
                description = 'El jugador se conectó mientras tanto -- los cambios NO se guardaron para no perder su inventario actual.',
                duration    = 10000,
            })
        end
        exports.ox_inventory:RemoveInventory(sesion.invId)
        return
    end

    local items       = exports.ox_inventory:GetInventoryItems(sesion.invId) or {}
    local paraGuardar = {}
    for _, it in pairs(items) do
        table.insert(paraGuardar, {
            name     = it.name,
            count    = it.count,
            slot     = it.slot,
            metadata = next(it.metadata or {}) and it.metadata or nil,
        })
    end

    consultar('UPDATE character_inventory SET inventory = ? WHERE charId = ?', { json.encode(paraGuardar), sesion.charId })
    exports.ox_inventory:RemoveInventory(sesion.invId)

    if GetPlayerName(adminSrc) then
        lib.notify(adminSrc, { type = 'success', description = 'Inventario guardado.' })
    end
end

AddEventHandler('ox_inventory:closeInventory', function()
    cerrarSesionAdmin(source)
end)

AddEventHandler('playerDropped', function()
    cerrarSesionAdmin(source)
end)

-- ─────────────────────────────────────────────────────────────
-- Botón de borrar (2026-08-09, pedido explícito del usuario): arrastrar
-- un ítem fuera del panel (el gesto normal de ox_inventory para "tirarlo
-- al piso") en una de las 2 sesiones de acá arriba NO lo tira al piso --
-- lo BORRA del server directo, y avisa por Discord.
--
-- `exports.ox_inventory:registerHook` es el mecanismo oficial de
-- ox_inventory para engancharse a sus acciones sin tocar sus archivos
-- (ver modules/hooks/server.lua) -- acá se usa el hook 'swapItems', que
-- se dispara ANTES de que el juego cree el "drop" en el piso. Devolver
-- `false` desde acá CANCELA esa creación por completo (el ítem queda
-- intacto en el inventario de origen, sin duplicarse) -- por eso el
-- borrado real se hace a mano con `RemoveItem` ANTES de cancelar.
-- Como este hook se registra UNA sola vez para todo el server, se
-- reconfirma que la inventory de origen sea una de nuestras sesiones
-- activas (`sesionesAdmin`) antes de tocar nada -- para cualquier
-- jugador normal tirando algo al piso, este hook no hace nada (`return`
-- sin togglear nada, la lógica normal de ox_inventory sigue igual).
--
-- IMPORTANTE: `registerHook` NO acepta una función Lua suelta como 2do
-- argumento -- internamente hace `ref.resource = ...` / `ref.hookId =
-- ...` (indexar el `ref` como si fuera una tabla), así que una función
-- común tiraría "attempt to index a function value" y rompería
-- ox_inventory entero al arrancar este recurso. Hay que pasar una TABLA
-- con metamétodo `__call` (patrón de "tabla invocable" de Lua) -- así
-- `ref.resource`/`ref.hookId` sí se pueden asignar, y `pcall(hook,
-- payload)` (adentro de ox_inventory) igual la puede "llamar" gracias al
-- `__call`.
-- ─────────────────────────────────────────────────────────────
local hookBorrado = setmetatable({}, {
    __call = function(_, payload)
        if payload.toType ~= 'drop' then return end

        local invId = tostring(payload.fromInventory)
        local sesion
        for _, s in pairs(sesionesAdmin) do
            if s.invId == invId then
                sesion = s
                break
            end
        end
        if not sesion then return end

        local item = payload.fromSlot
        exports.ox_inventory:RemoveItem(payload.fromInventory, item.name, payload.count, item.metadata, item.slot)

        local adminNombre = GetPlayerName(payload.source) or ('server id %s'):format(payload.source)
        pcall(function()
            exports['lrp_logs']:logAdmin(
                'Ítem borrado (Súper admin)',
                ('**%s** le borró **%dx %s** a **%s**'):format(adminNombre, payload.count, item.label or item.name, sesion.nombre)
            )
        end)

        return false
    end,
})

exports.ox_inventory:registerHook('swapItems', hookBorrado, {})

-- ─────────────────────────────────────────────────────────────
-- Teletransportarse hacia un jugador -- a diferencia del viejo /tp
-- (eliminado el 2026-07-20 por coordenadas corruptas de un input
-- manual), acá las coordenadas SIEMPRE vienen de la posición real y
-- actual de un jugador conectado (pedidas a su propio cliente), nunca
-- de un número tipeado a mano -- no puede haber corrupción de ese tipo.
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_core:sa_tpAJugador')
AddEventHandler('lrp_core:sa_tpAJugador', function(targetId)
    local src = source
    if not esOwner(src) then return denegado(src) end

    targetId = tonumber(targetId)
    if not jugadorConectadoValido(targetId) then return end
    if targetId == src then return end

    local ok, coords = pcall(function() return lib.callback.await('lrp_core:sa_misCoords', targetId) end)
    if not ok or not coords then
        return lib.notify(src, { type = 'error', description = 'No se pudo obtener la posición del jugador.' })
    end

    TriggerClientEvent('lrp_core:sa_aplicarTp', src, coords)
end)

-- ─────────────────────────────────────────────────────────────
-- Rangos reales de un trabajo -- se leen directo de ox_group_grades (la
-- MISMA tabla que ya usan los paneles de Jefe de policía/mecánica), no
-- se duplica ningún nombre a mano acá. Sirve para armar el submenú de
-- "Poner trabajo" con todos los rangos en orden (pedido 2026-08-07).
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_core:sa_gradosDeTrabajo', function(source, trabajo)
    if not esOwner(source) then
        denegado(source)
        return {}
    end

    local grupo = exports['lrp_core']:grupoDeTrabajo(trabajo)
    if not grupo then return {} end

    local filas = consultar('SELECT grade, label FROM ox_group_grades WHERE `group` = ? ORDER BY grade ASC', { grupo })
    local grados = {}
    for _, f in ipairs(filas or {}) do
        table.insert(grados, { grado = f.grade, label = f.label })
    end
    return grados
end)

-- ─────────────────────────────────────────────────────────────
-- Poner trabajo -- si está CONECTADO, reusa asignarTrabajo (misma
-- lógica de /setjob, saca de servicio en el recurso viejo, etc). Si
-- está DESCONECTADO, no hay sesión que actualizar en vivo -- se hace
-- directo en character_groups usando el mismo mapeo de nombres de
-- grupo que ya usa /setjob (exportado desde commands.lua) para no
-- duplicarlo a mano. 'grado' viaja desde el submenú de rangos del
-- cliente -- para "ninguno" (desempleado) no importa, se ignora.
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_core:sa_setjob')
AddEventHandler('lrp_core:sa_setjob', function(targetId, trabajo, grado)
    local src = source
    if not esOwner(src) then return denegado(src) end

    targetId = tonumber(targetId)
    if not jugadorConectadoValido(targetId) then return end

    local ok, msg = exports['lrp_core']:asignarTrabajo(targetId, trabajo, tonumber(grado) or 1)
    lib.notify(src, { type = ok and 'success' or 'error', description = msg })
end)

RegisterNetEvent('lrp_core:sa_setjobOffline')
AddEventHandler('lrp_core:sa_setjobOffline', function(charId, trabajo, grado)
    local src = source
    if not esOwner(src) then return denegado(src) end

    charId = tonumber(charId)
    if not charId then return end

    local grupos = exports['lrp_core']:todosLosGruposDeTrabajo()
    local placeholders = {}
    local params        = { charId }
    for _, g in ipairs(grupos) do
        table.insert(placeholders, '?')
        table.insert(params, g)
    end

    consultar(
        ('DELETE FROM character_groups WHERE charId = ? AND name IN (%s)'):format(table.concat(placeholders, ', ')),
        params
    )

    local nuevoGrupo = exports['lrp_core']:grupoDeTrabajo(trabajo)
    if nuevoGrupo then
        consultar('INSERT INTO character_groups (charId, name, grade, isActive) VALUES (?, ?, ?, 1)', { charId, nuevoGrupo, tonumber(grado) or 1 })
    end

    lib.notify(src, { type = 'success', description = 'Trabajo actualizado (jugador desconectado -- se aplica al reconectar).' })
end)

-- ─────────────────────────────────────────────────────────────
-- Etiqueta -- toggle sobre uno mismo, replicado por state bag (todos
-- los clientes la leen solos, sin pedir nada al servidor por jugador).
-- El VALOR guardado es el nivel ('owner'/'staff') en vez de true/false
-- -- así el cliente sabe con qué texto/color dibujarla sin tener que
-- preguntarle nada al servidor (ver client/superadmin.lua, ETIQUETAS).
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_core:sa_toggleEstadoAdmin')
AddEventHandler('lrp_core:sa_toggleEstadoAdmin', function()
    local src   = source
    local nivel = miNivel(src)
    if not nivel then return denegado(src) end

    local activo    = Player(src).state.estadoStaff and true or false
    local nuevoValor = not activo and nivel or false
    Player(src).state:set('estadoStaff', nuevoValor, true)
    lib.notify(src, {
        type        = 'success',
        description = nuevoValor and 'Ahora se muestra tu etiqueta sobre tu personaje.' or 'Etiqueta ocultada.',
    })
end)

-- ─────────────────────────────────────────────────────────────
-- Expulsar
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_core:sa_expulsar')
AddEventHandler('lrp_core:sa_expulsar', function(targetId, motivo)
    local src = source
    if not esOwner(src) then return denegado(src) end

    targetId = tonumber(targetId)
    if not jugadorConectadoValido(targetId) then return end

    DropPlayer(tostring(targetId), ('Fuiste expulsado del servidor.\nMotivo: %s'):format(motivo and motivo ~= '' and motivo or 'Sin motivo especificado'))
end)

-- ─────────────────────────────────────────────────────────────
-- Banear por tiempo -- SIN HUECOS, pedido explícito: si banean a
-- alguien, no puede volver a entrar de NINGUNA forma (ni con personaje
-- nuevo, ni con otra cuenta de Rockstar). 'license'/'license2' solos NO
-- alcanzan -- alguien con un hack podría tener/comprar otra cuenta
-- Rockstar y reconectar con la MISMA PC/Discord/Steam. Por eso se
-- guardan TODOS los identificadores disponibles al banear (migración
-- 015: license, license2, steam, discord, fivem, xbl, live, ip) y
-- 'playerConnecting' de acá abajo rechaza si CUALQUIERA de los
-- identificadores del que se está conectando coincide con CUALQUIERA
-- de los guardados en un baneo vigente.
-- ─────────────────────────────────────────────────────────────
local IDENTIFICADORES = { 'license2', 'license', 'steam', 'discord', 'fivem', 'xbl', 'live' }

-- 'endpoint' de FiveM viene como "ip:puerto" (o varias ip:puerto
-- separadas por espacio en conexiones con múltiples rutas) -- se toma
-- solo la primera IP, sin puerto.
local function ipDe(source)
    local endpoint = GetPlayerEndpoint(source)
    if not endpoint then return nil end
    return endpoint:match('^[^:%s]+')
end

local function identificadoresDe(targetId)
    local datos = { ip = ipDe(targetId) }
    for _, tipo in ipairs(IDENTIFICADORES) do
        datos[tipo] = GetPlayerIdentifierByType(targetId, tipo)
    end
    return datos
end

local function insertarBaneo(datos, nombre, motivo, minutos, adminCharId)
    local p = promise.new()
    exports['oxmysql']:insert(
        [[INSERT INTO lrp_baneos
          (license, license2, steam, discord, fivem, xbl, live, ip, player_name, reason, banned_by, expires_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL ? MINUTE))]],
        {
            datos.license, datos.license2, datos.steam, datos.discord, datos.fivem, datos.xbl, datos.live, datos.ip,
            nombre, motivo, adminCharId, minutos,
        },
        function(id) p:resolve(id) end
    )
    Citizen.Await(p)
end

RegisterNetEvent('lrp_core:sa_banear')
AddEventHandler('lrp_core:sa_banear', function(targetId, minutos, motivo)
    local src = source
    if not esOwner(src) then return denegado(src) end

    targetId = tonumber(targetId)
    minutos  = tonumber(minutos)
    if not jugadorConectadoValido(targetId) or not minutos or minutos <= 0 then
        return lib.notify(src, { type = 'error', description = 'Datos de baneo inválidos.' })
    end

    local datos = identificadoresDe(targetId)
    if not datos.license2 and not datos.license then
        return lib.notify(src, { type = 'error', description = 'No se pudo identificar al jugador.' })
    end

    local admin       = Ox.GetPlayer(src)
    local nombre       = GetPlayerName(targetId)
    local motivoFinal  = (motivo and motivo ~= '') and motivo or 'Sin motivo especificado'

    insertarBaneo(datos, nombre, motivoFinal, minutos, admin and admin.charId or nil)

    DropPlayer(tostring(targetId), ('Fuiste baneado por %d minuto(s).\nMotivo: %s'):format(minutos, motivoFinal))
    lib.notify(src, { type = 'success', description = ('Baneaste a %s por %d minuto(s).'):format(nombre, minutos) })
end)

-- Desconectado: solo se puede recuperar lo que ox_core ya guardó la
-- ÚLTIMA vez que esa cuenta se conectó (tabla 'users' -- license2,
-- steam, fivem, discord; no guarda 'license' legado, xbl/live, ni ip
-- ahí). Menos identificadores que el baneo en caliente, pero sigue
-- cubriendo Discord/Steam/Cfx.re, las 3 formas más difíciles de evadir.
RegisterNetEvent('lrp_core:sa_banearOffline')
AddEventHandler('lrp_core:sa_banearOffline', function(charId, minutos, motivo)
    local src = source
    if not esOwner(src) then return denegado(src) end

    charId  = tonumber(charId)
    minutos = tonumber(minutos)
    if not charId or not minutos or minutos <= 0 then
        return lib.notify(src, { type = 'error', description = 'Datos de baneo inválidos.' })
    end

    local fila = consultar(
        [[SELECT c.fullName AS nombre, u.license2, u.steam, u.fivem, u.discord
          FROM characters c JOIN users u ON u.userId = c.userId WHERE c.charId = ?]],
        { charId }
    )
    local datos = fila and fila[1]
    if not datos or (not datos.license2 and not datos.steam and not datos.fivem and not datos.discord) then
        return lib.notify(src, { type = 'error', description = 'No se pudo identificar la cuenta de ese personaje.' })
    end

    local admin       = Ox.GetPlayer(src)
    local motivoFinal = (motivo and motivo ~= '') and motivo or 'Sin motivo especificado'

    insertarBaneo(
        { license2 = datos.license2, steam = datos.steam, fivem = datos.fivem, discord = datos.discord },
        datos.nombre, motivoFinal, minutos, admin and admin.charId or nil
    )
    lib.notify(src, { type = 'success', description = ('Baneaste a %s por %d minuto(s) (desconectado).'):format(datos.nombre, minutos) })
end)

-- Formatea el tiempo restante en español para el mensaje de rechazo.
local function formatearRestante(minutosTotales)
    if minutosTotales < 60 then
        return ('%d minuto(s)'):format(minutosTotales)
    end
    local horas   = math.floor(minutosTotales / 60)
    local minutos = minutosTotales % 60
    if minutos == 0 then
        return ('%d hora(s)'):format(horas)
    end
    return ('%d hora(s) y %d minuto(s)'):format(horas, minutos)
end

-- Rechaza ANTES de que exista personaje/sesión alguna -- 'playerConnecting'
-- es lo primero que corre al intentar entrar, mucho antes de la
-- selección/creación de personaje. Chequea los 7 identificadores + IP
-- del que se está conectando contra los 8 guardados en cada baneo
-- vigente -- CUALQUIER coincidencia en CUALQUIER columna rechaza.
AddEventHandler('playerConnecting', function(_, _, deferrals)
    local src = source
    deferrals.defer()
    Wait(0)

    local datos = identificadoresDe(src)

    local resultado = consultar(
        [[SELECT reason, TIMESTAMPDIFF(MINUTE, NOW(), expires_at) AS minutosRestantes
          FROM lrp_baneos
          WHERE expires_at > NOW() AND (
              license2 = ? OR license = ? OR steam = ? OR discord = ? OR
              fivem = ? OR xbl = ? OR live = ? OR (ip IS NOT NULL AND ip = ?)
          )
          ORDER BY expires_at DESC LIMIT 1]],
        { datos.license2, datos.license, datos.steam, datos.discord, datos.fivem, datos.xbl, datos.live, datos.ip }
    )
    local baneo = resultado and resultado[1]

    if baneo then
        deferrals.done(('Estás baneado. Tiempo restante: %s.\nMotivo: %s')
            :format(formatearRestante(baneo.minutosRestantes), baneo.reason))
        return
    end

    deferrals.done()
end)
