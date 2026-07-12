-- x_barber - Player and admin commands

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

-- ── Player commands ───────────────────────────────────────────────────────────

-- /barberreload — kendi SQL'de kayıtlı berber state'ini tekrar uygular
RegisterCommand('barberreload', function(source)
    local charId = GetCharacterId(source)
    if not charId then return end
    ApplySavedBarber(source)
    SendChatMessage(source, 'success', 'Saç/sakal durumun yeniden uygulandı.')
    LogBarberAction({ action = 'barber_reload', actorCharId = charId, targetCharId = charId })
end, false)

-- /barberfix — ped buglandıysa (overlay/component bozulduysa) SQL state'i zorla tekrar uygular
RegisterCommand('barberfix', function(source)
    local charId = GetCharacterId(source)
    if not charId then return end
    ApplySavedBarber(source)
    SendChatMessage(source, 'success', 'Saç/sakal düzeltildi.')
    LogBarberAction({ action = 'barber_reload', actorCharId = charId, targetCharId = charId, details = { via = 'barberfix' } })
end, false)

-- ── Admin commands ────────────────────────────────────────────────────────────

-- /abarber [id] — hedef oyuncu için berber editörünü açar (admin shop, ücretsiz, tüm kategoriler)
RegisterCommand('abarber', function(source, args)
    if not requireAdmin(source, 'abarber') then return end
    local target = findTarget(args[1])
    if not target then SendChatMessage(source, 'error', 'Kullanım: /abarber [id]') return end
    local charId = GetCharacterId(target)
    if not charId then SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.') return end

    LoadCharacterBarber(charId, function(barberState)
        local allCats   = GetAllCategoryKeys()
        local sessionId = CreateBarberSession(target, 'admin', charId, allCats)
        local prices    = {}
        for _, key in ipairs(allCats) do prices[key] = 0 end

        TriggerClientEvent('x_barber:client:openShop', target, {
            shopId      = 'admin',
            shopLabel   = 'Admin Berber',
            shopType    = 'admin',
            categories  = allCats,
            prices      = prices,
            barberState = barberState,
            balance     = 999999,
            sessionId   = sessionId,
        })

        SendChatMessage(source, 'success', ('%s için berber editörü açıldı.'):format(GetCharacterName(target)))
        LogBarberAction({
            action       = 'barber_shop_opened',
            actorCharId  = GetCharacterId(source),
            actorName    = GetCharacterName(source),
            targetCharId = charId,
            details      = { via = 'admin', shopId = 'admin' },
        })
    end)
end, false)

-- /tesberber — konum şartı olmadan, herhangi bir yerden kendi berber
-- editörünü açar. /abarber'dan farkı: hedef almaz (sadece kendine), ve
-- gerçek bir mağazanın fiyat/kategori/session akışını kullanır (ücretsiz
-- admin modu değil) — bu yüzden gerçek satın alma akışını test etmek için
-- daha uygundur.
RegisterCommand('tesberber', function(source)
    if source == 0 then return end
    if not requireAdmin(source, 'tesberber') then return end
    DoOpenTestBarberShop(source)
end, false)

-- /abarberreload [id] — hedefin SQL berber state'ini tekrar uygular
RegisterCommand('abarberreload', function(source, args)
    if not requireAdmin(source, 'barberreload') then return end
    local target = findTarget(args[1])
    if not target then SendChatMessage(source, 'error', 'Kullanım: /abarberreload [id]') return end
    local charId = GetCharacterId(target)
    if not charId then SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.') return end

    ApplySavedBarber(target)
    SendChatMessage(source, 'success', 'Hedefin saç/sakal durumu yeniden uygulandı.')
    LogBarberAction({
        action       = 'barber_reload',
        actorCharId  = GetCharacterId(source),
        actorName    = GetCharacterName(source),
        targetCharId = charId,
        details      = { via = 'admin' },
    })
end, false)

-- /barberinfo [id] — current version, source, updated_at, hair/beard özetini gösterir
RegisterCommand('barberinfo', function(source, args)
    if not requireAdmin(source, 'barberinfo') then return end
    local target = findTarget(args[1])
    if not target then SendChatMessage(source, 'error', 'Kullanım: /barberinfo [id]') return end
    local charId = GetCharacterId(target)
    if not charId then SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.') return end

    MySQL.single('SELECT * FROM character_barber_current WHERE character_id = ?', { charId }, function(row)
        if not row then
            SendChatMessage(source, 'info', 'Bu karakter için berber kaydı yok.')
            return
        end
        SendChatMessage(source, 'info', string.format(
            '[Berber] v%d | source:%s | güncellendi:%s', row.version, row.source, tostring(row.updated_at)
        ))
        SendChatMessage(source, 'info', string.format(
            'Saç: stil=%d doku=%d renk=%d vurgu=%d',
            row.hair_style, row.hair_texture, row.hair_color, row.hair_highlight
        ))
        SendChatMessage(source, 'info', string.format(
            'Sakal: stil=%d yoğunluk=%.2f renk=%d', row.beard_style, row.beard_opacity, row.beard_color
        ))
        if Config.EnableEyebrows and row.eyebrow_style ~= nil then
            SendChatMessage(source, 'info', string.format(
                'Kaş: stil=%d yoğunluk=%.2f renk=%d',
                row.eyebrow_style, row.eyebrow_opacity or 0, row.eyebrow_color or 0
            ))
        end
    end)
end, false)

-- /resetbarber [id] — default berber state oluşturur ve SQL'e kaydeder
RegisterCommand('resetbarber', function(source, args)
    if not requireAdmin(source, 'resetbarber') then return end
    local target = findTarget(args[1])
    if not target then SendChatMessage(source, 'error', 'Kullanım: /resetbarber [id]') return end
    local charId = GetCharacterId(target)
    if not charId then SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.') return end

    ResetCharacterBarber(charId, 'admin_reset', source, function(ok, state)
        if ok then
            TriggerClientEvent('x_barber:client:applyFinalBarber', target, state)
            SendChatMessage(source, 'success', 'Berber state sıfırlandı.')
        else
            SendChatMessage(source, 'error', 'Sıfırlama başarısız.')
        end
    end)
end, false)

-- /sethair [id] [style] [texture] [color] [highlight]
RegisterCommand('sethair', function(source, args)
    if not requireAdmin(source, 'sethair') then return end
    local target  = findTarget(args[1])
    local style, texture, color, highlight = tonumber(args[2]), tonumber(args[3]), tonumber(args[4]), tonumber(args[5])
    if not target or not style or not texture or not color or not highlight then
        SendChatMessage(source, 'error', 'Kullanım: /sethair [id] [style] [texture] [color] [highlight]')
        return
    end
    local charId = GetCharacterId(target)
    if not charId then SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.') return end

    LoadCharacterBarber(charId, function(current)
        local newState = {}
        for k, v in pairs(current) do newState[k] = v end
        newState.hair_style, newState.hair_texture, newState.hair_color, newState.hair_highlight = style, texture, color, highlight

        SaveCharacterBarber(charId, newState, {
            source = 'admin', reason = 'admin_set_hair', actorSource = source,
        }, function(ok, saved)
            if ok then
                TriggerClientEvent('x_barber:client:applyFinalBarber', target, saved)
                SendChatMessage(source, 'success', 'Saç ayarlandı.')
                LogBarberAction({
                    action       = 'admin_set_hair',
                    actorCharId  = GetCharacterId(source),
                    actorName    = GetCharacterName(source),
                    targetCharId = charId,
                    newState     = saved,
                })
            else
                SendChatMessage(source, 'error', 'Kaydedilemedi.')
            end
        end)
    end)
end, false)

-- /setbeard [id] [style] [opacity] [color]
RegisterCommand('setbeard', function(source, args)
    if not requireAdmin(source, 'setbeard') then return end
    local target = findTarget(args[1])
    local style, opacity, color = tonumber(args[2]), tonumber(args[3]), tonumber(args[4])
    if not target or not style or not opacity or not color then
        SendChatMessage(source, 'error', 'Kullanım: /setbeard [id] [style] [opacity 0-1] [color]')
        return
    end
    local charId = GetCharacterId(target)
    if not charId then SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.') return end

    LoadCharacterBarber(charId, function(current)
        local newState = {}
        for k, v in pairs(current) do newState[k] = v end
        newState.beard_style, newState.beard_opacity, newState.beard_color = style, opacity, color

        SaveCharacterBarber(charId, newState, {
            source = 'admin', reason = 'admin_set_beard', actorSource = source,
        }, function(ok, saved)
            if ok then
                TriggerClientEvent('x_barber:client:applyFinalBarber', target, saved)
                SendChatMessage(source, 'success', 'Sakal ayarlandı.')
                LogBarberAction({
                    action       = 'admin_set_beard',
                    actorCharId  = GetCharacterId(source),
                    actorName    = GetCharacterName(source),
                    targetCharId = charId,
                    newState     = saved,
                })
            else
                SendChatMessage(source, 'error', 'Kaydedilemedi.')
            end
        end)
    end)
end, false)

-- /barberrollback [id] — son geçerli snapshot'a döndürür
RegisterCommand('barberrollback', function(source, args)
    if not requireAdmin(source, 'barberrollback') then return end
    local target = findTarget(args[1])
    if not target then SendChatMessage(source, 'error', 'Kullanım: /barberrollback [id]') return end
    local charId = GetCharacterId(target)
    if not charId then SendChatMessage(source, 'error', 'Hedefin karakteri yüklenmemiş.') return end

    RestoreLastValidBarber(charId, source, function(ok, state)
        if ok then
            TriggerClientEvent('x_barber:client:applyFinalBarber', target, state)
            SendChatMessage(source, 'success', 'Son geçerli snapshot\'a döndürüldü.')
        else
            SendChatMessage(source, 'error', 'Geri alınacak snapshot bulunamadı.')
        end
    end)
end, false)
