Config = {}

-- Cada cuánto (ms) se evalúa la vida del vehículo que estás manejando.
Config.IntervaloChequeo = 1000

-- Vida (%) por debajo de la cual el motor empieza a fallar al azar.
Config.UmbralFallas = 30

-- Vida (%) por debajo de la cual el motor queda AVERIADO del todo
-- (no arranca más hasta que un mecánico lo repare).
Config.UmbralAveria = 10

-- Probabilidad máxima (%) de falla por chequeo -- se alcanza justo antes
-- de la avería total; cerca del umbral de fallas la probabilidad es casi 0
-- y va subiendo a medida que baja la vida.
Config.ChanceFallaMax = 25

-- Amplificación de daño (GTA vanilla casi no daña el MOTOR en choques --
-- el golpe se lo lleva la carrocería). Cada punto de daño que reciba el
-- motor se multiplica por MultDanoMotor, y además una fracción del daño de
-- CARROCERÍA (MultDanoCarroceria) también golpea al motor -- así un choque
-- fuerte de verdad arruina el auto.
-- Subido 2026-08-06 a pedido del usuario ("más realista", más daño por
-- choques) -- un golpe fuerte ahora arruina el motor mucho más rápido.
Config.MultDanoMotor      = 4.0
Config.MultDanoCarroceria = 1.2

-- Umbrales de vida en los que se avisa al conductor (una sola vez por
-- umbral cruzado hacia abajo).
Config.Avisos = { 75, 50, 30, 15 }

-- Clases de vehículo excluidas del sistema (fallar en el aire o en el agua
-- es una trampa mortal, no realismo): 14 = botes, 15 = helicópteros,
-- 16 = aviones.
Config.ClasesExcluidas = { [14] = true, [15] = true, [16] = true }
