-- Formato de dinero único para todo el servidor: separador de miles con
-- "." (convención latina, la misma que ya usa minimal-hud con
-- toLocaleString("es-CO")) y SIEMPRE número entero (sin decimales) --
-- evita inconsistencias entre paneles y reduce el riesgo de bugs de
-- duplicación por manejo de centavos/decimales en la economía.
-- Ejemplos: 1 -> "1"  |  1000 -> "1.000"  |  1000000 -> "1.000.000"
local function formatearDinero(monto)
    monto = math.floor(tonumber(monto) or 0)

    local signo = monto < 0 and '-' or ''
    local texto = tostring(math.abs(monto))
    texto = texto:reverse():gsub('(%d%d%d)', '%1.'):reverse():gsub('^%.', '')

    return signo .. texto
end

exports('formatearDinero', formatearDinero)
