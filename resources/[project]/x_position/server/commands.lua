-- x_position - Player and admin commands

local function requireAdmin(source, permission)
    if not HasAdminPermission(source, permission) then
        SendChatMessage(source, 'error', 'Bu komutu kullanma yetkin yok.')
        return false
    end
    return true
end

local function findTarget(idStr)
    local targetId = tonumber(idStr)
    if not targetId then return nil end
    if GetPlayerName(targetId) then return targetId end
    return nil
end

local function fmtCoords(coords, heading)
    return ('X: %.2f  Y: %.2f  Z: %.2f  H: %.2f'):format(coords.x, coords.y, coords.z, heading or 0.0)
end

-- ── Player commands ────────────────────────────────────────────────────────────

-- /savepos — kendi pozisyonunu manuel kaydet
RegisterCommand('savepos', function(source)
    if source == 0 then return end
    local charId = GetCharacterId(source)
    if not charId then return end

    SavePosition(source, 'command', function(ok)
        if ok then
            SendChatMessage(source, 'success', 'Pozisyonun kaydedildi.')
        else
            SendChatMessage(source, 'error', 'Pozisyon kaydedilemedi, tekrar dene.')
        end
    end)
end, false)

-- /lastpos — kendi son kayıtlı pozisyonunu göster
RegisterCommand('lastpos', function(source)
    if source == 0 then return end
    local charId = GetCharacterId(source)
    if not charId then return end

    GetLastSavedPosition(charId, function(saved)
        if not saved then
            SendChatMessage(source, 'info', 'Henüz kayıtlı bir pozisyonun yok.')
            return
        end
        SendChatMessage(source, 'info', ('Son kayıtlı konumun: %s'):format(fmtCoords(saved.coords, saved.heading)))
    end)
end, false)

-- ── Admin commands ────────────────────────────────────────────────────────────

-- /apos [id] — hedefin cache + SQL pozisyonunu göster
RegisterCommand('apos', function(source, args)
    if source == 0 then return end
    if not requireAdmin(source, 'apos') then return end

    local target = findTarget(args[1])
    if not target then
        SendChatMessage(source, 'error', 'Kullanım: /apos [id]')
        return
    end

    local targetCharId = GetCharacterId(target)
    if not targetCharId then
        SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.')
        return
    end

    local cached = GetCachedPosition(target)
    if cached then
        SendChatMessage(source, 'info', ('[Cache] %s — %s'):format(GetCharacterName(target), fmtCoords(cached.coords, cached.heading)))
    else
        SendChatMessage(source, 'info', '[Cache] Henüz cache yok.')
    end

    GetLastSavedPosition(targetCharId, function(saved)
        if saved then
            SendChatMessage(source, 'info', ('[SQL] %s — %s'):format(GetCharacterName(target), fmtCoords(saved.coords, saved.heading)))
        else
            SendChatMessage(source, 'info', '[SQL] Kayıt yok.')
        end
    end)
end, false)

-- /forcesavepos [id] — hedefin pozisyonunu hemen kaydet
RegisterCommand('forcesavepos', function(source, args)
    if source == 0 then return end
    if not requireAdmin(source, 'forcesavepos') then return end

    local target = findTarget(args[1])
    if not target then
        SendChatMessage(source, 'error', 'Kullanım: /forcesavepos [id]')
        return
    end

    local targetCharId = GetCharacterId(target)
    if not targetCharId then
        SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.')
        return
    end

    SavePosition(target, 'admin', function(ok)
        if not ok then
            SendChatMessage(source, 'error', 'Kaydedilemedi.')
            return
        end
        SendChatMessage(source, 'success', ('%s pozisyonu kaydedildi.'):format(GetCharacterName(target)))
        LogPositionAction({
            action       = 'position_forced_save',
            actorLicense = GetPlayerLicense(source),
            actorCharId  = GetCharacterId(source),
            actorName    = GetCharacterName(source),
            targetCharId = targetCharId,
            reason       = 'admin',
        })
    end)
end, false)

-- /setlastpos [id] — hedefin SQL son pozisyonunu adminin bulunduğu konuma ayarla
RegisterCommand('setlastpos', function(source, args)
    if source == 0 then return end
    if not requireAdmin(source, 'setlastpos') then return end

    local target = findTarget(args[1])
    if not target then
        SendChatMessage(source, 'error', 'Kullanım: /setlastpos [id]')
        return
    end
    local targetCharId = GetCharacterId(target)
    if not targetCharId then
        SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.')
        return
    end

    local ped      = GetPlayerPed(source)
    local coords    = GetEntityCoords(ped)
    local heading   = GetEntityHeading(ped)
    local dimension = GetPlayerRoutingBucket(source)

    SaveCharacterPosition(targetCharId, {
        coords = coords, heading = heading, dimension = dimension,
        interiorId = nil, lastVehicleId = nil, lastVehicleSeat = nil, isDead = false,
    }, 'admin', function(ok)
        if not ok then
            SendChatMessage(source, 'error', 'Kaydedilemedi.')
            return
        end

        -- Hedef online ise cache'i de eşitle (yoksa bir sonraki interval gerçek
        -- konumuyla üzerine yazar — beklenen davranış, ama yüklü tutulur).
        local targetCache = PositionCache[target]
        if targetCache then
            targetCache.coords      = coords
            targetCache.heading     = heading
            targetCache.dimension   = dimension
            targetCache.dirty       = false
            targetCache.lastSavedAt = os.time()
        end

        SendChatMessage(source, 'success', ('%s son pozisyonu senin konumuna ayarlandı.'):format(GetCharacterName(target)))
        LogPositionAction({
            action       = 'position_saved',
            actorLicense = GetPlayerLicense(source),
            actorCharId  = GetCharacterId(source),
            actorName    = GetCharacterName(source),
            targetCharId = targetCharId,
            reason       = 'admin',
        })
    end)
end, false)

-- /resetpos [id] — hedefi fallback spawn'a sıfırla (online ise hemen ışınla)
RegisterCommand('resetpos', function(source, args)
    if source == 0 then return end
    if not requireAdmin(source, 'resetpos') then return end

    local target = findTarget(args[1])
    if not target then
        SendChatMessage(source, 'error', 'Kullanım: /resetpos [id]')
        return
    end
    local targetCharId = GetCharacterId(target)
    if not targetCharId then
        SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.')
        return
    end

    ResetCharacterPosition(targetCharId, function(ok)
        if not ok then
            SendChatMessage(source, 'error', 'Sıfırlanamadı.')
            return
        end

        TriggerClientEvent('x_position:client:applyPosition', target,
            vector3(Config.FallbackSpawn.x, Config.FallbackSpawn.y, Config.FallbackSpawn.z),
            Config.FallbackSpawn.w)

        SendChatMessage(source, 'success', ('%s fallback spawn\'a sıfırlandı.'):format(GetCharacterName(target)))
        SendChatMessage(target, 'info', 'Pozisyonun bir admin tarafından sıfırlandı.')
        LogPositionAction({
            action       = 'position_reset',
            actorLicense = GetPlayerLicense(source),
            actorCharId  = GetCharacterId(source),
            actorName    = GetCharacterName(source),
            targetCharId = targetCharId,
            reason       = 'admin',
        })
    end)
end, false)

-- /gotolastpos [id] — admini hedefin SQL'deki son pozisyonuna ışınla
RegisterCommand('gotolastpos', function(source, args)
    if source == 0 then return end
    if not requireAdmin(source, 'gotolastpos') then return end

    local target = findTarget(args[1])
    if not target then
        SendChatMessage(source, 'error', 'Kullanım: /gotolastpos [id]')
        return
    end
    local targetCharId = GetCharacterId(target)
    if not targetCharId then
        SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.')
        return
    end

    GetLastSavedPosition(targetCharId, function(saved)
        if not saved then
            SendChatMessage(source, 'error', 'Hedefin kayıtlı pozisyonu yok.')
            return
        end
        TriggerClientEvent('x_position:client:applyPosition', source, saved.coords, saved.heading)
        SendChatMessage(source, 'success', ('%s son pozisyonuna ışınlandın.'):format(GetCharacterName(target)))
    end)
end, false)

-- ── Serbest ışınlanma (kurulum aracı) ─────────────────────────────────────────
-- Ham koordinat teleportundan öte bir mantık taşımaz — x_business gibi
-- sistemlerin entrance/exit/management noktalarını ararken/test ederken
-- kullanışlı. Hedef mesafe/erişim kontrolü YOK — zaten sadece admini,
-- sadece kendi konumunu değiştiriyor (başka oyuncuya dokunmuyor).

-- /tppos [x] [y] [z] [heading?] — admini verilen koordinata ışınla
RegisterCommand('tppos', function(source, args)
    if source == 0 then return end
    if not requireAdmin(source, 'tppos') then return end
    local x, y, z = tonumber(args[1]), tonumber(args[2]), tonumber(args[3])
    local heading = tonumber(args[4])
    if not x or not y or not z then
        SendChatMessage(source, 'error', 'Kullanım: /tppos [x] [y] [z] [heading?]')
        return
    end
    TriggerClientEvent('x_position:client:applyPosition', source, vector3(x, y, z), heading or 0.0)
    SendChatMessage(source, 'success', ('Işınlandın: %.2f, %.2f, %.2f'):format(x, y, z))
end, false)

-- /interiors — /tpinterior için kullanılabilir shell isimlerini listele
RegisterCommand('interiors', function(source)
    if source == 0 then return end
    if not requireAdmin(source, 'tpinterior') then return end
    local rows = {}
    for key, def in pairs(Config.InteriorShells) do
        rows[#rows + 1] = ('%s (%s)'):format(key, def.label)
    end
    table.sort(rows)
    SendChatMessage(source, 'info', 'Kullanılabilir iç mekanlar: ' .. table.concat(rows, ', '))
end, false)

-- /tpinterior [isim] — bulunduğun konuma bir shell spawn edip içine ışınla.
-- qb-interior gerektirir; yoksa/hata verirse client temiz hata döner.
RegisterCommand('tpinterior', function(source, args)
    if source == 0 then return end
    if not requireAdmin(source, 'tpinterior') then return end
    local key = args[1]
    local def = key and Config.InteriorShells[key]
    if not def then
        SendChatMessage(source, 'error', 'Geçersiz isim. Liste için: /interiors')
        return
    end
    TriggerClientEvent('x_position:client:spawnInterior', source, key, def.export)
end, false)

-- /rminterior — o admin için spawn edilmiş shell'i temizle
RegisterCommand('rminterior', function(source)
    if source == 0 then return end
    if not requireAdmin(source, 'tpinterior') then return end
    TriggerClientEvent('x_position:client:despawnInterior', source)
end, false)

RegisterNetEvent('x_position:server:interiorFeedback', function(ok, message)
    local src = source
    SendChatMessage(src, ok and 'success' or 'error', message or (ok and 'İşlem tamamlandı.' or 'İşlem başarısız.'))
end)
