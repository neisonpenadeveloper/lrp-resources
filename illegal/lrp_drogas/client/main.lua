-- ─────────────────────────────────────────────────────────────
-- Sistema de drogas -- marihuana, rediseño 2026-08-05 ("Moño de
-- marihuana"). Plantas silvestres fijas: [E] cerca de la planta -- "Cortar
-- planta de marihuana", barra de 5s + animación, servidor valida
-- distancia/cooldown/banda y entrega el ítem.
-- ─────────────────────────────────────────────────────────────

local function mostrarAviso(texto)
    SetTextFont(4)
    SetTextScale(0.35, 0.35)
    SetTextColour(255, 255, 255, 215)
    SetTextOutline()
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString(texto)
    DrawText(0.5, 0.85)
end

-- Animación de cortar -- reintento seguro (mismo criterio que se usaba
-- antes para plantar/cosechar): se valida con DoesAnimDictExist ANTES de
-- usarla, si el dict no existe en este build del juego se salta a la
-- siguiente opción sin romper la barra de progreso.
local function elegirAnimacion(candidatos)
    for _, c in ipairs(candidatos) do
        if DoesAnimDictExist(c.dict) then
            return c
        end
    end
    return nil
end

local ANIM_CORTAR = elegirAnimacion({
    { dict = 'pickup_object', clip = 'pickup_low' },
    { dict = 'mp_common',     clip = 'givetake1_a' },
})

-- Animación de procesar -- la primera opción es la misma que usa el
-- hotwire de lrp_carlock (manos trabajando), ya confirmada funcionando en
-- este server.
local ANIM_PROCESAR = elegirAnimacion({
    { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', clip = 'machinic_loop_mechandplayer' },
    { dict = 'mp_common',                                 clip = 'givetake1_a' },
})

local puntosSilvestres = {}
for i, p in ipairs(Config.PuntosSilvestres) do
    puntosSilvestres[i] = vec3(p.x, p.y, p.z)
end

local function cortarPlanta(indice)
    local completo = lib.progressBar({
        duration  = 5000,
        label     = 'Cortando planta...',
        canCancel = true,
        disable   = { move = true, car = true, combat = true },
        anim      = ANIM_CORTAR,
    })

    if completo then
        lib.callback.await('lrp_drogas:recogerSilvestre', false, indice) -- notifica server-side
    end
end

local debounce = 0

CreateThread(function()
    while true do
        local sleep = 1000
        local pedCoords = GetEntityCoords(PlayerPedId())

        for indice, punto in ipairs(puntosSilvestres) do
            local dist = #(pedCoords - punto)
            if dist <= Config.RadioInteraccion then
                sleep = 0
                -- GlobalState solo para UI (el servidor sigue validando el
                -- cooldown real en 'recogerSilvestre') -- evita que el
                -- jugador se coma toda la barra de 5s para recién ahí
                -- enterarse que estaba en cooldown.
                local listoEn = GlobalState['lrp_drogas_silv_' .. indice]
                local restante = listoEn and (listoEn - os.time()) or 0

                if restante > 0 then
                    mostrarAviso(('Esperá %ds'):format(restante))
                else
                    mostrarAviso('[E] 🌿 Cortar planta de marihuana')
                    if GetGameTimer() > debounce and IsDisabledControlJustReleased(0, 38) then
                        debounce = GetGameTimer() + 1500
                        cortarPlanta(indice)
                    end
                end
            elseif dist <= 20.0 then
                sleep = 0
            end
        end

        Wait(sleep)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Punto de procesado -- "Procesar Marihuana": 1x Bolsa plástica vacía +
-- 5x Moño de marihuana -> 1x Bolsa de marihuana.
-- ─────────────────────────────────────────────────────────────
local puntoProcesado = vec3(Config.PuntoProcesado.x, Config.PuntoProcesado.y, Config.PuntoProcesado.z)

-- Cancelación con [E] (no la tecla default de ox_lib) -- mismo patrón que
-- usaba antes la venta a peatones de la calle: un hilo aparte que detecta
-- [E] mientras la barra está activa y llama a lib.cancelProgress().
local function escucharCancelacion(activo)
    CreateThread(function()
        while activo.valor do
            if IsDisabledControlJustPressed(0, 38) then
                lib.cancelProgress()
                break
            end
            Wait(0)
        end
    end)
end

local procesoDebounce = 0

CreateThread(function()
    while true do
        local sleep = 1000
        local pedCoords = GetEntityCoords(PlayerPedId())
        local dist = #(pedCoords - puntoProcesado)

        if dist <= Config.RadioProcesado then
            sleep = 0
            mostrarAviso('[E] ⚗️ Procesar Marihuana')
            if GetGameTimer() > procesoDebounce and IsDisabledControlJustReleased(0, 38) then
                procesoDebounce = GetGameTimer() + 2000

                -- Chequeo local ANTES de arrancar la barra -- si falta algo,
                -- avisa qué exactamente y ni arranca (bug reportado
                -- 2026-08-05: antes se comía los 10s completos para recién
                -- al final decir que faltaba un material). Esto es solo UX,
                -- el servidor vuelve a validar todo igual en 'procesarBolsa'.
                local faltante = false
                for _, req in ipairs(Config.ProcesarRequisitos) do
                    local tiene = exports.ox_inventory:Search('count', req.item) or 0
                    if tiene < req.cantidad then
                        faltante = true
                        lib.notify({
                            type        = 'error',
                            description = ('Te falta %dx %s.'):format(req.cantidad - tiene, req.label or req.item),
                            duration    = 2000,
                        })
                    end
                end

                if not faltante then
                    local activo = { valor = true }
                    escucharCancelacion(activo)

                    -- Sonido de fondo mientras procesa -- tick mecánico cada
                    -- ~1.2s (sonidos nativos base del juego, sin banco DLC).
                    CreateThread(function()
                        while activo.valor do
                            PlaySoundFrontend(-1, 'Nav_up_down', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
                            Wait(1200)
                        end
                    end)

                    local completo = lib.progressBar({
                        duration  = Config.ProcesarDuracion,
                        label     = 'Procesando marihuana... [E] para cancelar',
                        canCancel = true,
                        disable   = { move = true, car = true, combat = true },
                        anim      = ANIM_PROCESAR,
                    })

                    activo.valor = false -- corta el hilo de cancelación y el de sonido

                    if completo then
                        local ok = lib.callback.await('lrp_drogas:procesarBolsa', false)
                        if ok then
                            PlaySoundFrontend(-1, 'Menu_Accept', 'Phone_SoundSet_Default', true)
                        end
                    else
                        lib.notify({ type = 'error', description = 'Cancelaste el procesado.' })
                    end
                end
            end
        elseif dist <= 20.0 then
            sleep = 0
        end

        Wait(sleep)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Venta de Bolsa de Marihuana a peatones de la calle (restaurado
-- 2026-08-07) -- escanea cualquier ped humano cercano, EXCLUYENDO los
-- NPCs de sistema (armas ilegales, vendedor de bolsas -- marcados con el
-- statebag 'lrp_npc_sistema') para no competir por la tecla [E] con sus
-- propios menús (mismo bug ya resuelto una vez en el sistema viejo).
-- ─────────────────────────────────────────────────────────────
local ofreciendoVenta = false

local function pedMasCercano()
    local pedJugador = PlayerPedId()
    local coords = GetEntityCoords(pedJugador)
    local mejor, mejorDist = nil, Config.RadioVentaNPC

    for _, ped in ipairs(GetGamePool('CPed')) do
        if ped ~= pedJugador and DoesEntityExist(ped) and not IsPedAPlayer(ped)
            and IsPedHuman(ped) and not IsPedDeadOrDying(ped, true)
            and not Entity(ped).state.lrp_npc_sistema then
            local dist = #(coords - GetEntityCoords(ped))
            if dist < mejorDist then
                mejor, mejorDist = ped, dist
            end
        end
    end

    return mejor
end

-- Le devuelve al peatón su IA normal (reaccionar/huir por su cuenta).
-- Se llama al cerrar el diálogo o al resolverse un resultado que no le da
-- una tarea propia -- si el NPC quedó huyendo o peleando NO hay que tocarlo,
-- porque eso le pisaría la tarea que se le acaba de dar.
local function restaurarIA(ped)
    if not DoesEntityExist(ped) then return end
    if IsPedInCombat(ped, PlayerPedId()) or IsPedFleeing(ped) then return end

    SetBlockingOfNonTemporaryEvents(ped, false)
    SetPedFleeAttributes(ped, 785, true) -- valor default aproximado de un ped ambiental

    -- Le suelta el TaskStandStill largo de la conversación -- sin esto el
    -- peatón se quedaba clavado en la vereda hasta que se le cumpliera el
    -- tiempo, incluso después de una venta que salió bien.
    ClearPedTasks(ped)
end

-- El NPC se enoja, saca un arma y ataca de verdad (TaskCombatPed sobre SU
-- ped local, no es una muerte automática sin salida -- el jugador puede
-- pelear o escapar). El arma sale de Config.ArmasAtaqueNPC: con cuchillo es
-- peligroso solo de cerca, con pistola también a distancia.
local function iniciarAtaqueNPC(ped)
    if not DoesEntityExist(ped) then return end

    local jugador = PlayerPedId()
    local armas   = Config.ArmasAtaqueNPC
    local arma    = armas[math.random(#armas)]

    -- BUG corregido 2026-08-22 (reportado: "sacó una pistola pero se fue
    -- caminando, no me atacó"): durante la conversación al NPC se le da un
    -- TaskStandStill largo, y esa tarea le queda EN LA COLA. TaskCombatPed
    -- se encola detrás en vez de tomar el control, así que el NPC terminaba
    -- el standstill y volvía a su rutina de caminar, con el arma en la mano
    -- pero sin pelear nunca. Hay que vaciarle la cola primero.
    ClearPedTasksImmediately(ped)
    SetBlockingOfNonTemporaryEvents(ped, false)

    -- Un peatón civil prefiere HUIR antes que pelear: con los flee
    -- attributes puestos, TaskCombatPed se cancela solo a los pocos frames.
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 46, true) -- BF_AlwaysFight -- no se arrepiente
    SetPedCombatAttributes(ped, 5, true)  -- BF_CanFightArmedPedsWhenNotArmed
    SetPedCombatAttributes(ped, 0, true)  -- BF_CanUseCover
    SetPedCombatMovement(ped, 2)          -- 2 = avanza hacia el objetivo
    SetPedCombatRange(ped, 2)             -- 2 = pelea de lejos también
    SetPedAlertness(ped, 3)               -- 3 = totalmente alerta
    SetPedAccuracy(ped, 40)               -- ni infalible ni inofensivo
    SetPedSeeingRange(ped, 100.0)
    SetPedHearingRange(ped, 100.0)
    -- Sin esto el ped abandona la pelea apenas se distrae con cualquier cosa.
    SetPedKeepTask(ped, true)

    GiveWeaponToPed(ped, arma, 250, false, true)
    SetCurrentPedWeapon(ped, arma, true)

    SetPedAsEnemy(ped, true)
    TaskCombatPed(ped, jugador, 0, 16)
end

-- El NPC sale corriendo y gritando. TaskReactAndFleePed es el mismo
-- comportamiento que usa GTA cuando un peatón ve un arma o un atropello --
-- corre de verdad, esquivando, no en línea recta.
local function iniciarHuidaNPC(ped)
    if not DoesEntityExist(ped) then return end

    -- Mismo motivo que en iniciarAtaqueNPC: sin vaciar la cola, el
    -- TaskStandStill de la conversación gana y el NPC se queda parado (o
    -- vuelve a caminar tranquilo) en vez de salir corriendo.
    ClearPedTasksImmediately(ped)
    SetBlockingOfNonTemporaryEvents(ped, false)

    -- Flee attributes que SÍ queremos acá (al revés que en el ataque):
    -- 1 = usa vehículos para escapar, 2 = puede gritar pidiendo ayuda.
    SetPedFleeAttributes(ped, 0, false)
    SetPedAlertness(ped, 3)
    SetPedKeepTask(ped, true)

    PlayPedAmbientSpeechNative(ped, 'GENERIC_FRIGHTENED_HIGH', 'SPEECH_PARAMS_FORCE_SHOUTED_CRITICAL')
    TaskReactAndFleePed(ped, PlayerPedId())
end

local function procesarResultado(resultado, monto, ped)
    if resultado == 'acepta' then
        lib.notify({ type = 'success', description = ('El NPC te compró la bolsa por $%d.'):format(monto) })
        restaurarIA(ped)

    elseif resultado == 'rechaza' then
        lib.notify({
            type = 'error',
            description = 'El NPC te rechazó y sacó el teléfono para llamar a la policía.',
            duration = 6000,
        })
        restaurarIA(ped)

    elseif resultado == 'huye' then
        lib.notify({
            type = 'error',
            description = '¡El NPC salió corriendo y gritando! Va a llamar a la policía.',
            duration = 6000,
        })
        iniciarHuidaNPC(ped)

    elseif resultado == 'ataque' then
        lib.notify({ type = 'error', description = '¡El NPC se enojó y te está atacando!', duration = 6000 })
        iniciarAtaqueNPC(ped)
    end
end

-- Deja el diálogo cerrado del todo: el peatón vuelve a su vida y el loop
-- del [E] se destraba. Tiene que llamarse por TODOS los caminos de salida
-- (canceló, cerró el panel, se resolvió el resultado), si no el jugador
-- queda sin poder hablar con nadie más.
local function terminarDialogo(ped)
    restaurarIA(ped)
    ofreciendoVenta = false
end

-- Barra de "Ofreciendo la mercadería" -- el corazón del sistema. El
-- resultado se pide y se muestra recién AL TERMINAR (pedido del usuario
-- 2026-08-22).
--
-- Clave de diseño: al servidor NO se le pide nada hasta que la barra
-- termina entera. Por eso cancelar con [E] no tiene ningún costo -- no se
-- gasta la bolsa ni se activa el cooldown, porque el servidor ni se entera
-- del intento. Si se le pidiera el resultado antes de la barra (y la barra
-- fuera solo decorativa), cancelar igual consumiría el intento.
local function ofrecerMercaderia(ped)
    -- El NPC se queda mirando y quieto mientras lo piensa.
    if DoesEntityExist(ped) then
        TaskStandStill(ped, Config.DuracionOfrecer + 2000)
        TaskTurnPedToFaceEntity(ped, PlayerPedId(), Config.DuracionOfrecer)
    end

    local activo = { valor = true }
    escucharCancelacion(activo)

    local completo = lib.progressBar({
        duration  = Config.DuracionOfrecer,
        label     = 'Ofreciendo la mercadería...',
        canCancel = true,
        disable   = { move = true, car = true, combat = true },
    })
    activo.valor = false

    if not completo then
        lib.notify({ type = 'inform', description = 'Cortaste la conversación.' })
        return terminarDialogo(ped)
    end

    lib.callback('lrp_drogas:venderNPC', false, function(ok, resultado, monto)
        if not ok then
            lib.notify({ type = 'error', description = 'No pudiste ofrecerle nada (esperá un momento).' })
            return terminarDialogo(ped)
        end

        -- procesarResultado deja al NPC huyendo o peleando según el caso;
        -- restaurarIA (adentro de terminarDialogo) sabe no pisar esas tareas.
        procesarResultado(resultado, monto, ped)
        ofreciendoVenta = false
    end)
end

-- Panel de diálogo. Se abre AL INSTANTE al presionar [E] -- la única espera
-- del flujo está en el ofrecimiento, ver ofrecerMercaderia() arriba.
--
-- Está armado como una LISTA de opciones aunque hoy tenga una sola: la idea
-- es ir sumando más cosas para hablar con un peatón. Para agregar una,
-- basta con sumar una entrada más a `opciones` acá abajo.
local function abrirPanelDialogo(ped)
    -- ox_lib puede disparar onExit también al elegir una opción, no solo al
    -- cerrar el menú. Sin esta bandera, elegir "ofrecer" cerraría el diálogo
    -- (soltando al NPC y destrabando el [E]) justo cuando arranca la barra.
    local eligioOpcion = false
    -- Chequeo puntual, no en un loop -- por eso acá sí conviene preguntarle
    -- directo al inventario en vez de usar un valor cacheado.
    local tieneBolsa = exports.ox_inventory:Search('count', 'bolsa_marihuana') > 0

    local opciones = {
        {
            title       = '🌿 Ofrecer vender marihuana',
            description = tieneBolsa
                and 'Ofrecerle una Bolsa de Marihuana -- puede salir bien o muy mal'
                or  'No tenés ninguna Bolsa de Marihuana encima',
            icon        = 'fas fa-cannabis',
            -- Se muestra SIEMPRE, en gris cuando no se puede usar (pedido
            -- del usuario 2026-08-22) -- si se escondiera, un jugador nuevo
            -- nunca se enteraría de que esto existe.
            disabled    = not tieneBolsa,
            onSelect    = function()
                eligioOpcion = true
                -- En un hilo aparte: ofrecerMercaderia espera (barra de
                -- progreso) y no conviene bloquear el handler del menú.
                CreateThread(function() ofrecerMercaderia(ped) end)
            end,
        },
    }

    lib.registerContext({
        id      = 'lrp_drogas_dialogo_npc',
        title   = 'Hablar con el peatón',
        options = opciones,
        -- Si cierra el panel sin elegir nada, el NPC tiene que volver a su
        -- vida normal igual -- sin esto quedaría congelado en la vereda y el
        -- jugador no podría hablar con nadie más.
        onExit  = function()
            if not eligioOpcion then terminarDialogo(ped) end
        end,
    })
    lib.showContext('lrp_drogas_dialogo_npc')
end

local function ofrecerVenta(ped)
    ofreciendoVenta = true

    -- Sin esto, la IA por defecto de GTA hace que el peatón "reaccione"
    -- solo (huya o directamente pelee) apenas el jugador se le acerca o lo
    -- mira fijo -- bug reportado 2026-08-07: atacaba incluso durante la
    -- barra de carga, antes de que se resolviera ningún resultado real.
    -- Se bloquea la reacción ambiental mientras dura la conversación.
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 46, false) -- BF_CanFightArmedPedsWhenNotArmed, apagado

    -- Los dos se miran de frente mientras dura la charla.
    TaskTurnPedToFaceEntity(PlayerPedId(), ped, 1000)
    TaskTurnPedToFaceEntity(ped, PlayerPedId(), 1000)
    -- Quieto mientras el panel esté abierto -- lo libera terminarDialogo()
    -- por cualquiera de los caminos de salida.
    TaskStandStill(ped, 60000)

    if DoesEntityExist(ped) then
        -- Sin barra previa: el panel se abre al instante (pedido del usuario
        -- 2026-08-22). La única espera del flujo está en el ofrecimiento.
        abrirPanelDialogo(ped)
    else
        terminarDialogo(ped)
    end

    -- Red de seguridad: si algo sale mal y ningún camino llama a
    -- terminarDialogo, el peatón quedaría clavado en la vereda para siempre
    -- y el jugador sin poder hablar con nadie más. restaurarIA no toca a un
    -- ped peleando o huyendo, así que esto no le arruina el resultado a nadie.
    CreateThread(function()
        Wait(60000)
        terminarDialogo(ped)
    end)
end

local debounceVenta = 0

CreateThread(function()
    while true do
        local sleep = 1000

        -- OJO: acá NO va ningún chequeo de si el jugador tiene la bolsa.
        -- Hablar con un peatón está siempre disponible; lo que depende de
        -- tener mercadería es la opción de vender DENTRO del panel. Hasta el
        -- 2026-08-22 esto exigía tener la bolsa encima, y por eso el [E]
        -- "había desaparecido" para cualquiera que no anduviera cargando una.
        if not ofreciendoVenta then
            local ped = pedMasCercano()
            if ped then
                sleep = 0
                mostrarAviso('[E] Hablar')
                if GetGameTimer() > debounceVenta and IsDisabledControlJustReleased(0, 38) then
                    debounceVenta = GetGameTimer() + 2000
                    ofrecerVenta(ped)
                end
            end
        end

        Wait(sleep)
    end
end)
