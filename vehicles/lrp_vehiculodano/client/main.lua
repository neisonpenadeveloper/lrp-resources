-- ─────────────────────────────────────────────────────────────
-- Daño realista de vehículos (2026-08-02) -- la vida (0-100%) sale de la
-- salud REAL del motor que ya simula GTA (los choques la bajan solos, no
-- hay que calcular daño a mano). Bajo Config.UmbralFallas el motor empieza
-- a fallar al azar (se apaga, hay que volver a darle arranque); bajo
-- Config.UmbralAveria queda AVERIADO: el servidor lo marca (statebag) y no
-- arranca nunca más hasta que un mecánico en servicio lo repare
-- (lrp_mechanic cobra y limpia la marca server-side).
--
-- Límite conocido y aceptado: el daño de GTA se simula en el cliente del
-- conductor, así que la detección corre acá -- un cliente modificado
-- podría ignorar su propia avería, pero no puede averiar ni reparar autos
-- ajenos (eso lo valida el servidor).
-- ─────────────────────────────────────────────────────────────

local vehActual   = nil   -- vehículo que estoy manejando ahora
local pctActual   = 100.0 -- vida calculada del vehActual
local avisosDados = {}    -- [veh] = { [umbral] = true } -- para avisar una sola vez

-- Estado del chequeo anterior (para medir cuánto daño entró entre ticks y
-- amplificarlo -- ver el hilo lento). Se resetea al cambiar de vehículo.
local vehAnterior, motorAnterior, bodyAnterior = nil, nil, nil

-- Texto dibujado nativo (lib.showTextUI no renderiza en esta versión de
-- ox_lib -- mismo bug ya confirmado en lrp_police/lrp_mechanic).
local function dibujarAviso(texto, r, g, b)
    SetTextFont(4)
    SetTextScale(0.38, 0.38)
    SetTextColour(r or 255, g or 255, b or 255, 220)
    SetTextOutline()
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString(texto)
    DrawText(0.5, 0.90)
end

local function vidaDe(veh)
    -- Salud de motor: 1000 = perfecto. Puede ser negativa (roto del todo).
    local salud = GetVehicleEngineHealth(veh)
    if salud < 0 then salud = 0 end
    if salud > 1000 then salud = 1000 end
    return salud / 10.0
end

local function esVehiculoAplicable(veh)
    return not Config.ClasesExcluidas[GetVehicleClass(veh)]
end

-- ─────────────────────────────────────────────────────────────
-- Hilo LENTO (1s): calcula la vida, da los avisos por umbral, tira las
-- fallas aleatorias y reporta la avería total al servidor.
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(Config.IntervaloChequeo)

        local ped = PlayerPedId()
        local veh = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or nil

        if veh and DoesEntityExist(veh) and GetPedInVehicleSeat(veh, -1) == ped and esVehiculoAplicable(veh) then
            -- Amplificación de daño: GTA reparte los choques casi todo a la
            -- carrocería -- se mide cuánto bajó cada salud desde el último
            -- chequeo y se descuenta EXTRA al motor según los
            -- multiplicadores del config (así un choque a 200 km/h duele).
            local motorAhora = GetVehicleEngineHealth(veh)
            local bodyAhora  = GetVehicleBodyHealth(veh)

            if veh == vehAnterior and motorAnterior then
                local dmgMotor = motorAnterior - motorAhora
                local dmgBody  = bodyAnterior - bodyAhora
                local extra    = 0.0
                if dmgMotor > 0 then extra = extra + dmgMotor * (Config.MultDanoMotor - 1.0) end
                if dmgBody  > 0 then extra = extra + dmgBody * Config.MultDanoCarroceria end
                if extra > 0 then
                    motorAhora = motorAhora - extra
                    if motorAhora < 0 then motorAhora = 0.0 end
                    SetVehicleEngineHealth(veh, motorAhora)
                end
            end

            -- BUG DE SEGURIDAD corregido (2026-08-02, auditoría): tope
            -- server-autoritativo -- si el auto salió del garaje con daño
            -- persistido, el servidor puso 'capMotor'/'capBody' (statebag,
            -- nunca escribible por el cliente). Si un cliente modificado
            -- fuerza la salud más arriba del tope (ej. SetVehicleEngineHealth
            -- directo para "curarse" sin mecánico), se la vuelve a bajar acá
            -- cada segundo -- nunca puede quedar más sana de lo que el
            -- servidor autorizó. El mecánico limpia el tope al reparar de
            -- verdad (ver lrp_mechanic).
            local estadoCap = Entity(veh).state
            local capMotor  = estadoCap.capMotor
            local capBody   = estadoCap.capBody
            if capMotor and motorAhora > capMotor then
                motorAhora = capMotor
                SetVehicleEngineHealth(veh, motorAhora)
            end
            if capBody and bodyAhora > capBody then
                bodyAhora = capBody
                SetVehicleBodyHealth(veh, bodyAhora)
            end

            vehAnterior    = veh
            motorAnterior  = motorAhora
            bodyAnterior   = bodyAhora

            vehActual = veh
            pctActual = vidaDe(veh)

            -- Avisos por umbral (una vez por vehículo y umbral)
            avisosDados[veh] = avisosDados[veh] or {}
            for _, umbral in ipairs(Config.Avisos) do
                if pctActual <= umbral and not avisosDados[veh][umbral] then
                    avisosDados[veh][umbral] = true
                    lib.notify({
                        type        = umbral <= Config.UmbralFallas and 'error' or 'warning',
                        title       = '⚙️ Estado del motor',
                        description = ('El motor está al %d%%. %s'):format(
                            math.floor(pctActual),
                            umbral <= Config.UmbralFallas
                                and 'Está fallando -- buscá un mecánico antes de que quede tirado.'
                                or  'Manejá con cuidado.'
                        ),
                    })
                end
            end

            local averiado = Entity(veh).state.averiado

            if not averiado and pctActual <= Config.UmbralAveria then
                -- Avería total -- el servidor valida y marca el statebag.
                TriggerServerEvent('lrp_vehiculodano:averiar', NetworkGetNetworkIdFromEntity(veh))
                lib.notify({
                    type        = 'error',
                    title       = '💥 Motor fundido',
                    description = 'El motor quedó destruido. Solo un mecánico puede repararlo.',
                    duration    = 9000,
                })
            elseif not averiado and pctActual <= Config.UmbralFallas and GetIsVehicleEngineRunning(veh) then
                -- Falla aleatoria: probabilidad que crece a medida que baja
                -- la vida (casi 0 en el umbral de fallas, máxima al borde
                -- de la avería).
                local rango  = Config.UmbralFallas - Config.UmbralAveria
                local chance = ((Config.UmbralFallas - pctActual) / rango) * Config.ChanceFallaMax
                if math.random(100) <= chance then
                    -- Se apaga el motor (autostart permitido: el jugador
                    -- puede volver a darle arranque manteniendo acelerador).
                    SetVehicleEngineOn(veh, false, true, false)
                    lib.notify({ type = 'error', description = '⚙️ El motor falló... intentá arrancarlo de nuevo.' })
                end
            end
        else
            vehActual   = nil
            vehAnterior = nil -- no arrastrar deltas de cuando no manejaba
        end

        -- Limpieza de handles reciclados
        for v in pairs(avisosDados) do
            if not DoesEntityExist(v) then avisosDados[v] = nil end
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Daño VISUAL persistente (2026-08-02) -- exports que usa lrp_garages para
-- guardar/reaplicar el aspecto dañado del auto: llantas pinchadas, vidrios
-- rotos y puertas dañadas se copian EXACTO; las abolladuras de chapa no
-- tienen native de serialización, así que se muestrean con
-- GetVehicleDeformationAtPos en una grilla de puntos y se re-aplican como
-- impactos equivalentes (SetVehicleDamage) -- aproximado pero convincente.
-- Es SOLO estética: la vida real del motor la captura el SERVIDOR aparte
-- (lrp_garages/server) y se aplica después de re-crear los golpes.
-- ─────────────────────────────────────────────────────────────
local function capturarDanoVisual(veh)
    local dano = { llantas = {}, ventanas = {}, puertas = {}, deformacion = {} }

    for i = 0, 7 do
        if IsVehicleTyreBurst(veh, i, false) then
            dano.llantas[#dano.llantas + 1] = { i = i, rin = IsVehicleTyreBurst(veh, i, true) }
        end
        if not IsVehicleWindowIntact(veh, i) then
            dano.ventanas[#dano.ventanas + 1] = i
        end
    end

    for i = 0, 5 do
        if IsVehicleDoorDamaged(veh, i) then
            dano.puertas[#dano.puertas + 1] = i
        end
    end

    local min, max = GetModelDimensions(GetEntityModel(veh))
    local xs = { min.x * 0.8, 0.0, max.x * 0.8 }
    local ys = { min.y * 0.8, min.y * 0.4, 0.0, max.y * 0.4, max.y * 0.8 }
    local zs = { min.z * 0.4, max.z * 0.6 }
    for _, x in ipairs(xs) do
        for _, y in ipairs(ys) do
            for _, z in ipairs(zs) do
                local d = GetVehicleDeformationAtPos(veh, x, y, z)
                if #d > 0.05 then
                    dano.deformacion[#dano.deformacion + 1] = { x, y, z, d.x, d.y, d.z }
                end
            end
        end
    end

    return dano
end
exports('capturarDanoVisual', capturarDanoVisual)

local function aplicarDanoVisual(veh, dano)
    if type(dano) ~= 'table' or not DoesEntityExist(veh) then return end

    for _, ll in ipairs(dano.llantas or {}) do
        SetVehicleTyreBurst(veh, ll.i, ll.rin and true or false, 1000.0)
    end
    for _, v in ipairs(dano.ventanas or {}) do
        SmashVehicleWindow(veh, v)
    end
    for _, p in ipairs(dano.puertas or {}) do
        SetVehicleDoorBroken(veh, p, true)
    end

    -- Dos pasadas de impactos acercan mejor la chapa al estado guardado
    -- (una sola queda corta en golpes profundos).
    for _ = 1, 2 do
        for _, e in ipairs(dano.deformacion or {}) do
            local mag = math.sqrt(e[4] * e[4] + e[5] * e[5] + e[6] * e[6])
            -- El impacto entra desde la dirección OPUESTA a la deformación.
            SetVehicleDamage(veh, e[1] - e[4], e[2] - e[5], e[3] - e[6], math.min(mag * 1500.0, 1000.0), 120.0, true)
        end
        Wait(100)
    end
end
exports('aplicarDanoVisual', aplicarDanoVisual)

-- ─────────────────────────────────────────────────────────────
-- Hilo RÁPIDO (por frame, con compuerta): solo trabaja cuando estoy
-- manejando un auto averiado o con poca vida -- dibuja el aviso y, si está
-- averiado, mantiene el motor apagado a la fuerza (no arranca más).
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        local veh = vehActual
        if veh and DoesEntityExist(veh) then
            local averiado = Entity(veh).state.averiado
            if averiado then
                SetVehicleEngineOn(veh, false, true, true)
                dibujarAviso('💥 Motor fundido — llamá a un mecánico', 255, 80, 80)
                Wait(0)
            elseif pctActual <= Config.UmbralFallas then
                dibujarAviso(('⚙️ Motor: %d%%'):format(math.floor(pctActual)), 255, 180, 60)
                Wait(0)
            else
                Wait(500)
            end
        else
            Wait(500)
        end
    end
end)
