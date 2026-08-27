-- Oculta los blips de hospital NATIVOS del juego (sprite 61, puestos por
-- GTA de fábrica) y deja solo el hospital nuevo (MLO
-- eclipse_medical_tower_2, Vinewood Hills).
--
-- IMPORTANTE: primero se probó RemoveBlip -- el juego los vuelve a crear
-- solos y encima el mapa quedaba con el ícono "fantasma" dibujado (ya no
-- clickeable, pero visualmente seguía ahí). Ahora en vez de borrarlos se
-- ocultan (alpha 0 + escala 0 + display 0) -- es una propiedad del blip
-- que persiste mientras exista, no depende de que el juego lo redibuje bien.
--
-- La primera versión de este archivo (2026-07-20) congeló el cliente del
-- usuario -- el loop no tenía Wait() y, si el blip no se puede tocar de una,
-- el loop nunca terminaba y bloqueaba todo el hilo de lrp_core. Cada pasada
-- acá tiene tope de intentos + Wait(0) obligatorio, y el loop externo espera
-- 2s entre pasadas -- nunca puede trabar el cliente.
--
-- El blip propio usa el MISMO sprite (61), así que hay que recorrer con
-- GetNextBlipInfoId (no reiniciar con GetFirstBlipInfoId en cada vuelta) y
-- saltear el propio explícitamente.
CreateThread(function()
    local HOSPITAL_SPRITE = 61
    local MAX_INTENTOS_POR_PASADA = 30

    local nuevo = AddBlipForCoord(-676.30, 318.20, 83.08)
    SetBlipSprite(nuevo, HOSPITAL_SPRITE)
    SetBlipDisplay(nuevo, 4)
    SetBlipScale(nuevo, 0.9)
    SetBlipColour(nuevo, 1)
    SetBlipAsShortRange(nuevo, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Hospital')
    EndTextCommandSetBlipName(nuevo)

    while true do
        local blip = GetFirstBlipInfoId(HOSPITAL_SPRITE)
        local intentos = 0

        while DoesBlipExist(blip) and intentos < MAX_INTENTOS_POR_PASADA do
            if blip ~= nuevo then
                SetBlipDisplay(blip, 0)
                SetBlipAlpha(blip, 0)
                SetBlipScale(blip, 0.0)
            end
            blip = GetNextBlipInfoId(HOSPITAL_SPRITE)
            intentos = intentos + 1
            Wait(0)
        end

        Wait(2000)
    end
end)

-- Blip provisorio del mapeo de banda Aztecas (mt3d_aztecas), mientras se
-- termina de definir el sistema de bandas.
CreateThread(function()
    local blip = AddBlipForCoord(470.53, -1553.44, 29.17)
    SetBlipSprite(blip, 84)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, 0.9)
    SetBlipColour(blip, 3)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Aztecas')
    EndTextCommandSetBlipName(blip)
end)

-- Blip provisorio del mapeo de banda Bloods (mt3d_redside), mismo criterio
-- que el de Aztecas.
CreateThread(function()
    local blip = AddBlipForCoord(298.94, -1787.11, 28.06)
    SetBlipSprite(blip, 84)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, 0.9)
    SetBlipColour(blip, 1)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Bloods')
    EndTextCommandSetBlipName(blip)
end)

-- Blip provisorio del mapeo de banda Grove (mt3d_families), mismo criterio
-- que Aztecas/Bloods.
CreateThread(function()
    local blip = AddBlipForCoord(-119.29, -1589.53, 34.21)
    SetBlipSprite(blip, 84)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, 0.9)
    SetBlipColour(blip, 2)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Grove')
    EndTextCommandSetBlipName(blip)
end)

-- Blip provisorio del mapeo de banda Vagos (mt3d_vagos), mismo criterio
-- que Aztecas/Bloods/Grove.
CreateThread(function()
    local blip = AddBlipForCoord(347.15, -2045.08, 21.77)
    SetBlipSprite(blip, 84)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, 0.9)
    SetBlipColour(blip, 5)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Vagos')
    EndTextCommandSetBlipName(blip)
end)

-- Blip provisorio del mapeo de banda Ballas (mt3d_ballas), mismo criterio
-- que Aztecas/Bloods/Grove/Vagos.
CreateThread(function()
    local blip = AddBlipForCoord(98.24, -1935.51, 20.80)
    SetBlipSprite(blip, 84)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, 0.9)
    SetBlipColour(blip, 27)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Ballas')
    EndTextCommandSetBlipName(blip)
end)

-- Blip provisorio del mapeo de banda Marabunta (mt3d_marabunta), mismo
-- criterio que Aztecas/Bloods/Grove/Vagos/Ballas.
CreateThread(function()
    local blip = AddBlipForCoord(1265.73, -1592.18, 52.95)
    SetBlipSprite(blip, 84)
    SetBlipDisplay(blip, 4)
    SetBlipScale(blip, 0.9)
    SetBlipColour(blip, 38)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Marabunta')
    EndTextCommandSetBlipName(blip)
end)
