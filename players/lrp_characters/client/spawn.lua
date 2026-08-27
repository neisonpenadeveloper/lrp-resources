local AEROPUERTO = { x = -1045.6162, y = -2714.5969, z = 13.8821, heading = 344.0201 }

-- Estado compartido entre el handler de spawn y el de apariencia
local abrirCreador = false

-- El servidor envía la apariencia guardada (o indica que es personaje nuevo)
RegisterNetEvent('lrp_characters:cargarApariencia')
AddEventHandler('lrp_characters:cargarApariencia', function(apariencia, esNuevo)
    if esNuevo then
        -- Sin apariencia guardada: abrir el creador después del spawn
        abrirCreador = true
    elseif apariencia and next(apariencia) then
        -- Aplicar apariencia mientras la pantalla está negra
        exports['ox-appearance']:setPlayerAppearance(apariencia)
    end
end)

AddEventHandler('ox:playerLoaded', function(player, isNew)
    local pos = (not isNew and SpawnPos) and SpawnPos or AEROPUERTO

    -- Congelar ANTES de todo: ox_core ya seteó la posición del DB
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, true)
    DoScreenFadeOut(0)
    Wait(200)

    ped = PlayerPedId()
    FreezeEntityPosition(ped, true)
    SetEntityCoords(ped, pos.x, pos.y, pos.z + 5.0, false, false, false, false)
    SetEntityHeading(ped, pos.heading)

    -- Esperar colisión REAL, no un tiempo fijo -- con un tiempo fijo (2s,
    -- versión vieja), si el terreno tardaba más en cargar (server pesado,
    -- muchos recursos arrancando a la vez) el personaje quedaba descongelado
    -- flotando en el aire sin nada debajo, y solo se destrababa con noclip.
    RequestCollisionAtCoord(pos.x, pos.y, pos.z)
    local esperado = GetGameTimer() + 8000 -- tope por si el destino nunca carga
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < esperado do
        Wait(0)
    end

    FreezeEntityPosition(ped, false)
    Wait(800)

    DoScreenFadeIn(500)
    SpawnPos = nil

    -- Abrir creador si es personaje nuevo o no tiene apariencia guardada
    if abrirCreador or isNew then
        abrirCreador = false
        Wait(500)
        lib.notify({
            title       = 'Bienvenido a La Realeza RP',
            description = 'Personaliza la apariencia de tu personaje.',
            type        = 'inform',
            duration    = 5000,
        })
        Wait(1000)
        -- generoNuevoPersonaje se define en charselect.lua (mismo recurso)
        TriggerEvent('fivem-appearance:abrirCreador', true, GeneroNuevoPersonaje)
    end
end)

-- Abre el editor de apariencia en cualquier momento
RegisterCommand('apariencia', function()
    TriggerEvent('fivem-appearance:abrirCreador', false)
end, false)

-- Guardar posición cada 2 minutos y al cerrar sesión
local function guardarPosicion()
    local ped = PlayerPedId()
    if not ped or ped == 0 then return end
    local coords = GetEntityCoords(ped)
    if coords.z > -50.0 then
        TriggerServerEvent('lrp_characters:guardarPosicion', coords.x, coords.y, coords.z, GetEntityHeading(ped))
    end
end

CreateThread(function()
    while true do
        Wait(120000)
        guardarPosicion()
    end
end)

AddEventHandler('ox:playerLogout', function()
    guardarPosicion()
end)
