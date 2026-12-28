-- d11_guincho (cliente): guincho de cabo (G1). Port do d12-towtruck/winch.lua (VPS, 7cd5dbac7):
-- pegar/devolver o cabo na saida do guincho, prender na frente ou traseira do carro, puxar e alinhar pelos pontos
-- calibrados, parar, travar na plataforma, destravar, descer e desconectar. Rampa so pela cabine (Shift/Ctrl).
-- No WHIP: o cabo e a corda do whip_rope (servidor), os alvos do ox_target viram prompts do WHIP.
local W = exports.whip_core
local P = TowPilot
local GROUP = 'guincho'
local state, revision, attached, attachedTow = nil, -1, 0, 0
local lastPhase, startedAt, lastProgress, progressAt, stopSent = nil, nil, nil, 0, false
local arrivingAt, lastHeading = nil, nil
local planned = false   -- esta puxada ja passou pela conferencia de "da para subir daqui?" (TowPilot.pullPlan)
local lostAt = nil      -- desde quando o carro puxado esta sem o meu controle de rede
local heldTow, frozenTarget, paidOut, lastTension = 0, 0, 6.0, nil
local anim, animSerial, gestureUntil = nil, 0, 0

local function profile(tow) return TowPilot.profileForHash(GetEntityModel(tow)) end
local function say(text) W:Notify(text, 'info', 5000) end

local function stopCableAnim()
    animSerial = animSerial + 1
    if anim then StopAnimTask(anim.ped, anim.dict, anim.clip, 3.0) anim = nil end
end
local function cableAnim(dict, clip, duration, flags)
    stopCableAnim()
    local serial = animSerial
    CreateThread(function()
        RequestAnimDict(dict)
        local deadline = GetGameTimer() + 2000
        while not HasAnimDictLoaded(dict) and GetGameTimer() < deadline and serial == animSerial do Wait(0) end
        if serial ~= animSerial or not HasAnimDictLoaded(dict) then return end
        local ped = PlayerPedId()
        if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) then return end
        anim = { ped = ped, dict = dict, clip = clip }
        TaskPlayAnim(ped, dict, clip, 3.0, -3.0, duration, flags, 0, false, false, false)
        RemoveAnimDict(dict)
    end)
end
local function cableGesture()
    gestureUntil = GetGameTimer() + 900
    cableAnim('pickup_object', 'pickup_low', 900, 48)
end

local function control(e)
    local deadline = GetGameTimer() + 1500
    repeat
        if NetworkHasControlOfEntity(e) then return true end
        NetworkRequestControlOfEntity(e) Wait(0)
    until GetGameTimer() > deadline
    return false
end
-- O hold() puxa o freio de mao para o carro nao escorregar enquanto esta preso, e soltar so a posicao nao
-- bastava: o freio ficava puxado para sempre. Depois de descarregar e desconectar o cabo, o carro ligava e
-- acelerava sem sair do lugar (em jogo, 2026-12-28). Quem solta o carro solta as duas coisas. O freio e
-- solto mesmo com alguem ao volante, que e justamente quem ficava preso: so o guincho o puxa.
local function letGo(target)
    FreezeEntityPosition(target, false)
    SetVehicleHandbrake(target, false)
end

local function unfreeze()
    local target = frozenTarget
    frozenTarget = 0
    if target == 0 or not DoesEntityExist(target) then return end
    if NetworkHasControlOfEntity(target) then return letGo(target) end
    CreateThread(function()
        if control(target) and frozenTarget ~= target then letGo(target) end
    end)
end
local function hold(target)
    if NetworkHasControlOfEntity(target) then
        FreezeEntityPosition(target, true) SetEntityVelocity(target, 0, 0, 0) SetEntityAngularVelocity(target, 0, 0, 0)
        if GetPedInVehicleSeat(target, -1) == 0 then SetVehicleHandbrake(target, true) end
        frozenTarget = target
    end
end
local function entity(id)
    if id and NetworkDoesEntityExistWithNetworkId(id) then return NetworkGetEntityFromNetworkId(id) end
    return 0
end
local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
-- Quadro da plataforma (osso do caminhao ou prancha solta): client/frame.lua.
local function frame(tow, bone) return TowFrame(tow, bone or profile(tow).bone) end
local function world(tow, p, bone)
    local o, x, y, z = frame(tow, bone)
    return o + x * p.x + y * p.y + z * p.z
end
local function localPoint(tow, p)
    local o, x, y, z = frame(tow)
    local d = p - o
    return vector3(dot(d, x), dot(d, y), dot(d, z))
end
local function dimensions(target)
    local minimum, maximum = GetModelDimensions(GetEntityModel(target))
    return minimum, maximum, maximum.x - minimum.x, maximum.y - minimum.y
end
local function empty(target)
    for seat = -1, GetVehicleMaxNumberOfPassengers(target) - 1 do if not IsVehicleSeatFree(target, seat) then return false end end
    return true
end
local function calibrated(tow)
    local p = profile(tow)
    return p and GetEntityBoneCount(tow) == p.boneCount and (p.bone ~= TowBedBone or TowBed(tow) ~= 0)
end
local function lowered(tow)
    if profile(tow).bone == TowBedBone then return TowBedLowered(tow) end
    -- Quem nao e dono do guincho confia na rampa publicada pelo dono (client/ramp.lua): o clone pode parar antes do fim.
    local published = TowRampTarget(tow)
    if published and published >= 0.97 and NetworkGetEntityOwner(tow) ~= PlayerId() then return true end
    local p = profile(tow)
    local o = GetWorldPositionOfEntityBone(tow, p.bone)
    local q = GetOffsetFromEntityGivenWorldCoords(tow, o.x, o.y, o.z)
    if p.openPosition then
        local t = p.openPosition
        local _, _, boneForward = frame(tow)
        local forward, right, up = GetEntityMatrix(tow)
        local expected = p.openForward
        local actual = vector3(dot(boneForward, right), dot(boneForward, forward), dot(boneForward, up))
        return #(q - vector3(t.x, t.y, t.z)) < 0.15 and #(actual - vector3(expected.x, expected.y, expected.z)) < 0.1
    end
    return q.y < -5.5
end
local function ready(tow, target)
    if not calibrated(tow) or not lowered(tow) or GetEntitySpeed(tow) > 0.15 then return false, TowText('cable.lower_ramp_first') end
    if not empty(target) then return false, TowText('cable.empty_the_car') end
    return true
end
-- Antes de comecar: espera ate 2 s o guincho assentar (ele ainda pode estar balancando da parada anterior).
local function settled(tow, target)
    local deadline = GetGameTimer() + 2000
    while true do
        local ok, reason = ready(tow, target)
        if ok or GetGameTimer() > deadline or not empty(target) then return ok, reason end
        Wait(50)
        if not DoesEntityExist(tow) or not DoesEntityExist(target) then return false, TowText('cable.vehicles_far') end
    end
end
local function direction() return state and state.side == 'rear' and -1 or 1 end
local function frontExtent(tow, target)
    local min, max = dimensions(target)
    local highest = -math.huge
    for _, x in ipairs({ min.x, max.x }) do for _, y in ipairs({ min.y, max.y }) do
        highest = math.max(highest, localPoint(tow, GetOffsetFromEntityInWorldCoords(target, x, y, 0)).y)
    end end
    return highest
end
local function safeRelease(tow, target)
    return frontExtent(tow, target) < profile(tow).entry.y - 0.5 and not IsEntityInAir(target) and GetEntitySpeed(target) < 0.2
end
local function lockReady(tow, target)
    local p = profile(tow)
    local minimum = dimensions(target)
    local q = localPoint(tow, GetEntityCoords(target))
    local _, _, forward = frame(tow)
    return p.lockable(q.x, q.y, q.z - (p.lock.z - minimum.z + 0.03), dot(GetEntityForwardVector(target), forward) * direction(), p)
end
-- Prancha solta (d11_flatbed): a prancha e um objeto local de cada jogo, entao o carro travado fica preso no
-- CAMINHAO (que e de rede), na pose em que a prancha esta, e so e preso de novo quando ela muda de posicao.
-- A pose vem do resource da prancha (TowBedPose), nao da posicao dela no mundo: com o caminhao andando, o objeto
-- preso chega um quadro atrasado, a conta saia diferente a cada quadro e o carro tremia (2026-12-27).
local bedLock = nil   -- { target, q, deg } do ultimo AttachEntityToEntity
local function lockToBed(tow, target, p)
    local y, z, deg = TowBedPose(tow)
    if not y then return end
    local min = dimensions(target)
    local r = math.rad(deg)
    local c, s = math.cos(r), math.sin(r)
    local ly, lz = p.lock.y, p.lock.z - min.z + 0.03
    local q = vector3(p.lock.x, y + ly * c - lz * s, z + ly * s + lz * c)
    local last = bedLock
    if last and last.target == target and last.deg == deg and #(q - last.q) < 0.0005
        and IsEntityAttachedToEntity(target, tow) then return end
    -- carro de re na prancha: giro de 180 e a inclinacao troca de sinal (ordem dos giros do attach: Z, X, Y)
    local back = direction() == -1
    AttachEntityToEntity(target, tow, 0, q.x, q.y, q.z, back and -deg or deg, 0.0, back and 180.0 or 0.0,
        false, false, false, false, 2, true)
    bedLock = { target = target, q = q, deg = deg }
end
local function release()
    bedLock = nil
    if attached ~= 0 and DoesEntityExist(attached) and NetworkHasControlOfEntity(attached)
        and DoesEntityExist(attachedTow) and IsEntityAttachedToEntity(attached, attachedTow) then
        DetachEntity(attached, true, true)
        SetEntityVelocity(attached, 0.0, 0.0, 0.0)
        SetVehicleHandbrake(attached, false)   -- descarregou: o carro sai da prancha sem o freio preso
    end
    attached, attachedTow = 0, 0
end
-- Avisa o servidor quando a saida do cabo mudou de lugar no guincho (a plataforma abriu mais ou menos que da outra vez).
-- `now`: sem esperar ela parar.
local outletSent, outletSeen = nil, nil
local function syncOutlet(tow, now)
    local c = world(tow, profile(tow).cable, profile(tow).cableBone)
    local o = GetOffsetFromEntityGivenWorldCoords(tow, c.x, c.y, c.z)
    local still = outletSeen and #(o - outletSeen) < 0.01
    outletSeen = o
    if (now or still) and (not outletSent or #(o - outletSent) > 0.03) then
        outletSent = o
        TriggerServerEvent('d11_guincho:outlet', { x = o.x, y = o.y, z = o.z })
    end
end
-- O guincho fica de freio de mao puxado enquanto o cabo trabalha: a corda do whip_rope solta o freio do que ela puxa, e
-- ele era arrastado. Com alguem ao volante, ou parado o cabo, o freio volta a ser de quem dirige.
local braked = 0
local function brakeTruck(tow)
    if tow == braked and tow == 0 then return end
    if tow ~= 0 and (not NetworkHasControlOfEntity(tow) or GetPedInVehicleSeat(tow, -1) ~= 0) then tow = 0 end
    if braked ~= 0 and braked ~= tow and DoesEntityExist(braked) then
        local old = braked
        if NetworkHasControlOfEntity(old) then SetVehicleHandbrake(old, false)
        else CreateThread(function() if control(old) and braked ~= old then SetVehicleHandbrake(old, false) end end) end
    end
    braked = tow
    if tow ~= 0 then SetVehicleHandbrake(tow, true) end
end
AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() and braked ~= 0 and DoesEntityExist(braked) then SetVehicleHandbrake(braked, false) end
end)
local function action(name)
    if not state then return end
    -- Quinto argumento: o cabo saida -> gancho agora (o servidor refaz a corda desse tamanho ao sair da trava).
    local tow, target = NetworkGetEntityFromNetworkId(state.tow), NetworkGetEntityFromNetworkId(state.target)
    local reach
    if tow ~= 0 and target ~= 0 and DoesEntityExist(tow) and DoesEntityExist(target) then
        local p = TowPilot.profileForHash(GetEntityModel(tow))
        if p then
            syncOutlet(tow, true)   -- antes do comando: a corda nova ja nasce no lugar certo
            local min, max = GetModelDimensions(GetEntityModel(target))
            local o = P.hookOffset(min, max, state.side or 'front')
            local hookPos = GetOffsetFromEntityInWorldCoords(target, o.x, o.y, o.z)
            reach = #(world(tow, p.cable, p.cableBone) - hookPos)
        end
    end
    TriggerServerEvent('d11_guincho:action', name, state.tow, state.target, revision, reach)
end
local function cablePoint(tow) local p = profile(tow) return world(tow, p.cable, p.cableBone) end
local function hookLocal(target, side)
    local min, max = dimensions(target)
    return P.hookOffset(min, max, side or (state and state.side) or 'front')
end
local function hook(target, side)
    local o = hookLocal(target, side)
    return GetOffsetFromEntityInWorldCoords(target, o.x, o.y, o.z)
end
local function cableReach(tow, point) return #(cablePoint(tow) - point) end
local function connectionNearby(v, side)
    if IsPedInAnyVehicle(PlayerPedId(), false) then return false end
    local pos = GetEntityCoords(PlayerPedId())
    local point, other = hook(v, side), hook(v, side == 'front' and 'rear' or 'front')
    return #(pos - point) <= 2.5 and #(pos - point) <= #(pos - other)
end

RegisterNetEvent('d11_guincho:message', say)

-- whip_rope: o guincho foi embora com o cabo na mao (arrastou o jogador). A corda e travada, entao o whip_rope nao
-- solta sozinho: o guincho recolhe o cabo em vez de arrastar de novo a cada 5 s.
AddEventHandler('whip_rope:pulledFromHand', function(ropeId, _, resource)
    if resource ~= GetCurrentResourceName() or heldTow == 0 then return end
    TriggerServerEvent('d11_guincho:dropped', ropeId)
end)

-- O servidor diz se o cabo esta na mao (e de qual guincho).
RegisterNetEvent('d11_guincho:carry', function(towNet)
    if towNet then
        heldTow, paidOut = entity(towNet), 6.0
        cableGesture()
        say(TowText('cable.in_hand'))
    else
        heldTow = 0
        stopCableAnim()
    end
end)

RegisterNetEvent('d11_guincho:state', function(version, value, returnCable)
    if version <= revision then return end
    if state and (not value or (value.phase ~= 'pulling' and value.phase ~= 'lowering')) then
        local target = entity(state.target)
        if (lastPhase == 'pulling' or lastPhase == 'lowering') and target ~= 0 and NetworkHasControlOfEntity(target) then
            SetEntityVelocity(target, 0, 0, 0) SetEntityAngularVelocity(target, 0, 0, 0)
        end
    end
    if value and (value.phase == 'held' or value.phase == 'connected' or value.phase == 'ground') then
        local v = entity(value.target) if v ~= 0 then hold(v) end
    else unfreeze() end
    if not value or value.phase ~= 'locked' then release() end
    state, revision = value or nil, version
    if state then
        local wasCarrying = heldTow ~= 0
        heldTow = 0 stopCableAnim()
        if wasCarrying and state.phase == 'connected' then cableGesture() end
    end
    if not state and returnCable and returnCable.operator == GetPlayerServerId(PlayerId()) then
        heldTow, paidOut = entity(returnCable.tow), 4.0
        cableGesture()
        say(TowText('cable.in_hand_return'))
    end
    arrivingAt, lastHeading, lastTension, planned, lostAt = nil, nil, nil, false, nil
    lastPhase, startedAt, lastProgress, progressAt, stopSent = nil, nil, nil, GetGameTimer(), false
    local labels = { connected = TowText('cable.phase_connected'), pulling = TowText('cable.phase_pulling'), held = TowText('cable.phase_held'),
        locked = TowText('cable.phase_locked'), lowering = TowText('cable.phase_lowering'), ground = TowText('cable.phase_ground') }
    say(state and (labels[state.phase] or state.phase) or TowText('cable.disconnected'))
end)

local function stop(reason)
    if stopSent then return end
    -- No F8 tambem: o aviso some da tela e quem da suporte nao viu.
    print(('[d11_guincho] pull stopped: %s'):format(reason))
    stopSent = true say(reason) action('stop')
end

-- Prancha solta (d11_flatbed): altura que o carro deve ter enquanto sobe ou desce.
local traceAt = 0
-- ---------------------------------------------------------------- comandos (prompts)

local function take(tow)
    if state or tow == 0 or not calibrated(tow) or IsPedInAnyVehicle(PlayerPedId(), false)
        or #(GetEntityCoords(PlayerPedId()) - cablePoint(tow)) > 2.5 then return say(TowText('cable.hands_free')) end
    local c = cablePoint(tow)
    local offset = GetOffsetFromEntityGivenWorldCoords(tow, c.x, c.y, c.z)
    cableGesture()
    TriggerServerEvent('d11_guincho:take', NetworkGetNetworkIdFromEntity(tow), { x = offset.x, y = offset.y, z = offset.z })
end

local function giveBack()
    if heldTow == 0 or not DoesEntityExist(heldTow) or #(GetEntityCoords(PlayerPedId()) - cablePoint(heldTow)) > 2.5 then
        return say(TowText('cable.bring_cable_back'))
    end
    cableGesture()
    TriggerServerEvent('d11_guincho:return')
    say(TowText('cable.returned'))
end

local function connect(target, side)
    if state then return say(TowText('cable.pair_reserved')) end
    local tow = heldTow
    if tow == 0 or not DoesEntityExist(tow) then return say(TowText('cable.take_at_truck')) end
    if IsPedInAnyVehicle(PlayerPedId(), false) then return say(TowText('cable.leave_vehicle')) end
    if not target or not DoesEntityExist(target) or target == tow then return say(TowText('cable.aim_front_rear')) end
    if not connectionNearby(target, side) then return say(TowText('cable.near_hook_point')) end
    if not empty(target) or GetEntitySpeed(tow) > 0.15 or GetEntitySpeed(target) > 0.5 then return say(TowText('cable.park_and_empty')) end
    if cableReach(tow, hook(target, side)) > P.maxDistance then return say(TowText('cable.hook_out_of_reach')) end
    if IsEntityAttached(target) or IsEntityPositionFrozen(target) then return say(TowText('cable.already_attached')) end
    if not control(target) then return say(TowText('cable.no_network_control')) end
    cableGesture()
    TriggerServerEvent('d11_guincho:action', 'connect', NetworkGetNetworkIdFromEntity(tow), NetworkGetNetworkIdFromEntity(target), revision,
        { side = side, hook = hookLocal(target, side), reach = cableReach(tow, hook(target, side)) })
end

local function operate(cmd)
    if not state then return say(TowText('cable.connect_first')) end
    if state.operator ~= GetPlayerServerId(PlayerId()) then return say(TowText('cable.other_player')) end
    local tow, target = entity(state.tow), entity(state.target)
    if tow == 0 or target == 0 then return say(TowText('cable.vehicles_far')) end
    if cmd == 'pull' or cmd == 'lower' or cmd == 'lock' or cmd == 'unlock' then
        local asked = revision
        local ok, reason = settled(tow, target) if not ok then return say(reason) end
        if not state or revision ~= asked then return end   -- outro comando entrou enquanto esperava
        if not control(target) then return say(TowText('cable.no_network_control')) end
    end
    if cmd == 'lock' and not lockReady(tow, target) then return say(TowText('cable.pull_to_end')) end
    if cmd == 'disconnect' then
        if IsPedInAnyVehicle(PlayerPedId(), false) or #(GetEntityCoords(PlayerPedId()) - hook(target)) > 2.5 then
            return say(TowText('cable.go_to_hook_end'))
        end
        if not safeRelease(tow, target) then return say(TowText('cable.lower_all_the_way')) end
    end
    action(cmd)
end

-- Paineis de instrucao da VPS (d12-towjob-dispatch Instruction): cabo na mao e entrega. Somem sozinhos sem reenvio.
local hintTimes = {}
function TowInstruction(kind, title, description, value, maximum)
    local now = GetGameTimer()
    if now - (hintTimes[kind] or -1000) < 200 then return end
    hintTimes[kind] = now
    SendNUIMessage({ action = 'towInstruction', kind = kind, hidden = IsPauseMenuActive() or IsNuiFocused(),
        title = title, description = description, value = value, maximum = maximum,
        brand = TowText('ui.dispatch.brand'), meterLabel = TowText('ui.dispatch.cable_meter') })
end

-- ---------------------------------------------------------------- laco: cabo na mao e a puxada

CreateThread(function()
    Wait(1000) TriggerServerEvent('d11_guincho:sync')
    local outletAt = 0
    while true do
        Wait((state or heldTow ~= 0) and 0 or 250)
        local working = state and entity(state.tow) or heldTow
        if working == 0 or not DoesEntityExist(working) then outletSent, outletSeen = nil, nil
        elseif GetGameTimer() > outletAt and calibrated(working) then
            outletAt = GetGameTimer() + 250
            syncOutlet(working)
        end
        brakeTruck(state and (state.phase == 'pulling' or state.phase == 'lowering')
            and state.operator == GetPlayerServerId(PlayerId()) and working or 0)
        if heldTow ~= 0 then
            if not DoesEntityExist(heldTow) or IsPedInAnyVehicle(PlayerPedId(), false) or IsEntityDead(PlayerPedId()) then
                stopCableAnim()
            else
                local used = #(GetEntityCoords(PlayerPedId()) - cablePoint(heldTow))
                -- Mais cabo quando passa do que esta solto (o servidor solta mais 5 m). Pede com 2 m de folga: no
                -- whip_rope 1.1 (XPBD) a mao puxa o guincho com ate 3000 N se o cabo esticar antes de chegar.
                if used > paidOut - 2.0 and used < P.maxDistance + 1.0 then
                    paidOut = used + 5.0
                    TriggerServerEvent('d11_guincho:payout', used)
                end
                TowInstruction('cable', TowText('cable.hint_title'), TowText('cable.hint_text'), math.min(used, P.maxDistance), P.maxDistance)
                DisablePlayerFiring(PlayerId(), true)
                DisableControlAction(0, 24, true) DisableControlAction(0, 25, true)
                if GetGameTimer() > gestureUntil and not IsEntityPlayingAnim(PlayerPedId(), 'move_weapon@jerrycan@generic', 'idle', 3) then
                    gestureUntil = GetGameTimer() + 2200
                    cableAnim('move_weapon@jerrycan@generic', 'idle', -1, 49)
                end
            end
        end
        if state then
            local tow, target = entity(state.tow), entity(state.target)
            if tow ~= 0 and target ~= 0 and calibrated(tow) then
                local p = profile(tow)
                local mine = state.operator == GetPlayerServerId(PlayerId())
                if state.phase == 'locked' then
                    unfreeze()
                    if NetworkHasControlOfEntity(target) then
                        if p.bone == TowBedBone then
                            lockToBed(tow, target, p)
                        elseif not IsEntityAttachedToEntity(target, tow) then
                            local min = dimensions(target)
                            AttachEntityToEntity(target, tow, p.bone, p.lock.x, p.lock.y, p.lock.z - min.z + 0.03, 0.0, 0.0,
                                direction() == -1 and 180.0 or 0.0, false, false, false, false, 2, true)
                        end
                        attached, attachedTow = target, tow
                    end
                else
                    if state.phase == 'held' or state.phase == 'connected' or state.phase == 'ground' or (mine and (arrivingAt or stopSent)) then hold(target)
                    elseif NetworkHasControlOfEntity(target) then letGo(target) frozenTarget = 0 end
                    local moving = state.phase == 'pulling' or state.phase == 'lowering'
                    if moving and mine then
                        -- O cabo encolhe/estica com a carga (o servidor refaz a corda a cada 1,5 m).
                        local reach = cableReach(tow, hook(target))
                        if not lastTension or math.abs(lastTension - reach) >= (state.phase == 'lowering' and 0.10 or 0.25) then
                            lastTension = reach
                            TriggerServerEvent('d11_guincho:tension', reach)
                        end
                    end
                    if moving and mine and arrivingAt then
                        if NetworkHasControlOfEntity(target) then SetEntityVelocity(target, 0.0, 0.0, 0.0) end
                        if GetGameTimer() - arrivingAt > 2000 then arrivingAt = nil stop(TowText('cable.stop_no_lock')) end
                    elseif moving and mine and not stopSent then
                        -- A rampa abaixada e o guincho parado ja foram conferidos ao comecar (operate).
                        local min, max = dimensions(target)
                        local q = localPoint(tow, GetEntityCoords(target))
                        local origin, _, forward = frame(tow)
                        local place = { pos = GetEntityCoords(tow), ramp = GetOffsetFromEntityGivenWorldCoords(tow, origin.x, origin.y, origin.z) }
                        startedAt = startedAt or place
                        local shifted = P.shifted(startedAt, place)
                        local owned = NetworkHasControlOfEntity(target)
                        if owned then lostAt = nil end
                        if not owned then
                            -- Com outro jogador perto, o jogo pode passar o carro para ele no meio da puxada: pede de
                            -- volta por ate 3 s antes de desistir, em vez de parar na primeira troca.
                            NetworkRequestControlOfEntity(target)
                            lostAt = lostAt or GetGameTimer()
                            progressAt = GetGameTimer()
                            if GetGameTimer() - lostAt > 3000 then stop(TowText('cable.stop_no_control')) end
                        elseif not empty(target) then stop(TowText('cable.empty_the_car'))
                        elseif shifted == 'ramp' then stop(TowText('cable.stop_ramp_moving'))
                        elseif shifted == 'truck' then stop(TowText('cable.stop_truck_moved'))
                        elseif cableReach(tow, hook(target)) > P.maxDistance then stop(TowText('cable.stop_cable_limit'))
                        elseif state.phase == 'lowering' and safeRelease(tow, target) then
                            arrivingAt = GetGameTimer() hold(target) action('ground')
                        elseif state.phase == 'pulling' and lockReady(tow, target) then
                            arrivingAt = GetGameTimer() hold(target) action('arrived')
                        else
                            local extent = direction() == -1 and -min.y or max.y
                            local err = P.headingError(GetEntityHeading(tow) + (direction() == -1 and 180 or 0), GetEntityHeading(target))
                            local velocity, yaw, wheels, why
                            if state.phase == 'pulling' then
                                -- Puxada natural (TowPilot.pull): o carro vem para frente virando para o centro, como
                                -- rebocado pela ponta do cabo. folga = o que sobra de cada lado do carro na plataforma.
                                local slack, b = 0.5, p.platformBounds
                                if b then slack = math.max(0.15, math.min(0.5, (b.right.x - b.left.x - (max.x - min.x)) * 0.5 - 0.05)) end
                                local axle, move, speed = (max.y - min.y) * 0.3, nil, nil
                                if not planned then
                                    planned = true
                                    if not P.pullPlan(q.x, q.y, -err, axle, slack, p) then why = P.crooked end
                                end
                                if not why then move, yaw, speed, wheels, why = P.pull(q.x, q.y, -err, axle, slack, p) end
                                if not why then
                                    local h = math.rad(GetEntityHeading(tow) + move)
                                    velocity = vector3(-math.sin(h), math.cos(h), 0.0) * speed
                                    -- rodas da frente viradas para onde a frente anda (so quando ela e a ponta puxada)
                                    if direction() == 1 then SetVehicleSteeringAngle(target, wheels + 0.0) end
                                end
                            else
                                -- descida pelo cabo: reto para tras ate 1 m depois do pe da rampa
                                local desired = world(tow, { x = 0, y = p.entry.y - extent - 1.0, z = p.lock.z - min.z + 0.03 })
                                local delta = desired - GetEntityCoords(target)
                                local horizontal = vector3(delta.x, delta.y, 0)
                                local len = #horizontal
                                -- Perto do destino a velocidade cai com a distancia; abaixo de ~0,4 m/s o atrito do pneu segura o
                                -- carro (no whip_rope 1.0.2 a corda esticada ajudava; no XPBD ela fica frouxa). Piso de 0,4 m/s.
                                velocity = len > 0.01 and horizontal / len * (len > 0.15 and math.max(math.min(len, 1.0) * P.speed, 0.4) or len * P.speed)
                                    or vector3(0, 0, 0)
                                yaw = P.clamp(math.rad(err) * 1.5, 0.30)
                            end
                            if why then stop(why) else
                                local vertical = GetEntityVelocity(target).z
                                local climb = velocity.x * forward.x * forward.z + velocity.y * forward.y * forward.z
                                local want
                                if p.bone == TowBedBone then
                                    -- A prancha tem colisao de verdade: dirigindo ou empurrando, o carro sobe nela certinho
                                    -- sozinho. Entao aqui o guincho so PUXA, e quem resolve a subida e a fisica, que ja acerta
                                    -- rampa, terreno torto e inclinacao. Calcular a altura e o angulo do carro era briga com a
                                    -- rampa: empinava, entalava na subida e demorava a assentar na descida (em jogo, 2026-12-28).
                                    -- A ajuda para subir nunca passa do que o proprio carro ja esta inclinado: vindo do plano,
                                    -- erguer o carro inteiro na velocidade da rampa com as rodas de tras ainda no chao fazia
                                    -- ele flutuar, e quanto mais FPS, mais alto (tools/guincho/tests/subida_plano.py).
                                    if math.abs(q.x) < P.corridor and q.y + extent > p.entry.y - 0.5 then
                                        local lift = climb
                                        if climb > 0.0 then
                                            lift = math.min(climb, #velocity * GetEntityForwardVector(target).z * direction())
                                        end
                                        vertical = math.max(vertical, P.clamp(lift, 0.45))
                                    end
                                elseif math.abs(q.x) < P.corridor and q.y > p.entry.y - 1.5 then
                                    local heightError = (p.lock.z - min.z + 0.03) - q.z
                                    vertical = P.clamp(climb + heightError * 1.5, 0.45)
                                elseif state.phase == 'pulling' and math.abs(q.x) < P.corridor and q.y + extent > p.entry.y - 0.5 then
                                    -- A frente do carro chegou ao pe da rampa: sobe no angulo dela (sem isso so a corda erguia as
                                    -- rodas da frente sobre a borda, e o carro parava ali)
                                    vertical = math.max(vertical, P.clamp(climb, 0.45))
                                end
                                local angular = GetEntityRotationVelocity(target)
                                SetEntityAngularVelocity(target, angular.x, angular.y, yaw)
                                -- Carro sem motorista fica de freio de mao. Na 1.0.2 o whip_rope soltava o freio a cada puxao
                                -- da corda esticada; no XPBD a corda so puxa (e solta o freio) acima de 75 N, e aqui ela fica
                                -- frouxa: o guincho solta o freio ele mesmo e acorda a fisica do carro recem-descongelado.
                                SetVehicleHandbrake(target, false)
                                ActivatePhysics(target)
                                SetEntityVelocity(target, velocity.x, velocity.y, vertical)
                                -- setr d11_guincho_debug 1: duas linhas por segundo no F8 com a conta da puxada
                                if GetGameTimer() > traceAt and GetConvarInt('d11_guincho_debug', 0) == 1 then
                                    traceAt = GetGameTimer() + 500
                                    print(('[d11_guincho] %s: car at x %.2f y %.2f z %.2f (entry y %.2f, lock y %.2f); nose at y %.2f; target height %s; rising %.2f m/s; moving %.2f m/s (asked %.2f); pitch %.1f deg; crooked %.1f deg; turning %.2f (asked %.2f); wheels %.0f deg'):format(
                                        state.phase, q.x, q.y, q.z, p.entry.y, p.lock.y, q.y + extent, want and ('%.2f'):format(want) or '-',
                                        vertical, #GetEntityVelocity(target), #velocity, GetEntityPitch(target), err, angular.z, yaw, wheels or 0))
                                end
                                local heading = GetEntityHeading(target)
                                if not lastProgress or #(GetEntityCoords(target) - lastProgress) > 0.10
                                    or not lastHeading or math.abs(P.headingError(heading, lastHeading)) > 2 then
                                    lastProgress, lastHeading, progressAt = GetEntityCoords(target), heading, GetGameTimer()
                                elseif GetGameTimer() - progressAt > 5000 then stop(TowText('cable.stop_no_progress')) end
                            end
                        end
                        if stopSent and NetworkHasControlOfEntity(target) then hold(target) end
                    end
                end
                lastPhase = state.phase
            end
        end
    end
end)

-- ---------------------------------------------------------------- prompts do WHIP

-- Saida do cabo e painel de cada guincho calibrado por perto: prompts que seguem o ponto (a rampa se mexe).
local registered = {}   -- [tow] = onde o guincho estava ao registrar os prompts
local mismatch = {}     -- [modelo] = true: ja avisou no F8 que o perfil nao serve para o modelo

local function ops()
    return {
        { 'pull', TowText('cable.pull'), { connected = true, held = true, ground = true } },
        { 'lower', TowText('cable.lower'), { locked = true, held = true } },
        { 'stop', TowText('cable.stop'), { pulling = true, lowering = true } },
        { 'lock', TowText('cable.lock'), { held = true, connected = true } },
        { 'unlock', TowText('cable.unlock'), { locked = true } },
    }
end

local function controlsPoint(tow) local c = profile(tow).controls return world(tow, c.offset, c.bone) end

-- Prompts no padrao D11 (d11_lib/anchor.lua): placa colada na lateral do caminhao, virada para fora dela (heading),
-- nunca solta no ar de frente para a camera. O painel vai na lateral; o "Pegar cabo" na saida do cabo, virado para tras.
local GAP = 0.03
local function panelSide(tow)
    local d = controlsPoint(tow) - GetEntityCoords(tow)
    local _, r = GetEntityMatrix(tow)
    return (d.x * r.x + d.y * r.y) < 0.0 and -1 or 1
end
local function sideHeading(tow, side) return (GetEntityHeading(tow) + (side < 0 and 90.0 or 270.0)) % 360.0 end
local function panelSign(tow)
    local side = panelSide(tow)
    local _, r = GetEntityMatrix(tow)
    local c = controlsPoint(tow) + r * (side * GAP)
    return c, sideHeading(tow, side)
end
local function cableSign(tow)
    -- Na propria saida do cabo (o guincho na frente da cacamba), virada para tras: para quem esta na cacamba/rampa.
    return cablePoint(tow) - GetEntityForwardVector(tow) * GAP, (GetEntityHeading(tow) + 180.0) % 360.0
end

local function registerTruck(tow)
    local key = tostring(tow)
    W:AddAction({
        sizeRange = 1.1, scale = 1.32,   -- tamanho padrao D11 = porta do carro (d11_lib/anchor.lua)
        id = 'cable:' .. key, group = GROUP, icon = 'pickup', reach = 2.0,
        at = { coords = cableSign(tow), heading = select(2, cableSign(tow)), follow = function()
            if not DoesEntityExist(tow) then return nil end
            local c, h = cableSign(tow) return c.x, c.y, c.z, h
        end },
        require = { vehicle = 'out' },
        options = {
            { id = 'take', label = TowText('cable.take'), canInteract = function() return not state and heldTow == 0 and calibrated(tow) end,
                onSelect = function() take(tow) end },
            { id = 'return', label = TowText('cable.put_back'), canInteract = function() return heldTow == tow end,
                onSelect = function() giveBack() end },
        },
    })
    local options = {}
    -- Prancha solta (d11_flatbed): sobe e desce tambem por aqui, sem voltar para a cabine. Com o carro andando pelo
    -- cabo (puxando ou descendo) nao: pare antes.
    if profile(tow).bone == TowBedBone then
        local function free()
            return GetEntitySpeed(tow) < 0.5
                and not (state and entity(state.tow) == tow and (state.phase == 'pulling' or state.phase == 'lowering'))
        end
        options[#options + 1] = { id = 'bedDown', label = TowText('cable.bed_down'),
            canInteract = function() return free() and TowBedMoving(tow) ~= 1 and not TowBedLowered(tow) end,
            onSelect = function() TowBedMove(tow, 1) end }
        options[#options + 1] = { id = 'bedUp', label = TowText('cable.bed_up'),
            canInteract = function() return free() and TowBedMoving(tow) ~= -1 and (TowBedFraction(tow) or 0) > 0.001 end,
            onSelect = function() TowBedMove(tow, -1) end }
        options[#options + 1] = { id = 'bedStop', label = TowText('cable.bed_stop'),
            canInteract = function() return TowBedMoving(tow) ~= 0 end,
            onSelect = function() TowBedMove(tow, 0) end }
    end
    for _, op in ipairs(ops()) do
        local cmd, label, phases = op[1], op[2], op[3]
        options[#options + 1] = { id = cmd, label = label,
            canInteract = function()
                return state ~= nil and entity(state.tow) == tow and state.operator == GetPlayerServerId(PlayerId()) and phases[state.phase] == true
            end,
            onSelect = function() operate(cmd) end }
    end
    W:AddAction({
        sizeRange = 1.1, scale = 1.32,   -- tamanho padrao D11 = porta do carro (d11_lib/anchor.lua)
        id = 'panel:' .. key, group = GROUP, icon = 'devtools', reach = 1.5, label = TowText('cable.panel'),
        at = { coords = panelSign(tow), heading = select(2, panelSign(tow)), follow = function()
            if not DoesEntityExist(tow) then return nil end
            local c, h = panelSign(tow) return c.x, c.y, c.z, h
        end },
        require = { vehicle = 'out' },
        canInteract = function()
            return (state ~= nil and entity(state.tow) == tow) or (calibrated(tow) and profile(tow).bone == TowBedBone)
        end,
        options = options,
    })
    registered[tow] = GetEntityCoords(tow)
end

local function unregisterTruck(tow)
    pcall(function() W:RemoveAction('cable:' .. tostring(tow)) end)
    pcall(function() W:RemoveAction('panel:' .. tostring(tow)) end)
    registered[tow] = nil
end

CreateThread(function()
    while GetResourceState('whip_core') ~= 'started' do Wait(500) end
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        local seen = {}
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            local known = profile(veh)
            if known and not mismatch[GetEntityModel(veh)] and GetEntityBoneCount(veh) ~= known.boneCount then
                -- Sem isto o guincho so "nao mostra o cabo" e ninguem sabe por que.
                mismatch[GetEntityModel(veh)] = true
                print(('[d11_guincho] %s: the model has %d bones and the profile was calibrated with %d; calibrate again in /towcreator'):format(
                    GetEntityArchetypeName(veh), GetEntityBoneCount(veh), known.boneCount))
            end
            if calibrated(veh) and #(pos - GetEntityCoords(veh)) < 30.0 then
                seen[veh] = true
                -- O WHIP so chama o follow perto do ponto registrado: guincho que andou e parou registra de novo
                -- (sem isso o "Pegar cabo" ficava onde o caminhao estava quando voce chegou).
                local at = registered[veh]
                if at and #(GetEntityCoords(veh) - at) > 3.0 and GetEntitySpeed(veh) < 1.0 then unregisterTruck(veh) at = nil end
                if not at then registerTruck(veh) end
            end
        end
        for tow in pairs(registered) do if not seen[tow] then unregisterTruck(tow) end end
        Wait(1000)
    end
end)

--- O carro e o lado (frente/traseira) mais perto de quem segura o cabo, para prender pelo F1.
local function nearestHook()
    if heldTow == 0 or state or IsPedInAnyVehicle(PlayerPedId(), false) then return nil end
    local pos = GetEntityCoords(PlayerPedId())
    local best, bestSide, bestDist
    for _, v in ipairs(GetGamePool('CVehicle')) do
        if v ~= heldTow and #(pos - GetEntityCoords(v)) < 8.0 then
            for _, side in ipairs({ 'front', 'rear' }) do
                local d = #(pos - hook(v, side))
                if d <= 2.5 and (not bestDist or d < bestDist) then best, bestSide, bestDist = v, side, d end
            end
        end
    end
    return best, bestSide
end

-- Gancho: mirando a frente ou a traseira do carro, com o cabo na mao (prender) ou na operacao (desconectar).
-- Tambem pelo F1 ("Prender cabo"), sem depender da mira (o prompt de amarrar do whip_rope disputa a mesma mira).
Whip.register(function()
    Whip.core:AddAction({
        id = 'connect:radial', at = { radial = 'trabalho' }, icon = 'pickup',
        label = function()
            local _, side = nearestHook()
            return side == 'rear' and TowText('cable.hook_rear') or TowText('cable.hook_front')
        end,
        require = { vehicle = 'out' },
        canInteract = function() return nearestHook() ~= nil end,
        onSelect = function()
            local v, side = nearestHook()
            if v then connect(v, side) else say(TowText('cable.too_far_to_hook')) end
        end,
    })
    for _, side in ipairs({ 'front', 'rear' }) do
        Whip.core:AddAction({
            sizeRange = 1.1, scale = 1.32,   -- tamanho padrao D11 = porta do carro (d11_lib/anchor.lua)
            id = 'connect:' .. side, at = { aimBox = 'vehicle' }, icon = 'pickup',
            label = side == 'front' and TowText('cable.hook_front') or TowText('cable.hook_rear'),
            require = { vehicle = 'out' },
            canInteract = function(ctx)
                local v = ctx and ctx.entity
                return v and heldTow ~= 0 and v ~= heldTow and not state and connectionNearby(v, side)
                    and cableReach(heldTow, hook(v, side)) <= P.maxDistance
            end,
            onSelect = function(ctx) connect(ctx.entity, side) end,
        })
        Whip.core:AddAction({
            sizeRange = 1.1, scale = 1.32,   -- tamanho padrao D11 = porta do carro (d11_lib/anchor.lua)
            id = 'disconnect:' .. side, at = { aimBox = 'vehicle' }, icon = 'pickup',
            label = TowText('cable.unhook_and_take'),
            require = { vehicle = 'out' },
            canInteract = function(ctx)
                local v = ctx and ctx.entity
                return v and state and state.operator == GetPlayerServerId(PlayerId()) and v == entity(state.target)
                    and (state.side or 'front') == side
                    and (state.phase == 'ground' or state.phase == 'connected' or state.phase == 'held')
                    and #(GetEntityCoords(PlayerPedId()) - hook(v)) < 1.6
            end,
            onSelect = function() operate('disconnect') end,
        })
    end
end)

-- Rampa: so pela cabine (nativo). Dica enquanto dirige um guincho calibrado.
CreateThread(function()
    local shown = false
    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        local on = veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped and calibrated(veh) and GetEntitySpeed(veh) < 1.0
        if on and not shown then W:ShowText(TowText('cable.ramp_keys'), { icon = 'car' }) shown = true
        elseif not on and shown then W:HideText() shown = false end
        Wait(500)
    end
end)

-- ---------------------------------------------------------------- gancho no carro

-- O gancho da ponta do cabo no ponto de engate do carro (state bag d11GuinchoHook, posto pelo servidor), local em cada
-- jogo. O da mao e do whip_core (HoldProps).
local carHooks = {}   -- [bagName] = { value, obj, entity }

local function dropCarHook(h)
    if h and h.obj and DoesEntityExist(h.obj) then DeleteEntity(h.obj) end
    if h then h.obj, h.entity = nil, nil end
end

AddStateBagChangeHandler('d11GuinchoHook', nil, function(bagName, _, value)
    local h = carHooks[bagName]
    dropCarHook(h)
    carHooks[bagName] = type(value) == 'table' and { value = value } or nil
end)

CreateThread(function()
    local H = TowJobConfig.cableHook
    if not H then return end   -- sem modelo de gancho configurado: nada para prender no carro
    local model = joaat(H.model)
    while true do
        Wait(next(carHooks) and 250 or 1000)
        for bagName, h in pairs(carHooks) do
            local entity = GetEntityFromStateBagName(bagName)
            if entity == 0 or not DoesEntityExist(entity) then
                dropCarHook(h)
            elseif (not h.obj or h.entity ~= entity or not DoesEntityExist(h.obj)) and IsModelInCdimage(model) then
                dropCarHook(h)
                RequestModel(model)
                local deadline = GetGameTimer() + 2000
                while not HasModelLoaded(model) and GetGameTimer() < deadline do Wait(0) end
                if HasModelLoaded(model) and carHooks[bagName] == h then
                    local v, rot = h.value, h.value.side == 'rear' and H.rear or H.front
                    local p = GetEntityCoords(entity)
                    local obj = CreateObjectNoOffset(model, p.x, p.y, p.z, false, false, false)
                    SetEntityCollision(obj, false, false)
                    AttachEntityToEntity(obj, entity, 0, v.x + 0.0, v.y + 0.0, v.z + 0.0, rot.x, rot.y, rot.z,
                        false, false, false, false, 2, true)
                    SetModelAsNoLongerNeeded(model)
                    h.obj, h.entity = obj, entity
                end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, h in pairs(carHooks) do dropCarHook(h) end
    stopCableAnim() release() unfreeze()
    if state and (state.phase == 'pulling' or state.phase == 'lowering') then
        local v = entity(state.target)
        if v ~= 0 and NetworkHasControlOfEntity(v) then SetEntityVelocity(v, 0, 0, 0) SetEntityAngularVelocity(v, 0, 0, 0) end
    end
end)
