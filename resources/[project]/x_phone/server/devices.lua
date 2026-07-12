-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Cihaz motoru
--  · Provision: telefon itemi İLK açıldığında cihaz + numara üretilir ve
--    item_instance_id'ye kalıcı bağlanır. device_id/numara SUNUCUDA üretilir;
--    client'tan gelen hiçbir kimlik bilgisine güvenilmez.
--  · Duplicate koruması: cihaz item SATIR id'sine bağlıdır. Metadata kopyalanmış
--    sahte bir item farklı satır id taşır → eski cihaza asla çözülmez; yeni
--    (boş) cihaz açılır + metadata uyuşmazlığı şüpheli loglanır.
--  · Kilit: passcode SHA2(pepper..salt..kod) — düz metin hiçbir yerde tutulmaz,
--    doğrulama MySQL tarafında yapılır. Deneme sayacı + cooldown + brute force
--    şüpheli logu.
--  · Oturum: source başına tek açık telefon; her aksiyonda possession yeniden
--    doğrulanır (telefon düşürülür/çalınırsa oturum anında geçersizleşir).
-- ════════════════════════════════════════════════════════════════════════

Devices = {}

Devices.sessions = {}     -- [source] = { deviceId, itemId, number, charId, unlocked, openedAt }
Devices.byDevice = {}     -- [deviceId] = source (açık oturum sahibi)
Devices.lockState = {}    -- [deviceId] = { attempts, blockedUntil }

local deviceCache = {}    -- [deviceId] = DB satırı (kısa ömürlü cache, yazımda güncellenir)

-- ── Rate limiter (paylaşılan yardımcı — diğer modüller de kullanır) ─────────

local rateBuckets = {}    -- [source] = { [key] = { count, windowStart, blockedUntil } }

function Devices.RateLimit(source, key)
    local cfg = Config.RateLimits[key]
    if not cfg then return true end
    local now = os.time()
    rateBuckets[source] = rateBuckets[source] or {}
    local b = rateBuckets[source][key]
    if not b or (now - b.windowStart) >= cfg.window then
        b = { count = 0, windowStart = now, blockedUntil = b and b.blockedUntil or 0 }
        rateBuckets[source][key] = b
    end
    if b.blockedUntil > now then return false, b.blockedUntil - now end
    b.count = b.count + 1
    if b.count > cfg.max then
        b.blockedUntil = now + cfg.block
        PhoneLogs.Suspicious(source, 'rate_limit_' .. key, { count = b.count })
        return false, cfg.block
    end
    return true
end

function Devices.ClearRateState(source)
    rateBuckets[source] = nil
end

-- ── Kimlik üretimi (yalnız server) ───────────────────────────────────────────

local function genDeviceId()
    for _ = 1, 50 do
        local id = Config.DevicePrefix .. ('%08X'):format(math.random(0, 0x7FFFFFFF))
        local exists = MySQL.scalar.await('SELECT id FROM phone_devices WHERE device_id = ?', { id })
        if not exists then return id end
    end
    return nil
end

local function genNumber()
    for _ = 1, Config.Number.MaxRetries do
        local number = Config.Number.Pattern:gsub('#', function() return tostring(math.random(0, 9)) end)
        local exists = MySQL.scalar.await('SELECT id FROM phone_numbers WHERE number = ?', { number })
        if not exists then return number end
    end
    return nil
end

local SALT_CHARS = '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'
local function genSalt()
    local out = {}
    for i = 1, 12 do
        local idx = math.random(1, #SALT_CHARS)
        out[i] = SALT_CHARS:sub(idx, idx)
    end
    return table.concat(out)
end

-- ── Cihaz erişimi ────────────────────────────────────────────────────────────

function Devices.GetByDeviceId(deviceId)
    if deviceCache[deviceId] then return deviceCache[deviceId] end
    local row = MySQL.single.await(
        [[SELECT d.*, n.number FROM phone_devices d
          LEFT JOIN phone_numbers n ON n.device_id = d.device_id AND n.active = 1
          WHERE d.device_id = ? AND d.deleted_at IS NULL LIMIT 1]], { deviceId })
    if row then deviceCache[deviceId] = row end
    return row
end

function Devices.GetByItemInstance(itemId)
    local row = MySQL.single.await(
        [[SELECT d.*, n.number FROM phone_devices d
          LEFT JOIN phone_numbers n ON n.device_id = d.device_id AND n.active = 1
          WHERE d.item_instance_id = ? AND d.deleted_at IS NULL LIMIT 1]], { tonumber(itemId) })
    if row then deviceCache[row.device_id] = row end
    return row
end

function Devices.GetByNumber(number)
    local deviceId = MySQL.scalar.await(
        'SELECT device_id FROM phone_numbers WHERE number = ? AND active = 1', { number })
    if not deviceId then return nil end
    return Devices.GetByDeviceId(deviceId)
end

function Devices.InvalidateCache(deviceId)
    deviceCache[deviceId] = nil
end

-- ── Provision ────────────────────────────────────────────────────────────────
-- itemRow: x_inventory item satırı. Dönüş: deviceRow | nil, err

function Devices.Provision(source, itemRow)
    local existing = Devices.GetByItemInstance(itemRow.id)
    if existing then
        -- Metadata uyuşmazlığı = kopyalanmış/oynanmış item şüphesi
        local meta = type(itemRow.metadata) == 'table' and itemRow.metadata or {}
        if meta.device_id and meta.device_id ~= existing.device_id then
            PhoneLogs.Suspicious(source, 'metadata_device_mismatch',
                { itemId = itemRow.id, metaDevice = meta.device_id, realDevice = existing.device_id })
            Bridge.UpdateItemMetadata(itemRow.id, {
                device_id = existing.device_id, phone_number = existing.number, brand = Config.Brand,
            })
        end
        return existing
    end

    local charId = Bridge.GetCharacterId(source)
    if not charId then return nil, 'Karakter yüklenmemiş.' end

    local deviceId = genDeviceId()
    if not deviceId then return nil, 'Cihaz kimliği üretilemedi.' end
    local number = genNumber()
    if not number then return nil, 'Boş numara kalmadı — Config.Number.Pattern genişletilmeli.' end

    -- Sıra kritik: önce cihaz, sonra numara (numara FK-vari cihaza bağlı).
    -- Duplicate item yarışında UNIQUE(item_instance_id) ikinci INSERT'i düşürür.
    local ok = pcall(MySQL.insert.await,
        [[INSERT INTO phone_devices (device_id, item_instance_id, owner_character_id)
          VALUES (?,?,?)]], { deviceId, itemRow.id, charId })
    if not ok then
        -- Yarış: başka bir çağrı aynı item'ı bizden önce bağladı → onu kullan
        return Devices.GetByItemInstance(itemRow.id)
    end
    MySQL.insert.await('INSERT INTO phone_numbers (number, device_id) VALUES (?,?)', { number, deviceId })

    -- Item metadata yalnız GÖSTERİM içindir (envanter tooltip'i); otorite DB'dir.
    Bridge.UpdateItemMetadata(itemRow.id, {
        device_id = deviceId, phone_number = number, brand = Config.Brand,
    })

    PhoneLogs.Log({
        logType = 'device', action = 'provisioned', actorSource = source,
        deviceId = deviceId, number = number, details = { itemId = itemRow.id },
    })

    return Devices.GetByDeviceId(deviceId)
end

-- ── Oturum / açma ────────────────────────────────────────────────────────────

function Devices.GetSession(source)
    return Devices.sessions[source]
end

-- Her hassas aksiyonda çağrılır: oturum + possession hâlâ geçerli mi?
function Devices.ValidateSession(source)
    local s = Devices.sessions[source]
    if not s then return nil, 'Telefon açık değil.' end
    if not Bridge.HasItem(source, s.itemId) then
        -- Telefon düştü/çalındı/silindi — oturum ölür
        Devices.CloseSession(source, 'item_lost')
        return nil, 'Telefon artık üzerinde değil.'
    end
    return s
end

function Devices.CloseSession(source, reason)
    local s = Devices.sessions[source]
    if not s then return end
    Devices.sessions[source] = nil
    if Devices.byDevice[s.deviceId] == source then
        Devices.byDevice[s.deviceId] = nil
    end
    TriggerClientEvent('x_phone:client:close', source)
    if Config.Debug then
        print(('[x_phone] session closed src=%d device=%s reason=%s'):format(source, s.deviceId, reason or '?'))
    end
end

-- Telefon UI boot payload'ı (lock durumu, kayıtlı ayarlar, rozetler, app listesi)
function Devices.BuildBoot(source, device, opts)
    opts = opts or {}
    local unreadSms = MySQL.scalar.await(
        "SELECT COUNT(*) FROM phone_messages WHERE device_id = ? AND direction = 'in' AND is_read = 0",
        { device.device_id }) or 0
    local missedCalls = MySQL.scalar.await(
        'SELECT COUNT(*) FROM phone_calls WHERE device_id = ? AND seen = 0',
        { device.device_id }) or 0

    local apps = {}
    for _, app in ipairs(Config.Apps) do
        if app.enabled then
            apps[#apps + 1] = { id = app.id, label = app.label, icon = app.icon, dock = app.dock or false }
        end
    end

    local session = Devices.sessions[source]
    return {
        brand      = Config.Brand,
        deviceId   = device.device_id,
        number     = device.number,
        label      = device.label,
        wallpaper  = device.wallpaper,
        theme      = device.theme,
        locked     = device.lock_enabled == 1 and not (session and session.unlocked),
        lockDigits = { min = Config.Lock.MinDigits, max = Config.Lock.MaxDigits },
        badges     = { messages = unreadSms, dialer = missedCalls },
        apps       = apps,
        incomingCall = opts.incomingCall,   -- arama gelirken açılıyorsa
        activeCall   = opts.activeCall,     -- UI kapatılıp yeniden açıldıysa
    }
end

-- Ana açılış: possession → rate limit → provision → disabled → session → UI.
-- opts.silent: arama gelirken otomatik açılışta bildirimleri bastır.
function Devices.TryOpen(source, itemId, opts)
    opts = opts or {}
    local okRate, wait = Devices.RateLimit(source, 'open')
    if not okRate then
        Bridge.Notify(source, ('Çok hızlı — %d sn bekle.'):format(wait or 5), 'error')
        return false
    end

    itemId = tonumber(itemId)
    if not itemId or not Bridge.HasItem(source, itemId) then
        PhoneLogs.Suspicious(source, 'open_without_item', { itemId = itemId })
        return false
    end

    local itemRow = Bridge.GetItem(itemId)
    if not itemRow or (itemRow.item_name or itemRow.name) ~= Config.ItemName then
        PhoneLogs.Suspicious(source, 'open_wrong_item', { itemId = itemId })
        return false
    end

    local device, err = Devices.Provision(source, itemRow)
    if not device then
        Bridge.Notify(source, err or 'Telefon başlatılamadı.', 'error')
        return false
    end

    if device.disabled == 1 then
        Bridge.Notify(source, 'Bu cihaz operatör tarafından engellenmiş.', 'error')
        PhoneLogs.Log({ logType = 'device', action = 'open_blocked_disabled',
            actorSource = source, deviceId = device.device_id })
        return false
    end

    -- Aynı cihaz başka bir oyuncuda açıksa (teorik olarak imkânsız — item tek
    -- kişide olur; yine de savunma) eski oturumu kapat.
    local otherSrc = Devices.byDevice[device.device_id]
    if otherSrc and otherSrc ~= source then
        Devices.CloseSession(otherSrc, 'device_taken')
    end

    -- Kilitliyse oturum unlocked=false başlar; kilit yoksa direkt açık.
    Devices.sessions[source] = {
        deviceId = device.device_id,
        itemId   = itemId,
        number   = device.number,
        charId   = Bridge.GetCharacterId(source),
        unlocked = device.lock_enabled ~= 1,
        openedAt = os.time(),
    }
    Devices.byDevice[device.device_id] = source

    MySQL.update('UPDATE phone_devices SET last_used_at = NOW() WHERE device_id = ?', { device.device_id })
    Devices.InvalidateCache(device.device_id)

    -- UI kapatılıp yeniden açıldıysa süren çağrıyı boot'a taşı (ses zaten sürüyor)
    if not opts.incomingCall and Calls and Calls.bySrc and Calls.bySrc[source] then
        local c = Calls.registry[Calls.bySrc[source]]
        if c then
            local isFrom = c.from.src == source
            local peer = isFrom and c.to or c.from
            opts.activeCall = {
                state   = c.state == 'ringing' and (isFrom and 'outgoing' or 'incoming') or 'active',
                callId  = c.id, number = peer.number, name = peer.name,
                elapsed = c.answeredAt and (os.time() - c.answeredAt) or 0,
                speaker = isFrom and c.speaker.from or c.speaker.to,
            }
        end
    end

    local boot = Devices.BuildBoot(source, device, opts)
    TriggerClientEvent('x_phone:client:open', source, boot)

    PhoneLogs.Log({ logType = 'device', action = 'opened', actorSource = source,
        deviceId = device.device_id, number = device.number })
    return true
end

-- ── Kilit / passcode ─────────────────────────────────────────────────────────

local function hashPasscode(salt, code)
    -- MySQL SHA2 ile hesapla — Lua tarafında hash kütüphanesi yok (house deseni)
    return MySQL.scalar.await('SELECT SHA2(CONCAT(?,?,?), 256)', { Config.Lock.Pepper, salt, code })
end

local function validCodeFormat(code)
    if type(code) ~= 'string' then return false end
    if #code < Config.Lock.MinDigits or #code > Config.Lock.MaxDigits then return false end
    return code:match('^%d+$') ~= nil
end

function Devices.Unlock(source, code)
    local s = Devices.sessions[source]
    if not s then return false, 'Oturum yok.' end
    if s.unlocked then return true end

    local ls = Devices.lockState[s.deviceId] or { attempts = 0, blockedUntil = 0 }
    local now = os.time()
    if ls.blockedUntil > now then
        return false, ('Çok fazla yanlış deneme — %d sn bekle.'):format(ls.blockedUntil - now), ls.blockedUntil - now
    end

    if not validCodeFormat(code) then return false, 'Geçersiz şifre biçimi.' end

    local device = Devices.GetByDeviceId(s.deviceId)
    if not device or device.lock_enabled ~= 1 or not device.passcode_hash then
        s.unlocked = true
        return true
    end

    local candidate = hashPasscode(device.passcode_salt or '', code)
    if candidate == device.passcode_hash then
        s.unlocked = true
        Devices.lockState[s.deviceId] = nil
        PhoneLogs.Log({ logType = 'lock', action = 'unlock_ok', actorSource = source, deviceId = s.deviceId })
        return true
    end

    ls.attempts = ls.attempts + 1
    local remaining = Config.Lock.MaxAttempts - ls.attempts
    if ls.attempts >= Config.Lock.MaxAttempts then
        ls.blockedUntil = now + Config.Lock.CooldownSeconds
        ls.attempts = 0
        PhoneLogs.Suspicious(source, 'passcode_bruteforce', { deviceId = s.deviceId })
    else
        PhoneLogs.Log({ logType = 'lock', action = 'unlock_fail', actorSource = source,
            deviceId = s.deviceId, details = { remaining = remaining } })
    end
    Devices.lockState[s.deviceId] = ls

    if ls.blockedUntil > now then
        return false, ('Çok fazla yanlış deneme — %d sn kilitlendi.'):format(Config.Lock.CooldownSeconds),
               Config.Lock.CooldownSeconds
    end
    return false, ('Yanlış şifre (%d hak kaldı).'):format(remaining)
end

-- Şifre koy/değiştir. Değiştirmede eski şifre istenir (sahibi olmayan
-- hırsız kilidi olmayan telefona şifre koyabilir — bu KASITLI: gerçek hayatta da
-- kilitsiz çalıntı telefona şifre konabilir).
function Devices.SetPasscode(source, newCode, oldCode)
    local s = Devices.sessions[source]
    if not s or not s.unlocked then return false, 'Önce kilidi aç.' end
    if not validCodeFormat(newCode) then
        return false, ('Şifre %d-%d haneli rakam olmalı.'):format(Config.Lock.MinDigits, Config.Lock.MaxDigits)
    end

    local device = Devices.GetByDeviceId(s.deviceId)
    if device.lock_enabled == 1 and device.passcode_hash then
        if not oldCode or hashPasscode(device.passcode_salt or '', oldCode) ~= device.passcode_hash then
            PhoneLogs.Log({ logType = 'lock', action = 'passcode_change_fail', actorSource = source, deviceId = s.deviceId })
            return false, 'Mevcut şifre yanlış.'
        end
    end

    local salt = genSalt()
    local hash = hashPasscode(salt, newCode)
    MySQL.update(
        'UPDATE phone_devices SET lock_enabled = 1, passcode_hash = ?, passcode_salt = ? WHERE device_id = ?',
        { hash, salt, s.deviceId })
    Devices.InvalidateCache(s.deviceId)
    PhoneLogs.Log({ logType = 'lock', action = 'passcode_set', actorSource = source, deviceId = s.deviceId })
    return true
end

function Devices.RemovePasscode(source, currentCode)
    local s = Devices.sessions[source]
    if not s or not s.unlocked then return false, 'Önce kilidi aç.' end
    local device = Devices.GetByDeviceId(s.deviceId)
    if device.lock_enabled ~= 1 then return true end
    if not currentCode or hashPasscode(device.passcode_salt or '', currentCode) ~= device.passcode_hash then
        PhoneLogs.Log({ logType = 'lock', action = 'passcode_remove_fail', actorSource = source, deviceId = s.deviceId })
        return false, 'Mevcut şifre yanlış.'
    end
    MySQL.update(
        'UPDATE phone_devices SET lock_enabled = 0, passcode_hash = NULL, passcode_salt = NULL WHERE device_id = ?',
        { s.deviceId })
    Devices.InvalidateCache(s.deviceId)
    PhoneLogs.Log({ logType = 'lock', action = 'passcode_removed', actorSource = source, deviceId = s.deviceId })
    return true
end

-- ── Ayarlar ──────────────────────────────────────────────────────────────────

local WALLPAPERS = { default = true, midnight = true, sunset = true, forest = true, mono = true }
local THEMES = { dark = true, light = true }

function Devices.SetWallpaper(source, wp)
    local s = Devices.sessions[source]
    if not s or not s.unlocked then return false, 'Kilidi aç.' end
    if not WALLPAPERS[tostring(wp)] then return false, 'Geçersiz duvar kağıdı.' end
    MySQL.update('UPDATE phone_devices SET wallpaper = ? WHERE device_id = ?', { wp, s.deviceId })
    Devices.InvalidateCache(s.deviceId)
    return true
end

function Devices.SetTheme(source, theme)
    local s = Devices.sessions[source]
    if not s or not s.unlocked then return false, 'Kilidi aç.' end
    if not THEMES[tostring(theme)] then return false, 'Geçersiz tema.' end
    MySQL.update('UPDATE phone_devices SET theme = ? WHERE device_id = ?', { theme, s.deviceId })
    Devices.InvalidateCache(s.deviceId)
    return true
end

function Devices.SetLabel(source, label)
    local s = Devices.sessions[source]
    if not s or not s.unlocked then return false, 'Kilidi aç.' end
    label = tostring(label or ''):sub(1, 50)
    MySQL.update('UPDATE phone_devices SET label = ? WHERE device_id = ?',
        { label ~= '' and label or nil, s.deviceId })
    Devices.InvalidateCache(s.deviceId)
    return true
end
