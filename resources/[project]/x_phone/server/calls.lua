-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Arama motoru
--  · Kayıt in-memory (Calls.registry), geçmiş İKİ KOPYA halinde phone_calls'a
--    ÇAĞRI BİTİNCE yazılır (tek yazım noktası — yarım satır jonglörlüğü yok).
--  · Hedef çözümü: numara → cihaz → item → itemi ŞU AN taşıyan online oyuncu.
--    Cihaz stash/drop'ta ya da sahibi offline ise "ulaşılamıyor"; cevapsız
--    kaydı yine hedef CİHAZA yazılır (telefonu sonra eline alan görür —
--    veri cihaza bağlı kuralının doğal sonucu).
--  · Durumlar: caller failed(yanıt yok)/busy/rejected/answered,
--    target missed/rejected/answered. seen=0 → cevapsız rozeti.
-- ════════════════════════════════════════════════════════════════════════

Calls = {}

Calls.registry = {}   -- [callId] = { id, state, from={src,deviceId,number,name}, to={...},
                      --              startedAt, answeredAt, speaker={from=bool,to=bool}, timer }
Calls.byDevice = {}   -- [deviceId] = callId
Calls.bySrc    = {}   -- [source]   = callId

local nextCallId = 0

local function pushTo(src, payload)
    if src and Bridge.IsOnline(src) then
        TriggerClientEvent('x_phone:client:data', src, payload)
    end
end

-- Bir tarafın kişi listesinde karşı numaranın kayıtlı adı (yoksa nil)
local function contactNameFor(deviceId, number)
    return MySQL.scalar.await(
        'SELECT name FROM phone_contacts WHERE device_id = ? AND number = ? LIMIT 1',
        { deviceId, number })
end

local function writeHistory(deviceId, peerNumber, direction, status, duration, seen)
    MySQL.insert(
        [[INSERT INTO phone_calls (device_id, peer_number, direction, status, duration_seconds, seen)
          VALUES (?,?,?,?,?,?)]],
        { deviceId, peerNumber, direction, status, duration or 0, seen and 1 or 0 })
end

local function addMissedNotification(deviceId, fromNumber)
    local name = contactNameFor(deviceId, fromNumber)
    MySQL.insert(
        'INSERT INTO phone_notifications (device_id, app, title, body) VALUES (?,?,?,?)',
        { deviceId, 'dialer', 'Cevapsız Arama', name or fromNumber })
end

-- ── Çağrı yaşam döngüsü ──────────────────────────────────────────────────────

-- Dönüş: true | false, errMsg
function Calls.Start(source, session, toNumber)
    local okRate, wait = Devices.RateLimit(source, 'call')
    if not okRate then return false, ('Çok sık arama — %d sn bekle.'):format(wait or 10) end

    toNumber = tostring(toNumber or ''):gsub('%s', '')
    if toNumber == '' then return false, 'Numara gir.' end
    if toNumber == session.number then return false, 'Kendini arayamazsın.' end
    if Calls.bySrc[source] then return false, 'Zaten bir görüşmedesin.' end

    local targetDevice = Devices.GetByNumber(toNumber)
    if not targetDevice or targetDevice.disabled == 1 then
        writeHistory(session.deviceId, toNumber, 'out', 'failed', 0, true)
        return false, 'Numara ulaşılamıyor.'
    end

    local targetSrc = Bridge.FindHolderSource(targetDevice.item_instance_id)
    if not targetSrc then
        -- Cihaz online bir oyuncunun üzerinde değil: caller'a yanıt yok,
        -- hedef cihaza cevapsız (telefonu sonra açan görsün).
        writeHistory(session.deviceId, toNumber, 'out', 'failed', 0, true)
        writeHistory(targetDevice.device_id, session.number, 'in', 'missed', 0, false)
        addMissedNotification(targetDevice.device_id, session.number)
        return false, 'Telefon şu an ulaşılamıyor.'
    end

    if Calls.bySrc[targetSrc] or Calls.byDevice[targetDevice.device_id] then
        writeHistory(session.deviceId, toNumber, 'out', 'busy', 0, true)
        writeHistory(targetDevice.device_id, session.number, 'in', 'missed', 0, false)
        addMissedNotification(targetDevice.device_id, session.number)
        return false, 'Hat meşgul.'
    end

    nextCallId = nextCallId + 1
    local callId = nextCallId
    local call = {
        id    = callId,
        state = 'ringing',
        from  = { src = source, deviceId = session.deviceId, number = session.number,
                  name = contactNameFor(targetDevice.device_id, session.number) },
        to    = { src = targetSrc, deviceId = targetDevice.device_id, number = toNumber,
                  name = contactNameFor(session.deviceId, toNumber) },
        startedAt = os.time(),
        speaker   = { from = false, to = false },
    }
    Calls.registry[callId] = call
    Calls.byDevice[session.deviceId] = callId
    Calls.byDevice[targetDevice.device_id] = callId
    Calls.bySrc[source] = callId
    Calls.bySrc[targetSrc] = callId

    -- Caller UI: çalıyor ekranı
    pushTo(source, { action = 'callState', ok = true, data = {
        state = 'outgoing', callId = callId, number = toNumber, name = call.to.name } })

    -- Hedef: telefonu açıksa çağrı ekranı it; kapalıysa telefonu ÇAĞRI MODUNDA aç
    local incoming = { state = 'incoming', callId = callId,
                       number = session.number, name = call.from.name }
    if Devices.GetSession(targetSrc) then
        pushTo(targetSrc, { action = 'callState', ok = true, data = incoming })
    else
        Devices.TryOpen(targetSrc, targetDevice.item_instance_id, { incomingCall = incoming })
    end

    -- Zaman aşımı: hâlâ çalıyorsa cevapsız olarak kapat
    call.timer = true
    SetTimeout(Config.Call.RingTimeoutSeconds * 1000, function()
        local c = Calls.registry[callId]
        if c and c.state == 'ringing' then
            Calls.Finish(callId, 'timeout')
        end
    end)

    PhoneLogs.Log({ logType = 'call', action = 'started', actorSource = source,
        deviceId = session.deviceId, number = session.number, targetNumber = toNumber })
    return true
end

function Calls.Accept(source, callId)
    local call = Calls.registry[tonumber(callId) or 0]
    if not call or call.state ~= 'ringing' then return false, 'Çağrı artık aktif değil.' end
    if call.to.src ~= source then
        PhoneLogs.Suspicious(source, 'accept_foreign_call', { callId = callId })
        return false, 'Bu çağrı sana ait değil.'
    end

    call.state = 'active'
    call.answeredAt = os.time()
    Voice.JoinCall(call.id, call.from.src, call.to.src)

    local payload = { state = 'active', callId = call.id }
    pushTo(call.from.src, { action = 'callState', ok = true, data = {
        state = 'active', callId = call.id, number = call.to.number, name = call.to.name } })
    pushTo(call.to.src, { action = 'callState', ok = true, data = {
        state = 'active', callId = call.id, number = call.from.number, name = call.from.name } })

    PhoneLogs.Log({ logType = 'call', action = 'accepted', actorSource = source,
        deviceId = call.to.deviceId, number = call.to.number, targetNumber = call.from.number })
    return true
end

function Calls.Reject(source, callId)
    local call = Calls.registry[tonumber(callId) or 0]
    if not call or call.state ~= 'ringing' then return false, 'Çağrı artık aktif değil.' end
    if call.to.src ~= source then
        PhoneLogs.Suspicious(source, 'reject_foreign_call', { callId = callId })
        return false, 'Bu çağrı sana ait değil.'
    end
    Calls.Finish(call.id, 'rejected')
    return true
end

function Calls.Hangup(source, callId)
    local call = Calls.registry[tonumber(callId) or 0]
    if not call then return false, 'Çağrı yok.' end
    if call.from.src ~= source and call.to.src ~= source then
        PhoneLogs.Suspicious(source, 'hangup_foreign_call', { callId = callId })
        return false, 'Bu çağrı sana ait değil.'
    end
    if call.state == 'ringing' and call.from.src == source then
        Calls.Finish(call.id, 'timeout')       -- arayan vazgeçti = hedefte cevapsız
    else
        Calls.Finish(call.id, 'ended')
    end
    return true
end

-- Hoparlör: yalnız aktif çağrıda, yalnız taraflardan biri kendi tarafını açar
function Calls.SetSpeaker(source, callId, enabled)
    if not Config.Voice.Speaker.Enabled then return false, 'Hoparlör kapalı (config).' end
    local call = Calls.registry[tonumber(callId) or 0]
    if not call or call.state ~= 'active' then return false, 'Aktif çağrı yok.' end

    local side
    if call.from.src == source then side = 'from'
    elseif call.to.src == source then side = 'to'
    else
        PhoneLogs.Suspicious(source, 'speaker_foreign_call', { callId = callId })
        return false, 'Bu çağrı sana ait değil.'
    end

    call.speaker[side] = enabled == true
    Voice.SpeakerChanged()
    if not call.speaker.from and not call.speaker.to then
        Voice.ClearSpeaker(call.id)
    end
    PhoneLogs.Log({ logType = 'call', action = enabled and 'speaker_on' or 'speaker_off',
        actorSource = source, deviceId = side == 'from' and call.from.deviceId or call.to.deviceId })
    return true, nil, call.speaker[side]
end

-- Tek kapanış noktası. reason: 'ended' | 'rejected' | 'timeout' | 'dropped_from' | 'dropped_to'
function Calls.Finish(callId, reason)
    local call = Calls.registry[callId]
    if not call then return end
    Calls.registry[callId] = nil
    Calls.byDevice[call.from.deviceId] = nil
    Calls.byDevice[call.to.deviceId] = nil
    Calls.bySrc[call.from.src] = nil
    Calls.bySrc[call.to.src] = nil

    Voice.EndCall(callId, call.from.src, call.to.src)

    local duration = 0
    if call.answeredAt then duration = os.time() - call.answeredAt end

    if call.answeredAt then
        -- Cevaplanmış çağrı: iki tarafa da answered + süre
        writeHistory(call.from.deviceId, call.to.number, 'out', 'answered', duration, true)
        writeHistory(call.to.deviceId, call.from.number, 'in', 'answered', duration, true)
    elseif reason == 'rejected' then
        writeHistory(call.from.deviceId, call.to.number, 'out', 'rejected', 0, true)
        writeHistory(call.to.deviceId, call.from.number, 'in', 'rejected', 0, true)
    else
        -- timeout / disconnect: arayanda yanıt yok, hedefte cevapsız
        writeHistory(call.from.deviceId, call.to.number, 'out', 'failed', 0, true)
        writeHistory(call.to.deviceId, call.from.number, 'in', 'missed', 0, false)
        addMissedNotification(call.to.deviceId, call.from.number)
    end

    local endPayload = { action = 'callState', ok = true, data = { state = 'ended', callId = callId, reason = reason } }
    pushTo(call.from.src, endPayload)
    pushTo(call.to.src, endPayload)

    PhoneLogs.Log({ logType = 'call', action = 'ended',
        deviceId = call.from.deviceId, number = call.from.number,
        targetNumber = call.to.number,
        details = { reason = reason, duration = duration } })
end

-- Oyuncu düşerse çağrısını kapat
function Calls.OnPlayerDropped(source)
    local callId = Calls.bySrc[source]
    if callId then
        local call = Calls.registry[callId]
        Calls.Finish(callId, call and call.from.src == source and 'dropped_from' or 'dropped_to')
    end
end

-- ── Geçmiş ───────────────────────────────────────────────────────────────────

function Calls.GetRecents(session)
    local rows = MySQL.query.await(
        [[SELECT id, peer_number, direction, status, duration_seconds, seen,
                 DATE_FORMAT(created_at, '%d.%m %H:%i') AS at_fmt
          FROM phone_calls WHERE device_id = ? ORDER BY id DESC LIMIT ?]],
        { session.deviceId, Config.Call.HistoryLimit }) or {}
    -- Rehber adlarını tek sorguda bağla
    local contacts = MySQL.query.await(
        'SELECT number, name FROM phone_contacts WHERE device_id = ?', { session.deviceId }) or {}
    local nameByNumber = {}
    for _, c in ipairs(contacts) do nameByNumber[c.number] = c.name end
    for _, r in ipairs(rows) do r.name = nameByNumber[r.peer_number] end
    -- Rozet sıfırla: cevapsızlar görüldü
    MySQL.update('UPDATE phone_calls SET seen = 1 WHERE device_id = ? AND seen = 0', { session.deviceId })
    return rows
end
