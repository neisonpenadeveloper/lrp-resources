-- ─────────────────────────────────────────────────────────────
-- Sin radio de vehículo por defecto para NADIE. Cada jugador apaga la
-- radio del vehículo en el que se sube apenas entra (SetVehicleRadioEnabled
-- la deshabilita de verdad, no solo la pone en "OFF" -- así no se puede
-- volver a prender con la rueda de radio).
-- ─────────────────────────────────────────────────────────────

local ultimoVehiculo = nil

CreateThread(function()
    while true do
        Wait(500)

        local veh = GetVehiclePedIsIn(PlayerPedId(), false)
        if veh ~= 0 then
            if veh ~= ultimoVehiculo then
                SetVehicleRadioEnabled(veh, false)
                ultimoVehiculo = veh
            end
        else
            ultimoVehiculo = nil
        end
    end
end)
