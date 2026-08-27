-- ─────────────────────────────────────────────────────────────
-- Escudo antidisturbios (2026-07-23) -- al usar el ítem 'escudo_policial'
-- del inventario se pega el prop al brazo (posición "cargado"). Manteniendo
-- click derecho (apuntar) con el escudo puesto, se levanta al frente
-- ("bloqueando"), reduce 80% del daño que venga de adelante, agacha al
-- personaje con el clipset real de agachado, y lo deja QUIETO en el lugar
-- (no puede caminar mientras bloquea -- así el escudo no se bambolea con
-- el ciclo de caminata, y de paso queda más realista: un escudo
-- antidisturbios se planta, no corre). Mientras el escudo está puesto (con
-- o sin bloquear), el jugador queda DESARMADO a la fuerza (no puede sacar
-- ni disparar armas) para evitar el choque visual de apuntar con las 2
-- manos con el escudo en la otra -- para disparar, primero hay que
-- guardarlo.
--
-- OJO -- el bloqueo es 100% del lado CLIENTE (así funciona el combate en
-- este server, no hay sistema de daño propio del servidor todavía) -- un
-- jugador con mods podría falsificar el estado de bloqueo. Riesgo
-- conocido y aceptado, igual que en la mayoría de scripts de escudo de
-- FiveM -- si en algún momento se arma un sistema de daño server-side,
-- revisar esto.
-- ─────────────────────────────────────────────────────────────
local modeloEscudo = `prop_ballistic_shield`
local clipsetAgachado = `move_ped_crouched`
local propEscudo = nil
local bloqueando = false

-- Posiciones del prop -- offset (x,y,z) y rotación (x,y,z) relativas al
-- hueso del torso (SKEL_Spine2). Confirmadas a ojo in-game con /escudopos
-- (2026-07-23).
local POS_CARGADO  = { offset = vector3(-0.370, 0.050, 0.130), rot = vector3(-11.0, -10.0, 239.0) }
local POS_BLOQUEO  = { offset = vector3(0.030, 0.450, -0.270), rot = vector3(-1.0, 0.0, 169.0) }

local function reposicionarEscudo(pose)
    if not (propEscudo and DoesEntityExist(propEscudo)) then return end
    local ped = PlayerPedId()
    -- Antes iba pegado a SKEL_L_Hand -- se cambió al torso (SKEL_Spine2)
    -- porque la mano se mueve mucho con la animación de caminar (el
    -- escudo bamboleaba); el torso se mueve mucho menos.
    local boneIndex = GetEntityBoneIndexByName(ped, 'SKEL_Spine2')
    -- OJO: vertexIndex y rotOrder son NÚMEROS enteros, no booleanos --
    -- antes tenían 'true' puesto ahí por error, lo que corrompía el
    -- resultado del attach (posiblemente la causa real de que flotara raro
    -- en los intentos anteriores, más allá del offset elegido).
    AttachEntityToEntity(
        propEscudo, ped, boneIndex,
        pose.offset.x, pose.offset.y, pose.offset.z,
        pose.rot.x, pose.rot.y, pose.rot.z,
        true, true, false, 0, true, 2
    )
end

-- BUG FATAL corregido (2026-08-02, SEGUNDA vuelta): el escudo y
-- RPEmotes-Reborn (tecla Ctrl, /crouch) pelean por el MISMO clipset
-- ('move_ped_crouched'). El primer intento consultaba el export
-- IsPlayerCrouched() de RPEmotes en cada chequeo -- pero eso es una
-- CARRERA: el hilo del escudo podía consultar el export un instante ANTES
-- de que RPEmotes terminara de marcar isCrouched=true (los 2 son hilos
-- Lua separados, sin garantía de orden dentro del mismo frame), y
-- reseteaba el clipset recién puesto -- por eso se veía el agachado
-- "flash" (arranca y se para al toque) en el primer Ctrl, y andaba bien
-- en el segundo (para entonces el estado ya había asentado).
-- Fix real: en vez de PREGUNTAR (polling), ESCUCHAR el evento local que
-- RPEmotes dispara de verdad cuando cambia ('crouch_crawl:onCrouch',
-- ver Crouch.lua) -- se entera exactamente en el mismo instante que
-- cambia, no en el próximo chequeo cada 250ms/0ms.
local agachadoLegitimo = false
AddEventHandler('crouch_crawl:onCrouch', function(estado)
    agachadoLegitimo = estado and true or false
end)

local function resetClipsetSiCorresponde(ped)
    if not agachadoLegitimo then
        -- Reset INMEDIATO (0.0), no de a poco -- con blend el clipset
        -- agachado a veces no terminaba de soltarse del todo (dejaba al
        -- jugador sin poder correr después de guardar el escudo).
        ResetPedMovementClipset(ped, 0.0)
    end
end

local function quitarEscudo()
    if propEscudo and DoesEntityExist(propEscudo) then
        DeleteEntity(propEscudo)
    end
    propEscudo = nil
    bloqueando = false
    resetClipsetSiCorresponde(PlayerPedId())
end

-- ox_inventory dispara este evento LOCAL (client.event) cada vez que el
-- jugador usa el ítem desde el inventario -- ver data/items.lua.
AddEventHandler('lrp_police:toggleEscudo', function(data, slotInfo)
    if propEscudo and DoesEntityExist(propEscudo) then
        quitarEscudo()
        return
    end

    local ped = PlayerPedId()

    RequestModel(modeloEscudo)
    local intentos = 0
    while not HasModelLoaded(modeloEscudo) and intentos < 200 do
        Wait(10)
        intentos = intentos + 1
    end
    if not HasModelLoaded(modeloEscudo) then return end

    -- Con el escudo puesto, desarmado -- no se puede apuntar/disparar
    -- mientras se lleva (evita el choque visual de "apuntar con las 2
    -- manos" con el escudo en la otra mano).
    SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)

    propEscudo = CreateObject(modeloEscudo, GetEntityCoords(ped), true, true, false)
    reposicionarEscudo(POS_CARGADO)
    SetModelAsNoLongerNeeded(modeloEscudo)
end)

-- Vigía: si el escudo se desengancha SOLO (cambio de ropa en el vestier,
-- que cambia el modelo del ped y tira todo lo que estaba pegado al piso;
-- ragdoll; etc.) hay que darse cuenta y limpiar todo -- si no, el jugador
-- queda "trabado" (desarmado, sin poder correr) para siempre aunque el
-- escudo ya no esté realmente en la mano.
CreateThread(function()
    while true do
        Wait(500)
        if propEscudo and DoesEntityExist(propEscudo) and not IsEntityAttached(propEscudo) then
            quitarEscudo()
        end
    end
end)

-- Forzar el clipset normal TODO EL TIEMPO que no se esté bloqueando --
-- un solo ResetPedMovementClipset() a veces no alcanzaba para soltar del
-- todo el clipset agachado (el jugador quedaba sin poder correr NI
-- saltar después de guardar el escudo). Llamarlo en loop es inofensivo si
-- el clipset ya es el normal, y garantiza que nunca quede pegado.
CreateThread(function()
    while true do
        Wait(0)
        if not bloqueando then
            resetClipsetSiCorresponde(PlayerPedId())
            Wait(250) -- no hace falta todos los frames, solo asegurar que no quede pegado
        end
    end
end)

-- Mientras el escudo está puesto: mantenerlo SIEMPRE desarmado (no se
-- puede pelear con arma de fuego mientras se carga el escudo), y bloquear
-- el cambio de arma.
CreateThread(function()
    while true do
        Wait(0)
        if propEscudo and DoesEntityExist(propEscudo) then
            local ped = PlayerPedId()
            DisablePlayerFiring(PlayerId(), true)
            DisableControlAction(0, 37, true) -- rueda de armas
            if GetSelectedPedWeapon(ped) ~= `WEAPON_UNARMED` then
                SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
            end
        else
            Wait(250)
        end
    end
end)

-- Mantener click derecho (apuntar, control 25) con el escudo puesto -> lo
-- levanta al frente, activa la reducción de daño, y agacha al personaje
-- con el clipset real de agachado (no el modo sigilo, que es otra
-- animación de caminata) -- ese mismo clipset trae su propia animación de
-- CAMINAR agachado, así que el jugador se puede seguir moviendo sin
-- pararse ni que el escudo se vea raro.
CreateThread(function()
    RequestClipSet(clipsetAgachado)
    while true do
        Wait(0)
        if propEscudo and DoesEntityExist(propEscudo) then
            local ped = PlayerPedId()
            local apuntando = IsControlPressed(0, 25)

            if apuntando and not bloqueando then
                bloqueando = true
                reposicionarEscudo(POS_BLOQUEO)
                if HasClipSetLoaded(clipsetAgachado) then
                    SetPedMovementClipset(ped, clipsetAgachado, 0.25)
                end
            elseif not apuntando and bloqueando then
                bloqueando = false
                reposicionarEscudo(POS_CARGADO)
                resetClipsetSiCorresponde(ped)
            end
        else
            Wait(500)
        end
    end
end)

-- Reducción de daño -- se detecta por caída de vida + de dónde vino el
-- último golpe (GetPedSourceOfDamage), no parseando el evento nativo de
-- daño (los índices de ese evento no son 100% confiables entre versiones).
CreateThread(function()
    local saludAnterior = GetEntityHealth(PlayerPedId())
    while true do
        Wait(0)
        local ped = PlayerPedId()
        local saludActual = GetEntityHealth(ped)

        if saludActual < saludAnterior and bloqueando and propEscudo and DoesEntityExist(propEscudo) then
            local perdida = saludAnterior - saludActual
            local atacante = GetPedSourceOfDamage(ped)

            if atacante ~= 0 and DoesEntityExist(atacante) then
                local miPos = GetEntityCoords(ped)
                local suPos = GetEntityCoords(atacante)
                local direccion = suPos - miPos
                local distancia = #direccion

                if distancia > 0.01 then
                    direccion = direccion / distancia
                    local adelante = GetEntityForwardVector(ped)
                    local dot = (direccion.x * adelante.x) + (direccion.y * adelante.y)

                    -- Cono de ~120 grados hacia adelante (dot > 0.5 ≈ 60° a cada lado)
                    if dot > 0.5 then
                        local reducido = math.floor(perdida * 0.8)
                        local nuevaSalud = math.min(saludActual + reducido, GetEntityMaxHealth(ped))
                        SetEntityHealth(ped, nuevaSalud)
                        saludActual = nuevaSalud
                    end
                end
            end
        end

        saludAnterior = saludActual
    end
end)

-- Sacarlo si el jugador muere o se desconecta/reinicia el recurso -- evitar
-- que el prop quede pegado sin el ítem realmente equipado.
AddEventHandler('baseevents:onPlayerDied', quitarEscudo)
AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() then quitarEscudo() end
end)
