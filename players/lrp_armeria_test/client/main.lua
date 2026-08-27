-- ─────────────────────────────────────────────────────────────
-- NPC de pruebas -- gratis, sin restricciones. Ver aviso en shared/config.lua.
-- ─────────────────────────────────────────────────────────────

CreateThread(function()
    RequestModel(Config.PedModel)
    while not HasModelLoaded(Config.PedModel) do Wait(100) end

    local ped = CreatePed(4, Config.PedModel, Config.Coords.x, Config.Coords.y, Config.Coords.z - 1.0, Config.Heading, false, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    SetPedCanRagdoll(ped, false)
    SetModelAsNoLongerNeeded(Config.PedModel)

    exports.ox_target:addLocalEntity(ped, {
        {
            name  = 'lrp_armeria_test_menu',
            icon  = 'fas fa-gun',
            label = '🔫 Armería de pruebas (gratis)',
            distance = 2.5,
            onSelect = function()
                lib.registerContext({
                    id      = 'lrp_armeria_test_principal',
                    title   = 'Armería de pruebas',
                    options = {
                        {
                            title       = '🔫 Armas',
                            description = 'Todas las armas del server, gratis.',
                            icon        = 'fas fa-gun',
                            onSelect    = function() abrirLista(false) end,
                        },
                        {
                            title       = '📦 Munición',
                            description = 'Toda la munición del server, gratis.',
                            icon        = 'fas fa-box',
                            onSelect    = function() abrirLista(true) end,
                        },
                    },
                })
                lib.showContext('lrp_armeria_test_principal')
            end,
        },
    })
end)

function abrirLista(esMunicion)
    local evento = esMunicion and 'lrp_armeria_test:obtenerMunicion' or 'lrp_armeria_test:obtenerArmas'
    lib.callback(evento, false, function(lista)
        if not lista or #lista == 0 then
            return lib.notify({ type = 'error', description = 'No hay nada cargado todavía.' })
        end

        local opciones = {}
        for _, item in ipairs(lista) do
            table.insert(opciones, {
                title    = item.label,
                icon     = esMunicion and 'fas fa-box' or 'fas fa-gun',
                onSelect = function()
                    TriggerServerEvent('lrp_armeria_test:darItem', item.nombre, esMunicion)
                end,
            })
        end

        lib.registerContext({
            id      = 'lrp_armeria_test_lista',
            title   = esMunicion and 'Munición' or 'Armas',
            menu    = 'lrp_armeria_test_principal',
            options = opciones,
        })
        lib.showContext('lrp_armeria_test_lista')
    end)
end
