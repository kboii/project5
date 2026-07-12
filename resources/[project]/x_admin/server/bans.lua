-- ════════════════════════════════════════════════════════════════════════
-- x_admin/server/bans.lua  |  LEAD ADMIN (3)
-- qb-core 'bans' tablosunu kullanır (qb-core connect'te otomatik kontrol eder).
-- ════════════════════════════════════════════════════════════════════════

-- Süre arg'ını saat -> expire unix'e çevir (preset veya saat sayısı)
local function resolveExpire(durArg)
    local preset = Config.Ban.presets[durArg]
    if preset ~= nil then
        if preset == 0 then return Config.Ban.permExpire end          -- perm
        return os.time() + (preset * 3600)
    end
    local hours = tonumber(durArg)
    if hours and hours > 0 then return os.time() + (hours * 3600) end
    return nil
end

local function humanExpire(expire)
    if expire >= Config.Ban.permExpire then return 'KALICI' end
    return os.date('%Y-%m-%d %H:%M', expire)
end

-- /ban [id] [süre] [sebep] — online oyuncuyu banla
RegisterAdminCommand('ban', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local expire = resolveExpire(args[2])
    if not expire then return NotifyError(src, 'Kullanım: /ban [id] [1h/1d/7d/30d/perm veya saat] [sebep]') end
    local reason = JoinArgs(args, 3)
    if #reason < 2 then return NotifyError(src, 'Ban sebebi gerekli.') end

    local admin = GetAdminData(src)
    MySQL.insert('INSERT INTO bans (name, license, discord, ip, reason, expire, bannedby) VALUES (?, ?, ?, ?, ?, ?, ?)', {
        GetPlayerName(target), GetLicense(target),
        GetPlayerIdentifierByType(target, 'discord'),
        GetPlayerIdentifierByType(target, 'ip'),
        reason, expire, admin.name
    })
    LogAdminAction(src, 'ban', target, { reason = reason, expire = expire })
    DropPlayer(target, ('Sunucudan banlandın.\nYetkili: %s\nSebep: %s\nBitiş: %s'):format(admin.name, reason, humanExpire(expire)))
    NotifySuccess(src, ('%s banlandı. Bitiş: %s'):format(GetCharName(target), humanExpire(expire)))
end)

-- /unban [account_id] [sebep]  — account_id = license VEYA ban satır id'si
RegisterAdminCommand('unban', function(src, args)
    local idArg = args[1]
    if not idArg then return NotifyError(src, 'Kullanım: /unban [license veya banId] [sebep]') end
    local reason = JoinArgs(args, 2)

    local affected
    if tonumber(idArg) then
        affected = MySQL.update.await('DELETE FROM bans WHERE id = ?', { tonumber(idArg) })
    else
        affected = MySQL.update.await('DELETE FROM bans WHERE license = ?', { idArg })
    end
    -- MySQL.update.await -> affectedRows (sayı)
    local ok = (affected or 0) > 0
    LogAdminAction(src, 'unban', nil, { target = idArg, reason = reason })
    if ok then
        NotifySuccess(src, ('Ban kaldırıldı: %s'):format(idArg))
    else
        NotifyError(src, ('Eşleşen ban bulunamadı: %s'):format(idArg))
    end
end)

-- /offlineban [license] [süre] [sebep] — offline oyuncuyu license ile banla
RegisterAdminCommand('offlineban', function(src, args)
    local license = args[1]
    if not license then return NotifyError(src, 'Kullanım: /offlineban [license] [süre] [sebep]') end
    local expire = resolveExpire(args[2])
    if not expire then return NotifyError(src, 'Geçersiz süre. (1h/1d/7d/30d/perm veya saat)') end
    local reason = JoinArgs(args, 3)
    if #reason < 2 then return NotifyError(src, 'Ban sebebi gerekli.') end

    -- license'tan isim çek (players tablosundan, varsa)
    local row = MySQL.single.await('SELECT name FROM players WHERE license = ? LIMIT 1', { license })
    local admin = GetAdminData(src)
    MySQL.insert('INSERT INTO bans (name, license, discord, ip, reason, expire, bannedby) VALUES (?, ?, ?, ?, ?, ?, ?)', {
        row and row.name or 'offline', license, nil, nil, reason, expire, admin.name
    })
    LogAdminAction(src, 'offlineban', nil, { license = license, reason = reason, expire = expire })
    NotifySuccess(src, ('Offline ban eklendi: %s | Bitiş: %s'):format(license, humanExpire(expire)))
end)
