-- d11_guincho (cliente): /guinchocreator, o painel de gestao do guincho (ui/creator.js), em duas abas.
--   Trabalho: os pontos do trabalho (vagas, aluguel, devolucao, entrega, balcao) postos e movidos pelo gizmo do
--     whip_core (PlacePoint), nunca "na minha posicao"; renomear, vincular a vaga do aluguel, GPS, ir ate, remover,
--     chamado NPC de teste.
--   Veiculos: a calibracao de um guincho (port do d12-towtruck-creator da VPS): capturar a rampa fechada e aberta
--     (a plataforma e achada sozinha, TowPilot.detectPlatform), marcar os 7 pontos mirando no caminhao, conferir os
--     marcadores e salvar. O servidor grava (KVP 'profiles') e instala o perfil em todos.
-- O servidor confere a permissao em cada pedido (d11_guincho:creator).
local W = exports.whip_core
local P = TowPilot
local C = TowJobConfig
local open = false

local function say(msg, kind) W:Notify(msg, kind or 'info', 6000) end
local function ask(data)
    local r, why = W:Callback('d11_guincho:creator', data)
    if type(r) ~= 'table' then return { ok = false, error = why or TowText('creator.no_answer') } end
    return r
end

-- ---------------------------------------------------------------- perfis calibrados (todos os jogadores)

local function installProfile(name, p)
    if p then return P.installProfile(name, p) end
    if TowInitialProfiles[name] then P.installProfile(name, TowInitialProfiles[name]) else TowProfiles[name] = nil end
end
RegisterNetEvent('d11_guincho:profile', function(name, p) if source == 65535 then installProfile(name, p) end end)
CreateThread(function()
    while not exports.whip_core:IsPlayerLoaded() do Wait(1000) end
    for _ = 1, 12 do
        local r = W:Callback('d11_guincho:act', 'profiles', {})
        if type(r) == 'table' and r.ok then
            for name, p in pairs(r.profiles or {}) do installProfile(name, p) end
            return
        end
        Wait(5000)
    end
end)

-- ---------------------------------------------------------------- veiculo em calibracao

local KEYS = { 'cable', 'lock', 'entry', 'controls', 'front', 'left', 'right' }
local PLATFORM_KEYS = { lock = true, entry = true, front = true, left = true, right = true }
local veh = { tow = 0, model = nil, samples = {}, points = {}, bone = nil, markers = false }
local marking = nil

local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
local function xyz(v) return { x = v.x, y = v.y, z = v.z } end
local function valid() return veh.tow ~= 0 and DoesEntityExist(veh.tow) and veh.model ~= nil end

--- Origem e eixos (no mundo) de um osso, como o client/winch.lua le (mesma conta do frame()).
-- (-1 = prancha solta, o objeto do d11_flatbed: client/frame.lua)
local function boneAxes(tow, bone) return TowFrame(tow, bone) end
--- Guincho de prancha solta: a plataforma e a prancha, nao ha osso para descobrir com as capturas.
local function bedBone() if not veh.bone and TowBed(veh.tow) ~= 0 then veh.bone = TowBedBone end end
local function pointWorld(point)
    local o, a, b, c = boneAxes(veh.tow, point.bone)
    local f = point.offset
    return o + a * f.x + b * f.y + c * f.z
end

--- Um osso no quadro do chassi (posicao e eixos), para comparar fechada x aberta (TowPilot.detectPlatform).
local function boneSample(index)
    local o, a, b, c = boneAxes(veh.tow, index)
    local forward, right, up = GetEntityMatrix(veh.tow)
    local basis = {}
    for i, axis in ipairs({ a, b, c }) do basis[i] = { x = dot(axis, right), y = dot(axis, forward), z = dot(axis, up) } end
    return { index = index, position = xyz(GetOffsetFromEntityGivenWorldCoords(veh.tow, o.x, o.y, o.z)), axes = basis }
end

local function saveDraft()
    if valid() then
        SetResourceKvp('creator:draft:' .. veh.model, json.encode({ boneCount = GetEntityBoneCount(veh.tow),
            samples = veh.samples, points = veh.points, bone = veh.bone }))
    end
end

local function modelName(vehicle)
    local hash = GetEntityModel(vehicle)
    for _, name in ipairs(C.models) do if joaat(name) == hash then return name end end
    local _, name = P.profileForHash(hash)
    if name then return name end
    local arch = GetEntityArchetypeName(vehicle)
    return type(arch) == 'string' and arch ~= '' and arch:lower() or nil
end

local function selectTruck(vehicle)
    marking = nil
    veh = { tow = vehicle, model = modelName(vehicle), samples = {}, points = {}, bone = nil, markers = true }
    if not veh.model then veh.tow = 0 return false, TowText('creator.no_model') end
    local p = TowProfiles[veh.model]
    if p and p.boneCount == GetEntityBoneCount(vehicle) then
        veh.bone = p.bone
        veh.points = { cable = { bone = p.cableBone or p.bone, offset = xyz(p.cable) }, lock = { bone = p.bone, offset = xyz(p.lock) },
            entry = { bone = p.bone, offset = xyz(p.entry) }, controls = { bone = p.controls.bone, offset = xyz(p.controls.offset) } }
        if p.platformBounds then
            for _, k in ipairs({ 'front', 'left', 'right' }) do veh.points[k] = { bone = p.bone, offset = xyz(p.platformBounds[k]) } end
        end
    end
    local raw = GetResourceKvpString('creator:draft:' .. veh.model)
    local ok, draft = pcall(json.decode, raw or 'null')
    if ok and type(draft) == 'table' and draft.boneCount == GetEntityBoneCount(vehicle) then
        veh.samples, veh.points, veh.bone = draft.samples or {}, draft.points or veh.points, draft.bone or veh.bone
    end
    bedBone()
    return true
end

--- O guincho em que estou, ou o mais perto em 12 m (um com perfil antes de qualquer outro carro).
local function nearestTruck()
    local ped = PlayerPedId()
    local inside = GetVehiclePedIsIn(ped, false)
    if inside ~= 0 then return inside end
    local pos, best, score = GetEntityCoords(ped), 0, math.huge
    for _, v in ipairs(GetGamePool('CVehicle')) do
        local d = #(pos - GetEntityCoords(v))
        if d < 12.0 then
            local s = d + (P.profileForHash(GetEntityModel(v)) and 0.0 or 100.0)
            if s < score then best, score = v, s end
        end
    end
    return best
end

local function identifyPlatform()
    if not veh.samples.closed or not veh.samples.open then return nil, TowText('creator.need_samples') end
    local minimum = GetModelDimensions(GetEntityModel(veh.tow))
    local known = TowProfiles[veh.model]
    local bone = P.detectPlatform(veh.samples.closed, veh.samples.open, minimum, known and known.bone)
    if not bone then return nil, TowText('creator.no_platform') end
    veh.bone = bone
    saveDraft()
    return bone
end

local function moving(bone)
    local a, b = veh.samples.closed, veh.samples.open
    if not a or not b then return false end
    local p, q = a.bones[bone + 1], b.bones[bone + 1]
    if not p or not q then return false end
    for _, k in ipairs({ 'x', 'y', 'z' }) do if math.abs(p.position[k] - q.position[k]) > 0.01 then return true end end
    return false
end

local LABELS = { cable = TowText('creator.mark_cable'), lock = TowText('creator.mark_lock'), entry = TowText('creator.mark_entry'),
    controls = TowText('creator.mark_controls'), front = TowText('creator.mark_front'), left = TowText('creator.mark_left'),
    right = TowText('creator.mark_right') }

local function buildProfile()
    if not valid() then return nil, TowText('creator.pick_truck') end
    for _, k in ipairs(KEYS) do if not veh.points[k] then return nil, TowText('creator.missing_mark', LABELS[k]) end end
    local bone = veh.points.lock.bone
    for k in pairs(PLATFORM_KEYS) do
        if veh.points[k].bone ~= bone then return nil, TowText('creator.same_bone') end
    end
    local closed, opened
    local saved = TowProfiles[veh.model]
    if bone == TowBedBone then
        closed, opened = {}, { axes = {} }   -- prancha solta: sem captura (o resource dela diz se esta abaixada)
    elseif veh.samples.closed and veh.samples.open then
        if not moving(bone) then return nil, TowText('creator.bone_static') end
        closed, opened = veh.samples.closed.bones[bone + 1], veh.samples.open.bones[bone + 1]
    elseif saved and saved.bone == bone and saved.openPosition then
        closed, opened = { position = saved.closedPosition }, { position = saved.openPosition, axes = { [2] = saved.openForward } }
    else
        return nil, TowText('creator.capture_before')
    end
    local p = { bone = bone, boneCount = GetEntityBoneCount(veh.tow), cableBone = veh.points.cable.bone,
        cable = veh.points.cable.offset, lock = veh.points.lock.offset, entry = veh.points.entry.offset, controls = veh.points.controls,
        closedPosition = closed.position, openPosition = opened.position, openForward = opened.axes[2],
        platformBounds = { front = veh.points.front.offset, left = veh.points.left.offset, right = veh.points.right.offset } }
    local measured, why = P.measurePlatform(p)
    if not measured then return nil, why end
    p.maxWidth, p.maxLength = measured.maxWidth, measured.maxLength
    if not P.validProfile(veh.model, p) then return nil, TowText('creator.bad_profile') end
    return p, measured
end

local function vehicleView()
    if not valid() then
        if veh.tow ~= 0 then veh.tow = 0 end
        return nil
    end
    local saved = TowProfiles[veh.model]
    local marks = {}
    for _, k in ipairs(KEYS) do
        local pt = veh.points[k]
        marks[#marks + 1] = { key = k, label = LABELS[k], bone = pt and pt.bone or nil, platform = PLATFORM_KEYS[k] == true }
    end
    local p, extra = buildProfile()
    local label
    for i, name in ipairs(C.models) do if name == veh.model then label = C.modelLabels[i] end end
    return { model = veh.model, label = label or veh.model, boneCount = GetEntityBoneCount(veh.tow), bone = veh.bone,
        driving = GetVehiclePedIsIn(PlayerPedId(), false) == veh.tow,
        hasProfile = saved ~= nil, profileMatches = saved ~= nil and saved.boneCount == GetEntityBoneCount(veh.tow),
        closed = veh.samples.closed ~= nil, open = veh.samples.open ~= nil, marks = marks, markers = veh.markers,
        ready = p ~= nil, why = not p and extra or nil,
        measured = p and { width = extra.width, length = extra.length, maxWidth = p.maxWidth, maxLength = p.maxLength } or nil }
end

-- ---------------------------------------------------------------- painel

local KIND = {
    spawn = { label = TowText('creator.kind_spawn'), truck = true },
    rental = { label = TowText('creator.kind_rental'), ped = 's_m_m_autoshop_02' },
    ['return'] = { label = TowText('creator.kind_return'), truck = true },
    drop = { label = TowText('creator.kind_drop'), truck = true },
    lookup = { label = TowText('creator.kind_lookup'), ped = 's_m_m_autoshop_01' },
}

local state = { points = {}, profiles = {} }

local function snapshot()
    local here = GetEntityCoords(PlayerPedId())
    local list = {}
    for i, p in ipairs(state.points) do
        list[i] = { index = i, kind = p.kind, label = p.label, spawn = p.spawn,
            dist = math.floor(#(here - vector3(p.x, p.y, p.z)) + 0.5) }
    end
    local models = {}
    local listed = {}
    for i, name in ipairs(C.models) do
        listed[name] = true
        models[#models + 1] = { model = name, label = C.modelLabels[i] or name }
    end
    for _, pr in ipairs(state.profiles) do
        if not listed[pr.model] then models[#models + 1] = { model = pr.model, label = pr.model } end
    end
    for _, m in ipairs(models) do
        for _, pr in ipairs(state.profiles) do
            if pr.model == m.model then m.saved, m.initial, m.boneCount = pr.saved, pr.initial, pr.boneCount end
        end
        m.calibrated = TowProfiles[m.model] ~= nil
    end
    return { points = list, models = models, vehicle = vehicleView() }
end

local function show(on, tab)
    open = on
    SetNuiFocus(on, on)
    SendNUIMessage({ action = 'creator', open = on, tab = tab, state = on and snapshot() or nil, t = TowUi('creator') })
end

local function refresh(r)
    if type(r) == 'table' then
        if r.points then state.points = r.points end
        if r.profiles then state.profiles = r.profiles end
    end
end

local function openCreator()
    CreateThread(function()
        local r = ask({ action = 'list' })
        if not r.ok then return say(r.error or TowText('creator.no_permission'), 'error') end
        refresh(r)
        show(true)
    end)
end

RegisterCommand('towcreator', openCreator, false)
RegisterCommand('guinchocreator', openCreator, false)   -- apelido pt (pt alias)

RegisterNetEvent('d11_guincho:points', function(list) if source == 65535 and type(list) == 'table' then state.points = list end end)

RegisterNUICallback('creator:close', function(_, cb) show(false) cb({ ok = true }) end)
RegisterNUICallback('creator:state', function(_, cb) cb({ ok = true, state = snapshot() }) end)
RegisterNUICallback('creator:call', function(d, cb)
    CreateThread(function()
        local r = ask(type(d) == 'table' and d or {})
        refresh(r)
        r.state = snapshot()
        cb(r)
    end)
end)

RegisterNUICallback('creator:gps', function(d, cb)
    local p = state.points[tonumber(d.index) or 0]
    if p then SetNewWaypoint(p.x + 0.0, p.y + 0.0) end
    cb({ ok = p ~= nil })
end)
RegisterNUICallback('creator:goto', function(d, cb)
    local p = state.points[tonumber(d.index) or 0]
    if not p then return cb({ ok = false, error = TowText('creator.no_such_point') }) end
    local ped = PlayerPedId()
    -- Ao lado do ponto (nao em cima do atendente nem dentro da vaga), virado para ele.
    local h = math.rad((p.h or 0.0) + 0.0)
    SetPedCoordsKeepVehicle(ped, p.x - math.sin(h) * 2.0, p.y + math.cos(h) * 2.0, p.z)
    cb({ ok = true })
end)

-- Contorno do guincho em volta do fantasma do gizmo (a seta mostra a frente), como a vaga da van do GoPostal.
local function truckBox(stop)
    local hash = joaat(C.models[1])
    RequestModel(hash)
    local deadline = GetGameTimer() + 3000
    while not HasModelLoaded(hash) and GetGameTimer() < deadline do Wait(0) end
    if not HasModelLoaded(hash) then return end
    local mn, mx = GetModelDimensions(hash)
    SetModelAsNoLongerNeeded(hash)
    local ghost = joaat('prop_mp_placement_sm')
    CreateThread(function()
        while not stop.done do
            local cam = GetFinalRenderedCamCoord()
            local e = GetClosestObjectOfType(cam.x, cam.y, cam.z, 80.0, ghost, false, false, false)
            if e ~= 0 then
                local p, heading = GetEntityCoords(e), GetEntityHeading(e)
                local rad = math.rad(heading)
                local c, s = math.cos(rad), math.sin(rad)
                local function at(lx, ly, lz) return vector3(p.x + lx * c - ly * s, p.y + lx * s + ly * c, p.z + lz) end
                local base, top = {}, {}
                for i, q in ipairs({ { mn.x, mn.y }, { mx.x, mn.y }, { mx.x, mx.y }, { mn.x, mx.y } }) do
                    base[i], top[i] = at(q[1], q[2], 0.05), at(q[1], q[2], mx.z - mn.z)
                end
                for i = 1, 4 do
                    local j = i % 4 + 1
                    DrawLine(base[i].x, base[i].y, base[i].z, base[j].x, base[j].y, base[j].z, 98, 181, 255, 255)
                    DrawLine(top[i].x, top[i].y, top[i].z, top[j].x, top[j].y, top[j].z, 98, 181, 255, 140)
                    DrawLine(base[i].x, base[i].y, base[i].z, top[i].x, top[i].y, top[i].z, 98, 181, 255, 140)
                end
                local nose = at(0.0, mx.y + 0.8, 0.6)
                DrawMarker(2, nose.x, nose.y, nose.z, 0, 0, 0, 90.0, 0.0, heading + 180.0, 0.5, 0.5, 0.5, 98, 181, 255, 220, false, false, 2, false, nil, nil, false)
            end
            Wait(0)
        end
    end)
end

RegisterNUICallback('creator:place', function(d, cb)
    local kind = KIND[d.kind]
    if not kind then return cb({ ok = false, error = TowText('creator.bad_kind') }) end
    local index = tonumber(d.index)
    local old = index and state.points[index]
    show(false)
    CreateThread(function()
        local stop = {}
        if kind.truck then truckBox(stop) end
        local at = old and { x = old.x, y = old.y, z = old.z - (kind.truck and 1.0 or 0.0), w = old.h or 0.0 } or nil
        local spot, why = W:PlacePoint({ model = kind.ped, ped = kind.ped ~= nil, at = at,
            label = kind.label .. (d.label and (' · ' .. d.label) or '') })
        stop.done = true
        local r
        if not spot then
            r = { ok = false, error = why == 'cancelled' and TowText('creator.cancelled') or TowText('creator.place_failed', tostring(why)) }
        else
            -- Os pontos guardam a altura de quem esta em pe (como os da VPS): o fantasma do veiculo fica no chao.
            local z = spot.z + (kind.truck and 1.0 or 0.0)
            local data = { x = spot.x, y = spot.y, z = z, h = spot.w or 0.0 }
            if old then data.action, data.index = 'move', index
            else data.action, data.kind, data.label, data.spawn = 'add', d.kind, d.label, d.spawn end
            r = ask(data)
            refresh(r)
        end
        show(true, 'job')
        SendNUIMessage({ action = 'creator', toast = r.ok and (old and TowText('creator.point_moved') or TowText('creator.point_created')) or r.error, error = not r.ok })
        cb(r)
    end)
end)

-- Pontos do trabalho desenhados no mundo enquanto o painel esta aberto (cor por tipo, seta = direcao).
local COLORS = { spawn = { 98, 181, 255 }, rental = { 255, 191, 120 }, ['return'] = { 168, 197, 170 }, drop = { 224, 164, 158 }, lookup = { 217, 178, 106 } }
CreateThread(function()
    while true do
        if open and #state.points > 0 then
            local here = GetEntityCoords(PlayerPedId())
            for _, p in ipairs(state.points) do
                if #(here - vector3(p.x, p.y, p.z)) < 120.0 then
                    local c = COLORS[p.kind] or { 255, 255, 255 }
                    DrawMarker(1, p.x, p.y, p.z - 1.0, 0, 0, 0, 0, 0, 0, 0.8, 0.8, 0.25, c[1], c[2], c[3], 160, false, false, 2, false, nil, nil, false)
                    DrawMarker(2, p.x, p.y, p.z, 0, 0, 0, 90.0, 0.0, (p.h or 0.0) + 180.0, 0.4, 0.4, 0.4, c[1], c[2], c[3], 220, false, false, 2, false, nil, nil, false)
                end
            end
            Wait(0)
        else
            Wait(400)
        end
    end
end)

-- ---------------------------------------------------------------- aba Veiculos

local function startMark(key)
    if not valid() then return false, TowText('creator.pick_truck') end
    local bone = veh.points[key] and veh.points[key].bone or nil
    if PLATFORM_KEYS[key] then
        if not veh.bone then
            local found, why = identifyPlatform()
            if not found then return false, why end
        end
        bone = veh.bone
    end
    bone = bone or veh.bone or 0
    veh.markers = true
    marking = { key = key, bone = bone, depth = 3.0, manual = false }
    return true
end

RegisterNUICallback('creator:vehicle', function(d, cb)
    local what = d.what
    local ok, why = true, nil
    if what == 'select' then
        local v = nearestTruck()
        if v == 0 then ok, why = false, TowText('creator.get_in_truck') else ok, why = selectTruck(v) end
    elseif what == 'spawn' then
        if type(d.model) ~= 'string' or not d.model:match('^[%w_]+$') then ok, why = false, TowText('creator.bad_model')
        else
            ExecuteCommand('car ' .. d.model)
            CreateThread(function()
                local deadline = GetGameTimer() + 8000
                repeat Wait(250) until GetVehiclePedIsIn(PlayerPedId(), false) ~= 0 or GetGameTimer() > deadline
                local v = GetVehiclePedIsIn(PlayerPedId(), false)
                if v ~= 0 then selectTruck(v) end
                SendNUIMessage({ action = 'creator', state = snapshot() })
            end)
        end
    elseif not valid() then
        ok, why = false, TowText('creator.pick_truck_first')
    elseif what == 'sample' then
        if d.which ~= 'closed' and d.which ~= 'open' then ok, why = false, TowText('creator.bad_sample')
        elseif GetEntitySpeed(veh.tow) > 0.1 then ok, why = false, TowText('creator.park_first')
        else
            local bones = {}
            for i = 0, GetEntityBoneCount(veh.tow) - 1 do bones[#bones + 1] = boneSample(i) end
            veh.samples[d.which] = { bones = bones }
            if veh.samples.closed and veh.samples.open then
                local found, reason = identifyPlatform()
                if not found then ok, why = false, reason end
            end
            saveDraft()
        end
    elseif what == 'mark' then
        if not LABELS[d.key] then ok, why = false, TowText('creator.bad_point')
        else
            ok, why = startMark(d.key)
            if ok then show(false) end
        end
    elseif what == 'markers' then
        veh.markers = not veh.markers
    elseif what == 'clear' then
        veh.samples, veh.points, veh.bone = {}, {}, nil
        bedBone()
        DeleteResourceKvp('creator:draft:' .. veh.model)
    elseif what == 'json' then
        local p, reason = buildProfile()
        if not p then ok, why = false, reason else return cb({ ok = true, json = json.encode({ model = veh.model, profile = p }), state = snapshot() }) end
    elseif what == 'save' then
        local p, reason = buildProfile()
        if not p then ok, why = false, reason
        else
            return CreateThread(function()
                local r = ask({ action = 'profileSave', model = veh.model, profile = p })
                refresh(r)
                if r.ok then installProfile(veh.model, p) DeleteResourceKvp('creator:draft:' .. veh.model) end
                r.state = snapshot()
                cb(r)
            end)
        end
    end
    cb({ ok = ok, error = why, state = snapshot() })
end)

--- Onde a mira encosta no guincho (ou, no modo manual, a `depth` m da camera).
local function aimPoint()
    local c, r = GetFinalRenderedCamCoord(), GetFinalRenderedCamRot(2)
    local pitch, yaw = math.rad(r.x), math.rad(r.z)
    local dir = vector3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch))
    if marking.manual then return c + dir * marking.depth, true end
    local to = c + dir * 30.0
    local ray = StartExpensiveSynchronousShapeTestLosProbe(c.x, c.y, c.z, to.x, to.y, to.z, 2 + 16, PlayerPedId(), 7)
    local _, hit, point, _, ent = GetShapeTestResult(ray)
    if (hit == 1 or hit == true) and (ent == veh.tow or (ent ~= 0 and ent == TowBed(veh.tow))) then marking.depth = #(point - c) return point, true end
    if hit == 1 or hit == true then return point, false end
    return nil, false
end

local function help(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, false, -1)
end

local function finishMark(saved)
    marking = nil
    show(true, 'vehicle')
    if saved then SendNUIMessage({ action = 'creator', toast = TowText('creator.point_marked') }) end
end

CreateThread(function()
    while true do
        if veh.markers and valid() then
            if veh.bone then
                local b = boneAxes(veh.tow, veh.bone)
                DrawMarker(28, b.x, b.y, b.z, 0, 0, 0, 0, 0, 0, 0.10, 0.10, 0.10, 0, 220, 255, 180, false, false, 2, false, nil, nil, false)
            end
            for key, point in pairs(veh.points) do
                local w = pointWorld(point)
                local hot = marking and marking.key == key
                DrawMarker(28, w.x, w.y, w.z, 0, 0, 0, 0, 0, 0, 0.07, 0.07, 0.07, 255, hot and 80 or 180, 0, 220, false, false, 2, false, nil, nil, false)
            end
            if marking then
                local count = GetEntityBoneCount(veh.tow)
                DisablePlayerFiring(PlayerId(), true)
                DisableControlAction(0, 14, true) DisableControlAction(0, 15, true)
                DisableControlAction(0, 200, true) DisableControlAction(0, 199, true)
                local first = TowBed(veh.tow) ~= 0 and TowBedBone or 0   -- com prancha solta, ela entra na lista como -1
                if IsControlJustPressed(0, 174) then marking.bone = first + (marking.bone - first - 1) % (count - first) end
                if IsControlJustPressed(0, 175) then marking.bone = first + (marking.bone - first + 1) % (count - first) end
                if IsControlJustPressed(0, 47) then marking.manual = not marking.manual end
                if IsDisabledControlJustPressed(0, 15) then marking.depth = math.min(10.0, marking.depth + 0.02) end
                if IsDisabledControlJustPressed(0, 14) then marking.depth = math.max(0.2, marking.depth - 0.02) end
                local o = boneAxes(veh.tow, marking.bone)
                local hit, ok = aimPoint()
                if hit then
                    DrawMarker(28, hit.x, hit.y, hit.z, 0, 0, 0, 0, 0, 0, 0.045, 0.045, 0.045, ok and 0 or 255, ok and 255 or 0, 0, 230, false, false, 2, false, nil, nil, false)
                    DrawLine(o.x, o.y, o.z, hit.x, hit.y, hit.z, 0, 220, 255, 180)
                end
                DrawRect(0.5, 0.5, 0.003, 0.005, 255, 255, 255, 220)
                help(TowText('creator.help_line',
                    LABELS[marking.key], marking.bone == TowBedBone and TowText('creator.help_bed') or TowText('creator.help_bone', marking.bone),
                    PLATFORM_KEYS[marking.key] and TowText('creator.help_platform') or '',
                    marking.manual and TowText('creator.help_manual') or (ok and TowText('creator.help_on_truck') or TowText('creator.help_aim')), marking.depth))
                if IsControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then
                    finishMark(false)
                elseif IsControlJustPressed(0, 191) or IsControlJustPressed(0, 38) then
                    if hit and ok and #(hit - GetEntityCoords(veh.tow)) < 15.0 then
                        local bo, a, b, c = boneAxes(veh.tow, marking.bone)
                        local delta = hit - bo
                        veh.points[marking.key] = { bone = marking.bone, offset = { x = dot(delta, a), y = dot(delta, b), z = dot(delta, c) } }
                        if PLATFORM_KEYS[marking.key] then veh.bone = marking.bone end
                        saveDraft()
                        finishMark(true)
                    else
                        say(TowText('creator.aim_or_manual'), 'error')
                    end
                end
            end
            Wait(0)
        else
            if marking then finishMark(false) end
            Wait(250)
        end
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    if open then SetNuiFocus(false, false) end
end)
