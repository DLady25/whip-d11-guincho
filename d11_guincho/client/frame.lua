-- d11_guincho (cliente): o quadro da plataforma de um guincho (origem e eixos no mundo).
-- Guincho comum: a plataforma e um osso do proprio caminhao. Guincho de prancha solta (TowPilot.beds, hoje o
-- d11_flatbed): a prancha e um objeto a parte, criado e movido em cada jogo pelo resource do caminhao; os pontos
-- marcados com o "osso" TowBedBone (-1) ficam no quadro dela.
TowBedBone = -1
local cache = {}   -- [caminhao] = { obj, at }

local function provider(tow)
    local resource = TowPilot.bedResource(GetEntityModel(tow))
    if resource and GetResourceState(resource) == 'started' then return resource end
end

--- O objeto da prancha deste caminhao neste jogo, ou 0.
function TowBed(tow)
    local now = GetGameTimer()
    local c = cache[tow]
    if c and now - c.at < 500 and (c.obj == 0 or DoesEntityExist(c.obj)) then return c.obj end
    local obj = 0
    local resource = provider(tow)
    if resource then
        local ok, found = pcall(function() return exports[resource]:bed(tow) end)
        if ok and found and found ~= 0 and DoesEntityExist(found) then obj = found end
    end
    if not c then c = {} cache[tow] = c end
    c.obj, c.at = obj, now
    return obj
end

--- A prancha solta esta abaixada para carregar (ponta no chao ou fim do curso)?
function TowBedLowered(tow)
    local resource = provider(tow)
    if not resource then return false end
    local ok, low = pcall(function() return exports[resource]:lowered(tow) end)
    return ok and low == true
end

--- Onde a prancha solta esta presa no caminhao: y, z e inclinacao em graus (presa no osso 0, em (0, y, z), girada
--- (graus, 0, 0)). nil sem prancha.
function TowBedPose(tow)
    local resource = provider(tow)
    if not resource then return nil end
    local ok, y, z, deg = pcall(function() return exports[resource]:pose(tow) end)
    if ok and type(y) == 'number' and type(z) == 'number' and type(deg) == 'number' then return y, z, deg end
end

--- Para onde a prancha solta esta indo: 1 abrindo, -1 recolhendo, 0 parada.
function TowBedMoving(tow)
    local resource = provider(tow)
    if not resource then return 0 end
    local ok, dir = pcall(function() return exports[resource]:moving(tow) end)
    return ok and type(dir) == 'number' and dir or 0
end

--- Fracao aberta da prancha solta (0 recolhida, 1 toda aberta), ou nil.
function TowBedFraction(tow)
    local resource = provider(tow)
    if not resource then return nil end
    local ok, f = pcall(function() return exports[resource]:fraction(tow) end)
    return ok and type(f) == 'number' and f or nil
end

--- Comando do painel lateral: 1 abre ate o chao, -1 recolhe tudo, 0 para.
function TowBedMove(tow, dir)
    local resource = provider(tow)
    if not resource then return false end
    local ok, done = pcall(function() return exports[resource]:move(tow, dir) end)
    return ok and done == true
end

--- Origem e eixos (direita, frente, cima) no mundo do osso `bone` do guincho, ou da prancha solta (TowBedBone).
function TowFrame(tow, bone)
    if bone == TowBedBone then
        local obj = TowBed(tow)
        local forward, right, up, origin = GetEntityMatrix(obj ~= 0 and obj or tow)
        return origin, right, forward, up
    end
    local origin = GetWorldPositionOfEntityBone(tow, bone)
    local r = GetWorldRotationOfEntityBone(tow, bone)
    local x, y, z = math.rad(r.x), math.rad(r.y), math.rad(r.z)
    local cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    return origin, vector3(cz * cy - sz * sx * sy, sz * cy + cz * sx * sy, -cx * sy), vector3(-sz * cx, cz * cx, sx),
        vector3(cz * sy + sz * sx * cy, sz * sy - cz * sx * cy, cx * cy)
end

CreateThread(function()
    while true do
        Wait(30000)
        for tow in pairs(cache) do if not DoesEntityExist(tow) then cache[tow] = nil end end
    end
end)
