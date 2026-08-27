-- ─────────────────────────────────────────────────────────────
-- Sistema de hambre y sed
-- Umbrales: aviso 70 · dano leve 85 · dano severo 95
-- Tick de dano: cada 5 segundos
-- ─────────────────────────────────────────────────────────────

local cargado = false
local NECESIDADES_PAUSADAS = true  -- desactivar durante testing
local hambre  = 0
local sed     = 0

local UMBRAL_AVISO   = 65
local UMBRAL_CRITICO = 80
local UMBRAL_SEVERO  = 92
local COOLDOWN_AVISO = 30000  -- ms entre notificaciones repetidas

local ultimoAvisoHambre = 0
local ultimoAvisoSed    = 0

AddEventHandler('ox:playerLoaded', function()
    cargado = true
    hambre  = 0
    sed     = 0
end)

AddEventHandler('ox:playerLogout', function()
    cargado = false
end)

AddEventHandler('ox:statusTick', function(data)
    hambre = data.hunger or 0
    sed    = data.thirst or 0
end)

CreateThread(function()
    while true do
        Wait(5000)

        if not cargado or NECESIDADES_PAUSADAS then goto continuar end

        local ped = PlayerPedId()
        if IsEntityDead(ped) then goto continuar end

        local ahora = GetGameTimer()
        local dano  = 0

        -- ── Hambre ──────────────────────────────────────────
        if hambre >= UMBRAL_SEVERO then
            dano = dano + 3
            if ahora > ultimoAvisoHambre + COOLDOWN_AVISO then
                lib.notify({ type = 'error', description = '¡Estás muriendo de hambre! Comé algo urgente.', duration = 6000 })
                ultimoAvisoHambre = ahora
            end
        elseif hambre >= UMBRAL_CRITICO then
            dano = dano + 1
            if ahora > ultimoAvisoHambre + COOLDOWN_AVISO then
                lib.notify({ type = 'warning', description = 'Tenés mucha hambre. Necesitás comer.', duration = 5000 })
                ultimoAvisoHambre = ahora
            end
        elseif hambre >= UMBRAL_AVISO then
            if ahora > ultimoAvisoHambre + COOLDOWN_AVISO then
                lib.notify({ type = 'inform', description = 'Tenés hambre.', duration = 4000 })
                ultimoAvisoHambre = ahora
            end
        else
            ultimoAvisoHambre = 0
        end

        -- ── Sed (mata más rápido que el hambre) ─────────────
        if sed >= UMBRAL_SEVERO then
            dano = dano + 5
            if ahora > ultimoAvisoSed + COOLDOWN_AVISO then
                lib.notify({ type = 'error', description = '¡Estás muriendo de sed! Bebé algo urgente.', duration = 6000 })
                ultimoAvisoSed = ahora
            end
        elseif sed >= UMBRAL_CRITICO then
            dano = dano + 2
            if ahora > ultimoAvisoSed + COOLDOWN_AVISO then
                lib.notify({ type = 'warning', description = 'Tenés mucha sed. Necesitás beber.', duration = 5000 })
                ultimoAvisoSed = ahora
            end
        elseif sed >= UMBRAL_AVISO then
            if ahora > ultimoAvisoSed + COOLDOWN_AVISO then
                lib.notify({ type = 'inform', description = 'Tenés sed.', duration = 4000 })
                ultimoAvisoSed = ahora
            end
        else
            ultimoAvisoSed = 0
        end

        -- ── Aplicar dano ────────────────────────────────────
        if dano > 0 then
            local salud = GetEntityHealth(ped)
            SetEntityHealth(ped, math.max(0, salud - dano))
        end

        ::continuar::
    end
end)
