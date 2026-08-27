-- ─────────────────────────────────────────────────────────────
-- Export de distancia real -- usado por el parche de ox_inventory
-- (modules/shops/server.lua) para bloquear la compra en la tienda
-- 'BolsaPlastica' si el jugador no está de verdad cerca del NPC (Config.
-- Puntos). Sin esto, como el shop no tiene 'locations', se podía abrir y
-- comprar desde CUALQUIER parte del mapa (auditoría de seguridad
-- 2026-08-05, mismo hueco que 'lrp_armas_ilegales').
-- ─────────────────────────────────────────────────────────────
local function estaCerca(source)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end
    local coords = GetEntityCoords(ped)

    for _, punto in ipairs(Config.Puntos) do
        if #(coords - vector3(punto.x, punto.y, punto.z)) <= (Config.RadioInteraccion + 2.0) then
            return true
        end
    end
    return false
end

exports('estaCerca', estaCerca)
