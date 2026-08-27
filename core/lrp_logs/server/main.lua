-- ─────────────────────────────────────────────────────────────
-- Log genérico a Discord -- exportado para que cualquier otro recurso
-- lo use (ver ejemplos ya conectados: lrp_core/commands.lua en
-- /giveitem, lrp_dealership en la compra). Si no hay webhook
-- configurado (Config.Webhook == ''), no hace nada -- nunca rompe al
-- que lo llama.
-- ─────────────────────────────────────────────────────────────
local function enviarEmbed(titulo, descripcion, color)
    if Config.Webhook == '' then return end

    PerformHttpRequest(Config.Webhook, function() end, 'POST', json.encode({
        username = 'La Realeza RP -- Logs',
        embeds   = {
            {
                title       = titulo,
                description = descripcion,
                color       = color,
                footer      = { text = os.date('%d/%m/%Y %H:%M:%S') },
            },
        },
    }), { ['Content-Type'] = 'application/json' })
end
exports('enviarEmbed', enviarEmbed)

-- Mismo patrón que enviarEmbed, pero al canal SEPARADO del killfeed
-- (Config.WebhookMuertes) -- ver server/config.lua para el por qué.
local function enviarEmbedMuertes(titulo, descripcion, color)
    if Config.WebhookMuertes == '' then return end

    PerformHttpRequest(Config.WebhookMuertes, function() end, 'POST', json.encode({
        username = 'La Realeza RP -- Killfeed',
        embeds   = {
            {
                title       = titulo,
                description = descripcion,
                color       = color,
                footer      = { text = os.date('%d/%m/%Y %H:%M:%S') },
            },
        },
    }), { ['Content-Type'] = 'application/json' })
end

-- Mismo patrón, pero al canal de seguridad (Config.WebhookSeguridad) --
-- GLOBAL a propósito (sin 'local'), no 'local function' como las de
-- arriba, para que server/aimwatch.lua (otro archivo del mismo recurso)
-- la pueda usar -- los `local` no cruzan entre server_scripts distintos
-- de un mismo recurso, pero las funciones globales sí (mismo patrón ya
-- documentado para sourcePorCharId en lrp_mechanic).
function enviarEmbedSeguridad(titulo, descripcion, color)
    if Config.WebhookSeguridad == '' then return end

    PerformHttpRequest(Config.WebhookSeguridad, function() end, 'POST', json.encode({
        username = 'La Realeza RP -- Seguridad',
        embeds   = {
            {
                title       = titulo,
                description = descripcion,
                color       = color,
                footer      = { text = os.date('%d/%m/%Y %H:%M:%S') },
            },
        },
    }), { ['Content-Type'] = 'application/json' })
end

-- Colores de embed (decimal, no hex) -- rojo para alertas/sospechoso,
-- verde para plata que sale de un jugador (gasto normal), amarillo para
-- acciones de admin, gris oscuro para muertes.
local ROJO      = 15158332
local VERDE     = 3066993
local AMARILLO  = 15844367
local GRIS      = 2303786

exports('logAlerta', function(titulo, descripcion) enviarEmbed('🚨 ' .. titulo, descripcion, ROJO) end)
exports('logCompra', function(titulo, descripcion) enviarEmbed('💰 ' .. titulo, descripcion, VERDE) end)
exports('logAdmin',  function(titulo, descripcion) enviarEmbed('🛠️ ' .. titulo, descripcion, AMARILLO) end)
exports('logMuerte', function(titulo, descripcion) enviarEmbedMuertes('💀 ' .. titulo, descripcion, GRIS) end)

local function identificadoresDe(src)
    local lista = {}
    for _, tipo in ipairs({ 'license2', 'license', 'discord', 'steam', 'fivem' }) do
        local id = GetPlayerIdentifierByType(src, tipo)
        if id then table.insert(lista, id) end
    end
    return table.concat(lista, '\n')
end

-- ─────────────────────────────────────────────────────────────
-- Killfeed -- ver lrp_core/client/killfeed.lua para la parte que
-- detecta la muerte y manda el reporte acá.
--
-- Nombre de arma: se arma un hash->label reusando el catálogo de
-- ox_inventory (cada ítem WEAPON_* ya trae .hash y .label ahí) en vez
-- de mantener a mano una tabla de hashes de armas -- así cualquier
-- arma nueva que se agregue como ítem ya aparece con su nombre real
-- sin tocar este archivo. Las causas de muerte que NO son un arma
-- (caída, ahogo, atropello, desangrado) se completan aparte.
-- ─────────────────────────────────────────────────────────────
local ArmasPorHash = {}

CreateThread(function()
    local items = exports.ox_inventory:Items()
    for name, item in pairs(items) do
        if item.hash then
            ArmasPorHash[item.hash] = item.label or name
        end
    end
end)

local CausasNoArma = {
    [`WEAPON_FALL`]                  = 'Caída',
    [`WEAPON_DROWNING`]              = 'Ahogo',
    [`WEAPON_DROWNING_IN_VEHICLE`]   = 'Ahogo (en vehículo)',
    [`WEAPON_EXPLOSION`]             = 'Explosión',
    [`WEAPON_FIRE`]                  = 'Fuego',
    [`WEAPON_RAMMED_BY_CAR`]         = 'Embestida de vehículo',
    [`WEAPON_RUN_OVER_BY_CAR`]       = 'Atropello',
    [`WEAPON_HIT_BY_WATER_CANNON`]   = 'Cañón de agua',
    [`WEAPON_BLEEDING`]              = 'Desangrado',
    [`WEAPON_ELECTRIC_FENCE`]        = 'Cerca eléctrica',
    [`WEAPON_EXHAUSTION`]            = 'Agotamiento',
}

local function nombreDeCausa(hash)
    return ArmasPorHash[hash] or CausasNoArma[hash] or ('desconocida (hash %s)'):format(hash)
end

RegisterNetEvent('lrp_logs:reportarMuerte', function(atacanteServerId, atacanteEsJugador, causaHash, fueSuicidio, fueVehiculo, fueNpc, huboLineaDeVista)
    local victimaSrc = source
    local victima     = Ox.GetPlayer(victimaSrc)
    if not victima then return end

    -- Nombre de personaje (RP), no el nick de Rockstar -- pedido explícito
    -- del usuario, tanto para el chat del juego como para Discord. 'get'
    -- SIEMPRE con punto, nunca con dos puntos (ver comentario largo más
    -- abajo, mismo bug que getGroup).
    local okVicNombre, nombreRpVictimaEmbed = pcall(function() return victima.get('name') end)
    local nombreVictima = ('%s (charId %d)'):format((okVicNombre and nombreRpVictimaEmbed) or GetPlayerName(victimaSrc) or '?', victima.charId)
    local nombreCausa   = nombreDeCausa(causaHash)

    local descripcion
    if fueSuicidio then
        descripcion = ('☠️ **%s** murió por su cuenta\nCausa: %s'):format(nombreVictima, nombreCausa)
    elseif atacanteEsJugador and atacanteServerId then
        local atacante = Ox.GetPlayer(atacanteServerId)
        local okAtcNombre, nombreRpAtacanteEmbed = pcall(function() return atacante and atacante.get('name') end)
        local nombreAtacante = atacante and ('%s (charId %d)'):format((okAtcNombre and nombreRpAtacanteEmbed) or GetPlayerName(atacanteServerId) or '?', atacante.charId)
            or ('server id %s'):format(atacanteServerId)
        descripcion = ('🔫 **%s** mató a **%s**\nArma: %s'):format(nombreAtacante, nombreVictima, nombreCausa)

        -- Killfeed en el chat del juego (pedido del usuario, 2026-08-07) --
        -- solo jugador-vs-jugador (no NPC/vehículo/ambiental/suicidio, para
        -- no llenar el chat de ruido). Reusa los nombres RP ya calculados
        -- arriba para el embed de Discord (mismo bug de fondo, ver comentario
        -- grande sobre atacante.get('name') más arriba: 'name' NO es un
        -- state bag, se lee con .get('name') CON PUNTO -- mismo tipo de bug
        -- que Ox.GetPlayer():getGroup(), ver feedback_debug_oxcore_getgroup_dospuntos).
        local nombreConIdAtacante = ('%s (ID %s)'):format((okAtcNombre and nombreRpAtacanteEmbed) or GetPlayerName(atacanteServerId) or '?', atacanteServerId)
        local nombreConIdVictima  = ('%s (ID %s)'):format((okVicNombre and nombreRpVictimaEmbed) or GetPlayerName(victimaSrc) or '?', victimaSrc)
        TriggerClientEvent('chat:addMessage', -1, {
            color = { 255, 40, 40 },
            args  = {
                '💀 Killfeed',
                ('%s mató con %s a %s'):format(nombreConIdAtacante, nombreCausa, nombreConIdVictima),
            },
        })

        -- Parte 2 del pedido de seguridad (2026-08-09) -- el chequeo de
        -- línea de vista lo hace el CLIENTE de la víctima (el servidor no
        -- tiene el mundo/colisión cargado, no puede tirar un raycast) --
        -- ver lrp_core/client/killfeed.lua. `huboLineaDeVista == false`
        -- significa que en el instante de la muerte, entre la posición de
        -- la víctima y la del atacante había geometría sólida en el medio
        -- (pared, auto, etc.) -- posible señal de disparo "a través de
        -- pared". Es una SOSPECHA nomás (las posiciones pueden haber
        -- cambiado un poco entre el disparo real y el momento de la
        -- muerte, sobre todo en peleas rápidas) -- se manda aparte del
        -- killfeed normal, al canal de seguridad, para que un admin lo
        -- revise, nunca castiga solo.
        if huboLineaDeVista == false then
            enviarEmbedSeguridad(
                '🧱 Posible disparo sin línea de vista',
                ('**%s** mató a **%s** con %s, pero al momento de la muerte NO había línea de vista libre entre los dos (había algo sólido en el medio). Puede ser normal (las posiciones cambian rápido en una pelea) o puede ser sospechoso -- revisar.'):format(
                    nombreAtacante, nombreVictima, nombreCausa),
                AMARILLO
            )
        end
    elseif fueVehiculo then
        descripcion = ('🚗 **%s** murió atropellado/en un choque\nCausa: %s'):format(nombreVictima, nombreCausa)
    elseif fueNpc then
        descripcion = ('🤖 **%s** murió a manos de un NPC\nCausa: %s'):format(nombreVictima, nombreCausa)
    else
        descripcion = ('❔ **%s** murió\nCausa: %s'):format(nombreVictima, nombreCausa)
    end

    enviarEmbedMuertes('💀 Muerte', descripcion, GRIS)
end)

-- ─────────────────────────────────────────────────────────────
-- Vigía de saltos de dinero -- ver shared/config.lua para la
-- explicación completa de por qué existe. Revisa efectivo + banco de
-- CADA jugador conectado cada Config.IntervaloRevisionMs, sin depender
-- de que ningún otro recurso avise nada -- cubre cualquier fuente,
-- conocida o no.
-- ─────────────────────────────────────────────────────────────
local ultimoConocido = {} -- [charId] = { total = number }

local function totalDe(src, charId)
    local cash = exports.ox_inventory:GetItemCount(src, 'money') or 0
    local bank = MySQL.scalar.await('SELECT balance FROM accounts WHERE owner = ? AND isDefault = 1', { charId }) or 0
    return math.floor(cash + bank)
end

CreateThread(function()
    while true do
        Wait(Config.IntervaloRevisionMs)

        for _, playerSrc in ipairs(GetPlayers()) do
            local src    = tonumber(playerSrc)
            local player = Ox.GetPlayer(src)

            if player then
                local ok, total = pcall(totalDe, src, player.charId)
                if ok then
                    local anterior = ultimoConocido[player.charId]

                    -- Sin "anterior" (primer chequeo de esta sesión, o
                    -- recurso recién arrancado) no se compara -- evita un
                    -- falso positivo pintando como "salto" la plata que el
                    -- jugador YA tenía desde antes.
                    if anterior and (total - anterior.total) >= Config.UmbralSospechoso then
                        exports['lrp_logs']:logAlerta(
                            'Salto de dinero sospechoso',
                            ('**%s** (charId %d)\nAntes: $%d → Ahora: $%d  (**+$%d** en %ds)\n\n%s'):format(
                                GetPlayerName(src), player.charId, anterior.total, total, total - anterior.total,
                                math.floor(Config.IntervaloRevisionMs / 1000), identificadoresDe(src)
                            )
                        )
                    end

                    ultimoConocido[player.charId] = { total = total }
                end
            end
        end
    end
end)
