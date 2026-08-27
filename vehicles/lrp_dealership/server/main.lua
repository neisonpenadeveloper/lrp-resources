-- ─────────────────────────────────────────────────────────────
-- Concesionario de coches (2026-07-23) -- server-side: valida distancia y
-- plata SIEMPRE acá (nunca confiar en lo que mande el cliente), cobra en
-- efectivo (ítem 'money' de ox_inventory) o banco (tabla 'accounts' de
-- lrp_banking, mismo patrón que lrp_trucker), y da el vehículo insertando
-- directo en 'lrp_vehicles' -- mismo flujo que ya usa /darvehiculo en
-- lrp_garages (placa generada igual, columnas iguales), guardado
-- (stored=1) para retirarlo desde cualquier garage.
-- ─────────────────────────────────────────────────────────────

math.randomseed(os.time())

local function buscarVehiculo(lista, model)
    for _, v in ipairs(lista) do
        if v.model == model then return v end
    end
    return nil
end

-- Nunca confiar en el índice de color que mande el cliente -- se valida
-- contra la misma whitelist de Config.ColoresBasicos, y si no matchea
-- ninguno (manipulado o ausente) cae al primero de la lista por defecto.
local function colorValido(colorIndice)
    for _, c in ipairs(Config.ColoresBasicos) do
        if c.indice == colorIndice then return c.indice end
    end
    return Config.ColoresBasicos[1].indice
end

-- Devuelve el punto (Config.Puntos[i]) donde está parado el jugador, o nil
-- si no está cerca de ninguno -- también determina, sin confiar en el
-- cliente, contra QUÉ catálogo se debe validar la compra (cada punto tiene
-- el suyo propio, ver shared/config.lua).
local function puntoCercano(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local pos = GetEntityCoords(ped)
    for _, p in ipairs(Config.Puntos) do
        if #(pos - p.punto) < (Config.RadioInteraccion + 2.0) then return p end
    end
    return nil
end

local function generarPlaca()
    local letras = 'ABCDEFGHJKLMNPQRSTUVWXYZ'
    local nums   = '0123456789'
    local p = 'LRP'
    for i = 1, 3 do
        local r = math.random(1, #letras)
        p = p .. letras:sub(r, r)
    end
    for i = 1, 2 do
        local r = math.random(1, #nums)
        p = p .. nums:sub(r, r)
    end
    return p
end

lib.callback.register('lrp_dealership:comprar', function(source, model, metodo, colorIndice)
    local punto = puntoCercano(source)
    if not punto then
        return false, 'Tenés que estar en el concesionario.'
    end

    colorIndice = colorValido(colorIndice)

    local vehiculo = buscarVehiculo(punto.vehiculos, model)
    if not vehiculo then
        return false, 'Ese vehículo no existe en el catálogo.'
    end

    local player = Ox.GetPlayer(source)
    if not player then return false, 'Error interno.' end

    if metodo == 'efectivo' then
        local plata = exports.ox_inventory:GetItemCount(source, 'money')
        if plata < vehiculo.precio then
            return false, 'No tenés suficiente efectivo.'
        end
        exports.ox_inventory:RemoveItem(source, 'money', vehiculo.precio)
    elseif metodo == 'banco' then
        local saldo = MySQL.scalar.await(
            'SELECT balance FROM accounts WHERE owner = ? AND isDefault = 1',
            { player.charId }
        ) or 0
        if saldo < vehiculo.precio then
            return false, 'No tenés suficiente saldo en el banco.'
        end
        MySQL.update.await(
            'UPDATE accounts SET balance = balance - ? WHERE owner = ? AND isDefault = 1 AND balance >= ?',
            { vehiculo.precio, player.charId, vehiculo.precio }
        )
        pcall(function() exports['minimal-hud']:actualizarDinero(source, player.charId) end)
    else
        return false, 'Método de pago inválido.'
    end

    local placa = generarPlaca()
    -- El color elegido queda guardado de una en 'mods' (mismo formato que usa
    -- lrp_mechanic/lrp_garages: colorPrimario/colorSecundario por índice de
    -- GTA) -- así no depende de que el jugador pase primero por el mecánico
    -- ni por guardar/sacar del garaje para que el color quede fijo, y
    -- lrp_mechanic lo puede recolorear después sin problema (mismo campo).
    local modsIniciales = json.encode({ colorPrimario = colorIndice, colorSecundario = colorIndice })

    -- stored=0: el auto sale manejable ahí mismo (puntoSalida del punto
    -- usado, en el cliente), no queda guardado -- igual que cualquier otro
    -- vehículo "en la calle" de lrp_garages (se puede guardar o regresar
    -- desde ahí después).
    local ok = pcall(function()
        MySQL.query.await(
            'INSERT INTO lrp_vehicles (character_id, model, plate, label, stored, mods) VALUES (?, ?, ?, ?, 0, ?)',
            { player.charId, vehiculo.model, placa, vehiculo.label, modsIniciales }
        )
    end)

    if not ok then
        -- No se pudo guardar el vehículo (ej. placa duplicada, rarísimo) --
        -- devolver la plata para no cobrarle un auto que nunca recibió.
        if metodo == 'efectivo' then
            exports.ox_inventory:AddItem(source, 'money', vehiculo.precio)
        else
            MySQL.update.await(
                'UPDATE accounts SET balance = balance + ? WHERE owner = ? AND isDefault = 1',
                { vehiculo.precio, player.charId }
            )
            pcall(function() exports['minimal-hud']:actualizarDinero(source, player.charId) end)
        end
        return false, 'Error al registrar el vehículo, se te devolvió el dinero.'
    end

    pcall(function()
        exports['lrp_logs']:logCompra('Compra en el concesionario', ('**%s** compró **%s** por $%d (%s) -- placa %s.')
            :format(GetPlayerName(source), vehiculo.label, vehiculo.precio, metodo, placa))
    end)

    -- BUG corregido (2026-08-07): el auto sale DIRECTO a la calle
    -- (stored=0), sin pasar por "sacar del garaje" -- que es el único
    -- lugar que entregaba la llave. Sin esto, un auto recién comprado no
    -- tenía llave hasta guardarlo y volver a sacarlo una vez.
    pcall(function() exports['lrp_garages']:entregarLlave(source, placa, vehiculo.model) end)

    return true, nil, vehiculo.model, placa, colorIndice
end)
