-- d11_flatbed (cliente): a prancha do caminhao.
-- A prancha e um objeto a parte (d11_flatbed_prancha), preso no caminhao; este script muda a posicao dela seguindo o
-- caminho gravado em client/caminho.lua (a animacao que o D11 fez no Blender): desliza para tras, inclina apoiada
-- na ponta do chassi e desce ate a ponta encostar no chao.
-- Por que nao e uma peca do proprio veiculo: o jogo nao move peca de veiculo add-on sozinho (testado em 2026-12-27).
-- Sincronia: o alvo (0 recolhida, 1 toda aberta) fica no state bag 'd11bed' do caminhao; cada cliente tem a SUA copia
-- da prancha e leva ela ate o alvo na mesma velocidade. Quem dirige comanda: Ctrl abre, Shift recolhe, soltou parou.
-- Outro script (o painel lateral do d11_guincho) comanda pelo export move: ai ela vai sozinha ate o fim.
local TRUCK = `d11_flatbed`
local BED = `d11_flatbed_prancha`
local KEY = 'd11bed'
local KEY_LOW = 'd11bedLow'    -- onde o caminhao estava quando a ponta encostou no chao (posto pelo servidor)
local SECONDS = 8.0           -- tempo do curso inteiro
local PATH = D11FlatbedPath
-- ponta de tras da prancha (no espaco dela): e o que encosta no chao. A medida sai 5 cm atras da borda, para o raio
-- nunca passar por dentro da propria prancha.
local TAIL = { vector3(0.0, -1.635, -0.03), vector3(-1.3, -1.635, -0.03), vector3(1.3, -1.635, -0.03) }
local CTRL_OPEN, CTRL_CLOSE = 36, 21   -- Ctrl esquerdo, Shift esquerdo (os mesmos do d11_guincho)
-- fracao do curso em que a prancha comeca a inclinar (antes disso ela so desliza)
local TILT_FROM = 1.0
for i = 2, #PATH do if PATH[i][3] > 0.01 then TILT_FROM = (i - 2) / (#PATH - 1) break end end

local beds = {}   -- [veiculo] = { obj, f, cmd, auto, localTarget, localUntil, room }
                  -- cmd: para onde EU mandei ela ir (1 abre, 0 recolhe); auto: veio do painel, vai ate o fim sozinha

--- Posicao da dobradica (y, z) e inclinacao (graus) para a fracao f do curso.
local function pose(f)
    local n = #PATH
    local x = f * (n - 1) + 1
    local i = math.floor(x)
    if i >= n then return PATH[n][1], PATH[n][2], PATH[n][3] end
    if i < 1 then return PATH[1][1], PATH[1][2], PATH[1][3] end
    local k, a, b = x - i, PATH[i], PATH[i + 1]
    return a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k
end

local function place(veh, b)
    local y, z, deg = pose(b.f)
    AttachEntityToEntity(b.obj, veh, 0, 0.0, y, z, deg, 0.0, 0.0, false, false, true, false, 2, true)
end

--- Quanto falta para a ponta da prancha encostar no chao (m). nil se nao ha chao ate 3 m abaixo dela.
local function clearance(veh, b)
    local y, z, deg = pose(b.f)
    local r = math.rad(deg)
    local c, s = math.cos(r), math.sin(r)
    local best
    for i = 1, #TAIL do
        local t = TAIL[i]
        local w = GetOffsetFromEntityInWorldCoords(veh, t.x, y + t.y * c - t.z * s, z + t.y * s + t.z * c)
        -- raio so contra o mapa (flag 1), ignorando a prancha: ela e um objeto parado e entra como mapa
        local ray = StartExpensiveSynchronousShapeTestLosProbe(w.x, w.y, w.z + 1.5, w.x, w.y, w.z - 3.0, 1, b.obj, 7)
        local _, hit, at = GetShapeTestResult(ray)
        if hit == 1 or hit == true then
            local d = w.z - at.z
            if not best or d < best then best = d end
        end
    end
    return best
end

local function published(veh)
    if not NetworkGetEntityIsNetworked(veh) then return nil end
    local v = Entity(veh).state[KEY]
    return type(v) == 'number' and v or nil
end

local function target(veh, b, now)
    if b.localUntil and now < b.localUntil then return b.localTarget end
    return published(veh) or b.localTarget or 0.0
end

local asked, warned
local function create(veh)
    if not HasModelLoaded(BED) then
        RequestModel(BED)
        asked = asked or GetGameTimer()
        if not warned and GetGameTimer() - asked > 15000 then
            warned = true
            print('[d11_flatbed] the bed model (d11_flatbed_prancha) did not load: check stream_enhanced/ and the ytyp')
        end
        return
    end
    local p = GetEntityCoords(veh)
    local obj = CreateObjectNoOffset(BED, p.x, p.y, p.z, false, false, false)
    if obj == 0 then return end
    SetEntityAsMissionEntity(obj, true, true)
    SetEntityInvincible(obj, true)
    SetEntityCollision(obj, true, true)
    SetEntityLodDist(obj, 300)
    local b = { obj = obj, f = published(veh) or 0.0 }
    beds[veh] = b
    place(veh, b)
end

local function drop(veh)
    local b = beds[veh]
    beds[veh] = nil
    if b and DoesEntityExist(b.obj) then
        DetachEntity(b.obj, false, false)
        DeleteEntity(b.obj)
    end
end

local function scan()
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        if GetEntityModel(veh) == TRUCK then
            local b = beds[veh]
            if not b then
                create(veh)
            else
                -- dentro de MLO o objeto de script nasce "na rua" e some: vai para a sala do caminhao
                local interior = GetInteriorFromEntity(veh)
                local room = interior ~= 0 and GetRoomKeyFromEntity(veh) or 0
                if room ~= b.room then
                    b.room = room
                    if interior ~= 0 then ForceRoomForEntity(b.obj, interior, room) else ClearRoomForEntity(b.obj) end
                end
                local visible = IsEntityVisible(veh)
                if visible ~= b.visible then b.visible = visible SetEntityVisible(b.obj, visible, false) end
            end
        end
    end
end

local function send(veh, b, value, onGround)
    b.localTarget, b.localUntil = value, GetGameTimer() + 1500
    if NetworkGetEntityIsNetworked(veh) then
        TriggerServerEvent('d11_flatbed:bed', NetworkGetNetworkIdFromEntity(veh), value, onGround == true)
    end
end

-- ---------------------------------------------------------------- movimento

CreateThread(function()
    local last, nextScan = GetGameTimer(), 0
    while true do
        local now = GetGameTimer()
        local dt = (now - last) / 1000.0
        last = now
        if now >= nextScan then scan() nextScan = now + 500 end
        local moving = false
        for veh, b in pairs(beds) do
            if not DoesEntityExist(veh) or not DoesEntityExist(b.obj) then
                drop(veh)
            else
                local want = target(veh, b, now)
                if math.abs(want - b.f) > 0.0005 then
                    local step = dt / SECONDS
                    b.f = b.f < want and math.min(want, b.f + step) or math.max(want, b.f - step)
                    place(veh, b)
                    moving = true
                end
            end
        end
        Wait(moving and 0 or 100)
    end
end)

-- ---------------------------------------------------------------- comando de quem dirige

--- Uma linha no F8 quando a prancha para: ajuda a conferir se a ponta chegou no chao.
local function report(veh, b)
    b.said = b.f
    local gap = clearance(veh, b)
    local _, _, deg = pose(b.f)
    print(('[d11_flatbed] bed stopped at %.0f%% (tilted %.1f degrees); tip %s off the ground'):format(
        b.f * 100, deg, gap and ('%.0f cm'):format(gap * 100) or '?'))
end

local function begin(veh, b, want, auto)
    if b.cmd ~= want then send(veh, b, want) end
    b.cmd, b.auto = want, auto
end
--- A ponta ja encostou no chao?
local function grounded(veh, b)
    local gap = clearance(veh, b)
    return gap ~= nil and gap <= 0.0
end
--- Para a prancha onde esta. Quem para e quem mediu o chao: avisa o servidor se a ponta encostou, e os outros
--- jogadores confiam nisso em vez de medir de novo no jogo deles (la o caminhao pode estar uns centimetros diferente).
local function halt(veh, b)
    b.cmd, b.auto = nil, nil
    send(veh, b, b.f, b.f >= TILT_FROM and grounded(veh, b))
    report(veh, b)
end

CreateThread(function()
    local mine   -- caminhao que eu estou comandando pelo banco
    while true do
        local busy = false
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        local b = veh ~= 0 and beds[veh] or nil
        if b and GetPedInVehicleSeat(veh, -1) == ped then
            mine, busy = veh, true
            local open, close = IsControlPressed(0, CTRL_OPEN), IsControlPressed(0, CTRL_CLOSE)
            local want
            if open and not close then want = 1.0 elseif close and not open then want = 0.0 end
            if want == 1.0 and grounded(veh, b) then want = nil end
            if want then
                begin(veh, b, want, false)   -- a tecla tira o comando do painel
            elseif b.cmd and not b.auto then
                halt(veh, b)
            end
            if b.cmd and not b.auto and b.f == b.cmd and b.said ~= b.f then report(veh, b) end
        else
            -- saiu do banco segurando a tecla: a prancha para onde esta
            local old = mine and beds[mine]
            if old and old.cmd and not old.auto then old.cmd = nil send(mine, old, old.f) end
            mine = nil
        end
        -- comandos do painel: vao ate o fim sozinhos (abrindo, ate a ponta encostar no chao)
        for v, o in pairs(beds) do
            if o.auto and DoesEntityExist(v) then
                busy = true
                if o.f == o.cmd then
                    o.cmd, o.auto = nil, nil
                    report(v, o)
                elseif o.cmd == 1.0 and o.f >= TILT_FROM and grounded(v, o) then
                    halt(v, o)
                end
            end
        end
        Wait(busy and 0 or 250)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for veh in pairs(beds) do drop(veh) end
end)

-- ---------------------------------------------------------------- para outros scripts (d11_guincho)

--- Objeto da prancha deste caminhao neste cliente (false se nao tem).
exports('bed', function(veh) local b = beds[veh] return b and b.obj or false end)
--- Fracao atual: 0 recolhida, 1 toda aberta (false se nao tem).
exports('fraction', function(veh) local b = beds[veh] return b and b.f or false end)
--- Quanto falta para a ponta encostar no chao, em metros (false se nao da para medir).
exports('clearance', function(veh) local b = beds[veh] return b and clearance(veh, b) or false end)
--- A prancha esta abaixada para carregar: fim do curso, ou parada com a ponta no chao (ate 6 cm). O d11_guincho so
--- puxa o carro com isto verdadeiro.
exports('lowered', function(veh)
    local b = beds[veh]
    if not b then return false end
    if b.f >= 0.999 then return true end
    if b.f < TILT_FROM then return false end   -- ainda so deslizou: a ponta esta na altura do chassi
    local p = GetEntityCoords(veh)
    -- Quem abaixou ja mediu: vale enquanto a prancha esta nessa posicao e o caminhao nao saiu do lugar.
    local low = NetworkGetEntityIsNetworked(veh) and Entity(veh).state[KEY_LOW] or nil
    local pub = published(veh)
    if type(low) == 'table' and pub and math.abs(pub - b.f) < 0.002
        and #(p - vector3(low.x + 0.0, low.y + 0.0, low.z + 0.0)) < 0.6 then return true end
    if b.lowF ~= b.f or not b.lowAt or #(p - b.lowAt) > 0.05 then
        local gap = clearance(veh, b)
        b.lowF, b.lowAt, b.low = b.f, p, gap ~= nil and gap <= 0.06
    end
    return b.low
end)
--- Onde a prancha esta presa no caminhao agora: y e z da dobradica e inclinacao em graus (ela fica presa no osso 0,
--- em (0, y, z), girada (graus, 0, 0)). O d11_guincho usa para prender o carro travado na mesma pose.
exports('pose', function(veh)
    local b = beds[veh]
    if not b then return false end
    return pose(b.f)
end)
--- Para onde ela esta indo: 1 abrindo, -1 recolhendo, 0 parada.
local function moving(veh, b)
    local want = target(veh, b, GetGameTimer())
    if math.abs(want - b.f) <= 0.0005 then return 0 end
    return want > b.f and 1 or -1
end
exports('moving', function(veh) local b = beds[veh] return b and moving(veh, b) or 0 end)
--- Comando de fora da cabine (painel lateral): 1 abre ate a ponta encostar no chao, -1 recolhe tudo, 0 para.
--- O servidor so aceita de quem esta a pe ao lado do caminhao parado.
exports('move', function(veh, dir)
    local b = beds[veh]
    if not b then return false end
    if dir == 0 then
        if b.cmd or moving(veh, b) ~= 0 then halt(veh, b) end
    elseif dir == 1 then
        if b.f < 1.0 and not (b.f >= TILT_FROM and grounded(veh, b)) then begin(veh, b, 1.0, true) end
    else
        if b.f > 0.0 then begin(veh, b, 0.0, true) end
    end
    return true
end)
--- Manda a prancha para 'value' (0 a 1). So vale para quem esta dirigindo ou acabou de comandar.
exports('set', function(veh, value)
    local b = beds[veh]
    if not b or type(value) ~= 'number' then return false end
    send(veh, b, value < 0 and 0.0 or value > 1 and 1.0 or value + 0.0)
    return true
end)
