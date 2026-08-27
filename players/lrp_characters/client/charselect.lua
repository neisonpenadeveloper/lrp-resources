local CHAR_SLOTS = 3 -- debe coincidir con setr ox:characterSlots en server.cfg

-- Posición guardada del personaje seleccionado; spawn.lua la lee al cargar
SpawnPos = nil

local function confirmarSeleccion(charIdODatos, posicion)
    SpawnPos = posicion -- nil en personajes nuevos → spawn.lua usará el aeropuerto
    DoScreenFadeIn(300)
    Wait(400)
    TriggerServerEvent('ox:setActiveCharacter', charIdODatos)
end

GeneroNuevoPersonaje = 'male'  -- global: leído por spawn.lua al abrir el creador

local function mostrarCreacion(personajes)
    local resultado = lib.inputDialog('Crear Personaje', {
        { type = 'input',  label = 'Nombre',   required = true, placeholder = 'Juan',   min = 2, max = 32 },
        { type = 'input',  label = 'Apellido', required = true, placeholder = 'García', min = 2, max = 32 },
        { type = 'number', label = 'Edad',     required = true, default = 25, min = 18, max = 80 },
        { type = 'select', label = 'Género',   required = true, options = {
            { label = 'Masculino', value = 'male'   },
            { label = 'Femenino',  value = 'female' },
        }},
    })

    if not resultado then
        if personajes and #personajes > 0 then
            mostrarSeleccion(personajes)
        else
            mostrarCreacion(personajes)
        end
        return
    end

    local edad = tonumber(resultado[3]) or 25
    GeneroNuevoPersonaje = resultado[4] or 'male'

    -- os no existe en cliente FiveM; calculamos el timestamp manualmente
    -- (años desde 1970) * días/año * segundos/día * 1000 ms
    local anoNac  = 2026 - edad
    local fechaNac = math.floor((anoNac - 1970) * 365.2425 * 86400) * 1000

    confirmarSeleccion({
        firstName = resultado[1],
        lastName  = resultado[2],
        gender    = GeneroNuevoPersonaje,
        date      = fechaNac,
    }, nil)
end

function mostrarSeleccion(personajes)
    -- Construir mapa charId → datos del personaje para recuperar la posición al seleccionar
    local mapaPersonajes = {}
    local opciones = {}

    for _, p in ipairs(personajes) do
        mapaPersonajes[tostring(p.charId)] = p
        table.insert(opciones, {
            label = p.firstName .. ' ' .. p.lastName,
            value = tostring(p.charId),
        })
    end

    if #personajes < CHAR_SLOTS then
        table.insert(opciones, {
            label = ('+ Crear nuevo personaje (%d/%d slots)'):format(#personajes, CHAR_SLOTS),
            value = 'nuevo',
        })
    end

    local resultado = lib.inputDialog('Seleccionar Personaje', {
        { type = 'select', label = 'Elige tu personaje', options = opciones, required = true },
    })

    if not resultado then
        mostrarSeleccion(personajes)
        return
    end

    if resultado[1] == 'nuevo' then
        mostrarCreacion(personajes)
    else
        local personaje = mapaPersonajes[resultado[1]]
        -- Pasar posición guardada si existe (x puede ser nil en el primer login del personaje)
        -- Validar z: si está bajo tierra (< -50) la posición está corrupta, ignorar
        local posicion = personaje and personaje.x and personaje.z and personaje.z > -50 and {
            x       = personaje.x,
            y       = personaje.y,
            z       = personaje.z,
            heading = personaje.heading,
        } or nil

        confirmarSeleccion(tonumber(resultado[1]), posicion)
    end
end

RegisterNetEvent('ox:startCharacterSelect')
AddEventHandler('ox:startCharacterSelect', function(userId, personajes)
    Wait(300)

    if #personajes == 0 then
        mostrarCreacion(personajes)
    else
        mostrarSeleccion(personajes)
    end
end)
