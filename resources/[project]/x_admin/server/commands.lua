-- ════════════════════════════════════════════════════════════════════════
-- x_admin/server/commands.lua
-- Oyuncu + HELPER (1) + ADMIN (2) kademesi komutları.
-- LEAD ADMIN ve MANAGEMENT komutları: bans.lua / economy.lua / characters.lua
-- / management.lua dosyalarında. Ortak yardımcılar permissions.lua'da global.
-- ════════════════════════════════════════════════════════════════════════

Admin.freeze   = Admin.freeze   or {}
Admin.spec     = Admin.spec     or {}
Admin.savedPos = Admin.savedPos or {}  -- [license] = vector3

-- ════════════════════════════════════════════════════════════════════════
-- OYUNCU
-- ════════════════════════════════════════════════════════════════════════

-- /report [kategori] [mesaj]  (kategori opsiyonel — ilk kelime)
RegisterAdminCommand('report', function(src, args)
    Reports.Create(src, JoinArgs(args, 1))
end)

-- /cancelreport
RegisterAdminCommand('cancelreport', function(src)
    Reports.Cancel(src)
end)

-- ════════════════════════════════════════════════════════════════════════
-- HELPER (1)
-- ════════════════════════════════════════════════════════════════════════

-- /aduty — duty aç/kapat
RegisterAdminCommand('aduty', function(src)
    local admin = GetAdminData(src)
    if IsAdminOnDuty(src) then
        local d = Admin.duty[src]
        local duration = os.time() - d.startedAt
        MySQL.update('UPDATE admin_duty_sessions SET ended_at = NOW(), duration_seconds = ? WHERE id = ?',
            { duration, d.sessionId })
        Admin.duty[src] = nil
        LogAdminAction(src, 'duty_off', nil, { duration_seconds = duration })
        NotifySuccess(src, ('Duty KAPALI. Süre: %d dk %d sn.'):format(math.floor(duration / 60), duration % 60))
    else
        local sessionId = MySQL.insert.await(
            'INSERT INTO admin_duty_sessions (license, admin_name, started_at) VALUES (?, ?, NOW())',
            { admin.license, admin.name })
        Admin.duty[src] = { license = admin.license, name = admin.name, sessionId = sessionId, startedAt = os.time() }
        LogAdminAction(src, 'duty_on', nil, nil)
        NotifySuccess(src, ('Duty AÇIK (%s).'):format(GetLevelName(admin.level)))
    end
end)

-- /a ve /ra — staff/admin chat (duty staff görür)
local function StaffChat(src, args)
    local msg = JoinArgs(args, 1)
    if #msg < 1 then return NotifyError(src, 'Kullanım: /a [mesaj]') end
    local admin = GetAdminData(src)
    local line = ('%s [%s]: %s'):format(admin.name, GetLevelName(admin.level), msg)
    for dst, _ in pairs(Admin.duty) do Notify(dst, 'staff', line) end
    if not IsAdminOnDuty(src) then Notify(src, 'staff', line) end
    LogAdminAction(src, 'staff_chat', nil, { message = msg })
end
RegisterAdminCommand('a',  StaffChat)
RegisterAdminCommand('ra', StaffChat)

-- /ah — komut listesi (yetkiye göre)
RegisterAdminCommand('ah', function(src)
    local lvl = GetAdminLevel(src)
    Notify(src, 'info', ('Komutların (Seviye %d - %s):'):format(lvl, GetLevelName(lvl)))
    -- seviyeye göre gruplu kısa liste
    local groups = {
        { 1, 'HELPER',  '/aduty /a /ah /goto /freeze /unfreeze /spectate /stopspec /slap /check /charinfo /checkchar /pmadmin /revive /heal /reports /ar /cr /note' },
        { 2, 'ADMIN',   '/gethere /sendto /warn /kick /jail /unjail /sethp /setarmor /setpos /savepos /returnpos /getcar' },
        { 3, 'LEAD',    '/ban /unban /offlineban /checkmoney /moneyhistory /flaggedtransactions /itemhistory /weaponhistory /checkweapon /setname /setage /opencreator /resetappearance /dr /tr' },
        { 4, 'MGMT',    '/givemoney /takemoney /setmoney /ck /unck /setadmin /removeadmin /serverannounce /reloadpermissions /shutdownserver' },
    }
    for _, g in ipairs(groups) do
        if lvl >= g[1] then SendLine(src, Config.Prefix.info.color, ('[%s] %s'):format(g[2], g[3])) end
    end
end)

-- /goto [id] — oyuncuya ışınlan
RegisterAdminCommand('goto', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local c = GetEntityCoords(GetPlayerPed(target))
    TriggerClientEvent('x_admin:client:teleportCoords', src, c.x, c.y, c.z)
    LogAdminAction(src, 'goto', target, nil)
    NotifySuccess(src, ('%s adlı oyuncuya ışınlandın.'):format(GetCharName(target)))
end)

-- /freeze [id] — dondur
RegisterAdminCommand('freeze', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    Admin.freeze[target] = true
    TriggerClientEvent('x_admin:client:setFreeze', target, true)
    LogAdminAction(src, 'freeze', target, nil)
    NotifySuccess(src, ('%s donduruldu.'):format(GetCharName(target)))
    Notify(target, 'admin', 'Bir yetkili tarafından donduruldun.')
end)

-- /unfreeze [id] — çöz
RegisterAdminCommand('unfreeze', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    Admin.freeze[target] = nil
    TriggerClientEvent('x_admin:client:setFreeze', target, false)
    LogAdminAction(src, 'unfreeze', target, nil)
    NotifySuccess(src, ('%s çözüldü.'):format(GetCharName(target)))
    Notify(target, 'admin', 'Çözüldün.')
end)

-- /spectate [id] — izle
RegisterAdminCommand('spectate', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    Admin.spec[src] = target
    TriggerClientEvent('x_admin:client:spectate', src, target)
    LogAdminAction(src, 'spectate_on', target, nil)
    NotifySuccess(src, ('%s izleniyor. Durdurmak için /stopspec.'):format(GetCharName(target)))
end)

-- /stopspec — izlemeyi durdur
RegisterAdminCommand('stopspec', function(src)
    Admin.spec[src] = nil
    TriggerClientEvent('x_admin:client:spectate', src, false)
    LogAdminAction(src, 'spectate_off', nil, nil)
    NotifySuccess(src, 'Spectate durduruldu.')
end)

-- /slap [id] — 10 HP vur + hafif sıçrat
RegisterAdminCommand('slap', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    TriggerClientEvent('x_admin:client:slap', target)
    LogAdminAction(src, 'slap', target, nil)
    NotifySuccess(src, ('%s slaplandı.'):format(GetCharName(target)))
end)

-- /check [id] — oyuncu bilgisi
RegisterAdminCommand('check', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local ped = GetPlayerPed(target)
    local coords = GetEntityCoords(ped)
    local veh = GetVehiclePedIsIn(ped, false)
    local p = GetQBPlayer(target)

    Notify(src, 'info', ('──── /check : %s [%d] ────'):format(GetCharName(target), target))
    SendLine(src, Config.Prefix.info.color, ('License: %s'):format(GetLicense(target) or '?'))
    SendLine(src, Config.Prefix.info.color, ('Karakter ID: %s'):format(GetCharacterId(target) or '?'))
    SendLine(src, Config.Prefix.info.color, ('Admin Lvl: %d (%s)'):format(GetAdminLevel(target), GetLevelName(GetAdminLevel(target))))
    SendLine(src, Config.Prefix.info.color, ('Ping: %d ms'):format(GetPlayerPing(target)))
    local okHp, hp = pcall(GetEntityHealth, ped)
    local okArm, arm = pcall(GetPedArmour, ped)
    SendLine(src, Config.Prefix.info.color, ('Health: %s | Armor: %s'):format(okHp and hp or '?', okArm and arm or '?'))
    SendLine(src, Config.Prefix.info.color, ('Konum: %.1f, %.1f, %.1f | Araçta: %s'):format(coords.x, coords.y, coords.z, veh ~= 0 and 'Evet' or 'Hayır'))
    if Config.Settings.showMoneyOnCheck and p and p.PlayerData and p.PlayerData.money then
        SendLine(src, Config.Prefix.info.color, ('Para — Cash: %s | Bank: %s'):format(
            tostring(p.PlayerData.money.cash or 0), tostring(p.PlayerData.money.bank or 0)))
    end
end)

-- /charinfo [id] — detaylı karakter bilgisi
RegisterAdminCommand('charinfo', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local p = GetQBPlayer(target)
    if not p then return NotifyError(src, 'Hedefin aktif karakteri yok.') end
    local ci = p.PlayerData.charinfo or {}
    local job = p.PlayerData.job or {}
    local gang = p.PlayerData.gang or {}

    Notify(src, 'info', ('──── /charinfo : %s [%d] ────'):format(GetCharName(target), target))
    SendLine(src, Config.Prefix.info.color, ('İsim: %s %s'):format(ci.firstname or '?', ci.lastname or ''))
    SendLine(src, Config.Prefix.info.color, ('Citizen ID: %s'):format(p.PlayerData.citizenid or '?'))
    SendLine(src, Config.Prefix.info.color, ('Doğum: %s | Cinsiyet: %s'):format(ci.birthdate or '?', ci.gender == 1 and 'Kadın' or 'Erkek'))
    SendLine(src, Config.Prefix.info.color, ('Telefon: %s'):format(ci.phone or '?'))
    SendLine(src, Config.Prefix.info.color, ('Meslek: %s (%s) | Çete: %s'):format(job.label or '?', job.grade and job.grade.name or '?', gang.label or 'Yok'))
    -- ülke/uyruk project_characters'tan
    local cid = p.PlayerData.citizenid
    local row = cid and MySQL.single.await('SELECT country FROM project_characters WHERE citizenid = ?', { cid })
    if row then SendLine(src, Config.Prefix.info.color, ('Uyruk: %s'):format(row.country or '?')) end
end)

-- /checkchar [id] — hızlı özet
RegisterAdminCommand('checkchar', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local p = GetQBPlayer(target)
    if not p then return NotifyError(src, 'Hedefin aktif karakteri yok.') end
    local job = p.PlayerData.job or {}
    SendLine(src, Config.Prefix.info.color, ('[%d] %s | CID: %s | Meslek: %s | Cash: %s Bank: %s'):format(
        target, GetCharName(target), p.PlayerData.citizenid or '?', job.label or '?',
        tostring(p.PlayerData.money and p.PlayerData.money.cash or 0),
        tostring(p.PlayerData.money and p.PlayerData.money.bank or 0)))
end)

-- /pmadmin [id] [mesaj] — oyuncuya özel admin mesajı
RegisterAdminCommand('pmadmin', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local msg = JoinArgs(args, 2)
    if #msg < 1 then return NotifyError(src, 'Kullanım: /pmadmin [id] [mesaj]') end
    Notify(target, 'admin', ('Yetkili mesajı: %s'):format(msg))
    NotifySuccess(src, ('%s adlı oyuncuya iletildi.'):format(GetCharName(target)))
    LogAdminAction(src, 'pmadmin', target, { message = msg })
end)

-- /revive [id]
RegisterAdminCommand('revive', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    TriggerClientEvent('x_admin:client:revive', target)
    LogAdminAction(src, 'revive', target, nil)
    NotifySuccess(src, ('%s revive edildi.'):format(GetCharName(target)))
    Notify(target, 'admin', 'Bir yetkili tarafından canlandırıldın.')
end)

-- /heal [id] — full HP + armor
RegisterAdminCommand('heal', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    TriggerClientEvent('x_admin:client:heal', target)
    LogAdminAction(src, 'heal', target, nil)
    NotifySuccess(src, ('%s iyileştirildi (full HP+armor).'):format(GetCharName(target)))
end)

-- Reportlar
RegisterAdminCommand('reports', function(src) Reports.List(src) end)
RegisterAdminCommand('ar', function(src, args) Reports.Claim(src, args[1]) end)
RegisterAdminCommand('cr', function(src, args) Reports.Close(src, args[1], JoinArgs(args, 2)) end)

-- /note [id] [not]
RegisterAdminCommand('note', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local note = JoinArgs(args, 2)
    if #note < 2 then return NotifyError(src, 'Kullanım: /note [id] [not]') end
    local charId = GetCharacterId(target)
    if not charId then return NotifyError(src, 'Hedefin aktif karakteri yok.') end
    local admin = GetAdminData(src)
    MySQL.insert([[INSERT INTO character_admin_notes (character_id, target_name, admin_license, admin_name, note)
        VALUES (?, ?, ?, ?, ?)]], { charId, GetCharName(target), admin.license, admin.name, note })
    LogAdminAction(src, 'note', target, { note = note })
    NotifySuccess(src, ('%s karakterine not eklendi.'):format(GetCharName(target)))
end)

-- ════════════════════════════════════════════════════════════════════════
-- ADMIN (2)
-- ════════════════════════════════════════════════════════════════════════

-- /gethere [id] — yanına çek
RegisterAdminCommand('gethere', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local c = GetEntityCoords(GetPlayerPed(src))
    TriggerClientEvent('x_admin:client:teleportCoords', target, c.x, c.y, c.z)
    LogAdminAction(src, 'gethere', target, nil)
    NotifySuccess(src, ('%s sana çekildi.'):format(GetCharName(target)))
    Notify(target, 'admin', 'Bir yetkili tarafından çekildin.')
end)

-- /sendto [id] [hedef_id] — oyuncuyu başkasına gönder
RegisterAdminCommand('sendto', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local dest = ResolveTarget(src, args[2]); if not dest then return end
    if target == dest then return NotifyError(src, 'Hedef ve varış aynı olamaz.') end
    local c = GetEntityCoords(GetPlayerPed(dest))
    TriggerClientEvent('x_admin:client:teleportCoords', target, c.x, c.y, c.z)
    LogAdminAction(src, 'sendto', target, { destination = dest })
    NotifySuccess(src, ('%s -> %s gönderildi.'):format(GetCharName(target), GetCharName(dest)))
end)

-- /warn [id] [sebep]
RegisterAdminCommand('warn', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local reason = JoinArgs(args, 2)
    if #reason < 2 then return NotifyError(src, 'Kullanım: /warn [id] [sebep]') end
    LogAdminAction(src, 'warn', target, { reason = reason })
    NotifySuccess(src, ('%s uyarıldı: %s'):format(GetCharName(target), reason))
    Notify(target, 'admin', ('UYARI aldın: %s'):format(reason))
end)

-- /kick [id] [sebep]
RegisterAdminCommand('kick', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local reason = JoinArgs(args, 2)
    if #reason < 1 then reason = 'Sebep belirtilmedi' end
    LogAdminAction(src, 'kick', target, { reason = reason })
    DropPlayer(target, ('Sunucudan atıldın.\nYetkili: %s\nSebep: %s'):format(GetAdminData(src).name, reason))
    NotifySuccess(src, ('Oyuncu atıldı. Sebep: %s'):format(reason))
end)

-- /jail [id] [süre] [sebep]  (süre: 30m/2h/1d/perm ya da dakika sayısı)
RegisterAdminCommand('jail', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local durArg = args[2]
    local minutes = Config.Jail.presets[durArg] or tonumber(durArg)
    if not minutes or minutes <= 0 then
        return NotifyError(src, 'Kullanım: /jail [id] [30m/2h/1d/perm veya dakika] [sebep]')
    end
    minutes = math.min(minutes, Config.Jail.maxMinutes)
    local reason = JoinArgs(args, 3)
    if #reason < 1 then reason = 'Sebep belirtilmedi' end

    local license = GetLicense(target)
    Admin.jail[license] = { expires = os.time() + (minutes * 60), reason = reason,
        name = GetCharName(target), src = target, minutes = minutes }
    TriggerClientEvent('x_admin:client:jail', target, Config.Jail.coords.x, Config.Jail.coords.y, Config.Jail.coords.z)
    LogAdminAction(src, 'jail', target, { minutes = minutes, reason = reason })
    NotifySuccess(src, ('%s %d dk jaillendi. Sebep: %s'):format(GetCharName(target), minutes, reason))
    Notify(target, 'admin', ('%d dakika jail aldın. Sebep: %s'):format(minutes, reason))
end)

-- /unjail [id]
RegisterAdminCommand('unjail', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local license = GetLicense(target)
    if not Admin.jail[license] then return NotifyError(src, 'Bu oyuncu jailde değil.') end
    Admin.jail[license] = nil
    TriggerClientEvent('x_admin:client:unjail', target)
    LogAdminAction(src, 'unjail', target, nil)
    NotifySuccess(src, ('%s jailden çıkarıldı.'):format(GetCharName(target)))
    Notify(target, 'admin', 'Jailden çıkarıldın.')
end)

-- /sethp [id] [hp]
RegisterAdminCommand('sethp', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local hp = tonumber(args[2])
    if not hp then return NotifyError(src, 'Kullanım: /sethp [id] [1-200]') end
    hp = math.max(1, math.min(Config.Health.max, math.floor(hp)))
    TriggerClientEvent('x_admin:client:setHealth', target, hp)
    LogAdminAction(src, 'sethp', target, { hp = hp })
    NotifySuccess(src, ('%s HP -> %d.'):format(GetCharName(target), hp))
end)

-- /setarmor [id] [armor]
RegisterAdminCommand('setarmor', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local arm = tonumber(args[2])
    if not arm then return NotifyError(src, 'Kullanım: /setarmor [id] [0-100]') end
    arm = math.max(Config.Armor.min, math.min(Config.Armor.max, math.floor(arm)))
    TriggerClientEvent('x_admin:client:setArmor', target, arm)
    LogAdminAction(src, 'setarmor', target, { armor = arm })
    NotifySuccess(src, ('%s Armor -> %d.'):format(GetCharName(target), arm))
end)

-- /setpos [id] [x] [y] [z]
RegisterAdminCommand('setpos', function(src, args)
    local target = ResolveTarget(src, args[1]); if not target then return end
    local x, y, z = tonumber(args[2]), tonumber(args[3]), tonumber(args[4])
    if not (x and y and z) then return NotifyError(src, 'Kullanım: /setpos [id] [x] [y] [z]') end
    TriggerClientEvent('x_admin:client:teleportCoords', target, x, y, z)
    LogAdminAction(src, 'setpos', target, { x = x, y = y, z = z })
    NotifySuccess(src, ('%s -> %.1f, %.1f, %.1f taşındı.'):format(GetCharName(target), x, y, z))
end)

-- /savepos — admin kendi konumunu kaydeder
RegisterAdminCommand('savepos', function(src)
    local c = GetEntityCoords(GetPlayerPed(src))
    Admin.savedPos[GetLicense(src)] = vector3(c.x, c.y, c.z)
    NotifySuccess(src, ('Konum kaydedildi: %.1f, %.1f, %.1f'):format(c.x, c.y, c.z))
end)

-- /returnpos — kayıtlı konuma dön
RegisterAdminCommand('returnpos', function(src)
    local pos = Admin.savedPos[GetLicense(src)]
    if not pos then return NotifyError(src, 'Kayıtlı konum yok. Önce /savepos.') end
    TriggerClientEvent('x_admin:client:teleportCoords', src, pos.x, pos.y, pos.z)
    NotifySuccess(src, 'Kayıtlı konuma dönüldü.')
end)

-- /getcar [uid] — mevcut bir aracı (uid) yanına çek
RegisterAdminCommand('getcar', function(src, args)
    local uid = tonumber(args[1])
    if not uid then
        return NotifyError(src, 'Kullanim: /getcar [arac-uid]  (ornek: /getcar 24)')
    end

    local netId = exports['x_vehicle']:GetNetIdByUid(uid)
    if not netId then
        return NotifyError(src, 'UID ' .. uid .. ' aktif degil. Arac spawned olmali.')
    end

    TriggerClientEvent('x_admin:client:getcar', src, netId)
    LogAdminAction(src, 'getcar', nil, { uid = uid, netId = netId })
    NotifySuccess(src, 'UID ' .. uid .. ' yanina cekiliyor.')
end)
