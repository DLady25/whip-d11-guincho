-- d11_guincho (cliente): trabalho de guincheiro (G2). Port do d12-towjob/client.lua (VPS, fd4664fa5) sobre o WHIP:
-- atendente do aluguel (opcao por modelo), devolucao, plantao no F1, o painel de chamado da VPS (dispatch, G3) com
-- [Y]/[N]/[G]/[H]/[F6], o balcao de consulta (central de 4 abas, G3), rota, reparo com kit no capo, previa do carro no destino e o creator.
local W = exports.whip_core
local C = TowJobConfig
local GROUP = 'guincho_job'
local points, job = {}, { onDuty = false }
local attendants, blips, routeBlip, ghost = {}, {}, nil, 0
local bays = {}   -- vagas de devolucao: { p = ponto 'return', index, k = cantos no chao, mid }

local function say(msg, kind) W:Notify(msg, kind or 'info', 6000) end
local function act(action, data)
    local r = W:Callback('d11_guincho:act', action, data or {})
    if type(r) ~= 'table' then r = { ok = false, error = TowText('client.service_down') } end
    if not r.ok and r.error then say(r.error, 'error') end
    return r
end

local function waitEntity(net)
    local untilAt = GetGameTimer() + 10000
    while not NetworkDoesEntityExistWithNetworkId(net) and GetGameTimer() < untilAt do Wait(100) end
    return NetworkDoesEntityExistWithNetworkId(net) and NetworkGetEntityFromNetworkId(net) or 0
end

-- ---------------------------------------------------------------- pontos: aluguel, devolucao, plantao

local function clearPoints()
    pcall(function() W:RemoveActionGroup(GROUP) end)
    for _, a in pairs(attendants) do if a.ped and DoesEntityExist(a.ped) then DeleteEntity(a.ped) end end
    for _, b in ipairs(blips) do RemoveBlip(b) end
    attendants, blips, bays = {}, {}, {}
end

-- ---------------------------------------------------------------- vaga de devolucao (so com guincho alugado)

-- Retangulo no chao do tamanho do guincho (TowJobConfig.returnBay, shared/bay.lua), na cor do tema D12 (#009CE4);
-- fica claro (#EBF2ED) quando o guincho esta dentro. O prompt "Devolver guincho" fica deitado no chao, do lado do
-- motorista, fora da vaga, pequeno como o da porta do carro (sem scale).
local BAY_BLUE, BAY_IN = { 0, 156, 228 }, { 235, 242, 237 }
local BAY_LINE = 0.09     -- grossura da linha (m)
local BAY_LEG = 1.15      -- comprimento de cada perna do canto (m)
local BAY_GAP = 0.4       -- folga entre o canto e o traco da frente (m)

local function groundAt(x, y, z)
    local ok, g = GetGroundZFor_3dCoord(x, y, z + 2.0, false)
    return ok and g or nil
end

local function poly(a, b, c, d, col, al)
    DrawPoly(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, col[1], col[2], col[3], al)
    DrawPoly(c.x, c.y, c.z, b.x, b.y, b.z, a.x, a.y, a.z, col[1], col[2], col[3], al)
    DrawPoly(a.x, a.y, a.z, c.x, c.y, c.z, d.x, d.y, d.z, col[1], col[2], col[3], al)
    DrawPoly(d.x, d.y, d.z, c.x, c.y, c.z, a.x, a.y, a.z, col[1], col[2], col[3], al)
end

local function lerp(a, b, t) return vector3(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t) end

-- Uma borda da vaga como faixa: de a ate b, com `w` m de grossura para dentro (perpendicular a borda, para o centro).
local function edge(a, b, mid, w, col, al)
    local dx, dy = b.x - a.x, b.y - a.y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.001 then return end
    local nx, ny = -dy / len, dx / len
    if (mid.x - a.x) * nx + (mid.y - a.y) * ny < 0 then nx, ny = -nx, -ny end
    poly(a, b, vector3(b.x + nx * w, b.y + ny * w, b.z), vector3(a.x + nx * w, a.y + ny * w, a.z), col, al)
end

-- Uma perna do canto: sai de `a` na direcao de `b`, so os primeiros BAY_LEG metros.
local function leg(a, b, mid, col, al)
    local len = #(vector3(b.x, b.y, 0.0) - vector3(a.x, a.y, 0.0))
    if len < 0.01 then return end
    edge(a, lerp(a, b, math.min(BAY_LEG / len, 0.5)), mid, BAY_LINE, col, al)
end

-- Traco de vaga de estacionamento: quatro cantos em L e um traco curto na frente, que mostra para onde
-- o guincho olha. Sem preenchimento nem seta (o desenho antigo somava os dois e poluia o chao); o fundo
-- so aparece, bem fraco, com o guincho ja dentro, e ai a vaga inteira fica clara.
local function drawBay(bay, inside)
    local k = bay.k   -- cantos com z do chao: traseira-esq, traseira-dir, frente-dir, frente-esq
    local col = inside and BAY_IN or BAY_BLUE
    local mid = bay.mid
    if inside then poly(k[1], k[2], k[3], k[4], col, 22) end
    local viz = { { 1, 2, 4 }, { 2, 1, 3 }, { 3, 2, 4 }, { 4, 3, 1 } }   -- canto e seus dois vizinhos
    for _, v in ipairs(viz) do
        leg(k[v[1]], k[v[2]], mid, col, 225)
        leg(k[v[1]], k[v[3]], mid, col, 225)
    end
    -- traco da frente, entre as pernas dos dois cantos da frente
    local frente = #(vector3(k[4].x, k[4].y, 0.0) - vector3(k[3].x, k[3].y, 0.0))
    if frente > (BAY_LEG + BAY_GAP) * 2.2 then
        local tt = (BAY_LEG + BAY_GAP) / frente
        edge(lerp(k[3], k[4], tt), lerp(k[4], k[3], tt), mid, BAY_LINE, col, 235)
    end
end

-- Chao da vaga e prompt: uma vez, quando o jogador chega perto (colisao carregada).
-- Ha um guincho nosso, vazio, parado dentro desta vaga? (o jogador esta fora dele para devolver)
local function parkedInBay(bay)
    for _, v in ipairs(GetGamePool('CVehicle')) do
        local model = GetEntityModel(v)
        for _, m in ipairs(C.models) do
            if joaat(m) == model and IsVehicleSeatFree(v, -1) then
                local c = GetEntityCoords(v)
                if TowBay.inside(bay.p, c.x, c.y, c.z, GetEntityHeading(v)) then return true end
            end
        end
    end
    return false
end

local function prepareBay(bay)
    local p = bay.p
    local k = {}
    for i, c in ipairs(TowBay.corners(p)) do
        local g = groundAt(c.x, c.y, p.z)
        if not g then return false end
        k[i] = vector3(c.x, c.y, g + 0.03)
    end
    local px, py = TowBay.promptSpot(p)
    local pg = groundAt(px, py, p.z)
    if not pg then return false end
    bay.k = k
    bay.mid = vector3((k[1].x + k[3].x) * 0.5, (k[1].y + k[3].y) * 0.5, (k[1].z + k[3].z) * 0.5)
    W:AddAction({ id = 'return:' .. bay.index, group = GROUP, icon = 'car', label = TowText('client.return_bay'), require = { vehicle = 'out' },
        -- Em pe, na altura do peito: deitado no chao ficava ilegivel. O lugar e o mesmo de antes
        -- (fora da linha, do lado do motorista), e sem heading ele se vira para a camera.
        at = { coords = vector3(px, py, pg + 1.05) },
        -- Tambem aparece sem aluguel no nome do jogador quando ha um guincho nosso parado na vaga:
        -- e assim que se recolhe um guincho orfao, de um aluguel cujo registro se perdeu.
        canInteract = function() return job.rental ~= nil or parkedInBay(bay) end,
        onSelect = function()
            local r = act('return')
            if r.ok then
                say(r.warning or TowText('client.returned', C.deposit),
                    r.warning and 'info' or 'success')
            end
        end })
    return true
end

local function rentedTruckInside(bay)
    local v = GetVehiclePedIsIn(PlayerPedId(), true)
    if v == 0 or not DoesEntityExist(v) then return false end
    local model = GetEntityModel(v)
    local ours = false
    for _, m in ipairs(C.models) do if joaat(m) == model then ours = true break end end
    if not ours then return false end
    local c = GetEntityCoords(v)
    return TowBay.inside(bay.p, c.x, c.y, c.z, GetEntityHeading(v))
end

-- Quando a vaga aparece no chao. Antes era so com guincho alugado, e quem estava de plantao ou num
-- guincho da empresa (no D11 o guincho nao e alugado) chegava na base sem ver onde parar.
local function showBays()
    if job.rental or job.onDuty then return true end
    local v = GetVehiclePedIsIn(PlayerPedId(), false)
    if v == 0 then return false end
    local model = GetEntityModel(v)
    for _, m in ipairs(C.models) do
        if joaat(m) == model then return true end
    end
    return false
end

CreateThread(function()
    local see = (C.returnBay and C.returnBay.see) or 35.0
    while true do
        local wait = 1000
        if showBays() then
            local pos = GetEntityCoords(PlayerPedId())
            for _, bay in ipairs(bays) do
                local p = bay.p
                if #(pos - vector3(p.x, p.y, p.z)) < see and (bay.k or prepareBay(bay)) then
                    wait = 0
                    drawBay(bay, rentedTruckInside(bay))
                end
            end
        end
        Wait(wait)
    end
end)

-- Tela de aluguel da VPS (d12-towjob-dispatch ui/rental.js): foto de cada guincho (Evolent Studio), custo e caucao.
local rentalBase, rentalBusy = nil, false

local function closeRental()
    if not rentalBase then return end
    rentalBase = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'rental', open = false })
end

local function openRental(index, p)
    if rentalBusy then return end
    rentalBase = index
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'rental', open = true, label = p.label, models = C.modelLabels, rent = C.rental, deposit = C.deposit, t = TowUi('rental'), locale = TowText('ui.rental.locale'), currency = TowText('ui.rental.currency') })
end

RegisterNUICallback('rentalClose', function(_, cb) closeRental() cb({ ok = true }) end)
RegisterNUICallback('rentalConfirm', function(data, cb)
    if not rentalBase or rentalBusy or type(data) ~= 'table' or type(data.model) ~= 'number' then return cb({ ok = false, error = TowText('client.rental_down') }) end
    rentalBusy = true
    local r = W:Callback('d11_guincho:act', 'rent', { base = rentalBase, model = data.model })
    rentalBusy = false
    if type(r) == 'table' and r.ok then
        closeRental()
        say(TowText('client.rental_done'), 'success')
    end
    cb(type(r) == 'table' and r or { ok = false, error = TowText('client.rental_unconfirmed') })
end)

-- Balcao "Informacoes" (central da VPS, ui/lookup.js): coordenadas viram rua/zona aqui; a NUI nao recebe posicoes.
local lookupItems = nil
local function closeLookup()
    if not lookupItems then return end
    lookupItems = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'lookup', open = false })
end
local function zoneAt(p) return GetLabelText(GetNameOfZone(p.x, p.y, p.z)) end
local function streetAt(p)
    local street, cross = GetStreetNameAtCoord(p.x, p.y, p.z)
    return GetStreetNameFromHashKey(street) .. (cross ~= 0 and ' / ' .. GetStreetNameFromHashKey(cross) or '') .. ', ' .. zoneAt(p)
end
local function place(list, key, field, fn) for _, item in ipairs(list or {}) do local p = item[key] if p then item[field] = fn(p) end item[key] = nil end end
local function openLookup()
    if rentalBase or lookupItems then return end
    local r = act('central')
    if not r.ok then return end
    lookupItems = {}
    for _, item in ipairs(r.mine or {}) do lookupItems[item.id] = item end
    place(r.mine, 'pickup', 'from', streetAt)
    place(r.feed, 'pickup', 'from', streetAt)
    if r.team then
        place(r.team.units, 'pos', 'zone', zoneAt)
        place(r.team.queue, 'pickup', 'from', streetAt)
        local call = r.team.me.call
        if call and call.pickup then call.from = streetAt(call.pickup) call.pickup = nil end
    end
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'lookup', open = true, central = r, now = GetCloudTimeAsInt(), t = TowUi('lookup'), types = TowTypeMap() })
end
RegisterNUICallback('lookupClose', function(_, cb) closeLookup() cb({ ok = true }) end)
RegisterNUICallback('lookupGps', function(data, cb)
    -- So os patios que o servidor mandou nesta consulta; a NUI nao escolhe coordenadas.
    local item = lookupItems and type(data) == 'table' and lookupItems[tonumber(data.id)]
    local p = item and item.status == 'yard' and item.drop
    if p then SetNewWaypoint(p.x + 0.0, p.y + 0.0) say(TowText('client.yard_on_gps')) end
    cb({ ok = p ~= nil })
end)

local function buildPoints(list)
    points = type(list) == 'table' and list or {}
    clearPoints()
    for i, p in ipairs(points) do
        if p.kind == 'rental' then
            local blip = AddBlipForCoord(p.x, p.y, p.z)
            SetBlipSprite(blip, 68) SetBlipColour(blip, 5) SetBlipScale(blip, 0.8) SetBlipAsShortRange(blip, true)   -- amarelo: o 68 laranja (47) e o patio
            BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(TowText('job.rental_blip')) EndTextCommandSetBlipName(blip)
            blips[#blips + 1] = blip
            attendants[i] = { p = p, index = i }
        elseif p.kind == 'lookup' then
            attendants[i] = { p = p, index = i, lookup = true }
        elseif p.kind == 'return' then
            -- A vaga e o prompt nascem perto, com o chao carregado (thread da vaga de devolucao, abaixo).
            bays[#bays + 1] = { p = p, index = i }
        end
    end
    -- Plantao pelo F1 perto de um aluguel (ou de qualquer lugar para sair).
    W:AddAction({ id = 'duty', group = GROUP, at = { radial = 'trabalho' }, icon = 'id',
        label = function() return job.onDuty and TowText('client.duty_off_label') or TowText('client.duty_on_label') end,
        canInteract = function()
            if job.onDuty then return true end
            local pos = GetEntityCoords(PlayerPedId())
            for _, a in pairs(attendants) do if not a.lookup and #(pos - vector3(a.p.x, a.p.y, a.p.z)) < 25.0 then return true end end
            return false
        end,
        onSelect = function()
            local r = act('duty')
            if r.ok then say(r.onDuty and TowText('client.duty_on') or TowText('client.duty_off'), 'success') end
        end })
    W:AddAction({ id = 'cancel', group = GROUP, at = { radial = 'trabalho' }, icon = 'fail', label = TowText('client.cancel_label'),
        canInteract = function() return job.active ~= nil end,
        onSelect = function() if act('cancel').ok then say(TowText('client.cancelled')) end end })
end

RegisterNetEvent('d11_guincho:points', function(list) if source == 65535 then buildPoints(list) end end)

-- Atendente do aluguel: ped local a 80 m, com uma opcao por modelo.
CreateThread(function()
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for i, a in pairs(attendants) do
            local nearPoint = #(pos - vector3(a.p.x, a.p.y, a.p.z)) < 80.0
            if nearPoint and not a.ped then
                local model = joaat(a.lookup and 's_m_m_autoshop_01' or 's_m_m_autoshop_02')
                RequestModel(model)
                local deadline = GetGameTimer() + 5000
                while not HasModelLoaded(model) and GetGameTimer() < deadline do Wait(10) end
                if HasModelLoaded(model) then
                    a.ped = CreatePed(4, model, a.p.x, a.p.y, a.p.z - 1.0, a.p.h or 0.0, false, false)
                    SetModelAsNoLongerNeeded(model)
                    SetEntityInvincible(a.ped, true) FreezeEntityPosition(a.ped, true) SetBlockingOfNonTemporaryEvents(a.ped, true)
                    W:AddAction({ sizeRange = 1.1, scale = 1.32,  id = 'rental:' .. i, group = GROUP, at = { entity = a.ped, offset = vector3(0.0, 0.45, 0.25) },
                        icon = 'talk', label = a.lookup and TowText('client.lookup_label') or TowText('client.rent_label'), require = { vehicle = 'out' },
                        onSelect = function() if a.lookup then openLookup() else openRental(a.index, a.p) end end })
                end
            elseif not nearPoint and a.ped then
                if DoesEntityExist(a.ped) then DeleteEntity(a.ped) end
                a.ped = nil
            end
        end
        Wait(1000)
    end
end)

-- ---------------------------------------------------------------- oferta e chamado ativo

-- Painel do chamado (d12-towjob-dispatch ui/dispatch.js): oferta pendente ou chamado em atendimento.
local expanded, previous = true, nil
local KEYS = { accept = '+d11_guincho_aceitar', decline = '+d11_guincho_recusar', gps = '+d11_guincho_gps',
    expand = '+d11_guincho_expandir', details = '+d11_guincho_detalhes' }
local function current()
    if not job.onDuty then return nil, false end
    if job.active then return job.active, true end
    return job.offers and job.offers[1], false
end
local function renderDispatch()
    local c, accepted = current()
    local keys = {}
    for name, cmd in pairs(KEYS) do
        local binding = GetControlInstructionalButton(0, joaat(cmd) | 0x80000000, true)
        keys[name] = binding and binding:sub(1, 2) == 't_' and binding:sub(3) or '?'
    end
    local visible = c and not IsPauseMenuActive() and not IsNuiFocused() and not IsEntityDead(PlayerPedId())
    SendNUIMessage({ action = 'dispatch', call = visible and c or false, accepted = accepted, expanded = expanded, keys = keys, t = TowUi('dispatch'), types = TowTypeMap() })
end
CreateThread(function() while true do Wait(250) renderDispatch() end end)

local function setRoute(p, label)
    if routeBlip then RemoveBlip(routeBlip) routeBlip = nil end
    if not p then return end
    routeBlip = AddBlipForCoord(p.x, p.y, p.z)
    SetBlipSprite(routeBlip, 68) SetBlipColour(routeBlip, 5) SetBlipRoute(routeBlip, true) SetBlipRouteColour(routeBlip, 5)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(label) EndTextCommandSetBlipName(routeBlip)
end

local function refreshView()
    local c, accepted = current()
    local identity = c and (c.id .. ':' .. tostring(accepted)) or nil
    if identity ~= previous then expanded, previous = true, identity end
    renderDispatch()
    local a = job.active
    if a then
        if a.loaded then setRoute(a.drop, TowText('client.route_drop', a.drop and a.drop.label or ''))
        else setRoute(a.pickup, TowText('client.route_pickup', a.title)) end
    else
        setRoute(nil)
    end
end

RegisterNetEvent('d11_guincho:job', function(state)
    if source ~= 65535 then return end
    local before = job.offers and job.offers[1] and job.offers[1].id
    job = type(state) == 'table' and state or { onDuty = false }
    -- Remocao e pedido vem so com a coordenada; o card mostra o endereco, como nos chamados de NPC.
    local function address(c) if c and c.pickup and not c.pickup.label then c.pickup.label = streetAt(c.pickup) end end
    address(job.active)
    for _, c in ipairs(job.offers or {}) do address(c) end
    local now = job.offers and job.offers[1] and job.offers[1].id
    if now and now ~= before and not job.active then
        PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
        say(TowText('client.new_call', job.offers[1].title, job.offers[1].pickup and job.offers[1].pickup.label or ''))
    end
    refreshView()
end)

RegisterCommand('+d11_guincho_aceitar', function()
    local offer = job.onDuty and not job.active and job.offers and job.offers[1]
    if offer and act('accept', { id = offer.id }).ok then say(TowText('client.accepted'), 'success') end
end, false)
RegisterCommand('-d11_guincho_aceitar', function() end, false)
RegisterKeyMapping('+d11_guincho_aceitar', TowText('client.key_accept'), 'keyboard', 'Y')
RegisterCommand('+d11_guincho_recusar', function()
    local offer = job.onDuty and not job.active and job.offers and job.offers[1]
    if offer then act('decline', { id = offer.id }) end
end, false)
RegisterCommand('-d11_guincho_recusar', function() end, false)
RegisterKeyMapping('+d11_guincho_recusar', TowText('client.key_decline'), 'keyboard', 'N')
RegisterCommand('+d11_guincho_gps', function()
    local offer = job.onDuty and (job.active or (job.offers and job.offers[1]))
    local p = offer and ((offer.loaded and offer.drop) or offer.pickup)
    if p then SetNewWaypoint(p.x, p.y) say(TowText('client.gps_set')) end
end, false)
RegisterCommand('-d11_guincho_gps', function() end, false)
RegisterKeyMapping('+d11_guincho_gps', TowText('client.key_gps'), 'keyboard', 'G')
RegisterCommand('+d11_guincho_expandir', function()
    if job.onDuty and job.active then expanded = not expanded renderDispatch() end
end, false)
RegisterCommand('-d11_guincho_expandir', function() end, false)
RegisterKeyMapping('+d11_guincho_expandir', TowText('client.key_expand'), 'keyboard', 'H')
-- Detalhes do chamado no app D11 Tow do celular (client/app.lua).
RegisterCommand('+d11_guincho_detalhes', function()
    if job.onDuty and job.active and OpenTowApp then OpenTowApp(job.active.id) end
end, false)
RegisterCommand('-d11_guincho_detalhes', function() end, false)
RegisterKeyMapping('+d11_guincho_detalhes', TowText('client.key_details'), 'keyboard', 'F6')

RegisterNetEvent('d11_guincho:prepareNpc', function(call)
    if source ~= 65535 then return end
    while not NetworkDoesEntityExistWithNetworkId(call.vehicle) do
        Wait(2000)
        if not job.active or job.active.id ~= call.id then return end
    end
    local v = waitEntity(call.vehicle)
    if v ~= 0 then
        SetVehicleEngineHealth(v, (call.engine or 150) + 0.0) SetVehicleBodyHealth(v, (call.body or 950) + 0.0)
        SetVehicleUndriveable(v, true) SetVehicleDoorsLocked(v, 1)
    end
end)

-- Guincho alugado recuperado (queda ou restart): fica marcado no mapa ate o jogador chegar nele. `seat`: ele estava
-- dirigindo quando o servidor reiniciou e o guincho nasceu de novo no mesmo lugar, entao volta para o volante.
local truckBlip
RegisterNetEvent('d11_guincho:recovered', function(data)
    if source ~= 65535 or type(data) ~= 'table' then return end
    if truckBlip then RemoveBlip(truckBlip) truckBlip = nil end
    local v = data.net and waitEntity(data.net) or 0
    local ped = PlayerPedId()
    if v ~= 0 and data.seat and not IsPedInAnyVehicle(ped, false) and #(GetEntityCoords(ped) - GetEntityCoords(v)) < 10.0
        and IsVehicleSeatFree(v, -1) then
        TaskWarpPedIntoVehicle(ped, v, -1)
        return
    end
    if not data.x then return end
    local blip = AddBlipForCoord(data.x + 0.0, data.y + 0.0, data.z + 0.0)
    truckBlip = blip
    SetBlipSprite(blip, 68) SetBlipColour(blip, 5) SetBlipScale(blip, 0.9)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(TowText('client.truck_blip')) EndTextCommandSetBlipName(blip)
    CreateThread(function()
        local untilAt = GetGameTimer() + 600000
        while truckBlip == blip and GetGameTimer() < untilAt do
            Wait(1000)
            if #(GetEntityCoords(PlayerPedId()) - vector3(data.x + 0.0, data.y + 0.0, data.z + 0.0)) < 15.0 then break end
        end
        if truckBlip == blip then RemoveBlip(blip) truckBlip = nil end
    end)
end)

RegisterNetEvent('d11_guincho:repaired', function(net)
    if source ~= 65535 then return end
    local v = waitEntity(net)
    if v ~= 0 then SetVehicleFixed(v) SetVehicleUndriveable(v, false) end
end)

-- Previa translucida do carro no destino (a VPS trocou o circulo pela previa): perto da entrega, com a carga.
CreateThread(function()
    while true do
        local a = job.active
        local want = false
        if a and a.loaded and a.drop and (a.modelHash or a.model) then
            local pos = GetEntityCoords(PlayerPedId())
            want = #(pos - vector3(a.drop.x, a.drop.y, a.drop.z)) < 65.0
        end
        if want and #(GetEntityCoords(PlayerPedId()) - vector3(a.drop.x, a.drop.y, a.drop.z)) < 25.0 then
            TowInstruction('delivery', TowText('client.delivery_title'), TowText('client.delivery_text'))
        end
        if want and ghost == 0 then
            local model = a.modelHash or joaat(a.model)   -- remocao manda o modelo pronto; chamado de NPC manda o nome
            RequestModel(model)
            local deadline = GetGameTimer() + 5000
            while not HasModelLoaded(model) and GetGameTimer() < deadline do Wait(10) end
            if HasModelLoaded(model) then
                ghost = CreateVehicle(model, a.drop.x, a.drop.y, a.drop.z, a.drop.h or 0.0, false, false)
                SetEntityAlpha(ghost, 110, false) SetEntityCollision(ghost, false, false) FreezeEntityPosition(ghost, true)
                SetVehicleOnGroundProperly(ghost)
                SetModelAsNoLongerNeeded(model)
                say(TowText('client.delivery_say'))
            end
        elseif not want and ghost ~= 0 then
            if DoesEntityExist(ghost) then DeleteEntity(ghost) end
            ghost = 0
        end
        Wait(1000)
    end
end)

-- Reparo com kit no capo do carro do chamado (cenarios reparaveis).
Whip.register(function()
    Whip.core:AddAction({
        id = 'call_repair', at = { vehiclePart = 'hood' }, icon = 'hood_open',
        label = C.repairItem and TowText('client.repair_kit_label') or TowText('client.repair_label'),
        require = { vehicle = 'out', item = C.repairItem },
        canInteract = function(ctx)
            local a = job.active
            if not a or a.repairable == false or a.loaded or not a.vehicle or not ctx or not ctx.entity then return false end
            return NetworkGetEntityIsNetworked(ctx.entity) and NetworkGetNetworkIdFromEntity(ctx.entity) == a.vehicle
        end,
        onSelect = function() if job.active then TriggerServerEvent('d11_guincho:repair', job.active.id) end end,
    })
    -- G4: policial em servico pede a remocao do carro (regras da base antiga, d12-towjob): o guincheiro de plantao atende;
    -- sem ninguem, ou escolhendo apreensao direta, o carro vai para o patio na hora. Ao chegar vira apreensao no MDT.
    -- Fica na lista do carro do WHIP, so na frente (capo) e atras (porta-malas).
    local function policeCan(ctx)
        if not ctx or not ctx.entity or not NetworkGetEntityIsNetworked(ctx.entity) then return false end
        -- So em carro parado e sem motorista.
        if GetPedInVehicleSeat(ctx.entity, -1) ~= 0 or GetEntitySpeed(ctx.entity) > 1.0 then return false end
        for _, job in ipairs(C.policeJobs) do if W:IsPlayerClockedOn(job) == true then return true end end
        return false
    end
    local function policeTow(ctx)
        local net = NetworkGetNetworkIdFromEntity(ctx.entity)
        CreateThread(function()
            local input = W:Input(TowText('client.police_input'), {
                { label = TowText('client.police_reason'), type = 'text', required = true },
                { label = TowText('client.police_target'), type = 'select', required = true, options = {
                    { label = TowText('client.police_call'), value = 'call' },
                    { label = TowText('client.police_force'), value = 'force' } } },
            })
            if not input then return end
            local r = act('police', { vehicle = net, description = input[1], force = input[2] == 'force' })
            if r.ok then say(r.impounded and TowText('client.police_impounded') or TowText('client.police_logged'), 'success') end
        end)
    end
    for _, part in ipairs({ 'hood', 'trunk' }) do
        Whip.core:AddAction({
            id = 'police_tow_' .. part, at = { vehiclePart = part }, icon = 'car', label = TowText('client.police_label'),
            require = { job = C.policeJobs, onDuty = true },
            canInteract = policeCan, onSelect = policeTow,
        })
    end
    -- Os pontos (e o blip do aluguel) ate virem: um pedido so falhava no carregamento e o blip nunca aparecia.
    CreateThread(function()
        -- So depois de o personagem carregar: antes disso o whip_core recusa ("No player session") e, com mais de
        -- 2 min na selecao de personagem, as 24 tentativas acabavam e o blip nunca era criado.
        while not exports.whip_core:IsPlayerLoaded() do Wait(1000) end
        for _ = 1, 24 do
            local r = W:Callback('d11_guincho:act', 'points', {})
            if type(r) == 'table' and r.ok then buildPoints(r.points) return end
            Wait(5000)
        end
        print('[d11_guincho] no points from the server: rental blip not created')
    end)
end)

-- ---------------------------------------------------------------- busca de via (NPC)

local function roadsideSpot(node, heading)
    local ok, side = (GetPositionBySideOfRoad or GetPointOnRoadSide)(node.x, node.y, node.z, 0)
    if not ok then return nil end
    local dx, dy = side.x - node.x, side.y - node.y
    local length = math.sqrt(dx * dx + dy * dy)
    if length < 1.5 or length > 35 then return nil end
    local angle = math.rad(heading)
    local rx, ry = math.cos(angle), math.sin(angle)
    local fx, fy = -ry, rx
    for _, margin in ipairs({ 1.5, 2.5, 3.5 }) do
        local x, y = side.x + dx / length * margin, side.y + dy / length * margin
        local grounded, z = GetGroundZFor_3dCoord(x, y, side.z + 4.0, false)
        z = grounded and z or side.z
        local water, height = GetWaterHeight(x, y, z + 2.0)
        local clear = math.abs(z - node.z) < 2.0 and not (water and height >= z - 0.2) and GetInteriorAtCoords(x, y, z) == 0
            and not IsPositionOccupied(x, y, z, 3.5, false, true, true, false, false, 0, false)
        for _, forward in ipairs({ -2.6, 0, 2.6 }) do
            for _, right in ipairs({ -1.1, 0, 1.1 }) do
                if IsPointOnRoad(x + fx * forward + rx * right, y + fy * forward + ry * right, z, 0) then clear = false end
            end
        end
        if clear then return vector3(x, y, z) end
    end
end

RegisterNetEvent('d11_guincho:findNpcRoad', function(id, seed)
    if source ~= 65535 then return end
    for attempt = 1, 24 do
        local angle = math.random() * math.pi * 2
        local radius = attempt == 1 and 0 or math.random(20, 180)
        local found, node, heading = GetClosestVehicleNodeWithHeading(seed.x + math.cos(angle) * radius, seed.y + math.sin(angle) * radius, seed.z, 1, 3.0, 0)
        local spot = found and roadsideSpot(node, heading)
        if spot and #(spot - GetEntityCoords(PlayerPedId())) > 300 and math.sqrt((spot.x - seed.x) ^ 2 + (spot.y - seed.y) ^ 2) < 250
            and not IsAnyVehicleNearPoint(spot.x, spot.y, spot.z, 12.0) then
            local street = GetStreetNameAtCoord(spot.x, spot.y, spot.z)
            TriggerServerEvent('d11_guincho:npcRoad', id, { x = spot.x, y = spot.y, z = spot.z, h = heading, label = GetStreetNameFromHashKey(street) })
            return
        end
        Wait(0)
    end
    TriggerServerEvent('d11_guincho:npcRoad', id, nil)
end)

-- O /guinchocreator (painel de pontos e calibracao dos guinchos) fica em client/creator.lua.

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    clearPoints()
    setRoute(nil)
    if rentalBase then SetNuiFocus(false, false) end
    if ghost ~= 0 and DoesEntityExist(ghost) then DeleteEntity(ghost) end
    if truckBlip then RemoveBlip(truckBlip) end
    closeLookup()
    SendNUIMessage({ action = 'dispatch', call = false })
end)
