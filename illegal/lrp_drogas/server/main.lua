-- ─────────────────────────────────────────────────────────────
-- Sistema de drogas -- marihuana, rediseño 2026-08-05 ("Moño de
-- marihuana"): se reemplazó por completo el sistema viejo (cultivo con
-- plantines + laboratorio + NPC comprador fijo + ventas de 'weed') por
-- plantas silvestres fijas de recolección directa. Abierto a CUALQUIER
-- jugador (2026-08-05, pedido del usuario) -- ya no requiere banda.
-- ─────────────────────────────────────────────────────────────

-- ─────────────────────────────────────────────────────────────
-- Plantas silvestres fijas -- "Recoger Moño de marihuana".
-- Cooldown POR PUNTO (no por jugador) guardado en memoria -- se resetea si
-- el server reinicia, aceptable acá (bajo impacto, mismo criterio que se
-- usaba antes para el cooldown de venta al NPC).
-- ─────────────────────────────────────────────────────────────
local ultimaRecoleccionSilvestre = {} -- [indice] = os.time()

lib.callback.register('lrp_drogas:recogerSilvestre', function(source, indice)
    local src = source

    local punto = Config.PuntosSilvestres[indice]
    if not punto then return false end

    -- Nunca confiar en la distancia del cliente.
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    if #(GetEntityCoords(ped) - vector3(punto.x, punto.y, punto.z)) > 3.0 then
        lib.notify(src, { type = 'error', description = 'Tenés que estar cerca de la planta.' })
        return false
    end

    local ultima = ultimaRecoleccionSilvestre[indice]
    if ultima and (os.time() - ultima) < Config.CooldownSilvestre then
        local falta = Config.CooldownSilvestre - (os.time() - ultima)
        lib.notify(src, { type = 'error', description = ('Ya la recogieron, esperá %ds.'):format(falta) })
        return false
    end

    -- Marca el punto ANTES de dar el ítem (atómico) -- si 2 personas llegan
    -- casi al mismo tiempo, la segunda ya encuentra el cooldown puesto.
    ultimaRecoleccionSilvestre[indice] = os.time()

    local agregado = exports.ox_inventory:AddItem(src, 'mono_marihuana', 1)
    if not agregado then
        ultimaRecoleccionSilvestre[indice] = ultima -- revertir el cooldown, no se llevó nada
        lib.notify(src, { type = 'error', description = 'No tenés espacio en el inventario.' })
        return false
    end

    -- Avisa a TODOS los clientes cuándo vuelve a estar lista (GlobalState,
    -- replicado automático) -- así el cliente puede mostrar "Esperá Xs" y
    -- no dejar ni presionar E, en vez de recién enterarse después de la
    -- barra de 5s (bug reportado 2026-08-05). El servidor sigue validando
    -- el cooldown real arriba -- esto es solo para la UI, nunca la fuente
    -- de verdad.
    GlobalState['lrp_drogas_silv_' .. indice] = os.time() + Config.CooldownSilvestre

    lib.notify(src, { type = 'success', description = 'Recogiste un Moño de marihuana.' })
    return true
end)

-- ─────────────────────────────────────────────────────────────
-- Punto de procesado -- "Procesar Marihuana": consume Config.
-- ProcesarRequisitos (Bolsa plástica vacía + Moño de marihuana) y da
-- Config.ProcesarProducto (Bolsa de marihuana). Todo validado acá --
-- primero se confirma que tenga TODOS los materiales antes de sacar nada,
-- y si algo falla a mitad de camino se revierte lo ya sacado.
-- ─────────────────────────────────────────────────────────────
-- Candado por jugador -- defensa extra contra un cliente modificado
-- disparando el callback muchas veces seguidas sin esperar la barra
-- (auditoría de seguridad pedida por el usuario 2026-08-05). Sin esto, si
-- alguna de las llamadas a ox_inventory llegara a ceder el hilo en algún
-- punto (aunque hoy no lo hace), 2 llamadas casi simultáneas podrían pasar
-- el chequeo de "tengo los materiales" ANTES de que la primera los
-- descuente -- mismo tipo de carrera que ya se vio antes en este proyecto
-- con lrp_trucker. El candado se marca ANTES de cualquier chequeo/await,
-- así que cierra el hueco pase lo que pase del lado de ox_inventory.
local procesando = {} -- [src] = true mientras dura un procesado

lib.callback.register('lrp_drogas:procesarBolsa', function(source)
    local src = source
    if procesando[src] then return false end
    procesando[src] = true

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then procesando[src] = nil return false end

    local p = Config.PuntoProcesado
    if #(GetEntityCoords(ped) - vector3(p.x, p.y, p.z)) > 3.0 then
        lib.notify(src, { type = 'error', description = 'Tenés que estar en el punto de procesado.' })
        procesando[src] = nil
        return false
    end

    for _, req in ipairs(Config.ProcesarRequisitos) do
        if exports.ox_inventory:GetItemCount(src, req.item) < req.cantidad then
            lib.notify(src, { type = 'error', description = ('Te falta %dx %s.'):format(req.cantidad, req.item) })
            procesando[src] = nil
            return false
        end
    end

    local sacados = {}
    for _, req in ipairs(Config.ProcesarRequisitos) do
        local ok = exports.ox_inventory:RemoveItem(src, req.item, req.cantidad)
        if not ok then
            for _, s in ipairs(sacados) do
                exports.ox_inventory:AddItem(src, s.item, s.cantidad) -- revertir lo ya sacado
            end
            lib.notify(src, { type = 'error', description = 'No se pudo procesar.' })
            procesando[src] = nil
            return false
        end
        sacados[#sacados + 1] = req
    end

    local agregado = exports.ox_inventory:AddItem(src, Config.ProcesarProducto, Config.ProcesarCantidad)
    if not agregado then
        for _, s in ipairs(sacados) do
            exports.ox_inventory:AddItem(src, s.item, s.cantidad) -- revertir TODO lo sacado
        end
        lib.notify(src, { type = 'error', description = 'No tenés espacio en el inventario -- se te devolvieron los materiales.' })
        procesando[src] = nil
        return false
    end

    lib.notify(src, { type = 'success', description = 'Procesaste una Bolsa de marihuana.' })
    procesando[src] = nil
    return true
end)

-- ─────────────────────────────────────────────────────────────
-- Venta de Bolsa de Marihuana a peatones de la calle. El resultado
-- (acepta/rechaza/huye/ataque) lo decide ESTE código al azar contra
-- Config.ProbabilidadesVentaNPC -- el cliente solo pide "vender", nunca
-- elige ni conoce el resultado de antemano.
--
-- 'huye' y 'ataque' no necesitan nada especial acá: la huida y la pelea las
-- arma el cliente sobre SU ped local, porque los peatones ambientales no son
-- entidades sincronizadas entre jugadores. Lo que sí es responsabilidad del
-- servidor es la alerta a la policía -- ver abajo.
-- ─────────────────────────────────────────────────────────────
local ultimaVentaNPC = {} -- [src] = os.time(), cooldown anti-spam

local function resultadoAlAzar()
    local tirada = math.random(1, 100)
    for _, fila in ipairs(Config.ProbabilidadesVentaNPC) do
        if tirada <= fila.hasta then return fila.resultado end
    end
    return 'rechaza' -- nunca debería llegar acá si las probabilidades suman 100
end

lib.callback.register('lrp_drogas:venderNPC', function(source)
    local src = source

    local ultima = ultimaVentaNPC[src]
    if ultima and (os.time() - ultima) < Config.CooldownVentaNPC then
        return false
    end

    if exports.ox_inventory:GetItemCount(src, 'bolsa_marihuana') < 1 then
        return false
    end

    ultimaVentaNPC[src] = os.time()

    local resultado = resultadoAlAzar()

    if resultado == 'acepta' then
        exports.ox_inventory:RemoveItem(src, 'bolsa_marihuana', 1)
        exports.ox_inventory:AddItem(src, 'money', Config.PagoVentaNPC)
        return true, 'acepta', Config.PagoVentaNPC
    end

    -- Los dos resultados que llaman a la policía (2026-08-22). El jugador
    -- SE QUEDA con la bolsa en todos los casos malos -- no se la sacan,
    -- pierde el tiempo y se gana el problema. La alerta se manda desde el
    -- SERVIDOR con las coords reales del jugador: si se armara del lado del
    -- cliente, un cliente modificado podría no mandarla nunca.
    if resultado == 'rechaza' or resultado == 'huye' then
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 then
            local coords = GetEntityCoords(ped)
            local mensaje = resultado == 'huye'
                and 'Peatón huyendo aterrado -- posible venta de drogas'
                or  'Venta de drogas sospechosa'
            exports.lrp_police:enviarAlertaPolicial(mensaje, coords.x, coords.y, coords.z, '')
        end
    end

    return true, resultado
end)

AddEventHandler('playerDropped', function()
    procesando[source] = nil
    ultimaVentaNPC[source] = nil
end)
