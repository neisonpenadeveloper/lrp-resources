local visible  = false
local infoData = { id = 0, dinero = 0 }
local hudPos   = nil  -- {x, y} nil = usa posición CSS por defecto

local function setVisible(v)
    visible = v
    SendNuiMessage(json.encode({ type = 'hud:toggle', visible = v }))
end

-- ─────────────────────────────────────────────────
-- Loop: estadísticas del juego (cada 500ms)
-- ─────────────────────────────────────────────────
CreateThread(function()
    while true do
        Wait(500)
        if not visible then goto continue end

        local ped    = PlayerPedId()
        local player = PlayerId()
        local weapon = GetSelectedPedWeapon(ped)

        SendNuiMessage(json.encode({
            type = 'hud:stats',
            data = {
                salud   = math.max(0, math.min(100, GetEntityHealth(ped) - 100)),
                chaleco = math.max(0, math.min(100, math.floor(GetPedArmour(ped)))),
                stamina = math.max(0, math.min(100, math.floor(GetPlayerSprintStaminaRemaining(player)))),
                comida  = math.max(0, math.min(100, math.floor(LocalPlayer.state['ox_status:hunger'] or 100))),
                agua    = math.max(0, math.min(100, math.floor(LocalPlayer.state['ox_status:thirst'] or 100))),
                ammo    = weapon ~= `weapon_unarmed` and GetAmmoInPedWeapon(ped, weapon) or nil,
            }
        }))
        ::continue::
    end
end)

-- ─────────────────────────────────────────────────
-- Dinero e ID desde el servidor
-- ─────────────────────────────────────────────────
RegisterNetEvent('lrp_hud:recibirDatos')
AddEventHandler('lrp_hud:recibirDatos', function(datos)
    for k, v in pairs(datos) do infoData[k] = v end
    SendNuiMessage(json.encode({ type = 'hud:info', data = infoData }))
end)

-- ─────────────────────────────────────────────────
-- Posición guardada entre sesiones
-- ─────────────────────────────────────────────────
local function cargarPosicion()
    local raw = GetResourceKvpString('lrp_hud_pos')
    if not raw then return end
    local pos = json.decode(raw)
    if pos and pos.x and pos.y then
        hudPos = pos
        SendNuiMessage(json.encode({ type = 'hud:setPos', pos = hudPos }))
    end
end

-- ─────────────────────────────────────────────────
-- Mover HUD: diálogo de ox_lib (sin conflicto de foco NUI)
-- ─────────────────────────────────────────────────
RegisterNetEvent('lrp_hud:abrirMenuPos')
AddEventHandler('lrp_hud:abrirMenuPos', function()
    if not visible then return end

    local sw, sh = GetScreenResolution()

    -- Posición actual como porcentaje de pantalla
    local pctX = hudPos and math.floor((hudPos.x / (sw - 350)) * 100) or 0
    local pctY = hudPos and math.floor((hudPos.y / (sh - 80))  * 100) or 70

    local input = lib.inputDialog('Posición del HUD', {
        { type = 'number', label = 'Horizontal  (0 = izquierda · 100 = derecha)', default = pctX, min = 0, max = 100 },
        { type = 'number', label = 'Vertical    (0 = arriba    · 100 = abajo)',   default = pctY, min = 0, max = 100 },
    })

    if not input then return end  -- usuario canceló

    hudPos = {
        x = math.floor(((input[1] or pctX) / 100) * (sw - 350)),
        y = math.floor(((input[2] or pctY) / 100) * (sh - 80)),
    }

    SendNuiMessage(json.encode({ type = 'hud:setPos', pos = hudPos }))
    SetResourceKvp('lrp_hud_pos', json.encode(hudPos))
    lib.notify({ type = 'success', description = 'Posición del HUD guardada.' })
end)

-- ─────────────────────────────────────────────────
-- Eventos de sesión
-- ─────────────────────────────────────────────────
AddEventHandler('ox:playerLoaded', function()
    setVisible(true)
    CreateThread(function()
        Wait(300)
        cargarPosicion()
    end)
end)

AddEventHandler('ox:playerLogout', function()
    setVisible(false)
    infoData = { id = 0, dinero = 0 }
end)
