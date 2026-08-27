-- ─────────────────────────────────────────────────────────────
-- Lista de armas/munición leída DIRECTO de ox_inventory (no a mano) --
-- así siempre está al día con lo que el server realmente tiene instalado
-- (incluye los packs RichMill/VVS integrados esta sesión).
-- ─────────────────────────────────────────────────────────────
local function listaArmas()
    local items = exports.ox_inventory:Items()
    local armas = {}
    for nombre, datos in pairs(items) do
        -- Las armas quedan guardadas en ox_inventory con el prefijo en
        -- MAYÚSCULA ('WEAPON_...', ver data/weapons.lua) -- a diferencia
        -- de la munición ('ammo-...', en minúscula).
        if nombre:sub(1, 7) == 'WEAPON_' then
            table.insert(armas, { nombre = nombre, label = datos.label or nombre })
        end
    end
    table.sort(armas, function(a, b) return a.label < b.label end)
    return armas
end

local function listaMunicion()
    local items = exports.ox_inventory:Items()
    local municion = {}
    for nombre, datos in pairs(items) do
        if nombre:sub(1, 5) == 'ammo-' then
            table.insert(municion, { nombre = nombre, label = datos.label or nombre })
        end
    end
    table.sort(municion, function(a, b) return a.label < b.label end)
    return municion
end

lib.callback.register('lrp_armeria_test:obtenerArmas', function() return listaArmas() end)
lib.callback.register('lrp_armeria_test:obtenerMunicion', function() return listaMunicion() end)

-- Se valida que el item pedido REALMENTE exista y sea del tipo correcto
-- (arma o munición) -- así un cliente modificado no puede pedir cualquier
-- otro item del inventario (dinero, llaves, etc.) por este mismo camino.
RegisterNetEvent('lrp_armeria_test:darItem')
AddEventHandler('lrp_armeria_test:darItem', function(nombre, esMunicion)
    local src = source
    if type(nombre) ~= 'string' then return end

    local prefijoValido = esMunicion and nombre:sub(1, 5) == 'ammo-' or (not esMunicion and nombre:sub(1, 7) == 'WEAPON_')
    if not prefijoValido then return end

    local item = exports.ox_inventory:Items(nombre)
    if not item then return end

    local cantidad = esMunicion and Config.CantidadMunicion or 1
    exports.ox_inventory:AddItem(src, nombre, cantidad)
    lib.notify(src, { type = 'success', description = ('Recibiste %s.'):format(item.label or nombre) })
end)
