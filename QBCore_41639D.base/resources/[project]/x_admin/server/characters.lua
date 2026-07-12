-- ════════════════════════════════════════════════════════════════════════
-- x_admin/server/characters.lua  |  LEAD ADMIN (3) + MANAGEMENT (4)
-- Karakter düzenleme: isim/yaş, görünüm yaratıcı/sıfırla, CK/unCK.
-- ════════════════════════════════════════════════════════════════════════

-- /setname [id] [ad] [soyad]
RegisterAdminCommand('setname', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local first, last = args[2], args[3]
    if not first or not last then return NotifyError(src, 'Kullanım: /setname [id] [ad] [soyad]') end
    local p = GetQBPlayer(target); if not p then return NotifyError(src, 'Hedefin aktif karakteri yok.') end

    local ci = p.PlayerData.charinfo
    ci.firstname, ci.lastname = first, last
    p.Functions.SetPlayerData('charinfo', ci)

    local cid = p.PlayerData.citizenid
    MySQL.update('UPDATE players SET name = ?, charinfo = ? WHERE citizenid = ?',
        { first .. ' ' .. last, json.encode(ci), cid })
    MySQL.update('UPDATE project_characters SET firstname = ?, lastname = ? WHERE citizenid = ?',
        { first, last, cid })

    LogAdminAction(src, 'setname', target, { name = first .. ' ' .. last })
    NotifySuccess(src, ('İsim değiştirildi: %s %s'):format(first, last))
    Notify(target, 'admin', ('Karakter ismin %s %s olarak değiştirildi.'):format(first, last))
end)

-- /setage [id] [yaş]  (metadata 'age' — modüler)
RegisterAdminCommand('setage', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local age = tonumber(args[2])
    if not age or age < 1 or age > 120 then return NotifyError(src, 'Kullanım: /setage [id] [1-120]') end
    local p = GetQBPlayer(target); if not p then return NotifyError(src, 'Hedefin aktif karakteri yok.') end

    p.Functions.SetMetaData('age', math.floor(age))
    LogAdminAction(src, 'setage', target, { age = age })
    NotifySuccess(src, ('%s yaşı %d olarak ayarlandı.'):format(GetCharName(target), age))
end)

-- /opencreator [id] — hedefte karakter/görünüm yaratıcısını (x_clothing admin
-- editörü) aç. Eskiden qb-clothing'in menü event'ini tetikliyordu; qb-clothing
-- kaldırıldığından x_clothing'in kendi /aclothing komutuyla aynı akışına
-- (LoadCharacterClothing + openAdminClothing) bağlandı.
RegisterAdminCommand('opencreator', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local charId = GetCharacterId(target)
    if not charId then return NotifyError(src, 'Hedefin aktif karakteri yok.') end

    if GetResourceState('x_clothing') ~= 'started' then
        return NotifyError(src, 'x_clothing çalışmıyor.')
    end

    exports.x_clothing:LoadCharacterClothing(charId, function(components, props)
        TriggerClientEvent('x_clothing:client:openAdminClothing', target, {
            targetSource = target,
            targetCharId = charId,
            targetName   = GetCharName(target),
            components   = components,
            props        = props,
        })
    end)

    LogAdminAction(src, 'opencreator', target, nil)
    NotifySuccess(src, ('%s için yaratıcı açıldı.'):format(GetCharName(target)))
    Notify(target, 'admin', 'Bir yetkili karakter yaratıcısını açtı.')
end)

-- /resetappearance [id] [sebep] — görünümü default'a sıfırla
RegisterAdminCommand('resetappearance', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local reason = JoinArgs(args, 2)
    TriggerClientEvent('x_admin:client:resetAppearance', target)
    LogAdminAction(src, 'resetappearance', target, { reason = reason })
    NotifySuccess(src, ('%s görünümü sıfırlandı.'):format(GetCharName(target)))
    Notify(target, 'admin', 'Görünümün bir yetkili tarafından sıfırlandı.')
end)

-- ── CK / unCK  (MANAGEMENT) ───────────────────────────────────────────────
-- Modüler: karakteri 'ck' metadata flag'i ile işaretler. Gerçek yaşam-döngüsü
-- zorlaması (karaktere girişi engelleme / yeni karakter zorlama) multichar/spawn
-- tarafında bu flag'e bakılarak eklenebilir.

-- /ck [id] [sebep]
RegisterAdminCommand('ck', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local reason = JoinArgs(args, 2)
    if #reason < 2 then return NotifyError(src, 'Kullanım: /ck [id] [sebep]') end
    local p = GetQBPlayer(target); if not p then return NotifyError(src, 'Hedefin aktif karakteri yok.') end

    p.Functions.SetMetaData('ck', { by = GetAdminData(src).name, reason = reason, time = os.time() })
    LogAdminAction(src, 'ck', target, { reason = reason })
    NotifySuccess(src, ('%s CK işaretlendi. Sebep: %s'):format(GetCharName(target), reason))
    Notify(target, 'admin', ('Karakterin CK edildi. Sebep: %s'):format(reason))
end)

-- /unck [id] [sebep]
RegisterAdminCommand('unck', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local reason = JoinArgs(args, 2)
    local p = GetQBPlayer(target); if not p then return NotifyError(src, 'Hedefin aktif karakteri yok.') end

    p.Functions.SetMetaData('ck', false)
    LogAdminAction(src, 'unck', target, { reason = reason })
    NotifySuccess(src, ('%s CK kaldırıldı.'):format(GetCharName(target)))
    Notify(target, 'admin', 'Karakterinin CK işareti kaldırıldı.')
end)
