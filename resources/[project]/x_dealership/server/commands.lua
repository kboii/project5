-- x_dealership - Admin komutları (dlr* prefix'i — atm*/branch*/biz* stili)
-- Kritik işlemlerde (* işaretli) sebep ZORUNLUdur; boş sebep = red.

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

local function requireDealership(source, idArg)
    local dealershipId = tonumber(idArg)
    local def = dealershipId and Dlr.Get(dealershipId)
    if not def then
        SendChatMessage(source, 'error', 'Galeri bulunamadı. Liste için: /dlrlist')
        return nil
    end
    return def
end

-- ── Galeri CRUD ───────────────────────────────────────────────────────────────

RegisterCommand('dlrcreate', function(source, args)
    if not requireAdmin(source, 'dlrcreate') then return end
    local typeName = args[1]
    local name = joinReason(args, 2)
    if not typeName or not name then
        SendChatMessage(source, 'error', 'Kullanım: /dlrcreate [tip] [isim]')
        local types = {}
        for t in pairs(Config.Types) do types[#types + 1] = t end
        table.sort(types)
        SendChatMessage(source, 'info', 'Tipler: ' .. table.concat(types, ', '))
        return
    end
    if not Dlr.IsValidType(typeName) then
        SendChatMessage(source, 'warning', ('Tanınmayan tip "%s" — "custom" olarak kaydedildi.'):format(typeName))
        typeName = 'custom'
    end
    local dealershipId, err = Dlr.Create(source, typeName, name)
    if not dealershipId then
        SendChatMessage(source, 'error', err)
        return
    end
    SendChatMessage(source, 'success',
        ('"%s" oluşturuldu. ID: %d — interaction noktası buraya kaydedildi.'):format(name, dealershipId))
    SendChatMessage(source, 'warning',
        ('Şimdi tanımla: /dlrpoint %d purchase_spawn (teslimat park yeri). Araç sergisi otomatiktir, nokta gerekmez.'):format(dealershipId))
end, false)

RegisterCommand('dlrdelete', function(source, args)
    if not requireAdmin(source, 'dlrdelete') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local reason = joinReason(args, 2)
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /dlrdelete [id] [sebep]')
        return
    end
    local ok, err = Dlr.SoftDelete(source, def.id, reason)
    SendChatMessage(source, ok and 'success' or 'error', ok and ('Galeri silindi: %s'):format(def.name) or err)
end, false)

RegisterCommand('dlrstatus', function(source, args)
    if not requireAdmin(source, 'dlrstatus') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local status = args[2]
    local reason = joinReason(args, 3)
    if status ~= 'active' and status ~= 'inactive' then
        SendChatMessage(source, 'error', 'Kullanım: /dlrstatus [id] [active|inactive] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /dlrstatus [id] [durum] [sebep]')
        return
    end
    local ok, err = Dlr.SetStatus(source, def.id, status, reason, 'admin')
    SendChatMessage(source, ok and 'success' or 'error', ok and ('Durum güncellendi: %s'):format(status) or err)
end, false)

RegisterCommand('dlrname', function(source, args)
    if not requireAdmin(source, 'dlrname') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local newName = joinReason(args, 2)
    if not newName then
        SendChatMessage(source, 'error', 'Kullanım: /dlrname [id] [yeni isim]')
        return
    end
    local ok, err = Dlr.SetName(source, def.id, newName)
    SendChatMessage(source, ok and 'success' or 'error', ok and ('İsim güncellendi: %s'):format(newName) or err)
end, false)

RegisterCommand('dlrtype', function(source, args)
    if not requireAdmin(source, 'dlrtype') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local ok, err = Dlr.SetType(source, def.id, args[2] or '')
    SendChatMessage(source, ok and 'success' or 'error', ok and ('Tip güncellendi: %s'):format(args[2]) or (err or 'Kullanım: /dlrtype [id] [tip]'))
end, false)

RegisterCommand('dlrpoint', function(source, args)
    if not requireAdmin(source, 'dlrpoint') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local pointType = args[2]
    if not pointType or not Dlr.IsValidPointType(pointType) then
        SendChatMessage(source, 'error', 'Kullanım: /dlrpoint [id] [interaction|preview|purchase_spawn] (sil)')
        return
    end

    if args[3] == 'sil' then
        local ok, err = Dlr.ClearPoint(def.id, pointType)
        if ok then
            DlrLog({ logType = 'admin', dealershipId = def.id, action = 'point_cleared',
                actorSource = source, oldValue = pointType })
        end
        SendChatMessage(source, ok and 'success' or 'error', ok and ('%s noktası silindi.'):format(pointType) or err)
        return
    end

    local ped = GetPlayerPed(source)
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    local ok, err = Dlr.SetPoint(def.id, pointType, coords, heading)
    if ok then
        DlrLog({ logType = 'admin', dealershipId = def.id, action = 'point_set',
            actorSource = source,
            newValue = { point = pointType, x = coords.x, y = coords.y, z = coords.z } })
        if pointType == 'purchase_spawn' or pointType == 'preview' then
            SendChatMessage(source, 'info', 'Not: aracın baktığı yön = şu anki bakış yönün (heading kaydedildi).')
        end
    end
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('%s noktası bulunduğun konuma kaydedildi.'):format(pointType) or err)
end, false)

RegisterCommand('dlrblip', function(source, args)
    if not requireAdmin(source, 'dlrblip') then return end
    local def = requireDealership(source, args[1]); if not def then return end

    if args[2] == 'on' or args[2] == 'off' then
        local ok, err = Dlr.SetBlipEnabled(source, def.id, args[2] == 'on', 'admin')
        SendChatMessage(source, ok and 'success' or 'error', ok and ('Blip %s.'):format(args[2] == 'on' and 'açıldı' or 'kapatıldı') or err)
        return
    end
    if not args[2] then
        SendChatMessage(source, 'error', 'Kullanım: /dlrblip [id] [on|off] VEYA /dlrblip [id] [sprite] [renk] [scale]')
        return
    end
    local ok, err = Dlr.SetBlipData(source, def.id, args[2], args[3], args[4] or 0.8)
    SendChatMessage(source, ok and 'success' or 'error', ok and 'Blip verisi güncellendi.' or err)
end, false)

RegisterCommand('dlrpayment', function(source, args)
    if not requireAdmin(source, 'dlrpayment') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local ok, err = Dlr.SetPaymentMethods(source, def.id, args[2] or '')
    SendChatMessage(source, ok and 'success' or 'error', ok and ('Ödeme yöntemi: %s'):format(args[2]) or (err or 'Kullanım: /dlrpayment [id] [cash|bank|both]'))
end, false)

-- Future-ready business bağı (davranış yok, sadece kolon).
RegisterCommand('dlrbusiness', function(source, args)
    if not requireAdmin(source, 'dlrbusiness') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local target = args[2]
    if not target then
        SendChatMessage(source, 'error', 'Kullanım: /dlrbusiness [id] [businessId|none]')
        return
    end
    if target == 'none' then
        local ok, err = Dlr.SetBusinessId(source, def.id, nil)
        SendChatMessage(source, ok and 'success' or 'error', ok and 'İşletme bağı kaldırıldı.' or err)
        return
    end
    local businessId = tonumber(target)
    if not businessId then
        SendChatMessage(source, 'error', 'Geçersiz işletme ID.')
        return
    end
    local okCall, biz = pcall(function() return exports['x_business']:GetBusiness(businessId) end)
    if not okCall or not biz then
        SendChatMessage(source, 'warning', 'İşletme x_business üzerinden doğrulanamadı — bağ yine de kaydediliyor (future-ready).')
    end
    local ok, err = Dlr.SetBusinessId(source, def.id, businessId)
    SendChatMessage(source, ok and 'success' or 'error', ok and ('İşletme #%d bağlandı (davranış ileriki fazda).'):format(businessId) or err)
end, false)

-- ── Katalog ───────────────────────────────────────────────────────────────────

RegisterCommand('dlraddveh', function(source, args)
    if not requireAdmin(source, 'dlraddveh') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local model = args[2]
    if not model then
        SendChatMessage(source, 'error', 'Kullanım: /dlraddveh [id] [model] [fiyat?] — fiyat verilmezse QBCore listesinden alınır.')
        return
    end
    local ok, err, info = Catalog.AddVehicle(source, def.id, { model = model, price = tonumber(args[3]) })
    if ok then
        SendChatMessage(source, 'success', ('%s ($%d) kataloğa eklendi.'):format(info.displayName, info.price))
    else
        SendChatMessage(source, 'error', err)
    end
end, false)

RegisterCommand('dlrimport', function(source, args)
    if not requireAdmin(source, 'dlrimport') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local category = args[2]
    if not category then
        SendChatMessage(source, 'error', 'Kullanım: /dlrimport [id] [kategori] — örn: compacts, sedans, suvs, sports, motorcycles')
        return
    end
    SendChatMessage(source, 'info', 'İçe aktarılıyor, bekle...')
    local added, skipped, err = Catalog.ImportCategory(source, def.id, category)
    if err then
        SendChatMessage(source, 'error', err)
        return
    end
    SendChatMessage(source, 'success', ('"%s" kategorisinden %d araç eklendi (%d atlandı — zaten katalogda/uygunsuz).'):format(category, added, skipped))
end, false)

RegisterCommand('dlrremoveveh', function(source, args)
    if not requireAdmin(source, 'dlrremoveveh') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local model = args[2]
    local reason = joinReason(args, 3)
    if not model then
        SendChatMessage(source, 'error', 'Kullanım: /dlrremoveveh [id] [model] [sebep]')
        return
    end
    if not reason then
        SendChatMessage(source, 'error', 'Sebep zorunlu. Kullanım: /dlrremoveveh [id] [model] [sebep]')
        return
    end
    local ok, err = Catalog.RemoveVehicle(source, def.id, model, reason)
    SendChatMessage(source, ok and 'success' or 'error', ok and ('%s katalogdan kaldırıldı.'):format(model) or err)
end, false)

RegisterCommand('dlrprice', function(source, args)
    if not requireAdmin(source, 'dlrprice') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    if not args[2] or not args[3] then
        SendChatMessage(source, 'error', 'Kullanım: /dlrprice [id] [model] [fiyat]')
        return
    end
    local ok, err = Catalog.SetPrice(source, def.id, args[2], args[3])
    SendChatMessage(source, ok and 'success' or 'error', ok and ('%s fiyatı: $%s'):format(args[2], args[3]) or err)
end, false)

RegisterCommand('dlrstock', function(source, args)
    if not requireAdmin(source, 'dlrstock') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    if not args[2] or not args[3] then
        SendChatMessage(source, 'error', 'Kullanım: /dlrstock [id] [model] [adet|unlimited]')
        return
    end
    local stock = (args[3] == 'unlimited') and nil or args[3]
    local ok, err = Catalog.SetStock(source, def.id, args[2], stock)
    SendChatMessage(source, ok and 'success' or 'error',
        ok and ('%s stok: %s'):format(args[2], stock == nil and 'sınırsız' or tostring(stock)) or err)
end, false)

RegisterCommand('dlrvehactive', function(source, args)
    if not requireAdmin(source, 'dlrvehactive') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    if not args[2] or (args[3] ~= 'on' and args[3] ~= 'off') then
        SendChatMessage(source, 'error', 'Kullanım: /dlrvehactive [id] [model] [on|off]')
        return
    end
    local ok, err = Catalog.SetActive(source, def.id, args[2], args[3] == 'on')
    SendChatMessage(source, ok and 'success' or 'error', ok and ('%s %s.'):format(args[2], args[3] == 'on' and 'aktif' or 'pasif') or err)
end, false)

-- ── Bilgi / liste ─────────────────────────────────────────────────────────────

RegisterCommand('dlrcatalog', function(source, args)
    if not requireAdmin(source, 'dlrcatalog') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local rows = Catalog.GetAll(def.id)
    SendChatMessage(source, 'info', ('%s — %d katalog kaydı:'):format(def.name, #rows))
    for _, v in ipairs(rows) do
        SendChatMessage(source, 'info', ('  %s (%s) $%d | stok: %s | %s'):format(
            v.display_name, v.model, v.price,
            v.stock == nil and 'sınırsız' or tostring(v.stock),
            DbBool(v.is_active) and 'aktif' or 'PASİF'))
    end
end, false)

RegisterCommand('dlrlist', function(source)
    if not requireAdmin(source, 'dlrlist') then return end
    local count = 0
    for id, def in pairs(Dlr.cache) do
        count = count + 1
        SendChatMessage(source, 'info', ('#%d "%s" [%s] %s | ödeme: %s'):format(
            id, def.name, def.type, def.status, def.paymentMethods))
    end
    if count == 0 then
        SendChatMessage(source, 'info', 'Kayıtlı galeri yok. Oluşturmak için: /dlrcreate')
    end
end, false)

RegisterCommand('dlrinfo', function(source, args)
    if not requireAdmin(source, 'dlrinfo') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local typeDef = Dlr.TypeDef(def.type)
    SendChatMessage(source, 'info', ('#%d "%s" | tip: %s (%s) | durum: %s | ödeme: %s%s'):format(
        def.id, def.name, def.type, typeDef.label, def.status, def.paymentMethods,
        def.businessId and (' | işletme #' .. def.businessId) or ''))
    for pType, p in pairs(def.points) do
        SendChatMessage(source, 'info', ('  nokta %s: %.1f, %.1f, %.1f'):format(pType, p.x, p.y, p.z))
    end
end, false)

RegisterCommand('dlrlogs', function(source, args)
    if not requireAdmin(source, 'dlrlogs') then return end
    local def = requireDealership(source, args[1]); if not def then return end
    local rows = GetRecentPurchases(def.id, args[2])
    SendChatMessage(source, 'info', ('%s — son %d satın alma kaydı:'):format(def.name, #rows))
    for _, r in ipairs(rows) do
        SendChatMessage(source, 'info', ('  [%s] %s → %s ($%s, %s) %s'):format(
            r.result, r.buyer_name or r.buyer_character_id or '?',
            r.display_name or r.model or '?', tostring(r.price), tostring(r.payment_method),
            r.plate and ('plaka ' .. r.plate) or ''))
    end
end, false)
