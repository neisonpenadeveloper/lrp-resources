fx_version 'cerulean'
games {'gta5'}

files {
	'data/**/*.meta',
	-- Modelos/texturas (.yft/.ytd) -- SIN esto el cliente nunca los
	-- descarga: el juego "conoce" el vehículo por el vehicles.meta (los
	-- data_file de abajo), pero RequestModel/HasModelLoaded nunca termina
	-- porque el archivo real jamás llega al cliente (bug encontrado
	-- 2026-08-06: twingo/renault4l/fj40/fj40b se listaban bien en el
	-- catálogo de lrp_dealership pero ningún auto giraba en la vista 3D).
	'stream/**/*.yft',
	'stream/**/*.ytd',
	-- Audio custom por vehículo (2026-08-07, primer caso: yz652026) --
	-- bancos de sonido de motor propios, no el genérico del juego.
	'data/**/*.rel',
	'data/**/*.awc',
}

data_file 'HANDLING_FILE'			 'data/**/handling.meta'
data_file 'VEHICLE_METADATA_FILE'	 'data/**/vehicles.meta'
data_file 'CARCOLS_FILE'			 'data/**/carcols.meta'
data_file 'VEHICLE_VARIATION_FILE'	 'data/**/carvariations.meta'

-- Audio custom -- a diferencia de los data_file de arriba, ESTOS no
-- soportan comodín (**) -- cada banco de sonido custom que se agregue en
-- el futuro necesita sus propias 4 líneas acá, apuntando al nombre base
-- SIN el sufijo de versión real del archivo (ej. 'amp.dat', no
-- 'amp.dat10.rel' -- FXServer resuelve solo el .rel versionado que haya
-- en el disco). yz652026 (2026-08-07): motor 2 tiempos custom.
data_file 'AUDIO_SYNTHDATA' 'data/yz652026/audioconfig/2strkbeng_amp.dat'
data_file 'AUDIO_GAMEDATA'  'data/yz652026/audioconfig/2strkbeng_game.dat'
data_file 'AUDIO_SOUNDDATA' 'data/yz652026/audioconfig/2strkbeng_sounds.dat'
data_file 'AUDIO_WAVEPACK'  'data/yz652026/sfx/dlc_2strkbeng'

dependency '/assetpacks'
