Config = {}

-- URL del webhook de Discord -- se lee del server.cfg (convar), NUNCA
-- hardcodeada acá ni en git (server.cfg ya está gitignoreado a
-- propósito, ver .gitignore). Usar 'set' en el server.cfg, NUNCA 'setr'
-- -- 'setr' replica el valor del convar a TODOS los clientes conectados,
-- lo que expondría la URL del webhook a cualquier jugador (podría
-- spamear/arruinar el canal de Discord). Server-only a propósito: este
-- archivo va en server_scripts, nunca en shared_scripts, para que ni
-- por accidente se cargue del lado del cliente.
Config.Webhook = GetConvar('lrp_logs:webhookDinero', '')

-- Canal SEPARADO para el killfeed (quién mató a quién y con qué) --
-- distinto canal a propósito, para no mezclar alertas de dinero con
-- actividad de RP normal (muertes son mucho más frecuentes).
Config.WebhookMuertes = GetConvar('lrp_logs:webhookMuertes', '')

-- Canal de seguridad (2026-08-09, parte 2 del pedido de "blindar el
-- server anti hacks") -- vigía de patrones de aimbot (ver
-- server/aimwatch.lua) y la alerta de "posible disparo sin línea de
-- vista" del killfeed. Mismo canal de Discord "logs de seguridad" que ya
-- usa FIREAC (resources/[core]/FIREAC) para sus propias alertas -- no
-- hace falta crear un canal nuevo.
Config.WebhookSeguridad = GetConvar('lrp_logs:webhookSeguridad', '')

-- Vigía de saltos de dinero (2026-08-07, incidente real -- un jugador
-- nuevo compró un auto de $51.000 a los pocos minutos de conectarse,
-- sin haber trabajado nada, y no dejó rastro en txAdmin ni en el grupo
-- admin -- probablemente un cliente/menú modificado disparando algún
-- evento directo). Revisa cada jugador conectado cada
-- IntervaloRevisionMs y compara su plata total (efectivo + banco)
-- contra el chequeo anterior -- si subió más de UmbralSospechoso de
-- golpe, avisa a Discord con luz roja. No identifica CUÁL sistema dio
-- la plata (para eso hace falta revisar código a mano), pero avisa
-- SIEMPRE, sin importar qué recurso/evento la haya originado -- así no
-- hace falta instrumentar cada sistema económico uno por uno (y
-- arriesgarse a que se escape alguno, como pasó esta vez).
Config.IntervaloRevisionMs = 30000
Config.UmbralSospechoso    = 5000
