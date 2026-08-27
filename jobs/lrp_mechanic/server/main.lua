local enServicio = {}  -- [source] = true
local ultimoPago = {}  -- [source] = os.time() del último pago de sueldo

-- Formato de dinero único del servidor -- ver lrp_core/shared/dinero.lua.
local function money(monto) return exports['lrp_core']:formatearDinero(monto) end

local function esMecanico(source)
    local player = Ox.GetPlayer(source)
    if not player then return nil end
    return (player.getGroup('mechanic') or 0) > 0 and player or nil
end

-- Busca el `source` de un charId si está conectado ahora mismo. No se puede
-- usar el `ObtenerSourcePorCharId` de lrp_police -- cada recurso de FiveM
-- tiene su propio entorno de Lua, las globales de OTRO recurso no se ven.
-- GLOBAL (sin 'local') a propósito -- server/jefe.lua la necesita también,
-- mismo criterio que ObtenerSourcePorCharId en lrp_police/server/carcel.lua.
function sourcePorCharId(charId)
    for _, playerSrc in ipairs(GetPlayers()) do
        local p = Ox.GetPlayer(tonumber(playerSrc))
        if p and p.charId == charId then return tonumber(playerSrc) end
    end
    return nil
end

-- Facturas (manuales y de personalización de vehículo, ver más abajo) --
-- declaradas acá arriba porque las usan varias secciones del archivo.
local facturas         = {}  -- [facturaId] = { targetId, mecanicoSrc, monto, descripcion, netId? }
local proximaFacturaId = 1

local function estaCercaDelJugador(src, targetId)
    local pedSrc = GetPlayerPed(src)
    local pedTgt = GetPlayerPed(targetId)
    if not pedSrc or pedSrc == 0 or not pedTgt or pedTgt == 0 then return false end
    return #(GetEntityCoords(pedSrc) - GetEntityCoords(pedTgt)) < Config.Factura.distancia
end

exports('estaEnServicio', function(src)
    if not enServicio[src] then return false end
    local player = Ox.GetPlayer(src)
    return player ~= nil and (player.getGroup('mechanic') or 0) > 0
end)

MySQL.ready(function()
    -- Uniforme ÚNICO para todos los mecánicos (fila fija id=1), mismo
    -- patrón que ya usa lrp_police.
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS lrp_mechanic_uniforme_estandar (
            id         TINYINT UNSIGNED NOT NULL PRIMARY KEY DEFAULT 1,
            appearance LONGTEXT NOT NULL DEFAULT '{}'
        )
    ]])
end)

-- ─────────────────────────────────────────────────────────────
-- Sacar de servicio a la fuerza -- lo usa el toggle propio y también el
-- /setjob unificado de lrp_core cuando le asignan otro trabajo distinto.
-- ─────────────────────────────────────────────────────────────
local function forzarSalidaServicio(src)
    if not enServicio[src] then return end
    enServicio[src] = nil
    ultimoPago[src] = nil
    TriggerClientEvent('lrp_mechanic:salirServicio', src)
end
exports('forzarSalidaServicio', forzarSalidaServicio)

-- ─────────────────────────────────────────────────────────────
-- Entrar/salir de servicio (casillero del taller)
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_mechanic:toggleServicio')
AddEventHandler('lrp_mechanic:toggleServicio', function()
    local src      = source
    local mecanico = esMecanico(src)
    if not mecanico then
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'No sos mecánico.'
        })
    end

    if enServicio[src] then
        forzarSalidaServicio(src)
    else
        enServicio[src] = true
        ultimoPago[src] = os.time()

        local result = MySQL.query.await('SELECT appearance FROM lrp_mechanic_uniforme_estandar WHERE id = 1')
        local apariencia = {}
        if result and result[1] then
            apariencia = json.decode(result[1].appearance) or {}
        end

        TriggerClientEvent('lrp_mechanic:autorizarServicio', src, apariencia)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Guardar uniforme estándar -- restringido a admins (todavía no hay
-- rangos de mecánico que puedan hacer de "jefe" como en policía).
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_mechanic:guardarUniforme')
AddEventHandler('lrp_mechanic:guardarUniforme', function(apariencia)
    local src   = source
    local admin = Ox.GetPlayer(src)
    if not admin or (admin.getGroup('admin') or 0) <= 0 then
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error', description = 'Solo un admin puede definir el uniforme estándar.'
        })
    end

    local codificada = json.encode(apariencia)
    MySQL.query(
        'INSERT INTO lrp_mechanic_uniforme_estandar (id, appearance) VALUES (1, ?) ON DUPLICATE KEY UPDATE appearance = ?',
        { codificada, codificada }
    )

    TriggerClientEvent('ox_lib:notify', src, {
        type = 'success', description = 'Uniforme estándar de mecánico actualizado.'
    })
end)

-- ─────────────────────────────────────────────────────────────
-- Pago de sueldo automático mientras está en servicio
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(60000) -- revisar cada minuto

        local ahora  = os.time()
        local espera = Config.Salario.intervalo * 60

        for src in pairs(enServicio) do
            if ultimoPago[src] and (ahora - ultimoPago[src]) >= espera then
                local player = Ox.GetPlayer(src)
                if player then
                    MySQL.update.await(
                        'UPDATE accounts SET balance = balance + ? WHERE owner = ? AND isDefault = 1',
                        { Config.Salario.monto, player.charId }
                    )

                    ultimoPago[src] = ahora
                    TriggerClientEvent('lrp_mechanic:pagarSalario', src, Config.Salario.monto, Config.Salario.intervalo)
                    -- Sin esto, el HUD se queda mostrando el saldo viejo hasta
                    -- la próxima transacción en el cajero.
                    exports['minimal-hud']:actualizarDinero(src, player.charId)
                end
            end
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Cobro al DUEÑO registrado de un vehículo (efectivo primero, banco por el
-- resto; si está desconectado, solo banco) -- reusado por reparar y por
-- cada modificación de tuning. Si el vehículo no está en lrp_vehicles
-- (tráfico/NPC), por ahora es gratis -- no hay a quién cobrarle.
-- Devuelve true si se puede seguir (cobrado u gratis), false si no alcanzó
-- la plata (ya le avisó al mecánico en ese caso).
-- ─────────────────────────────────────────────────────────────
local function cobrarADueno(src, veh, costo)
    local placa = GetVehicleNumberPlateText(veh):gsub('%s+', '')
    local fila  = MySQL.query.await('SELECT character_id FROM lrp_vehicles WHERE plate = ?', { placa })
    local ownerCharId = fila and fila[1] and fila[1].character_id

    if not ownerCharId then return true end

    local ownerSrc = sourcePorCharId(ownerCharId)

    if ownerSrc then
        local efectivo      = exports.ox_inventory:GetItemCount(ownerSrc, 'money')
        local desdeEfectivo = math.min(efectivo, costo)
        local desdeBanco    = costo - desdeEfectivo

        if desdeBanco > 0 then
            local actualizado = MySQL.update.await(
                'UPDATE accounts SET balance = balance - ? WHERE owner = ? AND isDefault = 1 AND balance >= ?',
                { desdeBanco, ownerCharId, desdeBanco }
            )
            if actualizado == 0 then
                lib.notify(src, { type = 'error', description = 'El dueño no tiene plata suficiente.' })
                return false
            end
        end

        if desdeEfectivo > 0 then
            exports.ox_inventory:RemoveItem(ownerSrc, 'money', desdeEfectivo)
        end

        exports['minimal-hud']:actualizarDinero(ownerSrc, ownerCharId)
        lib.notify(ownerSrc, { type = 'inform', description = ('Te cobraron $%s por trabajo en tu vehículo.'):format(money(costo)) })
    else
        local actualizado = MySQL.update.await(
            'UPDATE accounts SET balance = balance - ? WHERE owner = ? AND isDefault = 1 AND balance >= ?',
            { costo, ownerCharId, costo }
        )
        if actualizado == 0 then
            lib.notify(src, { type = 'error', description = 'El dueño (desconectado) no tiene plata suficiente en el banco.' })
            return false
        end
    end

    return true
end

-- ─────────────────────────────────────────────────────────────
-- Reparar vehículo (ox_target)
-- ─────────────────────────────────────────────────────────────
-- AUDITORÍA (2026-07-23): reparar/confirmar cambio solo chequeaban la
-- distancia del lado CLIENTE (ox_target) -- un mecánico en servicio podía
-- disparar el evento directo con cualquier netId, cobrando al dueño desde
-- cualquier parte del mapa sin acercarse al auto real.
local function estaCercaDelVehiculo(src, veh)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - GetEntityCoords(veh)) < 3.0
end

RegisterNetEvent('lrp_mechanic:repararVehiculo')
AddEventHandler('lrp_mechanic:repararVehiculo', function(netId)
    local src = source
    if not esMecanico(src) or not enServicio[src] then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar en servicio para reparar.' })
    end

    local veh = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(veh) then return end
    if not estaCercaDelVehiculo(src, veh) then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar cerca del vehículo.' })
    end

    if not cobrarADueno(src, veh, Config.PrecioReparacion) then return end

    -- Limpia la avería total y los topes de salud de lrp_vehiculodano (si
    -- los había) -- se hace ACÁ server-side porque el statebag no puede
    -- tocarlo ningún cliente (sv_stateBagStrictMode): reparar con mecánico
    -- es el ÚNICO camino para revivir un motor fundido o levantar el tope
    -- de salud persistido (2026-08-02, fix de auditoría).
    Entity(veh).state:set('averiado', nil, true)
    Entity(veh).state:set('capMotor', nil, true)
    Entity(veh).state:set('capBody', nil, true)

    TriggerClientEvent('lrp_mechanic:aplicarReparacion', src, netId)
    lib.notify(src, { type = 'success', description = ('Vehículo reparado. Cobrado: $%s.'):format(money(Config.PrecioReparacion)) })
end)

-- ─────────────────────────────────────────────────────────────
-- Personalizar vehículo (tuning) -- REDISEÑO 2026-07-20: el DUEÑO del auto
-- lo personaliza a su gusto (gratis, en vivo) parado en el taller. Los
-- cambios quedan PENDIENTES por VEHÍCULO (no por quién los pidió, porque
-- ahora lo pide el dueño, no un mecánico) hasta que un mecánico en
-- servicio se acerca y confirma cada uno por separado (animación + barra),
-- momento en el que recién se cobra de verdad -- al dueño, y el dinero va
-- a la cuenta del GRUPO `mechanic` (empresa), no al mecánico personal.
-- ─────────────────────────────────────────────────────────────

-- [netId] = { ownerCharId = X, items = { [clave] = {etiqueta, precio} } }
-- `clave` identifica el CASILLERO que se está tocando (Motor, Frenos, Rin,
-- Color primario, etc.) -- si el dueño prueba varios valores del mismo
-- casillero antes de decidirse, el último pisa al anterior en vez de
-- sumarse como un ítem aparte (bug reportado 2026-07-20: "si le doy clic a
-- 3 frenos me cobra los 3").
local pendientesPorVehiculo = {}

-- Precio de un cambio puntual: si es una pieza de Rendimiento (accion=='mod'
-- y el tipo tiene precios en Config.PreciosRendimiento), usa el precio REAL
-- de ese nivel ("de fábrica" / -1 es gratis). Cualquier otro cambio
-- (carrocería, color, rueda, luces, etc.) sigue con el precio plano de
-- siempre (Config.PrecioTuning).
local function precioDelCambio(accion, valores)
    if accion == 'mod' then
        local tipo, nuevoValor = valores[1], valores[2]
        local precios = Config.PreciosRendimiento[tipo]
        if precios then
            return (nuevoValor >= 0 and precios[nuevoValor + 1]) or 0
        end
    end
    return Config.PrecioTuning
end

-- Identifica el CASILLERO que cambia -- 'mod' y 'color' se reusan para
-- varios tipos distintos (motor/frenos/etc, primario/secundario/etc), así
-- que necesitan el tipo/slot en la clave para no pisarse entre sí. El
-- resto de acciones (rueda, vidrio, patente, livery, neon_toggle,
-- xenon_color, etc.) ya son nombres únicos por casillero de por sí.
local function claveDelCambio(accion, valores)
    if accion == 'mod' then
        return 'mod_' .. tostring(valores[1])
    elseif accion == 'color' then
        return 'color_' .. tostring(valores[1])
    end
    return accion
end

-- true si `src` es el dueño REGISTRADO del vehículo (lrp_vehicles por
-- placa) -- devuelve también el charId del dueño para no consultarlo de
-- nuevo después.
local function esDuenoDelVehiculo(src, veh)
    local placa = GetVehicleNumberPlateText(veh):gsub('%s+', '')
    local fila  = MySQL.query.await('SELECT character_id FROM lrp_vehicles WHERE plate = ?', { placa })
    local ownerCharId = fila and fila[1] and fila[1].character_id
    if not ownerCharId then return false, nil end

    local player = Ox.GetPlayer(src)
    return player ~= nil and player.charId == ownerCharId, ownerCharId
end

-- Placas registradas a nombre del jugador -- el cliente las cachea para
-- decidir en el momento (sin ping a cada rato) si mostrar o no la opción
-- "Personalizar mi vehículo" del ox_target sobre un auto puntual (pedido
-- 2026-07-20: que no aparezca ese menú en autos de NPC).
lib.callback.register('lrp_mechanic:obtenerMisPlacas', function(src)
    local player = Ox.GetPlayer(src)
    if not player then return {} end

    local filas = MySQL.query.await('SELECT plate FROM lrp_vehicles WHERE character_id = ?', { player.charId })
    local placas = {}
    for _, fila in ipairs(filas or {}) do
        placas[fila.plate] = true
    end
    return placas
end)

-- 2026-08-07: el AUTO (no el jugador) tiene que estar parado dentro de
-- una de las celdas puntuales del taller -- ya no una zona genérica.
local function enCeldaDeTaller(veh)
    local coords = GetEntityCoords(veh)
    for _, celda in ipairs(Config.CeldasTaller) do
        if #(coords - vec3(celda.x, celda.y, celda.z)) <= Config.RadioCelda then
            return true
        end
    end
    return false
end

-- El DUEÑO (cualquier jugador, no hace falta ser mecánico) prueba un cambio
-- sentado como CONDUCTOR de su propio auto, parado en una celda del
-- taller. Se aplica gratis y en vivo, pero queda pendiente de que un
-- mecánico lo revise y facture después. Si el dueño ya confirmó
-- (registro.confirmado), el auto queda BLOQUEADO -- no admite más
-- cambios hasta que la factura se pague o se rechace.
RegisterNetEvent('lrp_mechanic:aplicarModVehiculo')
AddEventHandler('lrp_mechanic:aplicarModVehiculo', function(netId, accion, valores, etiqueta)
    local src = source
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(veh) then return end

    local esDueno, ownerCharId = esDuenoDelVehiculo(src, veh)
    if not esDueno then
        return lib.notify(src, { type = 'error', description = 'Este vehículo no es tuyo.' })
    end
    if GetPedInVehicleSeat(veh, -1) ~= GetPlayerPed(src) then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar sentado como conductor de tu auto.' })
    end
    if not enCeldaDeTaller(veh) then
        return lib.notify(src, { type = 'error', description = 'Tu auto tiene que estar dentro de una celda del taller.' })
    end

    local registro = pendientesPorVehiculo[netId]
    if registro and registro.confirmado then
        return lib.notify(src, { type = 'error', description = 'Ya confirmaste los cambios -- esperá a que el mecánico termine de facturarte.' })
    end
    if not registro then
        registro = { ownerCharId = ownerCharId, items = {}, confirmado = false }
        pendientesPorVehiculo[netId] = registro
    end

    local clave = claveDelCambio(accion, valores)
    registro.items[clave] = { etiqueta = etiqueta or 'Modificación', precio = precioDelCambio(accion, valores) }

    TriggerClientEvent('lrp_mechanic:aplicarMod', src, netId, accion, valores)
end)

-- El DUEÑO cierra la lista y avisa que ya terminó de probar -- bloquea el
-- auto para más cambios hasta que se pague (o se rechace) la factura.
RegisterNetEvent('lrp_mechanic:confirmarCambiosVehiculo')
AddEventHandler('lrp_mechanic:confirmarCambiosVehiculo', function(netId)
    local src = source
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(veh) then return end

    local esDueno = esDuenoDelVehiculo(src, veh)
    if not esDueno then return end

    local registro = pendientesPorVehiculo[netId]
    if not registro or not next(registro.items) then
        return lib.notify(src, { type = 'error', description = 'No hay ningún cambio para confirmar.' })
    end
    if registro.confirmado then
        return lib.notify(src, { type = 'inform', description = 'Ya habías confirmado -- esperá a que el mecánico termine.' })
    end

    registro.confirmado = true
    lib.notify(src, { type = 'success', description = 'Cambios confirmados. Un mecánico se va a acercar a revisarlos y facturarte.' })
end)

-- El DUEÑO consulta esto al abrir el menú de personalizar -- para saber
-- si mostrar el botón "Confirmar cambios" (hay pendientes sin confirmar
-- de una sesión anterior, ej. si cerró el menú sin confirmar y volvió).
lib.callback.register('lrp_mechanic:tieneCambiosSinConfirmar', function(src, netId)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(veh) then return false end
    if not esDuenoDelVehiculo(src, veh) then return false end

    local registro = pendientesPorVehiculo[netId]
    return registro ~= nil and next(registro.items) ~= nil and not registro.confirmado
end)

-- Lista de cambios pendientes de un vehículo -- la pide el cliente del
-- mecánico al apuntar con ox_target. Solo devuelve la lista real si el
-- DUEÑO ya confirmó -- antes de eso el mecánico no puede tocar nada.
lib.callback.register('lrp_mechanic:obtenerPendientes', function(src, netId)
    if not esMecanico(src) or not enServicio[src] then
        return { confirmado = false, motivo = 'Tenés que estar en servicio.', items = {} }
    end

    local registro = pendientesPorVehiculo[netId]
    if not registro or not next(registro.items) then
        return { confirmado = false, motivo = 'Este vehículo no tiene modificaciones pendientes.', items = {} }
    end
    if not registro.confirmado then
        return { confirmado = false, motivo = 'El dueño todavía no confirmó los cambios.', items = {} }
    end

    local lista = {}
    for id, item in pairs(registro.items) do
        table.insert(lista, { id = id, etiqueta = item.etiqueta, precio = item.precio })
    end
    return { confirmado = true, items = lista }
end)

-- El mecánico ya revisó todos los cambios (uno por uno, del lado
-- cliente) y le manda UNA sola factura por el total al DUEÑO -- que
-- tiene que estar cerca para recibirla (mismo Config.Factura.distancia
-- que la factura manual). Cuando el dueño la pague (ver responderFactura
-- más abajo, que ya maneja las facturas manuales) recién ahí se limpia
-- pendientesPorVehiculo -- hasta ese momento el auto NO se puede guardar
-- en el garaje (exports('tienePendientes', ...) sigue en true).
RegisterNetEvent('lrp_mechanic:enviarFacturaVehiculo')
AddEventHandler('lrp_mechanic:enviarFacturaVehiculo', function(netId)
    local src = source
    if not esMecanico(src) or not enServicio[src] then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar en servicio.' })
    end

    local veh = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(veh) then return end
    if not estaCercaDelVehiculo(src, veh) then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar cerca del vehículo.' })
    end

    local registro = pendientesPorVehiculo[netId]
    if not registro or not registro.confirmado or not next(registro.items) then
        return lib.notify(src, { type = 'error', description = 'No hay modificaciones confirmadas para facturar.' })
    end

    local total    = 0
    local cantidad = 0
    for _, item in pairs(registro.items) do
        total    = total + item.precio
        cantidad = cantidad + 1
    end

    if total <= 0 then
        -- Todo "de fábrica"/gratis -- no hace falta cobrar nada, cerrar directo.
        pendientesPorVehiculo[netId] = nil
        return lib.notify(src, { type = 'success', description = 'Sin costo -- cambios cerrados.' })
    end

    local ownerSrc = sourcePorCharId(registro.ownerCharId)
    if not ownerSrc then
        return lib.notify(src, { type = 'error', description = 'El dueño del vehículo no está conectado.' })
    end
    if not estaCercaDelJugador(src, ownerSrc) then
        return lib.notify(src, { type = 'error', description = 'El dueño tiene que estar cerca tuyo para recibir la factura.' })
    end

    local facturaId  = proximaFacturaId
    proximaFacturaId = proximaFacturaId + 1

    facturas[facturaId] = {
        targetId    = ownerSrc,
        mecanicoSrc = src,
        monto       = total,
        descripcion = ('Personalización de vehículo (%d cambio%s)'):format(cantidad, cantidad > 1 and 's' or ''),
        netId       = netId,
    }

    TriggerClientEvent('lrp_mechanic:recibirFactura', ownerSrc, facturaId, facturas[facturaId].descripcion, total, GetPlayerName(src))
    lib.notify(src, { type = 'success', description = 'Factura enviada, esperando que el cliente pague.' })
end)

-- Export para que lrp_garages (y cualquier otro sistema que persista
-- vehículos) chequee ANTES de guardar si un auto tiene modificaciones
-- puestas pero todavía sin confirmar/cobrar -- sin esto, un jugador podría
-- ponerse mods caros y guardar el auto en el garaje antes de que un
-- mecánico llegue a cobrar, quedando modificado gratis para siempre.
exports('tienePendientes', function(netId)
    local registro = pendientesPorVehiculo[netId]
    if not registro then return false end
    return next(registro.items) ~= nil
end)

-- ─────────────────────────────────────────────────────────────
-- Factura manual (2026-08-07) -- un mecánico en servicio (Mecánico o
-- Jefe de Mecánica, cualquiera de los dos rangos) le manda una factura a
-- un jugador cercano con un monto libre + descripción -- para mano de
-- obra que no tiene un precio fijo ya tarifado arriba (reparación,
-- tuning). El jugador decide: rechazar, o aceptar y elegir CÓMO paga
-- (efectivo/transferencia) -- el cobro se valida y aplica acá, nunca
-- confiando en el cliente. TODA la plata cobrada va a la cuenta
-- COMPARTIDA del grupo 'mechanic' (empresa) -- nunca al mecánico
-- personal -- misma cuenta que ya usan las personalizaciones. Solo el
-- Jefe de Mecánica (rango 2, ver bancoTaller más abajo) puede
-- administrar esa plata.
-- ─────────────────────────────────────────────────────────────
-- Cooldown (2026-08-09, auditoría de seguridad): no había ningún límite
-- de frecuencia -- un mecánico en servicio podía mandar facturas sin
-- parar a cualquier jugador cercano (no roba plata sola, el cliente
-- tiene que aceptar y pagar, pero era spam puro). 5s entre facturas de
-- un mismo mecánico alcanza para frenar el spam sin molestar el uso normal.
local ultimaFactura = {} -- [src] = GetGameTimer() de la última factura mandada
local COOLDOWN_FACTURA_MS = 5000

RegisterNetEvent('lrp_mechanic:enviarFactura')
AddEventHandler('lrp_mechanic:enviarFactura', function(targetId, monto, descripcion)
    local src = source
    if not esMecanico(src) or not enServicio[src] then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar en servicio para facturar.' })
    end

    local ultima = ultimaFactura[src]
    if ultima and (GetGameTimer() - ultima) < COOLDOWN_FACTURA_MS then
        return lib.notify(src, { type = 'error', description = 'Esperá un momento antes de mandar otra factura.' })
    end

    targetId = tonumber(targetId)
    monto    = tonumber(monto)
    if not targetId or not GetPlayerName(targetId) or targetId == src then
        return lib.notify(src, { type = 'error', description = 'Cliente inválido.' })
    end
    if not monto or monto <= 0 or monto > Config.Factura.montoMax then
        return lib.notify(src, { type = 'error', description = ('Monto inválido (máximo $%s).'):format(money(Config.Factura.montoMax)) })
    end
    if not estaCercaDelJugador(src, targetId) then
        return lib.notify(src, { type = 'error', description = 'Tenés que estar cerca del cliente.' })
    end

    ultimaFactura[src] = GetGameTimer()

    local facturaId  = proximaFacturaId
    proximaFacturaId = proximaFacturaId + 1

    facturas[facturaId] = {
        targetId    = targetId,
        mecanicoSrc = src,
        monto       = monto,
        descripcion = (descripcion and descripcion ~= '') and descripcion or 'Servicio de taller',
    }

    TriggerClientEvent('lrp_mechanic:recibirFactura', targetId, facturaId, facturas[facturaId].descripcion, monto, GetPlayerName(src))
    lib.notify(src, { type = 'success', description = 'Factura enviada, esperando respuesta.' })
end)

AddEventHandler('playerDropped', function()
    local src = source
    for id, f in pairs(facturas) do
        if f.targetId == src or f.mecanicoSrc == src then
            facturas[id] = nil
        end
    end
end)

RegisterNetEvent('lrp_mechanic:responderFactura')
AddEventHandler('lrp_mechanic:responderFactura', function(facturaId, respuesta, metodo)
    local src = source
    local f   = facturas[facturaId]
    if not f or f.targetId ~= src then return end

    if respuesta == 'rechazar' then
        facturas[facturaId] = nil
        -- Si era la factura de una personalización de vehículo, DESBLOQUEA
        -- el auto (confirmado = false) en vez de dejarlo trabado para
        -- siempre -- el dueño puede volver a probar/confirmar cambios.
        if f.netId and pendientesPorVehiculo[f.netId] then
            pendientesPorVehiculo[f.netId].confirmado = false
        end
        lib.notify(src, { type = 'inform', description = 'Rechazaste la factura.' })
        if GetPlayerName(f.mecanicoSrc) then
            lib.notify(f.mecanicoSrc, { type = 'error', description = 'Te rechazaron la factura.' })
        end
        return
    end

    if respuesta ~= 'aceptar' or (metodo ~= 'efectivo' and metodo ~= 'transferencia') then return end

    local player = Ox.GetPlayer(src)
    if not player then return end

    if metodo == 'efectivo' then
        local pagado = exports.ox_inventory:RemoveItem(src, 'money', f.monto)
        if not pagado then
            return lib.notify(src, { type = 'error', description = 'No tenés suficiente efectivo.' })
        end
    else
        local actualizado = MySQL.update.await(
            'UPDATE accounts SET balance = balance - ? WHERE owner = ? AND isDefault = 1 AND balance >= ?',
            { f.monto, player.charId, f.monto }
        )
        if actualizado == 0 then
            return lib.notify(src, { type = 'error', description = 'No tenés suficiente saldo en el banco.' })
        end
    end

    facturas[facturaId] = nil
    exports['minimal-hud']:actualizarDinero(src, player.charId)

    local cuenta = Ox.GetGroupAccount('mechanic')
    if cuenta then
        cuenta:addBalance({ amount = f.monto, message = 'Factura: ' .. f.descripcion })
    end

    -- Factura de personalización pagada -- los cambios ya quedaron
    -- puestos en el auto en vivo mientras el dueño los probaba, así que
    -- acá no hay que reaplicar nada: solo cerrar el registro (esto es lo
    -- que destraba tienePendientes/lrp_garages).
    if f.netId then
        pendientesPorVehiculo[f.netId] = nil
    end

    lib.notify(src, { type = 'success', description = ('Pagaste $%s (%s).'):format(money(f.monto), metodo) })
    if GetPlayerName(f.mecanicoSrc) then
        lib.notify(f.mecanicoSrc, { type = 'success', description = ('Te pagaron $%s (%s).'):format(money(f.monto), metodo) })
    end
end)

-- Banco del taller -- movido por completo a server/jefe.lua (2026-08-09,
-- auditoría de seguridad: este bloque de acá y el de jefe.lua registraban
-- el MISMO evento 'lrp_mechanic:retirarTaller' -- como los dos son
-- server_scripts del mismo recurso, los DOS corrían por cada retiro,
-- acreditando el monto DOBLE al banco personal del Jefe mientras la
-- cuenta del taller se descontaba doble también. Bug real de duplicación
-- de plata en producción. Se dejó la versión de jefe.lua (usa esJefe(),
-- ya validado) y se sacó esta copia vieja entera.
