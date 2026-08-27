-- ─────────────────────────────────────────────────────────────
-- Consumo de combustible -- servidor: valida distancia SIEMPRE acá (nunca
-- confiar en lo que mande el cliente). El precio por paso es FIJO
-- (Config.PrecioPorPaso) a propósito -- ver el comentario en
-- shared/config.lua sobre por qué no se cobra "por litro real".
--
-- Cobro por LOTES (2026-08-09, corregido tras auditoría de seguridad --
-- versión anterior cobraba TODO junto al final, un solo RemoveItem/UPDATE
-- para todo el tanque). Eso dejaba un hueco real: 'finalizarCarga' recorta
-- el cobro a lo que el jugador TENGA en ese momento ("nunca se cobra de
-- más de lo que tiene"), así que gastar/tirar toda la plata mientras el
-- combustible YA se estaba cargando (el cliente aplica el nivel de nafta
-- de a poco, en vivo) dejaba el tanque lleno pagando de menos, hasta
-- gratis. Se cobra cada UMBRAL_LOTE acumulado (en vez de cada paso
-- individual, que eran ~50 avisos de ox_inventory por tanque lleno, o de
-- una sola vez al final, que era el hueco) -- el hueco queda acotado a
-- como mucho UN lote ($UMBRAL_LOTE) en vez de al tanque completo.
-- ─────────────────────────────────────────────────────────────
local UMBRAL_LOTE = 30 -- ~10 pasos con el PrecioPorPaso default ($3) -- pocos avisos, hueco chico

local function estaEnGasolinera(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local pos = GetEntityCoords(ped)
    for _, g in ipairs(Config.Gasolineras) do
        if #(pos - g) < (Config.RadioInteraccion + 2.0) then return true end
    end
    return false
end

-- [src] = { costoAcumulado = number, cobrado = number, metodo = 'efectivo'|'banco' }
-- costoAcumulado = total "cargado" hasta ahora (nafta ya en el tanque).
-- cobrado        = lo que YA se le sacó de verdad (siempre <= costoAcumulado).
local sesiones = {}

-- Freno anti-spam: no es un hueco de plata (cada paso se sigue validando
-- 1 a 1 contra el saldo real), pero evita que un cliente modificado pida
-- pasos mucho más seguido de lo previsto y rompa el ritmo "de a poco".
local ultimoPaso = {}

-- Cobra `monto` de verdad (efectivo o banco). Devuelve cuánto se cobró
-- realmente -- puede ser MENOS que `monto` si el saldo bajó justo en el
-- medio (gastó plata en otra cosa a la vez); nunca se cobra de más de lo
-- que el jugador tiene en ese instante. Con el cobro por lotes de acá
-- arriba, el máximo que se puede perder por esto es UN lote
-- (UMBRAL_LOTE), no el tanque completo.
local function cobrarMonto(source, player, metodo, monto)
    if monto <= 0 then return 0 end

    if metodo == 'efectivo' then
        local plata = exports.ox_inventory:GetItemCount(source, 'money')
        if monto > plata then monto = plata end
        if monto > 0 then
            exports.ox_inventory:RemoveItem(source, 'money', monto)
        end
    else
        local saldo = MySQL.scalar.await(
            'SELECT balance FROM accounts WHERE owner = ? AND isDefault = 1',
            { player.charId }
        ) or 0
        if monto > saldo then monto = saldo end
        if monto > 0 then
            MySQL.update.await(
                'UPDATE accounts SET balance = balance - ? WHERE owner = ? AND isDefault = 1 AND balance >= ?',
                { monto, player.charId, monto }
            )
            pcall(function() exports['minimal-hud']:actualizarDinero(source, player.charId) end)
        end
    end

    return monto
end

lib.callback.register('lrp_gasolina:cargarPaso', function(source, metodo)
    if metodo ~= 'efectivo' and metodo ~= 'banco' then return false end
    if not estaEnGasolinera(source) then return false end

    local ahora = GetGameTimer()
    if ultimoPaso[source] and ahora < ultimoPaso[source] + Config.IntervaloPasoMs - 50 then
        return false
    end
    ultimoPaso[source] = ahora

    local player = Ox.GetPlayer(source)
    if not player then return false end

    local sesion = sesiones[source]
    if not sesion or sesion.metodo ~= metodo then
        sesion = { costoAcumulado = 0, cobrado = 0, metodo = metodo }
        sesiones[source] = sesion
    end

    local costoProyectado = sesion.costoAcumulado + Config.PrecioPorPaso

    local puedePagar
    if metodo == 'efectivo' then
        puedePagar = exports.ox_inventory:GetItemCount(source, 'money') >= costoProyectado
    else
        local saldo = MySQL.scalar.await(
            'SELECT balance FROM accounts WHERE owner = ? AND isDefault = 1',
            { player.charId }
        ) or 0
        puedePagar = saldo >= costoProyectado
    end

    if not puedePagar then return false end

    sesion.costoAcumulado = costoProyectado

    -- Cobro por lote -- si ya se acumuló lo suficiente sin cobrar
    -- todavía, se cobra ESE pedazo de verdad ahora, no se sigue
    -- postergando indefinidamente hasta el final.
    local pendiente = sesion.costoAcumulado - sesion.cobrado
    if pendiente >= UMBRAL_LOTE then
        sesion.cobrado = sesion.cobrado + cobrarMonto(source, player, metodo, pendiente)
    end

    return true
end)

-- Cobra lo que quede pendiente del lote actual (como mucho UMBRAL_LOTE) y
-- cierra la sesión.
local function finalizarCarga(source)
    local sesion = sesiones[source]
    sesiones[source] = nil
    ultimoPaso[source] = nil

    if not sesion then return 0 end

    local pendiente = sesion.costoAcumulado - sesion.cobrado
    if pendiente <= 0 then return sesion.cobrado end

    local player = Ox.GetPlayer(source)
    if not player then return sesion.cobrado end

    sesion.cobrado = sesion.cobrado + cobrarMonto(source, player, sesion.metodo, pendiente)
    return sesion.cobrado
end

lib.callback.register('lrp_gasolina:terminarCarga', function(source)
    return finalizarCarga(source)
end)

-- Si se desconecta a mitad de una carga, igual se le cobra lo acumulado
-- hasta ese momento (best-effort) -- no se le queda debiendo combustible
-- gratis al server por irse en el momento justo.
AddEventHandler('playerDropped', function()
    finalizarCarga(source)
end)
