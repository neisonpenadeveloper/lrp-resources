-- ─────────────────────────────────────────────────────────────
-- Vigía de patrones de aimbot (2026-08-09) -- parte 2 del pedido del
-- usuario ("blindar el server anti hacks", con foco en aimbot). NO se
-- puede ver hacia dónde apunta un jugador -- eso es 100% del lado del
-- cliente, el servidor nunca lo recibe. Lo que SÍ se puede ver acá son
-- las CONSECUENCIAS: un % de headshots muchísimo más alto de lo
-- humanamente normal, sostenido en el tiempo.
--
-- Se engancha a 'weaponDamageEvent' -- evento NATIVO de FiveM que el
-- servidor recibe directo cada vez que un disparo pega de verdad (no
-- algo que haya que calcular a mano), filtrado a SOLO golpes
-- jugador-contra-jugador (los NPCs no cuentan para el promedio).
--
-- OJO -- bug real y conocido de FiveM, sigue abierto (github.com/
-- citizenfx/fivem/issues/2848): en algunas versiones del build del
-- servidor, `data.hitComponent` (qué hueso pegó el disparo) siempre da
-- 0, sin importar dónde pegó de verdad. Si eso pasa acá, este vigía NO
-- puede funcionar -- no es que no detecte cabezazos, es que la
-- información ni siquiera le llega. Por eso hay un autodiagnóstico: si
-- después de bastantes golpes reales NUNCA se vio un hueso distinto de
-- 0, manda UN aviso a Discord explicando el problema, en vez de
-- quedarse calladamente inútil sin que nadie se entere.
-- ─────────────────────────────────────────────────────────────

-- Bone tag de la cabeza en el esqueleto de un ped (SKEL_Head) -- valor
-- fijo del juego, no cambia entre versiones ni personajes.
local HUESO_CABEZA = 31086

local UMBRAL_MUESTRAS   = 12    -- mínimo de golpes antes de evaluar (evita falsos positivos con pocos datos)
local UMBRAL_PORCENTAJE = 75    -- % de headshots a partir del cual se considera sospechoso
local VENTANA_MAXIMA    = 40    -- después de esta cantidad de golpes, se reinicia el conteo (no queda pegado en un % viejo para siempre)
local COOLDOWN_AVISO_MS = 10 * 60 * 1000 -- no repetir aviso del MISMO jugador antes de 10 minutos

local historial = {} -- [charId] = { headshots = n, total = n, ultimoAviso = 0 }

-- Autodiagnóstico del bug de hitComponent -- cuenta SIEMPRE, para todos
-- los golpes jugador-vs-jugador, sin importar si son de un charId
-- puntual o no.
local golpesVistos      = 0
local golpesConHueso0   = 0
local avisoBugMandado   = false

AddEventHandler('weaponDamageEvent', function(sender, data)
    if not data or not data.hitGlobalIds or #data.hitGlobalIds == 0 then return end

    local atacanteSrc = tonumber(sender)
    if not atacanteSrc then return end

    -- BUG corregido (2026-08-09): 'IsEntityAPed' e 'IsPedAPlayer' son
    -- natives SOLO DE CLIENTE -- no existen del lado del servidor, tiraban
    -- "attempt to call a nil value" y rompían este evento cada vez que
    -- alguien pegaba un tiro. Reemplazado por el equivalente que sí
    -- funciona server-side: 'GetEntityType' (1 = ped, sirve para
    -- jugadores Y NPCs) + confirmar que el DUEÑO de red de esa entidad
    -- tiene justo ESE ped como su ped real (GetPlayerPed) -- así se
    -- descarta un NPC de un solo paso, sin necesitar ningún native de
    -- cliente.
    local entidadGolpeada = NetworkGetEntityFromNetworkId(data.hitGlobalIds[1])
    if not DoesEntityExist(entidadGolpeada) or GetEntityType(entidadGolpeada) ~= 1 then return end

    local victimaSrc = NetworkGetEntityOwner(entidadGolpeada)
    if not victimaSrc or victimaSrc <= 0 or victimaSrc == atacanteSrc then return end
    if GetPlayerPed(victimaSrc) ~= entidadGolpeada then return end -- NPC, no cuenta para el promedio

    local atacante = Ox.GetPlayer(atacanteSrc)
    if not atacante or not atacante.charId then return end

    -- Autodiagnóstico -- se cuenta antes que nada más, incluso si
    -- después el golpe no llega a sumar al historial por algún motivo.
    golpesVistos = golpesVistos + 1
    if not data.hitComponent or data.hitComponent == 0 then
        golpesConHueso0 = golpesConHueso0 + 1
    end
    if not avisoBugMandado and golpesVistos >= 40 and golpesConHueso0 == golpesVistos then
        avisoBugMandado = true
        enviarEmbedSeguridad(
            '⚠️ Vigía de aimbot posiblemente inútil',
            ('Los últimos %d disparos jugador-contra-jugador NO trajeron ningún dato de qué hueso pegó (siempre 0/vacío). Esto es un bug conocido de FiveM en algunas versiones del build del servidor (github.com/citizenfx/fivem/issues/2848), no un problema de este código. Mientras esto siga así, el %% de headshots que calcula este vigía NO es confiable.'):format(golpesVistos),
            15844367 -- amarillo
        )
    end

    local h = historial[atacante.charId]
    if not h then
        h = { headshots = 0, total = 0, ultimoAviso = 0 }
        historial[atacante.charId] = h
    end

    h.total = h.total + 1
    if data.hitComponent == HUESO_CABEZA then
        h.headshots = h.headshots + 1
    end

    if h.total >= UMBRAL_MUESTRAS then
        local porcentaje = (h.headshots / h.total) * 100
        local ahora       = GetGameTimer()

        if porcentaje >= UMBRAL_PORCENTAJE and (ahora - h.ultimoAviso) > COOLDOWN_AVISO_MS then
            h.ultimoAviso = ahora

            local okNombre, nombreRp = pcall(function() return atacante.get('name') end)
            local nombre = (okNombre and nombreRp) or GetPlayerName(atacanteSrc) or ('charId ' .. atacante.charId)

            enviarEmbedSeguridad(
                '🎯 Posible aimbot -- revisar',
                ('**%s** (ID %s) tiene %.0f%% de headshots en los últimos %d disparos (%d de %d) -- muy por arriba de lo humanamente normal. Esto es una SOSPECHA por patrón, no una prueba -- revisar antes de tomar cualquier acción.'):format(
                    nombre, atacanteSrc, porcentaje, h.total, h.headshots, h.total),
                15158332 -- rojo
            )
        end
    end

    -- Reinicia la ventana para no quedar pegado en el mismo % para
    -- siempre (un jugador que jugó mal un rato y después mejora, o al
    -- revés, tiene que poder reflejarse en muestras nuevas).
    if h.total >= VENTANA_MAXIMA then
        h.total     = 0
        h.headshots = 0
    end
end)
