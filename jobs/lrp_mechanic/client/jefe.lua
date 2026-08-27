-- ─────────────────────────────────────────────────────────────
-- Panel de administración del Jefe de Mecánica. Zona manual (mismo
-- patrón que el casillero) en la oficina del taller: al entrar en el
-- radio, tecla E abre el menú. Calcado de lrp_police/client/jefe.lua.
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

CreateThread(function()
    local oficina = vec3(Config.OficinaJefe.x, Config.OficinaJefe.y, Config.OficinaJefe.z)

    while true do
        local espera = 1000
        local pedCoords = GetEntityCoords(PlayerPedId())
        local dist = #(pedCoords - oficina)

        if dist <= Config.OficinaJefe.radio then
            espera = 0
            mostrarAviso('[E] Panel del Jefe de Mecánica')

            if IsControlJustReleased(0, 38) then -- E
                local permitido, motivo = lib.callback.await('lrp_mechanic:puedeAbrirPanelJefe', false)
                if permitido then
                    TriggerEvent('lrp_mechanic:abrirPanelJefe')
                else
                    lib.notify({ type = 'error', description = motivo or 'No tenés permisos para esto.' })
                end
            end
        end

        Wait(espera)
    end
end)

-- Forward declarations: abrirFichaEmpleado y refrescarPanelEmpleados se
-- necesitan mutuamente (expulsar vuelve a la lista).
local abrirFichaEmpleado
local refrescarPanelEmpleados

local function refrescarPanelCercanos()
    local cercanos, motivo = lib.callback.await('lrp_mechanic:obtenerCercanosParaContratar', false)
    local opciones = {}

    if not cercanos then
        table.insert(opciones, { title = motivo or 'No tenés permiso para esto.', disabled = true })
    elseif #cercanos == 0 then
        table.insert(opciones, { title = 'No hay civiles cerca tuyo ahora mismo.', icon = 'fas fa-user-slash', disabled = true })
    else
        for _, c in ipairs(cercanos) do
            table.insert(opciones, {
                title    = c.nombre,
                icon     = 'fas fa-user-plus',
                onSelect = function()
                    local resultado = lib.callback.await('lrp_mechanic:contratar', false, c.targetId)
                    lib.notify({ type = resultado.ok and 'success' or 'error', description = resultado.mensaje })
                    -- Se re-consulta la lista (el que se contrató ya no
                    -- aparece) en vez de dejar el panel cerrado.
                    refrescarPanelCercanos()
                end,
            })
        end
    end

    lib.registerContext({ id = 'lrp_mechanic_jefe_contratar', title = 'Contratar civil cercano', menu = 'lrp_mechanic_jefe_panel', options = opciones })
    lib.showContext('lrp_mechanic_jefe_contratar')
end

local function ejecutarExpulsar(e)
    local resultado = lib.callback.await('lrp_mechanic:expulsarEmpleado', false, e.charId)
    lib.notify({ type = resultado.ok and 'success' or 'error', description = resultado.mensaje })
    refrescarPanelEmpleados()
end

abrirFichaEmpleado = function(e)
    local opciones = {
        {
            title       = e.nombre,
            description = ('Rango actual: %s'):format(Config.GradosMecanico[e.grado] or e.grado),
            icon        = 'fas fa-user-gear',
            disabled    = true,
        },
        {
            title     = 'Expulsar del taller',
            icon      = 'fas fa-user-slash',
            iconColor = '#f87171',
            onSelect  = function() ejecutarExpulsar(e) end,
        },
    }

    lib.registerContext({ id = 'lrp_mechanic_jefe_ficha', title = e.nombre, menu = 'lrp_mechanic_jefe_ver_empleados', options = opciones })
    lib.showContext('lrp_mechanic_jefe_ficha')
end

refrescarPanelEmpleados = function()
    local empleados, motivo = lib.callback.await('lrp_mechanic:obtenerEmpleados', false)
    local opciones = {}

    if not empleados then
        table.insert(opciones, { title = motivo or 'No tenés permiso para esto.', disabled = true })
    elseif #empleados == 0 then
        table.insert(opciones, { title = 'No hay empleados contratados.', icon = 'fas fa-user-slash', disabled = true })
    else
        for _, e in ipairs(empleados) do
            table.insert(opciones, {
                title       = e.nombre,
                description = ('%s   |   %s'):format(Config.GradosMecanico[e.grado] or e.grado, e.conectado and '🟢 Conectado' or '🔴 Desconectado'),
                icon        = 'fas fa-user-gear',
                arrow       = true,
                onSelect    = function() abrirFichaEmpleado(e) end,
            })
        end
    end

    local cantidad = empleados and #empleados or 0
    lib.registerContext({ id = 'lrp_mechanic_jefe_ver_empleados', title = ('Empleados (%d/%d)'):format(cantidad, Config.MaxEmpleados), menu = 'lrp_mechanic_jefe_panel', options = opciones })
    lib.showContext('lrp_mechanic_jefe_ver_empleados')
end

local function abrirBancoTaller()
    local saldo = lib.callback.await('lrp_mechanic:saldoTaller', false)
    if saldo == nil then
        return lib.notify({ type = 'error', description = 'Solo el Jefe de Mecánica puede ver la cuenta del taller.' })
    end

    lib.registerContext({
        id      = 'lrp_mechanic_jefe_banco',
        title   = ('🏦  Banco del taller -- $%d'):format(math.floor(saldo)),
        menu    = 'lrp_mechanic_jefe_panel',
        options = {
            {
                title       = 'Retirar a mi cuenta personal',
                description = 'Pasa plata de la cuenta del taller a tu banco',
                icon        = 'fas fa-money-bill-transfer',
                onSelect    = function()
                    local input = lib.inputDialog('Retirar del taller', {
                        { type = 'number', label = 'Monto', required = true, min = 1, max = math.floor(saldo) },
                    })
                    if not input or not input[1] then return end
                    TriggerServerEvent('lrp_mechanic:retirarTaller', input[1])
                end,
            },
        },
    })
    lib.showContext('lrp_mechanic_jefe_banco')
end

RegisterNetEvent('lrp_mechanic:abrirPanelJefe')
AddEventHandler('lrp_mechanic:abrirPanelJefe', function()
    lib.registerContext({
        id      = 'lrp_mechanic_jefe_panel',
        title   = 'Panel del Jefe de Mecánica',
        options = {
            {
                title       = 'CONTRATAR',
                description = 'Ver civiles cerca tuyo ahora mismo',
                icon        = 'fas fa-user-plus',
                iconColor   = '#4ade80',
                onSelect    = refrescarPanelCercanos,
            },
            {
                title       = 'VER EMPLEADOS',
                description = ('Administrar el taller -- máximo %d empleados'):format(Config.MaxEmpleados),
                icon        = 'fas fa-users',
                iconColor   = '#60a5fa',
                onSelect    = refrescarPanelEmpleados,
            },
            {
                title       = 'BANCO DEL TALLER',
                description = 'Ver saldo y retirar',
                icon        = 'fas fa-building-columns',
                iconColor   = '#f59e0b',
                onSelect    = abrirBancoTaller,
            },
        },
    })
    lib.showContext('lrp_mechanic_jefe_panel')
end)
