-- ─────────────────────────────────────────────────────────────
-- Armería de policía -- varios puntos (Config.PuntosArmeria), mismo estilo
-- que el vestier (área en el piso + tecla [E]), pero en rojo para
-- diferenciarla a simple vista. Ver server/armeria.lua.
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

-- Abre la tienda NATIVA de ox_inventory (misma grilla que el F2, con
-- arrastrar/soltar y elegir cantidad) -- registrada server-side en
-- server/armeria.lua. El chequeo de servicio se hace ANTES de abrir, la
-- tienda en sí solo filtra por grupo policía (no sabe de "en servicio").
local function abrirMenuArmeria()
    local puede = lib.callback.await('lrp_police:puedeUsarArmeria', false)
    if not puede then
        return lib.notify({ type = 'error', description = 'Tenés que estar en servicio para usar la armería.' })
    end

    exports.ox_inventory:openInventory('shop', { type = 'lrp_police_armeria' })
end

local armeriaPuntos   = {}
local armeriaDebounce = 0

CreateThread(function()
    armeriaPuntos = {}
    for _, p in ipairs(Config.PuntosArmeria) do
        table.insert(armeriaPuntos, vec3(p.x, p.y, p.z))
    end

    while true do
        local sleep = 1000
        local ped       = PlayerPedId()
        local pedCoords = GetEntityCoords(ped)
        local cercano, distCercano = nil, 2.5

        for _, punto in ipairs(armeriaPuntos) do
            local dist = #(pedCoords - punto)
            if dist < distCercano then
                cercano, distCercano = punto, dist
            end
        end

        if cercano then
            sleep = 0
            DrawMarker(2, cercano.x, cercano.y, cercano.z + 0.5,
                0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.75, 0.75, 0.75,
                200, 30, 30, 150, false, false, 2, false, nil, nil, false)

            if GetGameTimer() > armeriaDebounce then
                mostrarAviso('[E] Armería')

                if IsDisabledControlJustReleased(0, 38) then
                    armeriaDebounce = GetGameTimer() + 2000
                    abrirMenuArmeria()
                end
            end
        end

        Wait(sleep)
    end
end)
