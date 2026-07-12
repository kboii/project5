-- x_faction - fac* admin komutları + oyuncu komutları (/finvite /fkabul /fret)
-- Desen: requireAdmin + joinReason (kritik işlemlerde sebep ZORUNLU) —
-- kardeş sistemlerle aynı iskelet. Tüm işlemler loglu.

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

local function requireFaction(source, idArg)
    local def = Fac.Resolve(idArg)
    if not def then
        SendChatMessage(source, 'error', 'Örgüt bulunamadı (id veya iç ad). Liste için: /faclist')
        return nil
    end
    return def
end

local function adminActor(source)
    return {
        charId = GetCharacterId(source),
        name   = GetCharacterName(source),
        source = source,
        grade  = 9999,
        isAdmin = true,
    }
end

local function sendWarnings(source, warnings)
    for _, w in ipairs(warnings or {}) do
        SendChatMessage(source, 'warning', 'Uyarı: ' .. w .. ' (admin bypass)')
    end
end

-- ── Oluşturma / silme / durum ─────────────────────────────────────────────────

RegisterCommand('faccreate', function(source, args)
    if not requireAdmin(source, 'faccreate') then return end
    local typeName = args[1]
    local name = args[2]
    local label = joinReason(args, 3)
    if not typeName or not name or not label then
        SendChatMessage(source, 'error', 'Kullanım: /faccreate [tip] [icAd] [görünen isim]. Tipler: police, sheriff, ems, government, mechanic, news, taxi, security, law_firm, legal_org, gang, mafia, cartel, crew, custom')
        return
    end
    local factionId, err = Fac.Create(source, typeName, name, label)
    if not factionId then
        SendChatMessage(source, 'error', err)
    else
        SendChatMessage(source, 'success',
            ('"%s" oluşturuldu. ID: %d — bulunduğun konum HQ + management oldu, varsayılan ranklar kuruldu.'):format(label, factionId))
        SendChatMessage(source, 'info',
            ('Sonraki adımlar: /facowner %d [oyuncu] [sebep], /facvisibility %d [public|hidden], /facblip %d on, /facranks %d'):format(factionId, factionId, factionId, factionId))
    end
end, false)

RegisterCommand('facdelete', function(source, args)
    if not requireAdmin(source, 'facdelete') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local reason = joinReason(args, 2)
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /facdelete [id] [sebep]')
        return
    end
    local ok, err = Fac.SoftDelete(source, def.id, reason)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Örgüt silindi: %s (üyelikler pasifleştirildi).'):format(def.label) or err)
end, false)

RegisterCommand('facstatus', function(source, args)
    if not requireAdmin(source, 'facstatus') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local status = args[2]
    local reason = joinReason(args, 3)
    if not status or not Fac.IsValidStatus(status) then
        SendChatMessage(source, 'error', 'Kullanım: /facstatus [id] [active|inactive|suspended] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu.')
        return
    end
    local old = def.status
    local ok, err = Fac.SetStatus(source, def.id, status, reason, 'admin')
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Durum: %s → %s (%s)'):format(old, status, def.label) or err)
end, false)

-- ── Kimlik / bayraklar ────────────────────────────────────────────────────────

RegisterCommand('faclabel', function(source, args)
    if not requireAdmin(source, 'faclabel') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local newLabel = joinReason(args, 2)
    if not newLabel then
        SendChatMessage(source, 'error', 'Kullanım: /faclabel [id] [yeni görünen isim]')
        return
    end
    local ok, err = Fac.SetLabel(source, def.id, newLabel, nil)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'İsim güncellendi.' or err)
end, false)

RegisterCommand('factype', function(source, args)
    if not requireAdmin(source, 'factype') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    if not args[2] then
        SendChatMessage(source, 'error', 'Kullanım: /factype [id] [tip]')
        return
    end
    local ok, err = Fac.SetType(source, def.id, args[2], nil)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'Tip güncellendi.' or err)
end, false)

local function onOffCommand(cmdName, permKey, setter, onMsg, offMsg)
    RegisterCommand(cmdName, function(source, args)
        if not requireAdmin(source, permKey) then return end
        local def = requireFaction(source, args[1]); if not def then return end
        local mode = args[2]
        if mode ~= 'on' and mode ~= 'off' then
            SendChatMessage(source, 'error', ('Kullanım: /%s [id] [on|off]'):format(cmdName))
            return
        end
        local ok, err = setter(source, def.id, mode == 'on', nil)
        SendChatMessage(source, ok and 'success' or 'error',
            ok and (mode == 'on' and onMsg or offMsg) or err)
    end, false)
end

onOffCommand('faclegal',     'faclegal',     Fac.SetLegal,       'Örgüt YASAL olarak işaretlendi.',   'Örgüt İLLEGAL olarak işaretlendi.')
onOffCommand('facofficial',  'facofficial',  Fac.SetOfficial,    'Örgüt RESMİ olarak işaretlendi.',   'Resmi işareti kaldırıldı.')
onOffCommand('facwhitelist', 'facwhitelist', Fac.SetWhitelisted, 'Whitelist açıldı.',                 'Whitelist kapatıldı.')

RegisterCommand('facvisibility', function(source, args)
    if not requireAdmin(source, 'facvisibility') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local v = args[2]
    if not v or not Fac.IsValidVisibility(v) then
        SendChatMessage(source, 'error', 'Kullanım: /facvisibility [id] [public|hidden|admin_only]')
        return
    end
    local ok, err = Fac.SetVisibility(source, def.id, v, nil)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Görünürlük: %s'):format(v) or err)
end, false)

-- ── Sahiplik / limit ──────────────────────────────────────────────────────────

RegisterCommand('facowner', function(source, args)
    if not requireAdmin(source, 'facowner') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local target = args[2]
    local reason = joinReason(args, 3)
    if not target then
        SendChatMessage(source, 'error', 'Kullanım: /facowner [id] [oyuncuId|citizenid|none] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu.')
        return
    end

    if target == 'none' then
        local ok, err = Fac.SetOwner(source, def.id, nil, nil, reason, 'admin')
        SendChatMessage(source, ok and 'success' or 'error',
            ok and ('Sahiplik kaldırıldı: %s'):format(def.label) or err)
        return
    end

    local charId, isOnline, targetSource = ResolveCharacterTarget(target)
    if not charId then
        SendChatMessage(source, 'error', 'Hedef karakter bulunamadı (oyuncu ID veya citizenid).')
        return
    end
    local targetName = isOnline and GetCharacterName(targetSource) or GetOfflineCharacterName(charId)

    -- Kural ihlalleri admin yolunda yalnız UYARIR (C4 bypass politikası).
    local memberships = FacMembers.GetFactionsOf(charId)
    if #memberships >= Config.Membership.MaxFactionsPerCharacter then
        SendChatMessage(source, 'warning',
            ('Uyarı: hedef zaten %d örgüte üye (limit %d) — owner ataması yine de yapılıyor.'):format(#memberships, Config.Membership.MaxFactionsPerCharacter))
    end

    local ok, err = Fac.SetOwner(source, def.id, charId, targetName, reason, 'admin')
    if ok and isOnline then
        SendChatMessage(targetSource, 'success', ('"%s" örgütünün sahibi oldun.'):format(def.label))
    end
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Sahip: %s → %s'):format(def.label, targetName) or err)
end, false)

RegisterCommand('facmaxmembers', function(source, args)
    if not requireAdmin(source, 'facmaxmembers') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local val = args[2]
    if not val then
        SendChatMessage(source, 'error', 'Kullanım: /facmaxmembers [id] [sayı|none]')
        return
    end
    local ok, err = Fac.SetMaxMembers(source, def.id, val ~= 'none' and val or nil, nil)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Üye limiti: %s'):format(val == 'none' and 'sınırsız' or val) or err)
end, false)

-- ── Noktalar / blip ───────────────────────────────────────────────────────────

RegisterCommand('facpoint', function(source, args)
    if not requireAdmin(source, 'facpoint') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local pointType = args[2]
    if not pointType or not FacPoints.IsValidType(pointType) then
        SendChatMessage(source, 'error', 'Kullanım: /facpoint [id] [hq|management|garage|stash|locker|armory|meeting|custom] (sil)')
        return
    end

    if args[3] == 'sil' then
        local ok, err = FacPoints.Clear(def.id, pointType)
        SendChatMessage(source, ok and 'success' or 'error',
            ok and ('%s noktası silindi.'):format(pointType) or err)
        return
    end

    local ped = GetPlayerPed(source)
    local ok, err = FacPoints.Set(def.id, pointType, GetEntityCoords(ped), GetEntityHeading(ped), nil)
    if ok then
        FacLog({
            logType = 'admin', factionId = def.id, action = 'point_set',
            actorSource = source, newValue = { pointType = pointType },
        })
        SendChatMessage(source, 'success', ('%s noktası bulunduğun konuma tanımlandı.'):format(pointType))
    else
        SendChatMessage(source, 'error', err)
    end
end, false)

RegisterCommand('facblip', function(source, args)
    if not requireAdmin(source, 'facblip') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local a2 = args[2]
    if a2 == 'on' or a2 == 'off' then
        local ok, err = Fac.SetBlipEnabled(source, def.id, a2 == 'on', 'admin')
        SendChatMessage(source, ok and 'success' or 'error',
            ok and ('Blip %s.'):format(a2 == 'on' and 'açıldı' or 'kapatıldı') or err)
        return
    end
    if args[2] and args[3] and args[4] then
        local ok, err = Fac.SetBlipData(source, def.id, args[2], args[3], args[4], nil)
        SendChatMessage(source, ok and 'success' or 'error', ok and 'Blip güncellendi.' or err)
        return
    end
    SendChatMessage(source, 'error', 'Kullanım: /facblip [id] [on|off] VEYA /facblip [id] [sprite] [renk] [scale]')
end, false)

-- ── Rank yönetimi ─────────────────────────────────────────────────────────────

RegisterCommand('facrankadd', function(source, args)
    if not requireAdmin(source, 'facrankadd') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local grade = args[2]
    local label = joinReason(args, 3)
    if not grade or not label then
        SendChatMessage(source, 'error', 'Kullanım: /facrankadd [id] [grade 1-998] [rank ismi]')
        return
    end
    local ok, err = FacRanks.Add(source, def.id, grade, label, nil)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Rank eklendi: %s (grade %s). Yetki ver: /facrankperm %d %s [perm] on'):format(label, grade, def.id, grade) or err)
end, false)

RegisterCommand('facrankdel', function(source, args)
    if not requireAdmin(source, 'facrankdel') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local grade = tonumber(args[2])
    local reason = joinReason(args, 3)
    if not grade then
        SendChatMessage(source, 'error', 'Kullanım: /facrankdel [id] [grade] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu.')
        return
    end
    local ok, err = FacRanks.Delete(source, def.id, grade, reason)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'Rank silindi.' or err)
end, false)

RegisterCommand('facrankperm', function(source, args)
    if not requireAdmin(source, 'facrankperm') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local grade, perm, mode = tonumber(args[2]), args[3], args[4]
    if not grade or not perm or (mode ~= 'on' and mode ~= 'off') then
        SendChatMessage(source, 'error', 'Kullanım: /facrankperm [id] [grade] [perm] [on|off]. Katalog: ' .. table.concat(Config.PermissionCatalog, ', '))
        return
    end
    local ok, err = FacRanks.SetPermission(source, def.id, grade, perm, mode == 'on')
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('%s → %s (%s)'):format(perm, mode, grade) or err)
end, false)

RegisterCommand('facrankflag', function(source, args)
    if not requireAdmin(source, 'facrankflag') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local grade, flag, mode = tonumber(args[2]), args[3], args[4]
    if not grade or (flag ~= 'leader' and flag ~= 'management') or (mode ~= 'on' and mode ~= 'off') then
        SendChatMessage(source, 'error', 'Kullanım: /facrankflag [id] [grade] [leader|management] [on|off]')
        return
    end
    local ok, err = FacRanks.SetFlag(source, def.id, grade, flag, mode == 'on')
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('%s bayrağı → %s (grade %d)'):format(flag, mode, grade) or err)
end, false)

RegisterCommand('facranklabel', function(source, args)
    if not requireAdmin(source, 'facranklabel') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local grade = tonumber(args[2])
    local newLabel = joinReason(args, 3)
    if not grade or not newLabel then
        SendChatMessage(source, 'error', 'Kullanım: /facranklabel [id] [grade] [yeni isim]')
        return
    end
    local ok, err = FacRanks.SetLabel(adminActor(source), def.id, grade, newLabel)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Rütbe adı: %s (grade %d)'):format(newLabel, grade) or err)
end, false)

-- YIKICI: mevcut TÜM ranklar silinir, R1-R20 şablonu kurulur, aktif üyeler
-- (varsa) en düşük ranka (R1) düşer — kullanıcı kararı: eski 6-kademeli
-- şablonu yeni düz 20-kademeli şablona sıfırlama aracı.
RegisterCommand('facrankreset', function(source, args)
    if not requireAdmin(source, 'facrankreset') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local reason = joinReason(args, 2)
    if not reason then
        SendChatMessage(source, 'error',
            'Sebep zorunlu. Kullanım: /facrankreset [id] [sebep] — DİKKAT: mevcut TÜM ranklar silinir, R1-R20 şablonu kurulur, aktif üyeler R1\'e düşer.')
        return
    end
    local ok, err = FacRanks.ResetToDefaults(source, def.id, reason)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and 'Rütbeler R1-R20 şablonuna sıfırlandı. Üyeler varsa R1\'e taşındı — /facmemberrank ile yeniden dağıt.' or err)
end, false)

-- ── Üye yönetimi (admin) ──────────────────────────────────────────────────────

RegisterCommand('facmemberadd', function(source, args)
    if not requireAdmin(source, 'facmemberadd') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local target = args[2]
    if not target then
        SendChatMessage(source, 'error', 'Kullanım: /facmemberadd [id] [oyuncuId|citizenid] (grade)')
        return
    end
    local charId, isOnline, targetSource = ResolveCharacterTarget(target)
    if not charId then
        SendChatMessage(source, 'error', 'Hedef karakter bulunamadı.')
        return
    end
    local targetName = isOnline and GetCharacterName(targetSource) or GetOfflineCharacterName(charId)

    local rankRow = nil
    if args[3] then
        rankRow = FacRanks.GetByGrade(def.id, tonumber(args[3]))
        if not rankRow then
            SendChatMessage(source, 'error', 'Bu grade tanımlı değil. Ranklar: /facranks ' .. def.id)
            return
        end
    end

    local ok, err, warnings = FacMembers.Add(def.id, charId, targetName, rankRow, adminActor(source))
    sendWarnings(source, warnings)
    if ok and isOnline then
        SendChatMessage(targetSource, 'success', ('"%s" örgütüne eklendin.'):format(def.label))
    end
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('%s eklendi.'):format(targetName) or err)
end, false)

RegisterCommand('facmemberdel', function(source, args)
    if not requireAdmin(source, 'facmemberdel') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local targetCharId = args[2]
    local reason = joinReason(args, 3)
    if not targetCharId then
        SendChatMessage(source, 'error', 'Kullanım: /facmemberdel [id] [citizenid] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu.')
        return
    end
    local ok, err = FacMembers.Remove(def.id, targetCharId, adminActor(source), reason)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'Üye çıkarıldı.' or err)
end, false)

RegisterCommand('facmemberrank', function(source, args)
    if not requireAdmin(source, 'facmemberrank') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local targetCharId = args[2]
    local grade = tonumber(args[3])
    if not targetCharId or not grade then
        SendChatMessage(source, 'error', 'Kullanım: /facmemberrank [id] [citizenid] [grade]')
        return
    end
    local rankRow = FacRanks.GetByGrade(def.id, grade)
    if not rankRow then
        SendChatMessage(source, 'error', 'Bu grade tanımlı değil. Ranklar: /facranks ' .. def.id)
        return
    end
    local ok, err = FacMembers.SetRank(def.id, targetCharId, rankRow, adminActor(source))
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Rank: %s (grade %d)'):format(rankRow.label, grade) or err)
end, false)

-- ── Bilgi / liste / loglar ────────────────────────────────────────────────────

RegisterCommand('facinfo', function(source, args)
    if not requireAdmin(source, 'facinfo') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local typeDef = Fac.TypeDef(def.factionType)
    SendChatMessage(source, 'info', ('#%d %s [%s] — %s'):format(def.id, def.label, def.name, typeDef.label))
    SendChatMessage(source, 'info', ('Durum: %s | Görünürlük: %s | %s | %s | Whitelist: %s'):format(
        def.status, def.visibility,
        def.isLegal and 'Yasal' or 'İLLEGAL',
        def.isOfficial and 'RESMİ' or 'Sivil',
        def.whitelisted and 'açık' or 'kapalı'))
    SendChatMessage(source, 'info', ('Sahip: %s | Üye: %d%s | Blip: %s'):format(
        def.ownerName or 'Sahipsiz',
        FacMembers.CountActive(def.id),
        def.maxMembers and ('/' .. def.maxMembers) or '',
        def.blipEnabled and 'açık' or 'kapalı'))
    local pts = {}
    for pType in pairs(def.points) do pts[#pts + 1] = pType end
    table.sort(pts)
    SendChatMessage(source, 'info', 'Noktalar: ' .. (#pts > 0 and table.concat(pts, ', ') or 'yok'))
end, false)

RegisterCommand('faclist', function(source)
    if not requireAdmin(source, 'faclist') then return end
    local count = 0
    for _, def in pairs(Fac.cache) do
        count = count + 1
        SendChatMessage(source, 'info', ('#%d %s [%s] %s/%s — %s'):format(
            def.id, def.label, def.name, def.status, def.visibility,
            def.ownerName or 'Sahipsiz'))
    end
    if count == 0 then
        SendChatMessage(source, 'info', 'Kayıtlı örgüt yok. /faccreate ile başla.')
    end
end, false)

RegisterCommand('facmembers', function(source, args)
    if not requireAdmin(source, 'facmembers') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local list = FacMembers.GetAll(def.id)
    SendChatMessage(source, 'info', ('%s — sahip: %s | %d üye'):format(
        def.label, def.ownerName or 'Sahipsiz', #list))
    for _, m in ipairs(list) do
        SendChatMessage(source, 'info', ('  %s (%s) — %s [grade %s]'):format(
            m.character_name or '?', m.character_id,
            m.rank_label or 'Tanımsız Rank', tostring(m.grade_level or '?')))
    end
end, false)

RegisterCommand('facranks', function(source, args)
    if not requireAdmin(source, 'facranks') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    SendChatMessage(source, 'info', ('%s rankları:'):format(def.label))
    for _, r in ipairs(FacRanks.GetAll(def.id)) do
        local flags = {}
        if DbBool(r.is_leader) then flags[#flags + 1] = 'LİDER' end
        if DbBool(r.is_management) then flags[#flags + 1] = 'YÖNETİM' end
        SendChatMessage(source, 'info', ('  [%d] %s%s'):format(
            r.grade_level, r.label, #flags > 0 and (' — ' .. table.concat(flags, ', ')) or ''))
    end
end, false)

RegisterCommand('faclogs', function(source, args)
    if not requireAdmin(source, 'faclogs') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local limit = math.min(tonumber(args[2]) or 10, 25)
    local rows = MySQL.query.await(
        'SELECT log_type, action, actor_name, target_name, reason, created_at FROM faction_logs WHERE faction_id = ? ORDER BY id DESC LIMIT ?',
        { def.id, limit }) or {}
    SendChatMessage(source, 'info', ('%s — son %d kayıt:'):format(def.label, #rows))
    for _, r in ipairs(rows) do
        SendChatMessage(source, 'info', ('  [%s] %s — %s%s%s'):format(
            r.log_type, r.action, r.actor_name or '?',
            r.target_name and (' → ' .. r.target_name) or '',
            r.reason and (' | ' .. r.reason) or ''))
    end
end, false)

-- ── Oyuncu komutları ──────────────────────────────────────────────────────────

-- /finvite [oyuncuId]: karakterin invite_member yetkili olduğu (tek) örgütten
-- davet gönderir. Birden çok yetkili örgüt varsa id belirtmesi istenir:
-- /finvite [oyuncuId] [örgütId].
RegisterCommand('finvite', function(source, args)
    local charId = GetCharacterId(source)
    if not charId then return end
    local targetId = tonumber(args[1])
    if not targetId then
        SendChatMessage(source, 'error', 'Kullanım: /finvite [oyuncuId] (örgütId)')
        return
    end

    -- Yetkili olunan örgütler: üyelikler + sahiplikler.
    local candidates = {}
    for _, m in ipairs(FacMembers.GetFactionsOf(charId)) do
        if FacRanks.HasPermission(charId, m.faction_id, 'invite_member') then
            candidates[#candidates + 1] = m.faction_id
        end
    end
    for id, def in pairs(Fac.cache) do
        if def.ownerCharId == charId then
            local dup = false
            for _, c in ipairs(candidates) do if c == id then dup = true break end end
            if not dup then candidates[#candidates + 1] = id end
        end
    end

    local factionId = tonumber(args[2])
    if factionId then
        local allowed = false
        for _, c in ipairs(candidates) do if c == factionId then allowed = true break end end
        if not allowed then
            FacLogSuspicious(source, 'unauthorized_invite_attempt', factionId, { charId = charId })
            SendChatMessage(source, 'error', 'Bu örgütten davet gönderme yetkin yok.')
            return
        end
    elseif #candidates == 1 then
        factionId = candidates[1]
    elseif #candidates == 0 then
        SendChatMessage(source, 'error', 'Davet gönderme yetkin olan bir örgüt üyeliğin yok.')
        return
    else
        SendChatMessage(source, 'error', 'Birden çok örgütte yetkin var — belirt: /finvite [oyuncuId] [örgütId]')
        return
    end

    local resolved = FacRanks.ResolveFor(charId, factionId)
    local ok, err = FacInvites.Send(factionId, targetId, {
        charId = charId, name = GetCharacterName(source), source = source,
        grade = resolved and resolved.grade or nil,
    })
    if not ok then SendChatMessage(source, 'error', err) end
end, false)

RegisterCommand('fkabul', function(source)
    FacInvites.Accept(source)
end, false)

RegisterCommand('fret', function(source)
    FacInvites.Decline(source)
end, false)

-- ── /faction: panelin YALNIZ açılış yolu (konum-bağımsız) ────────────────────
-- Cooldown'a takılan istek SESSİZCE yutulur (spam komut engeli, log yok) —
-- gerçek işin geri kalanı (aday hesaplama, 0/1/2+ dallanması, başarılı açılış
-- logunun 300sn'lik ayrı cooldown'u) FacOpenOrSelect/TryOpenDashboard'da yaşar.
local factionCommandCooldowns = {}  -- [source] = GetGameTimer()

RegisterCommand('faction', function(source)
    if source == 0 then return end
    local now = GetGameTimer()
    local last = factionCommandCooldowns[source]
    if last and (now - last) < (Config.Command.FactionCooldownSeconds * 1000) then
        return
    end
    factionCommandCooldowns[source] = now

    local charId = GetCharacterId(source)
    if not charId then return end
    FacOpenOrSelect(source, charId)
end, false)

AddEventHandler('playerDropped', function()
    factionCommandCooldowns[source] = nil
end)

-- ── Faz 2 admin komutları ─────────────────────────────────────────────────────

RegisterCommand('facrankgrade', function(source, args)
    if not requireAdmin(source, 'facrankgrade') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local oldGrade, newGrade = tonumber(args[2]), tonumber(args[3])
    local reason = joinReason(args, 4)
    if not oldGrade or not newGrade then
        SendChatMessage(source, 'error', 'Kullanım: /facrankgrade [id] [eskiGrade] [yeniGrade] (sebep)')
        return
    end
    local ok, err = FacRanks.ChangeGrade(source, def.id, oldGrade, newGrade, reason)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Grade değişti: %d → %d'):format(oldGrade, newGrade) or err)
end, false)

RegisterCommand('factreasuryadjust', function(source, args)
    if not requireAdmin(source, 'factreasuryadjust') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local newBalance = args[2]
    local reason = joinReason(args, 3)
    if not newBalance then
        SendChatMessage(source, 'error', 'Kullanım: /factreasuryadjust [id] [yeniBakiye] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu.')
        return
    end
    local ok, err = FacTreasury.AdminAdjust(def.id, newBalance, reason, source)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Kasa bakiyesi: %s'):format(tostring(newBalance)) or err)
end, false)

RegisterCommand('facterritoryadd', function(source, args)
    if not requireAdmin(source, 'facterritoryadd') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local zoneType = args[2]
    local label = joinReason(args, 3)
    if not zoneType or not label then
        SendChatMessage(source, 'error', 'Kullanım: /facterritoryadd [id] [tip] [label] (bulunduğun konum). Tipler: safehouse_area, street_area, neighborhood, business_front, meeting_area, hidden_zone, custom')
        return
    end
    local coords = GetEntityCoords(GetPlayerPed(source))
    local ok, err, territoryId = FacTerritory.Add(adminActor(source), def.id, zoneType, label, coords)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Bölge eklendi: %s (ID: %d, varsayılan görünürlük: hidden)'):format(label, territoryId) or err)
end, false)

RegisterCommand('facterritorydel', function(source, args)
    if not requireAdmin(source, 'facterritorydel') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local territoryId = tonumber(args[2])
    local reason = joinReason(args, 3)
    if not territoryId then
        SendChatMessage(source, 'error', 'Kullanım: /facterritorydel [id] [territoryId] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu.')
        return
    end
    local ok, err = FacTerritory.Delete(adminActor(source), def.id, territoryId, reason)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'Bölge silindi.' or err)
end, false)

RegisterCommand('facterritoryvis', function(source, args)
    if not requireAdmin(source, 'facterritoryvis') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local territoryId = tonumber(args[2])
    local visibility = args[3]
    if not territoryId or (visibility ~= 'public' and visibility ~= 'hidden') then
        SendChatMessage(source, 'error', 'Kullanım: /facterritoryvis [id] [territoryId] [public|hidden]')
        return
    end
    local ok, err = FacTerritory.SetVisibility(adminActor(source), def.id, territoryId, visibility)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Görünürlük: %s'):format(visibility) or err)
end, false)

RegisterCommand('facterritoryincome', function(source, args)
    if not requireAdmin(source, 'facterritoryadd') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local territoryId = tonumber(args[2])
    local income = tonumber(args[3])
    if not territoryId or not income then
        SendChatMessage(source, 'error', 'Kullanım: /facterritoryincome [id] [territoryId] [tutar] (yalnız gösterge, otomatik para hareketi yok)')
        return
    end
    local ok, err = FacTerritory.SetIncome(adminActor(source), def.id, territoryId, income)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Haraç göstergesi: $%d'):format(income) or err)
end, false)

-- ── Faz 3: Bölge talep onayı (YALNIZ admin — kullanıcı kararı) ───────────────
-- Talepler in-memory yaşar (davet deseniyle aynı ruh) — /facterritoryrequests
-- ile listelenir, /facterritoryapprove veya /facterritorydeny ile kapatılır.

RegisterCommand('facterritoryrequests', function(source, args)
    if not requireAdmin(source, 'facterritoryadd') then return end
    local factionId = nil
    if args[1] then
        local def = Fac.Resolve(args[1])
        if not def then
            SendChatMessage(source, 'error', 'Örgüt bulunamadı (id veya iç ad). Kullanım: /facterritoryrequests (id)')
            return
        end
        factionId = def.id
    end
    local list = FacTerritory.ListPending(factionId)
    if #list == 0 then
        SendChatMessage(source, 'info', 'Bekleyen bölge talebi yok.')
        return
    end
    local now = os.time()
    for _, p in ipairs(list) do
        local ageMin = math.floor((now - p.requestedAt) / 60)
        SendChatMessage(source, 'info', ('#%d %s örgütü — "%s" (%s), haraç göstergesi: $%d, talep eden: %s, %d dk önce')
            :format(p.id, p.factionLabel, p.streetName, p.zoneType, p.incomeDisplay, p.requesterName, ageMin))
    end
    SendChatMessage(source, 'info', 'Onay: /facterritoryapprove [id] (özel isim) | Red: /facterritorydeny [id] [sebep]')
end, false)

RegisterCommand('facterritoryapprove', function(source, args)
    if not requireAdmin(source, 'facterritoryadd') then return end
    local reqId = tonumber(args[1])
    if not reqId then
        SendChatMessage(source, 'error', 'Kullanım: /facterritoryapprove [talepId] (özel isim — boş bırakılırsa cadde ismi kullanılır)')
        return
    end
    local labelOverride = joinReason(args, 2)
    local ok, err, territoryId = FacTerritory.Approve(reqId, source, labelOverride)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Bölge talebi onaylandı, bölge oluşturuldu (ID: %d).'):format(territoryId) or err)
end, false)

RegisterCommand('facterritorydeny', function(source, args)
    if not requireAdmin(source, 'facterritoryadd') then return end
    local reqId = tonumber(args[1])
    local reason = joinReason(args, 2)
    if not reqId then
        SendChatMessage(source, 'error', 'Kullanım: /facterritorydeny [talepId] [sebep]')
        return
    end
    local ok, err = FacTerritory.Deny(reqId, source, reason)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'Bölge talebi reddedildi.' or err)
end, false)

RegisterCommand('facstage', function(source, args)
    if not requireAdmin(source, 'facstage') then return end
    local def = requireFaction(source, args[1]); if not def then return end
    local stageId = args[2]
    local reason = joinReason(args, 3)
    if not stageId or not Fac.IsValidStage(stageId) then
        local ids = {}
        for _, s in ipairs(Config.Stages) do ids[#ids + 1] = s.id end
        SendChatMessage(source, 'error', 'Kullanım: /facstage [id] [aşama] (sebep). Geçerliler: ' .. table.concat(ids, ', '))
        return
    end
    local ok, err = Fac.SetStage(source, def.id, stageId, reason, 'admin')
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('Aşama: %s'):format(Fac.StageDef(stageId).label) or err)
end, false)
