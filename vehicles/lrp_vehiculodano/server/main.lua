-- ─────────────────────────────────────────────────────────────
-- Daño realista de vehículos -- lado servidor. La marca 'averiado' vive
-- en un statebag puesto ACÁ (sv_stateBagStrictMode impide que un cliente
-- la escriba) -- así nadie puede averiar autos ajenos por evento ni
-- "des-averiar" el suyo sin pasar por el mecánico. La limpieza de la marca
-- la hace lrp_mechanic al reparar (cobro real validado allá).
-- ─────────────────────────────────────────────────────────────

RegisterNetEvent('lrp_vehiculodano:averiar')
AddEventHandler('lrp_vehiculodano:averiar', function(netId)
    local src = source
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end

    -- Solo el que está sentado de CONDUCTOR ahora mismo puede reportar la
    -- avería de ese auto -- evita marcar autos ajenos a distancia.
    if GetPedInVehicleSeat(veh, -1) ~= GetPlayerPed(src) then return end
    if Entity(veh).state.averiado then return end

    Entity(veh).state:set('averiado', true, true)
end)
