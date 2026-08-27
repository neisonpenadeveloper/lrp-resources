-- ─────────────────────────────────────────────────────────────
-- Trabajo de basurero -- adaptado de "yoda-garbage" (DiogoGramunha,
-- GitHub, gratis) a ox_core. Abierto a cualquier jugador, sin necesidad
-- de estar "empleado". Mismo patrón de seguridad que lrp_trucker: el
-- servidor lleva su propio registro del turno, nunca confía en que el
-- cliente le diga cuánta plata pagarle.
-- ─────────────────────────────────────────────────────────────
Config = {}

-- Punto donde se recibe el trabajo (target -- "Empezar turno" / "Terminar turno").
Config.PuntoTrabajo = vector3(-321.53, -1545.71, 31.02)
Config.RadioPuntoTrabajo = 3.0

-- Punto donde sale el camión de basura.
Config.PuntoSpawnCamion = vector3(-321.33, -1526.63, 27.55)
Config.HeadingSpawnCamion = 282.11
Config.Camion = 'trash' -- camión de basura de fábrica, viene con el juego

-- Zonas de recolección -- centros REALES ya confirmados en el server (los
-- mismos puntos de tiendas usados para el camionero), para no arriesgar
-- coordenadas de bolsas inventadas una por una.
--
-- BUG encontrado y corregido (2026-07-20): esparcir la bolsa al azar
-- dentro de un radio grande (35m) del centro a veces la hacía caer
-- adentro de un edificio/estructura (el centro está confirmado en la
-- calle, pero un punto al azar a 35m de ahí no) -- pedido del usuario:
-- una sola bolsa, puesta DIRECTO en el punto real confirmado, sin
-- desparramar. Config.RadioZona queda solo para el círculo visual del
-- blip de zona (ya no se usa para calcular dónde cae la bolsa).
Config.ZonasCentro = {
    vector3(25.7, -1347.3, 29.49),
    vector3(-1222.915, -906.983, 12.326),
    vector3(-165.15, -302.49, 38.6),
    vector3(-829.4, -1073.7, 10.3),
    vector3(342.99, -1298.26, 32.51),
}
Config.RadioZona = 15.0 -- solo visual (círculo del blip de zona)
Config.BolsasMin = 1
Config.BolsasMax = 1

-- Subido 2026-08-07 (auditoría de economía) de $15-25 a $35-55 por bolsa --
-- mismo criterio que pizza/camionero, rendía muy por debajo de los
-- trabajos pasivos (mecánico/EMS/policía) para el esfuerzo real que pide.
Config.PagoPorBolsa = { min = 35, max = 55 }

-- Mismo criterio que el camionero: tiempo límite visible en pantalla +
-- penalización por daño del camión al entregarlo.
Config.TiempoLimiteTurno = 8 * 60 -- segundos
Config.FactorDanioMinimo = 0.5
