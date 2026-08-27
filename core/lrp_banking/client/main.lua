-- ─────────────────────────────────────────────────────────────
-- Blips de bancos en mapa y minimapa
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    for _, banco in ipairs(Config.Bancos) do
        local blip = AddBlipForCoord(banco.coords.x, banco.coords.y, banco.coords.z)
        SetBlipSprite(blip, 108)
        SetBlipDisplay(blip, 4)
        SetBlipScale(blip, 0.75)
        SetBlipColour(blip, 2)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(banco.label)
        EndTextCommandSetBlipName(blip)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Menú del cajero automático
-- ─────────────────────────────────────────────────────────────
local function abrirMenuATM()
    lib.callback('lrp_banking:getSaldo', false, function(saldo)
        if saldo == nil then return end

        lib.registerContext({
            id      = 'lrp_atm_menu',
            title   = 'Cajero Automático',
            options = {
                {
                    title       = 'Saldo en banco',
                    description = ('$%s'):format(exports['lrp_core']:formatearDinero(saldo)),
                    icon        = 'fas fa-building-columns',
                    iconColor   = '#3b82f6',
                    disabled    = true,
                },
                {
                    title       = 'Depositar efectivo',
                    description = 'Ingresar efectivo a tu cuenta bancaria',
                    icon        = 'fas fa-arrow-right-to-bracket',
                    iconColor   = '#22c55e',
                    onSelect    = function()
                        local input = lib.inputDialog('Depositar efectivo', {
                            { type = 'number', label = 'Monto a depositar ($)', required = true, min = 1, step = 1 },
                        })
                        if not input then return end
                        TriggerServerEvent('lrp_banking:depositar', tonumber(input[1]))
                    end,
                },
                {
                    title       = 'Retirar efectivo',
                    description = 'Sacar efectivo de tu cuenta bancaria',
                    icon        = 'fas fa-arrow-right-from-bracket',
                    iconColor   = '#f59e0b',
                    onSelect    = function()
                        local input = lib.inputDialog('Retirar efectivo', {
                            { type = 'number', label = 'Monto a retirar ($)', required = true, min = 1, step = 1 },
                        })
                        if not input then return end
                        TriggerServerEvent('lrp_banking:retirar', tonumber(input[1]))
                    end,
                },
            },
        })
        lib.showContext('lrp_atm_menu')
    end)
end

-- ─────────────────────────────────────────────────────────────
-- ox_target sobre todos los ATMs del mundo
-- ─────────────────────────────────────────────────────────────
local modelos = {}
for _, modelo in ipairs(Config.ModelosATM) do
    table.insert(modelos, GetHashKey(modelo))
end

exports.ox_target:addModel(modelos, {
    {
        name     = 'lrp_atm_usar',
        icon     = 'fas fa-credit-card',
        label    = 'Usar cajero',
        distance = 1.5,
        onSelect = abrirMenuATM,
    },
})
