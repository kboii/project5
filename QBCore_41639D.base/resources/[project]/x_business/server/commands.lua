-- x_business - Admin komutları (biz* prefix'i — atm*/branch* stiliyle aynı)
-- Kritik işlemlerde (* işaretli) sebep ZORUNLUdur; boş sebep = red.

local function requireAdmin(source, permission)
    if source == 0 then return false end
    if not HasAdminPermission(source, permission) then
        SendChatMessage(source, 'error', 'Bu komutu kullanma yetkin yok.')
        return false
    end
    return true
end

-- args[fromIndex..] birleştirilir; boşsa nil döner (çağıran reddeder).
local function joinReason(args, fromIndex)
    if #args < fromIndex then return nil end
    local reason = table.concat(args, ' ', fromIndex):match('^%s*(.-)%s*$')
    if reason == '' then return nil end
    return reason
end

local function requireBusiness(source, idArg)
    local businessId = tonumber(idArg)
    local def = businessId and Biz.Get(businessId)
    if not def then
        SendChatMessage(source, 'error', 'İşletme bulunamadı. Liste için: /bizlist')
        return nil
    end
    return def
end

-- Admin aktörü (employees.lua mutasyonları için) — rank 999: her rolü yönetir.
local function adminActor(source)
    return {
        charId = GetCharacterId(source), name = GetCharacterName(source),
        source = source, rank = 999, isAdmin = true,
    }
end

-- ── Oluşturma / silme / durum ─────────────────────────────────────────────────

RegisterCommand('bizcreate', function(source, args)
    if not requireAdmin(source, 'bizcreate') then return end
    local typeName = args[1]
    local name = joinReason(args, 2)
    if not typeName or not name then
        SendChatMessage(source, 'error', 'Kullanım: /bizcreate [tip] [isim]')
        local types = {}
        for t in pairs(Config.Types) do types[#types + 1] = t end
        table.sort(types)
        SendChatMessage(source, 'info', 'Tipler: ' .. table.concat(types, ', '))
        return
    end
    if not Biz.IsValidType(typeName) then
        SendChatMessage(source, 'warning', ('Tanınmayan tip "%s" — "custom" olarak kaydedildi.'):format(typeName))
        typeName = 'custom'
    end
    local businessId, err = Biz.Create(source, typeName, name)
    if not businessId then
        SendChatMessage(source, 'error', err)
        return
    end
    SendChatMessage(source, 'success',
        ('"%s" oluşturuldu. ID: %d — entrance+management noktaları bulunduğun konuma kaydedildi (/bizpoint ile değiştirilebilir).'):format(name, businessId))
end, false)

RegisterCommand('bizdelete', function(source, args)
    if not requireAdmin(source, 'bizdelete') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    local reason = joinReason(args, 2)
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /bizdelete [id] [sebep]')
        return
    end
    local ok, err = Biz.SoftDelete(source, def.id, reason)
    SendChatMessage(source, ok and 'success' or 'error', ok and ('İşletme silindi: %s'):format(def.name) or err)
end, false)

RegisterCommand('bizstatus', function(source, args)
    if not requireAdmin(source, 'bizstatus') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    local status = args[2]
    local reason = joinReason(args, 3)
    if not status or not Biz.IsValidStatus(status) then
        SendChatMessage(source, 'error', 'Kullanım: /bizstatus [id] [active|inactive|suspended] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /bizstatus [id] [durum] [sebep]')
        return
    end
    local ok, err = Biz.SetStatus(source, def.id, status, reason, 'admin')
    SendChatMessage(source, ok and 'success' or 'error', ok and ('Durum güncellendi: %s → %s'):format(def.name, status) or err)
end, false)

-- ── Owner ─────────────────────────────────────────────────────────────────────

RegisterCommand('bizowner', function(source, args)
    if not requireAdmin(source, 'bizowner') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    local target = args[2]
    local reason = joinReason(args, 3)
    if not target then
        SendChatMessage(source, 'error', 'Kullanım: /bizowner [id] [oyuncuId|citizenid|none] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /bizowner [id] [hedef] [sebep]')
        return
    end

    if target == 'none' then
        local ok, err = Biz.SetOwner(source, def.id, nil, nil, reason, 'admin')
        SendChatMessage(source, ok and 'success' or 'error', ok and ('%s artık sahipsiz.'):format(def.name) or err)
        return
    end

    local charId, isOnline, targetSource = ResolveCharacterTarget(target)
    if not charId then
        SendChatMessage(source, 'error', 'Hedef bulunamadı: ' .. tostring(target))
        return
    end
    local targetName = isOnline and GetCharacterName(targetSource) or GetOfflineCharacterName(charId)

    local ok, err = Biz.SetOwner(source, def.id, charId, targetName, reason, 'admin')
    if ok then
        SendChatMessage(source, 'success', ('%s işletmesinin sahibi artık %s (%s).'):format(def.name, targetName, charId))
        if isOnline and targetSource then
            SendChatMessage(targetSource, 'success', ('"%s" işletmesinin sahibi oldun.'):format(def.name))
        end
    else
        SendChatMessage(source, 'error', err)
    end
end, false)

-- ── Bilgi alanları ────────────────────────────────────────────────────────────

RegisterCommand('bizname', function(source, args)
    if not requireAdmin(source, 'bizname') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    local newName = joinReason(args, 2)
    if not newName then
        SendChatMessage(source, 'error', 'Kullanım: /bizname [id] [yeni isim]')
        return
    end
    local ok, err = Biz.SetName(source, def.id, newName, nil)
    SendChatMessage(source, ok and 'success' or 'error', ok and ('İsim güncellendi: %s'):format(newName) or err)
end, false)

RegisterCommand('biztype', function(source, args)
    if not requireAdmin(source, 'biztype') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    local typeName = args[2]
    if not typeName then
        SendChatMessage(source, 'error', 'Kullanım: /biztype [id] [tip]')
        return
    end
    local ok, err = Biz.SetType(source, def.id, typeName, nil)
    SendChatMessage(source, ok and 'success' or 'error', ok and ('Tip güncellendi: %s'):format(typeName) or err)
end, false)

RegisterCommand('bizlimit', function(source, args)
    if not requireAdmin(source, 'bizlimit') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    local ok, err = Biz.SetEmployeeLimit(source, def.id, args[2], nil)
    SendChatMessage(source, ok and 'success' or 'error', ok and ('Çalışan limiti: %s'):format(args[2]) or (err or 'Kullanım: /bizlimit [id] [sayı]'))
end, false)

-- ── Noktalar / interior ───────────────────────────────────────────────────────

RegisterCommand('bizpoint', function(source, args)
    if not requireAdmin(source, 'bizpoint') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    local pointType = args[2]
    if not pointType or not BizPoints.IsValidType(pointType) then
        SendChatMessage(source, 'error', 'Kullanım: /bizpoint [id] [entrance|exit|management|storage|service_counter|locker] (sil)')
        return
    end

    if args[3] == 'sil' then
        local ok, err = BizPoints.Clear(def.id, pointType)
        if ok then
            BizLog({ logType = 'admin', businessId = def.id, action = 'point_cleared',
                actorSource = source, oldValue = pointType })
        end
        SendChatMessage(source, ok and 'success' or 'error', ok and ('%s noktası silindi.'):format(pointType) or err)
        return
    end

    local ped = GetPlayerPed(source)
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    local ok, err = BizPoints.Set(def.id, pointType, coords, heading)
    if ok then
        BizLog({ logType = 'admin', businessId = def.id, action = 'point_set',
            actorSource = source,
            newValue = { point = pointType, x = coords.x, y = coords.y, z = coords.z } })
    end
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('%s noktası bulunduğun konuma kaydedildi.'):format(pointType) or err)
end, false)

-- [interiorId?] serbest bir etikettir (gerçek MLO id'si vb. için) AMA
-- Config.InteriorShells'teki bir anahtarla eşleşirse (örn. "market") o shell
-- HER oyuncunun girişinde otomatik yerel olarak spawn edilir (bkz. points.lua
-- doTeleport + client/zones.lua teleport handler). Kullanılabilir isimler
-- için: /interiors (x_position'daki önizleme aracıyla aynı liste).
RegisterCommand('bizinterior', function(source, args)
    if not requireAdmin(source, 'bizinterior') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    local interiorType = args[2]
    local interiorId = args[3]
    if not interiorType then
        SendChatMessage(source, 'error', 'Kullanım: /bizinterior [id] [none|mlo|teleport] [interiorId?]')
        return
    end
    local ok, err = Biz.SetInterior(source, def.id, interiorType, interiorId, nil)
    if ok and interiorType == 'teleport' and (not def.points.exit) then
        SendChatMessage(source, 'warning', 'Not: teleport girişinin çalışması için /bizpoint ile exit (iç mekân) noktası da tanımlanmalı.')
    end
    if ok and interiorId and Config.InteriorShells[interiorId] then
        SendChatMessage(source, 'info', ('"%s" shell\'i eşlendi — her oyuncu girişte otomatik bu iç mekana ışınlanacak.'):format(Config.InteriorShells[interiorId].label))
    end
    SendChatMessage(source, ok and 'success' or 'error', ok and ('Interior güncellendi: %s'):format(interiorType) or err)
end, false)

-- ── Blip / görünürlük ─────────────────────────────────────────────────────────

RegisterCommand('bizblip', function(source, args)
    if not requireAdmin(source, 'bizblip') then return end
    local def = requireBusiness(source, args[1]); if not def then return end

    if args[2] == 'on' or args[2] == 'off' then
        local ok, err = Biz.SetBlipEnabled(source, def.id, args[2] == 'on', 'admin')
        SendChatMessage(source, ok and 'success' or 'error', ok and ('Blip %s.'):format(args[2] == 'on' and 'açıldı' or 'kapatıldı') or err)
        return
    end

    if not args[2] then
        SendChatMessage(source, 'error', 'Kullanım: /bizblip [id] [on|off] VEYA /bizblip [id] [sprite] [renk] [scale]')
        return
    end
    local ok, err = Biz.SetBlipData(source, def.id, args[2], args[3], args[4] or 0.8, nil)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'Blip verisi güncellendi.' or err)
end, false)

RegisterCommand('bizpublic', function(source, args)
    if not requireAdmin(source, 'bizpublic') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    if args[2] ~= 'on' and args[2] ~= 'off' then
        SendChatMessage(source, 'error', 'Kullanım: /bizpublic [id] [on|off]')
        return
    end
    local ok, err = Biz.SetPublicVisible(source, def.id, args[2] == 'on', 'admin')
    SendChatMessage(source, ok and 'success' or 'error', ok and ('Harita görünürlüğü %s.'):format(args[2] == 'on' and 'açıldı' or 'kapatıldı') or err)
end, false)

-- ── Çalışanlar ────────────────────────────────────────────────────────────────

RegisterCommand('bizemployee', function(source, args)
    if not requireAdmin(source, 'bizemployee') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    local employees = BizEmployees.GetAll(def.id)
    SendChatMessage(source, 'info', ('%s — sahip: %s | %d çalışan:'):format(def.name, def.ownerName or 'yok', #employees))
    for _, e in ipairs(employees) do
        SendChatMessage(source, 'info', ('  %s (%s) — %s'):format(e.character_name or '?', e.character_id, e.role))
    end
end, false)

RegisterCommand('bizfire', function(source, args)
    if not requireAdmin(source, 'bizfire') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    local targetCharId = args[2]
    local reason = joinReason(args, 3)
    if not targetCharId then
        SendChatMessage(source, 'error', 'Kullanım: /bizfire [id] [citizenid] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /bizfire [id] [citizenid] [sebep]')
        return
    end
    local ok, err = BizEmployees.Fire(def.id, targetCharId, adminActor(source), reason)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'Çalışan çıkarıldı.' or err)
end, false)

-- ── Bilgi / liste ─────────────────────────────────────────────────────────────

RegisterCommand('bizinfo', function(source, args)
    if not requireAdmin(source, 'bizinfo') then return end
    local def = requireBusiness(source, args[1]); if not def then return end
    local typeDef = Biz.TypeDef(def.type)
    SendChatMessage(source, 'info', ('#%d "%s" | tip: %s (%s) | durum: %s'):format(
        def.id, def.name, def.type, typeDef.label, def.status))
    SendChatMessage(source, 'info', ('sahip: %s (%s) | çalışan limiti: %s | public: %s | blip: %s'):format(
        def.ownerName or 'yok', def.ownerCharId or '-', tostring(def.employeeLimit or Config.DefaultEmployeeLimit),
        def.publicVisible and 'açık' or 'kapalı', def.blipEnabled and 'açık' or 'kapalı'))
    SendChatMessage(source, 'info', ('interior: %s%s'):format(def.interiorType,
        def.interiorId and (' (' .. def.interiorId .. ')') or ''))
    for pType, p in pairs(def.points) do
        SendChatMessage(source, 'info', ('  nokta %s: %.1f, %.1f, %.1f'):format(pType, p.x, p.y, p.z))
    end
end, false)

RegisterCommand('bizlist', function(source)
    if not requireAdmin(source, 'bizlist') then return end
    local count = 0
    for id, def in pairs(Biz.cache) do
        count = count + 1
        SendChatMessage(source, 'info', ('#%d "%s" [%s] %s — sahip: %s'):format(
            id, def.name, def.type, def.status, def.ownerName or 'yok'))
    end
    if count == 0 then
        SendChatMessage(source, 'info', 'Kayıtlı işletme yok. Oluşturmak için: /bizcreate')
    end
end, false)
