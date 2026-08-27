local cursorActivo = false

-- Control 73 = X en GTA V
CreateThread(function()
    while true do
        Wait(0)

        if IsDisabledControlJustPressed(0, 73) then
            cursorActivo = not cursorActivo
            -- hasFocus=false: no captura los clics (otras UIs siguen recibiendo eventos)
            -- hasCursor=true: muestra el cursor visualmente
            SetNuiFocus(false, cursorActivo)
        end

        -- Desactivar automáticamente si se abre el menú de pausa
        if cursorActivo and IsPauseMenuActive() then
            cursorActivo = false
            SetNuiFocus(false, false)
        end
    end
end)
