-- d11_guincho (cliente): o app Guincho do celular. Um app só (ui/app/app.js) com um hospedeiro por celular:
--   qs-smartphone: app custom por iframe (ui/app/index.html), registrado por um watchdog;
--   whip_phone: módulo em mount mode (ui/app/whip.js), registrado com RegisterModule.
-- Nenhum celular é dependência: sem celular o trabalho segue pelo painel do chamado e pelos balcões.
-- Todo pedido do app, de qualquer celular, cai em appAction, que repassa ao SecureCallback d11_guincho:act.
local PHONE, APP, VERSION = 'qs-smartphone', 'd11tow', '20261227-doiscelulares'
local WPHONE, WAPP = 'whip_phone', 'guincho'
local RES = GetCurrentResourceName()
local W = exports.whip_core
local registered, pendingDetail = false, nil

local function hasApp()
    local ok, apps = pcall(function() return exports[PHONE]:getCustomApps() end)
    if ok and type(apps) == 'table' then for _, app in pairs(apps) do if type(app) == 'table' and app.id == APP then return true end end end
    return false
end

local function register()
    if GetResourceState(PHONE) ~= 'started' or (registered and hasApp()) then return end
    local ok, result = pcall(function()
        if hasApp() then exports[PHONE]:removeCustomApp(APP) end
        local ui = 'https://cfx-nui-' .. RES
        return exports[PHONE]:addCustomApp({ id = APP, label = TowText('phone.app_label'), creator = TowText('phone.app_creator'), category = 'Utilities', appStoreOnly = true, sizeMb = 2,
            description = TowText('phone.app_description'), icon = ui .. '/ui/app/icon.svg?v=20261221-noite',
            iframe = { url = ui .. '/ui/app/index.html?v=' .. VERSION .. '&lang=' .. TowLocaleName, wide = true },
            custom = { enabled = true, wide = true, sourceResource = RES, bridge = { enabled = true, allowedOrigins = { ui } } } })
    end)
    registered = ok and result ~= false and hasApp()
end

CreateThread(function() while true do register() Wait(registered and 15000 or 2000) end end)
AddEventHandler('onClientResourceStart', function(name) if name == PHONE or name == RES then registered = false end end)

-- whip_phone: o mesmo app como módulo (ele não aceita iframe). Registrado de novo quando o whip_phone reinicia.
Whip.registerWith(WPHONE, function()
    local ok, why = exports[WPHONE]:RegisterModule({ id = WAPP, script = 'ui/app/whip.js?v=' .. VERSION .. '&lang=' .. TowLocaleName })
    if not ok then print(('[d11_guincho] whip_phone refused the app: %s'):format(tostring(why))) end
end)

-- Teclado (só o iframe do qs-smartphone; o whip_phone cuida do próprio foco): enquanto um campo do app tem foco, o
-- jogo não recebe as teclas (aluguel curto renovado pelo iframe).
local typingUntil, previousKeepInput = 0, nil
RegisterNUICallback('tow:typing', function(data, cb)
    typingUntil = type(data) == 'table' and data.active == true and GetGameTimer() + 1500 or 0
    cb({ ok = true })
end)
local function releaseTyping()
    if previousKeepInput ~= nil then
        SetNuiFocusKeepInput(IsNuiFocused() and previousKeepInput or false)
        previousKeepInput = nil
    end
end
CreateThread(function()
    while true do
        if typingUntil > GetGameTimer() and IsNuiFocused() then
            if previousKeepInput == nil then previousKeepInput = IsNuiFocusKeepingInput() end
            SetNuiFocusKeepInput(false)
            DisableAllControlActions(0)
            Wait(0)
        else releaseTyping() Wait(50) end
    end
end)

local function nearbyVehicles()
    local origin, list = GetEntityCoords(PlayerPedId()), {}
    for _, v in ipairs(GetGamePool('CVehicle')) do
        local distance = #(GetEntityCoords(v) - origin)
        if distance <= 6.0 and NetworkGetEntityIsNetworked(v) then
            local display = GetDisplayNameFromVehicleModel(GetEntityModel(v))
            local label = GetLabelText(display)
            list[#list + 1] = { vehicle = NetworkGetNetworkIdFromEntity(v), plate = GetVehicleNumberPlateText(v):match('^%s*(.-)%s*$'),
                model = label ~= 'NULL' and label or display, distance = math.floor(distance * 10) / 10 }
        end
    end
    table.sort(list, function(a, b) return a.distance < b.distance end)
    return { ok = true, vehicles = list }
end

--- Todo pedido do app, de qualquer celular. cb recebe a tabela de resposta.
local function appAction(data, cb)
    if type(data) ~= 'table' or type(data.action) ~= 'string' then return cb({ ok = false, error = TowText('phone.bad_data') }) end
    local action = data.action
    if action == 'rent' or action == 'return' then return cb({ ok = false, error = TowText('phone.rent_in_person') }) end
    if action == 'vehicles' then return cb(nearbyVehicles()) end
    if action == 'repair' then
        TriggerServerEvent('d11_guincho:repair', tonumber(data.id))
        return cb({ ok = true })
    end
    data.action = nil
    local ok, r = pcall(function() return W:Callback('d11_guincho:act', action, data) end)
    r = ok and type(r) == 'table' and r or { ok = false, error = TowText('phone.service_down') }
    if action == 'gps' and r.ok then SetNewWaypoint(r.x + 0.0, r.y + 0.0) end
    if action == 'state' and r.ok then
        r.i18n, r.types = TowUi('app'), TowTypeMap()
        if pendingDetail then r.openDetail, pendingDetail = pendingDetail, nil end
    end
    cb(r)
end

-- Celulares de iframe (qs-smartphone) chamam daqui, da nossa própria página.
RegisterNUICallback('tow:action', appAction)

-- O whip_phone desenha o app dentro da página dele, que não alcança os nossos NUI callbacks. O app.request dele vai
-- ao servidor (d11_guincho:app), que entrega o pedido a este cliente e devolve a nossa resposta (server/job.lua).
RegisterNetEvent('d11_guincho:app', function(id, data)
    CreateThread(function()
        appAction(type(data) == 'table' and data or {}, function(r) TriggerServerEvent('d11_guincho:appReply', id, r) end)
    end)
end)

--- Qual celular o F6 abre: 'auto' (qs-smartphone se estiver ligado, senão whip_phone), 'whip' ou 'qs'.
--- Convar replicado: `setr d11_guincho_phone whip` no console do servidor troca na hora.
local function phonePref() return GetConvar('d11_guincho_phone', 'auto') end

local function openWhip()
    CreateThread(function()
        exports[WPHONE]:Open('phone')
        -- o Open carrega a sessão do SIM primeiro: só manda abrir o app com o celular já na tela, senão o pedido se perde
        local t = GetGameTimer() + 4000
        while not exports[WPHONE]:IsOpen() and GetGameTimer() < t do Wait(50) end
        if exports[WPHONE]:IsOpen() then exports[WPHONE]:Push(WAPP, 'show', {}) end
    end)
end

-- F6 no painel do chamado: abre o app direto no detalhe do chamado, no celular que estiver ligado.
function OpenTowApp(id)
    pendingDetail = tonumber(id)
    local pref = phonePref()
    if pref == 'whip' and GetResourceState(WPHONE) == 'started' then return openWhip() end
    if pref ~= 'whip' and GetResourceState(PHONE) == 'started' then
        if not hasApp() then register() end
        local ok, result = pcall(function() return exports[PHONE]:OpenPhoneApp(APP) end)
        if ok and result ~= false then return end
        return W:Notify(TowText('phone.install_app'), 'info', 6000)
    end
    if pref ~= 'qs' and GetResourceState(WPHONE) == 'started' then return openWhip() end
    W:Notify(TowText('phone.need_phone'), 'info', 6000)
end

AddEventHandler('onResourceStop', function(name) if name == RES then releaseTyping() end end)
