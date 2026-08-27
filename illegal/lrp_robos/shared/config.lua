Config = {}

-- Fase 1 del sistema de robos: cajas registradoras. Reusa las mismas 10
-- ubicaciones de las tiendas 'General' (ox_inventory/data/shops.lua) para
-- que el robo quede en el mismo 24/7 real, no en un punto inventado.
-- Sistema pensado para ir sumando fases (cajas fuertes, más tiendas) sin
-- tocar esto -- todo lo nuevo debería poder copiar este mismo esqueleto.
Config.Registradoras = {
    vec3(25.7, -1347.3, 29.49),
    vec3(-3038.71, 585.9, 7.9),
    vec3(-3241.47, 1001.14, 12.83),
    vec3(1728.66, 6414.16, 35.03),
    vec3(1697.99, 4924.4, 42.06),
    vec3(1961.48, 3739.96, 32.34),
    vec3(547.79, 2671.79, 42.15),
    vec3(2679.25, 3280.12, 55.24),
    vec3(2557.94, 382.05, 108.62),
    vec3(373.55, 325.56, 103.56),
}

Config.RadioInteraccion = 1.0

-- Sin arma equipada no se puede iniciar el robo (chequeado server-side con
-- exports.ox_inventory:GetCurrentWeapon, no se confía en el cliente).
Config.RequiereArma = true

-- Plata que da un robo exitoso (server decide el monto exacto al azar,
-- nunca lo manda el cliente).
Config.Recompensa = { min = 300, max = 800 }

-- Segundos que tarda en "recargarse" la MISMA caja después de robarla (se
-- marca apenas empieza el robo, no al terminar -- así no se puede
-- reintentar sin límite fallando el minijuego a propósito).
-- Subido a valor de producción (2026-08-07, auditoría de economía) -- había
-- quedado en el valor de prueba de 10s desde el 2026-07-23, una fuente de
-- plata infinita (10 cajas x $300-800 cada 10s).
Config.CooldownCaja = 600

-- Minijuego: secuencia de skill checks de ox_lib que hay que acertar TODOS
-- para llevarse la plata.
Config.Dificultad = { 'easy', 'easy', 'medium' }
