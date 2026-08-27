-- ─────────────────────────────────────────────────────────────
-- Sistema de drogas -- marihuana, rediseño 2026-08-05 ("Moño de
-- marihuana"). Abierto a CUALQUIER jugador, no requiere banda.
-- ─────────────────────────────────────────────────────────────
Config = {}

-- Plantas silvestres fijas -- puntos donde YA hay marihuana lista: no hay
-- que plantar ni esperar, se corta directo con ALT + mirar la planta (ox_
-- target). Cada punto tiene su propio cooldown (servidor, nunca el
-- cliente) antes de poder recogerse de nuevo. Coords reales confirmadas
-- por el usuario con /coords.
Config.PuntosSilvestres = {
    { x = 2218.27, y = 5579.28, z = 53.92 },
    { x = 2223.05, y = 5578.61, z = 53.76 },
    { x = 2233.29, y = 5575.50, z = 53.89 },
    { x = 2219.35, y = 5576.62, z = 53.72 },
    { x = 2233.64, y = 5577.64, z = 53.93 },
}

-- Segundos entre cada recolección del MISMO punto.
-- Subido a valor de producción (2026-08-07, auditoría de economía) --
-- había quedado en el valor de prueba de 10s desde el 2026-08-05.
Config.CooldownSilvestre = 600

Config.RadioInteraccion = 2.5 -- radio de interacción [E] por planta

-- Punto de procesado -- "Procesar Marihuana": 1x Bolsa plástica vacía +
-- 5x Moño de marihuana -> 1x Bolsa de marihuana. Coords reales confirmadas
-- por el usuario con /coords.
Config.PuntoProcesado    = { x = 2433.70, y = 4969.17, z = 42.35 }
Config.RadioProcesado    = 2.5
Config.ProcesarDuracion  = 10000 -- ms de la barra de progreso

Config.ProcesarRequisitos = {
    { item = 'bolsa_plastica',  cantidad = 1, label = 'Bolsa Plastica Vacia' },
    { item = 'mono_marihuana',  cantidad = 5, label = 'Moño de marihuana' },
}
Config.ProcesarProducto  = 'bolsa_marihuana'
Config.ProcesarCantidad  = 1

-- ─────────────────────────────────────────────────────────────
-- Hablar con peatones de la calle -- panel de diálogo con NPCs.
--
-- Flujo: [E] Hablar cerca de CUALQUIER peatón (el NPC se detiene) -> se
-- abre el panel de opciones AL INSTANTE -> al elegir "Ofrecer vender
-- marihuana" arranca la barra de Config.DuracionOfrecer -> el resultado se
-- decide y se muestra recién AL TERMINAR esa barra.
--
-- La barra está en el ofrecimiento y no en el "hablar" (pedido del usuario
-- 2026-08-22): la espera tiene sentido donde hay algo en juego -- el NPC
-- decidiendo qué hacer con la oferta -- y no antes, cuando todavía no
-- pasa nada. Cancelar con [E] durante la barra corta todo y NO pasa nada:
-- no se gasta la bolsa, no se activa el cooldown y se puede reintentar
-- enseguida (al servidor no se le pide nada hasta que la barra termina).
--
-- El panel es a propósito un menú con lista de opciones aunque hoy tenga
-- una sola ("Ofrecer vender marihuana") -- está pensado para ir sumando
-- más cosas que se puedan hablar con un peatón (pedido del usuario 2026-08-22).
-- Para agregar una opción nueva: sumarla en abrirPanelDialogo()
-- (client/main.lua), sin tocar nada del escaneo de peds ni de la barra.
--
-- HISTORIA -- por qué "había desaparecido" el [E]: hasta el 2026-08-22 el
-- aviso de [E] Hablar solo se dibujaba si el jugador YA tenía una
-- bolsa_marihuana encima (`if not ofreciendoVenta and tieneBolsaCache`).
-- Sin bolsa, ningún peatón mostraba nada y parecía que el sistema estaba
-- roto o borrado. Ahora hablar es siempre posible y lo que depende de
-- tener la bolsa es solo la opción de vender DENTRO del panel.
--
-- 4 respuestas posibles al ofrecer la venta, decididas SIEMPRE server-side:
--   40% Acepta y paga Config.PagoVentaNPC
--   20% Rechaza y llama a la policía
--   20% Sale corriendo y gritando, y llama a la policía
--   20% Se enoja, saca un cuchillo o una pistola (al azar) y ataca de
--       verdad -- TaskCombatPed real, no una muerte automática sin salida,
--       el jugador puede pelear o escapar
--
-- En los 3 resultados malos el jugador SE QUEDA con la bolsa -- nunca se
-- la sacan, solo pierde el tiempo y se gana el problema.
-- ─────────────────────────────────────────────────────────────
Config.RadioVentaNPC = 2.5
Config.PagoVentaNPC = 150
Config.CooldownVentaNPC = 15 -- segundos, anti-spam por jugador
Config.DuracionOfrecer = 10000 -- ms de la barra "Ofreciendo la mercadería..."

-- Probabilidades acumuladas (el último tiene que ser 100) -- pedido del
-- usuario 2026-08-22: 3 de cada 4 resultados malos traen consecuencia real.
-- Para hacerlo más indulgente, subir 'acepta' y bajar los de abajo.
Config.ProbabilidadesVentaNPC = {
    { hasta = 40,  resultado = 'acepta' },
    { hasta = 60,  resultado = 'rechaza' },
    { hasta = 80,  resultado = 'huye' },
    { hasta = 100, resultado = 'ataque' },
}

-- Armas posibles cuando el NPC se enoja -- se elige una al azar en el
-- cliente. El cuchillo lo vuelve peligroso solo de cerca; la pistola lo
-- hace peligroso a distancia, así que la misma tirada puede terminar en
-- dos situaciones muy distintas.
Config.ArmasAtaqueNPC = { `WEAPON_KNIFE`, `WEAPON_PISTOL` }
