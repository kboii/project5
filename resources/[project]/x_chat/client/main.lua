-- ════════════════════════════════════════════════════════════════════════
-- x_chat - Client köprüsü (sistem chat'in yerini alır)
-- 'T' ile açılır (eskiden client'a gömülü sistem chat'in tuşuydu — resource
-- olarak devraldığımızda aynı tuşu biz talep ediyoruz). NUI'ye yalnız
-- ilettiği şey: chat:addMessage / chat:addSuggestion / chat:removeSuggestion
-- / chat:clear — hem RegisterNetEvent (server→client) HEM AddEventHandler
-- (aynı client'taki başka bir resource'un yerel TriggerEvent'i, ör.
-- project-rpchat'in /me-/do suggestion kaydı) olarak dinlenir; cfx `chat`
-- kaynağının ikisini de desteklemesiyle birebir aynı.
-- ════════════════════════════════════════════════════════════════════════

local chatOpen = false

local function forward(action, ...)
    SendNUIMessage({ action = action, args = { ... } })
end

-- ── Aç / kapat ────────────────────────────────────────────────────────────

local function openChat()
    if chatOpen then return end

    -- x_ui üzerinden açık bir menü (kıyafet, berber, telefon, banka, ...) zaten
    -- focus tutuyorsa T'ye basmak chat'i o menünün ÜSTÜNE bindirip focus'u
    -- çalardı (input kutusu görünür ama menü altta tıklanamaz kalırdı). x_chat
    -- x_ui'ye bağımlı değildir, bu yüzden export çağrısı pcall'lu — x_ui hiç
    -- yoksa veya export bulunamazsa chat normal şekilde açılmaya devam eder.
    local ok, focusHeld = pcall(function() return exports['x_ui']:IsFocusHeld() end)
    if ok and focusHeld then return end

    chatOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'openInput' })
end

RegisterCommand('+chat', openChat, false)
RegisterKeyMapping('+chat', 'Sohbeti Aç', 'keyboard', 'T')

-- İstemcide kayıtlı komutları GetRegisteredCommands() ile tarar (case-insensitive).
local function isClientCommand(cmdName)
    for _, c in ipairs(GetRegisteredCommands()) do
        if c.name:lower() == cmdName:lower() then return true end
    end
    return false
end

RegisterNUICallback('chatResult', function(data, cb)
    chatOpen = false
    SetNuiFocus(false, false)

    local msg = data and tostring(data.message or '') or ''
    if msg ~= '' then
        if msg:sub(1, 1) == '/' then
            local rest    = msg:sub(2)
            local cmdName = rest:match('^(%S+)') or rest
            ExecuteCommand(rest)

            -- KRİTİK: ExecuteCommand istemcide kayıtlı olmayan bir komutu
            -- native'in kendi yönlendirmesiyle otomatik sunucuya iletir
            -- (server'da kayıtlıysa orada çalışır) — ama komut NE İSTEMCİDE
            -- NE DE SUNUCUDA kayıtlıysa oyuncuya HİÇBİR geri bildirim
            -- verilmez, "Bilinmeyen komut" yazısı hiç çıkmazdı (bildirilen
            -- bug). İstemcide bulunamadıysa sunucuya da var mı diye sorulur;
            -- o da bulamazsa aşağıdaki 'x_chat:server:checkCommand' handler'ı
            -- chat:addMessage ile uyarıyı gösterir.
            if not isClientCommand(cmdName) then
                TriggerServerEvent('x_chat:server:checkCommand', cmdName)
            end
        else
            TriggerServerEvent('_chat:messageEntered', GetPlayerName(PlayerId()), nil, msg)
        end
    end
    cb('ok')
end)

RegisterNUICallback('chatClose', function(_, cb)
    chatOpen = false
    SetNuiFocus(false, false)
    cb('ok')
end)

-- ── Standart chat event yüzeyi (server-tetiklemeli + yerel-tetiklemeli) ──────

local function onAddMessage(msg) forward('addMessage', msg) end
RegisterNetEvent('chat:addMessage')
AddEventHandler('chat:addMessage', onAddMessage)

local function onAddSuggestion(name, help, params) forward('addSuggestion', name, help, params) end
RegisterNetEvent('chat:addSuggestion')
AddEventHandler('chat:addSuggestion', onAddSuggestion)

local function onRemoveSuggestion(name) forward('removeSuggestion', name) end
RegisterNetEvent('chat:removeSuggestion')
AddEventHandler('chat:removeSuggestion', onRemoveSuggestion)

local function onClear() forward('clear') end
RegisterNetEvent('chat:clear')
AddEventHandler('chat:clear', onClear)
