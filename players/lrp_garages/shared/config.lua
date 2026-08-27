Config = {}

-- Garajes públicos -- cualquier vehículo del jugador se puede sacar/guardar
-- desde CUALQUIERA de estos puntos, no están atados a uno solo.
Config.Garajes = {
    {
        marker = vec3(240.15, -769.14, 30.76),  -- donde aparece el círculo y el texto
        spawn  = vec3(233.16, -804.63, 30.45),  -- donde aparece el vehículo al retirarlo
        spawnH = 92.76,                          -- heading del vehículo al spawnear
        radio  = 3.5,                            -- radio de detección del jugador
    },
    {
        marker = vec3(-2169.68, -377.41, 13.15),  -- salida del concesionario (2026-07-23)
        spawn  = vec3(-2169.68, -377.41, 13.15),
        spawnH = 327.10,
        radio  = 3.5,
    },
    {
        marker = vec3(-42.85, -1117.36, 26.43),  -- cerca del 2do concesionario, Benny's (2026-08-06)
        spawn  = vec3(-42.85, -1117.36, 26.43),
        spawnH = 54.07,
        radio  = 3.5,
    },
    {
        marker = vec3(-383.12, -125.29, 38.69),  -- cerca del taller mecánico principal (2026-08-07)
        spawn  = vec3(-383.12, -125.29, 38.69),
        spawnH = 129.98,
        radio  = 3.5,
    },
}

-- Costo en efectivo para regresar al garaje un vehículo que quedó "en la calle"
Config.CostoRegreso = 500
