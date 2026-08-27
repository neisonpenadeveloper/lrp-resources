-- ─────────────────────────────────────────────────────────────
-- Panel de administración del Jefe de Policía. Zona manual (no ox_target)
-- en la oficina del capitán: al entrar en el radio, tecla E abre el menú.
-- Mismo patrón de proximidad manual que el casillero (lrp_police/client/
-- main.lua) -- acá alcanza con la distancia 3D sola porque el radio es
-- chico (1.5m), no hace falta el chequeo de piso absoluto del casillero.
-- ─────────────────────────────────────────────────────────────

-- Se intentó una carpeta/planilla física con animación de leerla, pero
-- ningún nombre de animación probado (3 intentos) era el correcto, y la
-- escena nativa de GTA para esto (WORLD_HUMAN_CLIPBOARD) maneja su propio
-- objeto de forma que no se puede limpiar de forma confiable. Se
-- reutiliza en cambio la MISMA escena ya probada y confirmada en el
-- buscador policial (F7): WORLD_HUMAN_STAND_MOBILE. Mismo patrón exacto
-- que client/buscador.lua -- sin objeto propio, la escena ya trae el suyo
-- y termina limpio con ClearPedTasks.
local usandoCarpeta = false

local function sacarCarpeta()
    if usandoCarpeta then return end
    usandoCarpeta = true
    TaskStartScenarioInPlace(PlayerPedId(), 'WORLD_HUMAN_STAND_MOBILE', 0, true)
end

local function guardarCarpeta()
    if not usandoCarpeta then return end
    usandoCarpeta = false
    ClearPedTasks(PlayerPedId())
end

-- Texto dibujado nativo (no lib.showTextUI): no depende de la interfaz web
-- de ox_lib, que en este build no estaba mostrando nada pese a llamarla bien.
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
            mostrarAviso('[E] Panel del Jefe de Policía')

            if IsControlJustReleased(0, 38) then -- E
                local permitido, motivo = lib.callback.await('lrp_police:puedeAbrirPanelJefe', false)
                if permitido then
                    TriggerEvent('lrp_police:abrirPanelJefe')
                else
                    lib.notify({ type = 'error', description = motivo or 'No tenés permisos para esto.' })
                end
            end
        end

        Wait(espera)
    end
end)

-- Forward declarations: abrirFichaPolicia y refrescarPanelPolicias se
-- necesitan mutuamente (subir/bajar rango vuelve a abrir la ficha;
-- expulsar vuelve a la lista) -- se declaran acá y se completan más abajo.
local abrirFichaPolicia
local refrescarPanelPolicias

local function refrescarPanelCercanos()
    local cercanos, motivo = lib.callback.await('lrp_police:obtenerCercanosParaContratar', false)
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
                    local resultado = lib.callback.await('lrp_police:contratar', false, c.targetId)
                    lib.notify({ type = resultado.ok and 'success' or 'error', description = resultado.mensaje })
                    -- Se re-consulta la lista (el que se contrató ya no
                    -- aparece) en vez de dejar el panel cerrado.
                    refrescarPanelCercanos()
                end,
            })
        end
    end

    lib.registerContext({ id = 'lrp_jefe_contratar', title = 'Contratar civil cercano', menu = 'lrp_jefe_panel', options = opciones, onExit = guardarCarpeta })
    lib.showContext('lrp_jefe_contratar')
end

-- Ejecuta la acción, avisa el resultado y vuelve a abrir el panel
-- correspondiente con el dato fresco -- en vez de dejar todo cerrado.
local function ejecutarAccionJefe(p, accion)
    local resultado = lib.callback.await('lrp_police:accionJefe', false, p.charId, accion)
    lib.notify({ type = resultado.ok and 'success' or 'error', description = resultado.mensaje })

    if resultado.expulsado then
        -- Ya no es policía -- no hay ficha que reabrir, volver a la lista.
        refrescarPanelPolicias()
        return
    end

    if resultado.ok then
        p.grado = resultado.nuevoGrado
    end
    abrirFichaPolicia(p)
end

abrirFichaPolicia = function(p)
    local opciones = {
        {
            title       = p.nombre,
            description = ('Grado actual: %s'):format(Config.Grados[p.grado] or p.grado),
            icon        = Config.IconosGrado[p.grado] or 'fas fa-user-shield',
            disabled    = true,
        },
        {
            title     = 'Subir rango',
            icon      = 'fas fa-arrow-up',
            iconColor = '#4ade80',
            onSelect  = function() ejecutarAccionJefe(p, 'subir') end,
        },
        {
            title     = 'Bajar rango',
            icon      = 'fas fa-arrow-down',
            iconColor = '#facc15',
            onSelect  = function() ejecutarAccionJefe(p, 'bajar') end,
        },
        {
            title     = 'Expulsar de la policía',
            icon      = 'fas fa-user-slash',
            iconColor = '#f87171',
            onSelect  = function() ejecutarAccionJefe(p, 'expulsar') end,
        },
    }

    lib.registerContext({ id = 'lrp_jefe_ficha_policia', title = p.nombre, menu = 'lrp_jefe_ver_policias', options = opciones, onExit = guardarCarpeta })
    lib.showContext('lrp_jefe_ficha_policia')
end

refrescarPanelPolicias = function()
    local policias, motivo = lib.callback.await('lrp_police:obtenerPoliciasParaAdmin', false)
    local opciones = {}

    if not policias then
        table.insert(opciones, { title = motivo or 'No tenés permiso para esto.', disabled = true })
    elseif #policias == 0 then
        table.insert(opciones, { title = 'No hay más policías registrados.', icon = 'fas fa-user-slash', disabled = true })
    else
        for _, p in ipairs(policias) do
            table.insert(opciones, {
                title       = p.nombre,
                description = ('%s   |   %s'):format(Config.Grados[p.grado] or p.grado, p.conectado and '🟢 Conectado' or '🔴 Desconectado'),
                icon        = Config.IconosGrado[p.grado] or 'fas fa-user-shield',
                arrow       = true,
                onSelect    = function() abrirFichaPolicia(p) end,
            })
        end
    end

    lib.registerContext({ id = 'lrp_jefe_ver_policias', title = 'Todos los policías', menu = 'lrp_jefe_panel', options = opciones, onExit = guardarCarpeta })
    lib.showContext('lrp_jefe_ver_policias')
end

RegisterNetEvent('lrp_police:abrirPanelJefe')
AddEventHandler('lrp_police:abrirPanelJefe', function()
    sacarCarpeta()

    lib.registerContext({
        id      = 'lrp_jefe_panel',
        title   = 'Panel del Jefe de Policía',
        onExit  = guardarCarpeta,
        options = {
            {
                title       = 'CONTRATAR',
                description = 'Ver civiles cerca tuyo ahora mismo',
                icon        = 'fas fa-user-plus',
                iconColor   = '#4ade80',
                onSelect    = refrescarPanelCercanos,
            },
            {
                title       = 'VER POLICÍAS',
                description = 'Administrar rangos de todo el cuerpo',
                icon        = 'fas fa-users',
                iconColor   = '#60a5fa',
                onSelect    = refrescarPanelPolicias,
            },
        },
    })
    lib.showContext('lrp_jefe_panel')
end)
