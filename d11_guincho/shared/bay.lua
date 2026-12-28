-- Vaga de devolucao do guincho alugado: regra pura (sem natives), a mesma no cliente (cor da vaga) e no servidor
-- (aceitar a devolucao). p = ponto 'return' {x, y, z, h}; heading do GTA (0 = norte, cresce para a esquerda).
TowBay = {}

local function cfg() return (TowJobConfig and TowJobConfig.returnBay) or {} end

-- Eixos da vaga: frente (para onde o heading aponta) e direita.
local function axes(h)
    local r = math.rad(h or 0.0)
    return -math.sin(r), math.cos(r), math.cos(r), math.sin(r)
end

--- Os 4 cantos no chao (x, y), em volta: traseira-esquerda, traseira-direita, frente-direita, frente-esquerda.
function TowBay.corners(p)
    local c = cfg()
    local hl, hw = (c.length or 10.5) * 0.5, (c.width or 3.4) * 0.5
    local fx, fy, rx, ry = axes(p.h)
    local out = {}
    for i, s in ipairs({ { -1, -1 }, { -1, 1 }, { 1, 1 }, { 1, -1 } }) do
        local a, b = s[1] * hl, s[2] * hw
        out[i] = { x = p.x + fx * a + rx * b, y = p.y + fy * a + ry * b }
    end
    return out
end

--- O guincho (centro x, y, z e heading h) esta dentro da vaga?
function TowBay.inside(p, x, y, z, h)
    local c = cfg()
    if math.abs((z or p.z) - p.z) > 3.0 then return false end
    local fx, fy, rx, ry = axes(p.h)
    local dx, dy = x - p.x, y - p.y
    if math.abs(dx * fx + dy * fy) > (c.along or 2.0) or math.abs(dx * rx + dy * ry) > (c.across or 1.0) then return false end
    local diff = math.abs(((h or 0.0) - (p.h or 0.0) + 180.0) % 360.0 - 180.0)
    local limit = c.angle or 20.0
    return diff <= limit or diff >= 180.0 - limit
end

--- Onde fica o prompt "Devolver guincho": do lado esquerdo da vaga (lado do motorista), no meio do comprimento e
--- 0,8 m para fora da linha (nunca no meio da vaga, onde o caminhao fica). O cliente o poe em pe na altura do peito
--- e nao usa mais o heading devolvido aqui (ele se vira para a camera); o heading fica para quem precisar.
function TowBay.promptSpot(p)
    local c = cfg()
    local _, _, rx, ry = axes(p.h)
    local off = (c.width or 3.4) * 0.5 + 0.8
    return p.x - rx * off, p.y - ry * off, ((p.h or 0.0) - 90.0) % 360.0
end
