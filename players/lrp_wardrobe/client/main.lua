-- Abre el menú de guardarropa
local function abrirGuardarropa()
    local outfits = lib.callback.await('lrp_wardrobe:getOutfits', false) or {}

    local options = {
        {
            title       = 'Guardar atuendo actual',
            description = 'Guarda tu ropa actual con un nombre',
            icon        = 'floppy-disk',
            onSelect    = function()
                local input = lib.inputDialog('Guardar atuendo', {
                    { type = 'input', label = 'Nombre del atuendo', placeholder = 'Ej: Traje civil', required = true, max = 30 }
                })
                if not input or not input[1] or input[1] == '' then return end

                local apariencia = exports['ox-appearance']:getPedAppearance(PlayerPedId())
                if not apariencia then
                    lib.notify({ title = 'Guardarropa', description = 'No se pudo leer la apariencia actual', type = 'error' })
                    return
                end

                local ok, err = lib.callback.await('lrp_wardrobe:saveOutfit', false, input[1], apariencia)
                if ok then
                    lib.notify({ title = 'Guardarropa', description = ('Atuendo "%s" guardado'):format(input[1]), type = 'success' })
                else
                    lib.notify({ title = 'Guardarropa', description = err or 'No se pudo guardar', type = 'error' })
                end
            end
        }
    }

    -- Listar atuendos guardados
    for _, outfit in ipairs(outfits) do
        local id   = outfit.id
        local name = outfit.name

        options[#options + 1] = {
            title    = name,
            icon     = 'shirt',
            onSelect = function()
                lib.registerContext({
                    id      = 'wardrobe_outfit_' .. id,
                    title   = name,
                    options = {
                        {
                            title    = 'Aplicar atuendo',
                            icon     = 'check',
                            onSelect = function()
                                local apariencia = lib.callback.await('lrp_wardrobe:loadOutfit', false, id)
                                if not apariencia then
                                    lib.notify({ title = 'Guardarropa', description = 'No se pudo cargar el atuendo', type = 'error' })
                                    return
                                end
                                exports['ox-appearance']:setPlayerAppearance(apariencia)
                                lib.notify({ title = 'Guardarropa', description = ('Atuendo "%s" aplicado'):format(name), type = 'success' })
                            end
                        },
                        {
                            title    = 'Sobreescribir con atuendo actual',
                            icon     = 'arrows-rotate',
                            onSelect = function()
                                local apariencia = exports['ox-appearance']:getPedAppearance(PlayerPedId())
                                if not apariencia then
                                    lib.notify({ title = 'Guardarropa', description = 'No se pudo leer la apariencia actual', type = 'error' })
                                    return
                                end
                                -- Usa saveOutfit con el mismo nombre → ON DUPLICATE KEY UPDATE
                                lib.callback.await('lrp_wardrobe:saveOutfit', false, name, apariencia)
                                lib.notify({ title = 'Guardarropa', description = ('"%s" actualizado'):format(name), type = 'success' })
                            end
                        },
                        {
                            title    = 'Eliminar atuendo',
                            icon     = 'trash',
                            onSelect = function()
                                -- Confirmación via sub-menú (lib.alertDialog no funciona en FiveM)
                                lib.registerContext({
                                    id      = 'wardrobe_confirm_delete_' .. id,
                                    title   = '¿Eliminar "' .. name .. '"?',
                                    options = {
                                        {
                                            title    = 'Sí, eliminar',
                                            icon     = 'trash',
                                            onSelect = function()
                                                local ok = lib.callback.await('lrp_wardrobe:deleteOutfit', false, id)
                                                if ok then
                                                    lib.notify({ title = 'Guardarropa', description = ('"%s" eliminado'):format(name), type = 'success' })
                                                end
                                            end
                                        },
                                        {
                                            title = 'Cancelar',
                                            icon  = 'xmark',
                                        }
                                    }
                                })
                                lib.showContext('wardrobe_confirm_delete_' .. id)
                            end
                        },
                    }
                })
                lib.showContext('wardrobe_outfit_' .. id)
            end
        }
    end

    if #outfits == 0 then
        options[#options + 1] = {
            title       = 'Sin atuendos guardados',
            description = 'Usa "Guardar atuendo actual" para crear el primero',
            icon        = 'circle-info',
            disabled    = true,
        }
    end

    lib.registerContext({ id = 'wardrobe_menu', title = 'Guardarropa', options = options })
    lib.showContext('wardrobe_menu')
end

-- Comando /guardarropa
RegisterCommand('guardarropa', function()
    CreateThread(function()
        abrirGuardarropa()
    end)
end, false)

-- Tecla F6
lib.addKeybind({
    name        = 'lrp_wardrobe_open',
    description = 'Abrir guardarropa',
    defaultKey  = 'F6',
    onPressed   = function()
        CreateThread(function()
            abrirGuardarropa()
        end)
    end
})
