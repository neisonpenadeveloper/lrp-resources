Config = {}

-- Carga EN PASOS chicos (2026-08-04) -- la barra de carga sube de a poco, no
-- instantáneo, y el cobro va de a poco también (un cobro chico por cada paso
-- realmente entregado). Sigue siendo el servidor el único que decide cuánto
-- se cobra por paso (Config.PrecioPorPaso) -- nunca un número que mande el
-- cliente -- por la misma razón de siempre: el nivel de combustible y la
-- capacidad del tanque solo se pueden leer con natives DE CLIENTE
-- (GetVehicleFuelLevel/GetVehicleHandlingFloat), así que confiar en un costo
-- calculado por el cliente le abriría la puerta a cualquier jugador (no solo
-- un admin) para pagar $1 por un tanque lleno con un cliente modificado. Acá
-- el server no necesita saber nada de litros: solo cobra un precio fijo y
-- chico CADA VEZ que el cliente pide "un paso más" -- el cliente decide
-- cuántos pasos pedir (hasta completar el tanque o cancelar), pero nunca
-- decide CUÁNTO vale cada paso.
Config.PrecioPorPaso = 3

-- % del tanque que se agrega por cada paso, y cada cuánto tiempo (ms) se
-- pide un paso nuevo mientras se mantiene la carga -- con estos valores,
-- llenar un tanque vacío del todo tarda 100/2 = 50 pasos * 300ms = 15s
-- (costo total equivalente: 50 * $3 = $150, mismo precio de arranque que
-- antes, pero ahora cobrado proporcional a lo que realmente se cargó si se
-- corta antes de llegar al 100%).
Config.PorcentajePorPaso = 2
Config.IntervaloPasoMs = 300

Config.RadioInteraccion = 6.0

-- Consumo CALCULADO A MANO (no el nativo por RPM de FiveM, ver nota en
-- client/main.lua sobre por qué) -- pensado en minutos REALES de manejo
-- activo, no en una fórmula de motor difícil de calibrar a ciegas:
-- - Config.ConsumoInactivo: % del tanque por segundo con el motor prendido
--   pero el auto quieto (ralentí) -- bajo a propósito, es ambiental.
-- - Config.ConsumoPorVelocidad: % del tanque por segundo EXTRA a
--   Config.VelocidadReferencia (km/h) -- escala lineal con la velocidad real.
-- Subido 2026-08-06 a pedido del usuario ("más realista", consumo más
-- rápido) -- valores casi duplicados respecto al original. Con estos:
-- manejando en ciudad (~40 km/h) un tanque lleno dura ~7-8 min reales; en
-- autopista (~120 km/h) dura ~3 min. Ajustar acá si hace falta más/menos
-- frecuencia de carga.
Config.ConsumoInactivo = 0.03
Config.ConsumoPorVelocidad = 0.28
Config.VelocidadReferencia = 60.0

-- Autos AMBIENTALES (tráfico de NPCs, no comprados/registrados/de trabajo)
-- siempre muestran este % fijo mientras nadie real los maneje -- ni bajan
-- solos con el NPC manejando, ni suben. En cuanto un jugador real se sienta
-- de conductor, se deja de forzar este valor y arranca a consumirse normal
-- (empieza siempre desde acá) -- ver la nota en client/main.lua.
Config.CombustibleAmbiental = 30

-- Gasolineras reales del mapa vanilla de GTA V -- son los surtidores 3D que
-- YA están puestos en el mapa base, no se agrega ningún prop nuevo. Lista
-- tomada de LegacyFuel (github.com/InZidiuZ/LegacyFuel, licencia GPL-3.0,
-- un script de combustible FiveM muy usado) -- solo se reutilizan estas
-- coordenadas (datos de ubicación, no el código del script), verificadas por
-- años de uso comunitario.
Config.Gasolineras = {
    vector3(49.4187, 2778.793, 58.043),
    vector3(263.894, 2606.463, 44.983),
    vector3(1039.958, 2671.134, 39.550),
    vector3(1207.260, 2660.175, 37.899),
    vector3(2539.685, 2594.192, 37.944),
    vector3(2679.858, 3263.946, 55.240),
    vector3(2005.055, 3773.887, 32.403),
    vector3(1687.156, 4929.392, 42.078),
    vector3(1701.314, 6416.028, 32.763),
    vector3(179.857, 6602.839, 31.868),
    vector3(-94.4619, 6419.594, 31.489),
    vector3(-2554.996, 2334.40, 33.078),
    vector3(-1800.375, 803.661, 138.651),
    vector3(-1437.622, -276.747, 46.207),
    vector3(-2096.243, -320.286, 13.168),
    vector3(-724.619, -935.1631, 19.213),
    vector3(-526.019, -1211.003, 18.184),
    vector3(-70.2148, -1761.792, 29.534),
    vector3(265.648, -1261.309, 29.292),
    vector3(819.653, -1028.846, 26.403),
    vector3(1208.951, -1402.567, 35.224),
    vector3(1181.381, -330.847, 69.316),
    vector3(620.843, 269.100, 103.089),
    vector3(2581.321, 362.039, 108.468),
    vector3(176.631, -1562.025, 29.263),
    vector3(-319.292, -1471.715, 30.549),
    vector3(1784.324, 3330.55, 41.253),
}
