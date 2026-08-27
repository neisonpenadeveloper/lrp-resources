local enServicio     = false
local aparenciaCivil = nil  -- apariencia completa guardada antes de aplicar el uniforme

-- Texto dibujado nativo (no lib.showTextUI, que no renderiza en esta
-- versión de ox_lib -- mismo bug ya confirmado en lrp_police).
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

-- ─────────────────────────────────────────────────────────────
-- Casillero — zona de proximidad
-- ─────────────────────────────────────────────────────────────
local function abrirMenuLocker()
    lib.registerContext({
        id      = 'lrp_mechanic_locker',
        title   = '🔧  Taller mecánico',
        options = {
            {
                title       = '👷  Entrar en Servicio',
                description = 'Entrá en servicio con el uniforme estándar del taller',
                icon        = 'fas fa-user-gear',
                iconColor   = '#2fae5b',
                onSelect    = function()
                    TriggerServerEvent('lrp_mechanic:toggleServicio')
                end,
            },
            {
                title       = '💾  Guardar como uniforme estándar',
                description = '⚠️ Solo un admin puede hacer esto -- define el uniforme con el que entran TODOS los mecánicos',
                icon        = 'fas fa-floppy-disk',
                onSelect    = function()
                    local apariencia = exports['ox-appearance']:getPedAppearance(PlayerPedId())
                    TriggerServerEvent('lrp_mechanic:guardarUniforme', apariencia)
                end,
            },
        },
    })
    lib.showContext('lrp_mechanic_locker')
end

-- ─────────────────────────────────────────────────────────────
-- Blip del taller principal (Los Santos Customs).
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    local blip = AddBlipForCoord(Config.BlipTaller.x, Config.BlipTaller.y, Config.BlipTaller.z)
    SetBlipSprite(blip, 402)
    SetBlipColour(blip, 47)
    SetBlipScale(blip, 0.9)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Taller Mecánico')
    EndTextCommandSetBlipName(blip)
end)

-- ─────────────────────────────────────────────────────────────
-- Blip del segundo taller (Benny's) -- por ahora solo el ícono,
-- sin lógica de casillero/servicio en este punto todavía.
-- ─────────────────────────────────────────────────────────────
CreateThread(function()
    local blip = AddBlipForCoord(Config.TallerBenny.x, Config.TallerBenny.y, Config.TallerBenny.z)
    SetBlipSprite(blip, 402)
    SetBlipColour(blip, 47)
    SetBlipScale(blip, 0.9)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString('Taller Mecánico')
    EndTextCommandSetBlipName(blip)
end)

local lockerPos      = vec3(Config.Locker.x, Config.Locker.y, Config.Locker.z)
local lockerDebounce = 0

CreateThread(function()
    while true do
        local pedCoords = GetEntityCoords(PlayerPedId())
        local dist      = #(pedCoords - lockerPos)

        if dist < 2.5 then
            if GetGameTimer() > lockerDebounce then
                local label = enServicio and '[E] Quitarse uniforme' or '[E] Casillero de mecánico'
                mostrarAviso(label)

                if IsDisabledControlJustReleased(0, 38) then
                    lockerDebounce = GetGameTimer() + 2000
                    if enServicio then
                        TriggerServerEvent('lrp_mechanic:toggleServicio')
                    else
                        abrirMenuLocker()
                    end
                end
                Wait(0)
            else
                Wait(100)
            end
        else
            Wait(500)
        end
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Servidor autoriza entrar en servicio → aplica uniforme
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_mechanic:autorizarServicio')
AddEventHandler('lrp_mechanic:autorizarServicio', function(apariencia)
    enServicio = true
    TriggerServerEvent('ox:setPlayerInService', 'mechanic')

    aparenciaCivil = exports['ox-appearance']:getPedAppearance(PlayerPedId())

    if apariencia and next(apariencia) then
        exports['ox-appearance']:setPlayerAppearance(apariencia)
    else
        lib.notify({
            type        = 'inform',
            description = 'No hay uniforme de mecánico guardado todavía. Avisale a un admin.',
            duration    = 8000,
        })
    end

    lib.notify({
        title       = 'En servicio',
        description = 'Bienvenido al taller.',
        type        = 'success',
    })
    -- Local (no por red): si el menú F5 está abierto, que se actualice solo.
    TriggerEvent('lrp_core:refrescarMenuPerfil')
end)

-- ─────────────────────────────────────────────────────────────
-- Servidor autoriza salir del servicio → restaura apariencia civil
-- ─────────────────────────────────────────────────────────────
RegisterNetEvent('lrp_mechanic:salirServicio')
AddEventHandler('lrp_mechanic:salirServicio', function()
    enServicio = false
    TriggerServerEvent('ox:setPlayerInService', false)

    if aparenciaCivil then
        exports['ox-appearance']:setPlayerAppearance(aparenciaCivil)
        aparenciaCivil = nil
    end

    lib.notify({ type = 'inform', description = 'Saliste de servicio.' })
    -- Local (no por red): si el menú F5 está abierto, que se actualice solo.
    TriggerEvent('lrp_core:refrescarMenuPerfil')
end)

RegisterNetEvent('lrp_mechanic:pagarSalario')
AddEventHandler('lrp_mechanic:pagarSalario', function(monto, intervalo)
    lib.notify({
        title       = 'Sueldo recibido',
        description = ('$%s depositados en tu cuenta bancaria por %d min de servicio.'):format(exports['lrp_core']:formatearDinero(monto), intervalo),
        type        = 'success',
        duration    = 8000,
        position    = 'top-right',
    })
end)

-- ─────────────────────────────────────────────────────────────
-- Personalizar vehículo (tuning) -- menú con `lib.registerContext` (mismo
-- sistema que el panel F5 y el resto del server, confirmado funcionando).
--
-- ANTES esto era una página NUI propia (`html/tuning.html`) con cámara tipo
-- showroom controlada por mouse. Se DESCARTÓ (2026-07-18) después de horas
-- de diagnóstico: el panel se veía bien pero NUNCA recibía clics/hover/ESC
-- -- ni arreglando el foco NUI de mil formas, ni sacando ox_target de en
-- medio (probado con comando directo), ni con una página de prueba mínima
-- (un solo botón, sin cámara ni bucles) hecha desde cero. El mismo bug se
-- repitió siempre, incluso reconectando del todo. Conclusión: había algo
-- roto a nivel de esa página NUI propia de este recurso puntual (nunca se
-- encontró la causa exacta), no de ox_target ni del foco en sí -- ver
-- `client/main.lua` en el historial de git si hace falta rescatar la
-- cámara con mouse más adelante. Por ahora, confiabilidad > estética.
--
-- Las modificaciones se aplican gratis al toque (para que el mecánico
-- pruebe lo que quiera); recién se cobra TODO junto al elegir "Terminar y
-- cobrar" -- el conteo real que se cobra lo lleva el SERVIDOR
-- (cambiosPendientes en server/main.lua), esto de acá es solo para
-- mostrarlo en el menú.
-- ─────────────────────────────────────────────────────────────
-- REDISEÑO 2026-07-20: el DUEÑO del auto prueba cambios gratis y en vivo
-- (server valida que sea el dueño real y que esté en el taller) -- quedan
-- pendientes hasta que un MECÁNICO los confirme y cobre por separado (ver
-- abrirConfirmarModificaciones más abajo). El precio real y autoritativo
-- de cada cambio lo calcula y guarda el SERVIDOR, acá solo se manda la
-- etiqueta legible para que la vea el mecánico al confirmar.
-- ─────────────────────────────────────────────────────────────
-- true mientras el auto tenga cambios probados sin confirmar todavía --
-- decide si el menú principal muestra el botón "Confirmar cambios".
local hayCambiosSinConfirmar = false

local function pedirMod(netId, accion, valores, etiqueta)
    hayCambiosSinConfirmar = true
    TriggerServerEvent('lrp_mechanic:aplicarModVehiculo', netId, accion, valores, etiqueta)
end

-- Nombre real de una opción de modificación. Rendimiento usa la tabla fija
-- en español de shared/config.lua (siempre igual, cualquier vehículo).
-- Carrocería no tiene tabla fija porque cambia según el auto -- se le pide
-- el nombre al propio juego (GetModTextLabel + GetLabelText); ese nombre
-- sale en el idioma que cada jugador tenga configurado en su GTA, no se
-- puede forzar a español desde el servidor. Si el juego no tiene nombre
-- para esa pieza, cae en "Opción N".
local function nombreDeMod(veh, tipo, indice)
    local lista = Config.NombresRendimiento[tipo]
    if lista and lista[indice + 1] then
        return lista[indice + 1]
    end

    local label  = GetModTextLabel(veh, tipo, indice)
    local nombre = label and GetLabelText(label) or 'NULL'
    if nombre and nombre ~= 'NULL' and nombre ~= '' then
        return nombre
    end

    return ('Opción %d'):format(indice + 1)
end

-- ─────────────────────────────────────────────────────────────
-- Construcción de las "filas" que consume el menú de tuning (categorías +
-- opciones). `indiceActual` queda 0-based a propósito (heredado de cuando
-- esto alimentaba una página NUI en JS) -- ojo si se agrega una fila
-- nueva, siempre sumar 1 al indexar `opciones` desde Lua.
-- ─────────────────────────────────────────────────────────────
local function indiceDeValor(opciones, valorBuscado)
    for i, op in ipairs(opciones) do
        if op.valor == valorBuscado then return i - 1 end
    end
    return 0
end

local function filaGenerica(veh, tipo, nombre)
    local opciones = { { nombre = 'De fábrica', valor = -1 } }
    for i = 0, GetNumVehicleMods(veh, tipo) - 1 do
        table.insert(opciones, { nombre = nombreDeMod(veh, tipo, i), valor = i })
    end
    return {
        id = 'mod_' .. tipo, tipo = tipo, accion = 'mod', nombre = nombre, kind = 'ciclo',
        opciones = opciones, indiceActual = indiceDeValor(opciones, GetVehicleMod(veh, tipo)),
    }
end

local function filaTipoRueda(veh)
    local opciones = {}
    for tipoRueda, nombre in pairs(Config.TiposRueda) do
        table.insert(opciones, { nombre = nombre, valor = tipoRueda })
    end
    table.sort(opciones, function(a, b) return a.valor < b.valor end)
    return {
        id = 'tipoRueda', accion = 'tipoRueda', nombre = 'Tipo de rueda', kind = 'ciclo',
        opciones = opciones, indiceActual = indiceDeValor(opciones, GetVehicleWheelType(veh)),
    }
end

-- Arma las opciones de RIN para un tipo de rueda puntual -- hay que
-- cambiar el tipo de rueda del auto temporalmente para poder consultarlas
-- (GetNumVehicleMods(veh,23) depende del tipo puesto ahora mismo), y
-- devolverlo como estaba. Se usa tanto al abrir el menú como cuando el
-- jugador cambia el tipo de rueda desde el menú (callback `listarRines`).
local function filaRin(veh, tipoRuedaSeleccionado)
    local original = GetVehicleWheelType(veh)
    SetVehicleWheelType(veh, tipoRuedaSeleccionado)

    local opciones = {}
    for i = 0, GetNumVehicleMods(veh, 23) - 1 do
        local nombreRin = nombreDeMod(veh, 23, i)
        if nombreRin == ('Opción %d'):format(i + 1) then
            nombreRin = ('Rin %d'):format(i + 1) -- el juego no le puso nombre a este rin
        end
        table.insert(opciones, { nombre = nombreRin, valor = i })
    end

    local actual = (tipoRuedaSeleccionado == original) and GetVehicleMod(veh, 23) or -1
    SetVehicleWheelType(veh, original)

    if #opciones == 0 then
        opciones = { { nombre = 'No disponibles en este vehículo', valor = -1 } }
    end

    return { id = 'rin', accion = 'rueda', nombre = 'Rin', kind = 'ciclo', opciones = opciones, indiceActual = indiceDeValor(opciones, actual) }
end

local function filaOpciones(id, nombre, tablaOpciones, actualValor)
    local opciones = {}
    for indice, nom in pairs(tablaOpciones) do
        table.insert(opciones, { nombre = nom, valor = indice })
    end
    table.sort(opciones, function(a, b) return a.valor < b.valor end)
    return { id = id, accion = id, nombre = nombre, kind = 'ciclo', opciones = opciones, indiceActual = indiceDeValor(opciones, actualValor) }
end

local function filaLivery(veh)
    local cantidad = GetVehicleLiveryCount(veh)
    if not cantidad or cantidad <= 0 then return nil end

    local opciones = { { nombre = 'Ninguna', valor = -1 } }
    for i = 0, cantidad - 1 do
        table.insert(opciones, { nombre = ('Diseño %d'):format(i + 1), valor = i })
    end

    return { id = 'livery', accion = 'livery', nombre = 'Librea', kind = 'ciclo', opciones = opciones, indiceActual = indiceDeValor(opciones, GetVehicleLivery(veh)) }
end

-- Las luces Xenón no tienen "de fábrica" real (siempre hay un índice de
-- color puesto) -- mismo rango 0-12 que ya usaba el diálogo viejo.
local function filaXenon(veh)
    local opciones = {}
    for i = 0, 12 do
        table.insert(opciones, { nombre = ('Color %d'):format(i + 1), valor = i })
    end
    return {
        id = 'xenon', nombre = 'Luces Xenón', kind = 'toggle_ciclo',
        activo = IsToggleModOn(veh, 22), accionToggle = 'xenon_toggle', accionColor = 'xenon_color',
        opciones = opciones, indiceActual = indiceDeValor(opciones, GetVehicleXenonLightsColor(veh)),
    }
end

local function construirDatosTuning(veh)
    local rendimiento = {}
    for _, cat in ipairs(Config.CategoriasRendimiento) do
        table.insert(rendimiento, filaGenerica(veh, cat.tipo, cat.nombre))
    end

    local carroceria = {}
    for _, cat in ipairs(Config.CategoriasCarroceria) do
        table.insert(carroceria, filaGenerica(veh, cat.tipo, cat.nombre))
    end

    local primario, secundario = GetVehicleColours(veh)
    local perla, rines         = GetVehicleExtraColours(veh)

    local estetica = {
        { id = 'colorPrimario',   accion = 'color', slot = 1, nombre = 'Color primario',   kind = 'paleta', actual = primario },
        { id = 'colorSecundario', accion = 'color', slot = 2, nombre = 'Color secundario', kind = 'paleta', actual = secundario },
        { id = 'colorPerla',      accion = 'color', slot = 3, nombre = 'Color perla',      kind = 'paleta', actual = perla },
        { id = 'colorRines',      accion = 'color', slot = 4, nombre = 'Color de rines',   kind = 'paleta', actual = rines },
        filaOpciones('vidrio',  'Vidrios',           Config.TintesVentana,  GetVehicleWindowTint(veh)),
        filaOpciones('patente', 'Estilo de patente', Config.EstilosPatente, GetVehicleNumberPlateTextIndex(veh)),
    }
    local livery = filaLivery(veh)
    if livery then table.insert(estetica, livery) end

    local nr, ng, nb = GetVehicleNeonLightsColour(veh)
    local hr, hg, hb = GetVehicleTyreSmokeColor(veh)

    local luces = {
        {
            id = 'neon', nombre = 'Neón', kind = 'toggle_color',
            activo = IsVehicleNeonLightEnabled(veh, 0), color = { nr, ng, nb },
            accionToggle = 'neon_toggle', accionColor = 'neon_color',
        },
        filaXenon(veh),
        {
            id = 'humo', nombre = 'Humo de neumáticos', kind = 'toggle_color',
            activo = IsToggleModOn(veh, 20), color = { hr, hg, hb },
            accionToggle = 'humo_toggle', accionColor = 'humo_color',
        },
    }

    return {
        categorias = {
            { id = 'rendimiento', nombre = 'Rendimiento',    filas = rendimiento },
            { id = 'carroceria',  nombre = 'Carrocería',     filas = carroceria },
            { id = 'ruedas',      nombre = 'Ruedas',         filas = { filaTipoRueda(veh), filaRin(veh, GetVehicleWheelType(veh)) } },
            { id = 'estetica',    nombre = 'Estética',       filas = estetica },
            { id = 'luces',       nombre = 'Luces y Extras', filas = luces },
        },
    }
end

-- ─────────────────────────────────────────────────────────────
-- Abrir/cerrar el menú -- guarda cuál auto/netId está en edición, y los
-- datos ya construidos (`datosTuningActual`) para no volver a consultar el
-- vehículo real en cada clic (evita parpadeos por la ida y vuelta al
-- servidor -- se edita este mismo Lua table en memoria y se vuelve a
-- dibujar el menú desde ahí, igual que hacía la versión vieja en JS).
-- ─────────────────────────────────────────────────────────────
local vehiculoTuningActual = nil
local netIdTuningActual    = nil
local datosTuningActual    = nil

local ICONOS_CATEGORIA = {
    rendimiento = 'fas fa-gauge-high',
    carroceria  = 'fas fa-car-side',
    ruedas      = 'fas fa-circle-dot',
    estetica    = 'fas fa-palette',
    luces       = 'fas fa-lightbulb',
}

local EMOJI_CATEGORIA = {
    rendimiento = '🏎️',
    carroceria  = '🚙',
    ruedas      = '⚙️',
    estetica    = '🎨',
    luces       = '💡',
}

-- Emoji por tipo de mod (mismo número `tipo` que Config.CategoriasRendimiento
-- / Config.CategoriasCarroceria, sin superposición entre ambas listas).
local EMOJI_TIPO_MOD = {
    [0]  = '🪽', -- Alerón
    [1]  = '🚧', -- Paragolpes delantero
    [2]  = '🚧', -- Paragolpes trasero
    [3]  = '📐', -- Faldones
    [4]  = '💨', -- Escape
    [5]  = '🏗️', -- Chasis
    [6]  = '🔲', -- Rejilla
    [7]  = '🚗', -- Capó
    [8]  = '🛡️', -- Guardabarros izquierdo
    [9]  = '🛡️', -- Guardabarros derecho
    [10] = '🏠', -- Techo
    [11] = '🔩', -- Motor
    [12] = '🛑', -- Frenos
    [13] = '⚙️', -- Transmisión
    [15] = '🔧', -- Suspensión
    [16] = '🛡️', -- Blindaje
}

-- Emoji por `id` de fila para las que no tienen `tipo` de mod (ruedas,
-- estética, luces -- ver construirDatosTuning).
local EMOJI_FILA_ID = {
    tipoRueda       = '⚙️',
    rin             = '🔵',
    vidrio          = '🕶️',
    patente         = '🔖',
    livery          = '🖼️',
    colorPrimario   = '🎨',
    colorSecundario = '🎨',
    colorPerla      = '✨',
    colorRines      = '🎡',
    neon            = '💡',
    humo            = '💨',
    xenon           = '🔆',
}

local function emojiDeFila(fila)
    return (fila.tipo and EMOJI_TIPO_MOD[fila.tipo]) or EMOJI_FILA_ID[fila.id] or '🔧'
end

-- Paleta VISUAL de los 160 colores de pintura (shared/colores_vehiculo.lua)
-- -- reemplaza el selector de texto buscable de antes (pedido del usuario,
-- 2026-08-07: "una paleta de colores, como la de las luces de neón"). Los
-- colores de pintura de GTA son 160 tonos FIJOS (con su brillo metálico/
-- mate real), no cualquier RGB como el neón -- así que en vez de un color
-- picker libre, se arma un menú tipo grilla donde cada fila muestra el
-- color REAL como swatch (iconColor), no solo el nombre. Se arma una sola
-- vez al cargar el recurso, no cada vez que se abre el menú.
local OPCIONES_PALETA_VISUAL = {}
for indice = 0, 159 do
    local color = Config.ColoresVehiculo[indice]
    if color then
        table.insert(OPCIONES_PALETA_VISUAL, {
            indice    = indice,
            title     = color.nombre,
            iconColor = ('#%02x%02x%02x'):format(color.r, color.g, color.b),
        })
    end
end

local function categoriaPorId(id)
    for _, cat in ipairs(datosTuningActual.categorias) do
        if cat.id == id then return cat end
    end
end

local abrirMenuTuningPrincipal -- forward declare, se usan entre sí
local ocultarPanelEstadisticas -- ídem, se define más abajo con el resto del panel NUI

-- ─────────────────────────────────────────────────────────────
-- Cámara libre de personalización (2026-08-07).
--
-- BUG encontrado y corregido (2026-08-09), 4 intentos con input directo
-- (teclado y mouse), NINGUNO funcionó -- confirmado paso a paso con
-- debug en pantalla en cada uno:
-- 1. Keybind custom (`lib.addKeybind` + `SetNuiFocusKeepInput(true)`) --
--    la tecla jamás llegaba a Lua.
-- 2. Control nativo de flecha directo (`IsDisabledControlPressed`, IDs
--    172-175) -- tampoco llegó nada: las flechas las usa el PROPIO menú
--    de ox_lib para navegar entre opciones, el NUI se queda con el
--    teclado entero cuando tiene foco de cursor.
-- 3. Eje X del mouse vía control nativo (`GetDisabledControlNormal`,
--    control 220, mismo patrón que usa `rpemotes-reborn` ya instalado en
--    el proyecto) -- se quedaba fijo en 0.000 siempre: ese control
--    resultó ser de joystick/gamepad, no de mouse.
-- 4. Heading de la cámara invisible de siempre (`GetGameplayCamRot`) --
--    esta sí cambiaba, PERO solo reflejaba la posición del mouse en el
--    momento de ABRIR el menú, no se seguía actualizando mientras el
--    menú quedaba abierto (confirmado por el usuario: heading distinto
--    cada vez que abría el panel, pero fijo mientras lo tenía abierto).
--    Conclusión: mientras el menú de `lib.registerContext` tiene el
--    cursor, NINGÚN input continuo (tecla mantenida o arrastre de mouse)
--    llega al juego, se lea como se lea.
--
-- Solución que quedó: BOTONES dentro del propio menú (girar
-- izq/der, acercar/alejar) -- un click normal de ox_lib, que es lo único
-- que sabemos con certeza que funciona siempre (es como funciona todo lo
-- demás del panel). Menos fluido que arrastrar el mouse, pero
-- garantizado. Cada click mueve un paso fijo y vuelve a abrir el mismo
-- menú (mismo patrón que "Rendimiento"/paleta de colores) para poder
-- clickear varias veces seguidas sin que se cierre.
-- ─────────────────────────────────────────────────────────────
local camaraTuning = nil
local camAnguloH    = 0.0
local camDistancia  = 4.5
local camAltura     = 1.2

local CAM_DISTANCIA_MIN  = 2.0
local CAM_DISTANCIA_MAX  = 11.0
local CAM_ALTURA_MIN     = -0.5 -- por debajo del auto, para ver el bajo/rines
local CAM_ALTURA_MAX     = 3.5  -- por arriba, para ver el techo
local CAM_PASO_GIRO      = 25.0 -- grados por click
local CAM_PASO_ZOOM      = 0.75 -- metros por click
local CAM_PASO_ALTURA    = 0.5  -- metros por click

local function actualizarCamaraTuning()
    if not camaraTuning or not vehiculoTuningActual or not DoesEntityExist(vehiculoTuningActual) then return end

    local centro = GetEntityCoords(vehiculoTuningActual)
    local x = centro.x + camDistancia * math.cos(math.rad(camAnguloH))
    local y = centro.y + camDistancia * math.sin(math.rad(camAnguloH))

    SetCamCoord(camaraTuning, x, y, centro.z + camAltura)
    PointCamAtCoord(camaraTuning, centro.x, centro.y, centro.z + 0.4)
end

local function iniciarCamaraTuning()
    camAnguloH   = GetEntityHeading(vehiculoTuningActual) + 180.0
    -- Distancia inicial más lejos que antes (era 4.5) -- pedido del
    -- usuario 2026-08-09: el panel del menú tapa buena parte de la
    -- pantalla, empezar más alejado deja ver más auto libre de entrada.
    camDistancia = 6.0
    camAltura    = 1.4

    camaraTuning = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamFov(camaraTuning, 50.0)
    actualizarCamaraTuning()
    SetCamActive(camaraTuning, true)
    RenderScriptCams(true, true, 300, true, false)
    DisplayRadar(false)
end

local function detenerCamaraTuning()
    if not camaraTuning then return end
    RenderScriptCams(false, true, 300, true, false)
    DestroyCam(camaraTuning, false)
    camaraTuning = nil
    DisplayRadar(true)
end

-- Botones de la cámara -- forward declare, los usa abrirMenuTuningPrincipal
-- de más abajo. Cada uno mueve un paso fijo y reabre el mismo menú para
-- poder clickear varias veces seguidas.
local function camGirar(grados)
    camAnguloH = camAnguloH + grados
    actualizarCamaraTuning()
end

local function camZoom(metros)
    camDistancia = math.max(CAM_DISTANCIA_MIN, math.min(CAM_DISTANCIA_MAX, camDistancia + metros))
    actualizarCamaraTuning()
end

local function camSubirBajar(metros)
    camAltura = math.max(CAM_ALTURA_MIN, math.min(CAM_ALTURA_MAX, camAltura + metros))
    actualizarCamaraTuning()
end

-- Agrega las filas de control de cámara al final de una lista de
-- opciones -- `reabrir` es la función que vuelve a abrir ESE MISMO menú
-- (para poder clickear varias veces seguidas sin que se cierre).
local function agregarBotonesCamara(opciones, reabrir)
    table.insert(opciones, { title = '↺ Girar cámara (izquierda)', icon = 'fas fa-rotate-left',  onSelect = function() camGirar(-CAM_PASO_GIRO); reabrir() end })
    table.insert(opciones, { title = '↻ Girar cámara (derecha)',   icon = 'fas fa-rotate-right', onSelect = function() camGirar(CAM_PASO_GIRO); reabrir() end })
    table.insert(opciones, { title = '🔼 Subir cámara',            icon = 'fas fa-arrow-up',   onSelect = function() camSubirBajar(CAM_PASO_ALTURA); reabrir() end })
    table.insert(opciones, { title = '🔽 Bajar cámara',            icon = 'fas fa-arrow-down', onSelect = function() camSubirBajar(-CAM_PASO_ALTURA); reabrir() end })
    table.insert(opciones, { title = '🔍 Acercar cámara',          icon = 'fas fa-magnifying-glass-plus',  onSelect = function() camZoom(-CAM_PASO_ZOOM); reabrir() end })
    table.insert(opciones, { title = '🔎 Alejar cámara',           icon = 'fas fa-magnifying-glass-minus', onSelect = function() camZoom(CAM_PASO_ZOOM); reabrir() end })
end

-- REDISEÑO 2026-07-20: ya NO revierte nada al cerrar -- los cambios que
-- probó el dueño quedan puestos y pendientes de que un mecánico los
-- confirme (ver server/main.lua, pendientesPorVehiculo). Cerrar el menú
-- (X, ESC, clic afuera, lo que sea) solo termina la sesión de edición.
local function cerrarMenuTuning()
    detenerCamaraTuning()
    if vehiculoTuningActual and DoesEntityExist(vehiculoTuningActual) then
        FreezeEntityPosition(vehiculoTuningActual, false)
    end
    FreezeEntityPosition(PlayerPedId(), false)
    ocultarPanelEstadisticas()
    vehiculoTuningActual = nil
    netIdTuningActual    = nil
    datosTuningActual    = nil
end

-- Fila de un solo botón (▶, avanza y da la vuelta con `%`) -- usado en
-- TODAS las categorías salvo Rendimiento, que tiene su propio menú
-- desplegable (ver abrirListaNiveles) a pedido del usuario (2026-07-20).
local function opcionFlecha(titulo, nombreActual, onAvanzar)
    return {
        title       = '▶ ' .. titulo,
        description = 'Actual: ' .. nombreActual,
        icon        = 'fas fa-chevron-right',
        onSelect    = onAvanzar,
    }
end

-- Precio de un nivel de Rendimiento -- `valor` es 0-based (-1 = de fábrica,
-- siempre gratis). Config.PreciosRendimiento está indexado igual que
-- Config.NombresRendimiento (índice 1 = nivel 1).
local function precioNivel(tipo, valor)
    local precios = Config.PreciosRendimiento[tipo]
    if not precios or valor < 0 then return 0 end
    return precios[valor + 1] or 0
end

-- Rendimiento: en vez de ciclar de a uno, muestra TODOS los niveles de una
-- (Motor Nivel 1/2/3...) con su precio, y aplica el que se clickee directo.
local function abrirListaNiveles(fila, titulo, aplicarIndice)
    local opciones = {}
    for i, op in ipairs(fila.opciones) do
        local esActual = (i - 1) == fila.indiceActual
        local precio   = precioNivel(fila.tipo, op.valor)
        table.insert(opciones, {
            title       = (esActual and '✅ ' or '⚪ ') .. op.nombre,
            description = precio > 0 and ('💰 $' .. exports['lrp_core']:formatearDinero(precio)) or 'Gratis',
            icon        = esActual and 'fas fa-check' or 'fas fa-circle',
            iconColor   = esActual and '#2fae5b' or nil,
            onSelect    = function() aplicarIndice(i - 1) end,
        })
    end

    lib.registerContext({
        id      = 'lrp_mechanic_tuning_niveles',
        title   = titulo,
        menu    = 'lrp_mechanic_tuning_categoria',
        onExit  = cerrarMenuTuning,
        options = opciones,
    })
    lib.showContext('lrp_mechanic_tuning_niveles')
end

local function abrirCategoriaTuning(catId)
    local cat = categoriaPorId(catId)
    local opciones = {}

    for _, fila in ipairs(cat.filas) do
        if fila.kind == 'ciclo' then
            -- Solo aplica el valor y avisa al servidor -- NO navega a ningún
            -- lado. Quién llama decide a qué panel volver después.
            local function aplicarValor(nuevoIndice)
                fila.indiceActual = nuevoIndice % #fila.opciones
                local nuevoValor  = fila.opciones[fila.indiceActual + 1].valor

                local nuevoNombre = fila.opciones[fila.indiceActual + 1].nombre

                if fila.id == 'tipoRueda' then
                    -- Cambiar el tipo de rueda invalida las opciones de
                    -- rin (dependen del tipo puesto) -- recalcular esa
                    -- fila también.
                    local nuevaFilaRin = filaRin(vehiculoTuningActual, nuevoValor)
                    cat.filas[2] = nuevaFilaRin
                    pedirMod(netIdTuningActual, 'rueda', { nuevoValor, nuevaFilaRin.opciones[nuevaFilaRin.indiceActual + 1].valor }, 'Tipo de rueda: ' .. nuevoNombre)
                elseif fila.id == 'rin' then
                    local tipoActual = cat.filas[1].opciones[cat.filas[1].indiceActual + 1].valor
                    pedirMod(netIdTuningActual, 'rueda', { tipoActual, nuevoValor }, 'Rin: ' .. nuevoNombre)
                elseif fila.accion == 'mod' then
                    pedirMod(netIdTuningActual, 'mod', { fila.tipo, nuevoValor }, fila.nombre .. ': ' .. nuevoNombre)
                else
                    pedirMod(netIdTuningActual, fila.accion, { nuevoValor }, fila.nombre .. ': ' .. nuevoNombre)
                end
            end

            if catId == 'rendimiento' then
                -- Rendimiento: menú desplegable con todos los niveles. Al
                -- elegir uno, se queda EN LA MISMA lista (solo se refresca
                -- el ✅) en vez de volver al panel de Rendimiento -- pedido
                -- explícito del usuario (2026-07-20): "que no se reinicie
                -- el panel, que siga igual".
                local titulo = emojiDeFila(fila) .. ' ' .. fila.nombre
                local function elegirNivel(nuevoIndice)
                    aplicarValor(nuevoIndice)
                    abrirListaNiveles(fila, titulo, elegirNivel)
                end
                local opcionActual  = fila.opciones[fila.indiceActual + 1]
                local precioActual  = precioNivel(fila.tipo, opcionActual.valor)
                table.insert(opciones, {
                    title       = titulo,
                    description = ('Actual: %s%s'):format(
                        opcionActual.nombre,
                        precioActual > 0 and ('  •  💰 $' .. exports['lrp_core']:formatearDinero(precioActual)) or ''
                    ),
                    icon        = 'fas fa-list',
                    onSelect    = function() abrirListaNiveles(fila, titulo, elegirNivel) end,
                })
            else
                -- Resto de categorías: un solo botón (▶), avanza y da la
                -- vuelta, se queda en el mismo panel de categoría.
                table.insert(opciones, opcionFlecha(
                    emojiDeFila(fila) .. ' ' .. fila.nombre,
                    fila.opciones[fila.indiceActual + 1].nombre,
                    function()
                        aplicarValor(fila.indiceActual + 1)
                        abrirCategoriaTuning(catId)
                    end
                ))
            end
        elseif fila.kind == 'paleta' then
            local colorActual = Config.ColoresVehiculo[fila.actual]
            -- Igual que "Rendimiento" (abrirListaNiveles) -- al elegir un
            -- color se queda EN LA MISMA lista (solo se refresca el ✅),
            -- no vuelve al panel de categoría. Pedido del usuario 2026-08-07:
            -- "poder cambiar rápido de colores sin salirse del panel".
            local function abrirPaletaColor()
                local opcionesColor = {}
                for _, c in ipairs(OPCIONES_PALETA_VISUAL) do
                    table.insert(opcionesColor, {
                        title     = c.title,
                        icon      = (c.indice == fila.actual) and 'fas fa-check' or 'fas fa-circle',
                        iconColor = c.iconColor,
                        onSelect  = function()
                            fila.actual = c.indice
                            pedirMod(netIdTuningActual, 'color', { fila.slot, c.indice }, fila.nombre .. ': ' .. c.title)
                            abrirPaletaColor()
                        end,
                    })
                end
                lib.registerContext({
                    id      = 'lrp_mechanic_paleta_color',
                    title   = '🎨 ' .. fila.nombre,
                    menu    = 'lrp_mechanic_tuning_categoria',
                    options = opcionesColor,
                })
                lib.showContext('lrp_mechanic_paleta_color')
            end

            table.insert(opciones, {
                title       = emojiDeFila(fila) .. ' ' .. fila.nombre,
                description = 'Actual: ' .. (colorActual and colorActual.nombre or ('Color %d'):format(fila.actual)),
                icon        = 'fas fa-palette',
                iconColor   = colorActual and ('#%02x%02x%02x'):format(colorActual.r, colorActual.g, colorActual.b) or nil,
                onSelect    = abrirPaletaColor,
            })
        elseif fila.kind == 'toggle_color' then
            table.insert(opciones, {
                title       = emojiDeFila(fila) .. ' ' .. fila.nombre,
                description = fila.activo and ('✅ Encendido -- tocá para apagar') or ('❌ Apagado -- tocá para encender'),
                icon        = fila.activo and 'fas fa-toggle-on' or 'fas fa-toggle-off',
                iconColor   = fila.activo and '#2fae5b' or nil,
                onSelect    = function()
                    fila.activo = not fila.activo
                    pedirMod(netIdTuningActual, fila.accionToggle, { fila.activo }, fila.nombre .. ': ' .. (fila.activo and 'Encendido' or 'Apagado'))
                    abrirCategoriaTuning(catId)
                end,
            })
            table.insert(opciones, {
                title       = '🖌️ Color de ' .. fila.nombre,
                description = ('RGB actual: %d, %d, %d'):format(fila.color[1], fila.color[2], fila.color[3]),
                icon        = 'fas fa-eye-dropper',
                onSelect    = function()
                    local hexActual = ('#%02x%02x%02x'):format(fila.color[1], fila.color[2], fila.color[3])
                    local input = lib.inputDialog('Color de ' .. fila.nombre, {
                        { type = 'color', label = 'Elegí un color', default = hexActual },
                    })
                    if input and input[1] then
                        local hex = input[1]:gsub('#', '')
                        fila.color = { tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16) }
                        pedirMod(netIdTuningActual, fila.accionColor, fila.color, 'Color de ' .. fila.nombre .. ': ' .. hexActual)
                    end
                    abrirCategoriaTuning(catId)
                end,
            })
        elseif fila.kind == 'toggle_ciclo' then
            table.insert(opciones, {
                title       = emojiDeFila(fila) .. ' ' .. fila.nombre,
                description = fila.activo and ('✅ Encendido -- tocá para apagar') or ('❌ Apagado -- tocá para encender'),
                icon        = fila.activo and 'fas fa-toggle-on' or 'fas fa-toggle-off',
                iconColor   = fila.activo and '#2fae5b' or nil,
                onSelect    = function()
                    fila.activo = not fila.activo
                    pedirMod(netIdTuningActual, fila.accionToggle, { fila.activo }, fila.nombre .. ': ' .. (fila.activo and 'Encendido' or 'Apagado'))
                    abrirCategoriaTuning(catId)
                end,
            })
            table.insert(opciones, opcionFlecha(
                '🖌️ Color de ' .. fila.nombre,
                fila.opciones[fila.indiceActual + 1].nombre,
                function()
                    fila.indiceActual = (fila.indiceActual + 1) % #fila.opciones
                    pedirMod(netIdTuningActual, fila.accionColor, { fila.opciones[fila.indiceActual + 1].valor }, 'Color de ' .. fila.nombre .. ': ' .. fila.opciones[fila.indiceActual + 1].nombre)
                    abrirCategoriaTuning(catId)
                end
            ))
        end
    end

    agregarBotonesCamara(opciones, function() abrirCategoriaTuning(catId) end)

    lib.registerContext({
        id      = 'lrp_mechanic_tuning_categoria',
        title   = (EMOJI_CATEGORIA[cat.id] or '🔧') .. '  ' .. cat.nombre,
        menu    = 'lrp_mechanic_tuning_principal',
        onExit  = cerrarMenuTuning,
        options = opciones,
    })
    lib.showContext('lrp_mechanic_tuning_categoria')
end

-- ─────────────────────────────────────────────────────────────
-- Panel de estadísticas EN VIVO (NUI propia, estadisticas.html) -- a un
-- costado de la pantalla mientras el menú de tuning (ox_lib, lado
-- derecho) sigue abierto -- pedido explícito (2026-07-20): "ver los 2
-- paneles al mismo tiempo". Es SOLO DE LECTURA (no recibe clics ni pide
-- foco), mismo patrón sin riesgo que minimal-hud/ammo-hud.
-- Los "techos" de cada estadística son aproximados (Rockstar nunca
-- documentó la fórmula real de esas barras) -- mismo criterio que los
-- precios hipotéticos de esta noche.
-- ─────────────────────────────────────────────────────────────
local function actualizarPanelEstadisticas(veh)
    if not veh or not DoesEntityExist(veh) then return end

    local velKmh = GetVehicleEstimatedMaxSpeed(veh) * 3.6
    SendNUIMessage({
        accion       = 'actualizar',
        velocidad    = (velKmh / 220) * 100,
        velocidadKmh = velKmh,
        aceleracion  = (GetVehicleAcceleration(veh) / 0.06) * 100,
        frenado      = (GetVehicleMaxBraking(veh) / 2.0) * 100,
        traccion     = (GetVehicleMaxTraction(veh) / 3.5) * 100,
    })
end

local function mostrarPanelEstadisticas(veh)
    SendNUIMessage({ accion = 'mostrar' })
    actualizarPanelEstadisticas(veh)
end

ocultarPanelEstadisticas = function()
    SendNUIMessage({ accion = 'ocultar' })
end

-- REDISEÑO 2026-08-07: el dueño prueba (en vivo, gratis) y cuando está
-- conforme toca "Confirmar cambios" -- eso bloquea el auto (no admite más
-- cambios) y avisa al mecánico para que revise y facture. El botón no
-- aparece si todavía no probó nada (nada que confirmar).
abrirMenuTuningPrincipal = function()
    local opciones = {}

    for _, cat in ipairs(datosTuningActual.categorias) do
        table.insert(opciones, {
            title    = (EMOJI_CATEGORIA[cat.id] or '🔧') .. '  ' .. cat.nombre,
            icon     = ICONOS_CATEGORIA[cat.id] or 'fas fa-wrench',
            onSelect = function() abrirCategoriaTuning(cat.id) end,
        })
    end

    if hayCambiosSinConfirmar then
        table.insert(opciones, {
            title       = '✅  Confirmar cambios',
            description = 'Terminá de probar antes de tocar esto -- después no vas a poder cambiar nada más hasta que te facturen',
            icon        = 'fas fa-clipboard-check',
            iconColor   = '#2fae5b',
            onSelect    = function()
                TriggerServerEvent('lrp_mechanic:confirmarCambiosVehiculo', netIdTuningActual)
                cerrarMenuTuning()
            end,
        })
    end

    agregarBotonesCamara(opciones, abrirMenuTuningPrincipal)

    local nombreVeh = vehiculoTuningActual and DoesEntityExist(vehiculoTuningActual)
        and GetLabelText(GetDisplayNameFromVehicleModel(GetEntityModel(vehiculoTuningActual))) or nil

    lib.registerContext({
        id      = 'lrp_mechanic_tuning_principal',
        title   = '🚗  Personalizar vehículo' .. ((nombreVeh and nombreVeh ~= 'NULL') and ('  •  ' .. nombreVeh) or ''),
        onExit  = cerrarMenuTuning,
        options = opciones,
    })
    lib.showContext('lrp_mechanic_tuning_principal')
end

local function abrirMenuTuning(veh, netId)
    vehiculoTuningActual = veh
    netIdTuningActual    = netId

    -- Consulta real al servidor -- por si quedaron cambios sin confirmar
    -- de una sesión anterior (el jugador cerró el menú y volvió después).
    hayCambiosSinConfirmar = lib.callback.await('lrp_mechanic:tieneCambiosSinConfirmar', false, netId) or false

    SetVehicleModKit(veh, 0)
    FreezeEntityPosition(veh, true)
    iniciarCamaraTuning()

    datosTuningActual = construirDatosTuning(veh)
    mostrarPanelEstadisticas(veh)
    abrirMenuTuningPrincipal()
end

-- ─────────────────────────────────────────────────────────────
-- Captura/aplica TODOS los mods de un vehículo -- lo usa lrp_garages para
-- guardar la personalización al meter el auto al garaje y volver a
-- aplicarla al sacarlo (si no, se pierde todo lo que pagó el jugador cada
-- vez que guarda el auto). Exportado para que otro recurso lo llame sin
-- duplicar la lista de tipos de mod acá definida.
-- ─────────────────────────────────────────────────────────────
local TIPOS_GENERICOS = { 23 } -- 23 = rin, no está en las listas de Config
for _, cat in ipairs(Config.CategoriasRendimiento) do table.insert(TIPOS_GENERICOS, cat.tipo) end
for _, cat in ipairs(Config.CategoriasCarroceria)  do table.insert(TIPOS_GENERICOS, cat.tipo) end

local function capturarModsVehiculo(veh)
    local datos = { mods = {} }

    for _, tipo in ipairs(TIPOS_GENERICOS) do
        datos.mods[tostring(tipo)] = GetVehicleMod(veh, tipo)
    end
    datos.wheelType = GetVehicleWheelType(veh)

    local primario, secundario = GetVehicleColours(veh)
    local perla, rines         = GetVehicleExtraColours(veh)
    datos.colorPrimario   = primario
    datos.colorSecundario = secundario
    datos.colorPerla      = perla
    datos.colorRines      = rines

    datos.vidrio  = GetVehicleWindowTint(veh)
    datos.patente = GetVehicleNumberPlateTextIndex(veh)
    datos.livery  = GetVehicleLivery(veh)

    datos.neonActivo = IsVehicleNeonLightEnabled(veh, 0)
    local nr, ng, nb  = GetVehicleNeonLightsColour(veh)
    datos.neonColor   = { nr, ng, nb }

    datos.xenonActivo = IsToggleModOn(veh, 22)
    datos.xenonColor  = GetVehicleXenonLightsColor(veh)

    datos.humoActivo = IsToggleModOn(veh, 20)
    local hr, hg, hb  = GetVehicleTyreSmokeColor(veh)
    datos.humoColor   = { hr, hg, hb }

    return datos
end
exports('capturarModsVehiculo', capturarModsVehiculo)

local function aplicarModsVehiculo(veh, datos)
    if not datos then return end

    SetVehicleModKit(veh, 0)

    if datos.wheelType then SetVehicleWheelType(veh, datos.wheelType) end
    if datos.mods then
        for tipoStr, valor in pairs(datos.mods) do
            SetVehicleMod(veh, tonumber(tipoStr), valor, false)
        end
    end

    if datos.colorPrimario and datos.colorSecundario then
        SetVehicleColours(veh, datos.colorPrimario, datos.colorSecundario)
    end
    if datos.colorPerla and datos.colorRines then
        SetVehicleExtraColours(veh, datos.colorPerla, datos.colorRines)
    end

    if datos.vidrio  then SetVehicleWindowTint(veh, datos.vidrio) end
    if datos.patente then SetVehicleNumberPlateTextIndex(veh, datos.patente) end
    if datos.livery  then SetVehicleLivery(veh, datos.livery) end

    if datos.neonActivo ~= nil then
        for i = 0, 3 do SetVehicleNeonLightEnabled(veh, i, datos.neonActivo) end
    end
    if datos.neonColor then
        SetVehicleNeonLightsColour(veh, datos.neonColor[1], datos.neonColor[2], datos.neonColor[3])
    end

    if datos.xenonActivo ~= nil then ToggleVehicleMod(veh, 22, datos.xenonActivo) end
    if datos.xenonColor and datos.xenonColor >= 0 then SetVehicleXenonLightsColor(veh, datos.xenonColor) end

    if datos.humoActivo ~= nil then ToggleVehicleMod(veh, 20, datos.humoActivo) end
    if datos.humoColor then
        SetVehicleTyreSmokeColor(veh, datos.humoColor[1], datos.humoColor[2], datos.humoColor[3])
    end
end
exports('aplicarModsVehiculo', aplicarModsVehiculo)

-- ─────────────────────────────────────────────────────────────
-- Mecánico REVISA (no cobra todavía) los cambios que el DUEÑO dejó
-- confirmados en su auto -- uno por uno, cada uno con animación + barra
-- de progreso. El auto YA tiene los cambios puestos (se aplicaron en
-- vivo cuando el dueño los probaba) -- esto es solo la ceremonia de
-- revisarlos antes de armar la factura, no vuelve a tocar el vehículo.
-- Recién cuando están TODOS revisados aparece el botón de facturar --
-- una sola factura por el total, no un cobro por cada ítem (rediseño
-- 2026-08-07, reemplaza el confirmar-y-cobrar de a uno de antes).
-- ─────────────────────────────────────────────────────────────
local revisadosPorVehiculo = {} -- [netId] = { [itemId] = true }

-- Antes: 1 barra de progreso POR ítem pendiente (uno por uno). Pedido del
-- usuario 2026-08-07: una sola barra para TODOS los cambios pendientes de
-- ese vehículo de una vez -- revisa todo junto en vez de repetir la
-- animación item por item.
local function revisarTodoConAnimacion(veh, alTerminar)
    local ped = PlayerPedId()
    if not DoesEntityExist(veh) or #(GetEntityCoords(ped) - GetEntityCoords(veh)) > 5.0 then
        lib.notify({ type = 'error', description = 'Estás muy lejos del vehículo.' })
        return
    end

    lib.requestAnimDict(Config.AnimConfirmar.dict)
    TaskPlayAnim(ped, Config.AnimConfirmar.dict, Config.AnimConfirmar.clip, 3.0, 3.0, -1, 1, 0, false, false, false)

    local completo = lib.progressBar({
        duration     = Config.AnimConfirmar.duracion,
        label        = '🔧 Revisando todos los cambios...',
        useWhileDead = false,
        canCancel    = true,
        disable      = { move = true, car = true, combat = true },
    })

    ClearPedTasks(ped)
    if completo then alTerminar() end
end

local function abrirConfirmarModificaciones(veh)
    local netId      = NetworkGetNetworkIdFromEntity(veh)
    local resultado  = lib.callback.await('lrp_mechanic:obtenerPendientes', false, netId)

    if not resultado or not resultado.confirmado or #resultado.items == 0 then
        lib.notify({ type = 'inform', description = (resultado and resultado.motivo) or 'Este vehículo no tiene modificaciones pendientes.' })
        return
    end

    local revisados = revisadosPorVehiculo[netId] or {}
    revisadosPorVehiculo[netId] = revisados

    local opciones = {}
    local total     = 0
    local faltan    = 0

    -- Los ítems ahora son solo INFORMATIVOS (no clickeables uno por uno) --
    -- la revisión real pasa toda junta con el botón de abajo.
    for _, item in ipairs(resultado.items) do
        total = total + item.precio
        local yaRevisado = revisados[item.id] == true
        if not yaRevisado then faltan = faltan + 1 end

        table.insert(opciones, {
            title       = (yaRevisado and '✅ ' or '🔧 ') .. item.etiqueta,
            description = item.precio > 0 and ('$' .. exports['lrp_core']:formatearDinero(item.precio)) or 'Gratis',
            icon        = yaRevisado and 'fas fa-check-double' or 'fas fa-check',
            disabled    = true,
        })
    end

    table.insert(opciones, {
        title       = '💰  TOTAL',
        description = ('$%s'):format(exports['lrp_core']:formatearDinero(total)),
        icon        = 'fas fa-calculator',
        iconColor   = '#2fae5b',
        disabled    = true,
    })

    if faltan > 0 then
        table.insert(opciones, {
            title       = '🔧  Revisar todos los cambios',
            description = ('%d cambio(s) pendiente(s) -- una sola barra para todos'):format(faltan),
            icon        = 'fas fa-wrench',
            iconColor   = '#3b82f6',
            onSelect    = function()
                revisarTodoConAnimacion(veh, function()
                    for _, item in ipairs(resultado.items) do revisados[item.id] = true end
                    abrirConfirmarModificaciones(veh) -- refresca la lista
                end)
            end,
        })
    end

    if faltan == 0 then
        table.insert(opciones, {
            title       = '📤  Enviar factura al cliente',
            description = 'El cliente tiene que estar cerca tuyo para recibirla',
            icon        = 'fas fa-file-invoice-dollar',
            iconColor   = '#f59e0b',
            onSelect    = function()
                revisadosPorVehiculo[netId] = nil
                TriggerServerEvent('lrp_mechanic:enviarFacturaVehiculo', netId)
            end,
        })
    end

    lib.registerContext({
        id      = 'lrp_mechanic_confirmar_pendientes',
        title   = '✅ Revisar modificaciones',
        options = opciones,
    })
    lib.showContext('lrp_mechanic_confirmar_pendientes')
end

-- ─────────────────────────────────────────────────────────────
-- Reparar vehículo -- ox_target sobre CUALQUIER auto, solo mecánicos en
-- servicio. El cobro real (al dueño) lo hace el servidor; acá solo se
-- aplican los natives de reparación una vez que el servidor confirma que
-- se pudo cobrar.
-- ─────────────────────────────────────────────────────────────
-- ─────────────────────────────────────────────────────────────
-- Cache de placas propias -- para que el ox_target de "Personalizar mi
-- vehículo" NO aparezca sobre autos de NPC/de otros jugadores (pedido
-- 2026-07-20). Se pide una vez al cargar y se refresca cada 60s (comprar
-- un auto nuevo, por ejemplo, no dispara ningún evento propio que se
-- pueda enganchar acá) -- así el chequeo en canInteract es instantáneo,
-- sin pegarle a la DB en cada frame que ox_target evalúa el menú.
-- ─────────────────────────────────────────────────────────────
local misPlacas = {}

local function refrescarMisPlacas()
    misPlacas = lib.callback.await('lrp_mechanic:obtenerMisPlacas', false) or {}
end

AddEventHandler('ox:playerLoaded', refrescarMisPlacas)
CreateThread(function()
    -- Al restart del recurso el jugador ya está cargado (ox:playerLoaded no
    -- vuelve a dispararse) -- refrescar de una para no dejar el menú
    -- "sin autos" hasta el primer ciclo de 60s.
    refrescarMisPlacas()
    while true do
        Wait(60000)
        refrescarMisPlacas()
    end
end)

exports.ox_target:addGlobalVehicle({
    {
        name        = 'lrp_reparar_vehiculo',
        icon        = 'fas fa-wrench',
        label       = '🔧 Reparar vehículo',
        distance    = 3.0,
        canInteract = function() return enServicio end,
        onSelect    = function(data)
            local netId = NetworkGetNetworkIdFromEntity(data.entity)
            TriggerServerEvent('lrp_mechanic:repararVehiculo', netId)
        end,
    },
    {
        -- Mecánico en servicio confirma (y cobra) los cambios que el dueño
        -- dejó pendientes -- ver abrirConfirmarModificaciones más abajo.
        name        = 'lrp_confirmar_modificaciones',
        icon        = 'fas fa-clipboard-check',
        label       = '✅ Confirmar modificaciones',
        distance    = 3.0,
        canInteract = function() return enServicio end,
        onSelect    = function(data)
            abrirConfirmarModificaciones(data.entity)
        end,
    },
})

-- ─────────────────────────────────────────────────────────────
-- Personalizar mi vehículo (2026-08-07, reemplaza el ox_target de
-- antes) -- ya NO alcanza con estar parado cerca: hay que estar
-- SENTADO COMO CONDUCTOR de tu propio auto, y el auto tiene que estar
-- parado dentro de una de las celdas del taller (Config.CeldasTaller).
-- El servidor SIGUE validando todo esto de nuevo al primer cambio que
-- se intente aplicar -- esto de acá es solo para mostrar el aviso en
-- el lugar/momento correcto, nunca reemplaza el chequeo real.
-- ─────────────────────────────────────────────────────────────
local function enCeldaDeTaller(veh)
    local coords = GetEntityCoords(veh)
    for _, celda in ipairs(Config.CeldasTaller) do
        if #(coords - vec3(celda.x, celda.y, celda.z)) <= Config.RadioCelda then
            return true
        end
    end
    return false
end

CreateThread(function()
    while true do
        local sleep = 1000
        local ped   = PlayerPedId()

        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            if GetPedInVehicleSeat(veh, -1) == ped then
                local placa = GetVehicleNumberPlateText(veh):gsub('%s+', '')
                if misPlacas[placa] and enCeldaDeTaller(veh) then
                    sleep = 0
                    mostrarAviso('[E] Personalizar mi vehículo')

                    if IsControlJustReleased(0, 38) then
                        abrirMenuTuning(veh, NetworkGetNetworkIdFromEntity(veh))
                    end
                end
            end
        end

        Wait(sleep)
    end
end)

RegisterNetEvent('lrp_mechanic:aplicarReparacion')
AddEventHandler('lrp_mechanic:aplicarReparacion', function(netId)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(veh) then return end

    SetVehicleFixed(veh)
    SetVehicleDeformationFixed(veh)
    SetVehicleUndriveable(veh, false)
    SetVehicleEngineHealth(veh, 1000.0)
    SetVehicleBodyHealth(veh, 1000.0)
    SetVehiclePetrolTankHealth(veh, 1000.0)
    SetVehicleDirtLevel(veh, 0.0)
end)

-- El servidor ya cobró -- acá se aplica el native real según qué se eligió
-- en el menú de personalizar (ver abrirMenuTuning más arriba).
RegisterNetEvent('lrp_mechanic:aplicarMod')
AddEventHandler('lrp_mechanic:aplicarMod', function(netId, accion, valores)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not DoesEntityExist(veh) then return end

    SetVehicleModKit(veh, 0)

    if accion == 'mod' then
        SetVehicleMod(veh, valores[1], valores[2], false)
    elseif accion == 'rueda' then
        SetVehicleWheelType(veh, valores[1])
        SetVehicleMod(veh, 23, valores[2], false)
    elseif accion == 'color' then
        local slot, valor = valores[1], valores[2]
        if slot == 1 or slot == 2 then
            local r, g = GetVehicleColours(veh)
            if slot == 1 then r = valor else g = valor end
            SetVehicleColours(veh, r, g)
        else
            local p, w = GetVehicleExtraColours(veh)
            if slot == 3 then p = valor else w = valor end
            SetVehicleExtraColours(veh, p, w)
        end
    elseif accion == 'neon_toggle' then
        for i = 0, 3 do SetVehicleNeonLightEnabled(veh, i, valores[1]) end
    elseif accion == 'neon_color' then
        SetVehicleNeonLightsColour(veh, valores[1], valores[2], valores[3])
    elseif accion == 'xenon_toggle' then
        ToggleVehicleMod(veh, 22, valores[1])
    elseif accion == 'xenon_color' then
        SetVehicleXenonLightsColor(veh, valores[1])
    elseif accion == 'humo_toggle' then
        ToggleVehicleMod(veh, 20, valores[1])
    elseif accion == 'humo_color' then
        SetVehicleTyreSmokeColor(veh, valores[1], valores[2], valores[3])
    elseif accion == 'vidrio' then
        SetVehicleWindowTint(veh, valores[1])
    elseif accion == 'patente' then
        SetVehicleNumberPlateTextIndex(veh, valores[1])
    elseif accion == 'livery' then
        SetVehicleLivery(veh, valores[1])
    end

    -- Refresca el panel de estadísticas en vivo si es el auto que se está
    -- personalizando ahora mismo (Motor/Frenos/Suspensión cambian las
    -- natives reales de velocidad/frenado/tracción).
    if veh == vehiculoTuningActual then
        -- La velocidad máxima estimada tarda un toque en recalcularse
        -- adentro del juego tras cambiar el motor (a diferencia del
        -- frenado, que se aplica instantáneo) -- leerla de una a veces
        -- devuelve el valor viejo. Un margen chico alcanza.
        CreateThread(function()
            Wait(150)
            actualizarPanelEstadisticas(veh)
        end)
    end
end)

-- ─────────────────────────────────────────────────────────────
-- Factura manual -- ox_target sobre CUALQUIER jugador, solo mecánicos
-- (Mecánico o Jefe de Mecánica) en servicio.
-- ─────────────────────────────────────────────────────────────
exports.ox_target:addGlobalPlayer({
    {
        name        = 'lrp_mechanic_facturar',
        icon        = 'fas fa-file-invoice-dollar',
        label       = '🧾 Facturar',
        distance    = Config.Factura.distancia,
        canInteract = function() return enServicio end,
        onSelect    = function(data)
            local targetId = GetPlayerServerId(NetworkGetPlayerIndexFromPed(data.entity))

            local input = lib.inputDialog('Facturar cliente', {
                { type = 'number', label = 'Monto', required = true, min = 1, max = Config.Factura.montoMax },
                { type = 'input', label = 'Descripción (opcional)', placeholder = 'Servicio de taller' },
            })
            if not input or not input[1] then return end

            TriggerServerEvent('lrp_mechanic:enviarFactura', targetId, input[1], input[2])
        end,
    },
})

-- El cliente recibe la factura -- Aceptar (efectivo/transferencia) o
-- Rechazar. lib.registerContext en vez de lib.alertDialog a propósito
-- (alertDialog confirmado roto en esta versión de ox_lib, ver
-- lrp_basura para el mismo hallazgo).
RegisterNetEvent('lrp_mechanic:recibirFactura')
AddEventHandler('lrp_mechanic:recibirFactura', function(facturaId, descripcion, monto, nombreMecanico)
    local idMenu = 'lrp_mechanic_factura_' .. facturaId

    lib.registerContext({
        id      = idMenu,
        title   = '🧾 Factura de ' .. nombreMecanico,
        options = {
            {
                title       = descripcion,
                description = ('$%d'):format(monto),
                icon        = 'fas fa-receipt',
                disabled    = true,
            },
            {
                title    = '💵 Pagar en efectivo',
                icon     = 'fas fa-money-bill',
                onSelect = function()
                    TriggerServerEvent('lrp_mechanic:responderFactura', facturaId, 'aceptar', 'efectivo')
                end,
            },
            {
                title    = '🏦 Pagar por transferencia',
                icon     = 'fas fa-building-columns',
                onSelect = function()
                    TriggerServerEvent('lrp_mechanic:responderFactura', facturaId, 'aceptar', 'transferencia')
                end,
            },
            {
                title     = '❌ Rechazar',
                icon      = 'fas fa-xmark',
                iconColor = '#ef4444',
                onSelect  = function()
                    TriggerServerEvent('lrp_mechanic:responderFactura', facturaId, 'rechazar')
                end,
            },
        },
    })
    lib.showContext(idMenu)
end)
