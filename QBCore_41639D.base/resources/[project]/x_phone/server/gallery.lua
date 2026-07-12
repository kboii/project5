-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Galeri + Kamera upload akışı
--  · Galeri satırları cihaza bağlı; silme soft (deleted_at).
--  · Kamera: server upload isteğini doğrular (provider + rate limit) →
--    client screenshot-basic ile provider'a yükler → dönen URL server'da
--    DOMAIN WHITELIST'e karşı doğrulanıp kaydedilir. Provider 'none' ise
--    kamera nazikçe reddeder; galeri yine tam çalışır.
-- ════════════════════════════════════════════════════════════════════════

Gallery = {}

local pendingUploads = {}   -- [source] = { deviceId, requestedAt } (tek seferlik bilet)

local function urlAllowed(url)
    if type(url) ~= 'string' or #url > 500 then return false end
    if not url:match('^https://') then return false end
    local host = url:match('^https://([^/]+)')
    if not host then return false end
    host = host:lower()
    for _, domain in ipairs(Config.Upload.AllowedDomains) do
        local d = domain:lower()
        if host == d or host:sub(-(#d + 1)) == ('.' .. d) then return true end
    end
    return false
end

function Gallery.List(session, beforeId)
    local rows
    if beforeId then
        rows = MySQL.query.await(
            [[SELECT id, url, caption, DATE_FORMAT(created_at, '%d.%m.%Y') AS at_fmt
              FROM phone_gallery
              WHERE device_id = ? AND deleted_at IS NULL AND id < ?
              ORDER BY id DESC LIMIT ?]],
            { session.deviceId, tonumber(beforeId), Config.GalleryPageSize })
    else
        rows = MySQL.query.await(
            [[SELECT id, url, caption, DATE_FORMAT(created_at, '%d.%m.%Y') AS at_fmt
              FROM phone_gallery
              WHERE device_id = ? AND deleted_at IS NULL
              ORDER BY id DESC LIMIT ?]],
            { session.deviceId, Config.GalleryPageSize })
    end
    rows = rows or {}
    return { items = rows, hasMore = #rows >= Config.GalleryPageSize }
end

function Gallery.Delete(session, photoId)
    local affected = MySQL.update.await(
        'UPDATE phone_gallery SET deleted_at = NOW() WHERE id = ? AND device_id = ? AND deleted_at IS NULL',
        { tonumber(photoId), session.deviceId })
    if (affected or 0) == 0 then return false, 'Fotoğraf bulunamadı.' end
    PhoneLogs.Log({ logType = 'gallery', action = 'photo_deleted',
        deviceId = session.deviceId, details = { photoId = tonumber(photoId) } })
    return true
end

-- Cihaza URL ile fotoğraf ekle (kamera dönüşü + AirShare kopyası ortak yolu)
function Gallery.AddPhoto(deviceId, url, caption, actorSource)
    if not urlAllowed(url) then
        if actorSource then
            PhoneLogs.Suspicious(actorSource, 'upload_bad_domain', { url = tostring(url):sub(1, 120) })
        end
        return false, 'Görsel adresi izinli değil.'
    end
    local count = MySQL.scalar.await(
        'SELECT COUNT(*) FROM phone_gallery WHERE device_id = ? AND deleted_at IS NULL', { deviceId }) or 0
    if count >= Config.MaxGalleryItems then
        return false, ('Galeri dolu (en fazla %d).'):format(Config.MaxGalleryItems)
    end
    local id = MySQL.insert.await(
        'INSERT INTO phone_gallery (device_id, url, caption) VALUES (?,?,?)',
        { deviceId, url, caption and tostring(caption):sub(1, 200) or nil })
    return true, nil, id
end

-- ── Kamera akışı ─────────────────────────────────────────────────────────────

-- 1) UI "çek" der → provider/limit doğrula → client'a yükleme talimatı
function Gallery.RequestCapture(source, session)
    if Config.Upload.Provider == 'none' or Config.Upload.Url == '' then
        return false, 'Fotoğraf yükleme sağlayıcısı yapılandırılmamış (Config.Upload).'
    end
    local okRate, wait = Devices.RateLimit(source, 'upload')
    if not okRate then return false, ('Çok sık fotoğraf — %d sn bekle.'):format(wait or 20) end

    pendingUploads[source] = { deviceId = session.deviceId, requestedAt = os.time() }
    TriggerClientEvent('x_phone:client:takePhoto', source, {
        url     = Config.Upload.Url,
        field   = Config.Upload.Field,
        headers = Config.Upload.Headers,
        quality = Config.Upload.Quality,
    })
    return true
end

-- 2) Client yükledi, URL döndü → bilet + domain doğrula → galeriye yaz
RegisterNetEvent('x_phone:server:photoUploaded', function(url)
    local src = source
    local ticket = pendingUploads[src]
    pendingUploads[src] = nil
    if not ticket then
        PhoneLogs.Suspicious(src, 'upload_without_ticket', { url = tostring(url):sub(1, 120) })
        return
    end
    if (os.time() - ticket.requestedAt) > 30 then return end   -- bayat bilet

    local ok, err, photoId = Gallery.AddPhoto(ticket.deviceId, url, nil, src)
    TriggerClientEvent('x_phone:client:data', src, {
        action = 'photoResult', ok = ok, error = err,
        data = ok and { id = photoId, url = url } or nil,
    })
    if ok then
        PhoneLogs.Log({ logType = 'gallery', action = 'photo_uploaded', actorSource = src,
            deviceId = ticket.deviceId, details = { photoId = photoId } })
    end
end)

RegisterNetEvent('x_phone:server:photoFailed', function(reason)
    local src = source
    if not pendingUploads[src] then return end
    pendingUploads[src] = nil
    TriggerClientEvent('x_phone:client:data', src, {
        action = 'photoResult', ok = false,
        error = 'Yükleme başarısız: ' .. tostring(reason or 'bilinmeyen hata'):sub(1, 80),
    })
end)

function Gallery.ClearPending(source)
    pendingUploads[source] = nil
end
