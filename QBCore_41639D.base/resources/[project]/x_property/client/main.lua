-- x_property - Client main
-- NUI orkestrasyon: mülk panelini (visitor VEYA management modu — aynı app)
-- x_ui'nin paylaşılan host'unda aç/kapat, istekleri server'a ilet.
-- Client hiçbir karar vermez: fiyat/kilit/permission tamamen server'da.

local nuiOpen   = false
local panelData = nil  -- { propertyId, sessionId, mode }

-- zones.lua/interior.lua'nın marker/E-tuşu proximity thread'leri bu bayrağı
-- okuyup panel zaten açıkken kendini durdurur (x_clothing/x_barber/
-- x_business/x_dealership'teki aynı düzeltme).
function IsPropertyUiOpen()
    return nuiOpen
end

RegisterNetEvent('x_property:client:openPanel', function(data)
    if nuiOpen then return end
    if type(data) ~= 'table' or not data.panel then return end
    nuiOpen   = true
    panelData = { propertyId = data.panel.id, sessionId = data.sessionId, mode = data.panel.mode }

    exports['x_ui']:OpenApp('property', {
        type  = 'openPanel',
        panel = data.panel,
    })
end)

-- Yönetim aksiyon sonucu: x_notify + taze panel push'u.
RegisterNetEvent('x_property:client:panelResult', function(result)
    if type(result) ~= 'table' then return end
    if result.message then
        pcall(function()
            exports['x_notify']:Notify(result.message, result.success and 'success' or 'error', 4000)
        end)
    end
    if nuiOpen and result.panel then
        exports['x_ui']:SendAppMessage('property', { type = 'panelUpdate', panel = result.panel })
    end
end)

-- Satın alma sonucu: başarıda panel kapanır (mülk artık senin — panelin
-- anlamı kalmadı), başarısızlıkta kilit açılır + bakiye tazelenir.
RegisterNetEvent('x_property:client:purchaseResult', function(result)
    if type(result) ~= 'table' then return end
    if result.message and not result.success then
        pcall(function()
            exports['x_notify']:Notify(result.message, 'error', 4000)
        end)
    elseif result.success then
        pcall(function()
            exports['x_notify']:Notify('Mülk satın alındı!', 'success', 4000)
        end)
    end
    if result.success then
        closeUI()
        return
    end
    if nuiOpen then
        exports['x_ui']:SendAppMessage('property', {
            type = 'purchaseResult', success = false, refresh = result.refresh,
        })
    end
end)

-- Broadcast upsert: açık VISITOR panelim bu mülk içinse ve mülk artık satılık
-- değilse (başkası kaptı) panel kapatılır (review N4c). zones.lua çağırır.
function OnPropertyUpserted(def)
    if not nuiOpen or not panelData then return end
    if panelData.mode ~= 'visitor' then return end
    if panelData.propertyId ~= def.id then return end
    if not def.isForSale or def.status ~= 'available' then
        pcall(function()
            exports['x_notify']:Notify('Bu mülk az önce satıldı.', 'info', 4000)
        end)
        closeUI()
    end
end

-- ── NUI callback'leri ─────────────────────────────────────────────────────────
-- Gövdeler ince: gerçek doğrulama/işlem server'da.

NuiCallbacks = NuiCallbacks or {}

NuiCallbacks.panelAction = function(data, cb)
    if not panelData or type(data) ~= 'table' then cb({}) return end
    TriggerServerEvent('x_property:server:panelAction', {
        propertyId = panelData.propertyId,
        sessionId  = panelData.sessionId,
        action     = data.action,
        payload    = data.payload,
    })
    cb({ ok = true })
end

NuiCallbacks.purchase = function(data, cb)
    if not panelData or type(data) ~= 'table' then cb({}) return end
    -- SADECE ödeme tipi gönderilir — fiyat client'tan ASLA gitmez.
    TriggerServerEvent('x_property:server:purchase', {
        propertyId = panelData.propertyId,
        sessionId  = panelData.sessionId,
        payment    = data.payment,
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
    exports['x_ui']:CloseApp('property')
    TriggerServerEvent('x_property:server:closePanel')
    panelData = nil
end

-- ── ESC kapat ─────────────────────────────────────────────────────────────────

CreateThread(function()
    while true do
        if nuiOpen then
            DisableControlAction(0, 200, true)
            DisableControlAction(0, 199, true)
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
