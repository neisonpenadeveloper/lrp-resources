-- ─────────────────────────────────────────────────────────────
-- Armería de la banda -- stock finito por item, ver server/armeria.lua.
-- Mismo patrón visual que el garaje: blip + marcador en el piso SOLO para
-- miembros (chequeo server-side), tecla E directa, sin pasar por F7.
-- ─────────────────────────────────────────────────────────────
local armeriaPos = vec3(Config.Armeria.x, Config.Armeria.y, Config.Armeria.z)

local function mostrarAvisoArmeria(texto)
    SetTextFont(4)
    SetTextScale(0.35, 0.35)
    SetTextColour(255, 255, 255, 215)
    SetTextOutline()
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString(texto)
    DrawText(0.5, 0.85)
end

local function abrirMenuArmeria()
    local items = lib.callback.await('lrp_gangs:obtenerArmeria', false)
    if not items then
        return lib.notify({ type = 'error', description = 'No sos parte de ninguna banda.' })
    end
    if #items == 0 then
        return lib.notify({ type = 'inform', description = 'La armería está vacía. Avisale a un admin.' })
    end

    local opciones = {}
    for _, it in ipairs(items) do
        table.insert(opciones, {
            title       = it.item,
            description = ('Stock: %d'):format(it.cantidad),
            icon        = 'fas fa-gun',
            onSelect    = function()
                TriggerServerEvent('lrp_gangs:sacarArma', it.id)
            end,
        })
    end

    lib.registerContext({ id = 'lrp_gangs_armeria', title = 'Armería de ' .. Config.NombreBanda, options = opciones })
    lib.showContext('lrp_gangs_armeria')
end

-- Blip -- SOLO para miembros, reacciona en vivo al cambio de grupo (mismo
-- patrón que el blip de la base/garaje).
local blipArmeria = nil

local function actualizarBlipArmeria()
    local soyMiembro = lib.callback.await('lrp_gangs:soyMiembro', false) or false

    if soyMiembro and not blipArmeria then
        blipArmeria = AddBlipForCoord(armeriaPos.x, armeriaPos.y, armeriaPos.z)
        SetBlipSprite(blipArmeria, 110)
        SetBlipColour(blipArmeria, 1)
        SetBlipScale(blipArmeria, 0.8)
        SetBlipAsShortRange(blipArmeria, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString('Armería de ' .. Config.NombreBanda)
        EndTextCommandSetBlipName(blipArmeria)
    elseif not soyMiembro and blipArmeria then
        RemoveBlip(blipArmeria)
        blipArmeria = nil
    end
end

CreateThread(actualizarBlipArmeria)

RegisterNetEvent('ox:setGroup')
AddEventHandler('ox:setGroup', function(groupName)
    if groupName == 'banda' then actualizarBlipArmeria() end
end)

local esBandaCacheArmeria  = false
local proximoChequeoArmeria = 0
local debounceArmeria       = 0

CreateThread(function()
    while true do
        local pedCoords = GetEntityCoords(PlayerPedId())
        local dist       = #(pedCoords - armeriaPos)

        if dist < 15.0 then
            local ahora = GetGameTimer()
            if ahora > proximoChequeoArmeria then
                proximoChequeoArmeria = ahora + 5000
                esBandaCacheArmeria = lib.callback.await('lrp_gangs:soyMiembro', false) or false
            end

            if esBandaCacheArmeria then
                DrawMarker(1, armeriaPos.x, armeriaPos.y, armeriaPos.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    1.5, 1.5, 0.5, 200, 30, 30, 150, false, false, 2, false, nil, nil, false)

                if dist < 2.5 then
                    mostrarAvisoArmeria('[E] Armería de ' .. Config.NombreBanda)
                    if GetGameTimer() > debounceArmeria and IsControlJustPressed(0, 38) then
                        debounceArmeria = GetGameTimer() + 800
                        CreateThread(abrirMenuArmeria)
                    end
                end
            end
            Wait(0)
        else
            Wait(1000)
        end
    end
end)
