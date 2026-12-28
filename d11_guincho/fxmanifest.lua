fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'd11_guincho'
author 'D11'
description 'Flatbed tow truck for WHIP: a whip_rope cable that reels in and pulls the car up the ramp, an in-game creator (/towcreator), the tow operator job with calls, an impound lot and police removals. English and Brazilian Portuguese (setr d11_guincho_locale en|pt).'
version '1.1.0'

-- Fase G1 do guincho (docs/PLANO-TRABALHOS-LEGAIS-WHIP.md, secao 4). Port do d12-towtruck da VPS
-- (fix/tow-control-20261020 7cd5dbac7): perfis calibrados e a puxada pelos pontos da rampa; o cabo e uma corda do
-- whip_rope (a mesma para todos) e os alvos do ox_target viram prompts do WHIP.
dependencies { 'whip_core', 'whip_rope', 'd11_lib' }

shared_scripts {
    '@whip_core/lib/satellite.lua',
    'shared/locale.lua',          -- idioma: setr d11_guincho_locale en|pt (language of every text below)
    'locales/en.lua',             -- English (default)
    'locales/pt.lua',             -- portugues do Brasil
    'shared/profile.lua',
    'shared/initial-profiles.lua',
    'shared/job_config.lua',       -- padrao publico (GTA base + WHIP oficial)
    'shared/job_config_d11.lua',   -- so com setr d11_guincho_preset d11
    'shared/bay.lua',
}

server_scripts { 'server/winch.lua', 'server/job.lua' }
client_script '@d11_lib/bliplabel.lua'   -- D11: nome do blip na legenda do pause (SetBlipLabel)
client_scripts { 'client/frame.lua', 'client/ramp.lua', 'client/winch.lua', 'client/job.lua', 'client/app.lua', 'client/creator.lua' }

-- Tela de aluguel da VPS, com as fotos dos guinchos (Evolent Studio).
ui_page 'ui/index.html'
files { 'ui/index.html', 'ui/style.css', 'ui/rental.js', 'ui/lookup.js', 'ui/lookup.css', 'ui/dispatch.js', 'ui/creator.js', 'ui/creator.css', 'ui/*.woff2', 'ui/vehicles/*.webp',
    -- App Guincho do celular: um app (app.js) com um hospedeiro por celular: qs-smartphone por iframe (index.html,
    -- iframe.js, qs.css) e whip_phone como módulo (whip.js).
    'ui/app/index.html', 'ui/app/app.js', 'ui/app/iframe.js', 'ui/app/whip.js', 'ui/app/style.css', 'ui/app/qs.css', 'ui/app/icon.svg', 'ui/app/*.woff2' }

whip_requires '1.0'
