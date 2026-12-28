-- D11Glyph: icone de script de terceiro (Font Awesome: 'fas fa-cash-register', 'box-open') -> glyph do prompt do WHIP
-- (whip_core/html/js/glyphs.js). O WHIP desenha nome desconhecido como TEXTO dentro do quadradinho, entao o que
-- nao tem par devolve nil e o prompt mostra a tecla.
-- Uso: client_script '@d11_lib/glyph.lua' no fxmanifest (antes do arquivo que usa); icon = D11Glyph.of(opt.icon).

D11Glyph = D11Glyph or {}

local VALID = {}
for name in ([[lock unlock lockpick door house_door hood_closed hood_open trunk_closed trunk_open trunk_lid garage car
    store stash turbo furnish theme house pickup bank deposit withdraw back fuel nozzle cash dollar talk phone bag
    emote id power headlights seat devtools place give eat respawn objective target pin star timer fail success info
    warning object ped camera person hands work biz shirt walk face cuffs search carry escort ems radio panel
    rope]]):gmatch('%S+') do VALID[name] = true end

-- Na ordem: a primeira palavra achada no nome vence (o mais especifico antes).
local BY_WORD = {
    { 'unlock', 'unlock' }, { 'lock-open', 'unlock' }, { 'handcuffs', 'cuffs' },
    { 'cash-register', 'cash' }, { 'sack-dollar', 'cash' }, { 'holding-dollar', 'cash' }, { 'money', 'cash' },
    { 'coins', 'cash' }, { 'wallet', 'cash' }, { 'receipt', 'cash' }, { 'dollar', 'dollar' },
    { 'basket', 'store' }, { 'cart', 'store' }, { 'shop', 'store' }, { 'store', 'store' },
    { 'vault', 'stash' }, { 'locker', 'stash' }, { 'box', 'bag' }, { 'archive', 'bag' }, { 'briefcase', 'bag' },
    { 'bag', 'bag' }, { 'jar', 'bag' },
    { 'hand-holding', 'pickup' }, { 'handshake', 'give' }, { 'hand', 'hands' },
    { 'door', 'door' }, { 'key', 'lock' }, { 'lock', 'lock' },
    { 'magnifying', 'search' }, { 'search', 'search' }, { 'eye', 'search' },
    { 'comment', 'talk' }, { 'message', 'talk' }, { 'phone', 'phone' },
    { 'screwdriver', 'work' }, { 'wrench', 'work' }, { 'toolbox', 'work' }, { 'hammer', 'work' }, { 'tools', 'work' },
    { 'bolt', 'power' }, { 'plug', 'power' }, { 'power', 'power' }, { 'fire', 'warning' },
    { 'user', 'person' }, { 'person', 'person' }, { 'people', 'person' }, { 'mask', 'face' },
    { 'shirt', 'shirt' }, { 'vest', 'shirt' },
    { 'garage', 'garage' }, { 'parking', 'garage' }, { 'car', 'car' }, { 'truck', 'car' }, { 'motorcycle', 'car' },
    { 'gas-pump', 'fuel' }, { 'utensils', 'eat' }, { 'burger', 'eat' },
    { 'id-card', 'id' }, { 'id-badge', 'id' }, { 'badge', 'id' },
    { 'clipboard', 'info' }, { 'file', 'info' }, { 'book', 'info' }, { 'info', 'info' }, { 'keyboard', 'panel' },
    { 'sliders', 'panel' }, { 'crosshairs', 'target' }, { 'bullseye', 'target' },
    { 'camera', 'camera' }, { 'video', 'camera' }, { 'clock', 'timer' }, { 'route', 'pin' }, { 'location', 'pin' },
    { 'map', 'pin' }, { 'star', 'star' }, { 'check', 'success' }, { 'xmark', 'fail' }, { 'trash', 'object' },
    { 'bank', 'bank' }, { 'building-columns', 'bank' }, { 'radio', 'radio' },
}

---@param icon any  nome do icone como o script original manda
---@return string|nil  glyph do WHIP, ou nil (o prompt mostra a tecla)
function D11Glyph.of(icon)
    if type(icon) ~= 'string' or icon == '' then return nil end
    local lower = icon:lower()
    if VALID[lower] then return lower end
    for _, pair in ipairs(BY_WORD) do
        if lower:find(pair[1], 1, true) then return pair[2] end
    end
    return nil
end
