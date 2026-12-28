-- d11_guincho (cliente): sincronia da rampa nativa dos guinchos (Shift/Ctrl na cabine).
-- Visto na VPS (2026-11-17): a rampa e um braco nativo do modelo, replicado pelo proprio jogo. Para quem abaixa ela
-- desce 100%, mas o clone nos outros clientes para antes do fim; se a posse do caminhao migra para alguem perto, essa
-- posicao errada vira a oficial e o carro nao sobe.
-- Correcao: o dono do caminhao le a posicao real pelo osso da plataforma (0 recolhida, 1 abaixada) e, quando a rampa
-- para, publica pelo servidor no state bag 'd11ramp' (nil enquanto ela se move). Os outros clientes empurram o clone
-- ate esse valor; quem vira dono leva o braco ao valor publicado antes de publicar o seu. O nativo que move o braco
-- (tow arm ou digger arm) e o sentido sao descobertos por modelo na primeira vez. /rampadiag mostra tudo no F8.
local KEY = 'd11ramp'
local METHODS = {
    { name = 'tow', inv = false }, { name = 'tow', inv = true },
    { name = 'dozer', inv = false }, { name = 'dozer', inv = true },
}
local chosen = {}   -- [modelo] = indice em METHODS, ou 0 quando nenhum nativo move o braco

local function clamp01(v) return v < 0 and 0.0 or v > 1 and 1.0 or v end

--- Fracao real da rampa neste cliente: 0 recolhida, 1 abaixada (pelo perfil calibrado).
function TowRampFraction(tow)
    local p = TowPilot.profileForHash(GetEntityModel(tow))
    -- Prancha solta (d11_flatbed): o resource dela ja sincroniza a posicao; aqui nao ha braco nativo para empurrar.
    if not p or p.bone == TowBedBone or not p.openPosition or not p.closedPosition or GetEntityBoneCount(tow) ~= p.boneCount then return nil end
    local o = GetWorldPositionOfEntityBone(tow, p.bone)
    local q = GetOffsetFromEntityGivenWorldCoords(tow, o.x, o.y, o.z)
    local c, op = p.closedPosition, p.openPosition
    return clamp01((q.y - c.y) / (op.y - c.y))
end

--- Valor publicado pelo dono (nil enquanto a rampa se move ou se ninguem publicou).
function TowRampTarget(tow)
    if not NetworkGetEntityIsNetworked(tow) then return nil end
    return Entity(tow).state[KEY]
end

local function push(veh, m, f)
    local v = m.inv and 1.0 - f or f
    if m.name == 'tow' then SetVehicleTowTruckArmPosition(veh, v) else SetVehicleBulldozerArmPosition(veh, v, true) end
end

-- ---------------------------------------------------------------- aproximar o braco local do valor publicado

local trials = {}   -- [veh] = { idx, base, untilT } enquanto descobre o nativo do modelo

--- Empurra o braco local para 'target'. Devolve true quando ja esta no lugar.
local function approach(veh, target)
    local f = TowRampFraction(veh)
    if not f then return true end
    local err = math.abs(f - target)
    local model = GetEntityModel(veh)
    local idx = chosen[model]
    if idx == 0 then return true end
    if idx then
        push(veh, METHODS[idx], target)
        return err <= 0.01
    end
    if err <= 0.01 then return true end
    local now = GetGameTimer()
    local t = trials[veh]
    -- Sucesso mede contra o erro antes do 1o teste: um teste no sentido errado nao vira acerto do seguinte.
    if not t then t = { idx = 1, base = err, untilT = now + 700 } trials[veh] = t end
    if now >= t.untilT then
        if err < 0.02 or err < t.base * 0.5 then
            chosen[model], trials[veh] = t.idx, nil
            print(('[d11_guincho] ramp %s: native %s%s'):format(model, METHODS[t.idx].name, METHODS[t.idx].inv and ' (inverted)' or ''))
            return false
        end
        t.idx, t.untilT = t.idx + 1, now + 700
        if t.idx > #METHODS then
            chosen[model], trials[veh] = 0, nil
            print(('[d11_guincho] ramp %s: no native moves the arm on this client'):format(model))
            return true
        end
    end
    push(veh, METHODS[t.idx], target)
    return false
end

-- ---------------------------------------------------------------- laco

local track = {}    -- [veh] = { f, since, owner, adoptUntil, sent, sentAt, holding }

local function send(veh, t, value)
    local now = GetGameTimer()
    if t.sent == value and now - (t.sentAt or 0) < 1500 then return end
    t.sent, t.sentAt = value, now
    TriggerServerEvent('d11_guincho:ramp', NetworkGetNetworkIdFromEntity(veh), value)
end

CreateThread(function()
    while true do
        local me, pos, now = PlayerId(), GetEntityCoords(PlayerPedId()), GetGameTimer()
        local busy, seen = false, {}
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            if NetworkGetEntityIsNetworked(veh) and #(pos - GetEntityCoords(veh)) < 80.0 then
                local f = TowRampFraction(veh)
                if f then
                    seen[veh] = true
                    local published = Entity(veh).state[KEY]
                    local t = track[veh]
                    if not t then t = {} track[veh] = t end
                    if not t.f or math.abs(f - t.f) > 0.004 then t.f, t.since = f, now end
                    local stable = now - t.since > 400
                    if NetworkGetEntityOwner(veh) == me then
                        -- Acabou de virar dono: primeiro leva o braco ao valor que os outros veem como certo.
                        if t.owner ~= true then t.owner, t.adoptUntil = true, published and now + 2000 or nil end
                        if t.adoptUntil and now < t.adoptUntil and published and not IsControlPressed(0, 21) and not IsControlPressed(0, 36) then
                            if not approach(veh, published) then busy = true end
                        elseif stable then
                            t.adoptUntil = nil
                            if published == nil or math.abs(published - f) > 0.01 then send(veh, t, f) end
                        elseif published ~= nil and math.abs(published - f) > 0.02 then
                            send(veh, t, nil)
                        end
                    else
                        t.owner = false
                        -- Comeca a corrigir quando o clone para (a replicacao terminou de chegar) e segue segurando
                        -- enquanto o valor publicado for o mesmo, senao a replicacao puxa o braco de volta.
                        if published then
                            if t.holding ~= published and stable then t.holding = published end
                            if t.holding == published and not approach(veh, published) then busy = true end
                        else
                            t.holding, trials[veh] = nil, nil
                        end
                    end
                end
            end
        end
        for veh in pairs(track) do if not seen[veh] then track[veh], trials[veh] = nil, nil end end
        Wait(busy and 0 or 100)
    end
end)

-- ---------------------------------------------------------------- diagnostico

local function rampDiag()
    local pos = GetEntityCoords(PlayerPedId())
    local best, bestD
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        local d = #(pos - GetEntityCoords(veh))
        if d < 20.0 and TowRampFraction(veh) and (not bestD or d < bestD) then best, bestD = veh, d end
    end
    if not best then return exports.whip_core:Notify(TowText('cable.ramp_none_near'), 'info', 5000) end
    local model = GetEntityModel(best)
    local bones = {}
    for _, name in ipairs({ 'tow_arm', 'tow_mount_a', 'tow_mount_b', 'digger_arm', 'digger_shovel_2', 'misc_a', 'misc_b', 'misc_c', 'arm_1' }) do
        if GetEntityBoneIndexByName(best, name) ~= -1 then bones[#bones + 1] = name end
    end
    local owner = NetworkGetEntityOwner(best)
    local idx = chosen[model]
    local line = ('[d11_guincho] rampadiag model=%s owner=%s me=%s local=%.3f published=%s native=%s bones=%s'):format(
        model, owner ~= -1 and GetPlayerServerId(owner) or '?', GetPlayerServerId(PlayerId()), TowRampFraction(best),
        tostring(TowRampTarget(best)), idx == nil and 'not tested' or idx == 0 and 'none'
            or METHODS[idx].name .. (METHODS[idx].inv and '-inv' or ''), table.concat(bones, ','))
    print(line)
    exports.whip_core:Notify(TowText('cable.ramp_report', TowRampFraction(best) * 100,
        TowRampTarget(best) and ('%.0f%%'):format(TowRampTarget(best) * 100) or '-'), 'info', 7000)
end

RegisterCommand('rampdiag', rampDiag, false)
RegisterCommand('rampadiag', rampDiag, false)   -- apelido pt (pt alias)
