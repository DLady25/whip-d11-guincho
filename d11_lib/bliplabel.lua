-- D11 bliplabel (MIT): o nome de cada blip deste resource vai para a legenda do pause do WHIP.
-- O GTA nao devolve o nome de um blip, entao o whip_core so conhece os que um resource registra com
-- exports.whip_core:SetBlipLabel(blip, nome) (WHIPFX/whip_core#64). Este arquivo faz isso sozinho: guarda o texto
-- passado a BeginTextCommandSetBlipName / AddTextComponent* / AddTextEntry e, no EndTextCommandSetBlipName,
-- registra o nome. RemoveBlip tira o registro. Sem whip_core (ou sem o export) nao faz nada.
--
-- Uso: primeira linha de client_scripts no fxmanifest do resource:
--     client_script '@d11_lib/bliplabel.lua'
-- (d11_lib com ensure antes do resource).

if rawget(_G, 'D11_BLIPLABEL') then return end
D11_BLIPLABEL = true

local entries = {}     -- AddTextEntry: chave -> texto (blips com nome por entrada, ex.: d11_garages)
local pending = nil    -- o nome sendo montado: { key = 'STRING', parts = { ... } }

local function register(blip, label)
    if type(blip) ~= 'number' or blip == 0 or type(label) ~= 'string' or label == '' then return end
    if GetResourceState('whip_core') ~= 'started' then return end
    pcall(function() exports.whip_core:SetBlipLabel(blip, label) end)
end

local AddTextEntry_ = AddTextEntry
AddTextEntry = function(key, text, ...)
    if type(key) == 'string' then entries[key] = text end
    return AddTextEntry_(key, text, ...)
end

local Begin_ = BeginTextCommandSetBlipName
BeginTextCommandSetBlipName = function(key, ...)
    pending = { key = key, parts = {} }
    return Begin_(key, ...)
end

local function wrapComponent(name)
    local native = _G[name]
    if type(native) ~= 'function' then return end
    _G[name] = function(text, ...)
        if pending and type(text) == 'string' then pending.parts[#pending.parts + 1] = text end
        return native(text, ...)
    end
end
wrapComponent('AddTextComponentSubstringPlayerName')
wrapComponent('AddTextComponentString')
wrapComponent('AddTextComponentSubstringKeyboardDisplay')

local End_ = EndTextCommandSetBlipName
EndTextCommandSetBlipName = function(blip, ...)
    local p = pending
    pending = nil
    local r = End_(blip, ...)
    if p then
        local label = table.concat(p.parts)
        if label == '' and type(p.key) == 'string' and p.key ~= 'STRING' then
            label = entries[p.key] or GetLabelText(p.key)
            if label == 'NULL' then label = nil end
        end
        register(blip, label)
    end
    return r
end

local RemoveBlip_ = RemoveBlip
RemoveBlip = function(blip, ...)
    if type(blip) == 'number' and blip ~= 0 and GetResourceState('whip_core') == 'started' then
        pcall(function() exports.whip_core:SetBlipLabel(blip, nil) end)
    end
    return RemoveBlip_(blip, ...)
end
