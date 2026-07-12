-- ════════════════════════════════════════════════════════════════════════
-- x_police - Client ana köprü: MDC NUI (x_ui host'u üzerinden) + bildirimler
-- MDC verisi server'dan push edilir (mdcData) — client hiçbir yetki kararı
-- vermez, yalnız görüntüler. Açılış YALNIZ server komutundan gelir.
-- ════════════════════════════════════════════════════════════════════════

local mdcOpen = false

-- ── Bildirim ─────────────────────────────────────────────────────────────────

RegisterNetEvent('x_police:client:notify', function(message, notifyType, duration)
    pcall(function()
        exports['x_notify']:Notify(message, notifyType or 'info', duration or 5000)
    end)
end)

-- ── MDC aç / kapa ────────────────────────────────────────────────────────────

RegisterNetEvent('x_police:client:openMdc', function(data)
    if mdcOpen then return end
    mdcOpen = true
    exports['x_ui']:OpenApp('mdc', {
        type       = 'open',
        officer    = data.officer,
        perms      = data.perms,
        adminLevel = data.adminLevel,
        penalCode  = data.penalCode,
    })
end)

local function closeMdc()
    if not mdcOpen then return end
    mdcOpen = false
    exports['x_ui']:CloseApp('mdc')
end

RegisterNetEvent('x_police:client:forceCloseMdc', closeMdc)

-- Server'dan gelen MDC verisi → NUI'ye ilet
RegisterNetEvent('x_police:client:mdcData', function(payload)
    if not mdcOpen then return end
    payload = payload or {}
    payload.type = 'mdcData'
    exports['x_ui']:SendAppMessage('mdc', payload)
end)

-- ── x_ui NUI callback köprüsü ────────────────────────────────────────────────
-- apps/mdc/app.js → postApp('mdc', event, data) → x_ui → buraya.

-- x_ui, hem 'mdc' hem 'paction' app'lerini bu TEK export'a yönlendirir
-- (registry her ikisini de x_police'e eşler). paction eventleri 'pa:' önekiyle
-- gelir ve actions.lua'daki HandlePaNuiEvent'e devredilir.
exports('HandleNuiCallback', function(event, data, cb)
    if type(event) == 'string' and event:sub(1, 3) == 'pa:' then
        HandlePaNuiEvent(event, data)
        cb({})
        return
    end

    if event == 'close' or event == 'cancel' then
        -- 'cancel' (ESC) hangi app açıksa ona gider — paction açıkken ESC
        -- x_ui tarafından yine 'cancel' olarak düşer; iki paneli de kapatmak
        -- güvenlidir (kapalı olan no-op).
        closeMdc()
        ClosePaMenu()
        cb({})
        return
    end

    if event == 'action' then
        TriggerServerEvent('x_police:server:mdcAction', data and data.action, data and data.payload)
        cb({})
        return
    end

    cb({})
end)

-- ── Görev durumu (diğer client dosyaları okur) ───────────────────────────────

OnDutyState = false      -- global: enforcement/dispatch.lua da okur
OnDutyInfo  = nil

RegisterNetEvent('x_police:client:dutyState', function(isOnDuty, info)
    OnDutyState = isOnDuty and true or false
    OnDutyInfo  = isOnDuty and info or nil
    if not isOnDuty then
        closeMdc()
    end
end)
