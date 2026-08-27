Config = {}

-- Pillbox Hill Medical Center -- mismas coords que ya usa ox_core para el
-- blip de hospital (common/data/hospitals.json), no inventadas.
Config.Locker = { x = 340.5, y = -1396.8, z = 32.5 }

-- Sueldo mientras está en servicio (mismo patrón que lrp_police/lrp_mechanic).
Config.Salario = {
    intervalo = 20,  -- minutos entre cada pago
    monto     = 900,
}

-- Reanimar (sacar del sangrado antes de tiempo) es GRATIS -- es atención de
-- emergencia. Curar heridas (subir vida sin estar "muerto") sí se cobra,
-- mismo criterio que usa lrp_mechanic para reparar.
Config.PrecioCurar = 300

Config.DistanciaAccion = 3.0

-- Garaje de ambulancias -- un solo punto para sacar y devolver (a
-- diferencia del policial, EMS no necesita NPC).
Config.Garaje = { x = 273.24, y = -606.02, z = 42.89, h = 72.44, radio = 3.0 }

-- Vehículos disponibles en el garaje de EMS -- agregá los que quieras acá,
-- mismo formato que usa lrp_police (Config.VehiculosGaraje). "modelo" tiene
-- que ser el nombre exacto del vehículo (el spawn name, no el label).
Config.VehiculosGaraje = {
    { modelo = 'ambulance',     label = 'Ambulancia' },
    { modelo = 'DLAmbulance',   label = 'Ambulancia DL' },
    { modelo = 'DLAmbulance2',  label = 'Ambulancia DL II' },
    { modelo = 'DLAmbulance3',  label = 'Ambulancia DL III' },
    { modelo = 'DLM5EMS',       label = 'BMW M5 EMS' },
    { modelo = 'DLYAMAHAEMS',   label = 'Moto Yamaha EMS' },
}
