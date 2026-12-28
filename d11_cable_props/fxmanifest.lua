fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'd11_cable_props'
author 'D11'
description 'Cabo de aco e gancho do D11 (d11_cable_seg, d11_cable_seg_ns, d11_cable_hook): so os modelos, sem codigo. O d11_guincho usa como visual da corda do whip_rope'
version '1.0.0'

-- ATENCAO: os mesmos tres modelos ja sao transmitidos pelo d11_atm_cable. NAO ligue os dois no mesmo servidor:
-- dois resources com arquetipo de mesmo nome brigam. No servidor do Distrito 11 quem manda e o d11_atm_cable, e este
-- resource FICA DESLIGADO (existe para o pacote publico do guincho, onde o d11_atm_cable nao vai).
-- Os modelos sao nossos; fontes e build em WHIP_LEGACY/_stage/atm-cable (docs/ESTUDO-ROUBO-ATM-CABO.md).
files { 'stream_enhanced/d11_cable_props.ytyp' }
data_file 'DLC_ITYP_REQUEST' 'stream_enhanced/d11_cable_props.ytyp'
