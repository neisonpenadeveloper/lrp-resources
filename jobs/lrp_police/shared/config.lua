Config = {}

-- Armas que recibe el oficial al entrar en servicio
Config.ArmasServicio = {
    { nombre = 'weapon_pistol',     municion = 120 },
    { nombre = 'weapon_nightstick', municion = 0   },
}

-- Puntos del vestier en la comisaría (brnx_vinewoodpd, 2026-07-22) -- varios
-- puntos con la misma función para que varios oficiales puedan vestirse a
-- la vez sin amontonarse en un solo lugar. Coords reales confirmadas por
-- el usuario con /coords.
Config.Lockers = {
    { x = 609.21, y = 16.30, z = 82.74 },
    { x = 606.47, y = 13.47, z = 82.74 },
    { x = 600.18, y = 14.34, z = 82.74 },
    { x = 599.03, y = 11.08, z = 82.74 },
}

-- Armería de policía (2026-07-22, pedido del usuario) -- gratis y sin
-- límite de stock (a diferencia de la armería de banda, que sí tiene stock
-- finito, ver lrp_gangs/server/armeria.lua). Solo exige estar en servicio,
-- sin chequeo de licencia de armas -- es el equipo oficial del cuerpo.
Config.PuntosArmeria = {
    { x = 619.44, y = 11.48, z = 82.74 },
    { x = 620.62, y = 13.90, z = 82.74 },
    { x = 617.64, y = 14.77, z = 82.74 },
    { x = 614.83, y = 14.43, z = 82.74 },
}

-- Lista simple de items -- la tienda (server/armeria.lua) arma el resto
-- (nombre/ícono los toma ox_inventory de la propia definición del item).
Config.ArmeriaItems = {
    { item = 'WEAPON_GLOCK22' },  -- pistola de dotación (2026-07-23, pedido del usuario, reemplazó WEAPON_PISTOL_MK2)
    { item = 'WEAPON_SMG' },
    { item = 'WEAPON_TACTICALRIFLE' },
    { item = 'WEAPON_STUNGUN' },
    { item = 'WEAPON_NIGHTSTICK' },
    { item = 'WEAPON_FLASHLIGHT' },
    { item = 'armour' },
    { item = 'handcuffs' },
    { item = 'handcuffkey' },
    { item = 'ammo-9' },
    { item = 'ammo-10' },
    { item = 'ammo-45' },
    { item = 'ammo-rifle' },
    { item = 'escudo_policial' },
}

-- Mostrador de pago de multas en la comisaría de Mission Row (para
-- CUALQUIER jugador, no solo policías).
Config.PagoMultas = { x = 439.28, y = -981.03, z = 30.69 }

-- Sistema de intereses y cobro automático de multas impagas.
Config.Multas = {
    interesPorDia    = 0.05,  -- +5% del monto original por cada 24hs sin pagar
    interesMaximo    = 0.50,  -- tope de +50% (10 días de interés)
    horasParaCobro   = 72,    -- 3 días sin pagar -> intento de cobro automático
    intervaloChequeo = 30,    -- minutos entre cada chequeo de cobro automático
}

-- Grados del grupo police en ox_core
Config.Grados = {
    [1]  = 'Cadete',
    [2]  = 'Oficial III',
    [3]  = 'Oficial II',
    [4]  = 'Oficial I',
    [5]  = 'Sargento II',
    [6]  = 'Sargento I',
    [7]  = 'Teniente II',
    [8]  = 'Teniente I',
    [9]  = 'Capitán II',
    [10] = 'Capitán I',
    [11] = 'Comandante',
    [12] = 'Jefe de Policía',
}

-- Ícono por rango (Font Awesome) -- misma clave que Config.Grados, para
-- usar en cualquier lista que muestre nombre + rango de un oficial.
Config.IconosGrado = {
    [1]  = 'fas fa-user',
    [2]  = 'fas fa-shield',
    [3]  = 'fas fa-shield-halved',
    [4]  = 'fas fa-star',
    [5]  = 'fas fa-star-half-stroke',
    [6]  = 'fas fa-certificate',
    [7]  = 'fas fa-medal',
    [8]  = 'fas fa-award',
    [9]  = 'fas fa-gem',
    [10] = 'fas fa-user-tie',
    [11] = 'fas fa-chess-king',
    [12] = 'fas fa-crown',
}

-- Distancia máxima para esposar a un jugador
Config.DistanciaEsposar = 3.0

-- Garaje policial (comisaría nueva -- brnx_vinewoodpd, 2026-07-22). Un solo
-- punto para sacar/guardar (área azul + [E], sin NPC) -- coords reales
-- confirmadas por el usuario con /coords.
Config.Garaje = {
    spawn      = { x = 495.86, y = 23.67, z = 69.51, h = 205.95 },
    devolucion = { x = 476.73, y = 9.79,  z = 69.51, radio = 3.0 },
}

-- Sueldo mientras está en servicio (pago automático al banco)
Config.Salario = {
    intervalo = 20, -- minutos entre cada pago (~10 horas de juego)
    montos = {
        [1]  = 1000,  -- Cadete
        [2]  = 1500,  -- Oficial III
        [3]  = 1800,  -- Oficial II
        [4]  = 2100,  -- Oficial I
        [5]  = 2500,  -- Sargento II
        [6]  = 2900,  -- Sargento I
        [7]  = 3300,  -- Teniente II
        [8]  = 3700,  -- Teniente I
        [9]  = 4200,  -- Capitán II
        [10] = 4700,  -- Capitán I
        [11] = 5300,  -- Comandante
        [12] = 6000,  -- Jefe de Policía
    },
}

-- Punto donde aparece el jugador al cumplir su condena en prisión.
Config.SalidaPrision = { x = 412.79, y = -978.77, z = 29.43, h = 91.16 }

-- Opciones de tiempo disponibles al enviar a alguien a prisión (minutos reales).
Config.TiemposPrision = { 1, 2, 3 }

-- Centro de las 3 celdas de Mission Row -- para enviar a alguien a prisión,
-- tiene que estar parado dentro de alguna de estas zonas.
Config.Celdas = {
    { x = 459.62, y = -994.15,  z = 24.91 },
    { x = 458.83, y = -997.82,  z = 24.91 },
    { x = 459.75, y = -1001.71, z = 24.91 },
}
Config.RadioCelda = 1.8

-- Flota nueva (comisaría brnx_vinewoodpd, 2026-07-22) -- 9 de los 10
-- modelos pedidos, confirmados instalados en nb_cars/dl_cars ('polcross'
-- se descartó, no está en ningún pack instalado). Grados: la van de
-- traslado y el Bearcat SWAT quedaron más restringidos por ser vehículos
-- especiales, el resto abierto a cualquier policía en servicio.
Config.VehiculosGaraje = {
    { modelo = 'police',         label = 'Patrulla',            grado = 1 },
    { modelo = 'nm_z71',         label = 'Z71 Policial',        grado = 1 },
    { modelo = 'pd_escalader',   label = 'Escalade Policial',   grado = 1 },
    { modelo = 'polbike',        label = 'Moto Policial',       grado = 1 },
    { modelo = 'polbmwm7',       label = 'BMW M7 Policial',     grado = 1 },
    { modelo = 'polcoach',       label = 'Van Policial',        grado = 1 },
    { modelo = 'polmustang',     label = 'Mustang Policial',    grado = 1 },
    { modelo = 'polsilverado19', label = 'Silverado Policial',  grado = 1 },
    { modelo = 'poldurango',     label = 'Durango Policial',    grado = 1 },
    { modelo = 'Prisonvan2rb',   label = 'Van de Traslado',     grado = 2 },
    { modelo = 'sw_bearcat',     label = 'Bearcat SWAT',        grado = 3 },
}

-- Oficina del capitán (MRPD) -- zona del panel de administración del Jefe
-- de Policía (grado 12 únicamente).
Config.OficinaJefe = { x = 449.77, y = -974.16, z = 30.69, radio = 1.5 }

-- Radio para "contratar" civiles cercanos desde el panel del Jefe.
Config.RadioContratar = 5.0
