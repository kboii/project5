-- ════════════════════════════════════════════════════════════════════════
-- x_phone - AirShare (yakın paylaşım)
-- Kişi kartı veya fotoğrafı YAKINDAKİ (server-side mesafe) bir oyuncuya
-- gönderir; hedef kabul/ret eder. Hedefin de provision edilmiş bir telefonu
-- olmalı (veri CİHAZA yazılır). Bekleyen istekler in-memory, 30 sn ömürlü.
-- ════════════════════════════════════════════════════════════════════════

AirShare = {}

local pending = {}   -- [targetSource] = { fromSrc, fromName, toDeviceId, payload, expiresAt }

-- Hedefin envanterindeki İLK provision'lı telefon cihazı (yoksa nil)
local function findTargetDevice(targetSrc)
    local items = Bridge.FindPhoneItems(targetSrc)
    for _, it in ipairs(items) do
        local dev = Devices.GetByItemInstance(it.id)
        if dev and dev.disabled ~= 1 then return dev end
    end
    return nil
end

-- Paylaşım hedef listesi: yakındaki oyuncular (mesafeyle, isimle)
function AirShare.GetTargets(source)
    local me = Bridge.GetCoords(source)
    if not me then return {} end
    local out = {}
    for _, pid in ipairs(GetPlayers()) do
        local p = tonumber(pid)
        if p and p ~= source then
            local c = Bridge.GetCoords(p)
            if c then
                local dist = #(me - c)
                if dist <= Config.AirShare.Range then
                    out[#out + 1] = {
                        serverId = p,
                        name     = Bridge.GetCharacterName(p),
                        distance = math.floor(dist * 10) / 10,
                    }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.distance < b.distance end)
    return out
end

-- payload: { kind='contact', name, number } | { kind='photo', photoId }
function AirShare.Send(source, session, targetServerId, payload)
    local okRate, wait = Devices.RateLimit(source, 'airshare')
    if not okRate then return false, ('Çok sık paylaşım — %d sn bekle.'):format(wait or 30) end

    local targetSrc = tonumber(targetServerId)
    if not targetSrc or targetSrc == source or not Bridge.IsOnline(targetSrc) then
        return false, 'Hedef oyuncu bulunamadı.'
    end

    -- Mesafe SERVER'da doğrulanır — uzaktakine paylaşım client isteğiyle bile imkânsız
    local a, b = Bridge.GetCoords(source), Bridge.GetCoords(targetSrc)
    if not a or not b or #(a - b) > Config.AirShare.Range then
        PhoneLogs.Suspicious(source, 'airshare_out_of_range', { target = targetSrc })
        return false, 'Hedef çok uzakta.'
    end

    if pending[targetSrc] then return false, 'Hedefin bekleyen bir isteği var.' end

    local targetDevice = findTargetDevice(targetSrc)
    if not targetDevice then return false, 'Hedefin kullanılabilir telefonu yok.' end

    -- Payload doğrulama + zenginleştirme
    local kind = payload and payload.kind
    local clean
    if kind == 'contact' then
        local name = tostring(payload.name or ''):sub(1, 50)
        local number = tostring(payload.number or ''):gsub('%s', ''):sub(1, 16)
        if name == '' or number == '' then return false, 'Geçersiz kişi kartı.' end
        clean = { kind = 'contact', name = name, number = number }
    elseif kind == 'photo' then
        -- Fotoğraf GÖNDERENİN cihazına ait olmalı (yabancı photoId ölür)
        local row = MySQL.single.await(
            'SELECT url FROM phone_gallery WHERE id = ? AND device_id = ? AND deleted_at IS NULL',
            { tonumber(payload.photoId), session.deviceId })
        if not row then
            PhoneLogs.Suspicious(source, 'airshare_foreign_photo', { photoId = payload.photoId })
            return false, 'Fotoğraf bulunamadı.'
        end
        clean = { kind = 'photo', url = row.url }
    else
        return false, 'Geçersiz paylaşım türü.'
    end

    pending[targetSrc] = {
        fromSrc    = source,
        fromName   = Bridge.GetCharacterName(source),
        fromNumber = session.number,
        toDeviceId = targetDevice.device_id,
        payload    = clean,
        expiresAt  = os.time() + Config.AirShare.RequestTimeout,
    }

    -- Hedefe bildir: telefonu açıksa modal, değilse x_notify
    local tSession = Devices.GetSession(targetSrc)
    local notice = {
        fromName = pending[targetSrc].fromName,
        kind     = clean.kind,
        preview  = clean.kind == 'contact' and clean.name or nil,
    }
    if tSession then
        TriggerClientEvent('x_phone:client:data', targetSrc,
            { action = 'airshareRequest', ok = true, data = notice })
    else
        Bridge.Notify(targetSrc,
            ('%s sana AirShare ile %s göndermek istiyor — telefonunu aç.')
                :format(notice.fromName, clean.kind == 'contact' and 'kişi kartı' or 'fotoğraf'),
            'info', 8000)
    end

    -- Zaman aşımı temizliği
    SetTimeout(Config.AirShare.RequestTimeout * 1000, function()
        local req = pending[targetSrc]
        if req and req.fromSrc == source and os.time() >= req.expiresAt then
            pending[targetSrc] = nil
            if Bridge.IsOnline(source) then
                TriggerClientEvent('x_phone:client:data', source,
                    { action = 'airshareResult', ok = false, error = 'İstek zaman aşımına uğradı.' })
            end
        end
    end)

    PhoneLogs.Log({ logType = 'airshare', action = 'sent', actorSource = source,
        deviceId = session.deviceId, targetCharId = Bridge.GetCharacterId(targetSrc),
        details = { kind = clean.kind } })
    return true
end

-- Bekleyen isteği getir (telefon açılınca UI sorar)
function AirShare.GetPending(source)
    local req = pending[source]
    if not req or os.time() >= req.expiresAt then return nil end
    return {
        fromName = req.fromName,
        kind     = req.payload.kind,
        preview  = req.payload.kind == 'contact' and req.payload.name or nil,
    }
end

function AirShare.Respond(source, accepted)
    local req = pending[source]
    pending[source] = nil
    if not req or os.time() >= req.expiresAt then return false, 'Bekleyen istek yok.' end

    local senderOnline = Bridge.IsOnline(req.fromSrc)

    if not accepted then
        PhoneLogs.Log({ logType = 'airshare', action = 'rejected', actorSource = source })
        if senderOnline then
            TriggerClientEvent('x_phone:client:data', req.fromSrc,
                { action = 'airshareResult', ok = false, error = 'Karşı taraf reddetti.' })
        end
        return true
    end

    -- Uygula: hedef CİHAZA yaz
    local ok, err
    if req.payload.kind == 'contact' then
        ok = pcall(MySQL.insert.await,
            'INSERT INTO phone_contacts (device_id, name, number) VALUES (?,?,?)',
            { req.toDeviceId, req.payload.name, req.payload.number })
        err = ok and nil or 'Numara zaten rehberde.'
    else
        ok, err = Gallery.AddPhoto(req.toDeviceId, req.payload.url, nil, source)
    end

    PhoneLogs.Log({ logType = 'airshare', action = ok and 'accepted' or 'accept_failed',
        actorSource = source, deviceId = req.toDeviceId,
        details = { kind = req.payload.kind, err = err } })

    if senderOnline then
        TriggerClientEvent('x_phone:client:data', req.fromSrc,
            { action = 'airshareResult', ok = ok == true,
              error = ok and nil or ('Karşı tarafta hata: ' .. tostring(err)),
              data = ok and { delivered = true } or nil })
    end
    if not ok then return false, err end
    return true
end

function AirShare.OnPlayerDropped(source)
    pending[source] = nil
    -- gönderen düştüyse hedefteki bekleyenler zaman aşımıyla temizlenir
end
