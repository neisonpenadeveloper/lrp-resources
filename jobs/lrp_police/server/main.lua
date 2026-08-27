local enServicio = {}  -- [source] = grado
local ultimoPago  = {}  -- [source] = os.time() del último pago de sueldo
local escoltando  = {}  -- [oficialSrc] = targetId (verdad server-side de quién escolta a quién)

-- [source] = true mientras hay una consulta de "entrar en servicio" en
-- vuelo (candado anti-doble-entrada, ver uso más abajo en
-- 'toggleServicio'/'entrarServicioConUniforme') -- declarado ACÁ arriba
-- (no ahí abajo) para que 'playerDropped', que está más arriba en el
-- archivo, también lo vea (un 'local' de Lua solo es visible después de
-- su propia declaración en el archivo, sin importar el orden de las
-- funciones que lo usan en tiempo de ejecución).
local entrandoEnServicio = {}

GlobalState.policiasEnServicio = 0

-- Formato de dinero único del servidor ($1.000, $1.000.000, sin decimales) --
-- ver lrp_core/shared/dinero.lua.
local function money(monto) return exports['lrp_core']:formatearDinero(monto) end

-- player.name SIEMPRE es nil en los objetos OxPlayer de esta
-- versión de ox_core (no lo guardan ahí) -- hay que consultar el nombre a
-- la base de datos. Antes de este fix, varios mensajes ("/setjob",
-- "/multar", "/darlicencia", la ficha ciudadana, "/911") mostraban "nil"
-- en vez del nombre real de la persona.
local function nombreDePersonaje(charId)
    local fila = MySQL.query.await('SELECT firstname, lastname FROM characters WHERE charId = ?', { charId })
    return (fila and fila[1]) and (fila[1].firstname .. ' ' .. fila[1].lastname) or 'Desconocido'
end

-- Único lugar donde vive la verdad de "¿está en servicio?" -- lrp_core lo
-- consulta desde acá (menú F5) en vez de duplicar el estado. Revalida el
-- grupo policía ACTUAL además de la tabla en memoria: si a alguien lo
-- expulsaron mientras estaba de turno y por lo que sea la limpieza de
-- forzarSalidaServicio no llegó a correr, esto igual corta el acceso a
-- todo lo que consulta estaEnServicio (buscador F7, cárcel, etc.) en vez
-- de confiar ciegamente en una tabla que puede haber quedado vieja.
exports('estaEnServicio', function(src)
    if not enServicio[src] then return false end
    local player = Ox.GetPlayer(src)
    return player ~= nil and (player.getGroup('police') or 0) > 0
end)

-- Saca a un oficial YA CONECTADO de servicio a la fuerza, sin pasar por el
-- chequeo normal de getPolicia (que ya fallaría si se lo acaba de
-- expulsar). Se llama cuando su grado baja a 0 mientras estaba de turno --
-- sin esto quedaba fichado como "en servicio" para siempre: seguía
-- cobrando sueldo, usando el buscador F7, mandando gente a prisión,
-- recibiendo alertas 911, etc., y ni siquiera podía fichar salida él mismo
-- (el toggle normal lo rechazaba con "No eres policía" antes de limpiar
-- nada).
local function forzarSalidaServicio(src)
    if not enServicio[src] then return end
    enServicio[src] = nil
    ultimoPago[src]  = nil
    GlobalState.policiasEnServicio = math.max(0, GlobalState.policiasEnServicio - 1)
    TriggerClientEvent('lrp_police:salirServicio', src)
end
exports('forzarSalidaServicio', forzarSalidaServicio)

-- Actualiza el grado cacheado de un oficial YA en servicio cuando lo
-- ascienden/degradan mientras está de turno -- sin esto, el sueldo
-- automático y el acceso al garaje seguían usando el grado viejo hasta el
-- próximo ciclo de entrar/salir de servicio.
local function actualizarGradoEnServicio(src, grado)
    if not enServicio[src] then return end
    enServicio[src] = grado
    TriggerClientEvent('lrp_police:actualizarGradoServicio', src, grado)
end
exports('actualizarGradoEnServicio', actualizarGradoEnServicio)

-- Único lugar donde viven los nombres de los grados -- lrp_core (menú F5)
-- lo consulta desde acá en vez de mantener su propia lista duplicada, que
-- quedaba vieja cada vez que se cambiaban los rangos acá.
exports('nombreGrado', function(grado) return Config.Grados[grado] end)

-- Lista de nombres de los oficiales en servicio ahora mismo (menú F5) --
-- solo responde si quien pregunta es policía (cualquier grado, esté o no
-- de turno); un civil no puede ver la nómina interna.
lib.callback.register('lrp_police:obtenerEnServicio', function(source)
    local player = Ox.GetPlayer(source)
    if not player or (player.getGroup('police') or 0) <= 0 then return nil end

    local charIds        = {}
    local gradoPorCharId  = {}
    for src, grado in pairs(enServicio) do
        local p = Ox.GetPlayer(src)
        if p then
            table.insert(charIds, p.charId)
            gradoPorCharId[p.charId] = grado
        end
    end

    if #charIds == 0 then return {} end

    local marcadores = {}
    for i = 1, #charIds do marcadores[i] = '?' end

    local filas = MySQL.query.await(
        ('SELECT charId, firstname, lastname FROM characters WHERE charId IN (%s)'):format(table.concat(marcadores, ',')),
        charIds
    ) or {}

    local resultado = {}
    for _, f in ipairs(filas) do
        local grado = gradoPorCharId[f.charId]
        table.insert(resultado, {
            nombre      = f.firstname .. ' ' .. f.lastname,
            grado       = grado,
            nombreGrado = Config.Grados[grado] or 'Desconocido',
            icono       = Config.IconosGrado[grado] or 'fas fa-user-shield',
        })
    end

    table.sort(resultado, function(a, b) return a.grado > b.grado end)
    return resultado
end)

-- Corta la escolta activa del oficial `oficialSrc` (si tiene una), liberando
-- al escoltado y avisándole al propio oficial que recupere sus controles.
local function terminarEscoltaDe(oficialSrc)
    local targetId = escoltando[oficialSrc]
    if not targetId then return end
    escoltando[oficialSrc] = nil

    if Ox.GetPlayer(targetId) then
        Player(targetId).state:set('isEscorted', false, true)
        TriggerClientEvent('lrp_core:detenerEscolta', targetId)
    end
    TriggerClientEvent('lrp_police:detenerEscoltaOficial', oficialSrc)
end

-- Busca qué oficial está escoltando a `targetId` ahora mismo (o nil).
local function encontrarEscoltadorDe(targetId)
    for oficialSrc, t in pairs(escoltando) do
        if t == targetId then return oficialSrc end
    end
    return nil
end

local MULTA_MAX    = 100000
local RAZON_MIN    = 3
local RAZON_MAX    = 200
local cooldownMulta = {}  -- [source] = timestamp

-- Relay de la animación de "Requisar" -- el que registra ya se anima solo
-- en su propio cliente (ox_target onSelect); esto solo le pide al OTRO
-- cliente (el requisado) que reproduzca su mitad. Repite el mismo chequeo
-- del canInteract del cliente acá server-side (nunca confiar solo en eso).
local function getPolicia(source)
    local player = Ox.GetPlayer(source)
    if not player then return nil end
    local grado = player.getGroup('police')
    return grado and grado > 0 and player or nil
end

-- Solo el Jefe de Policía (grado 12) en servicio puede eliminar multas --
-- mismo criterio que el panel de administración (jefe.lua).
local function getJefe(source)
    local player = Ox.GetPlayer(source)
    if not player then return nil end
    return player.getGroup('police') == 12 and enServicio[source] and player or nil
end

-- Eliminar multa (F7 → Multas), restringido al Jefe.
RegisterNetEvent('lrp_police:eliminarMulta')
AddEventHandler('lrp_police:eliminarMulta', function(multaId)
    local src = source
    if not getJefe(src) then
        return lib.notify(src, { type = 'error', description = 'Solo el Jefe de Policía en servicio puede eliminar multas.' })
    end

    MySQL.query('DELETE FROM lrp_police_records WHERE id = ? AND type = ?', { multaId, 'fine' })
    lib.notify(src, { type = 'success', description = 'Multa eliminada.' })
end)

-- Otorgar licencia de armas (F7 → Ficha → Licencias), restringido al Jefe.
-- Escribe en `character_licenses` (ox_core) -- la MISMA tabla que
-- ox_inventory chequea para dejar comprar armas -- para que sea una
-- licencia real, no una etiqueta propia sin efecto en el juego. Ya no se
-- puede comprar sola (ver data/licenses.lua de ox_inventory, vaciado):
-- de acá en más solo el Jefe la puede dar.
RegisterNetEvent('lrp_police:darLicenciaArma')
AddEventHandler('lrp_police:darLicenciaArma', function(charId)
    local src = source
    if not getJefe(src) then
        return lib.notify(src, { type = 'error', description = 'Solo el Jefe de Policía en servicio puede dar licencias de armas.' })
    end

    local targetSrc = ObtenerSourcePorCharId(charId)

    if targetSrc then
        local target = Ox.GetPlayer(targetSrc)
        if target and target.getLicense('weapon') then
            return lib.notify(src, { type = 'error', description = 'Ese jugador ya tiene la licencia de armas.' })
        end
        if target then target.addLicense('weapon') end
    else
        local existente = MySQL.query.await(
            'SELECT 1 FROM character_licenses WHERE charId = ? AND name = ?', { charId, 'weapon' }
        )
        if existente and existente[1] then
            return lib.notify(src, { type = 'error', description = 'Ese jugador ya tiene la licencia de armas.' })
        end
        MySQL.query('INSERT INTO character_licenses (charId, name, data) VALUES (?, ?, ?)',
            { charId, 'weapon', json.encode({ issued = os.time() * 1000 }) })
    end

    lib.notify(src, { type = 'success', description = 'Licencia de armas otorgada.' })
    if targetSrc then
        TriggerClientEvent('ox_lib:notify', targetSrc, { type = 'success', description = 'Se te otorgó el permiso de portación de armas.' })
    end
end)

local function validarMonto(monto)
    return type(monto) == 'number'
        and monto == math.floor(monto)
        and monto >= 1
        and monto <= MULTA_MAX
end

local function validarRazon(razon)
    return type(razon) == 'string'
        and #razon >= RAZON_MIN
        and #razon <= RAZON_MAX
end

-- ─────────────────────────────────────────────────────────────
-- Sistema de alertas (911 + automáticas de otros recursos, ej. lrp_drogas)
-- -- rediseñado 2026-07-22 a pedido del usuario:
--   1. Nunca se manda el nombre de quien llama/comete el hecho -- solo el
--      mensaje del incidente.
--   2. La lista de alertas vive ACÁ (server), no en cada cliente por
--      separado -- antes cada oficial generaba sus propios ids en su
--      propio cliente (mismo hecho podía ser "alerta #3" para uno y
--      "alerta #1" para otro), imposible de sincronizar de verdad.
--   3. Marcar una alerta en el mapa YA NO la saca de la lista -- varios
--      oficiales pueden responder a la misma. Se borra sola a los 15 min.
-- ─────────────────────────────────────────────────────────────
local cooldown911     = {}  -- [source] = os.time() del último llamado
local pendiente911    = {}  -- [source] = {msg} esperando coords del cliente
local alertasActivas  = {}  -- [id] = { id, mensaje, x, y, z, calle, creada }
local proximoIdAlerta = 1
local TIEMPO_EXPIRA_ALERTA = 15 * 60 -- segundos

local function agregarAlerta(mensaje, x, y, z, calle)
    local id = proximoIdAlerta
    proximoIdAlerta = proximoIdAlerta + 1

    local alerta = { id = id, mensaje = mensaje, x = x, y = y, z = z, calle = tostring(calle or ''), creada = os.time() }
    alertasActivas[id] = alerta

    for policeSrc in pairs(enServicio) do
        TriggerClientEvent('lrp_police:alertaNueva', policeSrc, alerta)
    end

    SetTimeout(TIEMPO_EXPIRA_ALERTA * 1000, function()
        if alertasActivas[id] then
            alertasActivas[id] = nil
            TriggerClientEvent('lrp_police:alertaExpirada', -1, id)
        end
    end)
end

-- Para cuando un oficial recién entra en servicio o abre el panel F3 --
-- garantiza ver la lista real actual, no depender solo de haber estado
-- conectado cuando se avisó cada una.
-- Manda también la hora ACTUAL del servidor (segundo valor) -- el cliente
-- la necesita para calcular "hace X min" sin usar os.time() (esa librería
-- NO existe del lado cliente en FiveM, solo en el servidor).
lib.callback.register('lrp_police:obtenerAlertas', function(source)
    if not enServicio[source] then return {}, os.time() end
    local lista = {}
    for _, a in pairs(alertasActivas) do
        table.insert(lista, a)
    end
    return lista, os.time()
end)

RegisterCommand('911', function(src, args)
    local msg = table.concat(args, ' '):match('^%s*(.-)%s*$') or ''
    if #msg < 5 then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Descripción muy corta (mínimo 5 caracteres).' })
    end

    local ahora = os.time()
    if cooldown911[src] and (ahora - cooldown911[src]) < 120 then
        local restante = 120 - (ahora - cooldown911[src])
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = ('Debés esperar %ds antes de volver a llamar.'):format(restante) })
    end
    cooldown911[src] = ahora

    pendiente911[src] = { msg = msg }
    TriggerClientEvent('lrp_police:pedirCoords911', src)

    TriggerClientEvent('ox_lib:notify', src, { type = 'success', description = 'Llamada enviada a la policía.', duration = 5000 })
end, false)

-- Recibir coords del cliente y despachar a los policías
RegisterNetEvent('lrp_police:despachar911')
AddEventHandler('lrp_police:despachar911', function(x, y, z, calle)
    local src = source

    -- Solo procesar si el servidor autorizó este despacho
    local datos = pendiente911[src]
    if not datos then return end
    pendiente911[src] = nil

    if next(enServicio) == nil then return end
    if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' then return end

    agregarAlerta(datos.msg, x, y, z, calle)
end)

-- Export para que OTROS recursos (lrp_drogas, etc.) puedan mandar una
-- alerta automática a todos los policías en servicio, sin duplicar esta
-- lógica -- mismo panel F3 que ya usan las llamadas al 911. 'quien' se
-- sigue aceptando por compatibilidad pero YA NO se usa/muestra.
exports('enviarAlertaPolicial', function(mensaje, x, y, z, quien)
    if next(enServicio) == nil then return end
    if type(x) ~= 'number' or type(y) ~= 'number' or type(z) ~= 'number' then return end

    agregarAlerta(mensaje, x, y, z, '')
end)

-- Limpiar cooldown al desconectarse
-- (se maneja en playerDropped abajo junto con enServicio)

-- Radio policial: retransmite respuesta a todos los oficiales en servicio
RegisterNetEvent('lrp_police:radioRespuesta')
AddEventHandler('lrp_police:radioRespuesta', function(mensaje)
    local src    = source
    local player = Ox.GetPlayer(src)
    if not player or not enServicio[src] then return end

    mensaje = type(mensaje) == 'string' and mensaje:sub(1, 150) or 'En camino'
    local nombre = nombreDePersonaje(player.charId)

    for policeSrc in pairs(enServicio) do
        TriggerClientEvent('lrp_police:recibirRespuesta', policeSrc, nombre, mensaje)
    end
end)

-- Decrementa el contador si el oficial se desconecta estando de turno
AddEventHandler('playerDropped', function()
    local src = source
    if enServicio[src] then
        GlobalState.policiasEnServicio = math.max(0, GlobalState.policiasEnServicio - 1)
    end
    enServicio[src]        = nil
    ultimoPago[src]        = nil
    cooldown911[src]       = nil
    cooldownMulta[src]     = nil
    pendiente911[src]      = nil
    entrandoEnServicio[src] = nil

    -- Si el que se desconecta escoltaba a alguien, liberar al escoltado.
    terminarEscoltaDe(src)
    -- Si el que se desconecta era el escoltado, devolverle los controles al oficial.
    local oficialSrc = encontrarEscoltadorDe(src)
    if oficialSrc then
        escoltando[oficialSrc] = nil
        TriggerClientEvent('lrp_police:detenerEscoltaOficial', oficialSrc)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Meter detenido al vehículo policial
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:meterAlCoche')
AddEventHandler('lrp_police:meterAlCoche', function(targetId, vehiculoNet, asiento)
    local src = source
    if not enServicio[src] then return end
    if not Ox.GetPlayer(targetId) then return end
    if type(vehiculoNet) ~= 'number' or type(asiento) ~= 'number' then return end
    if asiento < 0 or asiento > 7 then return end
    -- Solo tiene sentido meter a alguien esposado -- sin esto, cualquier
    -- oficial en servicio podía forzar a CUALQUIER jugador (esposado o no)
    -- a subirse a cualquier vehículo con solo apuntar y elegir la opción.
    if not Player(targetId).state.isCuffed then return end

    TriggerClientEvent('lrp_police:entrarAlCoche', targetId, vehiculoNet, asiento)

    -- Una vez metido al auto queda seguro y sentado -- ya no hace falta
    -- seguir escoltándolo a pie. Sin esto, el oficial quedaba restringido
    -- (sin poder correr ni hacer nada) hasta que alguien lo sacara del
    -- vehículo después, aunque el propio oficial fue quien lo metió.
    local oficialEscoltando = encontrarEscoltadorDe(targetId)
    if oficialEscoltando then
        terminarEscoltaDe(oficialEscoltando)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Esposar / desesposar detenido
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:esposarJugador')
AddEventHandler('lrp_police:esposarJugador', function(targetId)
    local src = source
    if not Ox.GetPlayer(targetId) then return end

    local esPolicia = enServicio[src] ~= nil

    -- Esposas físicas siempre requeridas, sea policía o civil.
    local count = exports['ox_inventory']:GetItemCount(src, 'handcuffs')
    if not count or count < 1 then return end

    if not esPolicia then
        -- Civil: el target debe tener las manos arriba
        if not Player(targetId).state.isHandsUp then return end
    end

    Player(targetId).state:set('isCuffed',  true,  true)
    Player(targetId).state:set('canSteal',  true,  true)
    -- Bajar las manos al esposar (limpia el state bag)
    Player(targetId).state:set('isHandsUp', false, true)
    TriggerClientEvent('lrp_core:esposar', targetId, src)
end)

RegisterNetEvent('lrp_police:desEsposarJugador')
AddEventHandler('lrp_police:desEsposarJugador', function(targetId)
    local src = source
    if not Ox.GetPlayer(targetId) then return end

    if not enServicio[src] then
        -- Civil: debe tener llave de esposas en inventario
        local count = exports['ox_inventory']:GetItemCount(src, 'handcuffkey')
        if not count or count < 1 then return end
    end
    Player(targetId).state:set('isCuffed',    false, true)
    Player(targetId).state:set('isEscorted',  false, true)
    -- No pisar en false a secas: si además está muerto, sigue debiendo
    -- poder ser requisado por cualquiera (ver lrp_core:actualizarMuerte).
    Player(targetId).state:set('canSteal',    Player(targetId).state.isDead or false, true)
    TriggerClientEvent('lrp_core:desEsposar', targetId)

    -- Si lo desesposaron mientras lo escoltaban, el oficial también debe
    -- recuperar sus controles (si no, quedaría restringido para siempre).
    local oficialSrc = encontrarEscoltadorDe(targetId)
    if oficialSrc then
        escoltando[oficialSrc] = nil
        TriggerClientEvent('lrp_police:detenerEscoltaOficial', oficialSrc)
    end
end)

-- Libera de las esposas sin pedir llave ni servicio -- para cuando el
-- propio sistema tiene que soltarlo (ej. lrp_ems al revivir en el hospital
-- después de un sangrado). No-op si ya no estaba esposado.
exports('liberarEsposas', function(targetId)
    if not Player(targetId).state.isCuffed then return end

    Player(targetId).state:set('isCuffed',   false, true)
    Player(targetId).state:set('isEscorted', false, true)
    Player(targetId).state:set('canSteal',   Player(targetId).state.isDead or false, true)
    TriggerClientEvent('lrp_core:desEsposar', targetId)

    local oficialSrc = encontrarEscoltadorDe(targetId)
    if oficialSrc then
        escoltando[oficialSrc] = nil
        TriggerClientEvent('lrp_police:detenerEscoltaOficial', oficialSrc)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Escoltar / detener escolta
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:escoltarJugador')
AddEventHandler('lrp_police:escoltarJugador', function(targetId)
    local src = source
    if not enServicio[src] then return end
    if not Ox.GetPlayer(targetId) then return end
    if not Player(targetId).state.isCuffed then return end
    Player(targetId).state:set('isEscorted', true, true)
    escoltando[src] = targetId
    TriggerClientEvent('lrp_core:iniciarEscolta', targetId, src)
    -- El oficial también queda restringido mientras escolta: no puede
    -- disparar, apuntar ni saltar -- solo caminar/correr con el detenido.
    TriggerClientEvent('lrp_police:iniciarEscoltaOficial', src)
end)

RegisterNetEvent('lrp_police:detenerEscolta')
AddEventHandler('lrp_police:detenerEscolta', function(targetId)
    local src = source
    if not enServicio[src] then return end
    terminarEscoltaDe(src)
end)

RegisterNetEvent('lrp_police:sacarDelCoche')
AddEventHandler('lrp_police:sacarDelCoche', function(targetId)
    local src = source
    if not enServicio[src] then return end
    if not Ox.GetPlayer(targetId) then return end
    TriggerClientEvent('lrp_police:forzarSalidaVehiculo', targetId)

    -- Bajarlo del vehículo termina el traslado: ya no queda "escoltado" y el
    -- oficial (si era quien lo escoltaba antes de subirlo) recupera sus
    -- controles normales.
    local oficialEscoltando = encontrarEscoltadorDe(targetId)
    if oficialEscoltando then
        terminarEscoltaDe(oficialEscoltando)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Entrar / Salir de servicio
-- ─────────────────────────────────────────────────────────────
local salirDeServicio, entrarEnServicio -- forward declaration, definidas abajo

-- BUG encontrado en auditoría (2026-07-22) y corregido: 'MySQL.query.await'
-- cede el control mientras espera la consulta -- si el jugador disparaba
-- este evento (o 'entrarServicioConUniforme') 2 veces seguidas rapidísimo
-- (doble clic, o directo por exploit), las 2 pasaban el chequeo
-- 'if enServicio[src]' ANTES de que la primera terminara de setearlo,
-- entrando en servicio 2 veces e inflando 'GlobalState.policiasEnServicio'
-- para siempre (nunca se corrige solo, porque salir de servicio solo resta
-- 1 una vez). Este candado ('entrandoEnServicio', declarado arriba del
-- todo del archivo) bloquea la segunda mientras la primera sigue en vuelo
-- -- compartido entre las 2 formas de entrar (toggle rápido y elegir
-- uniforme del vestier) para que tampoco se puedan combinar entre sí.

-- Toggle rápido (sin elegir uniforme) -- lo usa el botón del panel F5.
-- Al entrar, usa el uniforme de menor id como "default".
RegisterNetEvent('lrp_police:toggleServicio')
AddEventHandler('lrp_police:toggleServicio', function()
    local src     = source
    local policia = getPolicia(src)
    if not policia then
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'No eres policía.'
        })
    end

    if enServicio[src] then
        return salirDeServicio(src)
    end
    if entrandoEnServicio[src] then return end
    entrandoEnServicio[src] = true

    local fila = MySQL.query.await('SELECT id, appearance FROM lrp_police_uniformes ORDER BY id ASC LIMIT 1')
    entrandoEnServicio[src] = nil

    if enServicio[src] then return end -- ya entró por otro camino mientras esperábamos
    if not fila or not fila[1] then
        return lib.notify(src, { type = 'error', description = 'No hay ningún uniforme guardado todavía -- pedile al Jefe que guarde uno en el vestier.' })
    end

    entrarEnServicio(src, policia, fila[1].appearance)
end)

salirDeServicio = function(src)
    enServicio[src]  = nil
    ultimoPago[src]  = nil
    GlobalState.policiasEnServicio = math.max(0, GlobalState.policiasEnServicio - 1)
    TriggerClientEvent('lrp_police:salirServicio', src)
end

entrarEnServicio = function(src, policia, appearanceJson)
    local grado  = policia.getGroup('police')
    enServicio[src]  = grado
    ultimoPago[src]  = os.time()
    GlobalState.policiasEnServicio = GlobalState.policiasEnServicio + 1

    local apariencia = appearanceJson and json.decode(appearanceJson) or {}
    TriggerClientEvent('lrp_police:autorizarServicio', src, grado, apariencia)
end

-- ─────────────────────────────────────────────────────────────
-- Vestier -- varios uniformes guardados (2026-07-22)
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_police:obtenerUniformes', function(source)
    local policia = getPolicia(source)
    if not policia then return { uniformes = {}, esJefe = false } end

    return {
        uniformes = MySQL.query.await('SELECT id, nombre FROM lrp_police_uniformes ORDER BY id ASC') or {},
        esJefe    = (policia.getGroup('police') or 0) == 12,
    }
end)

-- Elegir uniforme puntual desde el vestier (entra en servicio con ESE).
RegisterNetEvent('lrp_police:entrarServicioConUniforme')
AddEventHandler('lrp_police:entrarServicioConUniforme', function(uniformeId)
    local src     = source
    local policia = getPolicia(src)
    if not policia or enServicio[src] then return end
    if entrandoEnServicio[src] then return end
    entrandoEnServicio[src] = true

    local fila = MySQL.query.await('SELECT appearance FROM lrp_police_uniformes WHERE id = ?', { uniformeId })
    entrandoEnServicio[src] = nil

    if enServicio[src] then return end
    if not fila or not fila[1] then return end

    entrarEnServicio(src, policia, fila[1].appearance)
end)

-- Cambiarse de uniforme SIN salir de servicio (ya está autorizado, arma y
-- estado de servicio se mantienen igual -- solo cambia la ropa puesta).
RegisterNetEvent('lrp_police:cambiarUniforme')
AddEventHandler('lrp_police:cambiarUniforme', function(uniformeId)
    local src     = source
    local policia = getPolicia(src)
    if not policia or not enServicio[src] then return end

    local fila = MySQL.query.await('SELECT appearance FROM lrp_police_uniformes WHERE id = ?', { uniformeId })
    if not fila or not fila[1] then return end

    local apariencia = json.decode(fila[1].appearance) or {}
    TriggerClientEvent('lrp_police:aplicarUniforme', src, apariencia)
end)

-- Guardar el look actual como un uniforme NUEVO de la lista (no reemplaza
-- los demás). Solo el Jefe de Policía (grado 12) puede agregar/borrar.
RegisterNetEvent('lrp_police:guardarUniforme')
AddEventHandler('lrp_police:guardarUniforme', function(apariencia, nombre)
    local src     = source
    local policia = getPolicia(src)
    if not policia then return end

    if (policia.getGroup('police') or 0) ~= 12 then
        return lib.notify(src, { type = 'error', description = 'Solo el Jefe de Policía puede guardar uniformes nuevos.' })
    end

    if type(apariencia) ~= 'table' then return end
    nombre = type(nombre) == 'string' and nombre:sub(1, 50):gsub('^%s+', ''):gsub('%s+$', '') or ''
    if nombre == '' then nombre = 'Uniforme sin nombre' end

    MySQL.insert.await(
        'INSERT INTO lrp_police_uniformes (nombre, appearance) VALUES (?, ?)',
        { nombre, json.encode(apariencia) }
    )

    TriggerClientEvent('ox_lib:notify', src, {
        type        = 'success',
        title       = 'Uniforme guardado',
        description = ('"%s" ya está disponible en el vestier.'):format(nombre),
    })
end)

-- Borrar un uniforme de la lista. Solo el Jefe de Policía.
RegisterNetEvent('lrp_police:eliminarUniforme')
AddEventHandler('lrp_police:eliminarUniforme', function(uniformeId)
    local src     = source
    local policia = getPolicia(src)
    if not policia then return end

    if (policia.getGroup('police') or 0) ~= 12 then
        return lib.notify(src, { type = 'error', description = 'Solo el Jefe de Policía puede borrar uniformes.' })
    end

    MySQL.query.await('DELETE FROM lrp_police_uniformes WHERE id = ?', { uniformeId })
    lib.notify(src, { type = 'success', description = 'Uniforme borrado.' })
end)

-- ─────────────────────────────────────────────────────────────
-- /multar [id] [monto] [razón]
-- ─────────────────────────────────────────────────────────────
-- NO usa lib.addCommand: mismo bug de 'playerId' que /darvehiculo.
RegisterCommand('multar', function(source, args)
    if source == 0 then return end

    local policia = getPolicia(source)
    if not policia or not enServicio[source] then
        return lib.notify(source, { type = 'error', description = 'Debes estar en servicio para multar.' })
    end

    local targetId = tonumber(args[1])
    local monto     = tonumber(args[2])
    local razon     = table.concat(args, ' ', 3)

    if not targetId or not monto then
        return lib.notify(source, { type = 'error', description = 'Uso: /multar [id] [monto] [razón]' })
    end

    if targetId == source then
        return lib.notify(source, { type = 'error', description = 'No puedes multarte a ti mismo.' })
    end

    if not validarMonto(monto) then
        return lib.notify(source, { type = 'error', description = ('Monto inválido. Máximo $%s.'):format(money(MULTA_MAX)) })
    end

    if not validarRazon(razon) then
        return lib.notify(source, { type = 'error', description = 'Razón inválida (3-200 caracteres).' })
    end

    local target = Ox.GetPlayer(targetId)
    if not target then
        return lib.notify(source, { type = 'error', description = 'Jugador no encontrado.' })
    end

    MySQL.insert(
        'INSERT INTO lrp_police_records (character_id, officer_char_id, type, description, fine_amount) VALUES (?, ?, ?, ?, ?)',
        { target.charId, policia.charId, 'fine', razon, monto }
    )

    lib.notify(source, {
        type        = 'success',
        description = ('Multa de $%s emitida a %s.'):format(money(monto), nombreDePersonaje(target.charId)),
    })

    TriggerClientEvent('ox_lib:notify', targetId, {
        type        = 'error',
        title       = 'Multa recibida',
        description = ('Has recibido una multa de $%s. Razón: %s'):format(money(monto), razon),
        duration    = 10000,
    })
end, false)

-- ─────────────────────────────────────────────────────────────
-- lrp_police:multarTarget — multa desde ox_target
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:multarTarget')
AddEventHandler('lrp_police:multarTarget', function(targetId, monto, razon)
    local src     = source
    local ahora   = os.time()
    if cooldownMulta[src] and (ahora - cooldownMulta[src]) < 5 then return end
    cooldownMulta[src] = ahora

    local policia = getPolicia(src)

    if not policia or not enServicio[src] then
        return lib.notify(src, { type = 'error', description = 'Debes estar en servicio para multar.' })
    end

    if targetId == src then
        return lib.notify(src, { type = 'error', description = 'No puedes multarte a ti mismo.' })
    end

    if not validarMonto(monto) then
        return lib.notify(src, { type = 'error', description = ('Monto inválido. Máximo $%s.'):format(MULTA_MAX) })
    end

    if not validarRazon(razon) then
        return lib.notify(src, { type = 'error', description = 'Razón inválida (3-200 caracteres).' })
    end

    local target = Ox.GetPlayer(targetId)
    if not target then
        return lib.notify(src, { type = 'error', description = 'Jugador no encontrado.' })
    end

    MySQL.insert(
        'INSERT INTO lrp_police_records (character_id, officer_char_id, type, description, fine_amount) VALUES (?, ?, ?, ?, ?)',
        { target.charId, policia.charId, 'fine', razon, monto }
    )

    lib.notify(src, { type = 'success', description = ('Multa de $%s emitida a %s.'):format(money(monto), nombreDePersonaje(target.charId)) })
    TriggerClientEvent('ox_lib:notify', targetId, {
        type        = 'error',
        title       = 'Multa recibida',
        description = ('Has recibido una multa de $%s. Razón: %s'):format(money(monto), razon),
        duration    = 10000,
    })
end)

-- ─────────────────────────────────────────────────────────────
-- Intereses y cobro automático de multas impagas (Config.Multas)
-- ─────────────────────────────────────────────────────────────
local function calcularRecargo(horas)
    return math.min(math.floor((horas or 0) / 24) * Config.Multas.interesPorDia, Config.Multas.interesMaximo)
end

local function calcularMontoMulta(montoOriginal, horas)
    return math.floor(montoOriginal * (1 + calcularRecargo(horas)) + 0.5)
end
exports('calcularMontoMulta', calcularMontoMulta)

-- Multas pendientes del jugador conectado, con el interés ya calculado --
-- usado tanto por el panel "Mis Multas" del F5 (lrp_core) como por el
-- mostrador de pago de la comisaría.
lib.callback.register('lrp_police:obtenerMisMultas', function(source)
    local player = Ox.GetPlayer(source)
    if not player then return {} end

    local rows = MySQL.query.await(
        [[SELECT id, description, fine_amount, TIMESTAMPDIFF(HOUR, created_at, NOW()) AS horas
          FROM lrp_police_records WHERE character_id = ? AND type = 'fine' AND fine_paid = 0
          ORDER BY created_at ASC]],
        { player.charId }
    )
    if not rows then return {} end

    local resultado = {}
    for _, r in ipairs(rows) do
        table.insert(resultado, {
            id          = r.id,
            description = r.description,
            monto       = calcularMontoMulta(r.fine_amount, r.horas),
            recargo     = calcularRecargo(r.horas),
        })
    end
    return resultado
end)

-- Pago manual en la comisaría: efectivo primero, banco por el resto.
RegisterNetEvent('lrp_police:pagarMulta')
AddEventHandler('lrp_police:pagarMulta', function(multaId)
    local src    = source
    local player = Ox.GetPlayer(src)
    if not player then return end

    local rows = MySQL.query.await(
        [[SELECT fine_amount, TIMESTAMPDIFF(HOUR, created_at, NOW()) AS horas
          FROM lrp_police_records WHERE id = ? AND character_id = ? AND type = 'fine' AND fine_paid = 0]],
        { multaId, player.charId }
    )
    if not rows or not rows[1] then
        return lib.notify(src, { type = 'error', description = 'Esa multa ya no existe o ya fue pagada.' })
    end

    local monto = calcularMontoMulta(rows[1].fine_amount, rows[1].horas)

    local efectivo      = exports.ox_inventory:GetItemCount(src, 'money')
    local desdeEfectivo = math.min(efectivo, monto)
    local desdeBanco     = monto - desdeEfectivo

    if desdeBanco > 0 then
        local actualizado = MySQL.update.await(
            'UPDATE accounts SET balance = balance - ? WHERE owner = ? AND isDefault = 1 AND balance >= ?',
            { desdeBanco, player.charId, desdeBanco }
        )
        if actualizado == 0 then
            return lib.notify(src, {
                type = 'error',
                description = ('No te alcanza el dinero. Necesitás $%s entre efectivo y banco.'):format(money(monto)),
            })
        end
    end

    if desdeEfectivo > 0 then
        exports.ox_inventory:RemoveItem(src, 'money', desdeEfectivo)
    end

    MySQL.update('UPDATE lrp_police_records SET fine_paid = 1 WHERE id = ?', { multaId })
    exports['minimal-hud']:actualizarDinero(src, player.charId)
    lib.notify(src, { type = 'success', description = ('Multa pagada: $%s.'):format(money(monto)) })
end)

-- Cobro automático: revisa cada Config.Multas.intervaloChequeo minutos las
-- multas impagas hace más de Config.Multas.horasParaCobro horas y las
-- descuenta directo del banco (si alcanza). El jugador puede estar offline
-- -- el descuento es sobre la fila de `accounts` en la base de datos, no
-- depende de que esté conectado.
CreateThread(function()
    while true do
        Wait(Config.Multas.intervaloChequeo * 60000)

        local rows = MySQL.query.await(
            [[SELECT id, character_id, fine_amount, TIMESTAMPDIFF(HOUR, created_at, NOW()) AS horas
              FROM lrp_police_records
              WHERE type = 'fine' AND fine_paid = 0 AND created_at <= NOW() - INTERVAL ? HOUR]],
            { Config.Multas.horasParaCobro }
        )
        if rows then
            for _, r in ipairs(rows) do
                local monto = calcularMontoMulta(r.fine_amount, r.horas)

                local actualizado = MySQL.update.await(
                    'UPDATE accounts SET balance = balance - ? WHERE owner = ? AND isDefault = 1 AND balance >= ?',
                    { monto, r.character_id, monto }
                )

                if actualizado > 0 then
                    MySQL.update('UPDATE lrp_police_records SET fine_paid = 1 WHERE id = ?', { r.id })

                    local targetSrc = ObtenerSourcePorCharId(r.character_id)
                    if targetSrc then
                        exports['minimal-hud']:actualizarDinero(targetSrc, r.character_id)
                        lib.notify(targetSrc, {
                            type        = 'inform',
                            description = ('Se te descontó $%s del banco por una multa vencida.'):format(money(monto)),
                            duration    = 8000,
                        })
                    end
                end
            end
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Ficha ciudadana completa (desde ox_target)
-- ─────────────────────────────────────────────────────────────
MySQL.ready(function()
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS lrp_police_records (
            id              INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
            character_id    INT UNSIGNED NOT NULL,
            officer_char_id INT UNSIGNED NULL,
            type            VARCHAR(30)  NOT NULL DEFAULT 'fine',
            description     TEXT         NOT NULL,
            fine_amount     INT UNSIGNED NULL,
            fine_paid       TINYINT(1)   NOT NULL DEFAULT 0,
            created_at      TIMESTAMP    DEFAULT CURRENT_TIMESTAMP,
            FOREIGN KEY (character_id) REFERENCES characters(charId) ON DELETE CASCADE
        )
    ]])
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS lrp_police_licenses (
            id           INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
            character_id INT UNSIGNED NOT NULL,
            type         VARCHAR(20)  NOT NULL,
            issued_by    INT UNSIGNED NULL,
            issued_at    TIMESTAMP    DEFAULT CURRENT_TIMESTAMP,
            UNIQUE KEY unique_lic (character_id, type),
            FOREIGN KEY (character_id) REFERENCES characters(charId) ON DELETE CASCADE
        )
    ]])
    -- Vestier con VARIOS uniformes guardados (2026-07-22) -- reemplaza la
    -- fila única vieja (lrp_police_uniforme_estandar). El toggle rápido del
    -- panel F5 (sin elegir uniforme) usa el de menor id como "default".
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS lrp_police_uniformes (
            id         INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
            nombre     VARCHAR(50) NOT NULL,
            appearance LONGTEXT NOT NULL DEFAULT '{}'
        )
    ]])
    -- Migración: si ya había un "uniforme estándar" guardado y todavía no
    -- se migró, se copia como el primer uniforme de la lista nueva (para no
    -- perder lo que el Jefe ya había configurado).
    local yaHay = MySQL.scalar.await('SELECT COUNT(*) FROM lrp_police_uniformes')
    if yaHay == 0 then
        local viejo = MySQL.query.await('SELECT appearance FROM lrp_police_uniforme_estandar WHERE id = 1')
        if viejo and viejo[1] then
            MySQL.insert.await(
                'INSERT INTO lrp_police_uniformes (nombre, appearance) VALUES (?, ?)',
                { 'Uniforme Estándar', viejo[1].appearance }
            )
        end
    end
end)

local function obtenerFicha(charId)
    local registros = MySQL.query.await(
        'SELECT type, description, fine_amount, fine_paid FROM lrp_police_records WHERE character_id = ? ORDER BY created_at DESC LIMIT 10',
        { charId }
    )
    local licencias = MySQL.query.await(
        'SELECT type FROM lrp_police_licenses WHERE character_id = ?',
        { charId }
    )
    local licSet = {}
    for _, l in ipairs(licencias or {}) do licSet[l.type] = true end
    return registros or {}, licSet
end

RegisterNetEvent('lrp_police:consultarCiudadano')
AddEventHandler('lrp_police:consultarCiudadano', function(targetId)
    local src = source
    if not getPolicia(src) or not enServicio[src] then return end

    local target = Ox.GetPlayer(targetId)
    if not target then
        return lib.notify(src, { type = 'error', description = 'Jugador no encontrado.' })
    end

    local registros, licSet = obtenerFicha(target.charId)

    local trabajo = 'Ciudadano'
    local policeGrade = target.getGroup('police')
    if policeGrade and policeGrade > 0 then
        trabajo = 'Policía (grado ' .. policeGrade .. ')'
    end

    TriggerClientEvent('lrp_police:mostrarFicha', src, {
        nombre        = nombreDePersonaje(target.charId),
        charId        = target.charId,
        trabajo       = trabajo,
        registros     = registros,
        licConduccion = licSet['conduccion'] or false,
        licArma       = licSet['arma']       or false,
    })
end)

-- ─────────────────────────────────────────────────────────────
-- Pago de sueldo automático mientras está en servicio
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(60000) -- revisar cada minuto

        local ahora   = os.time()
        local espera  = Config.Salario.intervalo * 60

        for src, grado in pairs(enServicio) do
            if ultimoPago[src] and (ahora - ultimoPago[src]) >= espera then
                local player = Ox.GetPlayer(src)
                if player then
                    local monto = Config.Salario.montos[grado] or Config.Salario.montos[1]

                    MySQL.update.await(
                        'UPDATE accounts SET balance = balance + ? WHERE owner = ? AND isDefault = 1',
                        { monto, player.charId }
                    )

                    ultimoPago[src] = ahora
                    TriggerClientEvent('lrp_police:pagarSalario', src, monto, Config.Salario.intervalo)
                    -- El sueldo cambia el banco por fuera del ATM: sin esto el
                    -- HUD se quedaba mostrando el saldo viejo hasta la próxima
                    -- transacción en el cajero.
                    exports['minimal-hud']:actualizarDinero(src, player.charId)
                end
            end
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- /ficha [id] — ficha completa por comando
-- ─────────────────────────────────────────────────────────────
-- NO usa lib.addCommand: mismo bug de 'playerId' que /darvehiculo.
RegisterCommand('ficha', function(source, args)
    if source == 0 then return end

    local policia = getPolicia(source)
    if not policia or not enServicio[source] then
        return lib.notify(source, { type = 'error', description = 'Debes estar en servicio.' })
    end

    local targetId = tonumber(args[1])
    local target = targetId and Ox.GetPlayer(targetId)
    if not target then
        return lib.notify(source, { type = 'error', description = 'Jugador no encontrado.' })
    end

    local registros, licSet = obtenerFicha(target.charId)
    TriggerClientEvent('lrp_police:mostrarFicha', source, {
        nombre        = nombreDePersonaje(target.charId),
        charId        = target.charId,
        registros     = registros,
        licConduccion = licSet['conduccion'] or false,
        licArma       = licSet['arma']       or false,
    })
end, false)

-- ─────────────────────────────────────────────────────────────
-- /darlicencia [id] [conduccion|arma]
-- ─────────────────────────────────────────────────────────────
-- NO usa lib.addCommand: mismo bug de 'playerId' que /darvehiculo.
RegisterCommand('darlicencia', function(source, args)
    if source == 0 then return end

    local targetId = tonumber(args[1])
    local tipo     = args[2]

    if tipo ~= 'conduccion' and tipo ~= 'arma' then
        return lib.notify(source, { type = 'error', description = 'Tipo inválido. Usa: conduccion o arma' })
    end
    local policia = getPolicia(source)
    if not policia or not enServicio[source] then return end

    local target = targetId and Ox.GetPlayer(targetId)
    if not target then return lib.notify(source, { type = 'error', description = 'Jugador no encontrado.' }) end

    MySQL.query('INSERT IGNORE INTO lrp_police_licenses (character_id, type, issued_by) VALUES (?, ?, ?)',
        { target.charId, tipo, policia.charId })

    lib.notify(source, { type = 'success', description = ('Licencia de %s otorgada a %s.'):format(tipo, nombreDePersonaje(target.charId)) })
    TriggerClientEvent('ox_lib:notify', targetId, { type = 'success', description = ('Se te otorgó una licencia de %s.'):format(tipo) })
end, false)

-- ─────────────────────────────────────────────────────────────
-- /quitarlicencia [id] [conduccion|arma]
-- ─────────────────────────────────────────────────────────────
-- NO usa lib.addCommand: mismo bug de 'playerId' que /darvehiculo.
RegisterCommand('quitarlicencia', function(source, args)
    if source == 0 then return end

    local targetId = tonumber(args[1])
    local tipo     = args[2]

    if tipo ~= 'conduccion' and tipo ~= 'arma' then
        return lib.notify(source, { type = 'error', description = 'Tipo inválido. Usa: conduccion o arma' })
    end
    local policia = getPolicia(source)
    if not policia or not enServicio[source] then return end

    local target = targetId and Ox.GetPlayer(targetId)
    if not target then return lib.notify(source, { type = 'error', description = 'Jugador no encontrado.' }) end

    MySQL.query('DELETE FROM lrp_police_licenses WHERE character_id = ? AND type = ?',
        { target.charId, tipo })

    lib.notify(source, { type = 'success', description = ('Licencia de %s revocada a %s.'):format(tipo, nombreDePersonaje(target.charId)) })
    TriggerClientEvent('ox_lib:notify', targetId, { type = 'error', description = ('Tu licencia de %s fue revocada.'):format(tipo) })
end, false)

-- ─────────────────────────────────────────────────────────────
-- /registro [id] — alias legacy
-- ─────────────────────────────────────────────────────────────
-- NO usa lib.addCommand: mismo bug de 'playerId' que /darvehiculo.
RegisterCommand('registro', function(source, args)
    if source == 0 then return end

    local policia = getPolicia(source)
    if not policia or not enServicio[source] then
        return lib.notify(source, { type = 'error', description = 'Debes estar en servicio.' })
    end

    local targetId = tonumber(args[1])
    local target = targetId and Ox.GetPlayer(targetId)
    if not target then
        return lib.notify(source, { type = 'error', description = 'Jugador no encontrado.' })
    end

    local registros, licSet = obtenerFicha(target.charId)
    TriggerClientEvent('lrp_police:mostrarFicha', source, {
        nombre        = nombreDePersonaje(target.charId),
        charId        = target.charId,
        registros     = registros,
        licConduccion = licSet['conduccion'] or false,
        licArma       = licSet['arma']       or false,
    })
end, false)

