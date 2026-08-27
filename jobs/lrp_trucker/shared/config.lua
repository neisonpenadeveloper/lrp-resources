-- ─────────────────────────────────────────────────────────────
-- Trabajo de camionero -- adaptado de "truckerjob" (Djonza, GitHub,
-- gratis, MIT-style) a ox_core. Abierto a cualquier jugador, sin
-- necesidad de estar "empleado" -- se sube de nivel repartiendo, y con
-- más nivel se desbloquean rutas más difíciles y mejor paga.
-- ─────────────────────────────────────────────────────────────
Config = {}

-- Punto de la empresa: acá se empieza y se entrega el camión al terminar.
Config.PuntoTrabajo = vector3(1196.9119, -3253.1448, 7.0952)
Config.RadioPuntoTrabajo = 3.0

Config.PuntoSpawnCamion = vector3(1182.86, -3245.65, 6.03)
Config.HeadingSpawnCamion = 94.51
-- Vehículo del reparto (2026-07-20): probamos 'bf400' (en realidad una
-- moto, error del pack original), 'packer' (muy grande), 'boxville' y
-- 'burrito' -- cambiado a 'mule' (camión de caja, de fábrica en GTA V,
-- pedido del usuario 2026-07-21).
Config.Camion = 'mule'

-- Multiplicador de torque + potencia del motor (2026-07-21, pedido del
-- usuario, subido de 1.2 a 1.35 porque el 20% no se sentía). 1.0 = sin
-- cambios, 1.35 = 35% más de fuerza de motor.
Config.MultiplicadorAceleracion = 1.35

-- Fuerza de freno (2026-07-21, pedido del usuario: "un freno bueno,
-- realista"). El 'mule' de fábrica frena bastante flojo (fBrakeForce
-- default ~0.5); 1.0 es un frenado fuerte y parejo, sin llegar a un
-- freno de auto de carrera (que ronda 1.3-1.5).
Config.FrenoCamion = 1.0

-- Tiempo límite por misión -- si se pasa, la misión se cancela sola (sin
-- paga) y el camión se borra. Confirmado funcionando en 4 min, subido a 8
-- (pedido del usuario, 2026-07-20).
Config.TiempoLimiteMision = 8 * 60 -- segundos

-- Penalización por daño del camión al entregarlo (2026-07-20, pedido del
-- usuario): la paga final se multiplica por un factor entre 0.5 (camión
-- destruido) y 1.0 (perfecto), según el promedio de vida de carrocería +
-- motor. Nunca baja de 0.5 -- un golpe no debería arruinar el viaje
-- entero, solo descontar.
Config.FactorDanioMinimo = 0.5

-- Pago fijo por entrega completada (2026-07-21, pedido del usuario) --
-- reemplaza el rango random que tenía cada misión. Se reparte entre los
-- miembros del equipo presentes al cobrar.
-- Subido 2026-08-07 (auditoría de economía) de $10 a $30 -- rendía
-- ~$6.25/min en un turno completo, muy por debajo de trabajos pasivos.
-- Con $30: 5 entregas = $150 en 8 min, ~$18.75/min (se mantiene un poco
-- por encima de pizza, mismo criterio relativo que antes).
Config.PagoPorEntrega = 30

-- Equipo (2026-07-21, pedido del usuario): solo o en pareja, mismo
-- patrón que lrp_basura/lrp_pizza.
Config.RadioInvitar     = 10.0
Config.TiempoFormacion  = 90 -- segundos que dura abierta la formación de equipo
Config.TiempoInvitacion = 30 -- segundos que tiene el invitado para responder

-- Destinos de entrega por dificultad (se elige uno al azar de la lista).
--
-- Reemplazados (2026-07-21, pedido del usuario) por 5 coordenadas reales
-- confirmadas en el server -- las mismas 5 para las 3 dificultades (lo
-- que cambia con el nivel es la paga/exp de Config.NivelesMisiones, no
-- el destino).
local PUNTOS_ENTREGA = {
    vector3(961.34, -2453.80, 28.57),
    vector3(931.12, -1969.24, 30.31),
    vector3(967.44, -1869.14, 31.29),
    vector3(907.52, -1724.65, 32.16),
    vector3(336.40, -1747.51, 29.46),
}

Config.DestinosEntrega = {
    facil   = PUNTOS_ENTREGA,
    media   = PUNTOS_ENTREGA,
    dificil = PUNTOS_ENTREGA,
}

-- Misiones disponibles por nivel del jugador -- a nivel N se desbloquean
-- todas las misiones de nivel <= N.
Config.NivelesMisiones = {
    [1] = {
        nombre   = 'Nivel 1',
        misiones = {
            {
                nombre      = 'Ruta 1',
                descripcion = 'Reparto simple, cerca de la ciudad.',
                dificultad  = 'facil',
                recompensa  = { exp = { min = 1, max = 3 } },
                pedModel    = 's_m_m_security_01',
            },
            {
                nombre      = 'Ruta 2',
                descripcion = 'Reparto simple, cerca de la ciudad.',
                dificultad  = 'facil',
                recompensa  = { exp = { min = 1, max = 3 } },
                pedModel    = 's_m_m_security_01',
            },
        },
    },
    [2] = {
        nombre   = 'Nivel 2',
        misiones = {
            {
                nombre      = 'Ruta media 1',
                descripcion = 'Reparto de distancia media.',
                dificultad  = 'media',
                recompensa  = { exp = { min = 2, max = 6 } },
                pedModel    = 's_m_m_trucker_01',
            },
            {
                nombre      = 'Ruta media 2',
                descripcion = 'Reparto de distancia media.',
                dificultad  = 'media',
                recompensa  = { exp = { min = 2, max = 6 } },
                pedModel    = 's_m_m_trucker_01',
            },
        },
    },
    [3] = {
        nombre   = 'Nivel 3',
        misiones = {
            {
                nombre      = 'Ruta difícil',
                descripcion = 'Reparto largo, mejor paga.',
                dificultad  = 'dificil',
                recompensa  = { exp = { min = 5, max = 10 } },
                pedModel    = 's_m_m_armoured_01',
            },
        },
    },
}

-- Experiencia necesaria para subir de nivel (bajado de 200/300 a 50/100,
-- pedido del usuario -- 2026-07-20). El pago es fijo (Config.PagoPorEntrega)
-- para todos los niveles -- lo que cambia con el nivel es la experiencia
-- por viaje (ver Config.NivelesMisiones arriba) y qué rutas se desbloquean.
Config.Niveles = {
    [1] = 0,   -- nivel inicial
    [2] = 50,
    [3] = 100,
}
