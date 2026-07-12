-- x_property - prop* admin komutları
-- Desen: requireAdmin + joinReason (kritik işlemlerde sebep ZORUNLU) —
-- x_business/server/commands.lua ile aynı iskelet. Tüm işlemler loglu.
-- Tahliye gerektiren komutlar (delete/status/interior/point) işlemden ÖNCE
-- EjectOccupants çağırır (içeride oyuncu hapsolmasın — review C5).

local function requireAdmin(source, permission)
    if source == 0 then return false end
    if not HasAdminPermission(source, permission) then
        SendChatMessage(source, 'error', 'Bu komutu kullanma yetkin yok.')
        return false
    end
    return true
end

local function joinReason(args, fromIndex)
    if #args < fromIndex then return nil end
    local reason = table.concat(args, ' ', fromIndex):match('^%s*(.-)%s*$')
    if reason == '' then return nil end
    return reason
end

local function requireProperty(source, idArg)
    local propertyId = tonumber(idArg)
    local def = propertyId and Prop.Get(propertyId)
    if not def then
        SendChatMessage(source, 'error', 'Mülk bulunamadı. Liste için: /proplist')
        return nil
    end
    return def
end

local function adminActor(source)
    return {
        charId = GetCharacterId(source),
        name   = GetCharacterName(source),
        source = source,
        rank   = 999,
        isAdmin = true,
    }
end

-- ── Oluşturma / silme / durum ─────────────────────────────────────────────────

RegisterCommand('propcreate', function(source, args)
    if not requireAdmin(source, 'propcreate') then return end
    local typeName = args[1]
    local name = joinReason(args, 2)
    if not typeName or not name then
        SendChatMessage(source, 'error', 'Kullanım: /propcreate [tip] [isim]. Tipler: apartment, house, villa, motel_room, penthouse, office_residence, warehouse_living, custom')
        return
    end
    local propertyId, err = Prop.Create(source, typeName, name)
    if not propertyId then
        SendChatMessage(source, 'error', err)
    else
        SendChatMessage(source, 'success',
            ('"%s" oluşturuldu. ID: %d — bulunduğun konum entrance + management oldu.'):format(name, propertyId))
        SendChatMessage(source, 'info',
            ('Sonraki adımlar: /propaddress %d [adres], /propprice %d [fiyat], /propinterior %d [none|mlo|teleport] (shellKey), iç mekân için /proppoint %d exit.'):format(propertyId, propertyId, propertyId, propertyId))
    end
end, false)

RegisterCommand('propdelete', function(source, args)
    if not requireAdmin(source, 'propdelete') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local reason = joinReason(args, 2)
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /propdelete [id] [sebep]')
        return
    end
    local ejected = PropAccess.EjectOccupants(def.id, 'Mülk kaldırılıyor — dışarı alındın.')
    local ok, err = Prop.SoftDelete(source, def.id, reason)
    if ok then
        SendChatMessage(source, 'success',
            ('Mülk silindi: %s%s'):format(def.name, ejected > 0 and (' (%d oyuncu tahliye edildi)'):format(ejected) or ''))
    else
        SendChatMessage(source, 'error', err)
    end
end, false)

RegisterCommand('propstatus', function(source, args)
    if not requireAdmin(source, 'propstatus') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local status = args[2]
    local reason = joinReason(args, 3)
    if not status or not Prop.IsValidStatus(status) then
        SendChatMessage(source, 'error', 'Kullanım: /propstatus [id] [available|owned|rented|inactive|suspended] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu.')
        return
    end
    if status == 'inactive' or status == 'suspended' then
        PropAccess.EjectOccupants(def.id, 'Mülk kapatıldı — dışarı alındın.')
    end
    local old = def.status
    local ok, err = Prop.SetStatus(source, def.id, status, reason, 'admin')
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Durum: %s → %s (%s)'):format(old, status, def.name) or err)
end, false)

-- ── Kimlik / adres / tip ──────────────────────────────────────────────────────

RegisterCommand('propname', function(source, args)
    if not requireAdmin(source, 'propname') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local newName = joinReason(args, 2)
    if not newName then
        SendChatMessage(source, 'error', 'Kullanım: /propname [id] [yeni isim]')
        return
    end
    local ok, err = Prop.SetName(source, def.id, newName, nil)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'İsim güncellendi.' or err)
end, false)

RegisterCommand('propaddress', function(source, args)
    if not requireAdmin(source, 'propaddress') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local address = joinReason(args, 2)
    if not address then
        SendChatMessage(source, 'error', 'Kullanım: /propaddress [id] [adres] — örn: /propaddress 1 Vinewood Apartmanı No: 12')
        return
    end
    local ok, err = Prop.SetAddress(source, def.id, address, nil)
    SendChatMessage(source, ok and 'success' or 'error', ok and ('Adres: %s'):format(address) or err)
end, false)

RegisterCommand('proptype', function(source, args)
    if not requireAdmin(source, 'proptype') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local typeName = args[2]
    if not typeName then
        SendChatMessage(source, 'error', 'Kullanım: /proptype [id] [tip]')
        return
    end
    local ok, err = Prop.SetType(source, def.id, typeName, nil)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'Tip güncellendi.' or err)
end, false)

-- ── Sahiplik / fiyat / satış ──────────────────────────────────────────────────

RegisterCommand('propowner', function(source, args)
    if not requireAdmin(source, 'propowner') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local target = args[2]
    local reason = joinReason(args, 3)
    if not target then
        SendChatMessage(source, 'error', 'Kullanım: /propowner [id] [oyuncuId|citizenid|none] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu.')
        return
    end

    if target == 'none' then
        local ok, err = Prop.SetOwner(source, def.id, nil, nil, reason, 'admin')
        SendChatMessage(source, ok and 'success' or 'error',
            ok and ('Sahiplik kaldırıldı: %s (eski household pasifleştirildi).'):format(def.name) or err)
        return
    end

    local charId, isOnline, targetSource, err = ResolveCharacterTarget(target)
    if not charId then
        SendChatMessage(source, 'error', 'Hedef karakter bulunamadı (oyuncu ID veya citizenid).')
        return
    end
    local targetName = isOnline and GetCharacterName(targetSource) or GetOfflineCharacterName(charId)

    -- Limit: admin ataması MUAF — sadece uyarı (plan kararı).
    local cntRow = MySQL.single.await(
        'SELECT COUNT(*) AS cnt FROM properties WHERE owner_char_id = ? AND deleted_at IS NULL', { charId })
    if cntRow and cntRow.cnt >= Config.MaxPropertiesPerCharacter then
        SendChatMessage(source, 'warning',
            ('Uyarı: hedef zaten %d mülke sahip (limit %d) — admin ataması yine de yapılıyor.')
            :format(cntRow.cnt, Config.MaxPropertiesPerCharacter))
    end

    local ok, setErr = Prop.SetOwner(source, def.id, charId, targetName, reason, 'admin')
    if ok and isOnline then
        SendChatMessage(targetSource, 'success', ('"%s" mülkünün sahibi oldun.'):format(def.label or def.name))
    end
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Sahip: %s → %s'):format(def.name, targetName) or setErr)
end, false)

RegisterCommand('propprice', function(source, args)
    if not requireAdmin(source, 'propprice') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local ok, err = Prop.SetSalePrice(source, def.id, args[2], nil)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Fiyat: $%s'):format(args[2]) or err)
end, false)

RegisterCommand('propforsale', function(source, args)
    if not requireAdmin(source, 'propforsale') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local mode = args[2]
    if mode ~= 'on' and mode ~= 'off' then
        SendChatMessage(source, 'error', 'Kullanım: /propforsale [id] [on|off]')
        return
    end
    local ok, err = Prop.SetForSale(source, def.id, mode == 'on', nil)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and (mode == 'on' and 'Mülk satışa çıkarıldı.' or 'Mülk satıştan kaldırıldı.') or err)
end, false)

-- ── Noktalar / interior ───────────────────────────────────────────────────────

RegisterCommand('proppoint', function(source, args)
    if not requireAdmin(source, 'proppoint') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local pointType = args[2]
    if not pointType or not Prop.IsValidPointType(pointType) then
        SendChatMessage(source, 'error', 'Kullanım: /proppoint [id] [entrance|exit|management|stash|wardrobe|garage|furniture|mailbox|doorbell] (sil)')
        return
    end

    -- Giriş/çıkış noktası değişimi içerideki oyuncuların dönüş kapısını
    -- kaydırır — önce tahliye (review C5).
    if pointType == 'entrance' or pointType == 'exit' then
        PropAccess.EjectOccupants(def.id, 'Mülk noktaları güncelleniyor — dışarı alındın.')
    end

    if args[3] == 'sil' then
        local ok, err = Prop.ClearPoint(def.id, pointType)
        SendChatMessage(source, ok and 'success' or 'error',
            ok and ('%s noktası silindi.'):format(pointType) or err)
        return
    end

    local ped = GetPlayerPed(source)
    local ok, err = Prop.SetPoint(def.id, pointType, GetEntityCoords(ped), GetEntityHeading(ped))
    if ok then
        PropLog({
            logType = 'admin', propertyId = def.id, action = 'point_set',
            actorSource = source, newValue = { pointType = pointType },
        })
        SendChatMessage(source, 'success', ('%s noktası bulunduğun konuma tanımlandı.'):format(pointType))
        if pointType == 'entrance' and def.interiorId then
            SendChatMessage(source, 'info', 'Not: shell sergi noktası entrance altına otomatik hesaplanır, exit noktası gerekmez.')
        end
    else
        SendChatMessage(source, 'error', err)
    end
end, false)

RegisterCommand('propinterior', function(source, args)
    if not requireAdmin(source, 'propinterior') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local interiorType = args[2]
    local shellKey = args[3]
    if not interiorType then
        local keys = {}
        for k in pairs(Config.InteriorShells) do keys[#keys + 1] = k end
        table.sort(keys)
        SendChatMessage(source, 'error',
            'Kullanım: /propinterior [id] [none|mlo|teleport] (shellKey). Shell anahtarları: ' .. table.concat(keys, ', '))
        return
    end

    PropAccess.EjectOccupants(def.id, 'Mülk iç mekânı değiştiriliyor — dışarı alındın.')

    local ok, err = Prop.SetInterior(source, def.id, interiorType, shellKey, nil)
    if not ok then
        SendChatMessage(source, 'error', err)
        return
    end
    SendChatMessage(source, 'success', 'Interior güncellendi.')
    if interiorType == 'teleport' and not shellKey and not def.points.exit then
        SendChatMessage(source, 'warning',
            ('Not: shell YOKSA iç nokta gerekir → /proppoint %d exit (iç mekânda dururken).'):format(def.id))
    end
    if shellKey then
        SendChatMessage(source, 'info', 'Shell atandı: bucket otomatik AÇILDI (izolasyon zorunlu), exit noktası gerekmez.')
    end
end, false)

RegisterCommand('propbucket', function(source, args)
    if not requireAdmin(source, 'propinterior') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local mode = args[2]
    if mode ~= 'on' and mode ~= 'off' then
        SendChatMessage(source, 'error', 'Kullanım: /propbucket [id] [on|off] — aynı interioru kullanan mülkleri birbirinden izole eder.')
        return
    end
    PropAccess.EjectOccupants(def.id, 'Mülk iç mekânı değiştiriliyor — dışarı alındın.')
    local ok, err = Prop.SetUseBucket(source, def.id, mode == 'on', nil)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Instancing: %s'):format(mode == 'on' and 'açık' or 'kapalı') or err)
end, false)

-- ── Blip / görünürlük / kilit ─────────────────────────────────────────────────

RegisterCommand('propblip', function(source, args)
    if not requireAdmin(source, 'propblip') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local a2 = args[2]
    if a2 == 'on' or a2 == 'off' then
        local ok, err = Prop.SetBlipEnabled(source, def.id, a2 == 'on', 'admin')
        SendChatMessage(source, ok and 'success' or 'error',
            ok and ('Blip %s.'):format(a2 == 'on' and 'açıldı' or 'kapatıldı') or err)
        return
    end
    if args[2] and args[3] and args[4] then
        local ok, err = Prop.SetBlipData(source, def.id, args[2], args[3], args[4], nil)
        SendChatMessage(source, ok and 'success' or 'error', ok and 'Blip güncellendi.' or err)
        return
    end
    SendChatMessage(source, 'error', 'Kullanım: /propblip [id] [on|off] VEYA /propblip [id] [sprite] [renk] [scale]')
end, false)

RegisterCommand('proppublic', function(source, args)
    if not requireAdmin(source, 'proppublic') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local mode = args[2]
    if mode ~= 'on' and mode ~= 'off' then
        SendChatMessage(source, 'error', 'Kullanım: /proppublic [id] [on|off]')
        return
    end
    local ok, err = Prop.SetPublicVisible(source, def.id, mode == 'on', 'admin')
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Haritada görünürlük: %s'):format(mode == 'on' and 'açık' or 'kapalı') or err)
end, false)

RegisterCommand('proplock', function(source, args)
    if not requireAdmin(source, 'proplock') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local mode = args[2]
    if mode ~= 'on' and mode ~= 'off' then
        SendChatMessage(source, 'error', 'Kullanım: /proplock [id] [on|off] (admin kilit override)')
        return
    end
    local ok, err = Prop.SetLocked(source, def.id, mode == 'on', 'admin', GetCharacterId(source))
    SendChatMessage(source, ok and 'success' or 'error',
        ok and (mode == 'on' and 'Kapı kilitlendi.' or 'Kapı kilidi açıldı.') or err)
end, false)

-- ── Resident yönetimi (admin) ─────────────────────────────────────────────────

RegisterCommand('propresidents', function(source, args)
    if not requireAdmin(source, 'propresidents') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local list = PropResidents.GetAll(def.id)
    SendChatMessage(source, 'info', ('%s — sahip: %s | %d resident'):format(
        def.name, def.ownerName or 'Sahipsiz', #list))
    for _, r in ipairs(list) do
        SendChatMessage(source, 'info', ('  %s (%s) — %s'):format(
            r.character_name or '?', r.character_id, r.role))
    end
end, false)

-- Admin household onarımı: owner offline'ken de resident eklenebilir (N8).
RegisterCommand('propresidentadd', function(source, args)
    if not requireAdmin(source, 'propresidentadd') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local target = args[2]
    local role = args[3] or 'resident'
    if not target then
        SendChatMessage(source, 'error', 'Kullanım: /propresidentadd [id] [oyuncuId|citizenid] [co_owner|resident|guest]')
        return
    end
    local charId, isOnline, targetSource = ResolveCharacterTarget(target)
    if not charId then
        SendChatMessage(source, 'error', 'Hedef karakter bulunamadı.')
        return
    end
    local targetName = isOnline and GetCharacterName(targetSource) or GetOfflineCharacterName(charId)
    local ok, err = PropResidents.Add(def.id, charId, targetName, role, adminActor(source))
    if ok and isOnline then
        SendChatMessage(targetSource, 'success', ('"%s" mülküne resident olarak eklendin.'):format(def.label or def.name))
    end
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('%s eklendi (%s).'):format(targetName, role) or err)
end, false)

RegisterCommand('propresidentdel', function(source, args)
    if not requireAdmin(source, 'propresidentdel') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local targetCharId = args[2]
    local reason = joinReason(args, 3)
    if not targetCharId then
        SendChatMessage(source, 'error', 'Kullanım: /propresidentdel [id] [citizenid] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu.')
        return
    end
    local ok, err = PropResidents.Remove(def.id, targetCharId, adminActor(source), reason)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'Resident çıkarıldı.' or err)
end, false)

-- ── Bilgi / liste / loglar ────────────────────────────────────────────────────

RegisterCommand('propinfo', function(source, args)
    if not requireAdmin(source, 'propinfo') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local typeDef = Prop.TypeDef(def.propertyType)
    SendChatMessage(source, 'info', ('#%d %s — %s | %s'):format(
        def.id, def.name, typeDef.label, Prop.AddressOf(def)))
    SendChatMessage(source, 'info', ('Durum: %s | Kilit: %s | Sahip: %s'):format(
        def.status, def.isLocked and 'kilitli' or 'açık', def.ownerName or 'Sahipsiz'))
    SendChatMessage(source, 'info', ('Satılık: %s | Fiyat: %s | Interior: %s%s | Bucket: %s'):format(
        def.isForSale and 'evet' or 'hayır',
        def.salePrice and ('$' .. def.salePrice) or '—',
        def.interiorType, def.interiorId and ('/' .. def.interiorId) or '',
        def.useBucket and 'açık' or 'kapalı'))
    local pts = {}
    for pType in pairs(def.points) do pts[#pts + 1] = pType end
    table.sort(pts)
    SendChatMessage(source, 'info', 'Noktalar: ' .. (#pts > 0 and table.concat(pts, ', ') or 'yok'))
end, false)

RegisterCommand('proplist', function(source)
    if not requireAdmin(source, 'proplist') then return end
    local count = 0
    for _, def in pairs(Prop.cache) do
        count = count + 1
        SendChatMessage(source, 'info', ('#%d %s [%s] %s%s'):format(
            def.id, def.name, def.status,
            def.ownerName or 'Sahipsiz',
            def.isForSale and (' — SATILIK $' .. tostring(def.salePrice)) or ''))
    end
    if count == 0 then
        SendChatMessage(source, 'info', 'Kayıtlı mülk yok. /propcreate ile başla.')
    end
end, false)

RegisterCommand('proplogs', function(source, args)
    if not requireAdmin(source, 'proplogs') then return end
    local def = requireProperty(source, args[1]); if not def then return end
    local limit = math.min(tonumber(args[2]) or 10, 25)
    local rows = MySQL.query.await(
        'SELECT log_type, action, actor_name, reason, created_at FROM property_logs WHERE property_id = ? ORDER BY id DESC LIMIT ?',
        { def.id, limit }) or {}
    SendChatMessage(source, 'info', ('%s — son %d kayıt:'):format(def.name, #rows))
    for _, r in ipairs(rows) do
        SendChatMessage(source, 'info', ('  [%s] %s — %s%s'):format(
            r.log_type, r.action, r.actor_name or '?',
            r.reason and (' | ' .. r.reason) or ''))
    end
end, false)
