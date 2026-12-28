-- Idioma do d11_guincho. Language of d11_guincho.
--
--   setr d11_guincho_locale en   (default) -> locales/en.lua
--   setr d11_guincho_locale pt            -> locales/pt.lua (pt-BR; also accepts "pt-br"/"pt-BR")
--
-- Every string the player can read lives in locales/<code>.lua. To add a language, copy locales/en.lua, translate
-- the values (never the keys), add the file to shared_scripts in fxmanifest.lua and set the convar to its code.
-- Missing keys fall back to English, so a half-translated file still works.
--
-- Lua side:  TowText('job.no_rental')            -> the string
--            TowText('job.paid', 500)            -> string.format with the arguments
-- NUI side:  TowUi('rental')                     -> the table sent to the screen with its data
TowLocales = TowLocales or {}

local function code()
    local c = (GetConvar('d11_guincho_locale', 'en') or 'en'):lower():gsub('[^%a]', '')
    return c == 'ptbr' and 'pt' or c
end
TowLocaleName = code()

local function table_of(name) return TowLocales[name] end

--- The active table, with English behind it for anything the translation is missing.
local function active()
    local t = table_of(TowLocaleName) or table_of('en') or {}
    return t, table_of('en') or {}
end

--- A string by dotted key: TowText('ui.app.title'), with optional string.format arguments.
function TowText(key, ...)
    local t, en = active()
    local node, fallback = t, en
    for part in key:gmatch('[^%.]+') do
        node = type(node) == 'table' and node[part] or nil
        fallback = type(fallback) == 'table' and fallback[part] or nil
    end
    local s = node or fallback or key
    if type(s) ~= 'string' then return key end
    if select('#', ...) > 0 then
        local ok, out = pcall(string.format, s, ...)
        return ok and out or s
    end
    return s
end

--- A whole screen's dictionary, for SendNUIMessage: TowUi('rental'). English fills any gap, key by key.
function TowUi(screen)
    local t, en = active()
    local mine = type(t.ui) == 'table' and t.ui[screen] or nil
    local base = type(en.ui) == 'table' and en.ui[screen] or nil
    if not mine then return base or {} end
    if not base or mine == base then return mine end
    local out = {}
    for k, v in pairs(base) do out[k] = v end
    for k, v in pairs(mine) do out[k] = v end
    return out
end

-- Call types are stored in the records (KVP) as fixed internal values, in Portuguese for historic reasons. They are
-- identifiers, never shown raw: TowTypeLabel turns one into the player's language, and TowTypeMap goes to the NUI.
TowTypes = { ['Polícia'] = 'police', ['Particular'] = 'private', NPC = 'npc', ['Irregularidade'] = 'irregular' }

function TowTypeLabel(value) return TowText('type.' .. (TowTypes[value] or 'npc')) end

function TowTypeMap()
    local out = {}
    for value, key in pairs(TowTypes) do out[value] = TowText('type.' .. key) end
    return out
end
