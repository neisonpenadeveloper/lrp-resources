-- ─────────────────────────────────────────────────────────────
-- NPCs traficantes de armas ilegales (2026-08-05) -- uno por cada entrada
-- de Config.Puntos, todos con la misma lógica. [E] abre un menú con un solo
-- botón ("Ver Ofertas") que abre la tienda de ox_inventory directo (shop
-- 'ArmasIlegales', ver data/shops.lua), sin pasar por el marcador/blip
-- genérico de ox_inventory -- ese shop no declara 'locations' a propósito,
-- así ningún NPC queda marcado en el mapa (pedido explícito del usuario).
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

local function abrirMenu()
    lib.registerContext({
        id      = 'lrp_armas_ilegales_npc',
        title   = 'Contacto',
        options = {
            {
                title    = '🔫 Ver Ofertas',
                icon     = 'fas fa-gun',
                onSelect = function()
                    exports.ox_inventory:openInventory('shop', { type = Config.NombreShop })
                end,
            },
        },
    })
    lib.showContext('lrp_armas_ilegales_npc')
end

local peds = {}

CreateThread(function()
    local hash = Config.PedModel
    RequestModel(hash)
    local intentos = 0
    while not HasModelLoaded(hash) and intentos < 100 do
        Wait(100)
        intentos = intentos + 1
    end
    if not HasModelLoaded(hash) then return end

    for i, punto in ipairs(Config.Puntos) do
        local ped = CreatePed(4, hash, punto.x, punto.y, punto.z - 1.0, punto.w, false, true)
        SetEntityAsMissionEntity(ped, true, true)
        FreezeEntityPosition(ped, true)
        SetEntityInvincible(ped, true)
        SetBlockingOfNonTemporaryEvents(ped, true)
        TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
        -- Bandera para que lrp_drogas (venta a peatones de la calle) NO lo
        -- tome como un transeúnte random -- si no, compite por la tecla E
        -- con el menú propio de acá (bug reportado 2026-08-05: se disparaba
        -- la barra de "vender droga" en vez de abrir la tienda).
        Entity(ped).state:set('lrp_npc_sistema', true, false)
        peds[i] = ped
    end

    SetModelAsNoLongerNeeded(hash)
end)

local debounce = 0

CreateThread(function()
    while true do
        local sleep = 1000
        local pedCoords = GetEntityCoords(PlayerPedId())

        for i, punto in ipairs(Config.Puntos) do
            local puntoPos = vec3(punto.x, punto.y, punto.z)
            local dist = #(pedCoords - puntoPos)

            if dist <= Config.RadioInteraccion and peds[i] and DoesEntityExist(peds[i]) then
                sleep = 0
                mostrarAviso('[E] Hablar')
                if GetGameTimer() > debounce and IsDisabledControlJustReleased(0, 38) then
                    debounce = GetGameTimer() + 1000
                    abrirMenu()
                end
            elseif dist <= 20.0 then
                sleep = 0
            end
        end

        Wait(sleep)
    end
end)
