-- ─────────────────────────────────────────────────────────────
-- Daño por caída propio, inmune al bug de "cancelar animación": el daño
-- nativo de GTA depende de que la animación de aterrizaje/ragdoll termine
-- de reproducirse -- si el jugador la corta justo antes de tocar el piso
-- (bindeando una tecla, ej. el selector de armas 1-8), el juego nunca "ve"
-- el golpe contra el suelo y el daño no se aplica, salvándose de una
-- caída que debería matarlo o herirlo grave. Acá se mide la altura real
-- caída con la física del personaje (IsEntityInAir), sin depender para
-- nada de qué animación se esté reproduciendo -- cancelarla no cambia en
-- nada el cálculo de daño.
-- ─────────────────────────────────────────────────────────────

local cargado = false

AddEventHandler('ox:playerLoaded', function() cargado = true end)
AddEventHandler('ox:playerLogout', function() cargado = false end)

local enElAire     = false
local alturaInicio = 0.0

-- Umbrales calcados del daño nativo de GTA: caídas cortas (bajar de un
-- auto, saltar un escalón) no duelen nada; recién a partir de un 2do piso
-- empieza a doler, y una caída de un edificio alto mata.
local ALTURA_SEGURA = 6.0   -- metros: por debajo de esto, sin daño
local ALTURA_MORTAL = 20.0  -- metros: a partir de esto, muerte segura
local SALUD_MAXIMA  = 200   -- misma base que usa needs.lua

local function aplicarDanioCaida(ped, metros)
    if metros <= ALTURA_SEGURA then return end

    local progreso = math.min((metros - ALTURA_SEGURA) / (ALTURA_MORTAL - ALTURA_SEGURA), 1.0)
    local dano = math.floor(progreso * SALUD_MAXIMA)

    local salud = GetEntityHealth(ped)
    SetEntityHealth(ped, math.max(0, salud - dano))
end

CreateThread(function()
    while true do
        if cargado then
            local ped = PlayerPedId()

            -- Sin esto, entrar/salir de autos, nadar o usar el paracaídas
            -- se contaría como "caída" y sumaría daño donde no corresponde.
            local exento = IsPedInAnyVehicle(ped, false)
                or IsPedSwimming(ped)
                or IsPedInParachuteFreeFall(ped)
                or GetPedParachuteState(ped) ~= -1

            local aire = not exento and IsEntityInAir(ped)

            if aire and not enElAire then
                enElAire     = true
                alturaInicio = GetEntityCoords(ped).z
            elseif not aire and enElAire then
                enElAire = false

                -- Aterrizar en agua amortigua la caída -- sin esto, saltar
                -- desde un puente/acantilado al mar dolía igual que caer
                -- sobre concreto.
                if not IsEntityDead(ped) and not IsEntityInWater(ped) then
                    local alturaFinal = GetEntityCoords(ped).z
                    local caida = alturaInicio - alturaFinal
                    if caida > 0 then
                        aplicarDanioCaida(ped, caida)
                    end
                end
            end

            Wait(enElAire and 0 or 250)
        else
            Wait(1000)
        end
    end
end)
