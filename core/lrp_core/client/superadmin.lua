-- ─────────────────────────────────────────────────────────────
-- Súper menú de administración -- interfaz nomás. El servidor
-- (server/superadmin.lua) valida el grupo 'owner' en CADA acción, así
-- que abrir este menú sin permisos no logra nada (el server lo rechaza
-- y avisa "No tenés permisos").
-- ─────────────────────────────────────────────────────────────

local TRABAJOS_MENU = {
    { nombre = 'policia',  label = 'Policía' },
    { nombre = 'ems',      label = 'EMS' },
    { nombre = 'mecanico', label = 'Mecánico' },
}

local function abrirMenuJugador(objetivo)
    local idJugador = 'sa_jugador_' .. objetivo.charId
    local idTrabajo = 'sa_trabajo_' .. objetivo.charId
    local opciones  = {}

    local function asignar(trabajo, grado)
        if objetivo.online then
            TriggerServerEvent('lrp_core:sa_setjob', objetivo.id, trabajo, grado)
        else
            TriggerServerEvent('lrp_core:sa_setjobOffline', objetivo.charId, trabajo, grado)
        end
    end

    -- Submenú de rangos -- se pide al servidor SOLO cuando se elige el
    -- trabajo (no los 3 de una, para no pedir de más) -- misma tabla
    -- ox_group_grades que ya usan los paneles de Jefe (policía/mecánica).
    local function abrirRangos(t)
        local grados = lib.callback.await('lrp_core:sa_gradosDeTrabajo', false, t.nombre)
        local idRangos = 'sa_rangos_' .. objetivo.charId .. '_' .. t.nombre
        local opcionesRango = {}

        if not grados or #grados == 0 then
            table.insert(opcionesRango, { title = 'Sin rangos configurados.', disabled = true })
        else
            for _, g in ipairs(grados) do
                table.insert(opcionesRango, {
                    title    = g.label,
                    icon     = 'fas fa-briefcase',
                    onSelect = function() asignar(t.nombre, g.grado) end,
                })
            end
        end

        lib.registerContext({ id = idRangos, title = t.label .. ' -- rango', menu = idTrabajo, options = opcionesRango })
        lib.showContext(idRangos)
    end

    local opcionesTrabajo = {}
    for _, t in ipairs(TRABAJOS_MENU) do
        table.insert(opcionesTrabajo, {
            title    = t.label,
            icon     = 'fas fa-briefcase',
            arrow    = true,
            onSelect = function() abrirRangos(t) end,
        })
    end
    table.insert(opcionesTrabajo, {
        title    = 'Desempleado',
        icon     = 'fas fa-user-slash',
        onSelect = function() asignar('ninguno', nil) end,
    })

    local function pedirBaneo()
        local input = lib.inputDialog('Banear a ' .. objetivo.nombre, {
            { type = 'number', label = 'Cantidad', required = true, min = 1, default = 30 },
            { type = 'select', label = 'Unidad', required = true, options = {
                { value = 'minutos', label = 'Minutos' },
                { value = 'horas',   label = 'Horas' },
            }, default = 'minutos' },
            { type = 'input', label = 'Motivo (opcional)', placeholder = 'Sin motivo especificado' },
        })
        if not input then return end

        local cantidad = tonumber(input[1])
        if not cantidad or cantidad <= 0 then
            return lib.notify({ type = 'error', description = 'Cantidad inválida.' })
        end

        local minutos = input[2] == 'horas' and math.floor(cantidad * 60) or math.floor(cantidad)
        if objetivo.online then
            TriggerServerEvent('lrp_core:sa_banear', objetivo.id, minutos, input[3])
        else
            TriggerServerEvent('lrp_core:sa_banearOffline', objetivo.charId, minutos, input[3])
        end
    end

    if objetivo.online then
        local congelado = lib.callback.await('lrp_core:sa_estaCongelado', false, objetivo.id)

        opciones = {
            {
                title       = congelado and 'Descongelar' or 'Congelar',
                description = congelado and 'El jugador puede volver a moverse' or 'El jugador no podrá moverse',
                icon        = 'fas fa-snowflake',
                iconColor   = congelado and '#4ade80' or '#60a5fa',
                onSelect    = function() TriggerServerEvent('lrp_core:sa_congelar', objetivo.id) end,
            },
            {
                title       = 'Abrir inventario',
                description = 'Ver y mover los ítems de este jugador -- desde cualquier lugar del mapa',
                icon        = 'fas fa-box-open',
                iconColor   = '#fbbf24',
                onSelect    = function() TriggerServerEvent('lrp_core:sa_abrirInventario', objetivo.id) end,
            },
            {
                title       = 'Teletransportarme hacia él',
                description = 'Te lleva a su posición actual',
                icon        = 'fas fa-person-walking-arrow-right',
                iconColor   = '#a78bfa',
                onSelect    = function() TriggerServerEvent('lrp_core:sa_tpAJugador', objetivo.id) end,
            },
            {
                title       = 'Poner trabajo',
                description = 'Policía, EMS, Mecánico o Desempleado',
                icon        = 'fas fa-briefcase',
                iconColor   = '#22d3ee',
                menu        = idTrabajo,
                arrow       = true,
            },
            {
                title       = 'Expulsar del servidor',
                description = 'Lo desconecta ahora mismo',
                icon        = 'fas fa-door-open',
                iconColor   = '#f97316',
                onSelect    = function()
                    local input = lib.inputDialog('Expulsar a ' .. objetivo.nombre, {
                        { type = 'input', label = 'Motivo (opcional)', placeholder = 'Sin motivo especificado' },
                    })
                    if not input then return end
                    TriggerServerEvent('lrp_core:sa_expulsar', objetivo.id, input[1])
                end,
            },
            {
                title       = 'Banear',
                description = 'Por tiempo -- minutos u horas',
                icon        = 'fas fa-gavel',
                iconColor   = '#ef4444',
                onSelect    = pedirBaneo,
            },
        }
    else
        opciones = {
            {
                title       = 'Jugador desconectado',
                icon        = 'fas fa-plug-circle-xmark',
                iconColor   = '#6b7280',
                disabled    = true,
            },
            {
                title       = 'Ver inventario',
                description = 'Ítems guardados -- se puede mover/tirar igual que uno conectado',
                icon        = 'fas fa-box-open',
                iconColor   = '#fbbf24',
                onSelect    = function() TriggerServerEvent('lrp_core:sa_verInventarioOffline', objetivo.charId) end,
            },
            {
                title       = 'Poner trabajo',
                description = 'Policía, EMS, Mecánico o Desempleado -- se aplica al reconectar',
                icon        = 'fas fa-briefcase',
                iconColor   = '#22d3ee',
                menu        = idTrabajo,
                arrow       = true,
            },
            {
                title       = 'Banear',
                description = 'Por tiempo -- minutos u horas',
                icon        = 'fas fa-gavel',
                iconColor   = '#ef4444',
                onSelect    = pedirBaneo,
            },
        }
    end

    lib.registerContext({
        {
            id      = idJugador,
            title   = objetivo.online and (objetivo.nombre .. ' (ID ' .. objetivo.id .. ')') or (objetivo.nombre .. ' (desconectado)'),
            options = opciones,
        },
        { id = idTrabajo, title = 'Trabajo -- ' .. objetivo.nombre, menu = idJugador, options = opcionesTrabajo },
    })
    lib.showContext(idJugador)
end

-- Trae la lista completa de personajes UNA vez y arma un desplegable con
-- búsqueda (searchable = true) -- mismo patrón que lrp_police/buscador.lua.
local abriendo = false

local function abrirBusquedaJugador()
    if abriendo then return end
    abriendo = true

    local roster = lib.callback.await('lrp_core:sa_obtenerRoster', false)
    abriendo = false

    if roster == nil then return end
    if #roster == 0 then
        return lib.notify({ type = 'error', description = 'No hay personajes registrados.' })
    end

    local opciones = {}
    for _, p in ipairs(roster) do
        table.insert(opciones, {
            value = tostring(p.charId),
            label = p.online
                and ('%s  (ID %d · Conectado)'):format(p.nombre, p.id)
                or  ('%s  (Desconectado)'):format(p.nombre),
        })
    end

    local input = lib.inputDialog('Súper Admin -- Buscar jugador', {
        {
            type        = 'select',
            label       = 'Jugador',
            description = 'Escribí para filtrar por nombre',
            options     = opciones,
            searchable  = true,
            required    = true,
        },
    })
    if not input or not input[1] then return end

    local elegido
    for _, p in ipairs(roster) do
        if tostring(p.charId) == input[1] then
            elegido = p
            break
        end
    end
    if elegido then abrirMenuJugador(elegido) end
end

-- Texto/color de la etiqueta según el nivel de quien la activó -- 'owner'
-- ve/da "ADMINISTRADOR" en rojo, 'staff' "Equipo Staff" en amarillo.
local ETIQUETAS = {
    owner = { texto = 'ADMINISTRADOR', color = { 255, 60, 60, 255 } },
    staff = { texto = 'Equipo Staff',  color = { 255, 210, 0, 255 } },
}

-- Panel principal (F10): 'owner' ve todo (buscar/gestionar jugadores +
-- el toggle de etiqueta). 'staff' por ahora SOLO ve el toggle -- el
-- resto de las acciones no están habilitadas para ese grupo todavía.
local function abrirSuperMenu()
    local nivel = lib.callback.await('lrp_core:sa_miNivel', false)
    if not nivel then return end

    local activo = LocalPlayer.state.estadoStaff and true or false

    local opciones = {
        {
            title       = activo and 'Ocultar Estado' or 'Mostrar Estado',
            description = activo
                and ('Deja de mostrar "%s" sobre tu personaje'):format(ETIQUETAS[nivel].texto)
                or  ('Muestra "%s" sobre tu personaje para todos'):format(ETIQUETAS[nivel].texto),
            icon        = 'fas fa-id-badge',
            iconColor   = activo and '#4ade80' or '#9ca3af',
            onSelect    = function() TriggerServerEvent('lrp_core:sa_toggleEstadoAdmin') end,
        },
    }

    if nivel == 'owner' then
        table.insert(opciones, 1, {
            title       = 'Buscar jugador',
            description = 'Conectado o desconectado',
            icon        = 'fas fa-magnifying-glass',
            iconColor   = '#60a5fa',
            onSelect    = abrirBusquedaJugador,
        })
    end

    lib.registerContext({
        { id = 'lrp_superadmin_menu', title = 'Súper Admin', options = opciones },
    })
    lib.showContext('lrp_superadmin_menu')
end

lib.addKeybind({
    name        = 'lrp_superadmin_menu',
    description = 'Abrir súper menú de admin',
    defaultKey  = 'F10',
    onPressed   = abrirSuperMenu,
})

-- ─────────────────────────────────────────────────────────────
-- Congelar -- lo recibe el JUGADOR OBJETIVO, no el admin. Bloqueo TOTAL
-- de acciones mientras dure (no solo la posición) -- DisableAllControlActions
-- cada frame tapa movimiento, combate, entrar a vehículos, rueda de
-- armas/radio, etc. NO puede bloquear F8 (consola propia del cliente de
-- FiveM, fuera del juego) ni Alt+F4 (nivel Windows, fuera del alcance de
-- cualquier script) -- eso no lo puede impedir ningún juego.
-- ─────────────────────────────────────────────────────────────
local congelado = false

RegisterNetEvent('lrp_core:sa_aplicarCongelado')
AddEventHandler('lrp_core:sa_aplicarCongelado', function(estado)
    congelado = estado
    FreezeEntityPosition(PlayerPedId(), estado)
    lib.notify({
        type        = estado and 'error' or 'inform',
        description = estado and 'Un administrador te congeló.' or 'Ya no estás congelado.',
    })
end)

CreateThread(function()
    while true do
        if congelado then
            DisableAllControlActions(0)
            Wait(0)
        else
            Wait(250)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Teletransporte seguro compartido -- mismo patrón que el teletransporte
-- al hospital de ox_core (ver backups_manuales/ox_core.bak-20260802):
-- congelado hasta que el suelo esté REALMENTE cargado, si no el ped cae
-- al vacío y recibe daño de caída apenas se suelta la invencibilidad.
-- Lo usan tanto "Teletransportarme hacia él" como "Abrir inventario"
-- (ox_inventory exige estar a <1.8m del jugador para abrirle el
-- inventario -- sin esto, el botón fallaba en silencio si no estabas ya
-- físicamente al lado, bug real encontrado 2026-08-07).
-- ─────────────────────────────────────────────────────────────
local function teletransportarA(coords)
    local ped = PlayerPedId()
    DoScreenFadeOut(300)
    while not IsScreenFadedOut() do Wait(0) end

    FreezeEntityPosition(ped, true)
    RequestCollisionAtCoord(coords.x, coords.y, coords.z)
    SetEntityCoordsNoOffset(ped, coords.x, coords.y, coords.z, false, false, false)
    SetEntityHeading(ped, coords.h or 0.0)

    local intentos = 0
    while not HasCollisionLoadedAroundEntity(ped) and intentos < 100 do
        Wait(50)
        intentos = intentos + 1
    end

    FreezeEntityPosition(ped, false)
    Wait(300)
    DoScreenFadeIn(300)
end

-- ─────────────────────────────────────────────────────────────
-- TP -- callback registrado en TODOS los clientes (cualquiera puede
-- ser el objetivo de un TP), y el evento de aplicar solo lo recibe
-- quien lo pidió (el admin).
-- ─────────────────────────────────────────────────────────────
lib.callback.register('lrp_core:sa_misCoords', function()
    local ped    = PlayerPedId()
    local coords = GetEntityCoords(ped)
    return { x = coords.x, y = coords.y, z = coords.z, h = GetEntityHeading(ped) }
end)

RegisterNetEvent('lrp_core:sa_aplicarTp')
AddEventHandler('lrp_core:sa_aplicarTp', teletransportarA)

-- ─────────────────────────────────────────────────────────────
-- Etiqueta -- dibujada por TODOS los clientes sobre cualquier jugador
-- cuyo state bag 'estadoStaff' tenga 'owner' o 'staff' (leído directo,
-- sin pedir nada al servidor). Texto/color según ETIQUETAS de más
-- arriba. Wait(0) solo mientras haya alguna etiqueta visible en
-- pantalla -- si no hay ninguna, el hilo casi no consume nada.
-- ─────────────────────────────────────────────────────────────
local function dibujarTexto3D(x, y, z, texto, color)
    local enPantalla, sx, sy = GetScreenCoordFromWorldCoord(x, y, z)
    if not enPantalla then return end

    SetTextScale(0.35, 0.35)
    SetTextFont(4)
    SetTextProportional(true)
    SetTextColour(color[1], color[2], color[3], color[4])
    SetTextOutline()
    SetTextEntry('STRING')
    AddTextComponentString(texto)
    SetTextCentre(true)
    DrawText(sx, sy)
end

local function dibujarEtiquetaSiCorresponde(estado, ped)
    local etiqueta = ETIQUETAS[estado]
    if not etiqueta or not ped or ped == 0 then return false end

    local coords = GetEntityCoords(ped)
    dibujarTexto3D(coords.x, coords.y, coords.z + 1.1, etiqueta.texto, etiqueta.color)
    return true
end

CreateThread(function()
    while true do
        local hayAlguna = false

        -- El propio jugador se lee aparte con LocalPlayer.state (mismo
        -- acceso que ya usa el botón del menú, confirmado que funciona) --
        -- Player(PlayerId()).state no refleja igual el propio state bag,
        -- y GetActivePlayers() de por sí EXCLUYE al jugador local.
        if dibujarEtiquetaSiCorresponde(LocalPlayer.state.estadoStaff, PlayerPedId()) then
            hayAlguna = true
        end

        for _, playerId in ipairs(GetActivePlayers()) do
            if dibujarEtiquetaSiCorresponde(Player(playerId).state.estadoStaff, GetPlayerPed(playerId)) then
                hayAlguna = true
            end
        end

        Wait(hayAlguna and 0 or 500)
    end
end)
