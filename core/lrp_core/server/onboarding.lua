-- ─────────────────────────────────────────────────────────────
-- Plata inicial para personajes nuevos (2026-08-07, auditoría de economía)
-- -- antes un personaje arrancaba en $0, sin forma de pagar ni un tanque
-- de nafta hasta conseguir el primer trabajo.
-- ─────────────────────────────────────────────────────────────

-- lrp_core no tiene una tabla Config compartida propia (a diferencia de
-- los demás recursos lrp_*) -- variable local nomás, alcanza para esto.
local PLATA_INICIAL = 500

-- 'ox:createdCharacter' es un evento SERVER-SIDE que ox_core emite una
-- sola vez, justo cuando se crea un personaje de verdad (dentro de
-- createCharacter, antes de que quede activo) -- a diferencia de
-- 'ox:playerLoaded' (que dispara en CADA selección de personaje, nuevo o
-- viejo), este solo pasa una vez por personaje y no lo puede repetir un
-- cliente modificado.
--
-- No le damos el ítem acá directo: en este momento el personaje TODAVÍA
-- no está activo (setActiveCharacter sigue corriendo), así que
-- ox_inventory puede no tener listo su inventario todavía. Se guarda la
-- marca y se entrega recién en 'ox:playerLoaded' (mismo flujo de conexión,
-- ahí sí el inventario ya existe).
local nuevosPendientes = {}

AddEventHandler('ox:createdCharacter', function(source, userId, charId)
    print(('[lrp_core:onboarding] ox:createdCharacter -- source=%s userId=%s charId=%s'):format(tostring(source), tostring(userId), tostring(charId)))
    nuevosPendientes[charId] = true
end)

-- Mismo patrón de reintentos que 'minimal-hud':enviarDinero -- al momento
-- exacto de 'ox:playerLoaded' el inventario de un personaje RECIÉN CREADO
-- puede no estar listo todavía (ox_inventory lo arma en su propio hook del
-- mismo evento, sin orden garantizado contra este), así que AddItem puede
-- fallar en el primer intento sin ningún error visible en consola.
local function entregarPlataInicial(source, charId, intentos)
    intentos = intentos or 0
    local agregado = exports.ox_inventory:AddItem(source, 'money', PLATA_INICIAL)
    print(('[lrp_core:onboarding] intento=%d AddItem money %d -- resultado=%s'):format(intentos, PLATA_INICIAL, tostring(agregado)))

    if not agregado then
        if intentos < 8 then
            SetTimeout(500, function() entregarPlataInicial(source, charId, intentos + 1) end)
        else
            print('[lrp_core:onboarding] ABANDONADO -- no se pudo entregar la plata inicial tras 8 intentos')
        end
        return
    end

    -- Refresco explícito del HUD -- no depender de que minimal-hud lo
    -- capte solo por su propio polling de 'ox:playerLoaded'.
    exports['minimal-hud']:actualizarDinero(source, charId)
    TriggerClientEvent('ox_lib:notify', source, {
        type = 'success',
        description = ('Recibiste $%d de plata inicial para arrancar.'):format(PLATA_INICIAL)
    })
end

AddEventHandler('ox:playerLoaded', function(source, userId, charId)
    print(('[lrp_core:onboarding] ox:playerLoaded -- source=%s userId=%s charId=%s pendiente=%s'):format(tostring(source), tostring(userId), tostring(charId), tostring(nuevosPendientes[charId])))
    if not nuevosPendientes[charId] then return end
    nuevosPendientes[charId] = nil

    entregarPlataInicial(source, charId)
end)
