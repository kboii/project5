-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Client köprüsü
-- UI x_ui host'unda yaşar ('phone' app'i). Client'ın işi ince:
--  · server 'open' → x_ui OpenApp; 'close' → CloseApp
--  · NUI aksiyonlarını server'a aktar (karar/veri hep server'da)
--  · Kamera: screenshot-basic ile provider'a yükle (talimat server'dan gelir)
--  · Bildirim: x_notify'a köprü
-- Telefon açıkken hiçbir client loop çalışmaz (saat vb. UI tarafında).
-- ════════════════════════════════════════════════════════════════════════

local phoneOpen = false

RegisterNetEvent('x_phone:client:open', function(boot)
    phoneOpen = true
    exports['x_ui']:OpenApp('phone', { type = 'boot', boot = boot })
end)

local function closePhoneUI()
    if not phoneOpen then return end
    phoneOpen = false
    exports['x_ui']:CloseApp('phone')
end

RegisterNetEvent('x_phone:client:close', closePhoneUI)

-- Server'dan gelen veri/yanıt akışı → NUI
RegisterNetEvent('x_phone:client:data', function(payload)
    if not phoneOpen then
        -- Telefon kapalıyken gelen kritik durumlar (çağrı bitti vb.) sessizce düşer;
        -- kalıcı olanlar zaten DB'de (bildirim/cevapsız kayıtları).
        return
    end
    payload = payload or {}
    payload.type = 'phoneData'
    exports['x_ui']:SendAppMessage('phone', payload)
end)

-- Bildirim köprüsü
RegisterNetEvent('x_phone:client:notify', function(message, notifyType, duration)
    pcall(function()
        exports['x_notify']:Notify(message, notifyType or 'info', duration or 5000)
    end)
end)

-- ── Kamera: screenshot-basic → upload provider ──────────────────────────────
-- Talimat server'dan gelir (url/field/headers) — client hiçbir provider
-- bilgisini kendisi seçemez. Sonuç URL'i server'da domain-whitelist'ten geçer.

RegisterNetEvent('x_phone:client:takePhoto', function(cfg)
    if GetResourceState('screenshot-basic') ~= 'started' then
        TriggerServerEvent('x_phone:server:photoFailed', 'screenshot-basic yok')
        return
    end
    local ok = pcall(function()
        exports['screenshot-basic']:requestScreenshotUpload(cfg.url, cfg.field or 'file', {
            encoding = 'jpg',
            quality  = cfg.quality or 0.7,
            headers  = cfg.headers or {},
        }, function(data)
            -- Sağlayıcı yanıtından URL çıkar: {url} | {data:{url}} | {files:[{url}]}
            local url
            local okDecode, resp = pcall(json.decode, tostring(data or ''))
            if okDecode and type(resp) == 'table' then
                url = resp.url
                    or (type(resp.data) == 'table' and resp.data.url)
                    or (type(resp.files) == 'table' and type(resp.files[1]) == 'table' and resp.files[1].url)
                    or (type(resp.attachments) == 'table' and type(resp.attachments[1]) == 'table' and resp.attachments[1].url)
            elseif type(data) == 'string' and data:match('^https://') then
                url = data
            end
            if url then
                TriggerServerEvent('x_phone:server:photoUploaded', url)
            else
                TriggerServerEvent('x_phone:server:photoFailed', 'yanıt çözülemedi')
            end
        end)
    end)
    if not ok then
        TriggerServerEvent('x_phone:server:photoFailed', 'screenshot hatası')
    end
end)

-- ── x_ui NUI callback köprüsü ────────────────────────────────────────────────
-- apps/phone/app.js → postApp('phone', event, data) → x_ui → buraya.

exports('HandleNuiCallback', function(event, data, cb)
    if event == 'phone:action' then
        TriggerServerEvent('x_phone:server:action', data and data.action, data and data.payload)
        cb({})
        return
    end

    if event == 'phone:close' or event == 'close' or event == 'cancel' then
        -- UI kapanışı: oturumu server'da da kapat (ESC dahil).
        -- Aktif çağrı varsa KAPANMAZ — server closePhone çağrıyı bitirmez,
        -- yalnız UI oturumunu kapatır; ses sürer, tekrar açınca çağrı ekranı gelir.
        TriggerServerEvent('x_phone:server:action', 'closePhone', {})
        closePhoneUI()
        cb({})
        return
    end

    cb({})
end)
