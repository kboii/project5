-- x_tattoo - Admin komutları
-- Desen: requireAdmin + joinReason (kritik işlemlerde sebep ZORUNLU) —
-- x_property/x_business/server/commands.lua ile aynı iskelet.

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

-- Hedef SADECE çevrimiçi bir oyuncu olabilir (x_vehicle'ın admin komutlarıyla
-- aynı sınır) — server id -> characterId çözümlemesi.
local function resolveTargetChar(idArg)
    local targetSrc = tonumber(idArg)
    if not targetSrc then return nil, nil end
    local charId = GetCharacterId(targetSrc)
    if not charId then return nil, nil end
    return charId, targetSrc
end

-- ── /dovmenoktasi oluştur|sil ─────────────────────────────────────────────────
-- x_barber/server/shops.lua'daki /berbernokta deseninin BİREBİR aynısı.

RegisterCommand('dovmenoktasi', function(source, args)
    if not requireAdmin(source, 'atattoo') then return end

    local sub = (args[1] or ''):lower()
    local isCreate = (sub == 'olustur') or (sub == 'olu\197\159tur')  -- \197\159 = ş

    if isCreate then
        local name = (#args > 1)
            and table.concat(args, ' ', 2):match('^%s*(.-)%s*$')
            or  'Dövmeci Noktası'

        local ped    = GetPlayerPed(source)
        local coords = GetEntityCoords(ped)
        local shopId = ('dynamic_%d'):format(math.floor(GetGameTimer()))

        MySQL.insert(
            [[INSERT INTO tattoo_shops
                (shop_id, label, shop_type, coords_x, coords_y, coords_z, radius, is_active)
              VALUES (?,?,?,?,?,?,?,1)]],
            { shopId, name, 'regular', coords.x, coords.y, coords.z, 3.0 },
            function(insertId)
                if not insertId then
                    SendChatMessage(source, 'error', 'Nokta kaydedilemedi (DB hatası).')
                    return
                end
                local def = {
                    id             = shopId,
                    label          = name,
                    type           = 'regular',
                    coords         = coords,
                    radius         = 3.0,
                    blipEnabled    = true,
                    blipSprite     = 75,
                    blipColor      = 5,
                    blipScale      = 0.75,
                    blipShortRange = true,
                    isDynamic      = true,
                }
                InjectTattooZone(def)
                TriggerClientEvent('x_tattoo:client:addShop', -1, def)
                SendChatMessage(source, 'success', ('"%s" dövmeci noktası oluşturuldu. ID: %s'):format(name, shopId))
                LogTattooAction({
                    action      = 'tattoo_zone_created',
                    actorCharId = GetCharacterId(source),
                    actorName   = GetCharacterName(source),
                    details     = { shopId = shopId, name = name },
                })
            end
        )

    elseif sub == 'sil' then
        local shopId = args[2]
        if not shopId then
            SendChatMessage(source, 'error', 'Kullanım: /dovmenoktasi sil [id]')
            return
        end

        MySQL.execute('UPDATE tattoo_shops SET is_active = 0 WHERE shop_id = ?', { shopId }, function(affected)
            if not affected or affected < 1 then
                SendChatMessage(source, 'error', 'Nokta bulunamadı: ' .. shopId)
                return
            end
            EjectTattooZone(shopId)
            TriggerClientEvent('x_tattoo:client:removeShop', -1, shopId)
            SendChatMessage(source, 'success', 'Dövmeci noktası silindi: ' .. shopId)
            LogTattooAction({
                action      = 'tattoo_zone_removed',
                actorCharId = GetCharacterId(source),
                actorName   = GetCharacterName(source),
                details     = { shopId = shopId },
            })
        end)

    else
        SendChatMessage(source, 'error', 'Kullanım:  /dovmenoktasi oluştur [isim]  |  /dovmenoktasi sil [id]')
    end
end, false)

-- ── /tesdovme — mesafesiz test açılışı ───────────────────────────────────────

RegisterCommand('tesdovme', function(source)
    if not requireAdmin(source, 'atattoo') then return end
    DoOpenTestTattooShop(source)
end, false)

-- ── /dovme ver|sil|temizle|liste ──────────────────────────────────────────────

RegisterCommand('dovme', function(source, args)
    local sub = (args[1] or ''):lower()
    local adminLicense = GetPlayerLicense(source)
    local adminCharId  = GetCharacterId(source)
    local adminName    = GetCharacterName(source)

    if sub == 'ver' then
        if not requireAdmin(source, 'tattoogive') then return end
        local targetCharId, targetSrc = resolveTargetChar(args[2])
        local tattooKey = args[3]
        local reason = joinReason(args, 4)
        if not targetCharId or not tattooKey or not reason then
            SendChatMessage(source, 'error', 'Kullanım: /dovme ver [id] [tattoo_key] [sebep]')
            return
        end

        local entry = GetTattooByKey(tattooKey)
        if not entry or not entry.isActive then
            SendChatMessage(source, 'error', 'Geçersiz veya pasif dövme: ' .. tattooKey)
            return
        end

        HasActiveTattoo(targetCharId, entry.id, function(already)
            if already then
                SendChatMessage(source, 'error', 'Hedefte bu dövme zaten var.')
                return
            end

            AddCharacterTattoo(targetCharId, entry, { source = 'admin', actorSource = source }, function(ok)
                if not ok then
                    SendChatMessage(source, 'error', 'Ekleme başarısız.')
                    return
                end
                if targetSrc then ApplyCharacterTattoos(targetSrc) end
                LogAdminTattooAction('admin_add_tattoo', adminLicense, adminCharId, adminName, targetCharId, entry.id, reason)
                SendChatMessage(source, 'success', ('%s dövmesi eklendi.'):format(entry.label))
            end)
        end)

    elseif sub == 'sil' then
        if not requireAdmin(source, 'tattooremove') then return end
        local targetCharId, targetSrc = resolveTargetChar(args[2])
        local characterTattooId = tonumber(args[3])
        local reason = joinReason(args, 4)
        if not targetCharId or not characterTattooId or not reason then
            SendChatMessage(source, 'error', 'Kullanım: /dovme sil [id] [karakterDovmeId] [sebep]')
            return
        end

        RemoveCharacterTattoo(targetCharId, characterTattooId, function(ok, removedOrErr)
            if not ok then
                SendChatMessage(source, 'error', 'Dövme bulunamadı.')
                return
            end
            if targetSrc then ApplyCharacterTattoos(targetSrc) end
            LogAdminTattooAction('admin_remove_tattoo', adminLicense, adminCharId, adminName, targetCharId, removedOrErr.tattooId, reason)
            SendChatMessage(source, 'success', 'Dövme kaldırıldı.')
        end)

    elseif sub == 'temizle' then
        if not requireAdmin(source, 'tattooclear') then return end
        local targetCharId, targetSrc = resolveTargetChar(args[2])
        local reason = joinReason(args, 3)
        if not targetCharId or not reason then
            SendChatMessage(source, 'error', 'Kullanım: /dovme temizle [id] [sebep]')
            return
        end

        ClearAllCharacterTattoos(targetCharId, function(ok, removedCount)
            if targetSrc then ApplyCharacterTattoos(targetSrc) end
            LogAdminTattooAction('admin_clear_all_tattoos', adminLicense, adminCharId, adminName, targetCharId, nil, reason, { removedCount = removedCount })
            SendChatMessage(source, 'success', ('%d dövme temizlendi.'):format(removedCount or 0))
        end)

    elseif sub == 'liste' then
        if not requireAdmin(source, 'tattooinfo') then return end
        local targetCharId = resolveTargetChar(args[2])
        if not targetCharId then
            SendChatMessage(source, 'error', 'Kullanım: /dovme liste [id]')
            return
        end

        LoadCharacterTattoos(targetCharId, function(list)
            if #list == 0 then
                SendChatMessage(source, 'info', 'Hedefte kayıtlı dövme yok.')
                return
            end
            for _, item in ipairs(list) do
                SendChatMessage(source, 'info', ('#%d — %s (%s)'):format(item.id, item.label or item.overlay, item.bodyZone))
            end
        end)

    else
        SendChatMessage(source, 'error', 'Kullanım: /dovme ver|sil|temizle|liste [id] ...')
    end
end, false)

-- ── /dovmekatalog ekle|fiyat|aktif|pasif ──────────────────────────────────────

RegisterCommand('dovmekatalog', function(source, args)
    if not requireAdmin(source, 'tattoocatalog') then return end
    local sub = (args[1] or ''):lower()
    local adminLicense = GetPlayerLicense(source)
    local adminCharId  = GetCharacterId(source)
    local adminName    = GetCharacterName(source)

    if sub == 'ekle' then
        -- /dovmekatalog ekle [tattoo_key] [collection] [overlay] [body_zone] [gender] [price] [label...]
        local tattooKey, collection, overlay, bodyZone, gender, price = args[2], args[3], args[4], args[5], args[6], tonumber(args[7])
        local label = joinReason(args, 8) or tattooKey

        if not tattooKey or not collection or not overlay or not bodyZone or not gender or not price then
            SendChatMessage(source, 'error', 'Kullanım: /dovmekatalog ekle [key] [collection] [overlay] [zone] [male|female|both] [fiyat] [isim...]')
            return
        end

        AdminAddCatalogEntry({
            tattooKey  = tattooKey,
            collection = collection,
            overlay    = overlay,
            bodyZone   = bodyZone,
            gender     = gender,
            price      = price,
            label      = label,
        }, function(ok, err)
            if not ok then
                SendChatMessage(source, 'error', 'Eklenemedi: ' .. tostring(err))
                return
            end
            LogAdminTattooAction('admin_catalog_add', adminLicense, adminCharId, adminName, nil, nil, 'catalog_add:' .. tattooKey)
            SendChatMessage(source, 'success', ('Katalog girdisi eklendi: %s'):format(tattooKey))
        end)

    elseif sub == 'fiyat' then
        local tattooKey, price = args[2], tonumber(args[3])
        if not tattooKey or not price then
            SendChatMessage(source, 'error', 'Kullanım: /dovmekatalog fiyat [key] [yeni_fiyat]')
            return
        end
        AdminSetCatalogPrice(tattooKey, price, function(ok, err)
            if not ok then
                SendChatMessage(source, 'error', 'Güncellenemedi: ' .. tostring(err))
                return
            end
            LogAdminTattooAction('admin_catalog_price', adminLicense, adminCharId, adminName, nil, nil, ('catalog_price:%s=%d'):format(tattooKey, price))
            SendChatMessage(source, 'success', ('Fiyat güncellendi: %s -> $%d'):format(tattooKey, price))
        end)

    elseif sub == 'aktif' or sub == 'pasif' then
        local tattooKey = args[2]
        if not tattooKey then
            SendChatMessage(source, 'error', ('Kullanım: /dovmekatalog %s [key]'):format(sub))
            return
        end
        AdminSetCatalogActive(tattooKey, sub == 'aktif', function(ok, err)
            if not ok then
                SendChatMessage(source, 'error', 'Güncellenemedi: ' .. tostring(err))
                return
            end
            LogAdminTattooAction('admin_catalog_' .. sub, adminLicense, adminCharId, adminName, nil, nil, 'catalog_' .. sub .. ':' .. tattooKey)
            SendChatMessage(source, 'success', ('%s -> %s'):format(tattooKey, sub))
        end)

    else
        SendChatMessage(source, 'error', 'Kullanım: /dovmekatalog ekle|fiyat|aktif|pasif ...')
    end
end, false)
