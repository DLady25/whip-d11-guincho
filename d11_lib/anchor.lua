-- D11Anchor: onde fica o ponto de interacao (prompt) de um prop/entidade. Regra do D11:
-- NUNCA no centro do modelo. Fica na FRENTE (face longa, um pouco para fora, altura de mao) ou em CIMA
-- (objetos baixos, ex.: maco de dinheiro no chao), calculado pela caixa do modelo (GetModelDimensions).
-- O offset volta no espaco do proprio prop, o mesmo do whip_core: x = lado, y = para fora da face, z = cima.
-- Uso: client_script '@d11_lib/anchor.lua' no fxmanifest (antes do arquivo que usa) + ensure d11_lib antes no server.cfg.
--   at = { model = lista, perModel = D11Anchor.perModel(lista), faces = 2 }   -- prop de mapa, as duas faces longas
--   at = D11Anchor.at(e)                                                        -- entidade avulsa (objeto/ped/carro)
--
-- PADRAO DE PROMPT D11 = o da porta do carro do WHIP: uma PLACA colada na face (heading = para onde a face
-- olha), nunca um ponto solto no ar virado para a camera, e do mesmo tamanho (sizeRange 1.1, scale 1.32).
--   AddAction(D11Anchor.look({ id = ..., at = D11Anchor.at(e), ... }))
-- Ped (peito) e topo de objeto baixo continuam de frente para quem olha (sem face onde colar).

D11Anchor = D11Anchor or {}

local GAP = 0.03        -- m para fora da face: a placa fica colada nela, como na porta do carro
local TOP_GAP = 0.15    -- m acima do topo (objeto baixo: o ponto fica de frente para quem olha)
local HAND = 1.0        -- m acima da base: altura de mao
local LOW = 0.45        -- objeto mais baixo que isso recebe o ponto em cima
local CHEST = vector3(0.0, 0.45, 0.25)   -- ped: na frente do peito
D11Anchor.PED_CHEST = CHEST

-- Tamanho do prompt da porta do carro (whip_core/client/vehicle_prompts.lua: activeRange 1.1, scale 1.32).
D11Anchor.SIZE_RANGE, D11Anchor.SCALE = 1.1, 1.32

--- Poe no def do AddAction/AddPoint o tamanho padrao (o que o def ja trouxer fica). Devolve o mesmo def.
function D11Anchor.look(def)
    if type(def) ~= 'table' then return def end
    if def.sizeRange == nil then def.sizeRange = D11Anchor.SIZE_RANGE end
    if def.scale == nil then def.scale = D11Anchor.SCALE end
    return def
end

local function dims(hash)
    if not IsModelInCdimage(hash) then return nil end
    if not HasModelLoaded(hash) then
        RequestModel(hash)
        local deadline = GetGameTimer() + 3000
        while not HasModelLoaded(hash) and GetGameTimer() < deadline do Wait(0) end
        if not HasModelLoaded(hash) then return nil end
        SetModelAsNoLongerNeeded(hash)
    end
    return GetModelDimensions(hash)
end

--- Offset local a partir da caixa do modelo e o heading da placa (relativo a frente do modelo; nil no topo).
--- side = 1 (face +y/+x) ou -1. mode = 'auto' | 'front' | 'top'.
---@return vector3, number|nil
function D11Anchor.fromBox(min, max, side, mode)
    side, mode = side or 1, mode or 'auto'
    local h = max.z - min.z
    local cx, cy = (min.x + max.x) * 0.5, (min.y + max.y) * 0.5
    if mode == 'top' or (mode == 'auto' and h < LOW) then
        return vector3(cx, cy, max.z + TOP_GAP), nil
    end
    local z = min.z + math.min(HAND, math.max(0.3, h * 0.75))
    -- A frente e a face LONGA (a menor espessura e a profundidade): na cacamba, o lado da tampa/abertura.
    -- Heading no padrao do GTA: 0 olha para +y, 180 para -y, 90 para -x, 270 para +x.
    if (max.x - min.x) >= (max.y - min.y) then
        return vector3(cx, (side >= 0 and max.y or min.y) + side * GAP, z), side >= 0 and 0.0 or 180.0
    end
    return vector3((side >= 0 and max.x or min.x) + side * GAP, cy, z), side >= 0 and 270.0 or 90.0
end

--- Offset frontal (ou topo) de um modelo e o heading da placa; nil se o modelo nao existe. Pode esperar.
function D11Anchor.forModel(model, side, mode)
    local hash = type(model) == 'number' and model or joaat(model)
    local min, max = dims(hash)
    if not min then return nil end
    return D11Anchor.fromBox(min, max, side, mode)
end

--- perModel para AddAction { model = ... }: { [model] = { offset, heading } } de cada modelo. Pode esperar.
--- Com faces = 2 o whip_core espelha a placa na face de tras.
function D11Anchor.perModel(models, mode)
    local out = {}
    for _, m in ipairs(models) do RequestModel(type(m) == 'number' and m or joaat(m)) end
    for _, m in ipairs(models) do
        local off, heading = D11Anchor.forModel(m, 1, mode)
        if off then out[m] = { offset = off, heading = heading == nil and false or heading } end
    end
    return out
end

--- Offset (e heading da placa) para AddAction { entity = e }: ped = frente do peito; objeto/carro = face
--- voltada para o jogador agora (ou topo, se baixo). Nao espera: a entidade ja tem o modelo carregado.
---@return vector3|nil, number|nil
function D11Anchor.forEntity(entity, mode)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    if IsEntityAPed(entity) then return CHEST, nil end
    local min, max = GetModelDimensions(GetEntityModel(entity))
    local p = GetEntityCoords(PlayerPedId())
    local rel = GetOffsetFromEntityGivenWorldCoords(entity, p.x, p.y, p.z)
    local wide = (max.x - min.x) >= (max.y - min.y)
    local side = ((wide and rel.y or rel.x) >= 0) and 1 or -1
    return D11Anchor.fromBox(min, max, side, mode)
end

--- O `at` completo de uma entidade: { entity, offset, heading } (placa na face; ped e topo sem heading).
---@return table|nil
function D11Anchor.at(entity, mode)
    local off, heading = D11Anchor.forEntity(entity, mode)
    if not off then return nil end
    return { entity = entity, offset = off, heading = heading }
end
