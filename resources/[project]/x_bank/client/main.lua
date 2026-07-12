-- x_bank - Client main
-- NUI orkestrasyon: banka paneli aç/kapat, deposit/withdraw/transfer/history
-- callback'leri, ESC. Kendi ui_page'i yok — x_ui'nin paylaşılan NUI host'unu
-- kullanır (x_barber/client/main.lua ile aynı desen).
--
-- NOT: Barber/clothing'in "mağazadan uzaklaşma güvenlik thread'i" burada
-- BİLEREK yok — o thread'ler kamera/freeze preview modunu korumak için var.
-- Bankacılıkta oyuncu donmuyor (telefon/envanter gibi hareket edebiliyor),
-- güvenlik sınırı MESAFE değil SESSION'dır (her para hareketi callback'i
-- ValidateBankSession ile doğrulanır, ayrıca Config.SessionTimeoutSeconds
-- sonunda oturum zaten kendiliğinden geçersiz olur).

local nuiOpen  = false
local bankData = nil  -- { atmId, atmLabel, sessionId }

RegisterNetEvent('x_bank:client:openBank', function(data)
    if nuiOpen then return end
    nuiOpen  = true
    bankData = { atmId = data.atmId, atmLabel = data.atmLabel, sessionId = data.sessionId }

    exports['x_ui']:OpenApp('bank', {
        type     = 'openBank',
        atmLabel = data.atmLabel,
        cash     = data.cash,
        bank     = data.bank,
    })

    TriggerServerEvent('x_bank:server:requestHistory', { atmId = data.atmId, sessionId = data.sessionId })
end)

-- Gerçek işlem sonucu (deposit/withdraw/transfer) — panel açıkken chat yerine
-- NUI'nin ÜSTÜNDE görünür kalan x_notify toast'ı + NUI'ye taze bakiye push'u.
RegisterNetEvent('x_bank:client:txResult', function(result)
    if not result then return end
    pcall(function()
        exports['x_notify']:Notify(result.message, result.success and 'success' or 'error', 4000)
    end)
    -- Başarı/başarısızlık FARK ETMEKSİZİN NUI'ye gönderilir — aksi halde
    -- başarısız bir işlemde buton "İŞLENİYOR..." durumunda sonsuza kadar
    -- takılı kalırdı (sadece başarı durumunda mesaj gönderiliyordu önceden).
    if nuiOpen then
        exports['x_ui']:SendAppMessage('bank', {
            type = 'txResult', success = result.success, cash = result.cash, bank = result.bank,
        })
    end
end)

RegisterNetEvent('x_bank:client:historyResult', function(rows)
    if not nuiOpen then return end
    exports['x_ui']:SendAppMessage('bank', { type = 'historyResult', rows = rows or {} })
end)

-- Transfer'i ALAN taraf (çevrimiçiyse) için bilgilendirme.
RegisterNetEvent('x_bank:client:transferReceived', function(data)
    pcall(function()
        exports['x_notify']:Notify(('%s sana $%d gönderdi.'):format(data.fromName or 'Bilinmeyen', data.amount or 0), 'success', 5000)
    end)
end)

-- ── NUI callback'leri ─────────────────────────────────────────────────────────
-- Gövdeler ince: gerçek doğrulama/işlem sunucu tarafında (server/bank.lua).

NuiCallbacks = NuiCallbacks or {}

NuiCallbacks.deposit = function(data, cb)
    if not bankData then cb({}) return end
    TriggerServerEvent('x_bank:server:deposit', {
        atmId = bankData.atmId, sessionId = bankData.sessionId, amount = tonumber(data.amount),
    })
    cb({ ok = true })
end

NuiCallbacks.withdraw = function(data, cb)
    if not bankData then cb({}) return end
    TriggerServerEvent('x_bank:server:withdraw', {
        atmId = bankData.atmId, sessionId = bankData.sessionId, amount = tonumber(data.amount),
    })
    cb({ ok = true })
end

NuiCallbacks.transfer = function(data, cb)
    if not bankData then cb({}) return end
    TriggerServerEvent('x_bank:server:transfer', {
        atmId = bankData.atmId, sessionId = bankData.sessionId, amount = tonumber(data.amount), target = data.target,
    })
    cb({ ok = true })
end

NuiCallbacks.requestHistory = function(_, cb)
    if not bankData then cb({}) return end
    TriggerServerEvent('x_bank:server:requestHistory', { atmId = bankData.atmId, sessionId = bankData.sessionId })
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
    exports['x_ui']:CloseApp('bank')
    TriggerServerEvent('x_bank:server:closeBank')
    bankData = nil
end

-- ── ESC kapat ─────────────────────────────────────────────────────────────────
-- x_ui'nin NUI-içi (JS) Escape dinleyicisi de aynı anda var (bank/app.js
-- onEscape tanımlamıyorsa shared shell 'cancel' post eder) — closeUI()
-- nuiOpen guard'ı sayesinde idempotent'tir.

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
