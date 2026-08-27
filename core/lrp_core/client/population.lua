-- ─────────────────────────────────────────────────────────────
-- Control de densidad de población y tráfico
-- GTA resetea los multipliers cada frame → hay que aplicarlos
-- en cada frame o el juego vuelve al valor por defecto (1.0)
-- ─────────────────────────────────────────────────────────────

-- Subido (2026-07-22, pedido del usuario): quería más peatones caminando
-- para el sistema de drogas (venderle a NPCs de la calle) -- si en algún
-- momento se nota mucho impacto de rendimiento con 30+ jugadores reales
-- conectados, bajar DENSIDAD_PEATONES/DENSIDAD_ESCENARIO primero (son los
-- que más CPU/streaming consumen), no el resto.
local DENSIDAD_PEATONES    = 0.65
local DENSIDAD_VEHICULOS   = 0.20
local DENSIDAD_ESTACIONADO = 0.85 -- bajado de 1.0 mientras el server corre en la PC local (server+cliente+BD juntos); subir a 1.0 de nuevo en el VPS
local DENSIDAD_ESCENARIO   = 0.45

CreateThread(function()
    while true do
        Wait(0)
        SetPedDensityMultiplierThisFrame(DENSIDAD_PEATONES)
        SetVehicleDensityMultiplierThisFrame(DENSIDAD_VEHICULOS)
        SetRandomVehicleDensityMultiplierThisFrame(DENSIDAD_VEHICULOS)
        SetParkedVehicleDensityMultiplierThisFrame(DENSIDAD_ESTACIONADO)
        SetScenarioPedDensityMultiplierThisFrame(DENSIDAD_ESCENARIO, DENSIDAD_ESCENARIO)

        -- Evita que el juego siga generando policías ambientales (parados
        -- en escenarios o patrullando solos) -- el rol de policía lo cubren
        -- los jugadores del trabajo lrp_police.
        SetCreateRandomCops(false)
        SetCreateRandomCopsNotOnScenarios(false)
        SetCreateRandomCopsOnScenarios(false)
    end
end)

-- Apaga el sistema de DESPACHO automático del juego (distinto a la
-- población ambiental de arriba) -- sin esto, aunque no haya policías
-- caminando solos, el juego igual manda una ambulancia/bomberos/policía de
-- verdad cuando "presencia" un choque, un muerto, un auto en llamas, etc.
-- 1-15 cubre todos los tipos de despacho conocidos (policía en auto,
-- helicóptero, bomberos, SWAT, ambulancia, motos, retenes...).
CreateThread(function()
    while true do
        for tipo = 1, 15 do
            EnableDispatchService(tipo, false)
        end
        Wait(5000)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Limpieza de NPCs y vehículos de policía/bomberos/EMS AMBIENTALES
-- (los que genera el juego solo, decorativos). Los vehículos REALES
-- de policía/EMS que sacan los jugadores del garaje (lrp_police,
-- lrp_ems) están en RED (NetworkGetEntityIsNetworked = true) y nunca
-- se tocan acá -- solo se borra lo puramente local/ambiental del
-- juego, nunca nada que un jugador esté usando de verdad.
-- ─────────────────────────────────────────────────────────────

local PED_PROHIBIDOS = {
    [GetHashKey('s_m_y_cop_01')]      = true,
    [GetHashKey('s_f_y_cop_01')]      = true,
    [GetHashKey('s_m_y_sheriff_01')]  = true,
    [GetHashKey('s_f_y_sheriff_01')]  = true,
    [GetHashKey('s_m_y_hwaycop_01')]  = true,
    [GetHashKey('s_m_y_swat_01')]     = true,
    [GetHashKey('s_m_m_paramedic_01')] = true,
    [GetHashKey('s_m_y_fireman_01')]  = true,
}

local VEHICULOS_PROHIBIDOS = {
    [GetHashKey('police')]     = true,
    [GetHashKey('police2')]    = true,
    [GetHashKey('police3')]    = true,
    [GetHashKey('police4')]    = true,
    [GetHashKey('policeb')]    = true,
    [GetHashKey('policeold1')] = true,
    [GetHashKey('policeold2')] = true,
    [GetHashKey('policet')]    = true,
    [GetHashKey('sheriff')]    = true,
    [GetHashKey('sheriff2')]   = true,
    [GetHashKey('fbi')]        = true,
    [GetHashKey('fbi2')]       = true,
    [GetHashKey('riot')]       = true,
    [GetHashKey('ambulance')]  = true,
    [GetHashKey('firetruk')]   = true,
}

CreateThread(function()
    while true do
        Wait(3000)

        for _, ped in ipairs(GetGamePool('CPed')) do
            if not IsPedAPlayer(ped) and not NetworkGetEntityIsNetworked(ped) then
                if PED_PROHIBIDOS[GetEntityModel(ped)] then
                    DeleteEntity(ped)
                end
            end
        end

        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if VEHICULOS_PROHIBIDOS[GetEntityModel(veh)] then
                -- A veces el juego "engancha" a la red un vehículo ambiental
                -- apenas un jugador se acerca (moto de policía con un NPC
                -- manejando, por ejemplo) -- NetworkGetEntityIsNetworked ya
                -- no alcanza sola en ese caso. Si el que maneja es un NPC de
                -- la lista prohibida, se borra igual sin importar esa bandera.
                local conductor = GetPedInVehicleSeat(veh, -1)
                local conductorAmbientalProhibido = conductor ~= 0
                    and not IsPedAPlayer(conductor)
                    and PED_PROHIBIDOS[GetEntityModel(conductor)]

                if conductorAmbientalProhibido then
                    DeleteEntity(conductor)
                    DeleteEntity(veh)
                elseif not NetworkGetEntityIsNetworked(veh) then
                    DeleteEntity(veh)
                end
            end
        end
    end
end)
