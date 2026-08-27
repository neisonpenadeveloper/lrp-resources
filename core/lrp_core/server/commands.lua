-- ─────────────────────────────────────────────────────────────
-- Muerte propia: un cadáver debe poder ser requisado por CUALQUIERA, igual
-- que un esposado -- ambos casos usan el mismo state bag `canSteal` que
-- ox_inventory chequea de verdad server-side para dejar abrir el
-- inventario de otro jugador.
--
-- ox_core YA tiene su propio sistema de muerte (client/death.ts, compilado
-- en ox_core/dist/client.js): al morir, revive al jugador de inmediato con
-- 80% de vida + invencible + animación de "tirado en el piso" en loop
-- (sangrado real), y recién cuando se cumple `bleedOutTime` lo teletransporta
-- a un hospital. Emite 'ox:playerDeath' al morir y 'ox:playerRevived' al
-- terminar el sangrado -- son los eventos correctos para engancharse acá
-- (ya existe y ya maneja todo el ciclo real; detectar la muerte a mano con
-- IsEntityDead() falla porque ox_core resucita al ped casi al instante).
-- `canSteal` = esposado O muerto: no pisar en false a secas al revivir/
-- desesposar, o se pisaría el otro caso (ver lrp_police:desEsposarJugador).
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('ox:playerDeath')
AddEventHandler('ox:playerDeath', function()
    Player(source).state:set('canSteal', true, true)
end)

RegisterNetEvent('ox:playerRevived')
AddEventHandler('ox:playerRevived', function()
    local src = source
    Player(src).state:set('canSteal', Player(src).state.isCuffed or false, true)
end)

-- ─────────────────────────────────────────────────────────────
-- El botón "Curar"/"Heal" de txAdmin (panel de jugadores) solo restaura
-- vida -- no saca al jugador del estado de "desangrándose" de ox_core
-- (invencible, animación tirado en loop), que ahora dura 5 minutos. Sin
-- esto, un admin sanando a alguien desde txAdmin lo dejaba con 100% de
-- vida pero igual tirado en el piso hasta que se cumpliera el tiempo solo.
-- txAdmin emite este evento justo para que recursos de ambulancia se
-- enganchen acá (server, no networked) -- ver lrp_core:reanimarAhora en
-- ox_core/dist/client.js (gancho agregado a mano, no viene de fábrica).
-- ─────────────────────────────────────────────────────────────
AddEventHandler('txAdmin:events:playerHealed', function(eventData)
    if not eventData then return end

    if eventData.target == -1 then
        for _, playerId in ipairs(GetPlayers()) do
            TriggerClientEvent('lrp_ems:reanimarAhora', tonumber(playerId))
        end
    elseif eventData.target then
        TriggerClientEvent('lrp_ems:reanimarAhora', eventData.target)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Sincronización de manos arriba entre jugadores
-- ─────────────────────────────────────────────────────────────
local cooldownManos = {}

RegisterNetEvent('lrp_core:toggleManosArriba')
AddEventHandler('lrp_core:toggleManosArriba', function(estado)
    local src   = source
    local ahora = GetGameTimer()

    -- Rate limit: máximo 1 toggle por segundo
    if cooldownManos[src] and ahora - cooldownManos[src] < 1000 then return end
    cooldownManos[src] = ahora

    -- State bag replicado: canInteract de ox_target puede leerlo en el cliente
    Player(src).state:set('isHandsUp', estado, true)

    -- Retransmitir animación a todos los demás jugadores
    TriggerClientEvent('lrp_core:sincronizarManos', -1, src, estado)
end)

AddEventHandler('playerDropped', function()
    local src = source
    cooldownManos[src] = nil
    -- Avisar a todos que el jugador bajó las manos al desconectarse
    TriggerClientEvent('lrp_core:sincronizarManos', -1, src, false)
end)

-- Comandos de administración para testing y gestión del servidor

-- Chequeo de admin unificado (grupo 'admin' de ox_core, tabla
-- character_groups) -- reemplaza IsPlayerAceAllowed en los comandos de
-- abajo. Confirmado que add_ace no funciona en este VPS (las líneas
-- add_ace del server.cfg fallan silenciosamente al arrancar el servidor),
-- así que estos comandos solo andaban para quien estuviera además
-- registrado como admin en el panel de txAdmin -- no para cualquiera con
-- el grupo admin de la base de datos, que es lo que en realidad se
-- pretendía controlar. source == 0 (consola del servidor) siempre pasa,
-- tiene más autoridad que cualquier admin en el juego.
local function esAdmin(source)
    if source == 0 then return true end
    local player = Ox.GetPlayer(source)
    return player ~= nil and (player.getGroup('admin') or 0) > 0
end

-- Grupo 'owner' aparte de 'admin' -- exclusivo del dueño del server, para
-- comandos que ni otros admins deberían poder usar (ej. /setjob).
local function esOwner(source)
    if source == 0 then return true end
    local player = Ox.GetPlayer(source)
    return player ~= nil and (player.getGroup('owner') or 0) > 0
end

-- Grupo 'staff' -- nivel intermedio (migración 016), por ahora solo
-- habilita el toggle de la etiqueta "Equipo Staff" del súper menú.
local function esStaff(source)
    if source == 0 then return true end
    local player = Ox.GetPlayer(source)
    return player ~= nil and (player.getGroup('staff') or 0) > 0
end

-- Exportados para que server/superadmin.lua reuse el MISMO chequeo (evita
-- que los dos archivos definan su propia copia y se desincronicen).
exports('esOwner', esOwner)
exports('esStaff', esStaff)

-- /giveitem [id] [item] [cantidad]
-- OJO: el chequeo de acá es el que de verdad importa -- el ACE
-- 'command.giveitem' del server.cfg (add_ace group.XXX command.giveitem
-- allow) NO alcanza solo, porque este comando tiene su PROPIO chequeo de
-- grupo de ox_core (esAdmin). Por eso se agrega acá el chequeo de ACE
-- como alternativa: así un jugador con un grupo nuevo (ej. group.armero)
-- puede usar el comando SIN ser admin completo de ox_core.
RegisterCommand('giveitem', function(source, args)
    if not (esAdmin(source) or (source ~= 0 and IsPlayerAceAllowed(tostring(source), 'command.giveitem'))) then
        TriggerClientEvent('ox_lib:notify', source, {
            type = 'error',
            description = 'No tienes permisos para usar este comando.'
        })
        return
    end

    local targetId  = tonumber(args[1])
    local itemName  = args[2]
    local cantidad  = tonumber(args[3]) or 1

    if not targetId or not itemName then
        if source == 0 then
            print('[lrp_core] Uso: giveitem [id_jugador] [item] [cantidad]')
        else
            TriggerClientEvent('ox_lib:notify', source, {
                type = 'error',
                description = 'Uso: /giveitem [id] [item] [cantidad]'
            })
        end
        return
    end

    -- Verificar que el jugador objetivo existe
    if not GetPlayerName(targetId) then
        local msg = ('Jugador con ID %s no encontrado.'):format(targetId)
        if source == 0 then print('[lrp_core] ' .. msg) else
            TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = msg })
        end
        return
    end

    -- Dar el item usando ox_inventory
    local exito = exports.ox_inventory:AddItem(targetId, itemName, cantidad)

    if exito then
        local msg = ('Diste %sx %s al jugador %s.'):format(cantidad, itemName, GetPlayerName(targetId))
        if source == 0 then
            print('[lrp_core] ' .. msg)
        else
            TriggerClientEvent('ox_lib:notify', source, { type = 'success', description = msg })
        end
        pcall(function()
            local quien = source == 0 and 'Consola del servidor' or (GetPlayerName(source) or ('ID %d'):format(source))
            exports['lrp_logs']:logAdmin('/giveitem usado', ('%s le dio %sx **%s** a %s (ID %s).')
                :format(quien, cantidad, itemName, GetPlayerName(targetId), targetId))
        end)
    else
        local msg = ('No se pudo dar el item "%s". Verifica que exista en los items de ox_inventory.'):format(itemName)
        if source == 0 then
            print('[lrp_core] ' .. msg)
        else
            TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = msg })
        end
    end
end, false) -- false: el chequeo lo hace esAdmin() arriba, no el motor via ACE

-- ─────────────────────────────────────────────────────────────
-- /setjob [id] [trabajo] [rango] — comando ÚNICO para asignar cualquier
-- trabajo. Reemplaza al /setjob propio de lrp_police y al /setmecanico de
-- lrp_mechanic: antes cada uno manejaba su propio grupo por separado, así
-- que un jugador podía terminar siendo policía Y mecánico a la vez sin que
-- nadie se diera cuenta (pasó en pruebas 2026-07-18). Antes de asignar el
-- nuevo trabajo, saca cualquier OTRO trabajo distinto que ya tenga (y le
-- avisa a ese recurso que lo saque de servicio si estaba). Agregar un
-- trabajo nuevo (taxi, ems, etc.) = una fila más acá, nada más.
-- ─────────────────────────────────────────────────────────────
local TRABAJOS = {
    policia  = { grupo = 'police',   maxGrado = 12, recurso = 'lrp_police' },
    mecanico = { grupo = 'mechanic', maxGrado = 2,  recurso = 'lrp_mechanic' },
    banda    = { grupo = 'banda',    maxGrado = 2,  recurso = 'lrp_gangs' },
    ems      = { grupo = 'ems',      maxGrado = 2,  recurso = 'lrp_ems' },
}

-- Exportado para que server/superadmin.lua pueda asignar trabajo a
-- personajes OFFLINE (asignarTrabajo de abajo exige un jugador conectado,
-- vía Ox.GetPlayer) sin duplicar a mano qué nombre de grupo de ox_core
-- corresponde a cada trabajo.
exports('grupoDeTrabajo', function(nombre)
    local t = TRABAJOS[nombre]
    return t and t.grupo or nil
end)

local TODOS_LOS_GRUPOS_DE_TRABAJO = (function()
    local grupos = {}
    for _, t in pairs(TRABAJOS) do table.insert(grupos, t.grupo) end
    return grupos
end)()
exports('todosLosGruposDeTrabajo', function() return TODOS_LOS_GRUPOS_DE_TRABAJO end)

local function nombresTrabajos()
    local lista = {}
    for nombre in pairs(TRABAJOS) do table.insert(lista, nombre) end
    table.sort(lista)
    return table.concat(lista, ', ')
end

-- Lógica real de asignar/quitar trabajo, exportada para que otros recursos
-- la reusen (ej. el panel de reclutar/expulsar de lrp_gangs) sin duplicar
-- el "sacar cualquier otro trabajo antes" acá escrito una sola vez.
-- Devuelve (ok, mensaje).
local function asignarTrabajo(targetId, trabajoNombre, grado)
    trabajoNombre = trabajoNombre and trabajoNombre:lower()
    local target = Ox.GetPlayer(targetId)
    if not target then
        return false, ('Jugador con ID %s no encontrado (¿está conectado ahora mismo?).'):format(targetId)
    end

    local quitarTodo = (trabajoNombre == 'ninguno' or trabajoNombre == 'desempleado')
    local trabajo     = not quitarTodo and TRABAJOS[trabajoNombre] or nil

    if not quitarTodo and not trabajo then
        return false, ('Trabajo inválido "%s". Opciones: %s, ninguno'):format(tostring(trabajoNombre), nombresTrabajos())
    end

    -- Sacar cualquier trabajo DISTINTO al que se está por asignar (o todos,
    -- si el pedido es "ninguno").
    for _, info in pairs(TRABAJOS) do
        if (not trabajo or info.grupo ~= trabajo.grupo) and (target.getGroup(info.grupo) or 0) > 0 then
            target.setGroup(info.grupo, 0)
            local ok, err = pcall(function() exports[info.recurso]:forzarSalidaServicio(targetId) end)
            if not ok then print(('[setjob] aviso: no se pudo sacar de servicio en %s (%s)'):format(info.recurso, tostring(err))) end
        end
    end

    if quitarTodo then
        return true, ('Le sacaste el trabajo al jugador %s.'):format(targetId)
    end

    grado = math.max(1, math.min(trabajo.maxGrado, tonumber(grado) or 1))
    local yaLoTenia = (target.getGroup(trabajo.grupo) or 0) > 0
    target.setGroup(trabajo.grupo, grado)

    -- Si ya tenía este MISMO trabajo (solo le cambiaron el rango), avisarle
    -- al recurso para que sincronice el servicio en curso sin desconectarlo
    -- (hoy solo policía lo necesita, por tener varios rangos).
    if yaLoTenia then
        pcall(function() exports[trabajo.recurso]:actualizarGradoEnServicio(targetId, grado) end)
    end

    return true, ('Asignaste "%s" (rango %d) al jugador %s.'):format(trabajoNombre, grado, targetId)
end
exports('asignarTrabajo', asignarTrabajo)

local function notificarSetjob(source, tipo, msg)
    if source == 0 then
        print(('[setjob] %s'):format(msg))
    else
        TriggerClientEvent('ox_lib:notify', source, { type = tipo, description = msg })
    end
end

RegisterCommand('setjob', function(source, args)
    if source ~= 0 and not esOwner(source) then
        return notificarSetjob(source, 'error', 'No tenés permisos para usar este comando.')
    end

    local targetId      = tonumber(args[1])
    local trabajoNombre = args[2]

    if not targetId or not trabajoNombre then
        return notificarSetjob(source, 'error', ('Uso: /setjob [id] [trabajo] [rango] -- trabajos: %s, ninguno'):format(nombresTrabajos()))
    end

    local ok, msg = asignarTrabajo(targetId, trabajoNombre, tonumber(args[3]))
    notificarSetjob(source, ok and 'success' or 'error', msg)
end, false)

-- /goto y /gotoplayer ELIMINADOS (2026-07-20): bug sin resolver que dejaba
-- coordenadas corruptas guardadas (x=-27648 en un caso real) y causó dos
-- crashes "Pool Full" en clientes (este y el de western_family). Usar el
-- teletransporte nativo del menú de txAdmin (F1 en el juego) en su lugar,
-- que no depende de este código y es mucho más confiable.

-- /ropa [componente] [drawable] [textura] — mismo problema que /tp: era un
-- comando de cliente sin restricción server-side real. Ahora se valida acá.
RegisterCommand('ropa', function(source, args)
    if source == 0 then return end

    if not esAdmin(source) then
        TriggerClientEvent('ox_lib:notify', source, {
            type = 'error',
            description = 'No tienes permisos para usar este comando.'
        })
        return
    end

    local comp     = tonumber(args[1])
    local drawable = tonumber(args[2])
    local texture  = tonumber(args[3]) or 0
    if not comp or not drawable then
        TriggerClientEvent('ox_lib:notify', source, {
            type = 'error',
            description = 'Uso: /ropa [componente] [drawable] [textura]'
        })
        return
    end

    TriggerClientEvent('lrp_core:aplicarRopa', source, comp, drawable, texture)
end, false)

-- /matar [id] — mata al jugador (para pruebas/diagnóstico, ej. forzar un
-- respawn). Usa getGroup('admin') en vez de IsPlayerAceAllowed (add_ace no
-- funciona en este VPS) -- funciona tanto desde la consola de txAdmin
-- (source == 0, siempre permitido) como desde el chat de un admin en juego.
RegisterCommand('matar', function(source, args)
    if source ~= 0 then
        local admin = Ox.GetPlayer(source)
        if not admin or (admin.getGroup('admin') or 0) <= 0 then
            return lib.notify(source, { type = 'error', description = 'No tenés permisos para usar este comando.' })
        end
    end

    local targetId = tonumber(args[1])
    if not targetId then
        if source == 0 then return print('[matar] Uso: matar [id]') end
        return lib.notify(source, { type = 'error', description = 'Uso: /matar [id]' })
    end

    if not GetPlayerName(targetId) then
        local msg = ('Jugador con ID %s no encontrado.'):format(targetId)
        if source == 0 then return print('[matar] ' .. msg) end
        return lib.notify(source, { type = 'error', description = msg })
    end

    -- SetEntityHealth no se puede llamar del lado del servidor sobre el ped
    -- de otro jugador (los peds son autoritativos del cliente) -- hay que
    -- pedirle al propio cliente que se mate.
    TriggerClientEvent('lrp_core:matarme', targetId)

    local msg = ('Mataste al jugador %s.'):format(targetId)
    if source == 0 then print('[matar] ' .. msg) else lib.notify(source, { type = 'success', description = msg }) end
end, false)

-- /menuropa [id] — admin. Manda el editor de apariencia completo de
-- ox-appearance a otro jugador (cara, pelo, ropa, tatuajes, todo) -- se abre
-- EN LA PANTALLA de ese jugador, no en la del admin (el editor solo puede
-- operar sobre el propio ped de quien lo tiene abierto). Útil para arreglar
-- un personaje bugueado o ayudar a alguien con su apariencia sin tener que
-- estar los dos physically en el mismo lugar.
RegisterCommand('menuropa', function(source, args)
    if source ~= 0 and not esAdmin(source) then
        return TriggerClientEvent('ox_lib:notify', source, {
            type = 'error', description = 'No tienes permisos para usar este comando.'
        })
    end

    local targetId = tonumber(args[1])
    if not targetId then
        if source == 0 then return print('[menuropa] Uso: menuropa [id]') end
        return TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = 'Uso: /menuropa [id]' })
    end

    if not GetPlayerName(targetId) then
        local msg = ('Jugador con ID %s no encontrado.'):format(targetId)
        if source == 0 then return print('[menuropa] ' .. msg) end
        return TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = msg })
    end

    TriggerClientEvent('lrp_core:abrirMenuApariencia', targetId)

    local msg = ('Le mandaste el editor de apariencia al jugador %s.'):format(targetId)
    if source == 0 then print('[menuropa] ' .. msg) else TriggerClientEvent('ox_lib:notify', source, { type = 'success', description = msg }) end
end, false)

-- ─────────────────────────────────────────────────────────────
-- /logout deshabilitado (2026-08-09, pedido explícito del usuario: "esta
-- muy roto para un server de gta rp"). ox_core trae este comando de
-- fábrica (server/player/commands.ts, compilado en ox_core/dist/
-- server.js) -- vuelve a la pantalla de selección de personaje sin
-- desconectar del server. No se toca el archivo de ox_core directo
-- (se pierde con cualquier reinstalación/actualización del recurso, ver
-- [[feedback_ox_core_patch_perdido]]): en su lugar se vuelve a registrar
-- el MISMO nombre de comando acá -- `RegisterCommand` llamado dos veces
-- para el mismo nombre se queda con el último registrado, y
-- 'ox_core' es dependencia de este recurso (fxmanifest.lua) así que
-- SIEMPRE termina de cargar antes -- este override es el que gana.
RegisterCommand('logout', function(source)
    local msg = 'Comando deshabilitado en este server.'
    if source == 0 then return print('[logout] ' .. msg) end
    TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = msg })
end, false)

-- ─────────────────────────────────────────────────────────────
-- /deletechar deshabilitado (2026-08-09, auditoría de comandos pedida por
-- el usuario para un server de rol serio). Viene de fábrica en ox_core
-- (server/player/commands.ts) -- borra PERMANENTE el personaje actual de
-- quien lo ejecuta, SIN ninguna confirmación ni forma de deshacerlo. Un
-- admin que se equivoca de comando pierde un personaje para siempre.
-- Mismo método que /logout: se vuelve a registrar el mismo nombre acá
-- (gana porque 'ox_core' es dependencia, siempre carga antes) en vez de
-- tocar el archivo de ox_core directo.
RegisterCommand('deletechar', function(source)
    local msg = 'Comando deshabilitado en este server.'
    if source == 0 then return print('[deletechar] ' .. msg) end
    TriggerClientEvent('ox_lib:notify', source, { type = 'error', description = msg })
end, false)
