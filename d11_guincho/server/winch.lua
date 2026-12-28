-- d11_guincho (servidor): sessoes do guincho de cabo e o cabo como corda do whip_rope (G1 do guincho).
-- Port do d12-towtruck/server.lua (VPS, 7cd5dbac7): uma operacao por operador; guincho e carga reservados com
-- exclusividade; o cliente do operador move a carga pelos pontos calibrados (velocidade), o servidor valida as fases.
-- Novo no WHIP: o cabo e uma corda do whip_rope, a mesma para todos (na VPS era desenhada so pelo operador):
--   pegar  -> corda da saida do cabo (no guincho) ate a mao do operador
--   prender-> a ponta da mao vai para o gancho do carro
--   travar -> a corda some (carro preso na plataforma); destravar/descer -> volta
--   soltar -> a ponta volta para a mao; devolver -> a corda some
local rope = exports.whip_rope
local sessions, versions, rate, carry = {}, {}, {}, {}
local MAX = TowPilot.maxDistance + 2.0

local function message(src, text) TriggerClientEvent('d11_guincho:message', src, text) end

local function resolve(id)
    if type(id) ~= 'number' or id % 1 ~= 0 or id < 1 or id > 65535 then return 0 end
    return NetworkGetEntityFromNetworkId(id)
end
local function distance(a, b) return #(GetEntityCoords(a) - GetEntityCoords(b)) end
local function offsetOf(v)
    if type(v) ~= 'table' then return nil end
    local x, y, z = tonumber(v.x), tonumber(v.y), tonumber(v.z)
    if not (x and y and z) or math.abs(x) > 15 or math.abs(y) > 15 or math.abs(z) > 15 then return nil end
    return { x = x, y = y, z = z }
end

-- ---------------------------------------------------------------- a corda

-- Gancho na ponta: na mao (HoldProps, todos veem) ou no carro (state bag d11GuinchoHook: cada jogo prende o seu).
local function giveHook(src)
    local H = TowJobConfig.cableHook
    if not H then return end   -- sem modelo de gancho configurado: a corda do whip_rope vai sem prop na ponta
    pcall(function() exports.whip_core:HoldProps(src, { { model = H.model, bone = H.hand.bone, offset = H.hand.offset, rot = H.hand.rot } }, 'd11_guincho:hook') end)
end
local function dropHook(src) pcall(function() exports.whip_core:DropHeldProps(src, 'd11_guincho:hook') end) end
local function hookOnCar(holder, entity, value)
    if holder.hookCar and holder.hookCar ~= entity and DoesEntityExist(holder.hookCar) then
        Entity(holder.hookCar).state:set('d11GuinchoHook', nil, true)
    end
    holder.hookCar = entity
    if entity and DoesEntityExist(entity) then Entity(entity).state:set('d11GuinchoHook', value, true) end
end

local function removeRope(holder)
    if holder and holder.rope then pcall(function() rope:RemoveRope(holder.rope) end) end
    if holder then holder.rope = nil hookOnCar(holder, nil) end
end

--- Corda do guincho: origem na saida do cabo, cauda na mao (held) ou no gancho do carro (vehicle).
local function makeRope(holder, tail, length, src)
    removeRope(holder)
    local id, why = rope:CreateRope({
        origin = { type = 'vehicle', netId = holder.towNet, offset = holder.cable },
        tail = tail, length = math.max(1.0, math.min(MAX, length)), link = 0.5, player = src,
        -- Colide com veiculos: o cabo apoia na rampa em vez de atravessar a plataforma.
        kind = 'guincho', locked = true, collide = { spacing = 2, vehicles = true, props = true },
        look = TowJobConfig.cableLook,
        heldAt = tail.type == 'held' and TowJobConfig.cableHook and { model = TowJobConfig.cableHook.model, offset = { x = 0.0, y = 0.0, z = 0.0 } } or nil,
    })
    if not id then print(('[d11_guincho] rope not created: %s'):format(tostring(why))) end
    if id and tail.type == 'held' then giveHook(src)
    elseif id then
        dropHook(src)
        local o = tail.offset
        hookOnCar(holder, NetworkGetEntityFromNetworkId(tail.netId),
            { x = o.x, y = o.y, z = o.z, side = holder.public and holder.public.side or 'front' })
    end
    -- Vaos entre os nos (como o whip_rope conta: no minimo 4 nos, link 0.5): limita o quanto enrolar/soltar
    holder.rope, holder.length = id, length
    holder.gaps = math.max(3, math.floor(math.max(1.0, math.min(MAX, length)) / 0.5 + 0.5))
    return id
end

local function ropeToLoad(active, src, length)
    return makeRope(active, { type = 'vehicle', netId = active.public.target, offset = active.hook }, length, src)
end

--- Enrola/solta a corda que ja existe ate `length` (whip_rope SetRopeLength, no tempo de reelSpeed m/s). false se
--- desligado, sem corda ou fora de 0,05 a 1 m por vao (os nos dela): quem chamou refaz a corda.
local function reel(holder, length)
    if not TowJobConfig.reelCable or not holder or not holder.rope or not holder.gaps then return false end
    length = math.max(1.0, math.min(MAX, length))
    if length < holder.gaps * 0.05 or length > holder.gaps * 1.0 then return false end
    local secs = math.abs(length - (holder.length or length)) / math.max(0.1, TowJobConfig.reelSpeed or 2.0)
    -- SetRopeLength so existe no whip_rope com o nosso patch; no oficial o pcall falha e quem chamou refaz a corda.
    local good, ok = pcall(function() return rope:SetRopeLength(holder.rope, length, secs) end)
    if not good then return false end
    if ok then holder.length = length end
    return ok == true
end

-- ---------------------------------------------------------------- sessoes

local function releaseLoad(s) if s and DoesEntityExist(s.target) then FreezeEntityPosition(s.target, false) end end

local function publish(src, active, returnCable)
    if not active then
        local old = sessions[src]
        releaseLoad(old)
        if old and not returnCable then removeRope(old) end
    end
    sessions[src] = active
    versions[src] = (versions[src] or 0) + 1
    TriggerClientEvent('d11_guincho:state', src, versions[src], active and active.public or false, returnCable)
end

exports('GetOperation', function(src) return sessions[src] and sessions[src].public end)
exports('IsReserved', function(entity)
    for _, s in pairs(sessions) do if s.tow == entity or s.target == entity then return true end end
    return false
end)

local function valid(src, tow, target)
    local ped = GetPlayerPed(src)
    if ped == 0 or tow == 0 or target == 0 or tow == target or not DoesEntityExist(tow) or not DoesEntityExist(target) then return false end
    if GetEntityType(tow) ~= 2 or GetEntityType(target) ~= 2 or not TowPilot.profileForHash(GetEntityModel(tow)) then return false end
    local bucket = GetPlayerRoutingBucket(src)
    return GetEntityRoutingBucket(tow) == bucket and GetEntityRoutingBucket(target) == bucket
        and distance(ped, tow) < TowPilot.maxDistance + 16 and distance(tow, target) < TowPilot.maxDistance + 16
end

local function occupied(target)
    for _, ped in ipairs(GetAllPeds()) do if GetVehiclePedIsIn(ped, false) == target then return true end end
    return false
end

RegisterNetEvent('d11_guincho:sync', function()
    local s = sessions[source]
    TriggerClientEvent('d11_guincho:state', source, versions[source] or 0, s and s.public or false)
end)

-- Pegar o cabo na saida do guincho (o cliente manda onde fica a saida, em relacao ao guincho).
RegisterNetEvent('d11_guincho:take', function(towId, cable)
    local src = source
    if sessions[src] or carry[src] then return message(src, TowText('cable.already_holding')) end
    local tow = resolve(towId)
    cable = offsetOf(cable)
    if tow == 0 or not cable or not DoesEntityExist(tow) or not TowPilot.profileForHash(GetEntityModel(tow)) then return message(src, TowText('cable.bad_truck')) end
    if distance(GetPlayerPed(src), tow) > 12.0 then return message(src, TowText('cable.near_cable_exit')) end
    for _, s in pairs(sessions) do if s.tow == tow then return message(src, TowText('cable.truck_in_use')) end end
    for other, c in pairs(carry) do if c.tow == tow and other ~= src then return message(src, TowText('cable.other_operator')) end end
    local holder = { tow = tow, towNet = towId, cable = cable }
    if not makeRope(holder, { type = 'held', heldBy = src }, 6.0, src) then return message(src, TowText('cable.payout_failed')) end
    carry[src] = holder
    TriggerClientEvent('d11_guincho:carry', src, towId)
end)

-- Com o cabo na mao, o cliente pede mais cabo quando passa do que esta solto (sem cabo enrolado no chao).
RegisterNetEvent('d11_guincho:payout', function(want)
    local src = source
    local c = carry[src]
    want = tonumber(want)
    if not c or not want or want <= (c.length or 0) then return end
    if reel(c, want + 5.0) then return end
    makeRope(c, { type = 'held', heldBy = src }, math.min(MAX, want + 5.0), src)
end)

-- O cabo escapou da mao (whip_rope:pulledFromHand no cliente): recolhe, como no limite do cabo.
RegisterNetEvent('d11_guincho:dropped', function(ropeId)
    local src = source
    local c = carry[src]
    if not c or c.rope ~= ropeId then return end
    removeRope(c)
    dropHook(src)
    carry[src] = nil
    TriggerClientEvent('d11_guincho:carry', src, false)
    message(src, TowText('cable.truck_left'))
end)

RegisterNetEvent('d11_guincho:return', function()
    local src = source
    local c = carry[src]
    if not c then return end
    if distance(GetPlayerPed(src), c.tow) > 12.0 then return message(src, TowText('cable.bring_cable_back')) end
    removeRope(c)
    dropHook(src)
    carry[src] = nil
    TriggerClientEvent('d11_guincho:carry', src, false)
end)

local LOWER_SLACK = 0.30   -- m: cobre o passo do aviso (0,10 m), a ida e volta da rede e o tempo de soltar

--- Quanto cabo soltar para a fase (a corda e elastica: mais curta que a distancia, ela puxa as pontas).
---   puxando: um pouco mais curta (esticada); descendo: 3% esticada; parado: exata.
local function ropeLength(phase, reach)
    -- Puxando: 8% mais curta. No XPBD a forca sai do esticado (7500 N a 15%): ~4000 N no gancho rampa acima, o que
    -- a corda 1.0.2 fazia ja a 3%. Refeita a cada ~0,25 m (tension).
    if phase == 'pulling' then return reach * 0.92 end
    -- Descendo: sempre com LOWER_SLACK de folga. Quem move o carro e a velocidade; esticada, a corda so puxava o guincho
    -- junto. Saindo da trava ela tem 1 m, e 15 cm a mais ja sao 7500 N: soltava o freio do guincho, arrastava ele e a
    -- descida parava (em jogo, 2026-12-28).
    if phase == 'lowering' then return reach + LOWER_SLACK end
    return reach
end

-- Na puxada/descida, o operador diz o quanto de cabo vai da saida ao gancho: a corda acompanha a cada ~0,25 m.
RegisterNetEvent('d11_guincho:tension', function(length)
    local src = source
    local s = sessions[src]
    length = tonumber(length)
    if not s or not length or not s.rope or s.public.phase == 'locked' then return end
    if s.public.phase == 'lowering' then
        if (s.length or 0) >= length + LOWER_SLACK - 0.05 or reel(s, length + LOWER_SLACK) then return end
        -- Sem como soltar a que existe (whip_rope oficial, ou nos demais esticados): refaz, com mais folga, so ao precisar
        if (s.length or 0) < length + LOWER_SLACK * 0.8 then ropeToLoad(s, src, length + LOWER_SLACK * 2) end
        return
    end
    local want = ropeLength(s.public.phase, length)
    -- Refeita a cada ~0,25 m de cabo: mais espacado, ela afrouxa entre uma e outra e dobra na plataforma.
    if math.abs((s.length or 0) - want) < 0.2 then return end
    if reel(s, want) then return end
    ropeToLoad(s, src, want)
end)

-- A saida do cabo anda com a plataforma, que para em lugares diferentes conforme o chao: o operador diz onde ela esta
-- agora, em relacao ao guincho. Guardada so ao pegar o cabo, na entrega a corda nascia do outro lado da chapa da frente.
RegisterNetEvent('d11_guincho:outlet', function(cable)
    local holder = sessions[source] or carry[source]
    cable = offsetOf(cable)
    if not holder or not cable then return end
    holder.cable = cable
    if holder.rope then
        pcall(function() rope:SetRopeEnd(holder.rope, 'origin', { type = 'vehicle', netId = holder.towNet, offset = cable }) end)
    end
end)

RegisterNetEvent('d11_guincho:action', function(action, towId, targetId, revision, connection)
    local src = source
    local active, sequence = sessions[src], versions[src] or 0
    local now = GetGameTimer()
    if action ~= 'stop' and action ~= 'arrived' and action ~= 'ground' and now - (rate[src] or -1000) < 150 then return end
    rate[src] = now

    if action == 'connect' then
        if active then return message(src, TowText('cable.already_operating')) end
        local held = carry[src]
        if not held then return message(src, TowText('cable.take_at_truck')) end
        connection = type(connection) == 'table' and connection or {}
        if connection.side ~= 'front' and connection.side ~= 'rear' then return message(src, TowText('cable.bad_connection')) end
        local hook = offsetOf(connection.hook)
        local reach = math.min(MAX, math.max(1.0, tonumber(connection.reach) or distance(resolve(towId), resolve(targetId))))
        local tow, target = resolve(towId), resolve(targetId)
        if tow ~= held.tow or not hook then return message(src, TowText('cable.bad_connection')) end
        for _, s in pairs(sessions) do
            if s.tow == tow or s.target == tow or s.tow == target or s.target == target then return message(src, TowText('cable.reserved_by_other')) end
        end
        if not valid(src, tow, target) or occupied(target) then return message(src, TowText('cable.bad_pair')) end
        carry[src] = nil
        active = { tow = tow, target = target, towNet = towId, cable = held.cable, hook = hook, rope = held.rope, length = held.length,
            public = { tow = towId, target = targetId, operator = src, phase = 'connected', side = connection.side, mode = 'load' } }
        -- A ponta da mao vai para o gancho do carro, com o cabo do tamanho da distancia real saida -> gancho (esticado).
        ropeToLoad(active, src, ropeLength('connected', reach))
        publish(src, active)
        return
    end

    if not active or active.public.operator ~= src or revision ~= sequence then return message(src, TowText('cable.session_changed')) end
    if towId ~= active.public.tow or targetId ~= active.public.target then return message(src, TowText('cable.pair_mismatch')) end

    if action == 'disconnect' then
        local phase = active.public.phase
        if phase ~= 'connected' and phase ~= 'ground' and phase ~= 'held' then return message(src, TowText('cable.ground_first')) end
        if not valid(src, active.tow, active.target) then return message(src, TowText('cable.out_of_range')) end
        -- A ponta volta para a mao do operador: ele devolve na saida do cabo.
        local holder = { tow = active.tow, towNet = active.towNet, cable = active.cable }
        makeRope(holder, { type = 'held', heldBy = src }, 4.0, src)
        removeRope(active)
        carry[src] = holder
        publish(src, nil, { operator = src, tow = active.public.tow })
        return
    end

    if not valid(src, active.tow, active.target) then return message(src, TowText('cable.out_of_range')) end
    local phase = active.public.phase
    if action == 'stop' and (phase == 'pulling' or phase == 'lowering') then active.public.phase = 'held'
    elseif action == 'arrived' and phase == 'pulling' and not occupied(active.target) and distance(active.tow, active.target) < 10 then active.public.phase = 'locked'
    elseif action == 'pull' and (phase == 'connected' or phase == 'held' or phase == 'ground') and not occupied(active.target) then active.public.phase = 'pulling'
    elseif action == 'lower' and (phase == 'held' or phase == 'locked') and not occupied(active.target) then active.public.phase = 'lowering'
    elseif action == 'ground' and phase == 'lowering' then active.public.phase = 'ground'
    elseif action == 'lock' and (phase == 'connected' or phase == 'held') and not occupied(active.target) and distance(active.tow, active.target) < 10 then active.public.phase = 'locked'
    elseif action == 'unlock' and phase == 'locked' then active.public.phase = 'held'
    else return message(src, TowText('cable.bad_transition')) end

    -- Travado na plataforma: sem cabo. Saindo da trava: o cabo volta, curto.
    if active.public.phase == 'locked' then removeRope(active)
    else
        -- Ao sair da trava a corda volta; ao mudar de fase ela ganha o tamanho da fase nova (descer: com folga).
        local reach = math.max(1.0, tonumber(connection) or distance(active.tow, active.target))
        if not active.rope or active.public.phase == 'pulling' or active.public.phase == 'lowering' or active.public.phase == 'held' or active.public.phase == 'ground' then
            ropeToLoad(active, src, ropeLength(active.public.phase, reach))
        end
    end
    publish(src, active)
end)

AddEventHandler('playerDropped', function()
    local src = source
    releaseLoad(sessions[src])
    removeRope(sessions[src])
    removeRope(carry[src])
    rate[src], sessions[src], versions[src], carry[src] = nil, nil, nil, nil
end)

-- A corda some por fora (admin /clearropes): esquece.
AddEventHandler('whip_rope:ropeRemoved', function(id, resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, s in pairs(sessions) do if s.rope == id then s.rope = nil hookOnCar(s, nil) end end
    for src, c in pairs(carry) do
        if c.rope == id then carry[src] = nil dropHook(src) TriggerClientEvent('d11_guincho:carry', src, false) end
    end
end)

CreateThread(function()
    while true do
        Wait(500)
        for src, active in pairs(sessions) do
            if not valid(src, active.tow, active.target)
                or resolve(active.public.tow) ~= active.tow or resolve(active.public.target) ~= active.target then
                publish(src, nil)
            elseif (active.public.phase == 'pulling' or active.public.phase == 'lowering') and occupied(active.target) then
                active.public.phase = 'held'
                publish(src, active)
            end
        end
        for src, c in pairs(carry) do
            local ped = GetPlayerPed(src)
            if ped == 0 or not DoesEntityExist(c.tow) or distance(ped, c.tow) > TowPilot.maxDistance + 10 then
                removeRope(c)
                carry[src] = nil
                TriggerClientEvent('d11_guincho:carry', src, false)
                message(src, TowText('cable.cable_limit'))
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, s in pairs(sessions) do releaseLoad(s) hookOnCar(s, nil) end
    for src in pairs(carry) do dropHook(src) end
end)

-- Rampa nativa (client/ramp.lua): so o dono do guincho publica a posicao real (0 recolhida, 1 abaixada; nil = movendo).
local rampRate = {}
RegisterNetEvent('d11_guincho:ramp', function(towId, value)
    local src = source
    local now = GetGameTimer()
    if (rampRate[src] or 0) > now then return end
    rampRate[src] = now + 100
    local tow = resolve(towId)
    if tow == 0 or not DoesEntityExist(tow) or NetworkGetEntityOwner(tow) ~= src then return end
    if not TowPilot.profileForHash(GetEntityModel(tow)) then return end
    if value ~= nil and (type(value) ~= 'number' or value ~= value or value < 0 or value > 1) then return end
    Entity(tow).state:set('d11ramp', value and math.floor(value * 1000 + 0.5) / 1000 or nil, true)
end)
AddEventHandler('playerDropped', function() rampRate[source] = nil end)
