-- ════════════════════════════════════════════════════════════════════════
-- x_phone - Admin komutları
-- Yetki: Config.AdminPermissions + Bridge.HasAdminPermission (x_admin 0-7).
-- Yıkıcı işlemlerde (numara değiştir / disable / passcode reset / arşiv)
-- REASON ZORUNLU — boşsa işlem yapılmaz (proje disiplini). Hepsi loglanır.
-- ════════════════════════════════════════════════════════════════════════

local function reply(source, ok, msg)
    if source == 0 then print('[x_phone] ' .. tostring(msg)) return end
    Bridge.Notify(source, msg, ok and 'success' or 'error')
end

local function requireAdmin(source, permKey)
    if Bridge.HasAdminPermission(source, permKey) then return true end
    reply(source, false, 'Bu komut için yetkin yok.')
    PhoneLogs.Suspicious(source, 'admin_cmd_denied', { cmd = permKey })
    return false
end

local function joinArgs(args, fromIndex)
    local parts = {}
    for i = fromIndex, #args do parts[#parts + 1] = args[i] end
    return table.concat(parts, ' ')
end

-- deviceId VEYA numara ile cihaz çöz
local function resolveDevice(arg)
    if not arg or arg == '' then return nil end
    local device = Devices.GetByDeviceId(arg)
    if device then return device end
    return Devices.GetByNumber(arg)
end

-- /phonegive [oyuncuId] — oyuncuya telefon itemi ver (provision ilk açılışta)
RegisterCommand('phonegive', function(source, args)
    if not requireAdmin(source, 'phonegive') then return end
    local target = tonumber(args[1])
    if not target or not Bridge.IsOnline(target) then
        return reply(source, false, 'Kullanım: /phonegive [oyuncuId] (online olmalı)')
    end
    local charId = Bridge.GetCharacterId(target)
    if not charId then return reply(source, false, 'Hedefin aktif karakteri yok.') end

    local row = Bridge.GivePhoneItem(charId)
    if not row then return reply(source, false, 'Telefon verilemedi (envanter dolu olabilir).') end
    Bridge.RefreshInventory(target)

    PhoneLogs.Admin(source, 'phone_given', { target = charId, itemId = row.id })
    reply(source, true, ('Telefon verildi → %s.'):format(Bridge.GetCharacterName(target)))
    Bridge.Notify(target, 'Bir yetkili sana telefon verdi.', 'info')
end, false)

-- /phoneinfo [deviceId|numara|oyuncuId] — cihaz sorgusu
RegisterCommand('phoneinfo', function(source, args)
    if not requireAdmin(source, 'phoneinfo') then return end
    local arg = args[1]
    if not arg then return reply(source, false, 'Kullanım: /phoneinfo [deviceId|numara|oyuncuId]') end

    local devices = {}
    local asPlayer = tonumber(arg)
    if asPlayer and Bridge.IsOnline(asPlayer) then
        for _, it in ipairs(Bridge.FindPhoneItems(asPlayer)) do
            local d = Devices.GetByItemInstance(it.id)
            if d then devices[#devices + 1] = d end
        end
    else
        local d = resolveDevice(arg)
        if d then devices[1] = d end
    end

    if #devices == 0 then return reply(source, false, 'Cihaz bulunamadı.') end
    for _, d in ipairs(devices) do
        local holderSrc = Bridge.FindHolderSource(d.item_instance_id)
        reply(source, true, ('%s | No: %s | İlk sahip: %s | Taşıyan: %s | Kilit: %s | Engel: %s')
            :format(d.device_id, d.number or '-', d.owner_character_id,
                holderSrc and Bridge.GetCharacterName(holderSrc) or 'offline/stash',
                d.lock_enabled == 1 and 'VAR' or 'yok',
                d.disabled == 1 and 'EVET' or 'hayır'))
    end
    PhoneLogs.Admin(source, 'phone_info', { query = arg })
end, false)

-- /phonenumberset [deviceId] [yeniNumara] [sebep...] — numara değiştir
RegisterCommand('phonenumberset', function(source, args)
    if not requireAdmin(source, 'phonenumberset') then return end
    local device = resolveDevice(args[1])
    local newNumber = tostring(args[2] or ''):gsub('%s', '')
    local reason = joinArgs(args, 3)
    if not device or newNumber == '' then
        return reply(source, false, 'Kullanım: /phonenumberset [deviceId] [numara] [sebep]')
    end
    if #reason < 3 then return reply(source, false, 'Sebep zorunlu.') end

    local taken = MySQL.scalar.await('SELECT id FROM phone_numbers WHERE number = ?', { newNumber })
    if taken then return reply(source, false, 'Bu numara zaten kullanımda.') end

    local oldNumber = device.number
    MySQL.update.await('UPDATE phone_numbers SET number = ? WHERE device_id = ?',
        { newNumber, device.device_id })
    Devices.InvalidateCache(device.device_id)
    Bridge.UpdateItemMetadata(device.item_instance_id, {
        device_id = device.device_id, phone_number = newNumber, brand = Config.Brand,
    })

    PhoneLogs.Admin(source, 'number_changed', {
        deviceId = device.device_id, old = oldNumber, new = newNumber, reason = reason })
    reply(source, true, ('Numara değişti: %s → %s'):format(oldNumber or '-', newNumber))
end, false)

-- /phonedisable [deviceId] [on|off] [sebep...] — cihaz engelle/aç
RegisterCommand('phonedisable', function(source, args)
    if not requireAdmin(source, 'phonedisable') then return end
    local device = resolveDevice(args[1])
    local mode = tostring(args[2] or ''):lower()
    local reason = joinArgs(args, 3)
    if not device or (mode ~= 'on' and mode ~= 'off') then
        return reply(source, false, 'Kullanım: /phonedisable [deviceId] [on|off] [sebep]')
    end
    if #reason < 3 then return reply(source, false, 'Sebep zorunlu.') end

    local flag = mode == 'on' and 1 or 0
    MySQL.update.await('UPDATE phone_devices SET disabled = ? WHERE device_id = ?',
        { flag, device.device_id })
    Devices.InvalidateCache(device.device_id)

    -- Cihaz şu an açık oturumdaysa kapat
    local holder = Devices.byDevice[device.device_id]
    if flag == 1 and holder then Devices.CloseSession(holder, 'admin_disabled') end

    PhoneLogs.Admin(source, flag == 1 and 'device_disabled' or 'device_enabled',
        { deviceId = device.device_id, reason = reason })
    reply(source, true, ('Cihaz %s: %s'):format(flag == 1 and 'engellendi' or 'açıldı', device.device_id))
end, false)

-- /phonepasscodereset [deviceId] [sebep...] — şifreyi sıfırla (yüksek yetki)
RegisterCommand('phonepasscodereset', function(source, args)
    if not requireAdmin(source, 'phonepasscodereset') then return end
    local device = resolveDevice(args[1])
    local reason = joinArgs(args, 2)
    if not device then return reply(source, false, 'Kullanım: /phonepasscodereset [deviceId] [sebep]') end
    if #reason < 3 then return reply(source, false, 'Sebep zorunlu.') end

    MySQL.update.await(
        'UPDATE phone_devices SET lock_enabled = 0, passcode_hash = NULL, passcode_salt = NULL WHERE device_id = ?',
        { device.device_id })
    Devices.InvalidateCache(device.device_id)

    PhoneLogs.Admin(source, 'passcode_reset', { deviceId = device.device_id, reason = reason })
    reply(source, true, ('Şifre sıfırlandı: %s'):format(device.device_id))
end, false)

-- /phonearchive [deviceId] [sebep...] — cihazı arşivle (soft delete, en yüksek yetki)
RegisterCommand('phonearchive', function(source, args)
    if not requireAdmin(source, 'phonearchive') then return end
    local device = resolveDevice(args[1])
    local reason = joinArgs(args, 2)
    if not device then return reply(source, false, 'Kullanım: /phonearchive [deviceId] [sebep]') end
    if #reason < 3 then return reply(source, false, 'Sebep zorunlu.') end

    MySQL.update.await('UPDATE phone_devices SET deleted_at = NOW(), disabled = 1 WHERE device_id = ?',
        { device.device_id })
    MySQL.update.await('UPDATE phone_numbers SET active = 0 WHERE device_id = ?', { device.device_id })
    Devices.InvalidateCache(device.device_id)

    local holder = Devices.byDevice[device.device_id]
    if holder then Devices.CloseSession(holder, 'admin_archived') end

    PhoneLogs.Admin(source, 'device_archived', { deviceId = device.device_id, reason = reason })
    reply(source, true, ('Cihaz arşivlendi: %s (veriler DB\'de duruyor, numara serbest kalmadı)'):format(device.device_id))
end, false)

-- /phonelogs [deviceId|numara] [limit] — cihaz log dökümü
RegisterCommand('phonelogs', function(source, args)
    if not requireAdmin(source, 'phonelogs') then return end
    local device = resolveDevice(args[1])
    if not device then return reply(source, false, 'Kullanım: /phonelogs [deviceId|numara] (limit)') end
    local limit = math.max(1, math.min(30, tonumber(args[2]) or 10))

    local rows = MySQL.query.await(
        [[SELECT log_type, action, suspicious, actor_name, target_number,
                 DATE_FORMAT(created_at, '%d.%m %H:%i') AS at_fmt
          FROM phone_logs WHERE device_id = ? ORDER BY id DESC LIMIT ?]],
        { device.device_id, limit }) or {}
    if #rows == 0 then return reply(source, true, 'Bu cihaz için log yok.') end

    reply(source, true, ('──── %s logları (son %d) ────'):format(device.device_id, #rows))
    for _, r in ipairs(rows) do
        reply(source, true, ('%s | %s/%s%s | %s%s')
            :format(r.at_fmt, r.log_type, r.action,
                r.suspicious == 1 and ' [ŞÜPHELİ]' or '',
                r.actor_name or '-',
                r.target_number and (' → ' .. r.target_number) or ''))
    end
    PhoneLogs.Admin(source, 'logs_viewed', { deviceId = device.device_id, limit = limit })
end, false)
