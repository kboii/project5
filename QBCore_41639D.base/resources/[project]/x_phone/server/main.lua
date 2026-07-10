-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Ana sunucu: NUI action dispatcher + exportlar + yaşam döngüsü
--  · TEK giriş kapısı: x_phone:server:action — her aksiyonda oturum +
--    possession yeniden doğrulanır; kilitliyken yalnız beyaz-listeli
--    aksiyonlar (unlock, çağrı kabul/ret, kapat) çalışır.
--  · Item kullanımı: x_inventory RegisterUsableItem('phone') → TryOpen.
--  · Temizlik: playerDropped (çağrı+oturum+bekleyenler), onResourceStop
--    (voice kanalları). Restart sonrası tüm kalıcı veri DB'den gelir.
-- ════════════════════════════════════════════════════════════════════════

-- ── Kilitliyken de izin verilen aksiyonlar ──────────────────────────────────
local LOCK_WHITELIST = {
    unlock = true, closePhone = true,
    acceptCall = true, rejectCall = true, endCall = true,   -- gerçek telefon davranışı
}

local function push(src, action, ok, data, err)
    TriggerClientEvent('x_phone:client:data', src, { action = action, ok = ok, data = data, error = err })
end

-- ── Aksiyon tablosu ──────────────────────────────────────────────────────────
-- Her handler: (source, session, payload) → ok, dataOrErr, extra

local ACTIONS = {}

ACTIONS.unlock = function(src, session, p)
    local ok, err = Devices.Unlock(src, tostring(p.code or ''))
    if ok then
        local device = Devices.GetByDeviceId(session.deviceId)
        return true, Devices.BuildBoot(src, device)
    end
    return false, err
end

ACTIONS.lockNow = function(src, session)
    local device = Devices.GetByDeviceId(session.deviceId)
    if device.lock_enabled == 1 then session.unlocked = false end
    return true
end

ACTIONS.closePhone = function(src)
    Devices.CloseSession(src, 'user_close')
    return true
end

-- ── Kilit ayarları ──
ACTIONS.setPasscode    = function(src, s, p) return Devices.SetPasscode(src, tostring(p.newCode or ''), p.oldCode and tostring(p.oldCode)) end
ACTIONS.removePasscode = function(src, s, p) return Devices.RemovePasscode(src, tostring(p.code or '')) end

-- ── Ayarlar ──
ACTIONS.setWallpaper = function(src, s, p) return Devices.SetWallpaper(src, p.wallpaper) end
ACTIONS.setTheme     = function(src, s, p) return Devices.SetTheme(src, p.theme) end
ACTIONS.setLabel     = function(src, s, p) return Devices.SetLabel(src, p.label) end
ACTIONS.getSettings  = function(src, s)
    local d = Devices.GetByDeviceId(s.deviceId)
    return true, {
        deviceId = d.device_id, number = d.number, label = d.label,
        wallpaper = d.wallpaper, theme = d.theme,
        lockEnabled = d.lock_enabled == 1, brand = Config.Brand,
    }
end

-- ── Mesajlar ──
ACTIONS.getThreads   = function(src, s) return true, Messages.GetThreads(s) end
ACTIONS.getThread    = function(src, s, p) return true, Messages.GetThread(s, p.number, p.beforeId) end
ACTIONS.sendSms      = function(src, s, p) return Messages.Send(src, s, p.number, p.body) end
ACTIONS.deleteThread = function(src, s, p) return Messages.DeleteThread(s, p.number) end

-- ── Rehber ──
ACTIONS.getContacts    = function(src, s) return true, Contacts.List(s) end
ACTIONS.addContact     = function(src, s, p) return Contacts.Add(s, p.name, p.number) end
ACTIONS.updateContact  = function(src, s, p) return Contacts.Update(s, p.id, p.name, p.number) end
ACTIONS.deleteContact  = function(src, s, p) return Contacts.Delete(s, p.id) end
ACTIONS.toggleFavorite = function(src, s, p) return Contacts.ToggleFavorite(s, p.id) end

-- ── Aramalar ──
ACTIONS.getRecents = function(src, s) return true, Calls.GetRecents(s) end
ACTIONS.startCall  = function(src, s, p) return Calls.Start(src, s, p.number) end
ACTIONS.acceptCall = function(src, s, p) return Calls.Accept(src, p.callId) end
ACTIONS.rejectCall = function(src, s, p) return Calls.Reject(src, p.callId) end
ACTIONS.endCall    = function(src, s, p) return Calls.Hangup(src, p.callId) end
ACTIONS.setSpeaker = function(src, s, p)
    local ok, err, state = Calls.SetSpeaker(src, p.callId, p.enabled == true)
    if ok then return true, { enabled = state } end
    return false, err
end

-- ── Galeri / kamera ──
ACTIONS.getGallery  = function(src, s, p) return true, Gallery.List(s, p.beforeId) end
ACTIONS.deletePhoto = function(src, s, p) return Gallery.Delete(s, p.id) end
ACTIONS.takePhoto   = function(src, s) return Gallery.RequestCapture(src, s) end

-- ── Bildirimler ──
ACTIONS.getNotifications = function(src, s)
    local rows = MySQL.query.await(
        [[SELECT id, app, title, body, is_read, DATE_FORMAT(created_at, '%d.%m %H:%i') AS at_fmt
          FROM phone_notifications WHERE device_id = ? ORDER BY id DESC LIMIT 20]],
        { s.deviceId }) or {}
    return true, rows
end
ACTIONS.markNotificationsRead = function(src, s)
    MySQL.update('UPDATE phone_notifications SET is_read = 1 WHERE device_id = ? AND is_read = 0',
        { s.deviceId })
    return true
end

-- ── AirShare ──
ACTIONS.airshareTargets = function(src) return true, AirShare.GetTargets(src) end
ACTIONS.airshareSend    = function(src, s, p) return AirShare.Send(src, s, p.target, p.payload) end
ACTIONS.airshareRespond = function(src, s, p) return AirShare.Respond(src, p.accepted == true) end
ACTIONS.airsharePending = function(src) return true, AirShare.GetPending(src) end

-- ── Acil durum ──
ACTIONS.emergencySend = function(src, s, p)
    local callId, err = Emergency.Create(src, s, p.callType, p.message)
    if callId then return true, { callId = callId } end
    return false, err
end
ACTIONS.emergencyTypes = function()
    local out = {}
    for id, def in pairs(Config.Emergency.Types) do
        out[#out + 1] = { id = id, label = def.label, enabled = def.enabled }
    end
    table.sort(out, function(a, b)
        if a.enabled ~= b.enabled then return a.enabled end
        return a.label < b.label
    end)
    return true, out
end

-- ── Dispatcher ───────────────────────────────────────────────────────────────

RegisterNetEvent('x_phone:server:action', function(action, payload)
    local src = source
    action = tostring(action or '')
    payload = type(payload) == 'table' and payload or {}

    local okRate = Devices.RateLimit(src, 'action')
    if not okRate then return end   -- sessiz düşür (zaten şüpheli loglandı)

    local session, err = Devices.ValidateSession(src)
    if not session then
        push(src, action, false, nil, err)
        return
    end

    if not session.unlocked and not LOCK_WHITELIST[action] then
        PhoneLogs.Suspicious(src, 'locked_action_attempt', { action = action })
        push(src, action, false, nil, 'Telefon kilitli.')
        return
    end

    local handler = ACTIONS[action]
    if not handler then
        PhoneLogs.Suspicious(src, 'unknown_action', { action = action })
        return
    end

    local ok, dataOrErr = handler(src, session, payload)
    if ok then
        push(src, action, true, dataOrErr)
    else
        push(src, action, false, nil, dataOrErr or 'İşlem başarısız.')
    end
end)

-- ── Item kullanımı → telefon aç ─────────────────────────────────────────────

CreateThread(function()
    -- x_inventory'nin start sırasına karşı dayanıklı kayıt (dependency var ama
    -- yine de pcall'lı — restart senaryolarında sessiz kırılma olmasın)
    local tries = 0
    while tries < 10 do
        local ok = pcall(function()
            exports.x_inventory:RegisterUsableItem(Config.ItemName, function(useSrc, item)
                Devices.TryOpen(useSrc, item.id)
            end)
        end)
        if ok then
            if Config.Debug then print('[x_phone] usable item kaydedildi: ' .. Config.ItemName) end
            return
        end
        tries = tries + 1
        Wait(1000)
    end
    print('^1[x_phone] UYARI: x_inventory RegisterUsableItem başarısız — /telefon komutu yine çalışır.^0')
end)

-- /telefon (+ /phone alias) — envanterdeki ilk telefonu aç (hızlı erişim)
local function openFirstPhone(source)
    if source == 0 then return end
    local items = Bridge.FindPhoneItems(source)
    if #items == 0 then
        Bridge.Notify(source, 'Üzerinde telefon yok.', 'error')
        return
    end
    Devices.TryOpen(source, items[1].id)
end
RegisterCommand('telefon', openFirstPhone, false)
RegisterCommand('phone',   openFirstPhone, false)

-- ── Yaşam döngüsü ────────────────────────────────────────────────────────────

AddEventHandler('playerDropped', function()
    local src = source
    Calls.OnPlayerDropped(src)
    AirShare.OnPlayerDropped(src)
    Gallery.ClearPending(src)
    Devices.CloseSession(src, 'disconnect')
    Devices.ClearRateState(src)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    Voice.Shutdown()
end)

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    Wait(500)
    print(('[x_phone] %s telefon sistemi başlatıldı (item: %s).'):format(Config.Brand, Config.ItemName))
end)

-- ── Exportlar (dış sistemler için API) ──────────────────────────────────────

exports('CreatePhoneDevice', function(characterId)
    local row = Bridge.GivePhoneItem(characterId)
    return row and row.id or nil
end)

exports('GetPhoneByDeviceId', function(deviceId)
    return Devices.GetByDeviceId(tostring(deviceId or ''))
end)

exports('GetPhoneByItemInstance', function(itemInstanceId)
    return Devices.GetByItemInstance(tonumber(itemInstanceId))
end)

exports('GetPhoneNumber', function(deviceId)
    local d = Devices.GetByDeviceId(tostring(deviceId or ''))
    return d and d.number or nil
end)

exports('GetDeviceByNumber', function(number)
    return Devices.GetByNumber(tostring(number or ''))
end)

exports('IsPhoneHeldByPlayer', function(source, deviceId)
    local d = Devices.GetByDeviceId(tostring(deviceId or ''))
    if not d then return false end
    return Bridge.HasItem(source, d.item_instance_id)
end)

exports('OpenPhone', function(source, itemInstanceId)
    if itemInstanceId then return Devices.TryOpen(source, itemInstanceId) end
    local items = Bridge.FindPhoneItems(source)
    if #items == 0 then return false end
    return Devices.TryOpen(source, items[1].id)
end)

-- SMS'i sistemden gönder (ör. iş ilanı botu, işletme bildirimi) — cihazdan
-- cihaza değil, SİSTEM numarasından tek yönlü teslimat.
exports('SendSystemSMS', function(fromLabel, toNumber, body)
    local targetDevice = Devices.GetByNumber(tostring(toNumber or ''))
    if not targetDevice or targetDevice.disabled == 1 then return false end
    body = tostring(body or ''):sub(1, Config.Messages.MaxLength)
    MySQL.insert(
        [[INSERT INTO phone_messages (device_id, peer_number, direction, body, is_read)
          VALUES (?,?,?,?,0)]],
        { targetDevice.device_id, tostring(fromLabel or 'SISTEM'):sub(1, 16), 'in', body })
    MySQL.insert(
        'INSERT INTO phone_notifications (device_id, app, title, body) VALUES (?,?,?,?)',
        { targetDevice.device_id, 'messages', 'Yeni Mesaj', body:sub(1, 80) })
    local targetSrc = Bridge.FindHolderSource(targetDevice.item_instance_id)
    if targetSrc then
        Bridge.Notify(targetSrc, 'Yeni mesajın var.', 'info', 4000)
    end
    return true
end)

exports('CreateEmergencyCall', function(deviceId, callType, message, coords)
    return Emergency.CreateForDevice(deviceId, callType, message, coords)
end)

exports('AddPhoneNotification', function(deviceId, app, title, body)
    local d = Devices.GetByDeviceId(tostring(deviceId or ''))
    if not d then return false end
    MySQL.insert(
        'INSERT INTO phone_notifications (device_id, app, title, body) VALUES (?,?,?,?)',
        { d.device_id, tostring(app or 'system'):sub(1, 24),
          tostring(title or ''):sub(1, 80), body and tostring(body):sub(1, 200) or nil })
    return true
end)

-- Future-ready: custom app KV verisi
exports('GetPhoneAppData', function(deviceId, appId)
    local raw = MySQL.scalar.await(
        'SELECT data FROM phone_app_data WHERE device_id = ? AND app_id = ?',
        { tostring(deviceId or ''), tostring(appId or '') })
    if not raw then return nil end
    local ok, decoded = pcall(json.decode, raw)
    return ok and decoded or nil
end)

exports('SetPhoneAppData', function(deviceId, appId, data)
    local encoded = json.encode(data or {})
    MySQL.query(
        [[INSERT INTO phone_app_data (device_id, app_id, data) VALUES (?,?,?)
          ON DUPLICATE KEY UPDATE data = VALUES(data)]],
        { tostring(deviceId or ''), tostring(appId or ''), encoded })
    return true
end)

-- Future-ready: runtime app kaydı (restart'a kadar yaşar; kalıcısı Config.Apps)
exports('RegisterPhoneApp', function(appData)
    if type(appData) ~= 'table' or not appData.id then return false end
    for _, app in ipairs(Config.Apps) do
        if app.id == appData.id then return false end
    end
    Config.Apps[#Config.Apps + 1] = {
        id = tostring(appData.id), label = tostring(appData.label or appData.id),
        icon = tostring(appData.icon or 'custom'), enabled = appData.enabled ~= false,
        dock = false,
    }
    return true
end)
