-- ─────────────────────────────────────────────────────────────
-- Robo de cajas registradoras (fase 1 del sistema de robos, 2026-07-23).
-- Toda la validación real (distancia, arma, cooldown, plata) pasa acá --
-- el cliente solo hace el minijuego visual, nunca se confía en lo que
-- reporte por su cuenta.
-- ─────────────────────────────────────────────────────────────

local cooldowns  = {} -- [indice] = GetGameTimer() en el que vuelve a estar disponible
local robando    = {} -- [src] = true mientras tiene un robo en curso (evita doble trigger)
local iniciadoEn = {} -- [src] = GetGameTimer() de cuando arrancó ESTE robo (ver chequeo de tiempo mínimo abajo)

local function estaEnRango(src, indice)
    local coords = Config.Registradoras[indice]
    if not coords then return false end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    -- Margen chico (no 2.0 como otros sistemas) a propósito -- pedido
    -- explícito del usuario: tiene que estar MUY cerca de la caja real,
    -- no poder robar desde afuera de la tienda.
    return #(GetEntityCoords(ped) - coords) < (Config.RadioInteraccion + 0.5)
end

lib.callback.register('lrp_robos:iniciarRobo', function(source, indice)
    local src = source
    indice = tonumber(indice)
    if not indice or not Config.Registradoras[indice] then return false, 'Caja inválida.' end

    if robando[src] then return false, 'Ya estás robando algo.' end
    if not estaEnRango(src, indice) then return false, 'Tenés que estar en la tienda.' end

    local restante = cooldowns[indice]
    if restante and GetGameTimer() < restante then
        local segundos = math.ceil((restante - GetGameTimer()) / 1000)
        return false, ('Esta caja ya fue robada, probá en %ds.'):format(segundos)
    end

    if Config.RequiereArma then
        local arma = exports.ox_inventory:GetCurrentWeapon(src)
        if not arma then return false, 'Necesitás un arma en la mano para robar.' end
    end

    -- El cooldown se marca recién en completarRobo si el robo salió bien
    -- (pedido del usuario, 2026-08-07) -- fallar el minijuego no debe
    -- trabar la caja, solo un robo EXITOSO la deja "vaciada" por un rato.
    robando[src]    = true
    iniciadoEn[src] = GetGameTimer()

    return true
end)

-- La alarma salta recién cuando el jugador YA rompió la caja (ganó el
-- minijuego) y arranca a vaciarla -- no apenas la toca. Exige `robando[src]`
-- (marcado por iniciarRobo de arriba) para que un cliente modificado no
-- pueda disparar avisos falsos sin haber pasado por la validación real.
-- Usa el mismo panel F3 de alertas de lrp_police (export pensado para
-- esto, ya lo usa lrp_drogas) en vez de un blip propio -- así los policías
-- la ven y la marcan en el GPS desde el mismo lugar que el resto.
RegisterNetEvent('lrp_robos:activarAlarma')
AddEventHandler('lrp_robos:activarAlarma', function(indice)
    local src = source
    indice = tonumber(indice)
    if not robando[src] then return end

    local coords = Config.Registradoras[indice]
    if not coords then return end

    exports.lrp_police:enviarAlertaPolicial('Robo en una tienda', coords.x, coords.y, coords.z, '')
end)

-- Tiempo mínimo real entre iniciarRobo y un completarRobo(true) --
-- auditoría de seguridad 2026-08-09: 'exito' lo manda el CLIENTE (el
-- minijuego -- lib.skillCheck -- corre 100% de su lado), así que un
-- cliente modificado podía disparar 'completarRobo(indice, true)' apenas
-- confirmaba iniciarRobo, sin jugar nada, y cobrar igual. El flujo real
-- (client/main.lua) siempre incluye una barra de progreso fija de 10s
-- ("Vaciando la caja...") DESPUÉS de ganar el minijuego -- 8s de margen
-- (bajo el mínimo real de 10s, para tolerar lag) es imposible de cumplir
-- sin haber pasado por ahí de verdad.
local TIEMPO_MINIMO_ROBO_MS = 8000

RegisterNetEvent('lrp_robos:completarRobo')
AddEventHandler('lrp_robos:completarRobo', function(indice, exito)
    local src = source
    indice = tonumber(indice)
    if not robando[src] then return end
    robando[src] = nil

    local inicio = iniciadoEn[src]
    iniciadoEn[src] = nil

    if not exito then return end
    if not estaEnRango(src, indice) then return end -- se alejó/algo raro, no paga
    if not inicio or (GetGameTimer() - inicio) < TIEMPO_MINIMO_ROBO_MS then return end -- muy rápido para ser real

    cooldowns[indice] = GetGameTimer() + (Config.CooldownCaja * 1000)

    local monto = math.random(Config.Recompensa.min, Config.Recompensa.max)
    exports.ox_inventory:AddItem(src, 'money', monto)
    TriggerClientEvent('ox_lib:notify', src, {
        type = 'success', description = ('Robaste $%s de la caja.'):format(monto)
    })
end)

AddEventHandler('playerDropped', function()
    robando[source]    = nil
    iniciadoEn[source] = nil
end)
