-- ════════════════════════════════════════════════════════════════════════
-- x_police - Dispatch (911 / panik / destek)
-- 911'i HERKES atabilir (vatandaş ihbarı, cooldown'lı); panik + destek yalnız
-- görevdeki polislerden. Çağrılar police_dispatch'e yazılır (MDT listesi) ve
-- görevdeki tüm polislere bildirim + harita blip'i olarak yayınlanır.
-- ════════════════════════════════════════════════════════════════════════

Dispatch = {}

local last911At = {}   -- [source] = os.time (vatandaş cooldown)

local CALL_LABELS = { ['911'] = '911 İhbar', panic = 'PANİK', backup = 'Destek Talebi' }

-- Çekirdek oluşturucu — komutlar ve dış exportlar (alarm sistemleri) kullanır.
-- Dönüş: callId | nil, err
function Dispatch.Create(callType, callerName, message, coords)
    if not CALL_LABELS[callType] then return nil, 'Geçersiz çağrı tipi.' end
    message = message and tostring(message):sub(1, 500) or nil
    coords = coords or vector3(0, 0, 0)

    local callId = MySQL.insert.await(
        [[INSERT INTO police_dispatch (call_type, caller_name, message, pos_x, pos_y, pos_z)
          VALUES (?,?,?,?,?,?)]],
        { callType, callerName or 'Bilinmeyen', message, coords.x, coords.y, coords.z })

    local payload = {
        id = callId, callType = callType, label = CALL_LABELS[callType],
        callerName = callerName, message = message,
        x = coords.x, y = coords.y, z = coords.z,
        blipSeconds = callType == 'panic' and Config.Dispatch.PanicBlipSeconds or Config.Dispatch.CallBlipSeconds,
    }
    Duty.BroadcastToOnDuty('x_police:client:dispatchCall', payload)

    PoliceLogs.Log({
        logType = 'dispatch', action = 'call_created',
        actorName = callerName,
        details = { callId = callId, callType = callType, message = message },
    })
    return callId
end

-- ── Vatandaş 911 ─────────────────────────────────────────────────────────────

function Dispatch.Citizen911(source, message)
    message = tostring(message or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if message == '' then return false, 'Kullanım: /911 [mesaj]' end

    local now = os.time()
    if last911At[source] and (now - last911At[source]) < Config.Dispatch.CitizenCooldown then
        return false, ('Çok sık ihbar atıyorsun, %d sn bekle.'):format(
            Config.Dispatch.CitizenCooldown - (now - last911At[source]))
    end
    last911At[source] = now

    local ped = GetPlayerPed(source)
    local coords = (ped and ped ~= 0) and GetEntityCoords(ped) or vector3(0, 0, 0)
    local callerName = Bridge.GetCharacterName(source)

    local callId = Dispatch.Create('911', callerName, message, coords)
    if not callId then return false, 'İhbar oluşturulamadı.' end

    if Duty.CountOnDuty() == 0 then
        return true, ('İhbarın alındı (#%d) — şu an görevde polis yok, kayda geçti.'):format(callId)
    end
    return true, ('İhbarın görevdeki birimlere iletildi (#%d).'):format(callId)
end

-- ── Polis panik / destek ─────────────────────────────────────────────────────

function Dispatch.Panic(source, officer)
    local ped = GetPlayerPed(source)
    local coords = (ped and ped ~= 0) and GetEntityCoords(ped) or vector3(0, 0, 0)
    local callId = Dispatch.Create('panic', ('%s (%s)'):format(officer.name, officer.callsign),
        'PANİK BUTONU — memur acil destek istiyor!', coords)
    if not callId then return false, 'Panik gönderilemedi.' end
    return true, 'Panik sinyali gönderildi.'
end

function Dispatch.Backup(source, officer, message)
    local ped = GetPlayerPed(source)
    local coords = (ped and ped ~= 0) and GetEntityCoords(ped) or vector3(0, 0, 0)
    message = tostring(message or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if message == '' then message = 'Destek talebi.' end
    local callId = Dispatch.Create('backup', ('%s (%s)'):format(officer.name, officer.callsign), message, coords)
    if not callId then return false, 'Destek çağrısı gönderilemedi.' end
    return true, ('Destek çağrısı yayınlandı (#%d).'):format(callId)
end

-- ── Yanıtla / kapat ──────────────────────────────────────────────────────────

function Dispatch.Respond(officer, callId)
    callId = tonumber(callId)
    if not callId then return false, 'Geçersiz çağrı.' end

    local affected = MySQL.update.await(
        [[UPDATE police_dispatch SET status = 'responded', responded_by_name = ?
          WHERE id = ? AND status = 'open']],
        { ('%s (%s)'):format(officer.name, officer.callsign), callId })
    if not affected or affected == 0 then return false, 'Çağrı bulunamadı ya da zaten yanıtlandı.' end

    Duty.BroadcastToOnDuty('x_police:client:notify',
        ('#%d numaralı çağrıya %s gidiyor.'):format(callId, officer.callsign), 'info', 5000)
    PoliceLogs.Log({
        logType = 'dispatch', action = 'call_responded',
        actorCharId = officer.charId, actorName = officer.name,
        details = { callId = callId },
    })
    return true, ('#%d çağrısını üstlendin.'):format(callId)
end

function Dispatch.Close(officer, callId)
    callId = tonumber(callId)
    if not callId then return false, 'Geçersiz çağrı.' end

    local affected = MySQL.update.await(
        [[UPDATE police_dispatch SET status = 'closed'
          WHERE id = ? AND status IN ('open','responded')]], { callId })
    if not affected or affected == 0 then return false, 'Çağrı bulunamadı ya da zaten kapalı.' end

    PoliceLogs.Log({
        logType = 'dispatch', action = 'call_closed',
        actorCharId = officer.charId, actorName = officer.name,
        details = { callId = callId },
    })
    return true, ('#%d çağrısı kapatıldı.'):format(callId)
end

-- ── Telsiz (text) ────────────────────────────────────────────────────────────

function Dispatch.Radio(source, officer, message)
    message = tostring(message or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if message == '' then return false, 'Kullanım: /r [mesaj]' end
    if #message > 300 then return false, 'Mesaj çok uzun (300 karakter).' end

    for src in pairs(Duty.onDuty) do
        TriggerClientEvent('chat:addMessage', src, {
            color = { 80, 140, 220 },
            multiline = false,
            args = { ('[TELSİZ] %s (%s)'):format(officer.callsign, officer.rankLabel), message },
        })
    end
    return true
end
