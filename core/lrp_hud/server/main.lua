-- Usar evento server-side garantiza que Ox.GetPlayer ya existe
AddEventHandler('ox:playerLoaded', function(src, userId, charId)
    local player = Ox.GetPlayer(src)
    if not player then return end

    local cash = 0
    local result = MySQL.query.await(
        'SELECT balance FROM accounts WHERE owner = ? AND name = "cash" LIMIT 1',
        { tostring(charId) }
    )
    if result and result[1] then
        cash = math.floor(result[1].balance or 0)
    end

    TriggerClientEvent('lrp_hud:recibirDatos', src, {
        id     = src,
        dinero = cash,
    })
end)

-- Cualquier recurso puede actualizar el dinero en el HUD
RegisterNetEvent('lrp_hud:setDinero')
AddEventHandler('lrp_hud:setDinero', function(monto)
    TriggerClientEvent('lrp_hud:recibirDatos', source, { dinero = math.floor(monto or 0) })
end)

-- Comando para posicionar el HUD (usa lib.inputDialog, sin conflicto de foco NUI)
lib.addCommand('moverhud', {
    help = 'Mover y guardar posición del HUD',
}, function(source)
    TriggerClientEvent('lrp_hud:abrirMenuPos', source)
end)
