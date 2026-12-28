fx_version 'cerulean'
game 'gta5enhanced'
lua54 'yes'

name 'd11_flatbed'
author 'Distrito 11'
description 'Flatbed com prancha movel: add-on do guincho do Distrito 11'
version '1.1.0'

-- Os arquivos do modelo sao gen9 (FiveM Enhanced), entao ficam em stream_enhanced/.
data_file 'VEHICLE_METADATA_FILE' 'data/vehicles.meta'
data_file 'VEHICLE_VARIATION_FILE' 'data/carvariations.meta'
data_file 'DLC_ITYP_REQUEST' 'stream_enhanced/d11_flatbed_props.ytyp'

files {
    'data/vehicles.meta',
    'data/carvariations.meta',
    'stream_enhanced/d11_flatbed_props.ytyp',
}

client_scripts { 'nome.lua', 'client/caminho.lua', 'client/bed.lua' }
server_script 'server/bed.lua'
