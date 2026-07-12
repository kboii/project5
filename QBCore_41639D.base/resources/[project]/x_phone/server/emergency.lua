-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Acil durum (911)
-- police tipi MEVCUT x_police dispatch'ine bağlanır (CreateDispatchCall
-- export'u → görevdeki polislere MDT kaydı + bildirim + harita blip'i).
-- Diğer tipler (ems/fire/mechanic/taxi) future-ready: config'de kapalı,
-- API aynı imzayla hazır — ilgili sistem gelince tek satır enable.
-- ════════════════════════════════════════════════════════════════════════

Emergency = {}

-- Dönüş: callId | nil, err
function Emergency.Create(source, session, callType, message)
    local okRate, wait = Devices.RateLimit(source, 'emergency')
    if not okRate then return nil, ('Çok sık ihbar — %d sn bekle.'):format(wait or 30) end

    local typeDef = Config.Emergency.Types[tostring(callType or '')]
    if not typeDef then return nil, 'Geçersiz acil durum türü.' end
    if not typeDef.enabled then
        PhoneLogs.Log({ logType = 'emergency', action = 'future_type_called',
            actorSource = source, deviceId = session.deviceId, details = { callType = callType } })
        return nil, ('%s hattı henüz hizmette değil.'):format(typeDef.label)
    end

    message = tostring(message or ''):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 400)
    if message == '' then return nil, 'İhbar mesajı gerekli.' end

    local coords = Bridge.GetCoords(source) or vector3(0, 0, 0)
    local callerName = Bridge.GetCharacterName(source)
    -- Numara ihbara eklenir: polis geri arayabilsin (RP değeri)
    local fullMessage = ('(%s) %s'):format(session.number or '?', message)

    local callId, err = Bridge.CreateDispatch('911', callerName, fullMessage, coords)
    if not callId then
        PhoneLogs.Log({ logType = 'emergency', action = 'dispatch_failed',
            actorSource = source, deviceId = session.deviceId, details = { err = err } })
        return nil, err == 'police_offline'
            and 'Acil hat şu an ulaşılamıyor.' or 'İhbar iletilemedi.'
    end

    PhoneLogs.Log({ logType = 'emergency', action = 'call_created', actorSource = source,
        deviceId = session.deviceId, number = session.number,
        details = { callId = callId, callType = callType, message = message } })
    return callId
end

-- ── Export gövdesi (main.lua exports bunu sarar) ─────────────────────────────
-- Dış sistemler telefon UI olmadan da cihaz üzerinden ihbar açabilir.
function Emergency.CreateForDevice(deviceId, callType, message, coords)
    local device = Devices.GetByDeviceId(tostring(deviceId or ''))
    if not device then return nil, 'device_not_found' end
    local typeDef = Config.Emergency.Types[tostring(callType or '')]
    if not typeDef or not typeDef.enabled then return nil, 'type_disabled' end

    local fullMessage = ('(%s) %s'):format(device.number or '?', tostring(message or ''):sub(1, 400))
    local callId, err = Bridge.CreateDispatch('911', 'Telefon İhbarı', fullMessage, coords or vector3(0, 0, 0))
    if not callId then return nil, err end

    PhoneLogs.Log({ logType = 'emergency', action = 'api_call_created',
        deviceId = device.device_id, number = device.number,
        details = { callId = callId, callType = callType } })
    return callId
end
