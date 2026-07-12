-- x_barber - Mağaza lokasyonları, shop access ve session sistemi
-- (Ayrı bir sessions.lua dosyası yok — session, "shop erişimi" kavramının
-- bir parçası olduğu için burada tutuluyor.)

-- ── Aktif mağaza listesi (statik + DB) ───────────────────────────────────────
-- /berbernokta ile eklenen noktalar isDynamic=true taşır (statik Config.Shops
-- girdileri taşımaz) — client bu bayrağa göre sadece dinamik noktalara blip
-- koyar. Statik + dinamik hepsi AYNI ActiveShops listesinde, aynı E-tuşu
-- yakınlık thread'iyle işlenir (clothing'deki gibi ayrı bir Y-tuşu/ikinci
-- per-frame döngüsü YOK — tek liste, tek döngü daha az sürekli maliyet demek).

ActiveShops = {}
for _, shop in ipairs(Config.Shops) do
    ActiveShops[#ActiveShops + 1] = shop
end

local dbShopsLoaded = false
local pendingRequesters = {}  -- [source]=true — 'requestShops' geldiğinde henüz yüklenmemişse kuyruklanır

local function buildZoneDef(row)
    local ok, allowed = pcall(json.decode, row.allowed_categories or '[]')
    return {
        id     = row.shop_id,
        label  = row.label,
        type   = row.shop_type,
        coords = vector3(row.coords_x, row.coords_y, row.coords_z),
        radius = row.radius,
        allowedCategories = (ok and type(allowed) == 'table' and #allowed > 0) and allowed or GetAllCategoryKeys(),
        isDynamic = true,
    }
end

-- Bir satırın işlenmesi (buildZoneDef -> vector3 vb.) hata FIRLATIRSA (ör.
-- bozuk/NULL bir kolon) eskiden TÜM yükleme callback'i orada patlayıp
-- dbShopsLoaded SONSUZA KADAR false kalıyordu — bu da restart sonrası TÜM
-- oyuncuların berber blip'lerinin sessizce kaybolmasına yol açan asıl
-- sebepti (tek satır hatası bütün sistemi kilitliyordu). Artık her satır
-- kendi pcall'ında; biri patlarsa sadece o satır atlanır.
local function loadDbShops()
    MySQL.query('SELECT * FROM barber_shop_zones WHERE is_active = 1', {}, function(rows)
        print(('[x_barber][DEBUG] loadDbShops: DB\'den %d satır döndü'):format(#(rows or {})))
        for _, row in ipairs(rows or {}) do
            local ok, defOrErr = pcall(buildZoneDef, row)
            if ok then
                local def = defOrErr
                print(('[x_barber][DEBUG] loadDbShops row -> id=%s label=%s isDynamic=%s'):format(
                    tostring(def.id), tostring(def.label), tostring(def.isDynamic)
                ))
                ActiveShops[#ActiveShops + 1] = def
            else
                print(('^1[x_barber] UYARI: bozuk dinamik berber noktası satırı atlandı (shop_id=%s): %s^0')
                    :format(tostring(row.shop_id), tostring(defOrErr)))
            end
        end
        dbShopsLoaded = true
        print(('[x_barber][DEBUG] loadDbShops: broadcast ediliyor, ActiveShops toplam=%d'):format(#ActiveShops))
        TriggerClientEvent('x_barber:client:syncShops', -1, ActiveShops)
        -- 'requestShops' bu yükleme bitmeden önce gelip kuyruğa alınmış
        -- oyunculara da AYRICA gönder (yukarıdaki -1 broadcast onları zaten
        -- kapsıyor olabilir ama tekilinde göndermek zararsız, garanti eder).
        for src in pairs(pendingRequesters) do
            TriggerClientEvent('x_barber:client:syncShops', src, ActiveShops)
        end
        pendingRequesters = {}
    end)
end

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    loadDbShops()
end)

-- Karakter yüklendiğinde de senkronize et (x_clothing'deki PlayerLoaded
-- push'unun aynısı — ekstra bir güvenlik ağı, tek başına -1 broadcast'e
-- güvenmek yerine).
AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src = player.PlayerData.source
    if not dbShopsLoaded then
        pendingRequesters[src] = true
        return
    end
    TriggerClientEvent('x_barber:client:syncShops', src, ActiveShops)
end)

RegisterNetEvent('x_barber:server:requestShops', function()
    local src = source
    if not dbShopsLoaded then
        -- Henüz yükleniyor — kuyruğa al, yükleme bitince (loadDbShops)
        -- kendisine AYRICA gönderilecek. Artık sessizce kaybolmuyor.
        pendingRequesters[src] = true
        return
    end
    TriggerClientEvent('x_barber:client:syncShops', src, ActiveShops)
end)

function GetShopDef(shopId)
    for _, shop in ipairs(ActiveShops) do
        if shop.id == shopId then return shop end
    end
    return nil
end

local function injectZone(def)
    for i = #ActiveShops, 1, -1 do
        if ActiveShops[i].id == def.id then
            table.remove(ActiveShops, i)
            break
        end
    end
    ActiveShops[#ActiveShops + 1] = def
end

local function ejectZone(shopId)
    for i = #ActiveShops, 1, -1 do
        if ActiveShops[i].id == shopId then
            table.remove(ActiveShops, i)
            break
        end
    end
end

-- ── /berbernokta — dinamik berber noktası oluştur/sil (admin) ────────────────
-- Kalıcılık zaten hazırdı (barber_shop_zones tablosu + loadDbShops() en
-- baştan beri vardı) — burada eksik olan sadece oluşturma/silme komutuydu.

RegisterCommand('berbernokta', function(source, args)
    if not HasAdminPermission(source, 'abarber') then
        SendChatMessage(source, 'error', 'Bu komutu kullanma yetkin yok.')
        return
    end

    local sub = (args[1] or ''):lower()
    -- Hem ASCII 'olustur' hem UTF-8 'oluştur' kabul edilir (\197\159 = ş)
    local isCreate = (sub == 'olustur') or (sub == 'olu\197\159tur')

    if isCreate then
        local name = (#args > 1)
            and table.concat(args, ' ', 2):match('^%s*(.-)%s*$')
            or  'Berber Noktası'

        local ped    = GetPlayerPed(source)
        local coords = GetEntityCoords(ped)
        local shopId = ('dynamic_%d'):format(math.floor(GetGameTimer()))

        -- allowed_categories kolonu bilerek atlanıyor (DEFAULT NULL kalır) —
        -- loadDbShops() zaten NULL/boş durumunu "tüm kategoriler" olarak
        -- yorumluyor, params dizisine sondan nil koymak (Lua'da # operatörü
        -- bu durumda tanımsız) parametre sayısını kaydırma riski taşır.
        MySQL.insert(
            'INSERT INTO barber_shop_zones (shop_id, label, shop_type, coords_x, coords_y, coords_z, radius, is_active) VALUES (?,?,?,?,?,?,?,1)',
            { shopId, name, 'regular', coords.x, coords.y, coords.z, 3.0 },
            function(insertId)
                if not insertId then
                    SendChatMessage(source, 'error', 'Nokta kaydedilemedi (DB hatası).')
                    return
                end
                local def = {
                    id     = shopId,
                    label  = name,
                    type   = 'regular',
                    coords = coords,
                    radius = 3.0,
                    allowedCategories = GetAllCategoryKeys(),
                    isDynamic = true,
                }
                injectZone(def)
                TriggerClientEvent('x_barber:client:addShop', -1, def)
                SendChatMessage(source, 'success', ('"%s" berber noktası oluşturuldu. ID: %s'):format(name, shopId))
                LogBarberAction({
                    action      = 'berber_zone_created',
                    actorCharId = GetCharacterId(source),
                    actorName   = GetCharacterName(source),
                    details     = { shopId = shopId, name = name },
                })
            end
        )

    elseif sub == 'sil' then
        local shopId = args[2]
        if not shopId then
            SendChatMessage(source, 'error', 'Kullanım: /berbernokta sil [id]')
            return
        end

        MySQL.execute(
            'UPDATE barber_shop_zones SET is_active = 0 WHERE shop_id = ?',
            { shopId },
            function(affected)
                if not affected or affected < 1 then
                    SendChatMessage(source, 'error', 'Nokta bulunamadı: ' .. shopId)
                    return
                end
                ejectZone(shopId)
                TriggerClientEvent('x_barber:client:removeShop', -1, shopId)
                SendChatMessage(source, 'success', 'Berber noktası silindi: ' .. shopId)
                LogBarberAction({
                    action      = 'berber_zone_removed',
                    actorCharId = GetCharacterId(source),
                    actorName   = GetCharacterName(source),
                    details     = { shopId = shopId },
                })
            end
        )

    else
        SendChatMessage(source, 'error', 'Kullanım:  /berbernokta oluştur [isim]  |  /berbernokta sil [id]')
    end
end, false)

function ShopAllowsCategory(shopId, categoryKey)
    local shop = GetShopDef(shopId)
    if not shop then return false end
    for _, key in ipairs(shop.allowedCategories or {}) do
        if key == categoryKey then return true end
    end
    return false
end

-- Açılış anında mağaza marker'ının kendi radius'u kullanılır (sıkı).
local function isNearShopForOpen(source, shopId)
    local shop = GetShopDef(shopId)
    if not shop then return false end
    local coords = GetEntityCoords(GetPlayerPed(source))
    return #(coords - shop.coords) <= (shop.radius or 2.0)
end

-- Satın alma anında daha toleranslı genel mesafe kullanılır (editör sırasında
-- kamera/freeze ile küçük sapmalar normal kabul edilir).
local function isNearShopForPurchase(source, shopId)
    local shop = GetShopDef(shopId)
    if not shop then return false end
    local coords = GetEntityCoords(GetPlayerPed(source))
    return #(coords - shop.coords) <= Config.ShopPurchaseDistance
end

-- ── Session sistemi ──────────────────────────────────────────────────────────
-- Artık x_core'un genel session store'una yönlenen ince bir sarmalayıcı
-- ('x_barber' resourceName'i ile namespace'lenir, x_clothing'in kendi
-- oturumlarıyla çakışmaz). Çağrı yerleri değişmedi.

-- skipDistanceCheck: sadece /tesberber gibi admin test girişleri için true
-- geçilir — normal mağaza ziyaretlerinde her zaman nil/false olmalı.
function CreateBarberSession(source, shopId, charId, allowedCategories, skipDistanceCheck)
    return exports['x_core']:CreateSession('x_barber', source, {
        shopId            = shopId,
        charId            = charId,
        allowedCategories = allowedCategories,
        skipDistanceCheck = skipDistanceCheck or false,
    })
end

-- ValidateBarberSession(source, sessionId, shopId) -> ok, sessionOrReason
function ValidateBarberSession(source, sessionId, shopId)
    return exports['x_core']:ValidateSession('x_barber', source, sessionId, function(meta)
        return not shopId or meta.shopId == shopId
    end, Config.SessionTimeoutSeconds)
end

function DestroyBarberSession(source)
    exports['x_core']:DestroySession('x_barber', source)
end

-- ── Mağaza aç ─────────────────────────────────────────────────────────────────

-- Hem requestOpenShop event'i hem OpenBarberShop export'u (main.lua) bunu çağırır.
function DoOpenBarberShop(source, shopId)
    local charId = GetCharacterId(source)
    if not charId then return end

    local shopDef = GetShopDef(shopId)
    if not shopDef then
        SendChatMessage(source, 'error', 'Geçersiz mağaza.')
        return
    end

    if not isNearShopForOpen(source, shopId) then
        SendChatMessage(source, 'error', 'Mağazaya yeterince yakın değilsin.')
        return
    end

    LoadCharacterBarber(charId, function(barberState)
        local balance = GetBalance(charId)
        local prices  = {}
        for _, key in ipairs(shopDef.allowedCategories) do
            prices[key] = GetFinalPrice(key, shopDef.type)
        end

        local sessionId = CreateBarberSession(source, shopId, charId, shopDef.allowedCategories)

        TriggerClientEvent('x_barber:client:openShop', source, {
            shopId      = shopDef.id,
            shopLabel   = shopDef.label,
            shopType    = shopDef.type,
            categories  = shopDef.allowedCategories,
            prices      = prices,
            barberState = barberState,
            balance     = balance,
            sessionId   = sessionId,
        })

        LogBarberAction({
            action      = 'barber_shop_opened',
            actorCharId = charId,
            actorName   = GetCharacterName(source),
            details     = { shopId = shopId },
        })
    end)
end

-- /tesberber komutu bunu çağırır: gerçek bir mağazanın kategori/fiyat/tipini
-- kullanarak (tam gerçek satın alma akışını test edebilmek için) ama mesafe
-- şartı OLMADAN editörü açar. Admin'in bulunduğu yerden fark etmeksizin
-- çalışır.
function DoOpenTestBarberShop(source)
    local charId = GetCharacterId(source)
    if not charId then return end

    local shopDef = ActiveShops[1]
    if not shopDef then
        SendChatMessage(source, 'error', 'Test edilecek tanımlı bir mağaza bulunamadı (Config.Shops boş).')
        return
    end

    LoadCharacterBarber(charId, function(barberState)
        local balance = GetBalance(charId)
        local prices  = {}
        for _, key in ipairs(shopDef.allowedCategories) do
            prices[key] = GetFinalPrice(key, shopDef.type)
        end

        -- skipDistanceCheck = true -> purchase anında mesafe kontrolü atlanır
        local sessionId = CreateBarberSession(source, shopDef.id, charId, shopDef.allowedCategories, true)

        TriggerClientEvent('x_barber:client:openShop', source, {
            shopId            = shopDef.id,
            shopLabel         = shopDef.label .. ' [TEST]',
            shopType          = shopDef.type,
            categories        = shopDef.allowedCategories,
            prices            = prices,
            barberState       = barberState,
            balance           = balance,
            sessionId         = sessionId,
            skipDistanceCheck = true,
        })

        LogBarberAction({
            action      = 'barber_shop_opened',
            actorCharId = charId,
            actorName   = GetCharacterName(source),
            details     = { shopId = shopDef.id, via = 'tesberber' },
        })
    end)
end

RegisterNetEvent('x_barber:server:requestOpenShop', function(shopId)
    DoOpenBarberShop(source, shopId)
end)

RegisterNetEvent('x_barber:server:closeShop', function()
    DestroyBarberSession(source)
end)

-- Fallback/spawn-restore: client'ın kendi isteğiyle son onaylı state'i ister.
RegisterNetEvent('x_barber:server:requestCurrentBarber', function()
    local src = source
    if not IsPlayerLoaded(src) then return end
    ApplySavedBarber(src)
end)

-- ── Satın alma ───────────────────────────────────────────────────────────────

local purchaseCooldowns = {}  -- [source] = lastPurchaseTime

RegisterNetEvent('x_barber:server:purchaseBarber', function(data)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end

    -- ── Anti-spam ──────────────────────────────────────────────────────────────
    local now = GetGameTimer()
    if purchaseCooldowns[source] and (now - purchaseCooldowns[source]) < (Config.PurchaseCooldown * 1000) then
        SendChatMessage(source, 'error', 'Çok hızlı işlem yapıyorsun.')
        LogBarberAction({
            action      = 'exploit_attempt',
            actorCharId = charId,
            actorName   = GetCharacterName(source),
            details     = { reason = 'purchase_spam' },
        })
        return
    end
    purchaseCooldowns[source] = now

    if type(data) ~= 'table' or not data.shopId or type(data.barberState) ~= 'table' then
        SendChatMessage(source, 'error', 'Geçersiz veri.')
        return
    end

    local isAdminPurchase = (data.shopId == 'admin')
    local sessionData = nil

    -- ── Session doğrulama (admin hariç) ──────────────────────────────────────────
    if not isAdminPurchase then
        local sessOk, sessResult = ValidateBarberSession(source, data.sessionId, data.shopId)
        if not sessOk then
            SendChatMessage(source, 'error', 'Berber oturumu geçersiz. Mağazayı yeniden aç.')
            LogBarberAction({
                action      = 'session_invalid',
                actorCharId = charId,
                actorName   = GetCharacterName(source),
                details     = { reason = sessResult, shopId = data.shopId },
            })
            return
        end
        sessionData = sessResult
    end

    local shopDef = isAdminPurchase and nil or GetShopDef(data.shopId)
    if not isAdminPurchase then
        if not shopDef then
            SendChatMessage(source, 'error', 'Geçersiz mağaza.')
            return
        end
        local skipDistance = sessionData and sessionData.skipDistanceCheck
        if Config.RequireShopDistanceForPurchase and not skipDistance and not isNearShopForPurchase(source, data.shopId) then
            SendChatMessage(source, 'error', 'Mağazaya yeterince yakın değilsin.')
            LogBarberAction({
                action      = 'exploit_attempt',
                actorCharId = charId,
                actorName   = GetCharacterName(source),
                details     = { reason = 'not_near_shop', shopId = data.shopId },
            })
            return
        end
    end

    local isAdmin = HasAdminPermission(source, 'sethair') or HasAdminPermission(source, 'setbeard')

    LoadCharacterBarber(charId, function(savedState)
        -- ── Kategori/blacklist kontrolü: sadece DEĞİŞEN alanlar kontrol edilir ──
        local reject = nil
        for _, cat in ipairs(Categories) do
            local field   = cat.field
            local newVal  = data.barberState[field]
            local oldVal  = savedState[field]
            if newVal ~= nil and newVal ~= oldVal then
                if not isAdminPurchase and not isAdmin then
                    if not ShopAllowsCategory(data.shopId, cat.key) then
                        reject = ('Mağaza "%s" kategorisini satmıyor.'):format(cat.label)
                        break
                    end
                end
                local blEntry = IsBarberValueBlacklisted(cat.key, newVal)
                if blEntry and not isAdmin then
                    reject = ('Yasaklı değer: %s (%s)'):format(cat.label, blEntry.reason or 'sebep belirtilmedi')
                    LogBarberAction({
                        action      = 'blacklist_rejected',
                        actorCharId = charId,
                        actorName   = GetCharacterName(source),
                        details     = { category = cat.key, value = newVal },
                    })
                    break
                end
            end
        end

        if reject then
            SendChatMessage(source, 'error', reject)
            return
        end

        -- ── Doğrula/sanitize (eksik alanlar saved state'ten doldurulur) ─────────
        local merged = {}
        for k, v in pairs(savedState) do merged[k] = v end
        for k, v in pairs(data.barberState) do
            if v ~= nil then merged[k] = v end
        end

        -- ── Fiyat hesapla ────────────────────────────────────────────────────────
        local totalCost, changedFields = 0, {}
        if not isAdminPurchase then
            totalCost, changedFields = CalculateBarberPrice(shopDef.type, savedState, merged)
        end

        -- ── Bakiye kontrolü + para düş ───────────────────────────────────────────
        if totalCost > 0 then
            local balance = GetBalance(charId)
            if balance < totalCost then
                SendChatMessage(source, 'error', ('Yetersiz bakiye. Gerekli: $%d'):format(totalCost))
                return
            end
            local deducted = (Config.PaymentAccount == 'cash')
                and RemoveCash(charId, totalCost, 'barber_purchase:' .. data.shopId)
                or  RemoveBankMoney(charId, totalCost, 'barber_purchase:' .. data.shopId)
            if not deducted then
                SendChatMessage(source, 'error', 'Ödeme işlemi başarısız.')
                return
            end
        end

        -- ── SQL'e kaydet ─────────────────────────────────────────────────────────
        SaveCharacterBarber(charId, merged, {
            source      = isAdminPurchase and 'admin' or 'barber_shop',
            reason      = 'shop_purchase',
            actorSource = source,
            price       = totalCost,
            shopId      = data.shopId,
        }, function(ok, savedNew)
            if not ok then
                -- Para iadesi (transaction-safe rollback) — hangi hesaptan düşüldüyse oraya iade.
                -- Cash artık money_cash eşyası olduğu için iade BAŞARISIZ/KISMİ
                -- olabilir (envanter dolu) — eskiden (sanal ledger) bu asla
                -- olmuyordu, bu yüzden dönüş değeri artık kontrol edilip loglanır.
                local refundOk, refundAdded = true, totalCost
                if totalCost > 0 then
                    if Config.PaymentAccount == 'cash' then
                        refundOk, refundAdded = AddCash(charId, totalCost, 'barber_purchase_refund:' .. data.shopId)
                    else
                        refundOk = AddBankMoney(charId, totalCost, 'barber_purchase_refund:' .. data.shopId)
                        refundAdded = totalCost
                    end
                end
                LogBarberAction({
                    action      = 'sql_save_failed',
                    actorCharId = charId,
                    actorName   = GetCharacterName(source),
                    details     = { shopId = data.shopId, totalCost = totalCost, refunded = totalCost > 0,
                        refundOk = refundOk, refundAdded = tonumber(refundAdded) or 0 },
                })
                if totalCost > 0 and not refundOk then
                    print(('^1[x_barber] UYARI: iade başarısız/kısmi — charId=%s totalCost=%d refundAdded=%s^0')
                        :format(tostring(charId), totalCost, tostring(refundAdded)))
                end
                local refundMsg = ''
                if totalCost > 0 then
                    refundMsg = refundOk and ', ödemen iade edildi.'
                        or ', ödemen iade EDİLEMEDİ (envanterin dolu olabilir) — bir admine bildir.'
                end
                SendChatMessage(source, 'error', 'Kaydedilemedi' .. refundMsg)
                return
            end

            if totalCost > 0 then
                MySQL.insert(
                    'INSERT INTO barber_purchases (character_id, shop_id, changed_fields, price) VALUES (?,?,?,?)',
                    { charId, data.shopId, json.encode(changedFields), totalCost }
                )
            end

            TriggerClientEvent('x_barber:client:applyFinalBarber', source, savedNew)
            SendChatMessage(source, 'success', totalCost > 0
                and ('İşlem tamamlandı! $%d düşüldü.'):format(totalCost)
                or  'Saç/sakal güncellendi.')

            if not isAdminPurchase then
                DestroyBarberSession(source)
            end

            LogBarberAction({
                action      = 'barber_purchase_saved',
                actorCharId = charId,
                actorName   = GetCharacterName(source),
                details     = { shopId = data.shopId, totalCost = totalCost, itemCount = #changedFields },
            })
        end)
    end)
end)
