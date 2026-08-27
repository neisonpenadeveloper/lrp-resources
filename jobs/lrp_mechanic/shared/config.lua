Config = {}

-- Casillero del taller (coords actualizadas 2026-08-07 a pedido del usuario).
Config.Locker = { x = -337.26, y = -166.52, z = 44.59 }

-- Blip del taller principal (Los Santos Customs) en el mapa.
Config.BlipTaller = { x = -358.93, y = -133.14, z = 38.70 }

-- Segundo taller (MLO gabz_bennys, coords confirmadas con /coords 2026-08-05)
-- -- por ahora solo tiene el ícono en el mapa, sin lógica propia todavía.
Config.TallerBenny = { x = -33.29, y = -1057.52, z = 28.40, heading = 37.24 }

-- Sueldo mientras está en servicio (pago automático al banco). Sin rangos
-- por ahora -- un solo monto para cualquier mecánico.
Config.Salario = {
    intervalo = 20,  -- minutos entre cada pago
    monto     = 800,
}

-- Costo fijo de una reparación completa (motor, carrocería, no se puede
-- conducir, etc.) -- se le cobra al DUEÑO registrado del vehículo, no al
-- mecánico ni a quien lo esté manejando.
Config.PrecioReparacion = 750

-- Costo fijo por CADA modificación de personalización aplicada (una pieza,
-- un color, etc. que no tenga precio propio -- ver Config.PreciosRendimiento
-- arriba) -- mismo criterio de cobro que la reparación.
Config.PrecioTuning = 150

-- Rediseño de personalización (2026-08-07, reemplaza la zona única de
-- antes): el DUEÑO del auto lo prueba a su gusto en el taller, y un
-- MECÁNICO en servicio confirma y cobra cada cambio por separado con
-- animación. Ahora hace falta que el auto esté PARADO DENTRO de una de
-- estas celdas puntuales (las bahías reales del taller, coords dadas por
-- el usuario) -- ya no alcanza con estar en un radio grande genérico.
-- Además hace falta estar SENTADO como conductor (ver client/main.lua).
Config.CeldasTaller = {
    { x = -327.46, y = -143.98, z = 39.02 },
    { x = -321.26, y = -129.47, z = 39.02 },
    { x = -325.12, y = -139.22, z = 39.02 },
    { x = -322.79, y = -133.67, z = 39.02 },
    { x = -319.49, y = -124.09, z = 39.02 },
    { x = -315.70, y = -113.65, z = 39.02 },
    { x = -317.56, y = -118.86, z = 39.02 },
    { x = -313.77, y = -108.41, z = 39.02 },
}
Config.RadioCelda = 4.0

-- Animación del mecánico al confirmar cada modificación pendiente.
Config.AnimConfirmar = {
    dict     = 'mini@repair',
    clip     = 'fixing_a_ped',
    duracion = 5000,
}

-- Categorías que usan el mod genérico de GTA (SetVehicleMod/GetNumVehicleMods)
-- -- no todos los vehículos soportan todas, el juego ignora las que no aplican.
-- Separadas en 2 grupos para el menú (Rendimiento / Carrocería).
Config.CategoriasRendimiento = {
    { tipo = 11, nombre = 'Motor' },
    { tipo = 12, nombre = 'Frenos' },
    { tipo = 13, nombre = 'Transmisión' },
    { tipo = 15, nombre = 'Suspensión' },
    { tipo = 16, nombre = 'Blindaje' },
}

-- Nombres reales de los niveles de mejora (igual que en Los Santos Customs
-- del juego) -- fijos y en español, porque estas 5 categorías son las
-- mismas para CUALQUIER vehículo. Las de Carrocería (abajo) sí cambian
-- según el auto, esas se le piden al juego directamente desde el cliente.
Config.NombresRendimiento = {
    [11] = { 'Motor Nivel 1', 'Motor Nivel 2', 'Motor Nivel 3', 'Motor Nivel 4 (EMS)' },
    [12] = { 'Frenos de Calle', 'Frenos Deportivos', 'Frenos de Competición' },
    [13] = { 'Transmisión de Calle', 'Transmisión Deportiva', 'Transmisión de Competición' },
    [15] = { 'Suspensión Rebajada', 'Suspensión de Calle', 'Suspensión Deportiva', 'Suspensión de Competición' },
    [16] = { 'Blindaje 20%', 'Blindaje 40%', 'Blindaje 60%', 'Blindaje 80%', 'Blindaje 100%' },
}

-- Precios CONFIRMADOS como definitivos (2026-08-07, auditoría de economía)
-- -- el rendimiento/blindaje es un lujo opcional, tiene sentido que cueste
-- caro (a diferencia de Config.PrecioReparacion, que es lo básico para que
-- el auto ande y se mantuvo accesible). Mismo orden que
-- Config.NombresRendimiento (índice 1 = nivel 1, etc). Más nivel = más caro.
-- "De fábrica" (quitar la pieza) no tiene costo, no está en esta tabla.
Config.PreciosRendimiento = {
    [11] = { 800, 1500, 2500, 4000 },   -- Motor
    [12] = { 400, 800, 1400 },          -- Frenos
    [13] = { 600, 1100, 1800 },         -- Transmisión
    [15] = { 500, 900, 1400, 2000 },    -- Suspensión
    [16] = { 1000, 2000, 3000, 4000, 5000 }, -- Blindaje
}

Config.CategoriasCarroceria = {
    { tipo = 0,  nombre = 'Alerón' },
    { tipo = 1,  nombre = 'Paragolpes delantero' },
    { tipo = 2,  nombre = 'Paragolpes trasero' },
    { tipo = 3,  nombre = 'Faldones' },
    { tipo = 4,  nombre = 'Escape' },
    { tipo = 5,  nombre = 'Chasis' },
    { tipo = 6,  nombre = 'Rejilla' },
    { tipo = 7,  nombre = 'Capó' },
    { tipo = 8,  nombre = 'Guardabarros izquierdo' },
    { tipo = 9,  nombre = 'Guardabarros derecho' },
    { tipo = 10, nombre = 'Techo' },
}

Config.TiposRueda = {
    [0] = 'Sport', [1] = 'Muscle', [2] = 'Lowrider', [3] = 'SUV',
    [4] = 'Off-road', [5] = 'Tuner', [6] = 'Bicicleta', [7] = 'High-end',
}

Config.TintesVentana = {
    [0] = 'Ninguno', [1] = 'Negro puro', [2] = 'Humo oscuro',
    [3] = 'Humo claro', [4] = 'De fábrica', [5] = 'Limusina', [6] = 'Verde',
}

Config.EstilosPatente = {
    [0] = 'Azul y blanco', [1] = 'Amarillo y negro', [2] = 'Amarillo y azul',
    [3] = 'Azul y blanco (Norte)', [4] = 'Azul y blanco (Yankton)',
}

-- Factura manual (2026-08-07) -- un mecánico en servicio le cobra a un
-- cliente un monto libre (mano de obra, algo fuera de lo ya tarifado
-- arriba). montoMax es un tope de seguridad, no un precio real.
Config.Factura = {
    distancia = 3.0,
    montoMax  = 50000,
}

-- Oficina del Jefe de Mecánica (2026-08-07) -- coords dadas por el
-- usuario (/coords parado ahí). Mismo patrón que Config.OficinaJefe de
-- lrp_police: panel de administración (contratar/ver empleados/expulsar/
-- banco del taller), solo accesible al rango 2 (Jefe de Mecánica).
Config.OficinaJefe    = { x = -342.65, y = -156.90, z = 44.59, radio = 1.5 }
Config.RadioContratar = 5.0

-- Cupo máximo de empleados (rango 1, "Mecánico") que puede tener
-- contratados el Jefe de Mecánica a la vez -- NO cuenta al Jefe mismo.
Config.MaxEmpleados = 4

Config.GradosMecanico = {
    [1] = 'Mecánico',
    [2] = 'Jefe de Mecánica',
}
