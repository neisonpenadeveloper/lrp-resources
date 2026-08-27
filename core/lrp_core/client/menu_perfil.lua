local function horaServidor()
    return ('%02d:%02d'):format(GetClockHours(), GetClockMinutes())
end

-- Solo reabrir el F5 tras un cambio de servicio si el cambio se pidió
-- DESDE el propio botón del F5 -- sin esto, entrar/salir de servicio desde
-- el casillero (que dispara el mismo aviso) abría el F5 de la nada aunque
-- el jugador nunca lo hubiera tocado.
local reabrirTrasToggle = false

-- Arma y muestra el menú con datos frescos. Se puede volver a llamar en
-- cualquier momento para "refrescar" el panel si ya está en pantalla (ver
-- los handlers de abajo): entrar/salir de servicio (propio) y el contador de
-- policías en servicio (de cualquier oficial) lo disparan solos.
local function abrirMenuPerfil()
    lib.callback('lrp_core:getPerfilInfo', false, function(info)
        if not info then return end

        local esPolicia  = info.esPolicia
        local esMecanico = info.esMecanico
        local esEms      = info.esEms
        local esBanda    = info.esBanda
        local enServicio = info.enServicio
        local miId       = GetPlayerServerId(PlayerId())

        -- Banda no tiene toggle de servicio (membresía permanente, no
        -- turno) -- su rango se muestra directo, sin el "Fuera de
        -- servicio" que sí aplica a policía/mecánico/EMS.
        local trabajoTexto = esPolicia and ('Policía  ·  ' .. (info.rango or 'Oficial'))
            or esMecanico and 'Mecánico'
            or esEms and 'EMS'
            or esBanda and ('Banda  ·  ' .. (info.rango or 'Miembro'))
            or 'Desempleado'
        local trabajoColor = esPolicia and '#60a5fa' or esMecanico and '#fb923c' or esEms and '#22c55e' or esBanda and '#ef4444' or '#9ca3af'

        local function noop() lib.showContext('lrp_menu_perfil') end

        local options = {
            -- Identidad -- ahora abre submenú con acciones (2026-08-02)
            {
                title       = info.nombre,
                description = info.trabajo .. (info.rango and ('  ·  ' .. info.rango) or '') .. '   |   ID ' .. miId,
                icon        = 'fas fa-id-card',
                iconColor   = '#60a5fa',
                menu        = 'lrp_menu_identidad',
                arrow       = true,
            },
            -- Trabajo actual
            {
                title       = 'TRABAJO ACTUAL',
                description = trabajoTexto,
                icon        = 'fas fa-briefcase',
                iconColor   = trabajoColor,
                onSelect    = noop,
            },
            -- Policías en servicio -- solo los policías pueden entrar a ver
            -- la lista de nombres (casilla con flecha); para el resto es
            -- solo informativa, igual que antes.
            {
                title       = info.policiasOnline > 0
                    and (info.policiasOnline .. ' policía' .. (info.policiasOnline > 1 and 's' or '') .. ' en servicio')
                    or  'Sin policías en servicio',
                description = esPolicia and 'Ver nombres' or 'Unidades activas ahora mismo',
                icon        = 'fas fa-shield-halved',
                iconColor   = info.policiasOnline > 0 and '#60a5fa' or '#6b7280',
                menu        = esPolicia and 'lrp_menu_en_servicio' or nil,
                arrow       = esPolicia or nil,
                onSelect    = esPolicia and nil or noop,
            },
            -- Salario
            {
                title       = info.salario > 0 and ('$' .. exports['lrp_core']:formatearDinero(info.salario) .. ' / turno') or 'Sin salario asignado',
                description = 'Pago automático al banco cada 20 min en servicio',
                icon        = 'fas fa-money-bill-wave',
                iconColor   = info.salario > 0 and '#4ade80' or '#6b7280',
                onSelect    = noop,
            },
            -- Hora
            {
                title       = horaServidor(),
                description = 'Hora actual del servidor',
                icon        = 'fas fa-clock',
                iconColor   = '#c084fc',
                onSelect    = noop,
            },
            -- Licencias
            {
                title       = #info.licencias > 0 and table.concat(info.licencias, '   ·   ') or 'Sin licencias',
                description = 'Licencias habilitadas',
                icon        = 'fas fa-certificate',
                iconColor   = #info.licencias > 0 and '#fbbf24' or '#6b7280',
                onSelect    = noop,
            },
            -- Mis Multas
            {
                title       = #info.multas > 0 and (#info.multas .. ' multa' .. (#info.multas > 1 and 's' or '') .. ' pendiente' .. (#info.multas > 1 and 's' or '')) or 'Sin multas pendientes',
                description = 'Ver detalle',
                icon        = 'fas fa-file-invoice-dollar',
                iconColor   = #info.multas > 0 and '#f87171' or '#4ade80',
                menu        = 'lrp_menu_mis_multas',
                arrow       = true,
            },
        }

        -- Mecánico QUEDA AFUERA a propósito (2026-08-07, pedido del usuario)
        -- -- entrar/salir de servicio solo desde el casillero del taller,
        -- no desde acá.
        if esPolicia or esEms then
            local eventoToggle = esPolicia and 'lrp_police:toggleServicio'
                or 'lrp_ems:toggleServicio'
            table.insert(options, {
                title       = enServicio and 'En servicio' or 'Fuera de servicio',
                description = enServicio and 'Tocá para salir de servicio' or 'Tocá para entrar en servicio',
                icon        = enServicio and 'fas fa-right-from-bracket' or 'fas fa-right-to-bracket',
                iconColor   = enServicio and '#22c55e' or '#f59e0b',
                onSelect    = function()
                    reabrirTrasToggle = true
                    TriggerServerEvent(eventoToggle)
                end,
            })
        end

        local opcionesMultas = {
            {
                title       = 'Para pagar tu multa debés ir a la Comisaría.',
                icon        = 'fas fa-building-shield',
                iconColor   = '#60a5fa',
                disabled    = true,
            },
        }

        if #info.multas == 0 then
            table.insert(opcionesMultas, {
                title    = 'No tenés multas pendientes.',
                icon     = 'fas fa-circle-check',
                disabled = true,
            })
        else
            for _, m in ipairs(info.multas) do
                table.insert(opcionesMultas, {
                    title       = '$' .. exports['lrp_core']:formatearDinero(m.monto),
                    description = m.description,
                    icon        = 'fas fa-triangle-exclamation',
                    iconColor   = '#f87171',
                    disabled    = true,
                })
            end
        end

        -- Submenú del nombre: mostrar documentos al jugador más cercano
        -- (2026-08-02). Caso de uso: el policía pide "muéstrame tu
        -- documento/licencia/permiso" -- cada documento sale como tarjeta
        -- chica al costado derecho (NUI), y pueden verse hasta 3 a la vez.
        -- El que muestra TAMBIÉN ve su propia tarjeta (así valida que se
        -- mostró bien); si no hay nadie cerca, sale como vista previa solo
        -- para uno mismo.
        local function jugadorMasCercano()
            local miPed     = PlayerPedId()
            local misCoords = GetEntityCoords(miPed)
            local cercano, distMin = nil, 2.5

            for _, p in ipairs(GetActivePlayers()) do
                local ped = GetPlayerPed(p)
                if ped ~= miPed then
                    local d = #(GetEntityCoords(ped) - misCoords)
                    if d < distMin then
                        distMin, cercano = d, p
                    end
                end
            end
            return cercano
        end

        local function mostrarDocumento(tipo)
            local cercano = jugadorMasCercano()
            if not cercano then
                lib.notify({ type = 'inform', description = 'No hay nadie cerca -- vista previa solo para vos.' })
            end
            local targetId = cercano and GetPlayerServerId(cercano) or GetPlayerServerId(PlayerId())
            TriggerServerEvent('lrp_core:mostrarDocumento', targetId, tipo)
        end

        local opcionesIdentidad = {
            {
                title       = 'Mostrar Mi Documento',
                description = 'Documento de identidad, a la persona de en frente (máx. 2.5m)',
                icon        = 'fas fa-address-card',
                iconColor   = '#60a5fa',
                onSelect    = function() mostrarDocumento('dni') end,
            },
            {
                title       = 'Mostrar Licencia de Conducción',
                description = 'Solo si la tenés habilitada',
                icon        = 'fas fa-car',
                iconColor   = '#4ade80',
                onSelect    = function() mostrarDocumento('licencia') end,
            },
            {
                title       = 'Mostrar Permiso de Armas',
                description = 'Solo si lo tenés habilitado',
                icon        = 'fas fa-gun',
                iconColor   = '#fbbf24',
                onSelect    = function() mostrarDocumento('armas') end,
            },
        }

        local contextos = {
            { id = 'lrp_menu_perfil', title = 'Panel de Jugador', options = options },
            { id = 'lrp_menu_identidad', title = info.nombre, menu = 'lrp_menu_perfil', options = opcionesIdentidad },
            { id = 'lrp_menu_mis_multas', title = 'Mis Multas', menu = 'lrp_menu_perfil', options = opcionesMultas },
        }

        -- Solo los policías necesitan la lista de nombres -- se trae ya
        -- acá (no al hacer clic) porque la navegación por "menu" de ox_lib
        -- es puramente declarativa, no dispara ninguna consulta al elegirla.
        if esPolicia then
            local enServicioLista = lib.callback.await('lrp_police:obtenerEnServicio', false)
            local opcionesLista = {}

            if not enServicioLista or #enServicioLista == 0 then
                table.insert(opcionesLista, { title = 'No hay nadie en servicio ahora mismo.', icon = 'fas fa-user-slash', disabled = true })
            else
                for _, o in ipairs(enServicioLista) do
                    table.insert(opcionesLista, {
                        title       = o.nombre,
                        description = o.nombreGrado,
                        icon        = o.icono,
                        disabled    = true,
                    })
                end
            end

            table.insert(contextos, {
                id = 'lrp_menu_en_servicio', title = 'Policías en servicio', menu = 'lrp_menu_perfil', options = opcionesLista,
            })
        end

        lib.registerContext(contextos)
        lib.showContext('lrp_menu_perfil')
    end)
end

lib.addKeybind({
    name        = 'lrp_menu_perfil',
    description = 'Abrir mi perfil',
    defaultKey  = 'F5',
    onPressed   = abrirMenuPerfil,
})

-- El servidor manda un documento (propio o de otro que te lo mostró) --
-- se dibuja como tarjeta chica NUI al costado derecho, para que puedan
-- verse varios documentos a la vez (los menús de ox_lib solo muestran
-- uno). La tarjeta se cierra sola a los 20s.
RegisterNetEvent('lrp_core:verDocumento')
AddEventHandler('lrp_core:verDocumento', function(doc)
    if type(doc) ~= 'table' then return end
    SendNUIMessage({ action = 'mostrarDocumento', doc = doc })
end)

-- lrp_police avisa esto (evento LOCAL, no por red -- ambos recursos corren
-- en el mismo cliente) apenas el servidor confirma que ESTE jugador entró o
-- salió de servicio -- pero esto pasa tanto si lo pediste desde el F5 como
-- desde el casillero. Solo reabrimos si de verdad vino del botón del F5
-- (reabrirTrasToggle); si no, no hacemos nada.
RegisterNetEvent('lrp_core:refrescarMenuPerfil')
AddEventHandler('lrp_core:refrescarMenuPerfil', function()
    if not reabrirTrasToggle then return end
    reabrirTrasToggle = false
    abrirMenuPerfil()
end)

-- Si el menú está abierto y CUALQUIER oficial entra/sale de servicio, el
-- contador de "policías en servicio" se actualiza solo, sin necesidad de
-- cerrar y volver a abrir F5.
AddStateBagChangeHandler('policiasEnServicio', 'global', function()
    if lib.getOpenContextMenu() == 'lrp_menu_perfil' then
        abrirMenuPerfil()
    end
end)
