local enServicio = {}  -- [source] = true
local ultimoPago = {}  -- [source] = os.time() del último pago de sueldo

-- Contador global de EMS en servicio -- mismo patrón que
-- GlobalState.policiasEnServicio (lrp_police), lo lee el HUD para mostrar
-- "EMS disponibles".
GlobalState.emsEnServicio = 0

local function money(monto) return exports['lrp_core']:formatearDinero(monto) end

local function esEms(source)
    local player = Ox.GetPlayer(source)
    if not player then return nil end
    return (player.getGroup('ems') or 0) > 0 and player or nil
end

exports('estaEnServicio', function(src)
    if not enServicio[src] then return false end
    local player = Ox.GetPlayer(src)
    return player ~= nil and (player.getGroup('ems') or 0) > 0
end)

-- Saca a un paramédico YA CONECTADO de servicio a la fuerza -- mismo
-- patrón que lrp_police/lrp_mechanic (llamado por /setjob si le asignan
-- otro trabajo mientras estaba de turno).
local function forzarSalidaServicio(src)
    if not enServicio[src] then return end
    enServicio[src] = nil
    ultimoPago[src] = nil
    GlobalState.emsEnServicio = math.max(0, GlobalState.emsEnServicio - 1)
    TriggerClientEvent('lrp_ems:salirServicio', src)
end
exports('forzarSalidaServicio', forzarSalidaServicio)

MySQL.ready(function()
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS lrp_ems_uniforme_estandar (
            id         TINYINT UNSIGNED NOT NULL PRIMARY KEY DEFAULT 1,
            appearance LONGTEXT NOT NULL DEFAULT '{}'
        )
    ]])
end)

-- ─────────────────────────────────────────────────────────────
-- Entrar/salir de servicio (casillero del hospital)
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_ems:toggleServicio')
AddEventHandler('lrp_ems:toggleServicio', function()
    local src = source
    if not esEms(src) then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'No sos paramédico.' })
    end

    if enServicio[src] then
        forzarSalidaServicio(src)
    else
        enServicio[src] = true
        ultimoPago[src] = os.time()
        GlobalState.emsEnServicio = GlobalState.emsEnServicio + 1

        local result = MySQL.query.await('SELECT appearance FROM lrp_ems_uniforme_estandar WHERE id = 1')
        local apariencia = {}
        if result and result[1] then
            apariencia = json.decode(result[1].appearance) or {}
        end

        TriggerClientEvent('lrp_ems:autorizarServicio', src, apariencia)
    end
end)

-- Guardar uniforme estándar -- restringido a admins, mismo patrón que
-- lrp_mechanic (todavía no hay rangos con permiso propio de "jefe").
RegisterNetEvent('lrp_ems:guardarUniforme')
AddEventHandler('lrp_ems:guardarUniforme', function(apariencia)
    local src   = source
    local admin = Ox.GetPlayer(src)
    if not admin or (admin.getGroup('admin') or 0) <= 0 then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Solo un admin puede definir el uniforme estándar.' })
    end

    local codificada = json.encode(apariencia)
    MySQL.query(
        'INSERT INTO lrp_ems_uniforme_estandar (id, appearance) VALUES (1, ?) ON DUPLICATE KEY UPDATE appearance = ?',
        { codificada, codificada }
    )

    TriggerClientEvent('ox_lib:notify', src, { type = 'success', description = 'Uniforme estándar de EMS actualizado.' })
end)

-- Decrementa el contador si el paramédico se desconecta estando de turno
-- (mismo patrón que lrp_police).
AddEventHandler('playerDropped', function()
    local src = source
    if enServicio[src] then
        GlobalState.emsEnServicio = math.max(0, GlobalState.emsEnServicio - 1)
    end
    enServicio[src] = nil
    ultimoPago[src] = nil
end)

-- ─────────────────────────────────────────────────────────────
-- Pago de sueldo automático mientras está en servicio
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(60000)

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
                    TriggerClientEvent('lrp_ems:pagarSalario', src, Config.Salario.monto, Config.Salario.intervalo)
                    exports['minimal-hud']:actualizarDinero(src, player.charId)
                end
            end
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Reanimar -- GRATIS (atención de emergencia). Solo funciona sobre alguien
-- realmente "desangrándose" (state isDead de ox_core). Dispara el gancho
-- agregado a mano en ox_core/dist/client.js (lrp_ems:reanimarAhora) que
-- corta el sangrado antes de que se cumplan los 5 minutos.
-- ─────────────────────────────────────────────────────────────
-- AUDITORÍA (2026-07-23): reanimar/curar solo chequeaban la distancia del
-- lado CLIENTE (ox_target ni muestra la opción si estás lejos) -- un EMS
-- en servicio podía disparar el evento directo desde cualquier parte del
-- mapa, "salvando" gente a kilómetros sin exponerse a nada.
local function estaCercaDelPaciente(src, targetId)
    local pedSrc    = GetPlayerPed(src)
    local pedTarget = GetPlayerPed(targetId)
    if not pedSrc or pedSrc == 0 or not pedTarget or pedTarget == 0 then return false end
    return #(GetEntityCoords(pedSrc) - GetEntityCoords(pedTarget)) < Config.DistanciaAccion
end

RegisterNetEvent('lrp_ems:reanimar')
AddEventHandler('lrp_ems:reanimar', function(targetId)
    local src = source
    if not esEms(src) or not enServicio[src] then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Tenés que estar en servicio para reanimar.' })
    end

    targetId = tonumber(targetId)
    if not targetId or not Player(targetId).state.isDead then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Esa persona no está desangrándose.' })
    end
    if not estaCercaDelPaciente(src, targetId) then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Tenés que estar cerca del paciente.' })
    end

    TriggerClientEvent('lrp_ems:reanimarAhora', targetId)
    TriggerClientEvent('ox_lib:notify', src, { type = 'success', description = 'Reanimaste al paciente.' })
end)

-- ─────────────────────────────────────────────────────────────
-- Se agotó el tiempo de sangrado sin que nadie reanimara -- lo dispara el
-- gancho agregado a mano en ox_core/dist/client.js (modo "hospital" de
-- ClearDeath). Pierde todo lo que llevaba en el inventario.
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_ems:desangradoSinAyuda')
AddEventHandler('lrp_ems:desangradoSinAyuda', function()
    local src = source

    -- CRÍTICO: sin este chequeo, cualquier jugador podía disparar este
    -- evento directo (consola/trainer) para desesposarse solo al instante,
    -- sin llave ni policía -- el evento solo debía dispararse desde el
    -- gancho de ox_core/dist/client.js al agotarse el sangrado real, pero
    -- un RegisterNetEvent lo puede llamar CUALQUIER cliente en cualquier
    -- momento si no se valida el estado real acá.
    if not Player(src).state.isDead then return end

    exports.ox_inventory:ClearInventory(src)

    -- Si llegaba esposado, en el hospital ya no tiene sentido que lo siga
    -- estando -- no hay ningún policía ahí que lo esté custodiando.
    exports.lrp_police:liberarEsposas(src)

    TriggerClientEvent('ox_lib:notify', src, {
        type        = 'error',
        title       = 'Perdiste tu inventario',
        description = 'Te desangraste hasta morir sin ayuda médica -- perdiste todo lo que llevabas encima.',
        duration    = 10000,
    })
end)

-- ─────────────────────────────────────────────────────────────
-- Curar heridas -- cobra al paciente (efectivo primero, banco después),
-- mismo criterio de cobro que usa lrp_mechanic para reparar. Solo tiene
-- sentido si NO está en el estado de sangrado (para eso está Reanimar,
-- gratis).
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_ems:curar')
AddEventHandler('lrp_ems:curar', function(targetId)
    local src = source
    if not esEms(src) or not enServicio[src] then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Tenés que estar en servicio para curar.' })
    end

    targetId = tonumber(targetId)
    local targetPlayer = targetId and Ox.GetPlayer(targetId)
    if not targetId or not targetPlayer then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Jugador no encontrado.' })
    end
    if Player(targetId).state.isDead then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Esa persona está desangrándose -- usá Reanimar en vez de Curar.' })
    end
    if not estaCercaDelPaciente(src, targetId) then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Tenés que estar cerca del paciente.' })
    end

    local costo     = Config.PrecioCurar
    local efectivo  = exports.ox_inventory:GetItemCount(targetId, 'money')
    local desdeEfec = math.min(efectivo, costo)
    local desdeBanc = costo - desdeEfec

    if desdeBanc > 0 then
        local actualizado = MySQL.update.await(
            'UPDATE accounts SET balance = balance - ? WHERE owner = ? AND isDefault = 1 AND balance >= ?',
            { desdeBanc, targetPlayer.charId, desdeBanc }
        )
        if actualizado == 0 then
            return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'El paciente no tiene plata suficiente.' })
        end
    end
    -- Chequear que el cobro en efectivo realmente se haya hecho (mismo
    -- criterio que lrp_garages al regresar un vehículo) -- sin esto, si el
    -- paciente gastó esa plata en el instante entre el GetItemCount de
    -- arriba y este RemoveItem, la cura igual se aplicaba habiendo cobrado
    -- de menos.
    if desdeEfec > 0 then
        local cobrado = exports.ox_inventory:RemoveItem(targetId, 'money', desdeEfec)
        if not cobrado then
            if desdeBanc > 0 then
                MySQL.update('UPDATE accounts SET balance = balance + ? WHERE owner = ? AND isDefault = 1', { desdeBanc, targetPlayer.charId })
            end
            return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'No se pudo cobrar al paciente. Probá de nuevo.' })
        end
    end

    exports['minimal-hud']:actualizarDinero(targetId, targetPlayer.charId)
    TriggerClientEvent('lrp_ems:aplicarCura', targetId)
    TriggerClientEvent('ox_lib:notify', targetId, { type = 'inform', description = ('Te cobraron $%s por atención médica.'):format(money(costo)) })
    TriggerClientEvent('ox_lib:notify', src, { type = 'success', description = ('Curaste al paciente. Cobrado: $%s.'):format(money(costo)) })
end)
