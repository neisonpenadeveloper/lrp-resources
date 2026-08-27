Config = {}

Config.RadioInteraccion = 3.0

-- Paleta de colores básicos elegible al comprar (2026-08-03) -- 'indice' es
-- el índice real de pintura de GTA (el mismo que usa lrp_mechanic vía
-- SetVehicleColours/GetVehicleColours), no un RGB inventado -- así el auto
-- sale del concesionario con un color fijo elegido por el jugador en vez de
-- uno al azar, y lrp_mechanic lo puede recolorear después sin problema.
Config.ColoresBasicos = {
    { id = 'negro',    nombre = 'Negro',    indice = 0,   hex = '#0d1116' },
    { id = 'blanco',   nombre = 'Blanco',   indice = 111, hex = '#fffff6' },
    { id = 'azul',     nombre = 'Azul',     indice = 73,  hex = '#2354a1' },
    { id = 'amarillo', nombre = 'Amarillo', indice = 89,  hex = '#fbe212' },
    { id = 'rojo',     nombre = 'Rojo',     indice = 27,  hex = '#c00e1a' },
}

-- Catálogo -- los primeros 15 son los mismos autos que ya aparecen de
-- exhibición fija en la MLO (cars.lua de energy_dealershipauto); los 10
-- agregados el 2026-07-23 (sedanes/clásicos/4x4) solo existen en este
-- catálogo NUI, no como decoración física del salón -- no hace falta, la
-- vista previa 3D los spawnea igual al elegirlos.
-- Precios ajustados 2026-08-07 (auditoría de economía) -- escala
-- progresiva aplicada a TODO el catálogo (autos de acá y los agregados de
-- Config.VehiculosPlaya): -75% hasta $20k, -60% hasta $50k, -40% hasta
-- $100k, -20% hasta $150k, SIN TOCAR nada por encima de $150k (quedan como
-- meta aspiracional). Pedido explícito del usuario: la gama baja/media
-- tiene que ser accesible, los superdeportivos siguen siendo caros a
-- propósito.
Config.Vehiculos = {
    -- Autos Deportivos
    { model = 'comet6',     label = 'Comet SR',     precio = 51000,  categoria = 'Autos Deportivos' },
    { model = 'coquette4',  label = 'Coquette D10', precio = 54000,  categoria = 'Autos Deportivos' },
    { model = 'jester4',    label = 'Jester RR',    precio = 57000,  categoria = 'Autos Deportivos' },
    { model = 'growler',    label = 'Growler',      precio = 36000,  categoria = 'Autos Deportivos' },
    { model = 'euros',      label = 'Euros',        precio = 42000,  categoria = 'Autos Deportivos' },
    { model = 'zentorno',   label = 'Zentorno',     precio = 220000, categoria = 'Autos Deportivos' },
    { model = 'krieger',    label = 'Krieger',      precio = 195000, categoria = 'Autos Deportivos' },
    { model = 'italigto',   label = 'Itali GTO',    precio = 112000, categoria = 'Autos Deportivos' },

    -- Autos Sedans
    { model = 'vectre',       label = 'Vectre',             precio = 14000, categoria = 'Autos Sedans' },
    { model = 'tailgater2',   label = 'Tailgater S',        precio = 33000, categoria = 'Autos Sedans' },
    { model = 'cognoscenti2', label = 'Cognoscenti Cabrio', precio = 39000, categoria = 'Autos Sedans' },
    { model = 'schafter5',    label = 'Schafter V12',       precio = 34800, categoria = 'Autos Sedans' },
    { model = 'surano',       label = 'Surano',             precio = 43200, categoria = 'Autos Sedans' },
    { model = 'glendale2',    label = 'Glendale Custom',    precio = 15200, categoria = 'Autos Sedans' },
    { model = 'primo2',       label = 'Primo Custom',       precio = 12800, categoria = 'Autos Sedans' },

    -- Autos Clasicos
    { model = 'stinger',   label = 'Stinger',               precio = 57000, categoria = 'Autos Clasicos' },
    { model = 'virgo2',    label = 'Virgo Classic Custom',  precio = 19200, categoria = 'Autos Clasicos' },
    { model = 'peyote3',   label = 'Peyote Gasser',         precio = 31200, categoria = 'Autos Clasicos' },
    { model = 'manana',    label = 'Manana',                precio = 11200, categoria = 'Autos Clasicos' },
    { model = 'faction3',  label = 'Faction Rider',         precio = 13600, categoria = 'Autos Clasicos' },

    -- Camionetas 4X4
    { model = 'sandking2', label = 'Sandking XL',  precio = 39000, categoria = 'Camionetas 4X4' },
    { model = 'bodhi2',    label = 'Bodhi',         precio = 16800, categoria = 'Camionetas 4X4' },
    { model = 'kamacho',   label = 'Kamacho',       precio = 45000, categoria = 'Camionetas 4X4' },
    { model = 'everon',    label = 'Everon',        precio = 19200, categoria = 'Camionetas 4X4' },
    { model = 'riata',     label = 'Riata',         precio = 34800, categoria = 'Camionetas 4X4' },
    { model = 'rebel2',    label = 'Rebel',         precio = 18400, categoria = 'Camionetas 4X4' },
    { model = 'dubsta3',   label = 'Dubsta 6x6',    precio = 57000, categoria = 'Camionetas 4X4' },

    -- Motos
    { model = 'lectro',     label = 'Lectro',        precio = 120000, categoria = 'Motos' },
    { model = 'shotaro',    label = 'Shotaro',       precio = 96000, categoria = 'Motos' },
    { model = 'nightblade', label = 'Nightblade',    precio = 18000,  categoria = 'Motos' },
    { model = 'vindicator', label = 'Vindicator',    precio = 10000,  categoria = 'Motos' },
    { model = 'hakuchou',   label = 'Hakuchou Drag', precio = 12000,  categoria = 'Motos' },
    { model = 'deathbike2', label = 'Deathbike',     precio = 33000,  categoria = 'Motos' },
    { model = 'carbonrs',   label = 'Carbon RS',     precio = 16000,  categoria = 'Motos' },
    { model = 'diablous',   label = 'Diablous',      precio = 88000, categoria = 'Motos' },
    { model = 'powersurge', label = 'Powersurge',    precio = 39000,  categoria = 'Motos' },
    { model = 'sanchez2',   label = 'Sanchez',       precio = 4500,  categoria = 'Motos' },
    { model = 'bati2',      label = 'Bati 801RR',    precio = 16800,  categoria = 'Motos' },

    -- Lista traída por el usuario (2026-08-02) -- agregadas al catálogo NUI,
    -- ninguna es decoración física del salón todavía.

    -- Camionetas 4X4 (nuevos)
    { model = 'baller4',       label = 'Baller ST',            precio = 46800, categoria = 'Camionetas 4X4' },
    { model = 'baller8',       label = 'Baller ST-D',          precio = 55200, categoria = 'Camionetas 4X4' },
    { model = 'contender',     label = 'Contender',            precio = 33000, categoria = 'Camionetas 4X4' },
    { model = 'cavalcade3',    label = 'Cavalcade',            precio = 36000, categoria = 'Camionetas 4X4' },
    { model = 'dorado',        label = 'Dorado',               precio = 20000, categoria = 'Camionetas 4X4' },
    { model = 'dubsta2',       label = 'Dubsta (Lujo)',        precio = 18000, categoria = 'Camionetas 4X4' },
    { model = 'dubsta',        label = 'Dubsta',               precio = 16000, categoria = 'Camionetas 4X4' },
    { model = 'everon3',       label = 'Everon (Variante)',    precio = 20000, categoria = 'Camionetas 4X4' },
    { model = 'granger2',      label = 'Granger 3600LX',       precio = 19200, categoria = 'Camionetas 4X4' },
    { model = 'granger',       label = 'Granger',              precio = 16000, categoria = 'Camionetas 4X4' },
    { model = 'iwagen',        label = 'iWagen',               precio = 37200, categoria = 'Camionetas 4X4' },
    { model = 'landstalker2',  label = 'Landstalker XL',       precio = 18000, categoria = 'Camionetas 4X4' },
    { model = 'novak',         label = 'Novak',                precio = 40800, categoria = 'Camionetas 4X4' },
    { model = 'patriot',       label = 'Patriot',              precio = 33000, categoria = 'Camionetas 4X4' },
    { model = 'patriot2',      label = 'Patriot Stretch',      precio = 54000, categoria = 'Camionetas 4X4' },
    { model = 'woodlander',    label = 'Woodlander',           precio = 17600, categoria = 'Camionetas 4X4' },
    { model = 'xls',           label = 'XLS',                  precio = 16800, categoria = 'Camionetas 4X4' },
    { model = 'xls2',          label = 'XLS (Limusina)',       precio = 51000, categoria = 'Camionetas 4X4' },
    { model = 'vivanite',      label = 'Vivanite',             precio = 18400, categoria = 'Camionetas 4X4' },
    { model = 'terminus',      label = 'Terminus',             precio = 17600, categoria = 'Camionetas 4X4' },
    { model = 'bison',         label = 'Bison',                precio = 14000, categoria = 'Camionetas 4X4' },

    -- Autos Sedans (nuevos)
    { model = 'asea',     label = 'Asea',            precio = 3750, categoria = 'Autos Sedans' },
    { model = 'cog552',   label = 'Cognoscenti 55',  precio = 37200, categoria = 'Autos Sedans' },
    { model = 'deity',    label = 'Deity',           precio = 40800, categoria = 'Autos Sedans' },
    { model = 'emperor',  label = 'Emperor',         precio = 4500, categoria = 'Autos Sedans' },
    { model = 'fugitive', label = 'Fugitive',        precio = 8800, categoria = 'Autos Sedans' },
    { model = 'glendale', label = 'Glendale',        precio = 5000, categoria = 'Autos Sedans' },
    { model = 'surge',    label = 'Surge',           precio = 12000, categoria = 'Autos Sedans' },
    { model = 'oracle2',  label = 'Oracle XS',       precio = 12800, categoria = 'Autos Sedans' },

    -- Autos Clasicos (nuevos)
    { model = 'buccaneer',      label = 'Buccaneer',                 precio = 12800, categoria = 'Autos Clasicos' },
    { model = 'broadway',       label = 'Broadway',                  precio = 12000, categoria = 'Autos Clasicos' },
    { model = 'buffalo5',       label = 'Buffalo STX',               precio = 16800, categoria = 'Autos Clasicos' },
    { model = 'buccaneer2',     label = 'Buccaneer Custom',          precio = 15200, categoria = 'Autos Clasicos' },
    { model = 'coquette3',      label = 'Coquette Classic',          precio = 18000, categoria = 'Autos Clasicos' },
    { model = 'deviant',        label = 'Deviant',                   precio = 14400, categoria = 'Autos Clasicos' },
    { model = 'dominator',      label = 'Dominator',                 precio = 13600, categoria = 'Autos Clasicos' },
    { model = 'dominator8',     label = 'Dominator ASP',             precio = 33000, categoria = 'Autos Clasicos' },
    { model = 'dukes',          label = 'Dukes',                     precio = 11200, categoria = 'Autos Clasicos' },
    { model = 'dukes3',         label = "Dukes O'Death",             precio = 18400, categoria = 'Autos Clasicos' },
    { model = 'gauntlet',       label = 'Gauntlet',                  precio = 12000, categoria = 'Autos Clasicos' },
    { model = 'hermes',         label = 'Hermes',                    precio = 15200, categoria = 'Autos Clasicos' },
    { model = 'hotknife',       label = 'Hotknife',                  precio = 14000, categoria = 'Autos Clasicos' },
    { model = 'impaler',        label = 'Impaler',                   precio = 12800, categoria = 'Autos Clasicos' },
    { model = 'impaler2',       label = 'Impaler SZ',                precio = 13600, categoria = 'Autos Clasicos' },
    { model = 'sabregt',        label = 'Sabre Turbo',               precio = 13200, categoria = 'Autos Clasicos' },
    { model = 'slamvan',        label = 'Slamvan',                   precio = 12000, categoria = 'Autos Clasicos' },
    { model = 'btype',          label = 'B-Type',                    precio = 16000, categoria = 'Autos Clasicos' },
    { model = 'btype3',         label = 'Roosevelt Valor',           precio = 34800, categoria = 'Autos Clasicos' },
    { model = 'michelli',       label = 'Michelli GT',               precio = 14400, categoria = 'Autos Clasicos' },
    { model = 'rapidgt3',       label = 'Rapid GT Classic',          precio = 16800, categoria = 'Autos Clasicos' },

    -- Autos Deportivos (nuevos)
    { model = 'buffalo',     label = 'Buffalo',                    precio = 14000, categoria = 'Autos Deportivos' },
    { model = 'comet3',      label = 'Comet Retro Custom',         precio = 33000, categoria = 'Autos Deportivos' },
    { model = 'comet2',      label = 'Comet Retro Custom SR',      precio = 20000, categoria = 'Autos Deportivos' },
    { model = 'drifttampa',  label = 'Drift Tampa',                precio = 39000, categoria = 'Autos Deportivos' },
    { model = 'flashgt',     label = 'Flash GT',                   precio = 34800, categoria = 'Autos Deportivos' },
    { model = 'gauntlet5',   label = 'Gauntlet Classic Custom',    precio = 37200, categoria = 'Autos Deportivos' },
    { model = 'italirsx',    label = 'Itali RSX',                  precio = 43200, categoria = 'Autos Deportivos' },
    { model = 'seven70',     label = 'Seven-70',                   precio = 40800, categoria = 'Autos Deportivos' },
    { model = 'sentinel3',   label = 'Sentinel Classic',           precio = 18000, categoria = 'Autos Deportivos' },
    { model = 'tenf2',       label = '10F Widebody',               precio = 46800, categoria = 'Autos Deportivos' },

    -- Super Deportivos (categoría nueva)
    { model = 'adder',      label = 'Adder',              precio = 250000, categoria = 'Super Deportivos' },
    { model = 'autarch',    label = 'Autarch',            precio = 280000, categoria = 'Super Deportivos' },
    { model = 'deveste',    label = 'Deveste Eight',      precio = 300000, categoria = 'Super Deportivos' },
    { model = 'emerus',     label = 'Emerus',             precio = 260000, categoria = 'Super Deportivos' },
    { model = 'entity3',    label = 'Entity XXR',         precio = 230000, categoria = 'Super Deportivos' },
    { model = 'fmj',        label = 'FMJ',                precio = 240000, categoria = 'Super Deportivos' },
    { model = 'italigtb2',  label = 'Itali GTB Custom',   precio = 235000, categoria = 'Super Deportivos' },
    { model = 'lm87',       label = 'LM87',               precio = 245000, categoria = 'Super Deportivos' },
    { model = 'nero',       label = 'Nero',               precio = 240000, categoria = 'Super Deportivos' },
    { model = 'nero2',      label = 'Nero Custom',        precio = 260000, categoria = 'Super Deportivos' },
    { model = 'pfister811', label = '811',                precio = 250000, categoria = 'Super Deportivos' },
    { model = 's80',        label = 'S80RR',              precio = 255000, categoria = 'Super Deportivos' },
    { model = 'tempesta',   label = 'Tempesta',           precio = 200000, categoria = 'Super Deportivos' },
    { model = 'tezeract',   label = 'Tezeract',           precio = 320000, categoria = 'Super Deportivos' },
    { model = 'turismo3',   label = 'Turismo Classic',    precio = 190000, categoria = 'Super Deportivos' },
    { model = 'tyrus',      label = 'Tyrus',              precio = 270000, categoria = 'Super Deportivos' },
    { model = 'virtue',     label = 'Virtue',             precio = 235000, categoria = 'Super Deportivos' },

    -- Motos (nuevos)
    { model = 'akuma',     label = 'Akuma',           precio = 4500, categoria = 'Motos' },
    { model = 'bagger',    label = 'Bagger',          precio = 5000, categoria = 'Motos' },
    { model = 'bati',      label = 'Bati 801',        precio = 10000, categoria = 'Motos' },
    { model = 'bf400',     label = 'BF400',           precio = 3750, categoria = 'Motos' },
    { model = 'diablous2', label = 'Diablous Custom', precio = 18000, categoria = 'Motos' },
    { model = 'double',    label = 'Double-T',        precio = 12000, categoria = 'Motos' },
    { model = 'enduro',    label = 'Enduro',          precio = 3000, categoria = 'Motos' },
    { model = 'faggio3',   label = 'Faggio Sport',    precio = 2000,  categoria = 'Motos' },
    { model = 'manchez',   label = 'Manchez',         precio = 4000, categoria = 'Motos' },
    { model = 'manchez2',  label = 'Manchez Scout',   precio = 5000, categoria = 'Motos' },
    { model = 'nemesis',   label = 'Nemesis',         precio = 8800, categoria = 'Motos' },
    { model = 'ruffian',   label = 'Ruffian',         precio = 3500, categoria = 'Motos' },
    { model = 'shinobi',   label = 'Shinobi',         precio = 39000, categoria = 'Motos' },
    { model = 'sovereign', label = 'Sovereign',       precio = 9600, categoria = 'Motos' },
    { model = 'stryder',   label = 'Stryder',         precio = 14000, categoria = 'Motos' },
    { model = 'vader',     label = 'Vader',           precio = 5000, categoria = 'Motos' },
    { model = 'zombieb',   label = 'Zombie Bobber',   precio = 10400, categoria = 'Motos' },
    { model = 'wolfsbane', label = 'Wolfsbane',       precio = 12800, categoria = 'Motos' },
    { model = 'verus',     label = 'Verus',           precio = 11200, categoria = 'Motos' },

    -- Off Road (categoría nueva)
    { model = 'blazer2',     label = 'Blazer Aqua',      precio = 5000, categoria = 'Off Road' },
    { model = 'bifta',       label = 'BF Bifta',         precio = 8800, categoria = 'Off Road' },
    { model = 'caracara2',   label = 'Caracara 4x4',     precio = 36000, categoria = 'Off Road' },
    { model = 'hellion',     label = 'Hellion',          precio = 16000, categoria = 'Off Road' },
    { model = 'monstrociti', label = 'MonstroCiti',      precio = 250000, categoria = 'Off Road' },
    { model = 'outlaw',      label = 'Outlaw',           precio = 15200, categoria = 'Off Road' },
    { model = 'rancherxl',   label = 'Rancher XL',       precio = 14000, categoria = 'Off Road' },

    -- Super 4x4 (categoría nueva)
    { model = 'sandking', label = 'Sandking SWB', precio = 12800, categoria = 'Super 4x4' },
}

-- Catálogo propio de la playa (2026-08-06) -- empezó vacío el mismo día
-- (ver Config.Puntos más abajo) y el usuario pidió sumarle estos autos
-- ADDON. 'twingo'/'renault4l' son modelos custom instalados en
-- resources/[vehicles]/lrp_autos (data/<modelo> + stream/<modelo>), NO
-- vienen en Config.Vehiculos (esa lista son todos modelos nativos de GTA
-- Online). Sin foto propia en html/img -- caen al ícono genérico (fallback
-- automático, ver imgVehiculo en html/index.html).
Config.VehiculosPlaya = {
    { model = 'twingo',     label = 'Renault Twingo', precio = 4500, categoria = 'Coupe' },
    { model = 'renault4l',  label = 'Renault 4L',     precio = 2500, categoria = 'Coupe' },
    -- Toyota FJ40 Land Cruiser 1978 (mod addon, instalado 2026-08-06) -- a
    -- pedido del usuario, SIN categoría propia (categoria = '') para que no
    -- aparezcan en ninguna pestaña de categoría, solo en "Todas" (ver el
    -- fix en html/index.html: renderCategorias() filtra las categorías
    -- vacías/falsy al armar las pestañas, si no quedaba una pestaña fantasma).
    { model = 'fj40',  label = 'Toyota FJ40 Land Cruiser (Soft Top)', precio = 3750, categoria = '' },
    { model = 'fj40b', label = 'Toyota FJ40 Land Cruiser (Hardtop)',  precio = 3750, categoria = '' },
    -- Mesa (2026-08-06) -- este NO es un modelo addon nuevo, es un REEMPLAZO
    -- visual del Mesa vanilla (mismo modelName 'mesa' que ya existe en el
    -- juego base) -- versión full-2013 del mod, instalada en
    -- lrp_autos/stream/mesa/ (mesa.yft/mesa.ytd/mesa_hi.yft, mismo nombre
    -- que los archivos originales del juego, sin vehicles.meta propio
    -- porque el vanilla ya lo tiene). Efecto: CUALQUIER Mesa que aparezca
    -- en el server (NPCs, otros scripts) se ve con este modelo nuevo, no
    -- solo el que se compre acá.
    { model = 'mesa', label = 'Care Vaca', precio = 16000, categoria = '' },
    -- Land Rover Defender (modelo addon nuevo 'landrb', instalado 2026-08-06)
    -- -- extraído con OpenIV de vehicles.rpf (el pack venía con dlc.rpf/
    -- vehicles.rpf/landrb_mods.rpf empaquetados, no sueltos como el FJ40).
    -- Usa layout/coverbounds/driveby 100% vanilla (LAYOUT_RANGER,
    -- CAVALCADE_COVER_OFFSET_INFO, RANGER_* -- todos nombres nativos del
    -- juego), por eso NO hace falta el vehiclelayouts.meta que traía el
    -- pack (solo tenía entradas sin usar). SÍ hace falta carcols.meta (kit
    -- de tuning '9963_landrb_modkit', referenciado desde carvariations.meta).
    { model = 'landrb', label = 'Land Rover Defender', precio = 18000, categoria = '' },
    -- Kia Picanto GT (modelo addon nuevo 'picantogt', instalado 2026-08-06)
    -- -- mismo patrón que landrb (extraído con OpenIV de vehicles.rpf).
    -- El carvariations.meta del pack traía además una entrada suelta para
    -- el modelName 'Sanchez' (moto vanilla) con muchos menos colores que
    -- los reales -- se sacó al copiar, para no pisarle los colores al
    -- Sanchez del server. Sin carcols.meta -- usa el kit por defecto
    -- ('0_default_modkit'), no uno propio.
    { model = 'picantogt', label = 'Kia Picanto GT', precio = 3000, categoria = '' },
    -- Chevrolet Aveo (modelo addon nuevo 'av11', instalado 2026-08-06) --
    -- venía con .yft/.ytd sueltos (sin necesitar OpenIV), .meta limpios sin
    -- entradas mezcladas de otros modelos.
    { model = 'av11', label = 'Chevrolet Aveo', precio = 3500, categoria = '' },
    -- PHTracer (moto touring, modelo addon nuevo 'phtracer', instalada
    -- 2026-08-07) -- traía un kit propio con 2 parabrisas intercambiables
    -- (WindScreenTouring/WindScreenTouringplus, copiados junto al modelo
    -- principal en lrp_autos/stream/phtracer/).
    { model = 'phtracer', label = 'PH Tracer', precio = 40000, categoria = '' },
    -- YZ65 2026 (moto de motocross, modelo addon nuevo 'yz652026',
    -- instalada 2026-08-07) -- trae motor 2 tiempos con sonido custom
    -- propio (ver data_file de audio en lrp_autos/fxmanifest.lua). El
    -- pack referenciaba un kit de tuning ('56425_yz652026_modkit') que no
    -- venía definido en ningún lado (sin carcols.meta) -- se corrigió el
    -- carvariations.meta para usar el kit por defecto en vez de una
    -- referencia rota.
    { model = 'yz652026', label = 'YZ65 2026', precio = 25000, categoria = '' },

    -- ─────────────────────────────────────────────────────────────
    -- Tanda grande de addons (2026-08-07) -- 68 modelos de dl_cars/nb_cars
    -- que YA estaban instalados en el VPS (packs completos, nunca antes
    -- catalogados acá). Precio fijo por categoría a pedido del usuario
    -- (ajustable después modelo por modelo si algo queda caro/barato).
    -- Cada modelName fue verificado contra el vehicles.meta real de su
    -- carpeta (no siempre coincide con el nombre de carpeta -- ej. la
    -- carpeta 'g632019' tiene modelName real 'W463AS').
    -- ─────────────────────────────────────────────────────────────

    -- Motos
    { model = 'zx6r',           label = 'Kawasaki Ninja ZX-6R',      precio = 22000, categoria = 'Motos' },
    { model = 'zx10r',          label = 'Kawasaki Ninja ZX-10R',     precio = 22000, categoria = 'Motos' },
    { model = 'z8r',            label = 'Kawasaki Z8R',              precio = 22000, categoria = 'Motos' },
    { model = 'yzfr7',          label = 'Yamaha YZF-R7',             precio = 22000, categoria = 'Motos' },
    { model = 'yzfr6',          label = 'Yamaha YZF-R6',             precio = 22000, categoria = 'Motos' },
    { model = 'rd',             label = 'Yamaha RD',                 precio = 22000, categoria = 'Motos' },
    { model = 'ninjah2',        label = 'Kawasaki Ninja H2',         precio = 22000, categoria = 'Motos' },
    { model = 'lpchopper2',     label = 'Chopper Custom',            precio = 22000, categoria = 'Motos' },
    { model = 'km1000rr',       label = 'Kawasaki 1000RR',           precio = 22000, categoria = 'Motos' },
    { model = 'kawagala',       label = 'Kawasaki Galaxy Custom',    precio = 22000, categoria = 'Motos' },
    { model = 'GODzBMWS1000RR', label = 'BMW S1000RR',               precio = 22000, categoria = 'Motos' },
    { model = 'claw',           label = 'Claw Custom',               precio = 22000, categoria = 'Motos' },
    { model = 'cb650r',         label = 'Honda CB650R',              precio = 22000, categoria = 'Motos' },

    -- Automóviles
    { model = 'M4CC',            label = 'BMW M4 Competition',        precio = 48000, categoria = 'Automóviles' },
    { model = 'm4lb2',           label = 'BMW M4 LB Widebody',        precio = 48000, categoria = 'Automóviles' },
    { model = 'm4speedhunter',   label = 'BMW M4 Speedhunter',        precio = 48000, categoria = 'Automóviles' },
    { model = 'merse63',         label = 'Mercedes-AMG E63',          precio = 48000, categoria = 'Automóviles' },
    { model = '18rs7',           label = 'Audi RS7 2018',             precio = 48000, categoria = 'Automóviles' },
    { model = '2019m5',          label = 'BMW M5 2019',               precio = 48000, categoria = 'Automóviles' },
    { model = '2020CLA45s',      label = 'Mercedes-AMG CLA45 S 2020', precio = 48000, categoria = 'Automóviles' },
    { model = '22m5',            label = 'BMW M5 2022',               precio = 48000, categoria = 'Automóviles' },
    { model = '2f2fgtr34',       label = 'Nissan Skyline GT-R R34',   precio = 48000, categoria = 'Automóviles' },
    { model = '488',             label = 'Ferrari 488',               precio = 48000, categoria = 'Automóviles' },
    { model = '812mnsry',        label = 'Ferrari 812 Monza SP',      precio = 48000, categoria = 'Automóviles' },
    { model = 'modelx',          label = 'Tesla Model X',             precio = 48000, categoria = 'Automóviles' },
    { model = 'xc90',            label = 'Volvo XC90',                precio = 48000, categoria = 'Automóviles' },
    { model = 'suv_triaden',     label = 'SUV Triaden',               precio = 48000, categoria = 'Automóviles' },
    { model = 'rmodr50',         label = 'BMW M5 Widebody',           precio = 48000, categoria = 'Automóviles' },
    { model = 'rmodg65',         label = 'Mercedes-Maybach G65',      precio = 48000, categoria = 'Automóviles' },
    { model = 'oycdefender',     label = 'Land Rover Defender OYC',   precio = 48000, categoria = 'Automóviles' },
    { model = 'mlnovitec',       label = 'Mercedes-Maybach Novitec',  precio = 48000, categoria = 'Automóviles' },
    { model = 'mlbrabus',        label = 'Mercedes-Maybach Brabus',   precio = 48000, categoria = 'Automóviles' },
    { model = 'manhartx7',       label = 'BMW X7 Manhart',            precio = 48000, categoria = 'Automóviles' },
    { model = 'keyrus',          label = 'Cupra Keyrus',              precio = 48000, categoria = 'Automóviles' },
    { model = 'jagoffroad',      label = 'Jaguar Off-Road',           precio = 48000, categoria = 'Automóviles' },
    { model = '2ncsx7',          label = 'BMW X7 (2da Gen)',          precio = 48000, categoria = 'Automóviles' },
    { model = 'bmwg07',          label = 'BMW X7 G07',                precio = 48000, categoria = 'Automóviles' },
    { model = 'DLCyber',         label = 'Cybertruck',                precio = 48000, categoria = 'Automóviles' },
    { model = 'AAQ4',            label = 'Audi Q4',                   precio = 48000, categoria = 'Automóviles' },
    { model = 'rmode63s',        label = 'Mercedes-AMG E63 S',        precio = 48000, categoria = 'Automóviles' },
    { model = 'golf75r',         label = 'Volkswagen Golf 7 R',       precio = 48000, categoria = 'Automóviles' },
    { model = 'gtrh',            label = 'Nissan GT-R Híbrido',       precio = 48000, categoria = 'Automóviles' },
    { model = 'hyundaiveloster', label = 'Hyundai Veloster',          precio = 48000, categoria = 'Automóviles' },
    { model = 'gcma4sedan2021',  label = 'Cadillac CT4 2021',         precio = 48000, categoria = 'Automóviles' },
    { model = 'm5cs22',          label = 'BMW M5 CS 2022',            precio = 48000, categoria = 'Automóviles' },
    { model = 'kgjoker',         label = 'Dodge Joker Custom',        precio = 48000, categoria = 'Automóviles' },
    { model = 'amggtbs',         label = 'Mercedes-AMG GT Black Series', precio = 48000, categoria = 'Automóviles' },

    -- Camionetas
    { model = '18Velar',           label = 'Range Rover Velar 2018',        precio = 58000, categoria = 'Camionetas' },
    { model = '19gv80',            label = 'Genesis GV80 2019',             precio = 58000, categoria = 'Camionetas' },
    { model = '20xb7',             label = 'BMW X7 2020',                   precio = 58000, categoria = 'Camionetas' },
    { model = '21rsq8',            label = 'Audi RS Q8 2021',               precio = 58000, categoria = 'Camionetas' },
    { model = 'autobio',           label = 'Range Rover Autobiography',     precio = 58000, categoria = 'Camionetas' },
    { model = 'b63s',              label = 'Mercedes-Benz B63S',            precio = 58000, categoria = 'Camionetas' },
    { model = 'gta5rp_veh_gle1',   label = 'Mercedes-Benz GLE',             precio = 58000, categoria = 'Camionetas' },
    { model = 'h2m',               label = 'Hummer H2',                     precio = 58000, categoria = 'Camionetas' },
    { model = 'rr21shelbystreet',  label = 'Range Rover Shelby Street 2021',precio = 58000, categoria = 'Camionetas' },
    { model = '6x6',               label = 'Mercedes-AMG G63 6x6',          precio = 58000, categoria = 'Camionetas' },
    -- 3 variantes de G63 (el usuario pidió las 3, no existía un modelo
    -- llamado exactamente 'g63' -- '22g63' viene de la carpeta [Police] del
    -- pack, replica con librea/insignias de policía, dejado transparente en
    -- la etiqueta a propósito.
    { model = '22g63',             label = 'Mercedes-AMG G63 (réplica policial)', precio = 58000, categoria = 'Camionetas' },
    { model = 'W463AS',            label = 'Mercedes-AMG G63 2019',         precio = 58000, categoria = 'Camionetas' },
    { model = 'G63Sam',            label = 'Mercedes-AMG G63 Custom',       precio = 58000, categoria = 'Camionetas' },

    -- Deportivos
    { model = 'contgt2011',   label = 'Bentley Continental GT 2011', precio = 75000, categoria = 'Deportivos' },
    { model = 'rmodr8alpil',  label = 'Audi R8 Alpil',               precio = 75000, categoria = 'Deportivos' },
    { model = 'lbwk35',       label = 'Nissan 350Z Liberty Walk',    precio = 75000, categoria = 'Deportivos' },
    { model = 'nismo20',      label = 'Nissan GT-R Nismo 2020',      precio = 75000, categoria = 'Deportivos' },
    { model = 'taycan',       label = 'Porsche Taycan',              precio = 75000, categoria = 'Deportivos' },
    { model = 'cls19',        label = 'Mercedes-Benz CLS 2019',      precio = 75000, categoria = 'Deportivos' },
    { model = 'c63hr',        label = 'Mercedes-AMG C63 HR',         precio = 75000, categoria = 'Deportivos' },
    { model = 'c63scpd',      label = 'Mercedes-AMG C63 S CPD',      precio = 75000, categoria = 'Deportivos' },
}

-- Lista de concesionarios -- cada uno tiene su propio punto de exhibición/
-- compra, su propio punto de entrega (donde aparece el auto manejable
-- apenas se confirma la compra) y su propio catálogo (campo 'vehiculos').
-- Para agregar otro, sumar una fila con las coords reales confirmadas con
-- /coords -- no hace falta tocar nada más de este recurso. blipColor:
-- sprite 523 (radar_sports_car) en todos, color distinto para
-- diferenciarlos en el mapa.
Config.Puntos = {
    {
        -- Concesionario de la playa (original, 2026-07-23) -- coords
        -- confirmadas con /coords parado en el blip real (las de
        -- energy_dealershipauto/cars.lua no coincidían, quedaban ~20m).
        -- VACIADO a pedido del usuario 2026-08-06: el catálogo completo se
        -- pasó por entero al 2do concesionario (Benny's) -- este punto
        -- sigue siendo funcional (blip, [E], abre el catálogo NUI) pero
        -- sin ningún auto para vender, hasta que se decida qué stock nuevo
        -- va acá.
        -- heading = 0.0: reproduce EXACTO el offset viejo (world-space fijo
        -- vector3(0,4,0)) que ya estaba probado y confirmado acá.
        punto       = vector3(-2233.03, -386.03, 13.55),
        heading     = 0.0,
        puntoSalida = vector4(-2169.68, -377.41, 13.15, 327.10),
        blipColor   = 5,
        vehiculos   = Config.VehiculosPlaya,
    },
    {
        -- Segundo concesionario (MLO gabz_bennys). Punto de interacción
        -- re-confirmado con /coords por el usuario 2026-08-06 (2da vuelta --
        -- el valor anterior, -46.22/-1078.30, no quedaba dentro de la zona
        -- pisable real). Se queda con TODO el catálogo completo (142 autos)
        -- que antes vendía la playa. 'heading' = la del jugador parado ahí
        -- (dato de /coords) -- usada para orientar el auto/cámara de
        -- exhibición relativos a hacia dónde miraba, no a los ejes del
        -- mundo (ver OFFSET_AUTO/OFFSET_CAM en client/main.lua).
        punto       = vector3(-43.23, -1093.35, 26.42),
        heading     = 152.27,
        -- puntoSalida re-confirmada 2026-08-06 (2da vuelta) -- la 1ra
        -- (-41.80/-1098.16) quedaba ADENTRO del edificio, el usuario
        -- reportó que el auto comprado aparecía adentro en vez de afuera.
        puntoSalida = vector4(-47.60, -1078.19, 26.75, 75.12),
        blipColor   = 82,
        vehiculos   = Config.Vehiculos,
    },
}
