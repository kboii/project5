-- x_dealership - Boot + oyuncu senkronu + dış API (exportlar)
-- Diğer sistemler (ileride: business kasası, ikinci el, kredi...) galeri
-- omurgasına SADECE buradaki exportlar üzerinden bağlanır.

-- ── Boot ──────────────────────────────────────────────────────────────────────

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    CreateThread(function()
        Dlr.LoadAll()
    end)
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    if not Dlr.loaded then return end
    Dlr.SyncAll(player.PlayerData.source)
end)

RegisterNetEvent('x_dealership:server:requestSync', function()
    if not Dlr.loaded then return end
    Dlr.SyncAll(source)
end)

-- ── Exportlar (spec bölüm 17 birebir) ────────────────────────────────────────

-- Dışarıya cache referansı DEĞİL sade kopya verilir.
local function dealershipPlain(def)
    if not def then return nil end
    local points = {}
    for pType, p in pairs(def.points) do
        points[pType] = { x = p.x, y = p.y, z = p.z, heading = p.heading, radius = p.radius }
    end
    return {
        id = def.id, name = def.name, label = def.label, type = def.type,
        businessId = def.businessId, status = def.status,
        paymentMethods = def.paymentMethods,
        allowedCategories = def.allowedCategories,
        blipEnabled = def.blipEnabled,
        points = points, metadata = def.metadata,
    }
end

exports('GetDealership', function(dealershipId)
    return dealershipPlain(Dlr.Get(dealershipId))
end)

exports('GetActiveDealerships', function()
    local list = {}
    for _, def in pairs(Dlr.cache) do
        if def.status == 'active' then
            list[#list + 1] = dealershipPlain(def)
        end
    end
    return list
end)

exports('GetDealershipVehicles', function(dealershipId)
    return Catalog.GetActive(dealershipId)
end)

-- Şimdilik: galeri aktif mi? (Business permission entegrasyonu future-ready —
-- dealership business'a bağlandığında burada HasBusinessPermission kontrolü
-- yapılacak.)
exports('CanAccessDealership', function(characterId, dealershipId)
    local def = Dlr.Get(dealershipId)
    return (def and def.status == 'active') or false
end)

-- Programatik satın alma: UI akışıyla AYNI güvenli sıralama (stok → para →
-- kayıt, rollback'lerle) ama session/mesafe atlanır (çağıran sistem sorumlu).
-- Dönüş: ok, errMsg, { uid, plate, vin } | nil
exports('PurchaseVehicle', function(characterId, dealershipId, vehicleModel, paymentMethod)
    local def = Dlr.Get(dealershipId)
    if not def then return false, 'Galeri bulunamadı.' end
    if def.status ~= 'active' then return false, 'Galeri kapalı.' end
    if not Dlr.AcceptsPayment(def, paymentMethod) then return false, 'Ödeme yöntemi kabul edilmiyor.' end

    local row = Catalog.GetRow(def.id, vehicleModel)
    if not row or not DbBool(row.is_active) then return false, 'Araç satışta değil.' end
    local price = row.price

    local stockOk, stockBefore = Catalog.TryDecrementStock(row.id)
    if not stockOk then return false, 'Stokta yok.' end

    local balanceBefore = GetBalance(characterId, paymentMethod)
    local paid = HasMoney(characterId, paymentMethod, price)
        and RemoveMoney(characterId, paymentMethod, price, 'vehicle_purchase', {
            transactionType = 'purchase', dealershipId = def.id, model = row.model, via = 'export',
        })
    if not paid then
        Catalog.RollbackStock(row.id, stockBefore)
        LogPurchase({
            dealershipId = def.id, dealershipName = def.name,
            buyerCharId = characterId, model = row.model, displayName = row.display_name,
            price = price, paymentMethod = paymentMethod,
            balanceBefore = balanceBefore, stockBefore = stockBefore, stockAfter = stockBefore,
            result = 'insufficient_funds',
        })
        return false, 'Bakiye yetersiz.'
    end

    local regOk, uid, regErr, plate, vin = pcall(RegisterVehicle, {
        model = row.model, ownerType = 'character', ownerId = characterId,
        actorCharId = characterId, actorName = 'system(export)',
    })
    if not regOk or not uid then
        AddMoney(characterId, paymentMethod, price, 'vehicle_purchase_refund', {
            transactionType = 'refund', dealershipId = def.id, model = row.model, via = 'export',
        })
        Catalog.RollbackStock(row.id, stockBefore)
        LogPurchase({
            dealershipId = def.id, dealershipName = def.name,
            buyerCharId = characterId, model = row.model, displayName = row.display_name,
            price = price, paymentMethod = paymentMethod,
            balanceBefore = balanceBefore, balanceAfter = balanceBefore,
            stockBefore = stockBefore, stockAfter = stockBefore,
            result = 'register_failed',
        })
        return false, 'Araç kaydı oluşturulamadı (iade edildi).'
    end

    -- Teslimat noktası varsa araç orada park edilmiş kaydedilir (spawn yok —
    -- çağıran sistem isterse SpawnVehicle'ı kendi çağırır).
    local spawnP = def.points.purchase_spawn
    if spawnP then
        SetVehicleLastPosition(uid, {
            coords = { x = spawnP.x, y = spawnP.y, z = spawnP.z },
            heading = spawnP.heading, dimension = 0,
        }, 'admin', nil, nil)
    end

    LogPurchase({
        dealershipId = def.id, dealershipName = def.name,
        buyerCharId = characterId, model = row.model, displayName = row.display_name,
        vehicleUid = uid, plate = plate, vin = vin,
        price = price, paymentMethod = paymentMethod,
        balanceBefore = balanceBefore, balanceAfter = GetBalance(characterId, paymentMethod),
        stockBefore = stockBefore, stockAfter = (stockBefore ~= nil) and (stockBefore - 1) or nil,
        result = 'success',
    })
    DlrLog({ logType = 'action', dealershipId = def.id, action = 'vehicle_purchased_via_export',
        actorCharId = characterId, newValue = { model = row.model, plate = plate, via = 'export' } })

    return true, nil, { uid = uid, plate = plate, vin = vin }
end)

exports('AddVehicleToDealership', function(dealershipId, vehicleData)
    local ok, err = Catalog.AddVehicle(nil, dealershipId, vehicleData or {})
    return ok, err
end)

exports('RemoveVehicleFromDealership', function(dealershipId, vehicleModel, reason)
    local ok, err = Catalog.RemoveVehicle(nil, dealershipId, vehicleModel, reason or 'export')
    return ok, err
end)

exports('UpdateVehiclePrice', function(dealershipId, vehicleModel, price)
    local ok, err = Catalog.SetPrice(nil, dealershipId, vehicleModel, price)
    return ok, err
end)

exports('UpdateVehicleStock', function(dealershipId, vehicleModel, stock)
    local ok, err = Catalog.SetStock(nil, dealershipId, vehicleModel, stock)
    return ok, err
end)

exports('SetDealershipActive', function(dealershipId, active, reason)
    local ok, err = Dlr.SetStatus(nil, dealershipId, active and 'active' or 'inactive',
        reason or 'export', 'action')
    return ok, err
end)

-- data: { type, name, coords = {x,y,z}, heading? } — koordinat verilirse
-- interaction noktası oraya kurulur (komuttaki "bulunduğun konum" yerine).
exports('CreateDealership', function(data)
    if type(data) ~= 'table' or not data.name then return nil, 'name gerekli' end
    local typeName = Dlr.IsValidType(data.type or '') and data.type or 'custom'
    local typeDef = Dlr.TypeDef(typeName)

    local insertId = MySQL.insert.await(
        [[INSERT INTO dealerships (name, type, blip_sprite, blip_color, created_by_name)
          VALUES (?,?,?,?,?)]],
        { data.name, typeName, typeDef.blipSprite, typeDef.blipColor, 'system(export)' })
    if not insertId then return nil, 'DB hatası' end

    local row = MySQL.single.await('SELECT * FROM dealerships WHERE id = ?', { insertId })
    if row then
        -- buildDef dealerships.lua'da local — cache'i tam yeniden yükle (nadir işlem)
        Dlr.LoadAll()
        if data.coords and data.coords.x then
            Dlr.SetPoint(insertId, 'interaction', data.coords, data.heading or 0.0)
        end
        DlrLog({ logType = 'action', dealershipId = insertId, action = 'dealership_created',
            actorName = 'system(export)', newValue = { name = data.name, via = 'export' } })
    end
    return insertId
end)

-- blipData: { sprite, color, scale, enabled } — verilen alanlar güncellenir.
exports('UpdateDealershipBlip', function(dealershipId, blipData)
    local def = Dlr.Get(dealershipId)
    if not def or type(blipData) ~= 'table' then return false, 'Galeri bulunamadı.' end
    if blipData.enabled ~= nil then
        local ok, err = Dlr.SetBlipEnabled(nil, dealershipId, blipData.enabled and true or false, 'action')
        if not ok then return false, err end
    end
    if blipData.sprite or blipData.color or blipData.scale then
        local ok, err = Dlr.SetBlipData(nil, dealershipId,
            blipData.sprite or def.blipSprite,
            blipData.color or def.blipColor,
            blipData.scale or def.blipScale)
        if not ok then return false, err end
    end
    return true
end)
