-- d11_flatbed (servidor): guarda no state bag 'd11bed' para onde a prancha deve ir (0 recolhida, 1 toda aberta).
-- So aceita de quem esta no banco do motorista, de quem esta a pe ao lado do caminhao parado (painel lateral do
-- d11_guincho), ou de quem deu o ultimo comando e acabou de descer (para a prancha parar quando ele sai segurando a
-- tecla).
local TRUCK = `d11_flatbed`
local KEY = 'd11bed'
local KEY_LOW = 'd11bedLow'   -- { x, y, z } do caminhao quando quem comandou disse que a ponta encostou no chao
local last = {}   -- [netId] = jogador do ultimo comando aceito

local function entity(netId)
    if type(netId) ~= 'number' then return 0 end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if veh == 0 or not DoesEntityExist(veh) or GetEntityModel(veh) ~= TRUCK then return 0 end
    return veh
end

RegisterNetEvent('d11_flatbed:bed', function(netId, value, onGround)
    local src = source
    if type(value) ~= 'number' or value ~= value then return end
    local veh = entity(netId)
    if veh == 0 then return end
    local ped = GetPlayerPed(src)
    local driver = GetPedInVehicleSeat(veh, -1) == ped
    local dist = #(GetEntityCoords(ped) - GetEntityCoords(veh))
    local near = last[netId] == src and dist < 12.0
    local beside = dist < 7.0 and GetVehiclePedIsIn(ped, false) == 0 and #GetEntityVelocity(veh) < 1.0
    if not driver and not near and not beside then return end
    last[netId] = src
    local state = Entity(veh).state
    state:set(KEY, math.max(0.0, math.min(1.0, value)) + 0.0, true)
    local at = onGround == true and GetEntityCoords(veh) or nil
    state:set(KEY_LOW, at and { x = at.x, y = at.y, z = at.z } or nil, true)
end)

AddEventHandler('entityRemoved', function(ent)
    if GetEntityType(ent) == 2 and GetEntityModel(ent) == TRUCK then last[NetworkGetNetworkIdFromEntity(ent)] = nil end
end)

AddEventHandler('playerDropped', function()
    local src = source
    for netId, who in pairs(last) do if who == src then last[netId] = nil end end
end)

--- Para outros scripts do servidor: manda a prancha de um caminhao para 'value' (0 a 1).
exports('set', function(veh, value)
    if type(value) ~= 'number' or not DoesEntityExist(veh) or GetEntityModel(veh) ~= TRUCK then return false end
    Entity(veh).state:set(KEY, math.max(0.0, math.min(1.0, value)) + 0.0, true)
    Entity(veh).state:set(KEY_LOW, nil, true)
    return true
end)
