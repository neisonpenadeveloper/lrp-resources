Config = {}

-- Tiendas de ropa con sus coordenadas y ped vendedor
-- Ajusta las coordenadas con /coords si el NPC aparece fuera de lugar
Config.Tiendas = {
    {
        nombre   = 'Binco',
        coords   = vec3(-706.84, -152.37, 37.42),
        heading  = 34.0,
        ped      = 'mp_m_shopkeep_01',
    },
    {
        nombre   = 'Suburban',
        coords   = vec3(12.27, -167.08, 57.10),
        heading  = 207.0,
        ped      = 'mp_m_shopkeep_01',
    },
    {
        nombre   = 'Ponsonbys',
        coords   = vec3(-165.64, -305.20, 39.73),
        heading  = 340.0,
        ped      = 'mp_m_shopkeep_01',
    },
}

-- Categorías de ropa navegables en la tienda
-- comp = índice de componente (esProp=false) o de prop (esProp=true)
Config.Categorias = {
    { label = 'Camiseta / Chaqueta',  comp = 11, esProp = false },
    { label = 'Pantalones',           comp = 4,  esProp = false },
    { label = 'Zapatos',              comp = 6,  esProp = false },
    { label = 'Torso (bajo chaqueta)',comp = 3,  esProp = false },
    { label = 'Camiseta interior',    comp = 8,  esProp = false },
    { label = 'Accesorios / Cadenas', comp = 7,  esProp = false },
    { label = 'Máscara',              comp = 1,  esProp = false },
    { label = 'Gorro / Casco',        comp = 0,  esProp = true  },
    { label = 'Gafas',                comp = 1,  esProp = true  },
    { label = 'Audífonos / Orejas',   comp = 2,  esProp = true  },
}

-- Componentes que se incluyen al guardar/restaurar el outfit completo
Config.ComponentesGuardados = { 1, 3, 4, 6, 7, 8, 9, 10, 11 }
Config.PropsGuardados        = { 0, 1, 2 }
