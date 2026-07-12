-- x_business - Client main
-- NUI orkestrasyon: yönetim panelini x_ui'nin paylaşılan host'unda aç/kapat,
-- panel aksiyonlarını server'a ilet (x_bank/client/main.lua deseni).
-- Güvenlik sınırı SESSION + server-side permission'dır; client hiçbir karar
-- vermez.

local nuiOpen   = false
local panelData = nil  -- { businessId, sessionId }

-- zones.lua'nın marker/E-tuşu proximity thread'i bu bayrağı okuyup panel
-- zaten açıkken kendini durdurur (bkz. x_clothing/x_barber'daki aynı düzeltme
-- — aksi halde panel açıkken de "~INPUT_CONTEXT~" hatırlatıcısı her 1000ms'de
-- yeniden tetiklenip yanıp sönüyordu).
function IsBusinessUiOpen()
    return nuiOpen
end

RegisterNetEvent('x_business:client:openPanel', function(data)
    if nuiOpen then return end
    if type(data) ~= 'table' or not data.panel then return end
    nuiOpen   = true
    panelData = { businessId = data.panel.id, sessionId = data.sessionId }

    exports['x_ui']:OpenApp('business', {
        type  = 'openPanel',
        panel = data.panel,
    })
end)

-- Aksiyon sonucu: x_notify toast'ı + taze panel verisi push'u.
RegisterNetEvent('x_business:client:panelResult', function(result)
    if type(result) ~= 'table' then return end
    if result.message then
        pcall(function()
            exports['x_notify']:Notify(result.message, result.success and 'success' or 'error', 4000)
        end)
    end
    if nuiOpen and result.panel then
        exports['x_ui']:SendAppMessage('business', { type = 'panelUpdate', panel = result.panel })
    end
end)

-- ── NUI callback'leri ─────────────────────────────────────────────────────────
-- Gövdeler ince: gerçek doğrulama/işlem server'da (server/management.lua).

NuiCallbacks = NuiCallbacks or {}

NuiCallbacks.panelAction = function(data, cb)
    if not panelData or type(data) ~= 'table' then cb({}) return end
    TriggerServerEvent('x_business:server:panelAction', {
        businessId = panelData.businessId,
        sessionId  = panelData.sessionId,
        action     = data.action,
        payload    = data.payload,
    })
    cb({ ok = true })
end

NuiCallbacks.cancel = function(_, cb)
    closeUI()
    cb({ ok = true })
end

NuiCallbacks.close = function(_, cb)
    closeUI()
    cb({ ok = true })
end

exports('HandleNuiCallback', function(event, data, cb)
    local handler = NuiCallbacks[event]
    if handler then handler(data, cb) else cb({}) end
end)

-- ── Kapatma ───────────────────────────────────────────────────────────────────

function closeUI()
    if not nuiOpen then return end
    nuiOpen = false
    exports['x_ui']:CloseApp('business')
    TriggerServerEvent('x_business:server:closePanel')
    panelData = nil
end

-- ── ESC kapat ─────────────────────────────────────────────────────────────────

CreateThread(function()
    while true do
        if nuiOpen then
            DisableControlAction(0, 200, true)  -- INPUT_FRONTEND_PAUSE
            DisableControlAction(0, 199, true)  -- INPUT_FRONTEND_PAUSE_ALTERNATE
            if IsDisabledControlJustReleased(0, 200) or IsDisabledControlJustReleased(0, 199) then
                closeUI()
            end
            Wait(0)
        else
            Wait(250)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if nuiOpen then closeUI() end
end)
