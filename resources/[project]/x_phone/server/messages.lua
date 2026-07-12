-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Mesajlar (SMS)
-- İki-kopya modeli: her SMS gönderende OUT, hedef CİHAZDA IN satırı olarak
-- yaşar. Hedefin telefonu kimde/nerede olursa olsun IN kopyası cihaza yazılır
-- (offline teslimat bedava). Thread = (device_id, peer_number) çifti.
-- ════════════════════════════════════════════════════════════════════════

Messages = {}

local function pushTo(src, payload)
    if src and Bridge.IsOnline(src) then
        TriggerClientEvent('x_phone:client:data', src, payload)
    end
end

-- Dönüş: true | false, err
function Messages.Send(source, session, toNumber, body)
    local okRate, wait = Devices.RateLimit(source, 'sms')
    if not okRate then return false, ('Çok hızlı mesaj — %d sn bekle.'):format(wait or 10) end

    toNumber = tostring(toNumber or ''):gsub('%s', '')
    body = tostring(body or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if toNumber == '' then return false, 'Numara gerekli.' end
    if body == '' then return false, 'Mesaj boş olamaz.' end
    if #body > Config.Messages.MaxLength then
        return false, ('Mesaj en fazla %d karakter.'):format(Config.Messages.MaxLength)
    end
    if toNumber == session.number then return false, 'Kendine mesaj atamazsın.' end

    local targetDevice = Devices.GetByNumber(toNumber)
    if not targetDevice or targetDevice.disabled == 1 then
        return false, 'Numara ulaşılamıyor.'
    end

    -- İki kopya (gönderen okumuş sayılır)
    MySQL.insert(
        [[INSERT INTO phone_messages (device_id, peer_number, direction, body, is_read)
          VALUES (?,?,?,?,1)]],
        { session.deviceId, toNumber, 'out', body })
    MySQL.insert(
        [[INSERT INTO phone_messages (device_id, peer_number, direction, body, is_read)
          VALUES (?,?,?,?,0)]],
        { targetDevice.device_id, session.number, 'in', body })

    MySQL.insert(
        'INSERT INTO phone_notifications (device_id, app, title, body) VALUES (?,?,?,?)',
        { targetDevice.device_id, 'messages', 'Yeni Mesaj', body:sub(1, 80) })

    -- Hedef online + telefonu elinde mi? Canlı bildir.
    local targetSrc = Bridge.FindHolderSource(targetDevice.item_instance_id)
    if targetSrc then
        local tSession = Devices.GetSession(targetSrc)
        if tSession and tSession.deviceId == targetDevice.device_id then
            local senderName = MySQL.scalar.await(
                'SELECT name FROM phone_contacts WHERE device_id = ? AND number = ? LIMIT 1',
                { targetDevice.device_id, session.number })
            pushTo(targetSrc, { action = 'smsIncoming', ok = true, data = {
                fromNumber = session.number, fromName = senderName, body = body,
            } })
        else
            Bridge.Notify(targetSrc, ('Yeni mesaj: %s'):format(session.number), 'info', 4000)
        end
    end

    PhoneLogs.Log({ logType = 'sms', action = 'sent', actorSource = source,
        deviceId = session.deviceId, number = session.number,
        targetNumber = toNumber, details = { len = #body } })
    return true
end

-- Konuşma listesi: her peer için son mesaj + okunmamış sayısı
function Messages.GetThreads(session)
    local rows = MySQL.query.await(
        [[SELECT m.peer_number,
                 SUM(CASE WHEN m.direction = 'in' AND m.is_read = 0 THEN 1 ELSE 0 END) AS unread,
                 MAX(m.id) AS last_id
          FROM phone_messages m
          WHERE m.device_id = ?
          GROUP BY m.peer_number
          ORDER BY last_id DESC
          LIMIT ?]],
        { session.deviceId, Config.Messages.ThreadListSize }) or {}
    if #rows == 0 then return {} end

    -- Son mesaj gövdeleri + rehber adları
    local ids = {}
    for _, r in ipairs(rows) do ids[#ids + 1] = r.last_id end
    local lastRows = MySQL.query.await(
        ('SELECT id, body, direction, DATE_FORMAT(created_at, "%%d.%%m %%H:%%i") AS at_fmt FROM phone_messages WHERE id IN (%s)')
            :format(table.concat(ids, ',')), {}) or {}
    local lastById = {}
    for _, lr in ipairs(lastRows) do lastById[lr.id] = lr end

    local contacts = MySQL.query.await(
        'SELECT number, name FROM phone_contacts WHERE device_id = ?', { session.deviceId }) or {}
    local nameByNumber = {}
    for _, c in ipairs(contacts) do nameByNumber[c.number] = c.name end

    local out = {}
    for _, r in ipairs(rows) do
        local last = lastById[r.last_id] or {}
        out[#out + 1] = {
            number   = r.peer_number,
            name     = nameByNumber[r.peer_number],
            unread   = tonumber(r.unread) or 0,
            lastBody = last.body,
            lastDir  = last.direction,
            lastAt   = last.at_fmt,
        }
    end
    return out
end

-- Tek konuşma (sayfalı: beforeId'den ESKİ mesajlar; nil = en yeni sayfa)
function Messages.GetThread(session, peerNumber, beforeId)
    peerNumber = tostring(peerNumber or '')
    local rows
    if beforeId then
        rows = MySQL.query.await(
            [[SELECT id, direction, body, DATE_FORMAT(created_at, '%d.%m %H:%i') AS at_fmt
              FROM phone_messages
              WHERE device_id = ? AND peer_number = ? AND id < ?
              ORDER BY id DESC LIMIT ?]],
            { session.deviceId, peerNumber, tonumber(beforeId), Config.Messages.ThreadPageSize })
    else
        rows = MySQL.query.await(
            [[SELECT id, direction, body, DATE_FORMAT(created_at, '%d.%m %H:%i') AS at_fmt
              FROM phone_messages
              WHERE device_id = ? AND peer_number = ?
              ORDER BY id DESC LIMIT ?]],
            { session.deviceId, peerNumber, Config.Messages.ThreadPageSize })
    end
    rows = rows or {}

    -- Okundu işaretle (yalnız ilk sayfada — kullanıcı thread'i açtı)
    if not beforeId then
        MySQL.update(
            "UPDATE phone_messages SET is_read = 1 WHERE device_id = ? AND peer_number = ? AND direction = 'in' AND is_read = 0",
            { session.deviceId, peerNumber })
    end

    local name = MySQL.scalar.await(
        'SELECT name FROM phone_contacts WHERE device_id = ? AND number = ? LIMIT 1',
        { session.deviceId, peerNumber })

    -- UI eski→yeni ister; DESC çektik, ters çevir
    local ordered = {}
    for i = #rows, 1, -1 do ordered[#ordered + 1] = rows[i] end
    return { number = peerNumber, name = name, messages = ordered,
             hasMore = #rows >= Config.Messages.ThreadPageSize }
end

-- Konuşmayı sil — YALNIZ kendi cihaz kopyası (karşı taraf etkilenmez)
function Messages.DeleteThread(session, peerNumber)
    local affected = MySQL.update.await(
        'DELETE FROM phone_messages WHERE device_id = ? AND peer_number = ?',
        { session.deviceId, tostring(peerNumber or '') })
    PhoneLogs.Log({ logType = 'sms', action = 'thread_deleted',
        deviceId = session.deviceId, targetNumber = tostring(peerNumber or ''),
        details = { rows = affected } })
    return true
end
