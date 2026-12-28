fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'd11_lib'
description 'D11: helpers comuns dos satelites, incluidos via @d11_lib/... Precisa de ensure antes dos consumidores (o cliente baixa o arquivo deste resource).'
version '1.0.0'

-- So serve os arquivos; quem usa inclui com client_script '@d11_lib/anchor.lua' (ou glyph.lua, bliplabel.lua).
files { 'anchor.lua', 'glyph.lua', 'bliplabel.lua' }
