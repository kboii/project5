-- x_property - Satın alma akışı (tamamen server-side)
-- Client yalnızca {propertyId, sessionId, payment} gönderir; fiyat, satılık
-- durumu, limit, bakiye hepsi burada doğrulanır.
--
-- Sıralama (çifte satış / bedava ev imkânsızlaştırması):
--   ATOMİK CLAIM (tek UPDATE, yarış DB'de çözülür) → limit kontrolü → para →
--   resident temizliği. Para alınamazsa claim GERİ alınır. Claim en önde
--   olduğundan "iki kişi aynı evi aldı" durumu SQL satır kilidiyle imkânsız.

PropPurchase = PropPurchase or {}

local purchasing = {}       -- [charId] = true (busy-latch — export yolu source'suz olabileceği için charId anahtarlı)
local lastPurchaseAt = {}   -- [charId] = os.clock()

-- ── Panel açma (visitor modu — satılık mülk) ─────────────────────────────────

function BuildVisitorPanel(def, charId)
    local typeDef = Prop.TypeDef(def.propertyType)
    return {
        mode        = 'visitor',
        id          = def.id,
        name        = def.label or def.name,
        address     = Prop.AddressOf(def),
        typeLabel   = typeDef.label,
        description = def.description or '',
        price       = def.salePrice,
        cash        = GetBalance(charId, 'cash'),
        bank        = GetBalance(charId, 'bank'),
    }
end

function PropPurchase.TryOpenVisitorPanel(source, propertyId)
    local def = Prop.Get(propertyId)
    if not def then
        SendChatMessage(source, 'error', 'Geçersiz mülk.')
        return
    end

    local charId = GetCharacterId(source)
    if not charId then return end

    if not def.isForSale or def.status ~= 'available' or def.ownerCharId then
        SendChatMessage(source, 'error', 'Bu mülk satılık değil.')
        return
    end

    local okNear, nearErr = Prop.IsNearPoint(source, def, 'entrance')
    if not okNear then
        if nearErr == 'too_far' then
            PropLogSuspicious(source, 'remote_visitor_panel', def.id, {})
        end
        SendChatMessage(source, 'error', 'Çok uzaktasın.')
        return
    end

    -- Session meta'ya mode yazılır: visitor session'ı management aksiyonuna
    -- replay edilemez (x_core'da resource+source başına TEK slot var — N6).
    local sessionId = exports['x_core']:CreateSession('x_property', source, {
        propertyId = def.id, charId = charId, mode = 'visitor',
    })

    TriggerClientEvent('x_property:client:openPanel', source, {
        sessionId = sessionId,
        panel     = BuildVisitorPanel(def, charId),
    })

    PropLog({ logType = 'action', propertyId = def.id, action = 'visitor_panel_opened', actorSource = source })
end

RegisterNetEvent('x_property:server:openVisitorPanel', function(propertyId)
    PropPurchase.TryOpenVisitorPanel(source, tonumber(propertyId))
end)

-- ── Çekirdek satın alma ───────────────────────────────────────────────────────
-- opts: { source (nil olabilir — export yolu), via ('panel'|'export') }
-- Dönüş: true, nil | false, TürkçeHata
function PropPurchase.Execute(charId, propertyId, payment, opts)
    opts = opts or {}
    local src = opts.source

    local def = Prop.Get(propertyId)
    if not def then return false, 'Mülk bulunamadı.' end

    payment = tostring(payment or '')
    if payment ~= 'cash' and payment ~= 'bank' then
        return false, 'Geçersiz ödeme yöntemi (cash/bank).'
    end

    local price = tonumber(def.salePrice)
    if not price or price < Config.MinPrice then
        return false, 'Bu mülkün geçerli bir fiyatı yok.'
    end

    local address = Prop.AddressOf(def)
    local buyerName = src and GetCharacterName(src) or GetOfflineCharacterName(charId)
    local logBase = {
        propertyId = def.id, propertyName = def.name, propertyAddress = address,
        buyerSource = src, buyerCharId = charId, buyerName = buyerName,
        price = price, paymentMethod = payment,
    }

    -- 1. ATOMİK CLAIM: koşullar UPDATE'in kendisinde — iki eşzamanlı istekte
    --    yalnız biri satırı etkiler (yarış DB satır kilidiyle çözülür).
    local affected = MySQL.update.await(
        [[UPDATE properties
          SET owner_char_id = ?, owner_name = ?, status = 'owned', is_for_sale = 0
          WHERE id = ? AND status = 'available' AND is_for_sale = 1
            AND owner_char_id IS NULL AND deleted_at IS NULL]],
        { charId, buyerName, def.id }) or 0
    if affected == 0 then
        logBase.result = 'already_owned'
        LogPurchase(logBase)
        return false, 'Bu mülk artık satılık değil.'
    end

    local function rollbackClaim()
        -- Yalnız hâlâ bize aitse geri al (crash sonrası manuel düzeltmeleri ezme).
        MySQL.update.await(
            [[UPDATE properties
              SET owner_char_id = NULL, owner_name = NULL, status = 'available', is_for_sale = 1
              WHERE id = ? AND owner_char_id = ?]],
            { def.id, charId })
        def.ownerCharId = nil; def.ownerName = nil
        def.status = 'available'; def.isForSale = true
        Prop.BroadcastUpsert(def.id)
    end

    -- Cache'i claim'e hizala (rollback yolları geri çevirir).
    def.ownerCharId = charId; def.ownerName = buyerName
    def.status = 'owned'; def.isForSale = false

    -- 2. Limit kontrolü CLAIM SONRASI (TOCTOU kapanır — N4b): sayım artık
    --    kendi claim'imizi de içerir, > limit ise geri al.
    local cntRow = MySQL.single.await(
        'SELECT COUNT(*) AS cnt FROM properties WHERE owner_char_id = ? AND deleted_at IS NULL',
        { charId })
    local ownedCount = cntRow and cntRow.cnt or 0
    if ownedCount > Config.MaxPropertiesPerCharacter then
        rollbackClaim()
        logBase.result = 'limit_reached'
        LogPurchase(logBase)
        return false, ('Mülk limitine ulaştın (%d).'):format(Config.MaxPropertiesPerCharacter)
    end

    -- 3. Para (kontrol + düşüm; balance before/after loglanır)
    local balanceBefore = GetBalance(charId, payment)
    if not HasMoney(charId, payment, price) then
        rollbackClaim()
        logBase.result = 'insufficient_funds'
        logBase.balanceBefore = balanceBefore
        LogPurchase(logBase)
        return false, (payment == 'cash') and 'Yeterli nakitin yok.' or 'Banka bakiyen yetersiz.'
    end

    local paid = RemoveMoney(charId, payment, price, 'property_purchase', {
        transactionType = 'purchase', propertyId = def.id, source = src,
    })
    if not paid then
        rollbackClaim()
        logBase.result = 'insufficient_funds'
        logBase.balanceBefore = balanceBefore
        LogPurchase(logBase)
        return false, 'Ödeme alınamadı.'
    end
    local balanceAfter = GetBalance(charId, payment)

    -- 4. Önceki household temizliği (C7): /propowner none ile boşaltılmış evde
    --    kalan eski resident satırları yeni sahibe taşınmaz.
    PropResidents.DeactivateAll(def.id, src, 'property_purchased')

    -- 5. Log + broadcast + kişisel listeler
    logBase.result = 'success'
    logBase.balanceBefore, logBase.balanceAfter = balanceBefore, balanceAfter
    LogPurchase(logBase)
    PropLog({
        logType = 'action', propertyId = def.id, action = 'property_purchased',
        actorSource = src, actorCharId = charId, actorName = buyerName,
        newValue = { price = price, payment = payment, via = opts.via or 'panel' },
    })

    Prop.BroadcastUpsert(def.id)   -- diğer açık visitor panelleri client'ta bunu görüp kapanır
    Prop.PushMyPropertiesAll()

    if src then
        SendChatMessage(src, 'success',
            ('"%s" satın alındı! Adres: %s'):format(def.label or def.name, address))
    end
    return true, nil
end

-- ── Panel isteği (NUI → client → buraya) ─────────────────────────────────────

RegisterNetEvent('x_property:server:purchase', function(data)
    local src = source
    if type(data) ~= 'table' then return end

    local propertyId = tonumber(data.propertyId)
    if not propertyId then return end

    local charId = GetCharacterId(src)
    if not charId then return end

    -- Busy-latch charId anahtarlı (export yolu da aynı kilidi kullanır).
    if purchasing[charId] then return end
    local now = os.clock()
    if lastPurchaseAt[charId] and (now - lastPurchaseAt[charId]) < Config.PurchaseCooldownSeconds then
        return
    end

    -- Session: token + doğru mülk + doğru MOD (visitor session'ı şart).
    local okSession = exports['x_core']:ValidateSession('x_property', src, data.sessionId,
        function(meta) return meta.propertyId == propertyId and meta.mode == 'visitor' end,
        Config.SessionTimeoutSeconds)
    if not okSession then
        PropLogSuspicious(src, 'invalid_purchase_session', propertyId, {})
        TriggerClientEvent('x_property:client:purchaseResult', src,
            { success = false, message = 'Oturum geçersiz. Paneli yeniden aç.' })
        return
    end

    -- Mesafe yeniden doğrulanır (panel açıkken uzaklaşan satın alamaz).
    local def = Prop.Get(propertyId)
    if def and Config.Points.ReValidateDistancePerAction then
        local okNear, nearErr = Prop.IsNearPoint(src, def, 'entrance', Config.Points.MaxActionDistance + 2.0)
        if not okNear then
            if nearErr == 'too_far' then
                PropLogSuspicious(src, 'remote_purchase_attempt', propertyId, {})
            end
            TriggerClientEvent('x_property:client:purchaseResult', src,
                { success = false, message = 'Mülkten uzaklaştın.' })
            return
        end
    end

    purchasing[charId] = true
    local okCall, success, errMsg = pcall(PropPurchase.Execute, charId, propertyId,
        data.payment, { source = src, via = 'panel' })
    purchasing[charId] = nil
    lastPurchaseAt[charId] = os.clock()

    if not okCall then
        print(('[x_property] purchase handler hatası: %s'):format(tostring(success)))
        TriggerClientEvent('x_property:client:purchaseResult', src,
            { success = false, message = 'Beklenmedik bir hata oluştu.' })
        return
    end

    local refresh = nil
    if not success then
        refresh = { cash = GetBalance(charId, 'cash'), bank = GetBalance(charId, 'bank') }
    end
    TriggerClientEvent('x_property:client:purchaseResult', src, {
        success = success == true,
        message = errMsg,
        refresh = refresh,
    })
end)

-- Export yolu (main.lua exports eder): aynı latch + çekirdek akış.
function PropPurchase.ExportPurchase(characterId, propertyId, paymentMethod)
    if not characterId then return false, 'characterId gerekli.' end
    if purchasing[characterId] then return false, 'İşlem zaten sürüyor.' end
    purchasing[characterId] = true
    local okCall, success, errMsg = pcall(PropPurchase.Execute, characterId,
        tonumber(propertyId), paymentMethod, { source = nil, via = 'export' })
    purchasing[characterId] = nil
    if not okCall then return false, 'Beklenmedik hata: ' .. tostring(success) end
    return success == true, errMsg
end

-- ── Boot mutabakatı (N4a) ─────────────────────────────────────────────────────
-- Claim ile para arasında crash izi: owned olup hiç success satın alma logu
-- VE hiç admin owner_changed logu olmayan mülk → konsola uyarı (otomatik
-- düzeltme YAPILMAZ — admin kararı).
function PropPurchase.BootReconcile()
    local rows = MySQL.query.await(
        [[SELECT p.id, p.name, p.owner_char_id FROM properties p
          WHERE p.owner_char_id IS NOT NULL AND p.deleted_at IS NULL
            AND NOT EXISTS (SELECT 1 FROM property_purchase_logs l
                            WHERE l.property_id = p.id AND l.result = 'success')
            AND NOT EXISTS (SELECT 1 FROM property_logs g
                            WHERE g.property_id = p.id AND g.action = 'owner_changed')]],
        {}) or {}
    for _, r in ipairs(rows) do
        print(('[x_property][UYARI] Mülk #%d (%s) sahipli (%s) ama ne satın alma ne admin atama izi var — claim/para arası kesinti olabilir, kontrol et.')
            :format(r.id, tostring(r.name), tostring(r.owner_char_id)))
    end
end

AddEventHandler('playerDropped', function()
    local src = source
    local charId = GetCharacterId(src)
    if charId then
        purchasing[charId] = nil
        lastPurchaseAt[charId] = nil
    end
end)
