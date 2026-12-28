-- d11_guincho (servidor): trabalho de guincheiro (G2). Port do d12-towjob/server.lua (VPS, fd4664fa5) sobre o WHIP:
-- plantao, aluguel do guincho (temporario do WHIP, com chave), devolucao com caucao, chamados NPC dinamicos na beira
-- da via, reparo com kit, entrega com conclusao automatica e pagamento, loot do cenario.
-- G4: guincho particular (reserva no banco), remocao por irregularidade (foto), remocao pedida pela policia, patio
-- CamelTow (garagem do WHIP), aviso ao dono e a conversao de valores (lavagem) do rewards da VPS.
local W = exports.whip_core
local C = TowJobConfig
local R = GetCurrentResourceName()
local shifts, rentals, calls, locks, rate, npcSearch = {}, {}, {}, {}, {}, {}
local searchSequence = 0
-- Pontos: KVP (o /guinchocreator grava la). Quando POINTS_SEED muda, os do arquivo valem por cima uma vez (o que
-- havia antes fica em 'points:previous'). Cada preset tem a sua semente, entao trocar de preset re-semeia uma vez e
-- voltar para o anterior NAO apaga o que foi posto no criador depois dele.
--   vanilla (padrao publico): data/points-vanilla.json, patio de apreensao de Davis (so coisa do GTA base)
--   d11: data/points-d11.json = export da VPS em 2026-11-15, towjobexport (patio CamelTow + Sandy Shores)
local PRESET = GetConvar('d11_guincho_preset', 'vanilla') == 'd11' and 'd11' or 'vanilla'
local POINTS_FILE = PRESET == 'd11' and 'data/points-d11.json' or 'data/points-vanilla.json'
local POINTS_SEED = PRESET == 'd11' and 'vps-20261115' or 'vanilla-20261228en'
local points
if GetResourceKvpString('points:seed') ~= POINTS_SEED then
    points = json.decode(LoadResourceFile(R, POINTS_FILE) or '[]') or {}
    SetResourceKvp('points:previous', GetResourceKvpString('points') or '[]')
    SetResourceKvp('points', json.encode(points))
    SetResourceKvp('points:seed', POINTS_SEED)
else
    points = json.decode(GetResourceKvpString('points') or '[]') or {}
end
local sequence = GetResourceKvpInt('sequence') or 0
-- Historico dos chamados (records da VPS): base da central (equipe, ocorrencias e meus veiculos).
local records = json.decode(GetResourceKvpString('records') or '{}') or {}
local function persist() SetResourceKvp('records', json.encode(records)) end

-- Ate onde o aluguel procura outra vaga livre do mesmo patio (metros).
local SPOT_RANGE = 100.0
local function err(text) return { ok = false, error = text } end
local function coords(entity) local p = GetEntityCoords(entity) return { x = p.x, y = p.y, z = p.z, h = GetEntityHeading(entity) } end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end
local function near(src, p, r) local ped = GetPlayerPed(src) return ped ~= 0 and dist(coords(ped), p) < (r or 8) end
local function entity(id) return type(id) == 'number' and id % 1 == 0 and id > 0 and NetworkGetEntityFromNetworkId(id) or 0 end
local function exists(e) return e and e ~= 0 and DoesEntityExist(e) end
local function text(s, min, max) return type(s) == 'string' and #s >= min and #s <= max and not s:find('[%z\1-\8]') end
local function pointsOf(kind) local out = {} for _, p in ipairs(points) do if p.kind == kind then out[#out + 1] = p end end return out end
local function hasPoint(kind) return #pointsOf(kind) > 0 end

--- Onde comecar, para o app Trabalhos (d11_trabalhos): os balcoes de aluguel do guincho (postos no criador).
exports('StartPoints', function()
    local out = {}
    for _, p in ipairs(pointsOf('rental')) do out[#out + 1] = { x = p.x, y = p.y, z = p.z, label = p.label or TowText('job.rental_blip') } end
    return out
end)
local function reserved(vehicle) return exports.d11_guincho:IsReserved(vehicle) end
local function occupied(vehicle) for _, p in ipairs(GetAllPeds()) do if GetVehiclePedIsIn(p, false) == vehicle then return true end end return false end
local function notify(src, msg, kind) W:NotifyPlayer(src, msg, kind or 'info', 7000) end
local function active(src) for _, c in pairs(calls) do if c.operator == src and c.status == 'accepted' then return c end end end
local function same(src, v) return exists(v) and GetEntityType(v) == 2 and GetEntityRoutingBucket(v) == GetPlayerRoutingBucket(src) end
local function savePoints() SetResourceKvp('points:previous', GetResourceKvpString('points') or '[]') SetResourceKvp('points', json.encode(points)) end
local function isAdmin(src) return IsPlayerAceAllowed(src, 'd11.guincho') or IsPlayerAceAllowed(src, 'command') end

local function public(c)
    return { id = c.id, type = c.type, title = c.title, description = c.description, status = c.status, pickup = c.pickup, drop = c.drop,
        repairable = c.repairable, engine = c.engine, body = c.body, car = c.car, pay = c.reward or 0,
        vehicle = exists(c.vehicle) and NetworkGetNetworkIdFromEntity(c.vehicle) or nil,
        operator = c.operator, loaded = c.loaded == true,
        model = c.model, modelHash = c.modelHash, plate = c.plate, photo = c.photo }
end

--- O aluguel do jogador, inclusive o que foi retomado do disco. Declarado aqui porque o estado
--- enviado ao cliente (push, logo abaixo) precisa dele, e a definicao fica na secao de aluguel.
local rentalOf

--- Estado de cada guincheiro: o chamado ativo e as ofertas abertas (o cliente mostra Y/N/G).
local function push()
    for src in pairs(shifts) do
        local offers = {}
        for _, c in pairs(calls) do
            if c.status == 'open' and c.bucket == GetPlayerRoutingBucket(src) and not c.declined[src] and c.requester ~= src then offers[#offers + 1] = public(c) end
        end
        table.sort(offers, function(a, b) return a.id > b.id end)
        local mine = active(src)
        TriggerClientEvent('d11_guincho:job', src, { onDuty = true, active = mine and public(mine), offers = offers,
            rental = (function() local r = rentalOf(src) return r and { model = r.model } or nil end)() })
    end
end

-- Chamados em andamento tambem ficam no disco (KVP 'live'). `calls` vivia so na memoria: um restart apagava o
-- contrato de quem estava no meio dele (e o pedido particular ja pago). Quem le de volta e a secao "recuperacao".
local LIVE = { open = true, accepted = true }
local function saveLive()
    local out = {}
    for id, c in pairs(calls) do
        if LIVE[c.status] then
            out[tostring(id)] = { id = c.id, type = c.type, title = c.title, description = c.description, status = c.status,
                scenario = c.scenario, repairable = c.repairable, engine = c.engine, body = c.body, test = c.test,
                pickup = c.pickup, drop = c.drop, model = c.model, modelHash = c.modelHash, car = c.car, plate = c.plate,
                bucket = c.bucket, reward = c.reward, created = c.created, worker = c.worker, loaded = c.loaded == true,
                vehicleId = c.vehicleId, temp = c.temp, openAt = c.openAt, owner = c.owner, officer = c.officer, photo = c.photo,
                requesterCid = c.requesterCid, escrow = c.escrow and true or nil, payment = c.payment, at = c.at }
        end
    end
    SetResourceKvp('live', json.encode(out))
end

local function store(c)
    records[tostring(c.id)] = { id = c.id, type = c.type, title = c.title, description = c.description, status = c.status,
        pickup = c.pickup, drop = c.drop and { x = c.drop.x, y = c.drop.y, z = c.drop.z, label = c.drop.label } or nil,
        plate = c.plate, car = c.car, owner = c.owner, worker = c.worker, created = c.created, pay = c.reward or 0, payment = c.payment, photo = c.photo,
        requesterCid = c.requesterCid, impound = c.impound }
    -- Guarda so os ultimos 30 dias.
    local cutoff = os.time() - 30 * 86400
    for k, r in pairs(records) do if (r.created or 0) < cutoff then records[k] = nil end end
    persist()
    saveLive()
end

local function newCall(c)
    sequence = sequence + 1
    SetResourceKvpInt('sequence', sequence)
    c.id, c.status, c.created, c.declined = sequence, c.status or 'open', os.time(), {}
    c.reward = c.type == 'Polícia' and C.policeReward or c.type == 'Particular' and C.privateReward
        or math.floor(C.reward + (c.drop and dist(c.pickup, c.drop) / 1000 or 0) * C.perKm + 0.5)
    calls[c.id] = c
    store(c)
    push()
    return c
end

local refundPrivate, launder   -- (G4, definidos adiante; o aceite e a conclusao usam antes)

local function deleteNpc(c)
    if c.type == 'NPC' and exists(c.vehicle) and not occupied(c.vehicle) and not reserved(c.vehicle) then DeleteEntity(c.vehicle) end
end

local function spawnNpcCar(model, p, bucket)
    for _, v in ipairs(GetAllVehicles()) do if GetEntityRoutingBucket(v) == bucket and dist(coords(v), p) < 5 then return nil end end
    local v = CreateVehicleServerSetter(joaat(model), 'automobile', p.x, p.y, p.z, p.h or 0)
    local untilAt = GetGameTimer() + 5000
    while not exists(v) and GetGameTimer() < untilAt do Wait(50) end
    if not exists(v) then return nil end
    SetEntityRoutingBucket(v, bucket)
    SetEntityOrphanMode(v, 2)
    return v
end

-- ---------------------------------------------------------------- dinheiro (banco)

local function charge(src, amount, reason)
    return W:ChargePlayer(src, amount, { reason = TowText('money.prefix', reason), method = 'bank' })
end
local function pay(src, amount, reason)
    return W:PayPlayer(src, amount, { reason = TowText('money.prefix', reason), method = 'bank' })
end
--- Caucao de quem saiu no meio do aluguel: volta para a conta padrao do personagem.
local function refundOffline(charId, amount, reason)
    local acc = W:GetDefaultBankAccount({ charId = charId })
    if acc then pcall(function() W:BankSystemDeposit(acc.accountId, amount, { reason = TowText('money.prefix', reason) }) end) end
end

-- ---------------------------------------------------------------- aluguel

-- O aluguel vivia so na memoria, e indexado pela sessao (src). Quem reconectava, e todo mundo quando
-- o resource religava, perdia o aluguel: o guincho ficava largado no mapa sem dono e a caucao presa.
-- Agora ele tambem fica gravado por personagem, com o lugar onde o guincho esta (`at`), e quem sai do jogo nao
-- perde nada na hora: o guincho, o plantao e o chamado esperam por ele C.recoveryMinutes (secao "recuperacao").
local keptRentals = json.decode(GetResourceKvpString('rentals') or '{}') or {}
local function keepRentals() SetResourceKvp('rentals', json.encode(keptRentals)) end
-- Plantao por personagem ({ [charId] = inicio }), para voltar em servico depois de uma queda ou de um restart.
local keptShifts = json.decode(GetResourceKvpString('shifts') or '{}') or {}
local function keepShifts() SetResourceKvp('shifts', json.encode(keptShifts)) end
-- Ate quando (GetGameTimer, ms) se espera por cada personagem que saiu. So na memoria: ao religar, o prazo recomeca.
local awayUntil = {}
local GRACE = math.max(0, tonumber(C.recoveryMinutes) or 15) * 60
-- O WHIP tira do mundo os temporarios do resource que para, e o id deles recomeca: depois de religar, o id guardado
-- nunca e o mesmo guincho (podia ate ser o carro de outra pessoa). Sem id = "trazer de volta" (comeBack).
for _, kept in pairs(keptRentals) do kept.vehicleId = nil end
local comeBack   -- (definido na secao "recuperacao")

function rentalOf(src)
    local r = rentals[src]
    if r then return r end
    local charId = W:GetCharId(src)
    local kept = charId and keptRentals[tostring(charId)]
    -- Sem id: o servidor religou e o guincho ainda nao voltou ao mundo; quem traz e comeBack().
    if not kept or not kept.vehicleId then return nil end
    -- O guincho sumiu com o servidor no ar (apagado, levado pelo jogo): devolve a caucao e esquece, senao o
    -- jogador fica sem o dinheiro e sem poder alugar outro.
    if not W:GetVehicle(kept.vehicleId) then
        keptRentals[tostring(charId)] = nil
        keepRentals()
        pay(src, kept.deposit or C.deposit, TowText('money.deposit_server'))
        return nil
    end
    r = { vehicleId = kept.vehicleId, model = kept.model, charId = charId, deposit = kept.deposit or C.deposit }
    rentals[src] = r
    return r
end

local function endRental(src, refund)
    local r = rentals[src] or rentalOf(src)
    if not r then return end
    rentals[src] = nil
    if r.charId then keptRentals[tostring(r.charId)] = nil keepRentals() end
    pcall(function() W:DespawnVehicle(r.vehicleId) end)
    if refund then
        local amount = r.deposit or C.deposit
        if GetPlayerPed(src) ~= 0 then pay(src, amount, TowText('money.deposit_back')) else refundOffline(r.charId, amount, TowText('money.deposit_offline')) end
    end
end

local function rent(src, data)
    if rentalOf(src) then return err(TowText('job.already_rented')) end
    -- Aluguel gravado cujo guincho ainda nao voltou (restart): traz agora, em vez de cobrar outro.
    local renter = W:GetCharId(src)
    if renter and keptRentals[tostring(renter)] then
        comeBack(src)
        if rentalOf(src) or keptRentals[tostring(renter)] then return err(TowText('job.already_rented')) end
    end
    local base = points[tonumber(data.base) or 0]
    if not base or base.kind ~= 'rental' or not near(src, base, 5) then return err(TowText('job.go_to_rental')) end
    local spot = points[base.spawn or 0]
    if not spot or spot.kind ~= 'spawn' then return err(TowText('job.no_spawn_linked')) end
    local model = C.models[tonumber(data.model) or 0]
    if not model then return err(TowText('job.bad_model')) end
    -- A vaga do ponto de aluguel e so a preferida: se ela estiver ocupada, o guincho sai em outra vaga livre deste
    -- patio (as demais vagas ate SPOT_RANGE do aluguel, da mais perto para a mais longe). Sem isso o aluguel recusava
    -- com "vaga ocupada" tendo vaga livre ao lado.
    local candidates = { base.spawn }
    local others = {}
    for i, p in ipairs(points) do
        if p.kind == 'spawn' and i ~= base.spawn and dist(p, base) < SPOT_RANGE then
            others[#others + 1] = { index = i, away = dist(p, base) }
        end
    end
    table.sort(others, function(a, b) return a.away < b.away end)
    for _, o in ipairs(others) do candidates[#candidates + 1] = o.index end

    local chosen, taken
    for _, index in ipairs(candidates) do
        local p = points[index]
        if p and not locks['spawn:' .. index] then
            local busy = false
            for _, v in ipairs(GetAllVehicles()) do if dist(coords(v), p) < 5 then busy = true break end end
            if not busy then chosen, spot = index, p break end
            taken = true
        else taken = true end
    end
    if not chosen then
        return err(taken and (#candidates > 1 and TowText('job.all_spots_taken') or TowText('job.spot_taken'))
            or TowText('job.spot_taken'))
    end

    if locks['spawn:' .. chosen] then return err(TowText('job.spot_in_use')) end
    locks['spawn:' .. chosen] = true
    local receipt, why = charge(src, C.rental + C.deposit, TowText('money.rental_charge', model))
    if not receipt then locks['spawn:' .. chosen] = nil return err(why or TowText('job.no_funds')) end
    local vehicleId, vwhy = W:SpawnTempVehicle(model, { x = spot.x, y = spot.y, z = spot.z, heading = spot.h or 0.0 },
        { forSource = src, idleDespawn = false, locked = false, bucket = GetPlayerRoutingBucket(src) })
    locks['spawn:' .. chosen] = nil
    if not vehicleId then
        W:RefundPlayer(receipt)
        return err(TowText('job.spawn_failed', tostring(vwhy)))
    end
    local charId = W:GetCharId(src)
    rentals[src] = { vehicleId = vehicleId, model = model, charId = charId, deposit = C.deposit }
    if charId then
        keptRentals[tostring(charId)] = { vehicleId = vehicleId, model = model, deposit = C.deposit,
            at = { x = spot.x, y = spot.y, z = spot.z, h = spot.h or 0.0 } }
        keepRentals()
    end
    push()
    return { ok = true }
end

-- Guincho orfao: ficou no mapa de um aluguel cujo registro se perdeu (antes de o aluguel passar a
-- ser gravado). Sem registro nao ha caucao a devolver, mas o jogador tem de conseguir se livrar
-- dele, senao o guincho fica largado para sempre e ele nunca mais aluga outro.
local function orphanBack(src)
    local modelos = {}
    for _, m in ipairs(C.models) do modelos[joaat(m)] = true end
    for _, p in ipairs(pointsOf('return')) do
        if near(src, p, 12) then
            for _, v in ipairs(GetAllVehicles()) do
                if modelos[GetEntityModel(v)] and not occupied(v) then
                    local c = coords(v)
                    if TowBay.inside(p, c.x, c.y, c.z, c.h) then
                        DeleteEntity(v)
                        return { ok = true, warning = TowText('job.orphan_back') }
                    end
                end
            end
        end
    end
    return err(TowText('job.no_active_rental'))
end

local function giveBack(src)
    local r = rentalOf(src)
    if not r then return orphanBack(src) end
    local car = W:GetVehicle(r.vehicleId)
    local v = car and car.entity
    if active(src) or (v and (reserved(v) or occupied(v))) then return err(TowText('job.finish_first')) end
    local at = false
    -- Dentro da vaga desenhada (shared/bay.lua), com o jogador perto dela.
    for _, p in ipairs(pointsOf('return')) do
        if near(src, p, 12) and v then
            local c = coords(v)
            if TowBay.inside(p, c.x, c.y, c.z, c.h) then at = true end
        end
    end
    if not at then return err(TowText('job.park_in_bay')) end
    endRental(src, true)
    push()
    return { ok = true }
end

-- ---------------------------------------------------------------- chamados NPC

local function requestNpc(src, isTest)
    if not shifts[src] or active(src) then return err(TowText('job.clock_on_first')) end
    if not hasPoint('drop') then return err(TowText('job.no_drop_point')) end
    if npcSearch[src] and npcSearch[src].expires > GetGameTimer() then return err(TowText('job.search_running')) end
    local count = 0
    for _, c in pairs(calls) do if c.status == 'open' then count = count + 1 end end
    if count >= 3 then return err(TowText('job.queue_full')) end
    local origin = coords(GetPlayerPed(src))
    local angle, radius = math.random() * math.pi * 2, math.random(600, 1800)
    local seed = { x = origin.x + math.cos(angle) * radius, y = origin.y + math.sin(angle) * radius, z = origin.z }
    searchSequence = searchSequence + 1
    npcSearch[src] = { test = isTest == true, id = searchSequence, seed = seed, expires = GetGameTimer() + 15000, bucket = GetPlayerRoutingBucket(src) }
    TriggerClientEvent('d11_guincho:findNpcRoad', src, searchSequence, seed)
    return { ok = true }
end

-- O cliente so acha um no da via perto da semente sorteada aqui; modelo, cenario, destino e valor sao do servidor.
RegisterNetEvent('d11_guincho:npcRoad', function(id, pickup)
    local src = source
    local pending = npcSearch[src]
    if not pending or pending.id ~= id then return end
    npcSearch[src] = nil
    if GetGameTimer() > pending.expires or not shifts[src] or active(src) or pending.bucket ~= GetPlayerRoutingBucket(src) then return end
    if type(pickup) ~= 'table' then return notify(src, TowText('job.no_road_found')) end
    for _, key in ipairs({ 'x', 'y', 'z', 'h' }) do
        local value = pickup[key]
        if type(value) ~= 'number' or value ~= value or math.abs(value) > 20000 then return end
    end
    if math.sqrt((pickup.x - pending.seed.x) ^ 2 + (pickup.y - pending.seed.y) ^ 2) > 250 or pickup.z < -50 or pickup.z > 1800 or near(src, pickup, 300) then return end
    for _, v in ipairs(GetAllVehicles()) do if GetEntityRoutingBucket(v) == pending.bucket and dist(coords(v), pickup) < 12 then return end end
    for _, c in pairs(calls) do if (c.status == 'open' or c.status == 'accepted') and dist(c.pickup, pickup) < 200 then return end end
    local destinations = {}
    for _, p in ipairs(pointsOf('drop')) do if dist(pickup, p) > 200 then destinations[#destinations + 1] = p end end
    if #destinations == 0 then return end
    pickup = { x = pickup.x, y = pickup.y, z = pickup.z, h = pickup.h, label = text(pickup.label, 1, 100) and pickup.label or TowText('job.street_call') }
    local model = C.npcModels[math.random(#C.npcModels)]
    local scenario = C.scenarios[math.random(#C.scenarios)]
    newCall({ type = 'NPC', title = scenario.title, description = scenario.description, scenario = scenario.id,
        repairable = scenario.repairable, engine = scenario.engine, body = scenario.body, test = pending.test,
        pickup = pickup, drop = destinations[math.random(#destinations)], model = model, car = model,
        bucket = pending.bucket })
end)

local function accept(src, id)
    if active(src) then return err(TowText('job.already_on_call')) end
    local c = calls[tonumber(id)]
    if not c or c.status ~= 'open' or c.bucket ~= GetPlayerRoutingBucket(src) then return err(TowText('job.call_gone')) end
    if c.requester == src or (c.requesterCid and c.requesterCid == W:GetCharId(src)) then return err(TowText('job.own_request')) end
    if c.type ~= 'NPC' then
        if not same(src, c.vehicle) then
            c.status = 'cancelled'
            if c.type == 'Particular' then refundPrivate(c) end
            store(c) push()
            return err(TowText('job.vehicle_gone'))
        end
        c.status, c.operator, c.worker = 'accepted', src, W:GetCharId(src)
        store(c) push()
        return { ok = true }
    end
    c.status, c.operator, c.worker = 'accepted', src, W:GetCharId(src)
    c.vehicle = spawnNpcCar(c.model, c.pickup, c.bucket)
    if not c.vehicle then c.status, c.operator = 'open', nil return err(TowText('job.spot_blocked')) end
    c.car = c.model .. ' · ' .. (GetVehicleNumberPlateText(c.vehicle) or '')
    TriggerClientEvent('d11_guincho:prepareNpc', src, public(c))
    store(c)
    push()
    return { ok = true }
end

local function cancel(src)
    local c = active(src)
    if not c then return err(TowText('job.no_call')) end
    if exists(c.vehicle) and reserved(c.vehicle) then return err(TowText('job.unhook_first')) end
    deleteNpc(c)
    if c.type == 'NPC' then c.status = 'cancelled'
    elseif c.type == 'Irregularidade' then
        c.status = 'cancelled'
    else c.status, c.openAt = 'open', os.time() end
    c.operator, c.worker, c.loaded, c.tow, c.nextDisembark = nil, nil, nil, nil, nil
    store(c)
    push()
    return { ok = true }
end

local function deliveryError(src, c)
    if not c.loaded then return TowText('job.load_first') end
    if not c.drop or not same(src, c.vehicle) or not near(src, c.drop, 15) or dist(coords(c.vehicle), c.drop) > 12 then return TowText('job.deliver_at_drop') end
    if reserved(c.vehicle) or occupied(c.vehicle) then return TowText('job.unload_and_clear') end
end

--- Loot do cenario (VPS: rewards.lua), so com itens que existem no WHIP e chamado de verdade (nao teste).
local function loot(src, c)
    if c.test then return end
    for _, scenario in ipairs(C.scenarios) do
        if scenario.id == c.scenario then
            local roll, total = math.random() * 100, 0
            for _, entry in ipairs(scenario.loot or {}) do
                total = total + entry.chance
                if roll < total then
                    local def = W:GetItemDef(entry.item)
                    if def and W:AddItem(src, entry.item, 1, false, { reason = TowText('money.loot_reason') }) then
                        notify(src, TowText('job.loot_found', def.name or entry.item), 'success')
                    end
                    return
                end
            end
            return
        end
    end
end

local function finish(src, c, reward)
    c.status = 'completed'
    local paid = reward > 0 and pay(src, reward, TowText('money.job_pay', c.id))
    c.reward, c.payment = reward, paid and 'paid' or 'review'
    store(c)
    notify(src, paid and TowText('job.paid', reward) or TowText('job.paid_review'), paid and 'success' or 'error')
    loot(src, c)
    pcall(launder, src, c)
    push()
end

-- ---------------------------------------------------------------- G4: patio, particular, irregularidade e policia

local function sourceOf(charId)
    if not charId then return nil end
    for _, s in ipairs(GetPlayers()) do if W:GetCharId(tonumber(s)) == charId then return tonumber(s) end end
end

--- Dono e placa do carro: a ficha do WHIP (carro de jogador tem owner.charId; de rua/NPC nao tem).
local function ownerOf(v)
    local plate = (GetVehicleNumberPlateText(v) or ''):match('^%s*(.-)%s*$')
    local ok, ctx = pcall(function() return W:GetVehicle({ entity = v }) end)
    ctx = ok and type(ctx) == 'table' and ctx or nil
    -- Carro temporario vem do WHIP com owner.charId = 0, e em Lua 0 e verdadeiro: sem este filtro ele passava por carro
    -- de jogador, a garagem recusava e a remocao se perdia na entrega.
    local owner = ctx and ctx.owner and tonumber(ctx.owner.charId) or 0
    return owner > 0 and owner or nil, plate, ctx and ctx.vehicleId or nil, ctx
end

--- Patio: o ponto de entrega do CamelTow (C.yardLabel) e uma garagem do WHIP nele, onde o dono retira o carro.
local function yard()
    local found
    for _, pt in ipairs(pointsOf('drop')) do if pt.label == C.yardLabel then found = pt end end
    found = found or pointsOf('drop')[1]
    if not found then return nil end
    if not W:GetGarage(C.yardGarage) then
        local ok, why = W:CreateGarage({ key = C.yardGarage, name = C.yardName, x = found.x, y = found.y, z = found.z, heading = found.h or 0.0,
            spawnX = found.x, spawnY = found.y, spawnZ = found.z, spawnHeading = found.h or 0.0, blipSprite = 68, blipColor = 47 })
        if not ok then print(('[d11_guincho] impound garage not created: %s'):format(tostring(why))) return nil end
    end
    return { x = found.x, y = found.y, z = found.z, h = found.h, label = C.yardName }
end

local function ownerNotice(c, description)
    local src = sourceOf(c.owner)
    if not src then return end
    local sent = false
    if GetResourceState('qs-smartphone') == 'started' then
        local ok, r = pcall(function() return exports['qs-smartphone']:sendPhoneNotification(src, { appId = 'd11tow', title = TowText('job.owner_title', c.plate or ''),
            text = description, closeTimeout = 7000 }) end)
        sent = ok and r ~= false
    end
    -- whip_phone: aviso no celular de quem carrega um; tocar nele abre o app em "Meus veículos". O export responde
    -- true mesmo para quem não tem celular, então a pergunta é feita antes.
    if not sent and GetResourceState('whip_phone') == 'started' then
        local ok, has = pcall(function() return W:FindItem(src, 'phone') end)
        if ok and type(has) == 'table' then
            local done, r = pcall(function() return exports.whip_phone:Notify(src, { app = 'guincho', title = TowText('job.owner_title', c.plate or ''),
                text = description, kind = 'warning', args = { page = 'owner' } }) end)
            sent = done and r ~= false
        end
    end
    if not sent then notify(src, TowText('job.owner_fallback', c.plate or '', description)) end
end

--- Carro no patio: o de jogador vai para a garagem do patio (o dono retira la); o de rua sai do mundo.
local function impound(c)
    c.impound = 'processing'
    store(c)
    local drop = yard()
    if not drop then c.impound = 'review' store(c) return false end
    c.drop = drop
    -- Remocao da policia: o carro vai para o patio da policia (garagem tipo Impound do d11_garages mais perto) e vira
    -- apreensao no MDT (d11_police): taxa, registro e retirada paga no patio, como o patio do Quasar na base antiga.
    local police = c.type == 'Polícia' and c.officer and GetResourceState('d11_police') == 'started'
    local garage = C.yardGarage
    if police and GetResourceState('d11_garages') == 'started' then
        local ok, key = pcall(function() return exports.d11_garages:NearestDepotKey(drop.x, drop.y, drop.z) end)
        if ok and key then garage = key end
    end
    if c.vehicleId and c.owner then
        local ok, done, why = pcall(function() return W:DespawnVehicle(c.vehicleId, { garage = garage, refuseOccupied = true }) end)
        if not ok or not done then
            print(('[d11_guincho] impound did not confirm vehicle #%s (%s): %s'):format(tostring(c.vehicleId), tostring(c.plate), tostring(ok and why or done)))
            c.impound = 'review' store(c) return false
        end
    elseif exists(c.vehicle) and not occupied(c.vehicle) then
        -- Temporario nao tem garagem: o WHIP tira do mundo e esquece o registro e a chave dele.
        if not (c.temp and W:DespawnVehicle(c.vehicleId, { refuseOccupied = true })) then DeleteEntity(c.vehicle) end
    end
    c.impound = 'confirmed'
    if police and c.vehicleId and c.owner then
        local ok, id = pcall(function() return exports.d11_police:TowImpound({ vehicleId = c.vehicleId, plate = c.plate, model = c.model,
            ownerCharId = c.owner, reason = c.description, garage = garage, officer = c.officer }) end)
        c.policeImpound = ok and id or nil
        if not (ok and id) then print(('[d11_guincho] MDT impound not filed for %s: %s'):format(tostring(c.plate), tostring(id))) end
    end
    store(c)
    ownerNotice(c, TowText('job.owner_yard', drop.label))
    return true
end

refundPrivate = function(c)
    if c.payment == 'refunded' or not c.escrow then return true end
    local amount = c.reward or C.privateReward
    local src = sourceOf(c.requesterCid)
    local ok = src and pay(src, amount, TowText('money.private_refund', c.id))
    if not ok then ok = pcall(function() refundOffline(c.requesterCid, amount, TowText('money.private_refund', c.id)) end) end
    c.payment = ok and 'refunded' or 'refund_review'
    return ok
end

local function nearVehicle(src, netId)
    local v = entity(tonumber(netId))
    if not same(src, v) or not near(src, coords(v), 7) then return nil end
    return v
end
local function isRental(vehicleId) for _, r in pairs(rentals) do if vehicleId and r.vehicleId == vehicleId then return true end end end
local function onDutyPolice(src)
    for _, job in ipairs(C.policeJobs) do if W:IsPlayerClockedOn(src, job) == true then return true end end
end

local function privateRequest(src, data)
    local cid = W:GetCharId(src)
    for _, c in pairs(calls) do
        if c.requesterCid == cid and (c.status == 'open' or c.status == 'accepted' or c.status == 'funding') then return err(TowText('job.already_requested')) end
    end
    if not text(data.description, 10, 500) then return err(TowText('job.describe_and_drop')) end
    local v = nearVehicle(src, data.vehicle)
    if not v then return err(TowText('job.get_closer')) end
    local owner, plate, vehicleId = ownerOf(v)
    local c = newCall({ type = 'Particular', title = TowText('job.private_title'), description = data.description, pickup = coords(v), vehicle = v,
        vehicleId = vehicleId, plate = plate, car = plate, owner = owner, requester = src, requesterCid = cid,
        bucket = GetPlayerRoutingBucket(src) })
    c.status = 'funding'
    store(c)
    c.escrow = charge(src, C.privateReward, TowText('money.private_hold', c.id))
    c.status = c.escrow and 'open' or 'cancelled'
    c.payment = c.escrow and 'escrow' or 'not_charged'
    store(c)
    push()
    if not c.escrow then return err(TowText('job.escrow_failed')) end
    return { ok = true }
end

local function cancelRequest(src, id)
    local c = calls[tonumber(id)]
    if not c or c.requesterCid ~= W:GetCharId(src) or c.status ~= 'open' then return err(TowText('job.cancel_open_only')) end
    c.status = 'cancelled'
    local ok = refundPrivate(c)
    store(c)
    push()
    return ok and { ok = true } or err(TowText('job.refund_review'))
end

local function destination(src, data)
    local c = active(src)
    if not c or c.id ~= tonumber(data.id) or c.type ~= 'Particular' then return err(TowText('job.not_your_call')) end
    local pt = points[tonumber(data.point) or 0]
    if not pt or pt.kind ~= 'drop' then return err(TowText('job.pick_saved_drop')) end
    c.drop = { x = pt.x, y = pt.y, z = pt.z, h = pt.h, label = pt.label }
    store(c)
    push()
    return { ok = true }
end

--- A foto da remocao por irregularidade so e exigida quando o servidor tem celular com galeria (qs-smartphone). O
--- whip_phone nao tem camera nem galeria: so com ele, ou com `setr d11_guincho_phone whip`, a remocao vale sem foto.
local function photoRequired()
    return GetResourceState('qs-smartphone') == 'started' and GetConvar('d11_guincho_phone', 'auto') ~= 'whip'
end

--- Remocao registrada pelo guincheiro (irregularidade; com foto onde ha galeria) ou pedida pela policia.
local function removal(src, data, police)
    local officer, photo
    if police then
        if not onDutyPolice(src) then return err(TowText('job.police_only')) end
        if GetResourceState('d11_police') == 'started' then
            officer = exports.d11_police:TowOfficer(src)
            if not officer then return err(TowText('job.police_only')) end
        end
    elseif not shifts[src] or active(src) then return err(TowText('job.on_duty_first')) end
    if not text(data.description, 10, 500) then return err(TowText('job.describe')) end
    if not police then
        if text(data.photo, 10, 2048) and data.photo:match('^https://[^%s<>"]+$') then photo = data.photo end
        local need = photoRequired()
        if not text(data.reason, 3, 80) or (need and not photo) then
            return err(need and TowText('job.need_reason_photo') or TowText('job.need_reason'))
        end
    end
    local v = nearVehicle(src, data.vehicle)
    if not v or occupied(v) or reserved(v) then return err(TowText('job.vehicle_busy')) end
    if police and data.force == true then
        for _, existing in pairs(calls) do
            if existing.vehicle == v and existing.type == 'Polícia' and existing.status == 'open' then
                existing.status = 'settling'
                local done = impound(existing)
                existing.status, existing.reward = done and 'completed' or 'impound_review', 0
                store(existing) push()
                return done and { ok = true } or err(TowText('job.yard_review'))
            end
        end
    end
    local owner, plate, vehicleId, ctx = ownerOf(v)
    if isRental(vehicleId) then return err(TowText('job.no_rental_impound')) end
    if police and vehicleId and GetResourceState('d11_police') == 'started' and exports.d11_police:IsFleetVehicle(vehicleId) then
        return err(TowText('job.fleet_vehicle'))
    end
    local drop = yard()
    if not drop then return err(TowText('job.no_yard', C.yardLabel)) end
    if owner and owner == W:GetCharId(src) then return err(TowText('job.own_vehicle')) end
    for _, c in pairs(calls) do
        if c.plate == plate and c.status ~= 'cancelled' and c.status ~= 'completed' and c.status ~= 'interrupted' then return err(TowText('job.plate_on_file')) end
    end
    -- `model` e o nome mostrado; `modelHash` e o modelo real, usado na previa do destino.
    local name = ctx and (ctx.displayName or ctx.model) or nil
    if name and tonumber(name) then name = nil end
    -- A do guincheiro ja nasce aceita por ele: vira o chamado ativo (card, rota e entrega) sem passar por oferta.
    local c = newCall({ type = police and 'Polícia' or 'Irregularidade', title = police and TowText('job.police_removal') or data.reason,
        description = data.description, photo = photo, pickup = coords(v), drop = drop, vehicle = v,
        vehicleId = vehicleId, temp = ctx and ctx.temp == true, plate = plate, car = name and (name .. ' · ' .. plate) or plate,
        model = name, modelHash = GetEntityModel(v), owner = owner, officer = officer, bucket = GetPlayerRoutingBucket(src),
        status = not police and 'accepted' or nil, operator = not police and src or nil,
        worker = not police and W:GetCharId(src) or nil })
    if police then
        local available = false
        for operator in pairs(shifts) do if GetPlayerRoutingBucket(operator) == c.bucket then available = true break end end
        if not available or data.force == true then
            c.status = 'settling'
            local done = impound(c)
            c.status, c.reward = done and 'completed' or 'impound_review', 0
            store(c) push()
            return done and { ok = true, impounded = true } or err(TowText('job.yard_review2'))
        end
    end
    ownerNotice(c, TowText('job.owner_removed'))
    push()
    return { ok = true }
end

-- ---------------------------------------------------------------- lavagem (rewards.lua da VPS)

-- Ao concluir um chamado NPC de verdade, o dinheiro sujo do guincheiro (um tipo por chamado, ate maxValue) vira
-- dinheiro no banco com taxa. Intervalo minimo entre conversoes por personagem.
local washAt = json.decode(GetResourceKvpString('wash') or '{}') or {}
launder = function(src, c)
    local wash = C.laundering
    if not wash or not wash.enabled or c.type ~= 'NPC' or c.test or c.payment ~= 'paid' then return end
    local cid = tostring(W:GetCharId(src))
    if os.time() - (washAt[cid] or 0) < wash.cooldown then return end
    for _, item in ipairs(wash.items) do
        local count = math.min(W:GetItemCount(src, item.name) or 0, math.floor(wash.maxValue / item.value))
        if count > 0 then
            if not W:RemoveItem(src, item.name, count, false, { reason = TowText('money.launder_reason') }) then return end
            washAt[cid] = os.time()
            SetResourceKvp('wash', json.encode(washAt))
            local net = math.floor(count * item.value * (1 - wash.fee))
            if pay(src, net, TowText('money.launder_pay', c.id)) then
                notify(src, TowText('job.laundered', net, math.floor(wash.fee * 100 + 0.5)), 'success')
            else
                print(('[d11_guincho] money exchange on call #%d was not paid (%d x %s): review'):format(c.id, count, item.name))
            end
            return
        end
    end
end

local repairing = {}

local function repair(src, id)
    local c = active(src)
    if not c or c.id ~= tonumber(id) then return false, TowText('job.not_your_call') end
    if c.repairable == false then return false, TowText('job.not_repairable') end
    if not same(src, c.vehicle) or not near(src, coords(c.vehicle), 5) or reserved(c.vehicle) then return false, TowText('job.near_unloaded_car') end
    if C.repairItem and (W:GetItemCount(src, C.repairItem) or 0) < 1 then return false, TowText('job.need_repair_kit') end
    if repairing[src] then return false end
    repairing[src] = true
    local done = W:Progress(src, { label = TowText('job.repairing'), duration = 13000, canCancel = true,
        anim = { dict = 'mini@repair', clip = 'fixing_a_ped', flag = 1 }, disable = { move = true, car = true, combat = true },
        near = { coords = GetEntityCoords(c.vehicle), range = 6.0 } })
    repairing[src] = nil
    if not done then return false, TowText('job.repair_cancelled') end
    if active(src) ~= c then return false end
    if C.repairItem and not W:RemoveItem(src, C.repairItem, 1, false, { reason = TowText('money.repair_reason') }) then return false, TowText('job.kit_gone') end
    TriggerClientEvent('d11_guincho:repaired', src, NetworkGetNetworkIdFromEntity(c.vehicle))
    finish(src, c, C.repairReward)
    SetTimeout(60000, function() if not exists(c.vehicle) or not reserved(c.vehicle) then deleteNpc(c) end end)
    return true
end

-- ---------------------------------------------------------------- central (balcao "Informacoes", 4 abas)

local lookupAt = {}
local function deskNear(src) for _, p in ipairs(pointsOf('lookup')) do if near(src, p, 5) then return true end end end
local function shortName(src)
    local full = W:GetPlayerFullName(src) or ''
    local first, last = full:match('^(%S+)%s+(.+)$')
    return first and (first:sub(1, 1) .. '. ' .. last) or (full ~= '' and full or TowText('job.unit_number', src))
end
local function modelLabel(model) for i, m in ipairs(C.models) do if m == model then return C.modelLabels[i] end end return model end

-- So remocoes registradas por guincheiro (irregularidade) ou policia entram em Ocorrencias/Meus veiculos (G4);
-- chamados de NPC nao. O patio (no patio x retirado) vem com a G4.
local function central(src)
    if not deskNear(src) then return err(TowText('job.go_to_desk')) end
    local now = GetGameTimer()
    if (lookupAt[src] or 0) > now then return err(TowText('job.wait_a_moment')) end
    lookupAt[src] = now + 2000
    local cid = W:GetCharId(src)
    local since, mine, feed = os.time() - C.lookupDays * 86400, {}, {}
    for _, r in pairs(records) do
        if (r.type == 'Irregularidade' or r.type == 'Polícia') and (r.created or 0) >= since and r.status ~= 'cancelled' then
            local status = r.status == 'completed' and 'yard' or 'transport'
            feed[#feed + 1] = { id = r.id, type = r.type, title = r.title, plate = tostring(r.plate or ''):sub(1, 4) .. '•••', created = r.created, pickup = r.pickup, status = status }
            if r.owner == cid then
                mine[#mine + 1] = { id = r.id, type = r.type, title = r.title, description = r.description, photo = r.photo, plate = r.plate,
                    created = r.created, pickup = r.pickup, drop = r.drop, status = status, by = r.type == 'Polícia' and TowText('type.by_police') or TowText('type.by_driver') }
            end
        end
    end
    local newest = function(a, b) return a.id > b.id end
    table.sort(mine, newest) table.sort(feed, newest)
    while #feed > C.feedLimit do feed[#feed] = nil end
    local onDuty, trucks, open = 0, 0, 0
    for _ in pairs(shifts) do onDuty = onDuty + 1 end
    for _ in pairs(rentals) do trucks = trucks + 1 end
    for _, c in pairs(calls) do if c.status == 'open' then open = open + 1 end end
    local result = { ok = true, days = C.lookupDays, mine = mine, feed = feed,
        stats = { onDuty = onDuty, trucks = trucks, open = open, inYard = 0 }, rental = C.rental, deposit = C.deposit }
    if shifts[src] then
        local day = os.date('*t')
        day.hour, day.min, day.sec = 0, 0, 0
        local today, month = os.time(day), os.time() - 30 * 86400
        local me = { since = shifts[src].since, today = 0, earned = 0, month = 0 }
        for _, r in pairs(records) do
            if r.worker == cid and r.status == 'completed' and r.type ~= 'Polícia' then
                if (r.created or 0) >= today then
                    me.today = me.today + 1
                    if r.payment == 'paid' then me.earned = me.earned + (r.pay or 0) end
                end
                if (r.created or 0) >= month then me.month = me.month + 1 end
            end
        end
        local c = active(src)
        if c then me.call = { id = c.id, type = c.type, title = c.title, loaded = c.loaded == true, pickup = c.pickup,
            drop = c.drop and { x = c.drop.x, y = c.drop.y, z = c.drop.z, label = c.drop.label } } end
        local units, queue = {}, {}
        for s in pairs(shifts) do
            local job = active(s)
            units[#units + 1] = { me = s == src, name = shortName(s), truck = rentals[s] and modelLabel(rentals[s].model) or nil,
                status = job and (job.loaded and 'transport' or 'busy') or 'free', call = job and job.id or nil, pos = coords(GetPlayerPed(s)) }
        end
        table.sort(units, function(a, b) return a.me or (not b.me and a.name < b.name) end)
        for _, q in pairs(calls) do
            if q.status == 'open' and q.bucket == GetPlayerRoutingBucket(src) then
                queue[#queue + 1] = { id = q.id, type = q.type, title = q.title, pickup = q.pickup, created = q.created, pay = q.reward or 0 }
            end
        end
        table.sort(queue, function(a, b) return a.id < b.id end)
        result.team = { me = me, units = units, queue = queue }
    end
    return result
end

-- ---------------------------------------------------------------- plantao

local function duty(src)
    if shifts[src] then
        if active(src) then return err(TowText('job.close_call_first')) end
        local was = shifts[src].charId
        shifts[src] = nil
        if was and keptShifts[tostring(was)] then keptShifts[tostring(was)] = nil keepShifts() end
        TriggerClientEvent('d11_guincho:job', src, { onDuty = false })
        return { ok = true, onDuty = false }
    end
    shifts[src] = { charId = W:GetCharId(src), since = os.time() }
    if shifts[src].charId then keptShifts[tostring(shifts[src].charId)] = shifts[src].since keepShifts() end
    push()
    return { ok = true, onDuty = true }
end

--- Quem saiu (caiu, fechou o jogo, trocou de personagem). Com C.recoveryMinutes > 0 nada e encerrado aqui: o
--- plantao, o guincho e o chamado do proprio guincheiro esperam por ele ate o prazo (awayUntil); quem encerra
--- depois, se ele nao voltar, e expire().
local function leave(src, charId)
    local cid = charId or (shifts[src] and shifts[src].charId) or (rentals[src] and rentals[src].charId) or W:GetCharId(src)
    local key = cid and tostring(cid)
    local wait = GRACE > 0 and key ~= nil
    local c = active(src)
    if c then
        if wait then
            -- Continua dele, sem operador, ate ele voltar (`loaded` fica como esta). Vale para todo tipo de chamado.
            c.operator, c.tow, c.worker = nil, nil, cid
        else
            if c.type == 'NPC' then c.status = 'interrupted'
            elseif c.type == 'Irregularidade' then c.status = 'cancelled'
            else c.status = 'open' end
            c.operator, c.worker, c.loaded, c.tow = nil, nil, nil, nil
            if not exists(c.vehicle) or not reserved(c.vehicle) then deleteNpc(c) end
        end
        store(c)
    end
    shifts[src], rate[src], npcSearch[src] = nil, nil, nil
    if wait then
        rentals[src] = nil
        if c or keptRentals[key] or keptShifts[key] then awayUntil[key] = GetGameTimer() + GRACE * 1000 end
    else
        if key and keptShifts[key] then keptShifts[key] = nil keepShifts() end
        endRental(src, true)
    end
end

-- ---------------------------------------------------------------- recuperacao (queda do jogador e restart)
--
-- Tres coisas ficam no disco, por personagem: o aluguel (KVP 'rentals', com o lugar do guincho), o plantao
-- ('shifts') e os chamados em andamento ('live', com o lugar do carro). Quem cai tem C.recoveryMinutes para
-- voltar e encontrar tudo como deixou; quando o servidor (ou so este resource) religa, o prazo recomeca e o
-- guincho e o carro do chamado nascem de novo onde estavam, na volta do personagem.

local returning = {}

--- O chamado que esta esperando por este personagem.
local function heldCall(cid)
    for _, c in pairs(calls) do if c.status == 'accepted' and not c.operator and c.worker == cid then return c end end
end

--- Prazo vencido sem o personagem voltar: encerra de verdade (o que o leave() fazia na hora). `src` so quando
--- ele voltou depois do prazo (a caucao vai para a mao; sem ele, para a conta).
local function expire(key, src)
    awayUntil[key] = nil
    local cid = tonumber(key)
    local c = heldCall(cid)
    while c do
        if c.type == 'NPC' then c.status = 'interrupted'
        elseif c.type ~= 'Irregularidade' and exists(c.vehicle) then
            -- Pedido de jogador ou da policia: outro guincheiro pode atender, com o carro onde ele esta.
            c.status, c.openAt, c.pickup = 'open', os.time(), coords(c.vehicle)
        else
            c.status = 'cancelled'
            if c.type == 'Particular' then refundPrivate(c) end
        end
        c.worker, c.loaded, c.rebooted = nil, nil, nil
        if not exists(c.vehicle) or not reserved(c.vehicle) then deleteNpc(c) end
        store(c)
        c = heldCall(cid)
    end
    if keptShifts[key] then keptShifts[key] = nil keepShifts() end
    local kept = keptRentals[key]
    if kept then
        keptRentals[key] = nil
        keepRentals()
        if kept.vehicleId then pcall(function() W:DespawnVehicle(kept.vehicleId) end) end
        local amount = kept.deposit or C.deposit
        if src then pay(src, amount, TowText('money.deposit_offline')) else refundOffline(cid, amount, TowText('money.deposit_offline')) end
    end
end

--- O guincho que saiu do mundo com o restart nasce de novo onde estava, com chave nova para o mesmo personagem.
local function bringTruck(src, kept)
    local at = kept.at
    if not at then return false, 'no saved position' end
    local where = { x = at.x, y = at.y, z = at.z + 0.1, heading = at.h or 0.0 }
    local opts = { forSource = src, idleDespawn = false, locked = false, bucket = GetPlayerRoutingBucket(src) }
    local id, why = W:SpawnTempVehicle(kept.model, where, opts)
    if not id then
        opts.force = true   -- algo parou em cima do lugar enquanto o servidor religava: o jogo empurra para o lado
        id, why = W:SpawnTempVehicle(kept.model, where, opts)
    end
    return id or false, why
end

--- Carro de remocao sem dono (do transito): se so este resource religou, ele ainda esta no mundo. Num restart do
--- servidor ele some, e de proposito nao e recriado (D11, 2026-12-28): o chamado e encerrado com aviso.
local function streetCar(c)
    for _, v in ipairs(GetAllVehicles()) do
        if GetEntityModel(v) == c.modelHash and tostring(GetVehicleNumberPlateText(v) or ''):match('^%s*(.-)%s*$') == c.plate then return v end
    end
end

--- Onde por o carro do chamado: onde estava. Se estava em cima do guincho (ou colado nele), no chao logo atras do
--- guincho, pronto para ser puxado outra vez.
local function carSpot(c, truckAt)
    if truckAt and c.at and dist(c.at, truckAt) < 7 then
        local h = math.rad(truckAt.h or 0.0)
        return { x = truckAt.x + math.sin(h) * 10.0, y = truckAt.y - math.cos(h) * 10.0, z = truckAt.z, h = truckAt.h }
    end
    return c.at or c.pickup
end

--- O carro do chamado NPC nasce de novo.
local function bringCar(c, truckAt)
    local p = carSpot(c, truckAt)
    local v = spawnNpcCar(c.model, p, c.bucket or 0)
    if not v and p ~= c.pickup then v = spawnNpcCar(c.model, c.pickup, c.bucket or 0) end
    return v
end

--- Carro de jogador: quem devolve ao mundo e o WHIP, na ultima posicao que ele gravou (a cada 30 s, e pode ser em
--- cima do guincho). Aqui ele so vai para o lugar certo, antes de o guincho nascer.
local function placeCar(c, truckAt)
    if occupied(c.vehicle) then return end
    local p = carSpot(c, truckAt)
    if dist(coords(c.vehicle), p) < 3 then return end
    local net, why = W:SpawnVehicle(c.vehicleId, { x = p.x, y = p.y, z = p.z + 0.1, w = p.h or 0.0 })
    local v = net and entity(net) or 0
    if exists(v) then c.vehicle = v
    else print(('[d11_guincho] car %s of call #%d stays where whip put it: %s'):format(tostring(c.plate), c.id, tostring(why))) end
end

--- O personagem voltou: plantao, guincho e chamado de volta para ele.
local booted = false   -- os chamados do disco ja voltaram, com os carros deles
comeBack = function(src)
    while not booted do Wait(250) end
    local cid = W:GetCharId(src)
    local key = cid and tostring(cid)
    if not key or returning[key] then return end
    local kept, since, mine = keptRentals[key], keptShifts[key], heldCall(cid)
    if not (kept or since or mine) then awayUntil[key] = nil return end
    if GRACE == 0 or (awayUntil[key] and GetGameTimer() > awayUntil[key]) then return expire(key, src) end
    returning[key] = true
    local ok, e = pcall(function()
        awayUntil[key] = nil
        if since and not shifts[src] then shifts[src] = { charId = cid, since = since } end

        if mine and mine.rebooted and mine.owner and exists(mine.vehicle) then placeCar(mine, kept and kept.at) end

        local truck, truckLost, callLost = false, false, false
        if kept and not rentals[src] then
            local car = kept.vehicleId and W:GetVehicle(kept.vehicleId)
            local fresh = false
            if not car then
                local id, why = bringTruck(src, kept)
                if id then
                    kept.vehicleId, fresh = id, true
                    car = W:GetVehicle(id)
                else
                    print(('[d11_guincho] rented tow truck of character %s did not come back: %s'):format(key, tostring(why)))
                end
            elseif W:HasVehicleKey(src, kept.vehicleId) ~= true then
                pcall(function() W:GiveVehicleKey(src, kept.vehicleId) end)
            end
            if car then
                rentals[src] = { vehicleId = kept.vehicleId, model = kept.model, charId = cid, deposit = kept.deposit or C.deposit }
                keepRentals()
                truck = true
                TriggerClientEvent('d11_guincho:recovered', src, { net = car.netId, x = kept.at and kept.at.x, y = kept.at and kept.at.y,
                    z = kept.at and kept.at.z, seat = fresh and kept.inside == true })
            else
                keptRentals[key] = nil
                keepRentals()
                pay(src, kept.deposit or C.deposit, TowText('money.deposit_server'))
                truckLost = true
            end
        end

        if mine then
            local again = mine.rebooted
            mine.rebooted = nil
            if mine.type == 'NPC' and not exists(mine.vehicle) then
                again = true
                mine.vehicle = bringCar(mine, kept and kept.at)
                if mine.vehicle then mine.car = mine.model .. ' · ' .. (GetVehicleNumberPlateText(mine.vehicle) or '') end
            end
            if exists(mine.vehicle) and shifts[src] then
                mine.operator = src
                -- A rota vai para onde o carro esta agora, e nao para onde ele foi achado. Depois de um restart ele esta
                -- no chao: volta a ser "buscar o carro", a menos que ja estivesse no destino.
                local now = coords(mine.vehicle)
                if again then mine.loaded = mine.loaded == true and mine.drop ~= nil and dist(now, mine.drop) <= 12 end
                if dist(now, mine.pickup) > 5 then mine.pickup = now end
                store(mine)
                if mine.type == 'NPC' then TriggerClientEvent('d11_guincho:prepareNpc', src, public(mine)) end
            else
                mine.status = mine.type == 'NPC' and 'interrupted' or 'cancelled'
                mine.worker, mine.loaded = nil, nil
                if mine.type == 'Particular' then refundPrivate(mine) end
                store(mine)
                mine, callLost = nil, true
            end
        end

        push()
        if truck or mine then
            notify(src, TowText(truck and mine and 'job.recovered_all' or truck and 'job.recovered_rental' or 'job.recovered_call'), 'success')
        elseif since and not (truckLost or callLost) then
            notify(src, TowText('job.recovered_shift'))
        end
        if truckLost then notify(src, TowText('job.recovery_truck_failed'), 'error') end
        if callLost then notify(src, TowText('job.recovery_call_failed'), 'error') end
    end)
    returning[key] = nil
    if not ok then print('[d11_guincho] recovery failed: ' .. tostring(e)) end
end

AddEventHandler('whip_core:player:loaded', function(e)
    local src = type(e) == 'table' and not e.phantom and tonumber(e.source)
    if not src then return end
    -- Um instante para o personagem estar no mundo (o guincho nasce onde estava, que pode ser onde ele esta).
    CreateThread(function()
        Wait(3000)
        if GetPlayerPed(src) ~= 0 then comeBack(src) end
    end)
end)
-- Trocar de personagem tambem e sair: sem isto o plantao e o aluguel passavam para o personagem seguinte.
AddEventHandler('whip_core:player:logout', function(e)
    local src = type(e) == 'table' and not e.phantom and tonumber(e.source)
    if src then leave(src, tonumber(e.charId)) end
end)

-- Ao ligar: os chamados que estavam em andamento voltam do disco e o prazo de quem estava no meio recomeca.
CreateThread(function()
    local saved = json.decode(GetResourceKvpString('live') or '{}') or {}
    Wait(3000)   -- os carros de jogador ja estao de volta no mundo (whip_core liga antes)
    local deadline, back = GetGameTimer() + GRACE * 1000, {}
    for _, s in pairs(saved) do
        local id = tonumber(s.id)
        if id and not calls[id] and type(s.pickup) == 'table' then
            s.declined, s.operator, s.vehicle, s.tow, s.rebooted = {}, nil, nil, nil, true
            calls[id] = s
            back[#back + 1] = s
        end
    end
    for _, s in ipairs(back) do
        local held = false
        if s.type == 'NPC' then
            -- O carro do NPC nasce de novo quando o guincheiro voltar; oferta que ninguem tinha aceitado se perde.
            held = s.status == 'accepted' and s.worker ~= nil and GRACE > 0
            if not held then s.status = s.status == 'accepted' and 'interrupted' or 'expired' end
        elseif not s.owner and s.type ~= 'Particular' then
            -- Carro da rua: se sumiu com o servidor, quem encerra (e avisa o guincheiro) e o comeBack.
            s.vehicle = streetCar(s)
            held = s.status == 'accepted' and s.worker ~= nil and GRACE > 0
            if not held then
                s.status = s.type ~= 'Irregularidade' and s.vehicle and 'open' or 'cancelled'
                s.worker, s.loaded = nil, nil
            end
        else
            -- Carro de jogador: so vale se o mesmo carro (id e placa) esta no mundo.
            -- O WHIP recria um por um logo depois de ligar: espera ate 30 s pelo deste chamado.
            local car = s.vehicleId and W:GetVehicle(s.vehicleId)
            local untilAt = GetGameTimer() + 30000
            while car and not exists(car.entity) and GetGameTimer() < untilAt do
                Wait(500)
                car = W:GetVehicle(s.vehicleId)
            end
            local plate = car and tostring(car.plate or ''):match('^%s*(.-)%s*$')
            if car and plate == s.plate and exists(car.entity) then
                s.vehicle = car.entity
                held = s.status == 'accepted' and s.worker ~= nil and GRACE > 0
                if not held then
                    s.status, s.openAt = s.type == 'Irregularidade' and 'cancelled' or 'open', os.time()
                    s.worker, s.loaded = nil, nil
                end
            else
                s.status = 'cancelled'
                if s.type == 'Particular' then refundPrivate(s) end
            end
        end
        if held then awayUntil[tostring(s.worker)] = deadline end
        store(s)
    end
    booted = true
    for key in pairs(keptRentals) do awayUntil[key] = deadline end
    for key in pairs(keptShifts) do awayUntil[key] = deadline end
    -- So este resource religou: quem ja esta no servidor recebe tudo de volta agora.
    for _, s in ipairs(GetPlayers()) do
        local src = tonumber(s)
        if src and W:GetCharId(src) then comeBack(src) end
    end
    push()
end)

-- O lugar do guincho alugado e do carro do chamado vai para o disco enquanto eles andam, para o restart saber
-- onde por de volta. E o prazo de quem saiu e nao voltou vence aqui.
CreateThread(function()
    local sweepAt = 0
    while true do
        Wait(5000)
        local moved = false
        for src, r in pairs(rentals) do
            local kept = r.charId and keptRentals[tostring(r.charId)]
            local car = kept and W:GetVehicle(r.vehicleId)
            local v = car and car.entity
            if exists(v) then
                local at = coords(v)
                local inside = GetVehiclePedIsIn(GetPlayerPed(src), false) == v
                if not kept.at or dist(kept.at, at) > 0.5 or math.abs((kept.at.h or 0.0) - at.h) > 5.0 or (kept.inside == true) ~= inside then
                    kept.at, kept.inside, moved = at, inside, true
                end
            end
        end
        if moved then keepRentals() end
        moved = false
        for _, c in pairs(calls) do
            if c.status == 'accepted' and exists(c.vehicle) and not c.rebooted then   -- (ainda nao foi para o lugar certo)
                local at = coords(c.vehicle)
                if not c.at or dist(c.at, at) > 0.5 then c.at, moved = at, true end
            end
        end
        if moved then saveLive() end

        if GetGameTimer() >= sweepAt then
            sweepAt = GetGameTimer() + 30000
            for key, untilAt in pairs(awayUntil) do
                if GetGameTimer() > untilAt and not sourceOf(tonumber(key)) then expire(key) end
            end
        end
    end
end)

-- ---------------------------------------------------------------- creator (/guinchocreator)

local KINDS = { rental = true, spawn = true, ['return'] = true, drop = true, lookup = true }

-- Calibracoes de guincho feitas no painel (aba Veiculos): KVP 'profiles' = { [modelo] = perfil }, instaladas por cima
-- das de shared/initial-profiles.lua aqui e em cada cliente (acao 'profiles' do d11_guincho:act + evento ao salvar).
local savedProfiles = json.decode(GetResourceKvpString('profiles') or '{}') or {}
for name, p in pairs(savedProfiles) do if not TowPilot.installProfile(name, p) then savedProfiles[name] = nil end end

local function number(n) return type(n) == 'number' and n == n and math.abs(n) < 20000 end
local function place(data)
    if not number(data.x) or not number(data.y) or not number(data.z) then return nil end
    return { x = data.x + 0.0, y = data.y + 0.0, z = data.z + 0.0, h = number(data.h) and (data.h % 360.0) or 0.0 }
end
local function changed()
    savePoints()
    TriggerClientEvent('d11_guincho:points', -1, points)
    return { ok = true, points = points }
end
local function linkSpawn(p, spawn)
    p.spawn = math.tointeger(tonumber(spawn))
    return p.spawn and points[p.spawn] and points[p.spawn].kind == 'spawn'
end

local function profileList()
    local out = {}
    for name, p in pairs(TowProfiles) do
        if name ~= 'onx_towstorm' or savedProfiles[name] then
            out[#out + 1] = { model = name, saved = savedProfiles[name] ~= nil, initial = TowInitialProfiles[name] ~= nil,
                boneCount = p.boneCount, bone = p.bone, maxWidth = p.maxWidth, maxLength = p.maxLength }
        end
    end
    table.sort(out, function(a, b) return a.model < b.model end)
    return out
end

local function creator(src, data)
    if not isAdmin(src) then return err(TowText('job.no_creator_perm')) end
    if type(data) ~= 'table' then return err(TowText('job.bad_data')) end
    local action = data.action
    if action == 'list' then return { ok = true, points = points, profiles = profileList() } end
    if action == 'npc' then return requestNpc(src, true) end
    local index = math.tointeger(tonumber(data.index))
    if action == 'remove' then
        if not index or not points[index] then return err(TowText('job.no_such_point')) end
        for i, p in ipairs(points) do
            if p.kind == 'rental' and p.spawn == index then return err(TowText('job.point_linked', i, p.label or '?')) end
        end
        table.remove(points, index)
        for _, p in ipairs(points) do if p.kind == 'rental' and (p.spawn or 0) > index then p.spawn = p.spawn - 1 end end
        return changed()
    end
    if action == 'move' then
        local p, at = index and points[index], place(data)
        if not p or not at then return err(TowText('job.bad_position')) end
        p.x, p.y, p.z, p.h = at.x, at.y, at.z, at.h
        return changed()
    end
    if action == 'edit' then
        local p = index and points[index]
        if not p or not text(data.label, 2, 60) then return err(TowText('job.name_length')) end
        if p.kind == 'rental' and not linkSpawn(p, data.spawn) then return err(TowText('job.pick_spawn')) end
        p.label = data.label
        return changed()
    end
    if action == 'add' then
        local p = place(data)
        if not KINDS[data.kind] or not text(data.label, 2, 60) or not p then return err(TowText('job.bad_point')) end
        if #points >= 128 then return err(TowText('job.point_limit')) end
        p.kind, p.label = data.kind, data.label
        if p.kind == 'rental' and not linkSpawn(p, data.spawn) then return err(TowText('job.spawn_first')) end
        points[#points + 1] = p
        return changed()
    end
    if action == 'profileSave' then
        local name = data.model
        if type(name) ~= 'string' or not TowPilot.installProfile(name, data.profile) then return err(TowText('job.bad_profile')) end
        savedProfiles[name] = data.profile
        SetResourceKvp('profiles', json.encode(savedProfiles))
        TriggerClientEvent('d11_guincho:profile', -1, name, data.profile)
        print(('[d11_guincho] tow truck profile %s calibrated by %s'):format(name, GetPlayerName(src) or src))
        return { ok = true, profiles = profileList() }
    end
    if action == 'profileReset' then
        local name = data.model
        if type(name) ~= 'string' or not savedProfiles[name] then return err(TowText('job.no_saved_profile')) end
        savedProfiles[name] = nil
        SetResourceKvp('profiles', json.encode(savedProfiles))
        local initial = TowInitialProfiles[name]
        if initial then TowPilot.installProfile(name, initial) else TowProfiles[name] = nil end
        TriggerClientEvent('d11_guincho:profile', -1, name, initial or false)
        return { ok = true, profiles = profileList() }
    end
    return err(TowText('job.bad_action'))
end

-- ---------------------------------------------------------------- app D11 Tow (celular): estado da VPS (tow:action state)

local function phoneState(src)
    local cid = W:GetCharId(src)
    local day = os.date('*t')
    day.hour, day.min, day.sec = 0, 0, 0
    local today, earned, completed, history = os.time(day), 0, 0, {}
    for _, r in pairs(records) do
        if r.worker == cid and r.status == 'completed' and (r.created or 0) >= today then
            completed = completed + 1
            if r.payment == 'paid' then earned = earned + (r.pay or 0) end
        end
        if r.owner == cid and (r.type == 'Irregularidade' or r.type == 'Polícia') and r.status ~= 'cancelled' then
            history[#history + 1] = { id = r.id, status = r.status == 'completed' and TowText('job.status_yard') or r.status == 'impound_review' and TowText('job.status_review') or TowText('job.status_transport'), car = r.car or r.plate,
                description = r.description, photo = r.photo, drop = r.status == 'completed' and r.drop or nil }
        end
    end
    table.sort(history, function(a, b) return a.id > b.id end)
    local list, mine = {}, active(src)
    if shifts[src] then
        for _, c in pairs(calls) do
            if c == mine or (c.status == 'open' and c.bucket == GetPlayerRoutingBucket(src) and not c.declined[src]) then list[#list + 1] = public(c) end
        end
        table.sort(list, function(a, b) return a.id > b.id end)
    end
    local request
    for _, c in pairs(calls) do
        if c.requesterCid == cid and (c.status == 'open' or c.status == 'accepted') then request = public(c) end
    end
    local kinds = {}
    for i, p in ipairs(points) do kinds[i] = { kind = p.kind, label = p.label } end
    local rental = rentalOf(src)
    local label
    if rental then for i, m in ipairs(C.models) do if m == rental.model then label = C.modelLabels[i] end end end
    return { ok = true, onDuty = shifts[src] ~= nil, photoRequired = photoRequired(), earned = earned, completed = completed, rental = rental and { model = label or rental.model } or nil,
        active = mine and public(mine) or nil, calls = list, points = kinds, history = history, privatePrice = C.privateReward, request = request,
        position = coords(GetPlayerPed(src)) }
end

local function gpsPoint(src, data)
    if data.point then
        local p = points[tonumber(data.point)]
        return p and (p.kind == 'rental' or p.kind == 'lookup' or p.kind == 'drop') and p or nil
    end
    local id = tonumber(data.id)
    local c = calls[id]
    if c and (c.operator == src or (shifts[src] and c.status == 'open')) then return data.destination and c.drop or c.pickup end
    local r = records[tostring(id)]
    if r and r.owner == W:GetCharId(src) and r.status == 'completed' then return r.drop end
end

-- ---------------------------------------------------------------- relé do whip_phone
-- O app no whip_phone roda dentro da página dele, que não alcança os NUI callbacks deste resource. O app.request('app')
-- dele chega aqui, vai ao cliente do próprio jogador (que tem o GPS, os veículos por perto e chama d11_guincho:act com
-- as mesmas regras do qs-smartphone) e a resposta volta como resultado do callback.
local relay, relaySeq = {}, 0
RegisterNetEvent('d11_guincho:appReply', function(id, result)
    local r = relay[id]
    if not r or r.src ~= source then return end
    relay[id] = nil
    r.p:resolve(type(result) == 'table' and result or { ok = false })
end)
AddEventHandler('playerDropped', function()
    for id, r in pairs(relay) do if r.src == source then relay[id] = nil r.p:resolve({ ok = false }) end end
end)

Whip.register(function()
    Whip.core:SecureCallback('d11_guincho:app', { rateLimit = 100, burst = 10, params = { { 'args', 'any' } } },
        function(src, _, args)
            if type(args) ~= 'table' or type(args.action) ~= 'string' or #args.action > 20 then return err(TowText('job.bad_data')) end
            local open = 0
            for _, r in pairs(relay) do if r.src == src then open = open + 1 end end
            if open >= 8 then return err(TowText('job.too_many')) end
            relaySeq = relaySeq + 1
            local id, p = relaySeq, promise.new()
            relay[id] = { src = src, p = p }
            TriggerClientEvent('d11_guincho:app', src, id, args)
            SetTimeout(10000, function()
                if relay[id] then relay[id] = nil p:resolve(err(TowText('job.service_down'))) end
            end)
            return Citizen.Await(p)
        end)
end)

-- ---------------------------------------------------------------- registro

Whip.register(function()
    Whip.core:SecureCallback('d11_guincho:act', { rateLimit = 250, burst = 3, params = { { 'action', 'key', 20 }, { 'data', 'any' } } },
        function(src, _, action, data)
            data = type(data) == 'table' and data or {}
            if action == 'points' then return { ok = true, points = points } end
            if action == 'profiles' then return { ok = true, profiles = savedProfiles } end
            if action == 'duty' then return duty(src) end
            if action == 'central' then return central(src) end
            if action == 'state' then return phoneState(src) end
            if action == 'gps' then
                local p = gpsPoint(src, data)
                return p and { ok = true, x = p.x, y = p.y } or err(TowText('job.no_destination'))
            end
            if action == 'private' then return privateRequest(src, data) end
            if action == 'cancelRequest' then return cancelRequest(src, data.id) end
            if action == 'police' then return removal(src, data, true) end
            if action == 'report' then return removal(src, data, false) end
            if action == 'destination' then return destination(src, data) end
            if action == 'rent' then return rent(src, data) end
            if action == 'return' then return giveBack(src) end
            if not shifts[src] then return err(TowText('job.clock_on')) end
            if action == 'accept' then return accept(src, data.id) end
            if action == 'decline' then
                local c = calls[tonumber(data.id)]
                if c then c.declined[src] = true push() end
                return { ok = true }
            end
            if action == 'cancel' then return cancel(src) end
            return err(TowText('job.bad_action'))
        end)
    Whip.core:SecureCallback('d11_guincho:creator', { rateLimit = 300, params = { { 'data', 'any' } } },
        function(src, _, data) return creator(src, data) end)
    Whip.core:SecureEvent('d11_guincho:repair', { rateLimit = 2000, params = { { 'id', 'id' } } },
        function(src, _, id) return repair(src, id) end)
end)

AddEventHandler('playerDropped', function()
    local src = source   -- leave() dispara outros eventos, e eles trocam o 'source' global
    leave(src)
    lookupAt[src] = nil
end)
AddEventHandler('onResourceStop', function(name)
    if name ~= R then return end
    if GRACE == 0 then
        for src in pairs(rentals) do endRental(src, true) end
        for _, c in pairs(calls) do if c.status == 'open' or c.status == 'accepted' then deleteNpc(c) end end
        return
    end
    -- Nada e encerrado: o aluguel e o chamado estao gravados e voltam quando o resource (ou o servidor) religar.
    -- So a ultima posicao e gravada, e o carro do NPC sai do mundo (ele nasce de novo na volta).
    for _, r in pairs(rentals) do
        local kept = r.charId and keptRentals[tostring(r.charId)]
        local ok, car = pcall(function() return W:GetVehicle(r.vehicleId) end)
        if kept and ok and car and exists(car.entity) then kept.at = coords(car.entity) end
    end
    keepRentals()
    for _, c in pairs(calls) do
        if c.status == 'accepted' and exists(c.vehicle) and not c.rebooted then c.at = coords(c.vehicle) end
    end
    saveLive()
    for _, c in pairs(calls) do
        if LIVE[c.status] and c.type == 'NPC' and exists(c.vehicle) and not occupied(c.vehicle) then DeleteEntity(c.vehicle) end
    end
end)

-- Gerador de chamados: a cada 2-4 min, para um guincheiro livre; ofertas abertas expiram em 10 min.
CreateThread(function()
    while true do
        Wait(math.random(C.npcIntervalMin, C.npcIntervalMax) * 1000)
        local count = 0
        for _, c in pairs(calls) do
            if c.status == 'open' then
                if os.time() - (c.openAt or c.created) > 600 then
                    c.status = 'expired'
                    if c.type == 'Particular' then refundPrivate(c) end   -- ninguem atendeu: o dinheiro reservado volta
                    store(c)
                else count = count + 1 end
            end
        end
        local available = {}
        for src in pairs(shifts) do if not active(src) then available[#available + 1] = src end end
        if #available > 0 and count < 3 and hasPoint('drop') then requestNpc(available[math.random(#available)]) end
        push()
    end
end)

-- Carga travada no guincho = transportando; no destino a entrega conclui sozinha.
CreateThread(function()
    while true do
        Wait(1000)
        for src in pairs(shifts) do
            local c = active(src)
            if c and not c.loaded then
                local op = exports.d11_guincho:GetOperation(src)
                if op and op.phase == 'locked' and entity(op.target) == c.vehicle and same(src, entity(op.tow)) then
                    c.loaded, c.tow = true, op.tow
                    push()
                end
            end
            if c and c.loaded and not locks[src] and GetGameTimer() >= (c.retryAt or 0) and not deliveryError(src, c) then
                locks[src] = true
                local ok, e = pcall(function()
                    if c.type == 'Polícia' or c.type == 'Irregularidade' then
                        if not impound(c) then
                            -- Nunca encerrar aqui: o guincheiro perdia o chamado da tela e o pagamento.
                            c.retryAt = GetGameTimer() + 10000
                            if not c.yardWarned then c.yardWarned = true notify(src, TowText('job.yard_unconfirmed'), 'error') end
                            return
                        end
                    end
                    finish(src, c, c.reward or C.reward)
                    deleteNpc(c)
                end)
                locks[src] = nil
                if not ok then print('[d11_guincho] automatic completion failed: ' .. tostring(e)) end
            end
        end
    end
end)

local function forceNpc(src)
    if src == 0 or not isAdmin(src) then return end
    local r = requestNpc(src, true)
    notify(src, r.ok and TowText('job.searching_road') or r.error, r.ok and 'info' or 'error')
end

RegisterCommand('townpc', forceNpc, false)
RegisterCommand('guinchonpc', forceNpc, false)   -- apelido pt (pt alias)
