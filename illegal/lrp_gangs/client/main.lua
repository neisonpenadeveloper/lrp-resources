-- Texto dibujado nativo (lib.showTextUI no renderiza en esta versión de
-- ox_lib -- mismo bug ya confirmado en lrp_police/lrp_mechanic).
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

local basePos = vec3(Config.Base.x, Config.Base.y, Config.Base.z)

-- ─────────────────────────────────────────────────────────────
-- Blip de la base -- SOLO para miembros de la banda (antes se creaba para
-- todo el mundo sin chequeo, visible en el mapa grande de cualquiera).
-- Se re-evalúa en vivo con el evento nativo de ox_core 'ox:setGroup' --
-- así aparece/desaparece al toque si te reclutan/expulsan, sin reconectar.
-- ─────────────────────────────────────────────────────────────
local blipBase = nil

local function actualizarBlipBase()
    local soyMiembro = lib.callback.await('lrp_gangs:soyMiembro', false) or false

    if soyMiembro and not blipBase then
        blipBase = AddBlipForCoord(basePos.x, basePos.y, basePos.z)
        SetBlipSprite(blipBase, 84)
        SetBlipColour(blipBase, 1)
        SetBlipScale(blipBase, 0.8)
        SetBlipAsShortRange(blipBase, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(Config.NombreBanda)
        EndTextCommandSetBlipName(blipBase)
    elseif not soyMiembro and blipBase then
        RemoveBlip(blipBase)
        blipBase = nil
    end
end

CreateThread(actualizarBlipBase)

RegisterNetEvent('ox:setGroup')
AddEventHandler('ox:setGroup', function(groupName)
    if groupName == 'banda' then actualizarBlipBase() end
end)

-- ─────────────────────────────────────────────────────────────
-- Reclutar: gente cercana y conectada que todavía no es de la banda --
-- SOLO accesible parado en la base (tecla E), no desde el menú F7 --
-- mismo patrón que "Contratar civil cercano" del jefe de policía.
-- ─────────────────────────────────────────────────────────────
local function abrirMenuReclutar()
    local cercanos, motivo = lib.callback.await('lrp_gangs:obtenerCercanosParaReclutar', false)
    local opciones = {}

    if not cercanos then
        return lib.notify({ type = 'error', description = motivo or 'No tenés permiso para esto.' })
    elseif #cercanos == 0 then
        table.insert(opciones, { title = 'No hay nadie cerca tuyo ahora mismo.', icon = 'fas fa-user-slash', disabled = true })
    else
        for _, c in ipairs(cercanos) do
            table.insert(opciones, {
                title    = c.nombre,
                icon     = 'fas fa-user-plus',
                onSelect = function()
                    TriggerServerEvent('lrp_gangs:invitar', c.targetId)
                end,
            })
        end
    end

    lib.registerContext({ id = 'lrp_gangs_reclutar', title = 'Reclutar jugador cercano', options = opciones })
    lib.showContext('lrp_gangs_reclutar')
end

-- ─────────────────────────────────────────────────────────────
-- Menú F7 -- SOLO el líder. Miembros, dinero de la banda, vehículos. Nada
-- de reclutar acá (eso es exclusivo de la base física, ver más abajo).
-- ─────────────────────────────────────────────────────────────
local function abrirMenuBanda(silencioso)
    local datos, motivo = lib.callback.await('lrp_gangs:obtenerMenuLider', false)
    if not datos then
        -- "motivo" solo viene si SOS de la banda pero no líder -- eso sí
        -- se avisa siempre, es información real para un miembro. Si ni
        -- siquiera sos de la banda (motivo = nil), silencioso evita el
        -- ruido en el F7 de otros trabajos (policía, etc.).
        if motivo then
            lib.notify({ type = 'error', description = motivo })
        elseif not silencioso then
            lib.notify({ type = 'error', description = 'No sos parte de ninguna banda.' })
        end
        return
    end

    local opcionesMiembros = {}
    local contextos        = {}

    for _, m in ipairs(datos.miembros) do
        local esLider = m.grade >= 2
        local opcion = {
            title       = m.firstname .. ' ' .. m.lastname,
            description = esLider and 'Líder' or 'Miembro',
            icon        = esLider and 'fas fa-crown' or 'fas fa-user',
        }

        if not esLider then
            opcion.arrow = true
            opcion.menu  = 'lrp_gangs_expulsar_' .. m.charId

            table.insert(contextos, {
                id     = 'lrp_gangs_expulsar_' .. m.charId,
                title  = '¿Expulsar a ' .. m.firstname .. '?',
                menu   = 'lrp_gangs_miembros',
                options = {
                    {
                        title     = 'Sí, expulsar',
                        icon      = 'fas fa-user-minus',
                        iconColor = '#ef4444',
                        onSelect  = function()
                            TriggerServerEvent('lrp_gangs:expulsar', m.charId)
                        end,
                    },
                    { title = 'Cancelar', icon = 'fas fa-xmark' },
                },
            })
        else
            opcion.disabled = true
        end

        table.insert(opcionesMiembros, opcion)
    end

    table.insert(contextos, {
        id      = 'lrp_gangs_miembros',
        title   = 'Miembros',
        menu    = 'lrp_gangs_menu',
        options = opcionesMiembros,
    })

    local opciones = {
        {
            title       = 'Miembros',
            description = ('%d / %d'):format(#datos.miembros, datos.cupo),
            icon        = 'fas fa-users',
            iconColor   = '#60a5fa',
            arrow       = true,
            menu        = 'lrp_gangs_miembros',
        },
        {
            title       = '$' .. exports['lrp_core']:formatearDinero(datos.saldo),
            description = 'Dinero de la banda',
            icon        = 'fas fa-sack-dollar',
            iconColor   = '#4ade80',
            disabled    = true,
        },
        {
            title       = 'Vehículos',
            description = 'Ver los autos asignados a la banda',
            icon        = 'fas fa-car',
            iconColor   = '#6b7280',
            arrow       = true,
            onSelect    = abrirMenuGarajeBanda,
        },
    }

    table.insert(contextos, 1, { id = 'lrp_gangs_menu', title = datos.nombre, options = opciones })

    lib.registerContext(contextos)
    lib.showContext('lrp_gangs_menu')
end

RegisterCommand('banda', function()
    CreateThread(function() abrirMenuBanda(false) end)
end, false)

lib.addKeybind({
    name        = 'lrp_gangs_menu',
    description = 'Abrir menú de la banda (líder)',
    defaultKey  = 'F7',
    onPressed   = function()
        CreateThread(function() abrirMenuBanda(true) end)
    end,
})

-- ─────────────────────────────────────────────────────────────
-- Base física -- tecla E, único lugar donde se puede reclutar. Mismo
-- patrón de proximidad que el casillero de lrp_mechanic.
-- ─────────────────────────────────────────────────────────────
local debounce = 0

-- Marcador en el piso -- SOLO el líder lo ve. DrawMarker es puramente local
-- a cada cliente (nadie más lo dibuja), pero igual hay que preguntarle al
-- servidor si sos líder de verdad -- no se puede confiar en una variable
-- local sola. Se cachea unos segundos para no preguntar cada frame.
local soyLiderCache  = false
local proximoChequeo = 0

CreateThread(function()
    while true do
        local pedCoords = GetEntityCoords(PlayerPedId())
        local dist       = #(pedCoords - basePos)

        if dist < 15.0 then
            local ahora = GetGameTimer()
            if ahora > proximoChequeo then
                proximoChequeo = ahora + 5000
                soyLiderCache = lib.callback.await('lrp_gangs:soyLider', false) or false
            end

            if soyLiderCache then
                DrawMarker(1, basePos.x, basePos.y, basePos.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    1.5, 1.5, 0.5, 0, 153, 255, 150, false, false, 2, false, nil, nil, false)
            end

            if dist < 2.5 then
                if GetGameTimer() > debounce then
                    mostrarAviso('[E] Reclutar en ' .. Config.NombreBanda)
                    if IsDisabledControlJustReleased(0, 38) then
                        debounce = GetGameTimer() + 2000
                        CreateThread(abrirMenuReclutar)
                    end
                end
            end
            Wait(0)
        else
            Wait(1000)
        end
    end
end)
