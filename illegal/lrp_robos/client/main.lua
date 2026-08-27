-- ─────────────────────────────────────────────────────────────
-- Robo de cajas registradoras -- fase 1 del sistema de robos. Reusa los
-- mismos puntos de las tiendas 'General' (ox_inventory/data/shops.lua) con
-- una opción nueva de ox_target "Robar caja registradora", al lado de la
-- de "Comprar" que ya existe ahí.
-- ─────────────────────────────────────────────────────────────

local function intentarRobo(indice)
    lib.callback('lrp_robos:iniciarRobo', false, function(ok, motivo)
        if not ok then
            return lib.notify({ type = 'error', description = motivo or 'No se pudo robar.' })
        end

        local exito = lib.skillCheck(Config.Dificultad, { 'w', 'a', 's', 'd' })
        if not exito then
            lib.notify({ type = 'error', description = 'Fallaste, no conseguiste nada.' })
            TriggerServerEvent('lrp_robos:completarRobo', indice, false)
            return
        end

        -- Recién ACÁ salta la alarma -- ya se rompió la caja, no antes.
        TriggerServerEvent('lrp_robos:activarAlarma', indice)

        local vaciando = lib.progressBar({
            duration    = 10000,
            label       = 'Vaciando la caja...',
            canCancel   = true,
            disable     = { move = true, car = true, combat = true },
        })

        TriggerServerEvent('lrp_robos:completarRobo', indice, vaciando == true)
        if not vaciando then
            lib.notify({ type = 'error', description = 'Te interrumpieron, no conseguiste nada.' })
        end
    end, indice)
end

CreateThread(function()
    for indice, coords in ipairs(Config.Registradoras) do
        exports.ox_target:addSphereZone({
            coords = coords,
            radius = Config.RadioInteraccion,
            options = {
                {
                    name     = 'lrp_robos_caja_' .. indice,
                    icon     = 'fas fa-cash-register',
                    label    = 'Robar caja registradora',
                    distance = Config.RadioInteraccion,
                    onSelect = function() intentarRobo(indice) end,
                },
            },
        })
    end
end)

-- El aviso a policía ahora pasa por el panel F3 de lrp_police (ver
-- server/main.lua) -- no hace falta manejar blip propio acá.
