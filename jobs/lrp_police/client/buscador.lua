-- ─────────────────────────────────────────────────────────────
-- Panel de búsqueda policial: "/buscar" o tecla F7. Pide un nombre, busca
-- en la base de datos (esté o no conectado el jugador) y muestra multas
-- activas/pagas, licencias, trabajo actual y dinero en banco.
-- ─────────────────────────────────────────────────────────────

-- ─────────────────────────────────────────────────────────────
-- Animación de celular mientras el panel está abierto (F7). Sale al abrir
-- el panel y se guarda al cerrar la ficha (o si se cancela la búsqueda
-- sin llegar a abrir ninguna ficha). La escena WORLD_HUMAN_STAND_MOBILE
-- ya trae su propio celular -- NO agregar ningún prop manual (probado en
-- juego: agregarlo hacía aparecer un celular Y una tablet al mismo tiempo).
-- ─────────────────────────────────────────────────────────────
local usandoTablet = false

local function sacarTablet()
    if usandoTablet then return end
    usandoTablet = true

    local ped = PlayerPedId()
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_MOBILE', 0, true)
end

local function guardarTablet()
    if not usandoTablet then return end
    usandoTablet = false

    -- ClearPedTasks (sin "Immediately") deja que la escena termine con su
    -- propia transición de salida en vez de cortar en seco -- con
    -- ClearPedTasksImmediately el personaje quedaba con un reset brusco
    -- (como un "reload") en vez de guardar el celular naturalmente.
    ClearPedTasks(PlayerPedId())
end

-- Vigía de "se cerró el panel": el `onExit` de los menús de ox_lib no
-- siempre dispara en este build (mismo tipo de comportamiento errático ya
-- visto con lib.showTextUI) -- en vez de depender de eso, se revisa cada
-- medio segundo si sigue habiendo algún menú de ox_lib abierto. En cuanto
-- ya no hay ninguno (Escape, volver atrás del todo, o elegir "enviar a
-- prisión" que no navega a ningún otro menú) se guarda el celular solo.
local function vigilarCierreDePanel()
    CreateThread(function()
        while usandoTablet do
            Wait(500)
            if not lib.getOpenContextMenu() then
                guardarTablet()
            end
        end
    end)
end

local function mostrarFichaCompleta(charId)
    local datos = lib.callback.await('lrp_police:obtenerFichaCompleta', false, charId)
    if not datos then
        guardarTablet()
        return lib.notify({ type = 'error', description = 'No se pudo obtener la información (¿seguís en servicio?).' })
    end

    local pendientes = 0
    for _, m in ipairs(datos.multas) do
        if not (m.fine_paid == 1 or m.fine_paid == true) then
            pendientes = pendientes + 1
        end
    end

    -- Panel de multas (submenu aparte, con flecha de "atrás" automática de
    -- ox_lib): antes se listaban todas las multas sueltas en el panel
    -- principal -- con 10+ multas quedaba una lista larguísima sin scroll
    -- claro. Rojo = pendiente, verde = pagada.
    local opcionesMultas    = {}
    local contextosExtra    = {}  -- confirmaciones de eliminar (solo Jefe), registradas junto al resto

    if #datos.multas == 0 then
        table.insert(opcionesMultas, {
            title    = 'Sin multas registradas',
            icon     = 'fas fa-circle-check',
            disabled = true,
        })
    else
        for _, m in ipairs(datos.multas) do
            local pagada = m.fine_paid == 1 or m.fine_paid == true

            -- Solo el Jefe puede eliminar, y solo tiene sentido en las
            -- pendientes -- las pagadas quedan como registro histórico.
            if datos.esJefe and not pagada then
                local idConfirmar = 'lrp_confirmar_multa_' .. m.id
                table.insert(opcionesMultas, {
                    title       = ('$%s  · Pendiente'):format(exports['lrp_core']:formatearDinero(m.fine_amount)),
                    description = ('%s   |   %s   |   Tocá para eliminar'):format(m.description, m.created_at or ''),
                    icon        = 'fas fa-triangle-exclamation',
                    iconColor   = '#f87171',
                    arrow       = true,
                    menu        = idConfirmar,
                })
                table.insert(contextosExtra, {
                    id      = idConfirmar,
                    title   = 'Eliminar multa',
                    menu    = 'lrp_buscador_multas',
                    onExit  = guardarTablet,
                    options = {
                        {
                            title       = ('¿Eliminar esta multa de $%s?'):format(exports['lrp_core']:formatearDinero(m.fine_amount)),
                            description = m.description,
                            icon        = 'fas fa-trash',
                            iconColor   = '#f87171',
                            onSelect    = function()
                                TriggerServerEvent('lrp_police:eliminarMulta', m.id)
                                CreateThread(function()
                                    Wait(300)
                                    mostrarFichaCompleta(datos.charId)
                                end)
                            end,
                        },
                    },
                })
            else
                table.insert(opcionesMultas, {
                    title       = ('$%s  %s'):format(exports['lrp_core']:formatearDinero(m.fine_amount), pagada and '· Pagada' or '· Pendiente'),
                    description = ('%s   |   %s'):format(m.description, m.created_at or ''),
                    icon        = pagada and 'fas fa-circle-check' or 'fas fa-triangle-exclamation',
                    iconColor   = pagada and '#4ade80' or '#f87171',
                    disabled    = true,
                })
            end
        end
    end

    local opcionesFicha = {
        {
            title       = datos.nombre,
            description = 'ID interno #' .. datos.charId,
            icon        = 'fas fa-user',
            disabled    = true,
        },
        {
            title       = 'TRABAJO ACTUAL',
            description = datos.trabajo,
            icon        = 'fas fa-briefcase',
            disabled    = true,
        },
        {
            title       = 'DINERO EN BANCO',
            description = ('$%s'):format(exports['lrp_core']:formatearDinero(datos.banco)),
            icon        = 'fas fa-money-bill-wave',
            disabled    = true,
        },
        {
            title       = 'LICENCIAS',
            description = 'Ver licencias activas',
            icon        = 'fas fa-id-card',
            iconColor   = '#facc15',
            menu        = 'lrp_buscador_licencias',
            arrow       = true,
        },
        {
            title       = ('MULTAS (%d)'):format(#datos.multas),
            description = pendientes > 0
                and ('%d pendiente%s de pago'):format(pendientes, pendientes > 1 and 's' or '')
                or  'Todas pagadas',
            icon        = 'fas fa-file-invoice-dollar',
            iconColor   = pendientes > 0 and '#f87171' or '#4ade80',
            menu        = 'lrp_buscador_multas',
            arrow       = true,
        },
        {
            title       = ('VEHÍCULOS (%d)'):format(#datos.vehiculos),
            description = #datos.vehiculos > 0 and 'Ver vehículos registrados' or 'Sin vehículos registrados',
            icon        = 'fas fa-car',
            iconColor   = '#60a5fa',
            menu        = 'lrp_buscador_vehiculos',
            arrow       = true,
        },
    }

    -- Enviar a prisión: solo tiene sentido (y solo se habilita) si está
    -- conectado, esposado Y parado dentro de una celda ahora mismo -- evita
    -- encarcelar a alguien sin haberlo arrestado y metido de verdad primero.
    if datos.conectado and datos.esposado and datos.enCelda then
        local opcionesPrision = {}
        for _, minutos in ipairs(Config.TiemposPrision) do
            table.insert(opcionesPrision, {
                title       = ('%d minuto%s'):format(minutos, minutos > 1 and 's' or ''),
                icon        = 'fas fa-lock',
                onSelect    = function()
                    TriggerServerEvent('lrp_police:enviarAPrision', datos.charId, minutos)
                end,
            })
        end

        table.insert(opcionesFicha, {
            title       = 'ENVIAR A PRISIÓN',
            description = 'Elegir tiempo de condena',
            icon        = 'fas fa-gavel',
            iconColor   = '#facc15',
            menu        = 'lrp_buscador_prision',
            arrow       = true,
        })

        lib.registerContext({ id = 'lrp_buscador_prision', title = 'Tiempo de condena', menu = 'lrp_buscador_ficha', options = opcionesPrision, onExit = guardarTablet })
    else
        local motivo = 'El jugador no está conectado'
        if datos.conectado then
            if not datos.esposado then
                motivo = 'Tenés que esposarlo primero'
            else
                motivo = 'Tenés que meterlo en una celda primero'
            end
        end

        table.insert(opcionesFicha, {
            title       = 'ENVIAR A PRISIÓN',
            description = motivo,
            icon        = 'fas fa-gavel',
            disabled    = true,
        })
    end

    -- Panel de licencias (mismo patrón de submenu que multas/vehículos):
    -- chulito verde si tiene la licencia, X roja si no.
    local opcionesLicencias = {
        {
            title     = 'Licencia de conducción',
            icon      = datos.licConduccion and 'fas fa-check' or 'fas fa-xmark',
            iconColor = datos.licConduccion and '#4ade80' or '#f87171',
            disabled  = true,
        },
    }

    -- Porte de armas: ya no se puede comprar sola (ver data/licenses.lua de
    -- ox_inventory) -- solo el Jefe puede otorgarla, tocando la fila.
    if datos.licArma then
        table.insert(opcionesLicencias, {
            title     = 'Porte de armas',
            icon      = 'fas fa-check',
            iconColor = '#4ade80',
            disabled  = true,
        })
    elseif datos.esJefe then
        table.insert(opcionesLicencias, {
            title       = 'Porte de armas',
            description = 'Tocá para otorgar la licencia de armas',
            icon        = 'fas fa-xmark',
            iconColor   = '#f87171',
            onSelect    = function()
                TriggerServerEvent('lrp_police:darLicenciaArma', datos.charId)
                CreateThread(function()
                    Wait(300)
                    mostrarFichaCompleta(datos.charId)
                end)
            end,
        })
    else
        table.insert(opcionesLicencias, {
            title     = 'Porte de armas',
            icon      = 'fas fa-xmark',
            iconColor = '#f87171',
            disabled  = true,
        })
    end

    -- Panel de vehículos (mismo patrón que multas): 🟢 en garaje, 🔴 en la
    -- calle -- misma lógica que el menú de lrp_garages, incluyendo el
    -- chequeo de "stored" como booleano O número (oxmysql a veces devuelve
    -- tinyint(1) como true/false en vez de 1/0).
    local opcionesVehiculos = {}
    if #datos.vehiculos == 0 then
        table.insert(opcionesVehiculos, {
            title    = 'Sin vehículos registrados',
            icon     = 'fas fa-car',
            disabled = true,
        })
    else
        for _, v in ipairs(datos.vehiculos) do
            local enCalle = v.stored == 0 or v.stored == false
            table.insert(opcionesVehiculos, {
                title       = v.model:upper(),
                description = ('Placa: %s   |   %s'):format(v.plate, enCalle and '🔴 En la calle' or '🟢 En garaje'),
                icon        = 'fas fa-car',
                iconColor   = enCalle and '#f87171' or '#4ade80',
                disabled    = true,
            })
        end
    end

    local contextos = {
        { id = 'lrp_buscador_ficha',      title = 'Ficha Policial', options = opcionesFicha,      onExit = guardarTablet },
        { id = 'lrp_buscador_multas',     title = 'Multas',    menu = 'lrp_buscador_ficha', options = opcionesMultas,     onExit = guardarTablet },
        { id = 'lrp_buscador_vehiculos',  title = 'Vehículos', menu = 'lrp_buscador_ficha', options = opcionesVehiculos,  onExit = guardarTablet },
        { id = 'lrp_buscador_licencias',  title = 'Licencias', menu = 'lrp_buscador_ficha', options = opcionesLicencias, onExit = guardarTablet },
    }
    for _, c in ipairs(contextosExtra) do table.insert(contextos, c) end

    lib.registerContext(contextos)
    lib.showContext('lrp_buscador_ficha')
    vigilarCierreDePanel()
end

-- Evita ejecuciones simultáneas: si la tecla F7 quedó registrada más de una
-- vez (puede pasar tras varios reinicios seguidos del recurso sin que el
-- jugador se desconecte del todo), una sola pulsación podía disparar el
-- panel varias veces en paralelo, pisándose entre sí y sin poder cerrarse.
local abriendoPanel = false

-- Trae la lista completa de personajes UNA vez y arma un desplegable con
-- búsqueda (searchable = true): escribís "Gonz" y ox_lib filtra solo, sin
-- pedirle nada al servidor por cada letra. Al elegir uno, muestra su ficha.
local function abrirPanelBusqueda(silencioso)
    if abriendoPanel then return end
    abriendoPanel = true

    local roster = lib.callback.await('lrp_police:obtenerRoster', false)

    if roster == nil then
        abriendoPanel = false
        -- Silencioso cuando lo dispara F7 (tecla compartida con el menú de
        -- banda) -- no tiene sentido avisarle a un pandillero u otro
        -- trabajo "tenés que estar en servicio" cada vez que use SU propio
        -- F7. El comando /buscar sí avisa, ahí es un policía a propósito.
        if not silencioso then
            lib.notify({ type = 'error', description = 'Tenés que estar en servicio para usar esto.' })
        end
        return
    end
    if #roster == 0 then
        abriendoPanel = false
        return lib.notify({ type = 'error', description = 'No hay personajes registrados.' })
    end

    local opciones = {}
    for _, p in ipairs(roster) do
        table.insert(opciones, {
            value = tostring(p.charId),
            label = ('%s %s  (#%d)'):format(p.firstname, p.lastname, p.charId),
        })
    end

    sacarTablet()

    local input = lib.inputDialog('Buscar jugador', {
        {
            type        = 'select',
            label       = 'Nombre',
            description = 'Escribí para filtrar por nombre o apellido',
            options     = opciones,
            searchable  = true,
            required    = true,
        },
    })
    if not input or not input[1] then
        guardarTablet()
        abriendoPanel = false
        return
    end

    mostrarFichaCompleta(tonumber(input[1]))
    abriendoPanel = false
end

RegisterCommand('buscar', function() abrirPanelBusqueda(false) end, false)

lib.addKeybind({
    name        = 'lrp_buscar_ficha',
    description = 'Buscar ficha policial',
    defaultKey  = 'F7',
    onPressed   = function() abrirPanelBusqueda(true) end,
})

-- Evita que la tablet quede attachada/objeto huérfano si el recurso se
-- reinicia (deploy) mientras un oficial la tiene sacada.
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    guardarTablet()
end)
