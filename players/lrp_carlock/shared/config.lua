Config = {}

-- Radio en el que el DUEÑO de un auto civil registrado lo ve destrabado
-- solo (como sentir la llave en el bolsillo).
Config.RadioDueno = 8.0

-- Forzar cerradura con lockpick (item ya existente en ox_inventory).
-- Animación: mismo par ya confirmado funcionando en lrp_mechanic esta
-- misma sesión (agachado, manipulando algo) -- no se arriesga con un
-- nombre de animación de lockpicking específico sin poder probarlo en el
-- momento.
Config.Lockpick = {
    item     = 'lockpick',
    duracion = 10000,
    dict     = 'mini@repair',
    clip     = 'fixing_a_ped',
}
