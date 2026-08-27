local npcs         = {}
local enPreview    = false
local outfitActual = { components = {}, props = {} }  -- outfit civil en memoria

-- ─────────────────────────────────────────────────────────────
-- Utilidades
-- ─────────────────────────────────────────────────────────────
local function aplicarComponente(ped, comp, drawable, texture, esProp)
    if esProp then
        if drawable < 0 then
            ClearPedProp(ped, comp)
        else
            SetPedPropIndex(ped, comp, drawable, texture, true)
        end
    else
        SetPedComponentVariation(ped, comp, drawable, texture, 2)
    end
end

local function capturarOutfitActual()
    local ped        = PlayerPedId()
    local components = {}
    local props      = {}
    for _, comp in ipairs(Config.ComponentesGuardados) do
        components[tostring(comp)] = {
            drawable = GetPedDrawableVariation(ped, comp),
            texture  = GetPedTextureVariation(ped, comp),
        }
    end
    for _, prop in ipairs(Config.PropsGuardados) do
        props[tostring(prop)] = {
            drawable = GetPedPropIndex(ped, prop),
            texture  = GetPedPropTextureIndex(ped, prop),
        }
    end
    return components, props
end

local function aplicarOutfit(components, props)
    local ped = PlayerPedId()
    for compStr, data in pairs(components or {}) do
        SetPedComponentVariation(ped, tonumber(compStr), data.drawable, data.texture, 2)
    end
    for propStr, data in pairs(props or {}) do
        aplicarComponente(ped, tonumber(propStr), data.drawable, data.texture, true)
    end
    outfitActual = { components = components or {}, props = props or {} }
end

-- ─────────────────────────────────────────────────────────────
-- Preview navegable con flechas
-- ─────────────────────────────────────────────────────────────
local function iniciarPreview(cat)
    if enPreview then return end
    enPreview = true

    local ped    = PlayerPedId()
    local comp   = cat.comp
    local esProp = cat.esProp

    local drawableOrig, textureOrig
    if esProp then
        drawableOrig = GetPedPropIndex(ped, comp)
        textureOrig  = GetPedPropTextureIndex(ped, comp)
        if drawableOrig < 0 then drawableOrig = 0 end
    else
        drawableOrig = GetPedDrawableVariation(ped, comp)
        textureOrig  = GetPedTextureVariation(ped, comp)
    end

    local drawable = drawableOrig
    local texture  = textureOrig

    CreateThread(function()
        while enPreview do
            local p = PlayerPedId()

            local maxDraw = esProp
                and GetNumberOfPedPropDrawableVariations(p, comp)
                or  GetNumberOfPedDrawableVariations(p, comp)
            if maxDraw < 1 then maxDraw = 1 end

            local maxTex = esProp
                and GetNumberOfPedPropTextureVariations(p, comp, drawable)
                or  GetNumberOfPedTextureVariations(p, comp, drawable)
            if maxTex < 1 then maxTex = 1 end

            lib.showTextUI(
                ('**%s**\n[↑ ↓] Modelo %d / %d     [← →] Textura %d / %d\n[RETROCESO] Guardar / Cancelar'):format(
                    cat.label,
                    drawable, maxDraw - 1,
                    texture,  maxTex  - 1
                ),
                { position = 'right-center' }
            )

            -- Bloquear cámara para que las flechas no muevan la vista
            DisableControlAction(0, 1,   true)
            DisableControlAction(0, 2,   true)
            DisableControlAction(0, 172, true)
            DisableControlAction(0, 173, true)
            DisableControlAction(0, 174, true)
            DisableControlAction(0, 175, true)
            DisableControlAction(0, 194, true)

            -- ↑ siguiente modelo
            if IsDisabledControlJustPressed(0, 172) then
                drawable = (drawable + 1) % maxDraw
                texture  = 0
                aplicarComponente(p, comp, drawable, texture, esProp)

            -- ↓ modelo anterior
            elseif IsDisabledControlJustPressed(0, 173) then
                drawable = (drawable - 1 + maxDraw) % maxDraw
                texture  = 0
                aplicarComponente(p, comp, drawable, texture, esProp)

            -- → siguiente textura
            elseif IsDisabledControlJustPressed(0, 175) then
                texture = (texture + 1) % maxTex
                aplicarComponente(p, comp, drawable, texture, esProp)

            -- ← textura anterior
            elseif IsDisabledControlJustPressed(0, 174) then
                texture = (texture - 1 + maxTex) % maxTex
                aplicarComponente(p, comp, drawable, texture, esProp)

            -- RETROCESO (Backspace) → diálogo de confirmación
            elseif IsDisabledControlJustPressed(0, 194) then
                enPreview = false
                lib.hideTextUI()

                -- Capturar valores actuales en locales para el closure
                local d, t = drawable, texture
                local dO, tO = drawableOrig, textureOrig

                local confirmar = lib.alertDialog({
                    header  = cat.label,
                    content = ('¿Guardar modelo %d / textura %d?'):format(d, t),
                    labels  = { confirm = 'Guardar', cancel = 'Cancelar' },
                })

                if confirmar == 'confirm' then
                    TriggerServerEvent('lrp_clothing:guardarComponente', comp, d, t, esProp)
                    if esProp then
                        outfitActual.props[tostring(comp)] = { drawable = d, texture = t }
                    else
                        outfitActual.components[tostring(comp)] = { drawable = d, texture = t }
                    end
                    lib.notify({ type = 'success', description = cat.label .. ' guardado.' })
                else
                    -- Restaurar ropa original al cancelar
                    aplicarComponente(p, comp, dO, tO, esProp)
                end
            end

            Wait(0)
        end
    end)
end

-- ─────────────────────────────────────────────────────────────
-- Menú de categorías
-- ─────────────────────────────────────────────────────────────
local function abrirTienda(nombre)
    local opciones = {}
    for _, cat in ipairs(Config.Categorias) do
        local ref = cat
        table.insert(opciones, {
            title    = cat.label,
            onSelect = function() iniciarPreview(ref) end,
        })
    end
    lib.registerContext({
        id      = 'lrp_clothing_menu',
        title   = nombre,
        options = opciones,
    })
    lib.showContext('lrp_clothing_menu')
end

-- ─────────────────────────────────────────────────────────────
-- NPCs de tiendas + blips en el mapa
-- ─────────────────────────────────────────────────────────────
local function crearNPCs()
    for _, tienda in ipairs(Config.Tiendas) do
        -- Blip en el minimapa (sprite 73 = tienda de ropa, color 0 = blanco)
        local blip = AddBlipForCoord(tienda.coords.x, tienda.coords.y, tienda.coords.z)
        SetBlipSprite(blip, 73)
        SetBlipColour(blip, 0)
        SetBlipScale(blip, 0.8)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(tienda.nombre)
        EndTextCommandSetBlipName(blip)

        -- NPC vendedor
        local modelo = GetHashKey(tienda.ped)
        RequestModel(modelo)
        while not HasModelLoaded(modelo) do Wait(100) end

        local ped = CreatePed(4, modelo,
            tienda.coords.x, tienda.coords.y, tienda.coords.z - 1.0,
            tienda.heading, false, true)

        SetEntityInvincible(ped, true)
        SetBlockingOfNonTemporaryEvents(ped, true)
        FreezeEntityPosition(ped, true)
        SetPedCanRagdoll(ped, false)
        TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)

        local nombreTienda = tienda.nombre
        exports.ox_target:addLocalEntity(ped, {
            {
                name     = 'lrp_clothing_' .. tienda.nombre,
                icon     = 'fas fa-shirt',
                label    = 'Abrir ' .. tienda.nombre,
                onSelect = function() abrirTienda(nombreTienda) end,
            },
        })

        SetModelAsNoLongerNeeded(modelo)
        table.insert(npcs, ped)
    end
end

-- ─────────────────────────────────────────────────────────────
-- Carga/aplica outfit al conectar el personaje
-- ─────────────────────────────────────────────────────────────
AddEventHandler('ox:playerLoaded', function()
    crearNPCs()
    TriggerServerEvent('lrp_clothing:solicitarOutfit')
end)

RegisterNetEvent('lrp_clothing:aplicarOutfit')
AddEventHandler('lrp_clothing:aplicarOutfit', function(components, props)
    aplicarOutfit(components, props)
end)

-- ─────────────────────────────────────────────────────────────
-- Exports para que otros recursos (lrp_police) accedan al outfit
-- ─────────────────────────────────────────────────────────────
exports('getOutfitActual', function()
    return outfitActual
end)

exports('aplicarOutfit', function(components, props)
    aplicarOutfit(components, props)
end)
