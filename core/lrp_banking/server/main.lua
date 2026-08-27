-- Cooldown por jugador para evitar spam de transacciones (ms)
local COOLDOWN_MS  = 3000
local MONTO_MAX    = 1000000
local cooldowns    = {}

local function validarMonto(monto)
    return type(monto) == 'number'
        and monto == math.floor(monto)  -- debe ser entero
        and monto >= 1
        and monto <= MONTO_MAX
end

local function tieneCooldown(src)
    local ahora = GetGameTimer()
    if cooldowns[src] and ahora < cooldowns[src] then
        lib.notify(src, { type = 'error', description = 'Espera antes de realizar otra transacción.' })
        return true
    end
    cooldowns[src] = ahora + COOLDOWN_MS
    return false
end

AddEventHandler('playerDropped', function()
    cooldowns[source] = nil
end)

local function actualizarHUD(src, charId)
    local p = promise.new()
    exports['oxmysql']:query(
        'SELECT balance FROM accounts WHERE owner = ? AND isDefault = 1',
        { charId },
        function(result) p:resolve(result) end
    )
    local resultado = Citizen.Await(p)
    local bank = resultado and resultado[1] and math.floor(resultado[1].balance or 0) or 0
    local cash = math.floor(exports.ox_inventory:GetItemCount(src, 'money') or 0)
    TriggerClientEvent('minimal-hud:setMoney', src, cash, bank)
end

-- ─────────────────────────────────────────────────────────────
-- Callback: saldo actual
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_banking:getSaldo', function(source)
    local player = Ox.GetPlayer(source)
    if not player then return nil end

    local p = promise.new()
    exports['oxmysql']:query(
        'SELECT balance FROM accounts WHERE owner = ? AND isDefault = 1',
        { player.charId },
        function(result) p:resolve(result) end
    )
    local resultado = Citizen.Await(p)
    return resultado and resultado[1] and resultado[1].balance or 0
end)

-- ─────────────────────────────────────────────────────────────
-- Depositar efectivo → banco
-- RemoveItem es atómico en ox_inventory: si falla, no se deposita
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_banking:depositar')
AddEventHandler('lrp_banking:depositar', function(monto)
    local src = source
    if tieneCooldown(src) then return end

    local player = Ox.GetPlayer(src)
    if not player then return end

    if not validarMonto(monto) then
        return lib.notify(src, { type = 'error', description = 'Monto inválido.' })
    end

    local exito = exports.ox_inventory:RemoveItem(src, 'money', monto)
    if not exito then
        return lib.notify(src, { type = 'error', description = 'No tienes suficiente efectivo.' })
    end

    local p = promise.new()
    exports['oxmysql']:query(
        'UPDATE accounts SET balance = balance + ? WHERE owner = ? AND isDefault = 1',
        { monto, player.charId },
        function(result) p:resolve(result) end
    )
    Citizen.Await(p)

    actualizarHUD(src, player.charId)
    lib.notify(src, {
        type        = 'success',
        title       = 'Depósito exitoso',
        description = ('$%s depositados en tu cuenta.'):format(exports['lrp_core']:formatearDinero(monto)),
    })
end)

-- ─────────────────────────────────────────────────────────────
-- Retirar efectivo ← banco
-- UPDATE atómico con AND balance >= ?: evita race condition de
-- duplicación de dinero cuando dos eventos se disparan simultáneo
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_banking:retirar')
AddEventHandler('lrp_banking:retirar', function(monto)
    local src = source
    if tieneCooldown(src) then return end

    local player = Ox.GetPlayer(src)
    if not player then return end

    if not validarMonto(monto) then
        return lib.notify(src, { type = 'error', description = 'Monto inválido.' })
    end

    local p = promise.new()
    exports['oxmysql']:query(
        'UPDATE accounts SET balance = balance - ? WHERE owner = ? AND isDefault = 1 AND balance >= ?',
        { monto, player.charId, monto },
        function(result) p:resolve(result) end
    )
    local result = Citizen.Await(p)

    if not result or result.affectedRows == 0 then
        return lib.notify(src, { type = 'error', description = 'Saldo insuficiente en tu cuenta.' })
    end

    exports.ox_inventory:AddItem(src, 'money', monto)

    actualizarHUD(src, player.charId)
    lib.notify(src, {
        type        = 'success',
        title       = 'Retiro exitoso',
        description = ('$%s retirados a tu efectivo.'):format(exports['lrp_core']:formatearDinero(monto)),
    })
end)
