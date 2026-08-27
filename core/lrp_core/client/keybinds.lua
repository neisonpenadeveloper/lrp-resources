-- El chat con ENTER se maneja directamente en resources/[core]/chat/cl_chat.lua

-- ─────────────────────────────────────────────────────────────
-- Anti "rola bug": bloquea la rodada de combate (Espacio mientras se apunta)
-- para TODOS los jugadores. Es la exploit mas clasica de FiveM -- rodar
-- repetidamente mientras se apunta hace casi imposible acertarle a alguien
-- y no tiene nada que ver con RP real. Jump (control 22) solo se bloquea
-- MIENTRAS esta apuntando -- saltar normal (sin apuntar) sigue funcionando.
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(0)
        if IsPlayerFreeAiming(PlayerId()) then
            DisableControlAction(0, 22, true)  -- saltar / rodar
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Prohibido disparar/apuntar siendo el CONDUCTOR de cualquier vehículo
-- (auto, moto, lo que sea) -- para TODOS los jugadores, sin excepción.
-- Solo afecta al conductor: los acompañantes SÍ pueden disparar (drive-by
-- normal de GTA). DisablePlayerFiring cubre cualquier forma de disparar,
-- incluido el "tiro con una mano" que las motos permiten por defecto en
-- GTA V (el hueco que específicamente se quiere cerrar acá).
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(0)
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)

        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
            DisablePlayerFiring(PlayerId(), true)
            DisableControlAction(0, 24, true)  -- atacar / disparar
            DisableControlAction(0, 25, true)  -- apuntar
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Sin arma equipada, R (Recargar) no debe pegarle a nadie. Confirmado con
-- diagnóstico en vivo (F8): R dispara los controles 140 y 263; el click
-- normal dispara 24 y 142 -- son controles DISTINTOS, así que bloquear
-- 140/263 (más 45) no toca para nada el puñetazo normal con click.
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(0)
        local ped = PlayerPedId()
        if GetSelectedPedWeapon(ped) == `WEAPON_UNARMED` then
            DisableControlAction(0, 45,  true)  -- recargar
            DisableControlAction(0, 140, true)  -- golpe con R (confirmado)
            DisableControlAction(0, 263, true)  -- golpe con R (confirmado)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Agachado propio, SIN el modo sigilo nativo de GTA (venían pegados a
-- nivel del motor -- separarlos con SetPedStealthMovement rompía la pose
-- visual, y sin tocar nada el sigilo nativo habilita el golpe especial que
-- mata de un solo puño por la espalda). Se bloquea el Control nativo (36,
-- Duck) TODO el tiempo -- el sigilo real de GTA nunca llega a activarse --
-- y en su lugar Control alterna un agachado propio: mismo clipset de
-- movimiento ('move_ped_crouched') que usan la mayoría de los servidores
-- de FiveM para esto, cosmético nomás, sin ninguna mecánica especial de
-- ataque asociada.
-- ─────────────────────────────────────────────────────────────
local agachado = false
local proximoCambio = 0  -- GetGameTimer() a partir del cual se puede volver a cambiar de postura

RequestClipSet('move_ped_crouched')

-- Corta el agachado de golpe (usado al morir o al ser esposado) -- sin esto,
-- el estado quedaba "colgado" y el override de velocidad se seguía aplicando
-- de fondo después de un respawn o durante la animación de esposado.
local function soltarAgachado()
    if not agachado then return end
    agachado = false
    ResetPedMovementClipset(PlayerPedId(), 3)
    -- Avisa a otros sistemas que también usan 'move_ped_crouched' (ej. el
    -- escudo policial, ver lrp_police/client/escudo.lua) que este agachado
    -- ya no es legítimo -- mismo evento que antes disparaba RPEmotes.
    TriggerEvent('crouch_crawl:onCrouch', false)
end

CreateThread(function()
    while true do
        Wait(0)
        local ped = PlayerPedId()

        if IsEntityDead(ped) then
            soltarAgachado()
        end

        -- El control 36 (Duck) es el MISMO que usa GTA para bucear bajo el
        -- agua -- bloquearlo siempre, sin excepción, le rompía el buceo a
        -- cualquiera que estuviera nadando. Solo se bloquea fuera del agua.
        if not IsPedSwimming(ped) then
            DisableControlAction(0, 36, true)  -- bloquea el Duck/sigilo nativo

            -- Cooldown de 1.3s entre cada cambio de postura (pedido del usuario)
            if IsDisabledControlJustPressed(0, 36) and GetGameTimer() >= proximoCambio then
                proximoCambio = GetGameTimer() + 1300
                agachado = not agachado

                if agachado then
                    while not HasClipSetLoaded('move_ped_crouched') do Wait(0) end
                    SetPedMovementClipset(ped, 'move_ped_crouched', 3)
                else
                    ResetPedMovementClipset(ped, 3)
                end

                -- Avisa a otros sistemas que también usan 'move_ped_crouched'
                -- (ej. el escudo policial, ver lrp_police/client/escudo.lua)
                -- que este agachado es legítimo -- mismo evento que antes
                -- disparaba RPEmotes antes de que se le desactivara su propio
                -- agachado (Config.CrouchEnabled = false).
                TriggerEvent('crouch_crawl:onCrouch', agachado)
            end
        end

        -- Sin bloquear sprint/salto, agachado igual podía correr y saltar
        -- como si estuviera parado -- no tiene sentido para RP (agachado no
        -- se corre). SetPedMoveRateOverride usa 1.0 como "normal": un valor
        -- MAYOR acelera al ped, uno MENOR lo frena. Se probó 0.6 (frenado
        -- real) pero quedó demasiado lento a pedido del usuario -- 1.0 deja
        -- el paso normal de caminar, ni más lento ni más rápido, y con
        -- sprint/salto bloqueados abajo sigue sin dar ninguna ventaja de
        -- velocidad (el bug original era 1.7, que sí aceleraba de más y
        -- dejaba saltar más lejos de lo normal).
        if agachado then
            DisableControlAction(0, 21, true)  -- sprint
            DisableControlAction(0, 22, true)  -- saltar
            SetPedMoveRateOverride(ped, 1.0)
        end
    end
end)

-- Apaga PERMANENTEMENTE los críticos nativos (golpe por la espalda /
-- headshot con instakill automático de GTA) -- así un cuchillazo por la
-- espalda no mata de un golpe. El instakill de headshot CON ARMA DE FUEGO
-- sí lo queremos (pedido del usuario), pero esta nativa es un interruptor
-- único que no distingue el tipo de arma -- se resuelve aparte, a mano,
-- en client/headshot.lua (detecta hueso + tipo de arma antes de matar).
CreateThread(function()
    while true do
        Wait(0)
        SetPedSuffersCriticalHits(PlayerPedId(), false)
    end
end)

-- /matar [id] (server/commands.lua) le pide al PROPIO cliente que se mate --
-- SetEntityHealth no se puede llamar desde el servidor sobre el ped de
-- otro jugador.
RegisterNetEvent('lrp_core:matarme')
AddEventHandler('lrp_core:matarme', function()
    SetEntityHealth(PlayerPedId(), 0)
end)

-- Diagnóstico: forzar liberación de NuiFocus
RegisterCommand('resetnui', function()
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
    lib.notify({ type = 'success', description = 'NuiFocus liberado.' })
end, false)

-- Sugerencias en español para comandos del recurso
AddEventHandler('onClientResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    TriggerEvent('chat:addSuggestions', {
        { name = '/coords',    help = 'Muestra tus coordenadas actuales en el chat' },
        { name = '/hora',      help = 'Cambia la hora del servidor (admin)',
          params = {
            { name = 'hora',    help = 'Hora 0-23' },
            { name = 'minutos', help = 'Minutos (opcional)' },
          }
        },
        { name = '/apariencia', help = 'Abre el editor de apariencia de tu personaje' },
        { name = '/ropa',     help = 'Prueba valores de ropa (admin)',
          params = {
            { name = 'componente', help = 'Número de componente (0-11)' },
            { name = 'drawable',   help = 'Número de modelo' },
            { name = 'textura',    help = 'Número de textura (opcional)' },
          }
        },
        { name = '/tp', help = 'Teletransporte (admin)',
          params = {
            { name = 'x', help = 'Coordenada X' },
            { name = 'y', help = 'Coordenada Y' },
            { name = 'z', help = 'Coordenada Z' },
          }
        },
    })
end)

-- Comando para obtener coordenadas del jugador
RegisterCommand('coords', function()
    local ped     = PlayerPedId()
    local coords  = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    TriggerEvent('chat:addMessage', {
        args = { ('X: %.2f | Y: %.2f | Z: %.2f | H: %.2f'):format(coords.x, coords.y, coords.z, heading) }
    })
end, false)

-- lrp_core:aplicarTP ELIMINADO (2026-07-20) junto con /goto y /gotoplayer
-- (ver server/commands.lua) — usar el teletransporte nativo de txAdmin (F1).

-- /ropa se ejecuta de verdad en server/commands.lua (verificación ACE
-- server-side) — acá solo se aplica el resultado al PROPIO cliente una vez
-- que el servidor ya autorizó el comando.

RegisterNetEvent('lrp_core:aplicarRopa')
AddEventHandler('lrp_core:aplicarRopa', function(comp, drawable, texture)
    SetPedComponentVariation(PlayerPedId(), comp, drawable, texture, 2)
end)

-- ─────────────────────────────────────────────────────────────
-- Manos arriba (tecla U) + Sistema de esposas
-- ─────────────────────────────────────────────────────────────
local manosArriba = false
local esposado    = false  -- true mientras el policía no lo libere
local escoltando  = false  -- true mientras un policía lo lleva caminando
local escoltadorId = nil   -- server ID del oficial que escolta

-- Diccionarios de animación reutilizados por las distintas poses de esposado.
-- mp_arrest_paired es la animación sincronizada real de Rockstar (oficial +
-- detenido) que se usa en la policía del propio juego — la contraparte del
-- oficial ('cop_p2_back_right') se reproduce en lrp_police/client/main.lua.
local DICT_ESPOSAR_PAREJA   = 'mp_arrest_paired'
local DICT_CAMINAR_ESPOSADO = 'anim@move_m@prisoner_cuffed'
local DICT_CORRER_ESPOSADO  = 'anim@move_m@trash'

local function reproducirIdleEsposado(ped)
    if not IsEntityPlayingAnim(ped, 'mp_arresting', 'idle', 3) then
        lib.requestAnimDict('mp_arresting')
        TaskPlayAnim(ped, 'mp_arresting', 'idle', 8.0, -8.0, -1, 49, 0, false, false, false)
    end
end

local function bajarManos()
    if not manosArriba then return end
    manosArriba = false
    ClearPedTasksImmediately(PlayerPedId())
    lib.hideTextUI()
    TriggerServerEvent('lrp_core:toggleManosArriba', false)
end

lib.addKeybind({
    name        = 'lrp_manos_arriba',
    description = 'Levantar / bajar manos',
    defaultKey  = 'U',
    onPressed   = function()
        CreateThread(function()
            local ped = PlayerPedId()
            -- Bloqueado si muerto, en vehículo, o esposado
            if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) or esposado then return end

            if manosArriba then
                bajarManos()
                return
            end

            manosArriba = true
            TaskHandsUp(ped, -1, -1, -1, false)
            lib.showTextUI('[U] Bajar manos', { position = 'bottom-center' })
            TriggerServerEvent('lrp_core:toggleManosArriba', true)

            -- Bloquear movimiento mientras manos arriba
            CreateThread(function()
                while manosArriba do
                    DisableControlAction(0, 30, true)  -- izq/der
                    DisableControlAction(0, 31, true)  -- adelante/atrás
                    DisableControlAction(0, 36, true)  -- agacharse
                    DisableControlAction(0, 21, true)  -- sprint
                    Wait(0)
                end
            end)

            while manosArriba do
                Wait(500)
                local p = PlayerPedId()
                if IsEntityDead(p) or IsPedInAnyVehicle(p, false) then
                    bajarManos()
                end
            end
        end)
    end,
})

-- Recibir estado de manos de otros jugadores
RegisterNetEvent('lrp_core:sincronizarManos')
AddEventHandler('lrp_core:sincronizarManos', function(serverId, estado)
    if serverId == GetPlayerServerId(PlayerId()) then return end

    local playerId = GetPlayerFromServerId(serverId)
    if playerId == -1 then return end

    local ped = GetPlayerPed(playerId)
    if not DoesEntityExist(ped) then return end

    if estado then
        TaskHandsUp(ped, -1, -1, -1, false)
    else
        ClearPedTasksImmediately(ped)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Esposas: eventos enviados desde el servidor (solo al target)
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_core:esposar')
AddEventHandler('lrp_core:esposar', function()
    esposado    = true
    manosArriba = false
    lib.hideTextUI()
    soltarAgachado()

    local ped = PlayerPedId()
    -- Cancelar cualquier tarea activa (manos arriba u otra) antes de la animación
    ClearPedTasksImmediately(ped)
    -- Notificar al servidor que las manos bajaron (para sincronizar con otros clientes)
    TriggerServerEvent('lrp_core:toggleManosArriba', false)

    -- Animación sincronizada de ser esposado (3.75s, la contraparte de la que
    -- reproduce el oficial): manos atrás mientras el oficial cierra las esposas.
    -- Después se cae a la pose de parado esposado (reproducirIdleEsposado).
    lib.requestAnimDict(DICT_ESPOSAR_PAREJA)
    TaskPlayAnim(ped, DICT_ESPOSAR_PAREJA, 'crook_p2_back_right', 8.0, -8.0, 3750, 2, 0.0, false, false, false)

    lib.notify({ type = 'error', description = 'Has sido esposado.', duration = 5000 })

    CreateThread(function()
        Wait(3750)
        RemoveAnimDict(DICT_ESPOSAR_PAREJA)
        if esposado then
            reproducirIdleEsposado(PlayerPedId())
        end
    end)

    -- Bloquear todos los controles mientras esposado
    CreateThread(function()
        while esposado do
            local ped = PlayerPedId()
            -- Forzar manos vacías cada frame: aunque el jugador abra el inventario y
            -- equipe un arma, el juego la desequipa antes de que pueda disparar
            SetCurrentPedWeapon(ped, GetHashKey('WEAPON_UNARMED'), true)
            DisableControlAction(0, 30,  true)  -- mover izq/der
            DisableControlAction(0, 31,  true)  -- mover adelante/atrás
            DisableControlAction(0, 36,  true)  -- agacharse
            DisableControlAction(0, 21,  true)  -- sprint
            DisableControlAction(0, 23,  true)  -- entrar vehículo (F)
            DisableControlAction(0, 75,  true)  -- salir vehículo
            DisableControlAction(0, 24,  true)  -- atacar / disparar
            DisableControlAction(0, 25,  true)  -- apuntar
            DisableControlAction(0, 37,  true)  -- rueda de armas / sacar arma
            DisableControlAction(0, 45,  true)  -- recargar
            DisableControlAction(0, 137, true)  -- siguiente arma (scroll)
            DisableControlAction(0, 138, true)  -- arma anterior (scroll)
            DisableControlAction(0, 167, true)  -- detonar explosivo
            DisableControlAction(0, 140, true)  -- melee ligero
            DisableControlAction(0, 141, true)  -- melee pesado
            DisableControlAction(0, 142, true)  -- melee alterno
            DisableControlAction(0, 263, true)  -- melee 1
            DisableControlAction(0, 264, true)  -- melee 2
            Wait(0)
        end
        ClearPedTasksImmediately(PlayerPedId())
    end)

    -- Vigía de la pose esposada: un golpe/daño recibido cancela la animación
    -- en curso (reacción de impacto, tambaleo, etc.) y antes nada la volvía a
    -- poner -- quedaba sin animación de esposado hasta la próxima vez que
    -- entraba en escolta. Esto la restaura sola en cuanto se corta, mientras
    -- no esté siendo escoltado (ese caso ya tiene su propio hilo arriba) ni
    -- adentro de un vehículo.
    CreateThread(function()
        while esposado do
            if not escoltando then
                local ped = PlayerPedId()
                if not IsPedInAnyVehicle(ped, false) then
                    reproducirIdleEsposado(ped)
                end
            end
            Wait(300)
        end
    end)
end)

RegisterNetEvent('lrp_core:desEsposar')
AddEventHandler('lrp_core:desEsposar', function()
    esposado     = false
    escoltando   = false
    escoltadorId = nil

    local ped = PlayerPedId()
    DetachEntity(ped, true, true)
    SetPlayerControl(PlayerId(), true, 0)
    -- StopAnimTask explícito ANTES de ClearPedTasksImmediately: una animación
    -- en loop se ve bien cortada en la pantalla propia pero queda "pegada" en
    -- las de otros jugadores si ClearPedTasksImmediately sola tiene que
    -- replicar el corte -- hay que pedirle que pare la MISMA que esté sonando
    -- de verdad. Antes solo se paraba 'mp_arresting'/'idle' (parado): si te
    -- desesposaban mientras te escoltaban (caminando o corriendo esposado,
    -- otro dict/clip distinto), esa llamada no calzaba con nada y quedabas
    -- "esposado" en la pantalla de los demás hasta la próxima animación.
    StopAnimTask(ped, 'mp_arresting', 'idle', -4.0)
    StopAnimTask(ped, DICT_CAMINAR_ESPOSADO, 'walk', -4.0)
    StopAnimTask(ped, DICT_CORRER_ESPOSADO, 'run', -4.0)
    ClearPedTasksImmediately(ped)
    lib.notify({ type = 'success', description = 'Has sido liberado.', duration = 5000 })
end)

-- ─────────────────────────────────────────────────────────────
-- Escolta: el oficial controla físicamente al esposado (adjuntado a su
-- costado), no una IA que lo sigue — así nunca se "queda atrás" ni corre
-- para alcanzarlo, que se veía como si lo estuviera persiguiendo.
-- Animaciones de caminar/correr sacadas de ox_police (client/escort.lua),
-- son las que Rockstar usa para el policía que arrastra a un esposado.
-- ─────────────────────────────────────────────────────────────

-- Restaura el control normal del jugador y deja al ped en pose de esposado
-- (parado si sigue esposado, o libre si ya lo soltaron). Se llama tanto al
-- terminar la escolta manualmente como al detectar la desconexión del oficial.
local function finalizarEscolta()
    escoltando   = false
    escoltadorId = nil

    local ped = PlayerPedId()
    DetachEntity(ped, true, true)
    SetPlayerControl(PlayerId(), true, 0)
    ClearPedTasksImmediately(ped)
    RemoveAnimDict(DICT_CAMINAR_ESPOSADO)
    RemoveAnimDict(DICT_CORRER_ESPOSADO)

    if esposado then
        reproducirIdleEsposado(ped)
    end
end

RegisterNetEvent('lrp_core:iniciarEscolta')
AddEventHandler('lrp_core:iniciarEscolta', function(officerServerId)
    if not esposado then return end

    local localId = GetPlayerFromServerId(officerServerId)
    if localId == -1 then return end
    local offPed = GetPlayerPed(localId)
    if not DoesEntityExist(offPed) then return end

    escoltando   = true
    escoltadorId = officerServerId

    local myPed = PlayerPedId()
    ClearPedTasksImmediately(myPed)
    SetPlayerControl(PlayerId(), false, 128)

    -- Adjuntado al costado del oficial de inmediato (antes que nada más
    -- bloquee el hilo): la posición y el rumbo del esposado quedan 100%
    -- atados al oficial, sin ningún cálculo de pathing de por medio (por eso
    -- nunca se queda atrás ni "persigue").
    -- collision=true: si va en false, el esposado queda sin colisión física
    -- y el raycast de ox_target (que apunta contra colisión) lo atraviesa
    -- sin detectarlo nunca como objetivo — por eso "Soltar escolta" no salía.
    -- fixedRot=true: en false el rumbo del esposado queda fijo e ignora los
    -- giros del oficial, por eso siempre miraba para el mismo lado.
    AttachEntityToEntity(myPed, offPed, -1, 0.7, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, true, true, 1, true)

    lib.notify({ type = 'inform', description = 'Siendo escoltado.', duration = 4000 })

    CreateThread(function()
        while escoltando and esposado do
            if GetPlayerFromServerId(escoltadorId) == -1 then break end

            local oficialPed = GetPlayerPed(GetPlayerFromServerId(escoltadorId))
            if DoesEntityExist(oficialPed) then
                -- La posición ya la fija el attach; esto solo elige qué
                -- animación mostrar según el movimiento real del oficial,
                -- para que siempre se vea esposado (parado, caminando o
                -- corriendo), nunca en un idle genérico.
                if IsPedWalking(oficialPed) then
                    if not IsEntityPlayingAnim(myPed, DICT_CAMINAR_ESPOSADO, 'walk', 3) then
                        lib.requestAnimDict(DICT_CAMINAR_ESPOSADO)
                        TaskPlayAnim(myPed, DICT_CAMINAR_ESPOSADO, 'walk', 8.0, -8.0, -1, 1, 0.0, false, false, false)
                    end
                elseif IsPedRunning(oficialPed) or IsPedSprinting(oficialPed) then
                    if not IsEntityPlayingAnim(myPed, DICT_CORRER_ESPOSADO, 'run', 3) then
                        lib.requestAnimDict(DICT_CORRER_ESPOSADO)
                        TaskPlayAnim(myPed, DICT_CORRER_ESPOSADO, 'run', 8.0, -8.0, -1, 1, 0.0, false, false, false)
                    end
                else
                    reproducirIdleEsposado(myPed)
                end
            end

            Wait(0)
        end

        finalizarEscolta()
    end)
end)

RegisterNetEvent('lrp_core:detenerEscolta')
AddEventHandler('lrp_core:detenerEscolta', function()
    finalizarEscolta()
end)

-- Se dispara LOCAL (TriggerEvent, no por red -- ambos recursos corren en el
-- mismo cliente) desde lrp_police para meter al esposado en un vehículo.
-- Hace TODO el trámite acá mismo (desapegar → esperar → sentar) en un solo
-- hilo, en vez de que lrp_police llame TaskWarpPedIntoVehicle por su cuenta
-- justo después de disparar este evento: el esposado seguía FÍSICAMENTE
-- apegado al oficial (AttachEntityToEntity) en el instante exacto del warp,
-- lo que hacía fallar el primer intento de "Meter al coche" (necesitaba
-- doble clic). El pequeño Wait entre desapegar y sentar le da tiempo al
-- motor a procesar el desapego antes de la tarea de asiento.
RegisterNetEvent('lrp_core:meterEsposadoEnVehiculo')
AddEventHandler('lrp_core:meterEsposadoEnVehiculo', function(vehiculo, asiento)
    if escoltando then
        escoltando = false

        local ped = PlayerPedId()
        DetachEntity(ped, true, false)
        SetPlayerControl(PlayerId(), true, 0)
        ClearPedTasksImmediately(ped)
        RemoveAnimDict(DICT_CAMINAR_ESPOSADO)
        RemoveAnimDict(DICT_CORRER_ESPOSADO)
        Wait(150)
    end

    TaskWarpPedIntoVehicle(PlayerPedId(), vehiculo, asiento)
end)

-- ─────────────────────────────────────────────────────────────
-- Sacar del coche: el policía usa la opción en ox_target y el
-- servidor reenvía este evento al esposado para que salga
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_police:forzarSalidaVehiculo')
AddEventHandler('lrp_police:forzarSalidaVehiculo', function()
    CreateThread(function()
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if not DoesEntityExist(veh) then return end
        -- Sacar instantáneamente sin animación (flag 16 = warp out)
        TaskLeaveVehicle(ped, veh, 16)

        -- Esperar a que la tarea lo saque de la lista de ocupantes (en vez
        -- de un tiempo fijo).
        local intentos = 0
        while IsPedInAnyVehicle(ped, false) and intentos < 40 do
            Wait(50)
            intentos = intentos + 1
        end

        -- Cancelar la tarea de "bajarse" ANTES de reposicionar: aunque ya no
        -- figure como ocupante, la tarea seguía terminando sola unos ~2s
        -- después (su propia animación de bajada) y en ese momento pisaba
        -- nuestro reposicionamiento, volviendo a meterlo en medio del auto.
        ClearPedTasksImmediately(ped)

        -- El flag 16 (instantáneo) saca al ped de la lista de ocupantes pero
        -- NO lo reposiciona afuera -- quedaba parado atravesando el centro
        -- del auto (sin colisión real con él), fuera del alcance de
        -- ox_target para desesposarlo o escoltarlo de nuevo. Se reposiciona
        -- SIEMPRE al costado, no solo como respaldo cuando sigue "adentro".
        local destino = GetOffsetFromEntityInWorldCoords(veh, 2.5, 0.0, 0.0)
        DetachEntity(ped, true, false)
        SetEntityCoordsNoOffset(ped, destino.x, destino.y, destino.z, true, true, true)
        SetEntityHeading(ped, GetEntityHeading(veh))

        -- Restaurar animación de esposado tras salir del vehículo
        if esposado then
            reproducirIdleEsposado(ped)
        end
    end)
end)

-- ─────────────────────────────────────────────────────────────
-- Editor de apariencia mandado por un admin (/menuropa [id]) -- se abre acá,
-- en la pantalla de QUIEN LO RECIBE, porque ox-appearance solo puede operar
-- sobre el propio ped local (no hay forma de editar la apariencia de otro
-- jugador de manera remota). Al guardar, se dispara el mismo evento que usa
-- el resto de ox-appearance para persistir ('fivem-appearance:save') -- el
-- identificador ya quedó registrado en el server al cargar el personaje
-- (ver lrp_characters/server/characters.lua, exports['ox-appearance']:load).
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_core:abrirMenuApariencia')
AddEventHandler('lrp_core:abrirMenuApariencia', function()
    lib.notify({ type = 'inform', description = 'Un admin te abrió el editor de apariencia.', duration = 6000 })

    exports['ox-appearance']:startPlayerCustomization(function(appearance)
        if appearance then
            TriggerServerEvent('fivem-appearance:save', appearance)
            lib.notify({ type = 'success', description = 'Apariencia guardada.' })
        end
    end, {
        ped          = true,
        headBlend    = true,
        faceFeatures = true,
        headOverlays = true,
        components   = true,
        props        = true,
        tattoos      = true,
    })
end)

-- ─────────────────────────────────────────────────────────────
-- /zone deshabilitado (2026-08-09, auditoría de comandos pedida por el
-- usuario para un server de rol serio). Viene de fábrica en ox_lib
-- (resource/zoneCreator/client.lua) -- herramienta de DESARROLLADOR para
-- dibujar zonas y sacar coordenadas para código, SIN ninguna restricción:
-- cualquier jugador podía usarla. No da ventaja real (no es plata/items),
-- pero no tiene sentido que un jugador común la tenga. Es client-side (no
-- existe versión server de este comando), así que el override también va
-- del lado del cliente -- mismo truco que /logout y /deletechar: se
-- registra el mismo nombre de nuevo, y como 'ox_lib' es dependencia de
-- este recurso (fxmanifest.lua) siempre carga antes, así que este
-- override es el que gana.
RegisterCommand('zone', function()
    lib.notify({ type = 'error', description = 'Comando deshabilitado en este server.' })
end, false)

-- ─────────────────────────────────────────────────────────────
-- /verme -- diagnóstico y arreglo del personaje "transparente"
-- (2026-08-22). Nació de un bug real: tras abrir el menú de emotes el
-- personaje quedaba traslúcido, "como si la ropa no funcionara".
--
-- Sirve para separar DOS causas que se ven casi igual pero se arreglan
-- distinto, y que a ojo son imposibles de distinguir:
--
--   a) ALPHA: algún script dejó el ped en modo traslúcido
--      (SetEntityAlpha). Es 100% local y desaparece al reconectar. Lo
--      arregla este mismo comando al instante.
--   b) ROPA: el personaje tiene componentes inválidos guardados (un
--      drawable/textura que no existe para ese modelo). Eso SÍ sobrevive
--      a reconectar y hay que corregirlo en el vestidor o en la base.
--
-- Si el alpha sale en 255 y aun así te ves transparente, es (b).
-- ─────────────────────────────────────────────────────────────
local COMPONENTES_ROPA = {
    [0]  = 'cara',
    [1]  = 'máscara',
    [2]  = 'pelo',
    [3]  = 'torso/brazos',
    [4]  = 'piernas',
    [5]  = 'mochila',
    [6]  = 'zapatos',
    [7]  = 'accesorio',
    [8]  = 'camiseta interior',
    [9]  = 'chaleco',
    [10] = 'calcomanías',
    [11] = 'parte de arriba',
}

RegisterCommand('verme', function()
    local ped = PlayerPedId()

    -- Causa (a): transparencia por alpha. Local, se va al reconectar.
    local alphaAntes = GetEntityAlpha(ped)
    ResetEntityAlpha(ped)
    SetEntityVisible(ped, true, false)

    -- Causa (b): componentes de ropa inválidos. Un drawable solo es válido
    -- si está entre 0 y GetNumberOfPedDrawableVariations()-1 PARA EL MODELO
    -- ACTUAL. Si quedó guardado uno más alto (típico cuando la ropa se
    -- guardó con un pack de ropa cargado que ahora no está, o cuyos índices
    -- se corrieron al agregar/sacar otro pack), GTA no encuentra la prenda y
    -- renderiza esa parte del cuerpo INVISIBLE -- se ve igual que si el
    -- personaje fuera transparente, que es como lo describe todo el mundo.
    local modelo     = GetEntityModel(ped)
    local esFreemode = modelo == `mp_m_freemode_01` or modelo == `mp_f_freemode_01`

    print(('[VERME] alpha=%d | modelo=%s (freemode=%s)')
        :format(alphaAntes, tostring(modelo), tostring(esFreemode)))

    local rotos = {}
    for id = 0, 11 do
        local actual   = GetPedDrawableVariation(ped, id)
        local total    = GetNumberOfPedDrawableVariations(ped, id)
        -- La TEXTURA también puede ser inválida aunque el drawable exista:
        -- una prenda con textura fuera de rango se renderiza invisible o
        -- rota, igual que si faltara el drawable entero.
        local textura  = GetPedTextureVariation(ped, id)
        local totalTex = GetNumberOfPedTextureVariations(ped, id, actual)

        local malDrawable = total > 0 and actual >= total
        local malTextura  = (not malDrawable) and totalTex > 0 and textura >= totalTex
        -- totalTex == 0 con un drawable válido significa que la prenda no
        -- tiene NINGUNA textura cargada: es el caso típico de "el modelo
        -- está pero su .ytd no llegó al cliente" -> se ve invisible.
        local sinTexturas = (not malDrawable) and totalTex == 0

        print(('[VERME]   %-18s id=%2d  dib=%4d/%-4d  tex=%2d/%-3d %s')
            :format(COMPONENTES_ROPA[id] or '?', id, actual, total - 1, textura, totalTex - 1,
                    malDrawable and '<-- DIBUJO INVALIDO'
                    or malTextura and '<-- TEXTURA INVALIDA'
                    or sinTexturas and '<-- SIN TEXTURAS'
                    or ''))

        if malDrawable or malTextura or sinTexturas then
            rotos[#rotos + 1] = {
                id     = id,
                nombre = COMPONENTES_ROPA[id] or ('componente ' .. id),
                actual = actual,
                maximo = total - 1,
            }
        end
    end

    print(('[VERME] total con problemas: %d'):format(#rotos))

    if #rotos > 0 then
        -- Se reemplaza SOLO lo que está roto, por la variante 0 (la básica,
        -- que siempre existe). El resto del look no se toca.
        local nombres = {}
        for _, c in ipairs(rotos) do
            SetPedComponentVariation(ped, c.id, 0, 0, 0)
            nombres[#nombres + 1] = c.nombre
        end

        lib.notify({
            type        = 'success',
            description = ('Tenías %d prenda(s) inválida(s): %s. Las puse en la versión básica -- ya deberías verte. Pasá por el vestidor para elegir la ropa que quieras.')
                :format(#rotos, table.concat(nombres, ', ')),
            duration    = 15000,
        })
        return
    end

    if alphaAntes < 255 then
        lib.notify({
            type        = 'success',
            description = ('Era transparencia (alpha %d). Ya te la saqué.'):format(alphaAntes),
            duration    = 10000,
        })
    else
        lib.notify({
            type        = 'inform',
            description = 'No encontré nada raro: alpha 255 y toda la ropa válida. Si aun así te ves mal, avisale a Claude con lo que salga en F8.',
            duration    = 12000,
        })
    end
end, false)
