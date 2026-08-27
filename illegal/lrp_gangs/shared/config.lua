Config = {}

-- Nombre genérico -- fácil de cambiar cuando se defina uno de fantasía.
-- "Banda 1": va a haber varias bandas más adelante (cada una con su propio
-- grupo/base/garaje) -- ver nota en memoria del proyecto, todavía no está
-- construido el soporte multi-banda, esto es solo el nombre por ahora.
Config.NombreBanda = 'Banda 1'

-- Primer nivel de organización criminal: banda 5 -> mafia 8 -> cartel 10.
Config.CupoMaximo = 5

-- Mismo criterio que Config.RadioContratar de lrp_police -- reclutar es
-- por cercanía real, no por ID a mano.
Config.RadioReclutar = 5.0

-- Punto de reunión física (Rancho/Strawberry) -- coords tomadas en el
-- juego con /coords, no inventadas. Solo para reclutar (E, cualquier
-- miembro puede pararse ahí, pero solo el líder puede reclutar de verdad).
Config.Base = { x = 146.55, y = -1518.97, z = 29.14, h = 143.82 }

-- Garaje de la banda -- ubicación DISTINTA a la base, mismo criterio que
-- lrp_garages (ciudadanos) pero compartido entre todos los miembros en vez
-- de por personaje. Cualquier miembro puede sacar/guardar acá.
Config.Garaje = { x = 159.84, y = -1534.14, z = 29.14, h = 34.92 }

Config.CupoMaximoAutos    = 2    -- vehículos que se le pueden asignar a la banda
Config.RadioGaraje        = 3.5  -- radio de detección para sacar/guardar
Config.CostoRegresoGaraje = 500  -- costo en efectivo para regresar un auto "perdido" en la calle

-- Armería -- a diferencia de las armas de policía (dar/sacar directo sin
-- límite, ver lrp_police darArmas/quitarArmas), acá hay STOCK finito por
-- item: cada vez que alguien saca 1, se descuenta hasta llegar a 0.
Config.Armeria     = { x = 176.15, y = -1518.30, z = 29.14, h = 243.60 }
Config.RadioArmeria = 3.0
