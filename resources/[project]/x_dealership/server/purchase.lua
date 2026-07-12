-- x_dealership - Panel açma + önizleme doğrulama + GÜVENLİ satın alma akışı
-- Her karar server'da: client yalnızca {model, payment} gönderir; fiyat,
-- stok, aktiflik, mesafe, session hepsi burada doğrulanır.
--
-- Rollback sıralaması (dupe/bedava araç imkânsızlaştırması):
--   stok düş (atomik) → para düş → araç kaydet
--   • para düşmezse           → stok geri
--   • araç kaydı başarısızsa  → para İADE + stok geri
--   Araç kaydı en sonda olduğundan "araç var ama para düşmedi" durumu
--   sıralamayla imkânsız; "para düştü araç yok" durumu refund'la kapatılır.

local purchasing = {}        -- [source] = true (busy-latch: akış bitene kadar yeni istek yutulur)
local lastPurchaseAt = {}    -- [source] = GetGameTimer() (cooldown)
local lastPreviewAt = {}     -- [source] = GetGameTimer()

-- ── Panel açma ────────────────────────────────────────────────────────────────

function TryOpenDealership(source, dealershipId)
    local charId = GetCharacterId(source)
    if not charId then return end

    local def = Dlr.Get(dealershipId)
    if not def then
        SendChatMessage(source, 'error', 'Geçersiz galeri.')
        return
    end
    if def.status ~= 'active' then
        SendChatMessage(source, 'error', 'Bu galeri şu anda kapalı.')
        return
    end

    local okNear, nearErr = Dlr.IsNearPoint(source, def, 'interaction')
    if not okNear then
        if nearErr == 'too_far' then
            DlrLogSuspicious(source, 'remote_dealership_open', def.id, {})
        end
        SendChatMessage(source, 'error', 'Galeriye yeterince yakın değilsin.')
        return
    end

    local sessionId = exports['x_core']:CreateSession('x_dealership', source, {
        dealershipId = def.id, charId = charId,
    })

    TriggerClientEvent('x_dealership:client:openPanel', source, {
        sessionId = sessionId,
        panel     = BuildPanelData(def, charId),
    })

    DlrLog({ logType = 'action', dealershipId = def.id, action = 'dealership_opened', actorSource = source })
end

RegisterNetEvent('x_dealership:server:requestOpen', function(dealershipId)
    TryOpenDealership(source, tonumber(dealershipId))
end)

-- Panel verisi: katalog (yalnız aktif, fiyat DB'den) + bakiyeler + ödeme yöntemleri.
-- previewEnabled nokta GEREKTİRMEZ (admin hiçbir şey ayarlamazsa sergi yeri
-- client'ta otomatik seçilir — oyuncunun önü). AMA admin /dlrpoint [id]
-- preview ile sabit bir nokta tanımladıysa (örn. dağ tepesi gibi interaction
-- noktasından uzak, özel bir sergi alanı) o nokta client'a gönderilir ve
-- showroom kamerası oyuncunun değil, o noktanın yanına konumlanır.
function BuildPanelData(def, charId)
    local typeDef = Dlr.TypeDef(def.type)
    local p = def.points.preview
    return {
        id             = def.id,
        name           = def.label or def.name,
        typeLabel      = typeDef.label,
        paymentMethods = def.paymentMethods,
        previewEnabled = Config.Preview.Enabled,
        previewPoint   = p and { x = p.x, y = p.y, z = p.z, heading = p.heading } or nil,
        colors         = Config.Colors,   -- UI renk seçici bu sabit listeden çizer
        cash           = GetBalance(charId, 'cash'),
        bank           = GetBalance(charId, 'bank'),
        vehicles       = Catalog.GetActive(def.id),
    }
end

-- Client'tan gelen renk id'sini (data.color, örn. 'red') Config.Colors'taki
-- GTA index'ine çevirir — client keyfi bir sayı gönderemez, yalnızca bu
-- sabit listedeki tanımlı id'ler kabul edilir. Geçersiz/boş id → nil, nil
-- (renk override edilmez, araç modelin varsayılan boyasıyla kaydedilir).
local function resolveColor(colorId)
    if not colorId then return nil end
    for _, c in ipairs(Config.Colors) do
        if c.id == colorId then return c.gtaIndex end
    end
    return nil
end

-- ── Ortak doğrulama (satın alma + önizleme) ──────────────────────────────────
-- Dönüş: def, charId, catalogRow | nil, hataMesajı
local function validateRequest(source, data, needCatalogRow)
    if type(data) ~= 'table' then return nil end

    local dealershipId = tonumber(data.dealershipId)
    if not dealershipId then return nil end

    local okSession = exports['x_core']:ValidateSession('x_dealership', source, data.sessionId,
        function(meta) return meta.dealershipId == dealershipId end,
        Config.SessionTimeoutSeconds)
    if not okSession then
        DlrLogSuspicious(source, 'invalid_session', dealershipId, { action = data.action })
        return nil, 'Oturum geçersiz. Paneli yeniden aç.'
    end

    local def = Dlr.Get(dealershipId)
    if not def or def.status ~= 'active' then return nil, 'Galeri şu anda kapalı.' end

    if Config.Points.ReValidateDistancePerAction then
        local okNear, nearErr = Dlr.IsNearPoint(source, def, 'interaction')
        if not okNear then
            if nearErr == 'too_far' then
                DlrLogSuspicious(source, 'remote_dealership_action', def.id, {})
            end
            return nil, 'Galeriden uzaklaştın.'
        end
    end

    local charId = GetCharacterId(source)
    if not charId then return nil end

    local row = nil
    if needCatalogRow then
        row = Catalog.GetRow(def.id, data.model)
        if not row or not DbBool(row.is_active) then
            -- Katalog dışı model isteği = manipülasyon sinyali
            DlrLogSuspicious(source, 'invalid_model_request', def.id, { model = tostring(data.model) })
            return nil, 'Bu araç satışta değil.'
        end
    end

    return def, charId, row
end

-- ── Önizleme isteği ───────────────────────────────────────────────────────────
-- Doğrulama server'da; spawn tamamen client-local (ağa yayılmaz, bkz.
-- client/preview.lua). Server sadece "bu model bu galeride satılıyor" onayı verir.

RegisterNetEvent('x_dealership:server:requestPreview', function(data)
    local src = source
    if not Config.Preview.Enabled then return end

    local now = GetGameTimer()
    if lastPreviewAt[src] and (now - lastPreviewAt[src]) < (Config.Preview.CooldownSeconds * 1000) then
        return  -- sessiz yut (spam)
    end
    lastPreviewAt[src] = now

    local def, errOrCharId, row = validateRequest(src, data, true)
    if not def or not row then
        -- SESSİZ YUTMA YOK: sebep chat'e düşer — "hiçbir şey olmuyor"
        -- durumunda oyuncu/admin neyin reddedildiğini anında görür.
        if type(errOrCharId) == 'string' then
            SendChatMessage(src, 'error', 'Önizleme reddedildi: ' .. errOrCharId)
        end
        return
    end

    -- Sergi koordinatı GÖNDERİLMEZ: client kendi sergi noktasını (oyuncunun
    -- önü) kullanır. Server'ın görevi yalnız "bu model bu galeride gerçekten
    -- satılıyor" onayı (session + katalog + cooldown yukarıda doğrulandı).
    TriggerClientEvent('x_dealership:client:showPreview', src, {
        model = row.model,
    })
end)

-- ── Satın alma ────────────────────────────────────────────────────────────────

local function doPurchase(src, data)
    -- validateRequest başarısızsa ikinci dönüş değeri Türkçe hata mesajıdır
    local def, charIdOrErr, row = validateRequest(src, data, true)
    if not def then
        return false, charIdOrErr
    end
    local charId = charIdOrErr

    -- Ödeme yöntemi galeri ayarına uygun mu?
    local payment = tostring(data.payment or '')
    if not Dlr.AcceptsPayment(def, payment) then
        return false, 'Bu galeri bu ödeme yöntemini kabul etmiyor.'
    end

    local price = row.price  -- TEK gerçek fiyat kaynağı
    local logBase = {
        dealershipId = def.id, dealershipName = def.name,
        buyerSource = src, buyerCharId = charId, buyerName = GetCharacterName(src),
        model = row.model, displayName = row.display_name,
        price = price, paymentMethod = payment,
    }

    -- 1. Atomik stok düşümü (yarış DB'de çözülür)
    local stockOk, stockBefore = Catalog.TryDecrementStock(row.id)
    if not stockOk then
        logBase.result = 'out_of_stock'
        logBase.stockBefore = stockBefore
        LogPurchase(logBase)
        return false, 'Bu araç stokta kalmadı.'
    end
    local stockAfter = (stockBefore ~= nil) and (stockBefore - 1) or nil

    -- 2. Para düşümü (kontrol + düşüm; balance_before/after loglanır)
    local balanceBefore = GetBalance(charId, payment)
    if not HasMoney(charId, payment, price) then
        Catalog.RollbackStock(row.id, stockBefore)
        logBase.result = 'insufficient_funds'
        logBase.balanceBefore = balanceBefore
        logBase.stockBefore, logBase.stockAfter = stockBefore, stockBefore
        LogPurchase(logBase)
        return false, (payment == 'cash') and 'Yeterli nakitin yok.' or 'Banka bakiyen yetersiz.'
    end

    local paid = RemoveMoney(charId, payment, price, 'vehicle_purchase', {
        transactionType = 'purchase', dealershipId = def.id, model = row.model, source = src,
    })
    if not paid then
        Catalog.RollbackStock(row.id, stockBefore)
        logBase.result = 'insufficient_funds'
        logBase.balanceBefore = balanceBefore
        logBase.stockBefore, logBase.stockAfter = stockBefore, stockBefore
        LogPurchase(logBase)
        return false, 'Ödeme alınamadı.'
    end
    local balanceAfter = GetBalance(charId, payment)

    -- 3. Araç kaydı (x_vehicle — unique plaka/VIN, ownership history, log içinde)
    -- Renk client'tan gelen serbest bir sayı DEĞİL, Config.Colors'taki sabit
    -- id listesinden çözülmüş GTA index'idir (resolveColor doğrular).
    local colorIndex = resolveColor(data.color)
    local regOk, uid, regErr, plate, vin = pcall(RegisterVehicle, {
        model        = row.model,
        ownerType    = 'character',
        ownerId      = charId,
        actorCharId  = charId,
        actorName    = GetCharacterName(src),
        actorLicense = GetPlayerLicense(src),
        color1       = colorIndex,
    })
    if not regOk or not uid then
        -- PARA İADE + STOK GERİ — bedava/eksik durum bırakılmaz. Cash artık
        -- money_cash eşyası olduğu için iade BAŞARISIZ/KISMİ olabilir
        -- (envanter dolu) — eskiden (sanal ledger) bu asla olmuyordu, bu
        -- yüzden dönüş değeri artık kontrol edilip loglanır.
        local refundOk, refundAdded = AddMoney(charId, payment, price, 'vehicle_purchase_refund', {
            transactionType = 'refund', dealershipId = def.id, model = row.model, source = src,
        })
        Catalog.RollbackStock(row.id, stockBefore)
        logBase.result = 'register_failed'
        logBase.balanceBefore, logBase.balanceAfter = balanceBefore, balanceBefore
        logBase.stockBefore, logBase.stockAfter = stockBefore, stockBefore
        LogPurchase(logBase)
        DlrLog({
            logType = 'suspicious', dealershipId = def.id, action = 'register_failed_refunded',
            actorSource = src, newValue = { model = row.model, err = tostring(regErr or uid),
                refundOk = refundOk, refundAdded = tonumber(refundAdded) or price },
        })
        if payment == 'cash' and not refundOk then
            print(('^1[x_dealership] UYARI: iade başarısız/kısmi — charId=%s price=%d refundAdded=%s^0')
                :format(tostring(charId), price, tostring(refundAdded)))
            return false, 'Araç kaydı oluşturulamadı — nakit iade envanterine sığmadı, bir admine bildir.'
        end
        return false, 'Araç kaydı oluşturulamadı — paran iade edildi. Tekrar dene.'
    end

    -- 4. Teslimat: araç HER durumda galeri teslimat noktasında "park edilmiş"
    --    kaydedilir (kaybolmama garantisi); sonra spawn denenir.
    local spawnP = def.points.purchase_spawn
    local delivered = false
    if spawnP then
        SetVehicleLastPosition(uid, {
            coords = { x = spawnP.x, y = spawnP.y, z = spawnP.z },
            heading = spawnP.heading, dimension = 0,
        }, 'admin', nil, nil)
        local spawnOk = SpawnVehicle(src, uid, { x = spawnP.x, y = spawnP.y, z = spawnP.z }, spawnP.heading)
        delivered = spawnOk == true
    end

    -- 5. Zengin satın alma logu + bildirimler
    logBase.result = 'success'
    logBase.vehicleUid = uid
    logBase.plate, logBase.vin = plate, vin
    logBase.balanceBefore, logBase.balanceAfter = balanceBefore, balanceAfter
    logBase.stockBefore, logBase.stockAfter = stockBefore, stockAfter
    LogPurchase(logBase)

    if delivered then
        SendChatMessage(src, 'success',
            ('%s satın alındı! Plaka: %s — araç teslimat noktasında.'):format(row.display_name, plate))
    else
        SendChatMessage(src, 'success',
            ('%s satın alındı! Plaka: %s — teslimat noktası müsait değil, /spawncar %d ile çağırabilirsin.'):format(row.display_name, plate, uid))
    end

    -- Panel tazeleme verisi (yeni bakiye + güncel katalog/stok)
    return true, nil, {
        cash = GetBalance(charId, 'cash'),
        bank = GetBalance(charId, 'bank'),
        vehicles = Catalog.GetActive(def.id),
        purchased = { model = row.model, plate = plate, uid = uid },
    }
end

RegisterNetEvent('x_dealership:server:purchase', function(data)
    local src = source

    -- Busy-latch: aynı oyuncudan akış bitmeden gelen her yeni istek yutulur
    -- (aynı request'le iki araç imkânsız).
    if purchasing[src] then return end

    local now = GetGameTimer()
    if lastPurchaseAt[src] and (now - lastPurchaseAt[src]) < (Config.PurchaseCooldownSeconds * 1000) then
        return
    end

    purchasing[src] = true
    -- pcall: handler içinde beklenmedik hata olsa bile latch MUTLAKA açılır
    local ok, success, errMsg, refresh = pcall(doPurchase, src, data)
    purchasing[src] = nil
    lastPurchaseAt[src] = GetGameTimer()

    if not ok then
        print(('[x_dealership] purchase handler hatası: %s'):format(tostring(success)))
        TriggerClientEvent('x_dealership:client:purchaseResult', src, { success = false, message = 'Beklenmedik bir hata oluştu.' })
        return
    end

    TriggerClientEvent('x_dealership:client:purchaseResult', src, {
        success = success == true,
        message = errMsg,
        refresh = refresh,
    })
end)

-- ── Kapanış ───────────────────────────────────────────────────────────────────

RegisterNetEvent('x_dealership:server:closePanel', function()
    exports['x_core']:DestroySession('x_dealership', source)
end)

AddEventHandler('playerDropped', function()
    local src = source
    purchasing[src] = nil
    lastPurchaseAt[src] = nil
    lastPreviewAt[src] = nil
end)
