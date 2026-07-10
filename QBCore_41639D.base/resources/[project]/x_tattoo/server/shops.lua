-- x_tattoo - Dövmeci lokasyonları + session + satın alma/kaldırma akışı
-- x_barber/server/shops.lua'nın deseni: statik Config.Shops + DB dinamik
-- zone (tattoo_shops), per-row pcall'lı yükleme, pendingRequesters kuyruğu,
-- x_core session sarmalayıcı, ve TAMAMEN server-authoritative satın alma
-- (fiyat/collection/overlay/gender HER ZAMAN katalogdan, client'tan gelen
-- hiçbir veriye güvenilmez).

ActiveShops = {}
for _, shop in ipairs(Config.Shops) do
    shop.isDynamic = false
    ActiveShops[#ActiveShops + 1] = shop
end

local dbShopsLoaded = false
local pendingRequesters = {}  -- [source]=true

local function buildZoneDef(row)
    return {
        id             = row.shop_id,
        label          = row.label,
        type           = row.shop_type,
        coords         = vector3(row.coords_x, row.coords_y, row.coords_z),
        radius         = row.radius or 2.0,
        blipEnabled    = DbBool(row.blip_enabled),
        blipSprite     = row.blip_sprite,
        blipColor      = row.blip_color,
        blipScale      = row.blip_scale,
        blipShortRange = DbBool(row.blip_short_range),
        isDynamic      = true,
    }
end

-- Bir satırın işlenmesi hata FIRLATIRSA (bozuk/NULL kolon) tüm yükleme
-- callback'i patlayıp dbShopsLoaded sonsuza kadar false KALMASIN diye
-- (x_clothing/x_barber'da bulunan restart-sonrası-blip-kaybı bug sınıfı) —
-- her satır kendi pcall'ında.
local function loadDbShops()
    MySQL.query('SELECT * FROM tattoo_shops WHERE is_active = 1', {}, function(rows)
        for _, row in ipairs(rows or {}) do
            local ok, defOrErr = pcall(buildZoneDef, row)
            if ok then
                ActiveShops[#ActiveShops + 1] = defOrErr
            else
                print(('^1[x_tattoo] UYARI: bozuk dövmeci noktası satırı atlandı (shop_id=%s): %s^0')
                    :format(tostring(row.shop_id), tostring(defOrErr)))
            end
        end

        dbShopsLoaded = true
        TriggerClientEvent('x_tattoo:client:syncShops', -1, ActiveShops)
        for src in pairs(pendingRequesters) do
            TriggerClientEvent('x_tattoo:client:syncShops', src, ActiveShops)
        end
        pendingRequesters = {}

        if Config.Debug then
            print(('[x_tattoo] %d dövmeci noktası yüklendi.'):format(#ActiveShops))
        end
    end)
end

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    loadDbShops()
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src = player.PlayerData.source
    if not dbShopsLoaded then
        pendingRequesters[src] = true
        return
    end
    TriggerClientEvent('x_tattoo:client:syncShops', src, ActiveShops)
end)

RegisterNetEvent('x_tattoo:server:requestShops', function()
    local src = source
    if not dbShopsLoaded then
        pendingRequesters[src] = true
        return
    end
    TriggerClientEvent('x_tattoo:client:syncShops', src, ActiveShops)
end)

function GetShopDef(shopId)
    for _, shop in ipairs(ActiveShops) do
        if shop.id == shopId then return shop end
    end
    return nil
end

function InjectTattooZone(def)
    for i = #ActiveShops, 1, -1 do
        if ActiveShops[i].id == def.id then table.remove(ActiveShops, i) break end
    end
    ActiveShops[#ActiveShops + 1] = def
end

function EjectTattooZone(shopId)
    for i = #ActiveShops, 1, -1 do
        if ActiveShops[i].id == shopId then table.remove(ActiveShops, i) break end
    end
end

-- ── Mesafe kontrolleri ────────────────────────────────────────────────────────

local function isNearShopForOpen(source, shopId)
    local shop = GetShopDef(shopId)
    if not shop then return false end
    local coords = GetEntityCoords(GetPlayerPed(source))
    return #(coords - shop.coords) <= (shop.radius or 2.0)
end

local function isNearShopForPurchase(source, shopId)
    local shop = GetShopDef(shopId)
    if not shop then return false end
    local coords = GetEntityCoords(GetPlayerPed(source))
    return #(coords - shop.coords) <= Config.ShopPurchaseDistance
end

-- ── Session (x_core'un genel session store'una ince sarmalayıcı) ────────────

function CreateTattooSession(source, shopId, charId, skipDistanceCheck)
    return exports['x_core']:CreateSession('x_tattoo', source, {
        shopId            = shopId,
        charId            = charId,
        skipDistanceCheck = skipDistanceCheck or false,
    })
end

function ValidateTattooSession(source, sessionId, shopId)
    return exports['x_core']:ValidateSession('x_tattoo', source, sessionId, function(meta)
        return not shopId or meta.shopId == shopId
    end, Config.SessionTimeoutSeconds)
end

function DestroyTattooSession(source)
    exports['x_core']:DestroySession('x_tattoo', source)
end

-- ── Katalog client formatı ────────────────────────────────────────────────────

local function toNetCatalogEntry(e)
    return {
        tattooKey   = e.tattooKey,
        -- collection/overlay DAHİL — preview client-side yapıldığından
        -- (bkz. client/preview.lua) client'ın SetPedDecoration'ı yerel
        -- çağırabilmesi için bunlara ihtiyacı var. Güvenlik açığı DEĞİL:
        -- satın alma yine SUNUCUDA tattooKey'den katalog lookup'ıyla
        -- doğrulanır, client'ın gönderdiği hiçbir collection/overlay/fiyat
        -- değerine güvenilmez (bkz. purchaseTattoo handler).
        collection  = e.collection,
        overlay     = e.overlay,
        label       = e.label,
        bodyZone    = e.bodyZone,
        gender      = e.gender,
        price       = e.price,
        description = e.description,
        category    = e.category,
    }
end

local function toNetCatalog(list)
    local out = {}
    for _, e in ipairs(list) do out[#out + 1] = toNetCatalogEntry(e) end
    return out
end

-- collection/overlay DAHİL edilir — client bunu preview snapshot'ı olarak
-- kullanır (decoration'ların getter'ı yok, ClearPedDecorations HEPSİNİ
-- sildiğinden preview sırasında yeniden basabilmek için client'ın tam
-- collection/overlay listesine ihtiyacı var, sadece label/bodyZone yetmez).
local function toNetMyTattoos(list)
    local out = {}
    for _, item in ipairs(list) do
        out[#out + 1] = {
            id         = item.id,
            tattooId   = item.tattooId,
            label      = item.label,
            bodyZone   = item.bodyZone,
            collection = item.collection,
            overlay    = item.overlay,
        }
    end
    return out
end

-- ── Mağaza aç ─────────────────────────────────────────────────────────────────

function DoOpenTattooShop(source, shopId)
    local charId = GetCharacterId(source)
    if not charId then return end

    local shopDef = GetShopDef(shopId)
    if not shopDef then
        SendChatMessage(source, 'error', 'Geçersiz mağaza.')
        return
    end

    if not isNearShopForOpen(source, shopId) then
        SendChatMessage(source, 'error', 'Mağazaya yeterince yakın değilsin.')
        LogSuspiciousTattooAction(source, charId, 'remote_open_attempt', { shopId = shopId })
        return
    end

    GetCharacterGender(charId, function(gender)
        local catalog = GetCatalogForGender(gender)
        LoadCharacterTattoos(charId, function(myTattoos)
            local sessionId = CreateTattooSession(source, shopId, charId)

            TriggerClientEvent('x_tattoo:client:openShop', source, {
                shopId         = shopDef.id,
                shopLabel      = shopDef.label,
                shopType       = shopDef.type,
                catalog        = toNetCatalog(catalog),
                myTattoos      = toNetMyTattoos(myTattoos),
                cashBalance    = GetCash(charId),
                bankBalance    = GetBankBalance(charId),
                paymentAccount = Config.PaymentAccount,
                gender         = gender,
                sessionId      = sessionId,
                removalPrice          = Config.TattooRemovalPrice,
                removalPriceByZone    = Config.TattooRemovalPriceByZone,
                allowPlayerRemoveAll  = Config.AllowPlayerRemoveAll,
                removeAllPrice        = Config.RemoveAllPrice,
            })

            LogTattooAction({
                action      = 'tattoo_shop_opened',
                actorCharId = charId,
                actorName   = GetCharacterName(source),
                details     = { shopId = shopId },
            })
        end)
    end)
end

-- /tesdovme: gerçek bir mağazanın katalog/tipini kullanarak (tam akışı test
-- edebilmek için) ama mesafe şartı OLMADAN açar (x_barber/tesberber deseni).
function DoOpenTestTattooShop(source)
    local charId = GetCharacterId(source)
    if not charId then return end

    local shopDef = ActiveShops[1]
    if not shopDef then
        SendChatMessage(source, 'error', 'Test edilecek tanımlı bir dövmeci bulunamadı.')
        return
    end

    GetCharacterGender(charId, function(gender)
        local catalog = GetCatalogForGender(gender)
        LoadCharacterTattoos(charId, function(myTattoos)
            local sessionId = CreateTattooSession(source, shopDef.id, charId, true)

            TriggerClientEvent('x_tattoo:client:openShop', source, {
                shopId         = shopDef.id,
                shopLabel      = shopDef.label .. ' [TEST]',
                shopType       = shopDef.type,
                catalog        = toNetCatalog(catalog),
                myTattoos      = toNetMyTattoos(myTattoos),
                cashBalance    = GetCash(charId),
                bankBalance    = GetBankBalance(charId),
                paymentAccount = Config.PaymentAccount,
                gender         = gender,
                sessionId      = sessionId,
                skipDistanceCheck    = true,
                removalPrice          = Config.TattooRemovalPrice,
                removalPriceByZone    = Config.TattooRemovalPriceByZone,
                allowPlayerRemoveAll  = Config.AllowPlayerRemoveAll,
                removeAllPrice        = Config.RemoveAllPrice,
            })

            LogTattooAction({
                action      = 'tattoo_shop_opened',
                actorCharId = charId,
                actorName   = GetCharacterName(source),
                details     = { shopId = shopDef.id, via = 'tesdovme' },
            })
        end)
    end)
end

RegisterNetEvent('x_tattoo:server:requestOpenShop', function(shopId)
    DoOpenTattooShop(source, shopId)
end)

RegisterNetEvent('x_tattoo:server:closeShop', function()
    DestroyTattooSession(source)
end)

-- Spawn-restore fallback: client'ın kendi isteğiyle son onaylı listeyi ister.
RegisterNetEvent('x_tattoo:server:requestCurrentTattoos', function()
    local src = source
    if not IsPlayerLoaded(src) then return end
    ApplyCharacterTattoos(src)
end)

-- ── Satın alma ───────────────────────────────────────────────────────────────

local purchaseCooldowns = {}  -- [source] = lastPurchaseTime

RegisterNetEvent('x_tattoo:server:purchaseTattoo', function(data)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end

    -- Anti-spam
    local now = GetGameTimer()
    if purchaseCooldowns[source] and (now - purchaseCooldowns[source]) < (Config.PurchaseCooldown * 1000) then
        SendChatMessage(source, 'error', 'Çok hızlı işlem yapıyorsun.')
        LogTattooAction({ action = 'exploit_attempt', actorCharId = charId, actorName = GetCharacterName(source), details = { reason = 'purchase_spam' } })
        return
    end
    purchaseCooldowns[source] = now

    if type(data) ~= 'table' or not data.shopId or not data.tattooKey then
        SendChatMessage(source, 'error', 'Geçersiz veri.')
        return
    end

    local isAdminPurchase = (data.shopId == 'admin')

    if not isAdminPurchase then
        local sessOk, sessResult = ValidateTattooSession(source, data.sessionId, data.shopId)
        if not sessOk then
            SendChatMessage(source, 'error', 'Dövmeci oturumu geçersiz. Mağazayı yeniden aç.')
            LogTattooAction({ action = 'session_invalid', actorCharId = charId, actorName = GetCharacterName(source), details = { reason = sessResult, shopId = data.shopId } })
            return
        end

        local shopDef = GetShopDef(data.shopId)
        if not shopDef then
            SendChatMessage(source, 'error', 'Geçersiz mağaza.')
            return
        end

        local skipDistance = sessResult and sessResult.skipDistanceCheck
        if not skipDistance and not isNearShopForPurchase(source, data.shopId) then
            SendChatMessage(source, 'error', 'Mağazaya yeterince yakın değilsin.')
            LogSuspiciousTattooAction(source, charId, 'not_near_shop', { shopId = data.shopId })
            return
        end
    end

    -- KATALOGDAN çek — client'ın gönderdiği fiyat/collection/overlay YOK SAYILIR.
    local entry = GetTattooByKey(data.tattooKey)
    if not entry or not entry.isActive then
        SendChatMessage(source, 'error', 'Geçersiz dövme.')
        LogSuspiciousTattooAction(source, charId, 'catalog_tattoo_invalid', { tattooKey = data.tattooKey })
        return
    end

    local isAdmin = HasAdminPermission(source, 'tattoogive')

    GetCharacterGender(charId, function(gender)
        if Config.GenderStrictMode and not isAdmin and not GenderMatches(gender, entry.gender) then
            SendChatMessage(source, 'error', 'Bu dövme cinsiyetine uygun değil.')
            LogSuspiciousTattooAction(source, charId, 'gender_mismatch', { tattooKey = data.tattooKey, characterGender = gender, catalogGender = entry.gender })
            return
        end

        HasActiveTattoo(charId, entry.id, function(already)
            if already then
                SendChatMessage(source, 'error', 'Bu dövme zaten sende var.')
                return
            end

            -- KRİTİK: finalizePurchase burada 'local' olarak forward-declare
            -- edilir. 'local' OLMADAN (örtük global) tanımlansaydı, bu closure
            -- her satın alma event'inde YENİDEN çalıştığından ve aradaki
            -- MySQL callback'leri (CountActiveTattoos/CountTattoosInZone) birer
            -- YIELD noktası olduğundan, iki oyuncu AYNI ANDA satın alma
            -- yaparsa ikinci oyuncunun tanımı birincisininkini EZER — birinci
            -- oyuncunun callback'i geri döndüğünde İKİNCİ oyuncunun charId/
            -- entry/data'sıyla çalışan fonksiyonu çağırmış olurdu (karakterler
            -- arası veri karışması). 'local' ile her çağrı kendi İZOLE
            -- scope'unda kalır.
            local finalizePurchase

            local function proceedWithLimits()
                if Config.MaxTattoosPerCharacter and Config.MaxTattoosPerCharacter > 0 then
                    CountActiveTattoos(charId, function(totalCount)
                        if totalCount >= Config.MaxTattoosPerCharacter then
                            SendChatMessage(source, 'error', ('Karakter başına maksimum %d dövme sınırına ulaştın.'):format(Config.MaxTattoosPerCharacter))
                            return
                        end
                        finalizePurchase()
                    end)
                else
                    finalizePurchase()
                end
            end

            finalizePurchase = function()
                local price = isAdminPurchase and 0 or entry.price
                local paymentMethod = ResolvePaymentMethod(data.paymentMethod)

                if price > 0 then
                    local balance = GetBalance(charId, paymentMethod)
                    if balance < price then
                        SendChatMessage(source, 'error', ('Yetersiz bakiye. Gerekli: $%d'):format(price))
                        return
                    end
                    local deducted = RemoveMoney(charId, price, 'tattoo_purchase:' .. data.shopId, paymentMethod)
                    if not deducted then
                        SendChatMessage(source, 'error', 'Ödeme işlemi başarısız.')
                        return
                    end
                end

                AddCharacterTattoo(charId, entry, {
                    source      = isAdminPurchase and 'admin' or 'shop',
                    shopId      = isAdminPurchase and nil or data.shopId,
                    price       = price,
                    actorSource = source,
                }, function(ok, newItemOrErr)
                    if not ok then
                        -- Para iadesi (kayıt başarısız oldu) — Config.PaymentAccount
                        -- 'cash' ise AddCash artık envanter dolulukla fail edebilir
                        -- (cash-as-item mimarisi); dönüş kontrol edilip loglanır.
                        local refundOk = true
                        if price > 0 then
                            refundOk = AddMoney(charId, price, 'tattoo_purchase_refund:' .. tostring(data.shopId), paymentMethod)
                        end
                        LogTattooAction({
                            action      = 'sql_save_failed',
                            actorCharId = charId,
                            actorName   = GetCharacterName(source),
                            details     = { shopId = data.shopId, tattooKey = data.tattooKey, price = price, refunded = price > 0, refundOk = refundOk },
                        })
                        local refundMsg = (price > 0) and (refundOk and ', ödemen iade edildi.' or ', ödemen iade EDİLEMEDİ — bir admine bildir.') or ''
                        SendChatMessage(source, 'error', 'Kaydedilemedi' .. refundMsg)
                        return
                    end

                    LogTattooPurchase(charId, entry.id, entry.tattooKey, data.shopId, price, paymentMethod, GetPlayerLicense(source))

                    ApplyCharacterTattoos(source)
                    SendChatMessage(source, 'success', price > 0
                        and ('Dövme yapıldı! $%d düşüldü.'):format(price)
                        or  'Dövme eklendi.')

                    if not isAdminPurchase then
                        DestroyTattooSession(source)
                    end
                end)
            end

            if Config.AllowMultipleTattoosSameZone then
                proceedWithLimits()
            else
                CountTattoosInZone(charId, entry.bodyZone, function(zoneCount)
                    if zoneCount > 0 then
                        SendChatMessage(source, 'error', 'Bu bölgede zaten bir dövmen var.')
                        return
                    end
                    proceedWithLimits()
                end)
            end
        end)
    end)
end)

-- ── Kaldırma ─────────────────────────────────────────────────────────────────

RegisterNetEvent('x_tattoo:server:removeTattoo', function(data)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end
    if type(data) ~= 'table' or not data.characterTattooId then
        SendChatMessage(source, 'error', 'Geçersiz veri.')
        return
    end

    local sessOk, sessResult = ValidateTattooSession(source, data.sessionId, data.shopId)
    if not sessOk then
        SendChatMessage(source, 'error', 'Dövmeci oturumu geçersiz. Mağazayı yeniden aç.')
        return
    end

    local paymentMethod = ResolvePaymentMethod(data.paymentMethod)
    local price = Config.TattooRemovalPrice or 0

    if price > 0 then
        local balance = GetBalance(charId, paymentMethod)
        if balance < price then
            SendChatMessage(source, 'error', ('Yetersiz bakiye. Gerekli: $%d'):format(price))
            return
        end
    end

    RemoveCharacterTattoo(charId, data.characterTattooId, function(ok, removedOrErr)
        if not ok then
            SendChatMessage(source, 'error', 'Dövme bulunamadı.')
            return
        end

        if price > 0 then
            local deducted = RemoveMoney(charId, price, 'tattoo_removal:' .. removedOrErr.id, paymentMethod)
            if not deducted then
                SendChatMessage(source, 'error', 'Ödeme işlemi başarısız.')
                return
            end
        end

        LogTattooRemoval(charId, 'single', removedOrErr.id, removedOrErr.bodyZone, 1, price, paymentMethod, GetPlayerLicense(source))
        ApplyCharacterTattoos(source)
        SendChatMessage(source, 'success', price > 0 and ('Dövme kaldırıldı. $%d düşüldü.'):format(price) or 'Dövme kaldırıldı.')
    end)
end)

RegisterNetEvent('x_tattoo:server:removeTattooByZone', function(data)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end
    if type(data) ~= 'table' or not data.bodyZone then
        SendChatMessage(source, 'error', 'Geçersiz veri.')
        return
    end

    local sessOk = ValidateTattooSession(source, data.sessionId, data.shopId)
    if not sessOk then
        SendChatMessage(source, 'error', 'Dövmeci oturumu geçersiz. Mağazayı yeniden aç.')
        return
    end

    local paymentMethod = ResolvePaymentMethod(data.paymentMethod)
    local price = Config.TattooRemovalPriceByZone or 0

    if price > 0 then
        local balance = GetBalance(charId, paymentMethod)
        if balance < price then
            SendChatMessage(source, 'error', ('Yetersiz bakiye. Gerekli: $%d'):format(price))
            return
        end
    end

    RemoveTattoosByZone(charId, data.bodyZone, function(ok, removedCount)
        if removedCount == 0 then
            SendChatMessage(source, 'error', 'Bu bölgede kaldırılacak dövme yok.')
            return
        end

        if price > 0 then
            local deducted = RemoveMoney(charId, price, 'tattoo_removal_zone:' .. data.bodyZone, paymentMethod)
            if not deducted then
                SendChatMessage(source, 'error', 'Ödeme işlemi başarısız.')
                return
            end
        end

        LogTattooRemoval(charId, 'zone', nil, data.bodyZone, removedCount, price, paymentMethod, GetPlayerLicense(source))
        ApplyCharacterTattoos(source)
        SendChatMessage(source, 'success', price > 0 and ('%d dövme kaldırıldı. $%d düşüldü.'):format(removedCount, price) or ('%d dövme kaldırıldı.'):format(removedCount))
    end)
end)

RegisterNetEvent('x_tattoo:server:removeAllTattoos', function(data)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end
    data = data or {}

    if not Config.AllowPlayerRemoveAll then
        SendChatMessage(source, 'error', 'Bu işlem sadece admin tarafından yapılabilir.')
        return
    end

    local sessOk = ValidateTattooSession(source, data.sessionId, data.shopId)
    if not sessOk then
        SendChatMessage(source, 'error', 'Dövmeci oturumu geçersiz. Mağazayı yeniden aç.')
        return
    end

    local paymentMethod = ResolvePaymentMethod(data.paymentMethod)
    local price = Config.RemoveAllPrice or 0

    if price > 0 then
        local balance = GetBalance(charId, paymentMethod)
        if balance < price then
            SendChatMessage(source, 'error', ('Yetersiz bakiye. Gerekli: $%d'):format(price))
            return
        end
    end

    ClearAllCharacterTattoos(charId, function(ok, removedCount)
        if removedCount == 0 then
            SendChatMessage(source, 'error', 'Kaldırılacak dövmen yok.')
            return
        end

        if price > 0 then
            local deducted = RemoveMoney(charId, price, 'tattoo_removal_all', paymentMethod)
            if not deducted then
                SendChatMessage(source, 'error', 'Ödeme işlemi başarısız.')
                return
            end
        end

        LogTattooRemoval(charId, 'all', nil, nil, removedCount, price, paymentMethod, GetPlayerLicense(source))
        ApplyCharacterTattoos(source)
        SendChatMessage(source, 'success', ('Tüm dövmelerin (%d) kaldırıldı.%s'):format(removedCount, price > 0 and (' $%d düşüldü.'):format(price) or ''))
    end)
end)
