-- ─────────────────────────────────────────────────────────────
-- Trabajo de repartidor de pizza -- misma base de seguridad y el mismo
-- sistema de equipo (1-2 jugadores, con invitación) que lrp_basura.
-- ─────────────────────────────────────────────────────────────
Config = {}

Config.PuntoTrabajo = vector3(1233.52, -354.23, 69.08)
Config.HeadingTrabajo = 74.99
Config.RadioPuntoTrabajo = 3.0

Config.PuntoSpawnMoto = vector3(1237.59, -338.29, 69.08)
Config.HeadingSpawnMoto = 80.81
Config.Moto = 'faggio' -- scooter de fábrica en GTA V

-- Puntos de entrega REALES ya confirmados en el server -- se eligen al
-- azar, sin repetir, por trabajo.
Config.PuntosEntrega = {
    vector3(387.01, 789.68, 187.69),
    vector3(326.85, 537.27, 153.84),
    vector3(231.14, 673.80, 189.82),
    vector3(227.00, 766.99, 204.66),
    vector3(229.48, 1150.76, 225.55),
}

-- Cada turno usa los 5 puntos de Config.PuntosEntrega siempre (solo o en
-- pareja) -- ya no se elige una cantidad al azar.
-- Subido 2026-08-07 (auditoría de economía) de $5 a $20 -- con $5, un
-- turno completo (5 entregas, 8 min) rendía solo ~$3/min, muy por debajo
-- de trabajos pasivos como mecánico/EMS (~$40-45/min sin hacer nada). Con
-- $20: 5 entregas = $100 en 8 min, ~$12.5/min.
Config.PagoPorEntrega = 20

Config.TiempoLimiteTurno = 8 * 60 -- segundos
Config.FactorDanioMinimo = 0.5

-- Invitaciones de equipo (mismos valores que lrp_basura).
Config.RadioInvitar     = 10.0
Config.TiempoFormacion  = 90 -- segundos que dura abierta la formación de equipo
Config.TiempoInvitacion = 30 -- segundos que tiene el invitado para responder
