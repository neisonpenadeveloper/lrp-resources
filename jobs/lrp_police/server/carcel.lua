-- ─────────────────────────────────────────────────────────────
-- Sistema de prisión: un oficial en servicio envía a un jugador ESPOSADO
-- a prisión por unos minutos reales desde el panel de búsqueda (F7).
-- La condena se guarda en la DB (duración original + hora de fin), así que
-- desconectarse no la evita -- si se desconecta a mitad de condena, al
-- reconectar la condena se REINICIA entera desde el principio (más simple
-- que retomar el tiempo exacto que faltaba, y sigue sin poder evadirse:
-- de hecho es un castigo más duro, no un atajo). El servidor es quien
-- decide cuándo liberar y a dónde teletransportar, nunca el cliente.
-- ─────────────────────────────────────────────────────────────

MySQL.ready(function()
    MySQL.query([[
        CREATE TABLE IF NOT EXISTS lrp_carcel (
            character_id      INT UNSIGNED NOT NULL PRIMARY KEY,
            fin_condena       INT UNSIGNED NOT NULL,
            duracion_segundos INT UNSIGNED NOT NULL DEFAULT 60,
            FOREIGN KEY (character_id) REFERENCES characters(charId) ON DELETE CASCADE
        )
    ]])
end)

-- Sin `local` a propósito: server/buscador.lua también la usa (para saber
-- si el personaje buscado está conectado ahora mismo).
function ObtenerSourcePorCharId(charId)
    for _, playerId in ipairs(GetPlayers()) do
        local src = tonumber(playerId)
        local p   = Ox.GetPlayer(src)
        if p and p.charId == charId then return src end
    end
    return nil
end

-- Sin `local` a propósito: server/buscador.lua también la usa (para mostrar
-- en la ficha si el detenido está en una celda ahora mismo). Se consulta la
-- posición real del ped en el servidor -- no un flag que mande el cliente --
-- así no se puede falsear estando afuera de la celda.
function estaEnCelda(targetId)
    local ped = GetPlayerPed(targetId)
    if not ped or ped == 0 then return false end

    local coords = GetEntityCoords(ped)
    for _, celda in ipairs(Config.Celdas) do
        if #(coords - vector3(celda.x, celda.y, celda.z)) <= Config.RadioCelda then
            return true
        end
    end
    return false
end

-- Revisa si ya se cumplió la condena de `charId`; si es así, la borra de la
-- DB y libera. IMPORTANTE: solo libera si el jugador está CONECTADO ahora
-- mismo -- la condena nunca se da por cumplida mientras está desconectado,
-- sin importar cuánto tiempo real pase mientras está afuera. Si no está
-- conectado, no se toca nada: al reconectar, 'ox:playerLoaded' la reinicia
-- entera de cero (ver más abajo).
local function intentarLiberar(charId)
    local src = ObtenerSourcePorCharId(charId)
    if not src then return end

    local fila = MySQL.query.await('SELECT fin_condena FROM lrp_carcel WHERE character_id = ?', { charId })
    if not fila or not fila[1] then return end
    if os.time() < fila[1].fin_condena then return end

    MySQL.update('DELETE FROM lrp_carcel WHERE character_id = ?', { charId })

    Player(src).state:set('enPrision', false, true)
    TriggerClientEvent('lrp_police:liberarDePrision', src, Config.SalidaPrision)
end

local function programarLiberacion(charId, segundos)
    CreateThread(function()
        Wait(segundos * 1000)
        intentarLiberar(charId)
    end)
end

-- Enviar a un jugador CONECTADO y ESPOSADO a prisión por `minutos` minutos
-- reales (solo valores de Config.TiemposPrision).
RegisterNetEvent('lrp_police:enviarAPrision')
AddEventHandler('lrp_police:enviarAPrision', function(charId, minutos)
    local src = source
    if not exports['lrp_police']:estaEnServicio(src) then return end

    minutos = tonumber(minutos)
    local esValido = false
    for _, m in ipairs(Config.TiemposPrision) do
        if m == minutos then esValido = true; break end
    end
    if not esValido then return end

    -- El cliente manda el charId (fijo en DB), no el ID de sesión -- hay
    -- que resolverlo acá contra los jugadores conectados ahora mismo.
    local targetId = ObtenerSourcePorCharId(charId)
    if not targetId then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Ese jugador no está conectado.' })
    end
    if not Player(targetId).state.isCuffed then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Tenés que esposarlo antes de enviarlo a prisión.' })
    end
    if not estaEnCelda(targetId) then
        return TriggerClientEvent('ox_lib:notify', src, { type = 'error', description = 'Tenés que meterlo dentro de una celda antes de enviarlo a prisión.' })
    end

    local segundos   = minutos * 60
    local finCondena = os.time() + segundos

    MySQL.query(
        'INSERT INTO lrp_carcel (character_id, fin_condena, duracion_segundos) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE fin_condena = ?, duracion_segundos = ?',
        { charId, finCondena, segundos, finCondena, segundos }
    )

    -- Deja de estar esposado/escoltado -- de acá en más lo maneja el
    -- sistema de prisión (freeze + temporizador propio). El state bag
    -- 'enPrision' (segundos de condena) es lo único que necesita el
    -- cliente -- se sincroniza solo, sin depender de que esté escuchando
    -- un evento justo en el momento exacto.
    TriggerClientEvent('lrp_core:desEsposar', targetId)
    Player(targetId).state:set('enPrision', segundos, true)

    TriggerClientEvent('ox_lib:notify', src, {
        type        = 'success',
        description = ('Enviado a prisión por %d minuto%s.'):format(minutos, minutos > 1 and 's' or ''),
    })

    programarLiberacion(charId, segundos)
end)

-- Al conectarse (o reconectarse) con un personaje que todavía debe una
-- condena, se REINICIA entera desde el principio -- no puede "escapar"
-- desconectándose (al contrario: cada desconexión a mitad de condena la
-- vuelve a empezar de cero). El state bag 'enPrision' (segundos de condena)
-- se sincroniza solo con el cliente en cuanto esté listo -- a diferencia de
-- un evento (TriggerClientEvent) o un callback preguntado justo al conectar,
-- un state bag ya escrito se lee bien sin importar cuándo el cliente
-- empiece a escuchar (AddStateBagChangeHandler dispara con el valor actual
-- apenas se registra, no solo con cambios futuros).
AddEventHandler('ox:playerLoaded', function(source, userId, charId)
    local fila = MySQL.query.await('SELECT duracion_segundos FROM lrp_carcel WHERE character_id = ?', { charId })
    if not fila or not fila[1] then return end

    local duracion   = fila[1].duracion_segundos
    local finCondena = os.time() + duracion

    MySQL.update('UPDATE lrp_carcel SET fin_condena = ? WHERE character_id = ?', { finCondena, charId })

    Player(source).state:set('enPrision', duracion, true)
    programarLiberacion(charId, duracion)
end)
