-- ─────────────────────────────────────────────────────────────
-- Un tiro a la cabeza con ARMA DE FUEGO mata al instante -- pedido
-- explícito del usuario (realismo típico de servidor RP). PERO un golpe
-- cuerpo a cuerpo (cuchillo, puño) por la espalda NO debe ser instakill
-- (protección ya pedida antes, ver client/keybinds.lua) -- las dos cosas
-- usan la nativa SetPedSuffersCriticalHits, que es un interruptor único
-- y no distingue el tipo de arma, así que no se puede resolver con esa
-- sola nativa.
--
-- Por eso acá se apaga PERMANENTEMENTE (ver keybinds.lua, corre cada
-- frame) y en su lugar detectamos el headshot a mano con:
--   - GetPedLastDamageBone: nativa oficial y estable para saber qué hueso
--     recibió el golpe (a diferencia de parsear a mano los índices del
--     array de CEventNetworkEntityDamage, que varían/contradicen entre
--     sí según distintas fuentes de la comunidad -- primer intento
--     descartado por esto mismo).
--   - GetWeapontypeGroup: para confirmar que el arma usada es de fuego,
--     no cuerpo a cuerpo (así no revive el instakill de cuchillo).
-- Solo victim/attacker (args[1]/args[2]) del evento se usan, que sí están
-- consistentemente documentados en todas las fuentes revisadas.
-- ─────────────────────────────────────────────────────────────
-- GetPedLastDamageBone NO devuelve un hash de nombre (GetHashKey('SKEL_Head')
-- da otro número) -- devuelve el bone TAG numérico, y el de la cabeza es
-- el ID bien conocido/documentado 31086. Confirmado con debug en vivo
-- (ver commit de esta corrección).
local BONE_TAG_CABEZA   = 31086
local HASH_GRUPO_MELEE  = GetHashKey('GROUP_MELEE')
local HASH_GRUPO_UNARME = GetHashKey('GROUP_UNARMED')

AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' then return end

    local victima = tonumber(args[1])
    local atacante = tonumber(args[2])
    if not victima or not atacante then return end
    if victima ~= PlayerPedId() then return end          -- solo procesar el propio ped
    if atacante == victima or atacante == 0 then return end -- no autodaño
    if not DoesEntityExist(atacante) then return end
    if GetEntityHealth(victima) <= 0 then return end      -- ya murió, nada que hacer

    local arma = GetSelectedPedWeapon(atacante)
    local grupo = GetWeapontypeGroup(arma)
    local encontrado, hueso = GetPedLastDamageBone(victima)

    if grupo == HASH_GRUPO_MELEE or grupo == HASH_GRUPO_UNARME then return end

    if encontrado and hueso == BONE_TAG_CABEZA then
        SetEntityHealth(victima, 0)
    end
end)
