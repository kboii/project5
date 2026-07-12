-- ════════════════════════════════════════════════════════════════════════
-- x_admin/server/management.lua  |  MANAGEMENT (4) + report yönetimi (Lead)
-- Yetki ver/al, duyuru, yetki reload, sunucu kapatma, report sil/aktar.
-- ════════════════════════════════════════════════════════════════════════

-- /setadmin [id] [seviye] [sebep] — KENDİ seviyenin ALTINDA bir seviye verebilirsin
RegisterAdminCommand('setadmin', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local level = tonumber(args[2])
    if not level or level < 0 or level > 7 then
        return NotifyError(src, 'Kullanım: /setadmin [id] [0-7] [sebep]')
    end
    local granterLevel = GetAdminLevel(src)
    if level >= granterLevel then
        return NotifyError(src, ('Yalnızca kendi seviyenin (%d) ALTINDA yetki verebilirsin.'):format(granterLevel))
    end

    local reason = JoinArgs(args, 3)
    local name = GetCharName(target)
    local license = GetLicense(target)
    local discord = GetDiscord(target)

    MySQL.query.await([[INSERT INTO staff_permissions (license, discord, admin_level, admin_name, is_active)
        VALUES (?, ?, ?, ?, 1)
        ON DUPLICATE KEY UPDATE admin_level = VALUES(admin_level), admin_name = VALUES(admin_name),
                                discord = VALUES(discord), is_active = 1]],
        { license, discord, level, name })

    ClearAdminCache(target)
    LogAdminAction(src, 'setadmin', target, { level = level, reason = reason })
    NotifySuccess(src, ('%s -> %s (%d).'):format(name, GetLevelName(level), level))
    Notify(target, 'admin', ('Yetki seviyen: %s'):format(GetLevelName(level)))
end)

-- /removeadmin [id] [sebep] — yetkiyi kaldır (hedefin seviyesi seninkinden düşük olmalı)
RegisterAdminCommand('removeadmin', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local reason = JoinArgs(args, 2)
    local targetLevel = GetAdminLevel(target)
    if targetLevel == 0 then return NotifyError(src, 'Bu oyuncu zaten staff değil.') end
    if targetLevel >= GetAdminLevel(src) then
        return NotifyError(src, 'Kendinle aynı/üst seviyeli birinin yetkisini alamazsın.')
    end

    MySQL.update('UPDATE staff_permissions SET admin_level = 0, is_active = 0 WHERE license = ?', { GetLicense(target) })
    ClearAdminCache(target)
    Admin.duty[target] = nil
    LogAdminAction(src, 'removeadmin', target, { reason = reason, oldLevel = targetLevel })
    NotifySuccess(src, ('%s yetkisi kaldırıldı.'):format(GetCharName(target)))
    Notify(target, 'admin', 'Staff yetkin kaldırıldı.')
end)

-- /serverannounce [mesaj] — tüm sunucuya duyuru
RegisterAdminCommand('serverannounce', function(src, args)
    local msg = JoinArgs(args, 1)
    if #msg < 1 then return NotifyError(src, 'Kullanım: /serverannounce [mesaj]') end
    for _, pid in ipairs(GetPlayers()) do
        Notify(tonumber(pid), 'announce', msg)
    end
    LogAdminAction(src, 'serverannounce', nil, { message = msg })
    NotifySuccess(src, 'Duyuru gönderildi.')
end)

-- /reloadpermissions — tüm online staff yetki cache'ini DB'den tazele
RegisterAdminCommand('reloadpermissions', function(src)
    ReloadAllPermissions()
    LogAdminAction(src, 'reloadpermissions', nil, nil)
    NotifySuccess(src, 'Admin yetkileri yeniden yüklendi.')
end)

-- /shutdownserver [sebep] — geri sayımlı kapatma
-- NOT: FiveM'de süreç-durdurma native'i yoktur; gerçek "stop" txAdmin işidir.
-- Bu komut geri sayım + duyuru + herkesi düşürür (graceful). txAdmin restart
-- ayrıca tetiklenebilir.
RegisterAdminCommand('shutdownserver', function(src, args)
    local reason = JoinArgs(args, 1); if #reason < 1 then reason = 'Bakım' end
    local delay = Config.Settings.shutdownDelaySeconds
    LogAdminAction(src, 'shutdownserver', nil, { reason = reason })

    for _, pid in ipairs(GetPlayers()) do
        Notify(tonumber(pid), 'announce', ('Sunucu %d sn içinde kapanıyor. Sebep: %s'):format(delay, reason))
    end
    NotifySuccess(src, ('Kapatma başlatıldı (%d sn).'):format(delay))

    SetTimeout(delay * 1000, function()
        for _, pid in ipairs(GetPlayers()) do
            DropPlayer(tonumber(pid), ('Sunucu kapatıldı.\nSebep: %s'):format(reason))
        end
        print(('[x_admin] /shutdownserver çağrıldı (sebep: %s). Süreç durdurma txAdmin tarafından yapılmalı.'):format(reason))
    end)
end)

-- ── Report yönetimi (Lead Admin) ──────────────────────────────────────────

-- /dr [id] [sebep] — raporu sil
RegisterAdminCommand('dr', function(src, args)
    Reports.Delete(src, args[1], JoinArgs(args, 2))
end)

-- /tr [id] [admin_id] — raporu aktar
RegisterAdminCommand('tr', function(src, args)
    Reports.Transfer(src, args[1], args[2])
end)
