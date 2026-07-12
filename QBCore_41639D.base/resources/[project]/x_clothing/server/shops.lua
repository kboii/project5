-- x_clothing - Shop access validation and purchase processing

local purchaseCooldowns = {}  -- [source] = lastPurchaseTime (anti-spam)

-- ── Helpers ───────────────────────────────────────────────────────────────────

local function getPlayerCoords(source)
    return GetEntityCoords(GetPlayerPed(source))
end

local function isNearShop(source, shopId)
    local shopDef = GetShopDef(shopId)
    if not shopDef then return false end
    local dist = #(getPlayerCoords(source) - vector3(shopDef.coords.x, shopDef.coords.y, shopDef.coords.z))
    return dist <= Config.ShopPurchaseRadius
end

-- ── Open shop ─────────────────────────────────────────────────────────────────
-- Validates proximity, loads player state, creates session token, opens UI.

RegisterNetEvent('x_clothing:server:requestOpenShop', function(shopId)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end

    local shopDef = GetShopDef(shopId)
    if not shopDef then
        SendErrorMessage(source, 'Geçersiz mağaza.')
        return
    end

    if not isNearShop(source, shopId) then
        SendErrorMessage(source, 'Mağazaya yeterince yakın değilsin.')
        return
    end

    LoadCharacterClothing(charId, function(components, props)
        local balance = GetBalance(charId, source)
        local prices  = {}
        for _, cat in ipairs(shopDef.categories) do
            prices[cat] = GetFinalPrice(cat, shopDef.type)
        end

        local sessionId = CreateShopSession(source, shopId, charId)

        GetCharacterOutfits(charId, function(outfits)
            TriggerClientEvent('x_clothing:client:openShop', source, {
                shopId     = shopDef.id,
                shopLabel  = shopDef.label,
                shopType   = shopDef.type,
                categories = shopDef.categories,
                prices     = prices,
                components = components,
                props      = props,
                balance    = balance,
                outfits    = outfits,
                sessionId  = sessionId,
            })

            LogClothingAction({
                action      = 'shop_opened',
                actorCharId = charId,
                actorName   = GetCharacterName(source),
                details     = { shopId = shopId },
            })
        end)
    end)
end)

-- ── Purchase clothing ─────────────────────────────────────────────────────────

RegisterNetEvent('x_clothing:server:purchaseClothing', function(data)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end

    -- ── Anti-spam ──────────────────────────────────────────────────────────────
    local now = GetGameTimer()
    if purchaseCooldowns[source] and (now - purchaseCooldowns[source]) < (Config.PurchaseCooldown * 1000) then
        SendErrorMessage(source, 'Çok hızlı işlem yapıyorsun.')
        LogClothingAction({
            action      = 'exploit_attempt',
            actorCharId = charId,
            actorName   = GetCharacterName(source),
            details     = { reason = 'purchase_spam' },
        })
        return
    end
    purchaseCooldowns[source] = now

    if type(data) ~= 'table' or not data.shopId then
        SendErrorMessage(source, 'Geçersiz veri.')
        return
    end

    local isAdminPurchase = (data.shopId == 'admin')

    -- ── Session validation (skip for admin mode) ───────────────────────────────
    if not isAdminPurchase then
        local sessOk, sessErr = ValidateShopSession(source, data.sessionId, data.shopId)
        if not sessOk then
            SendErrorMessage(source, 'Mağaza oturumu geçersiz. Mağazayı yeniden aç.')
            LogClothingAction({
                action      = 'session_invalid',
                actorCharId = charId,
                actorName   = GetCharacterName(source),
                details     = { reason = sessErr, shopId = data.shopId },
            })
            return
        end
    end

    -- ── Shop validation ────────────────────────────────────────────────────────
    local shopDef = isAdminPurchase and nil or GetShopDef(data.shopId)
    if not isAdminPurchase then
        if not shopDef then
            SendErrorMessage(source, 'Geçersiz mağaza.')
            return
        end
        if not isNearShop(source, data.shopId) then
            SendErrorMessage(source, 'Mağazaya yeterince yakın değilsin.')
            LogClothingAction({
                action      = 'exploit_attempt',
                actorCharId = charId,
                actorName   = GetCharacterName(source),
                details     = { reason = 'not_near_shop', shopId = data.shopId },
            })
            return
        end
    end

    local isAdmin = HasAdminPermission(source, 'setclothingcomponent')

    -- ── Build and validate new clothing state ──────────────────────────────────
    LoadCharacterClothing(charId, function(savedComponents, savedProps)
        local selections  = (type(data.selections) == 'table') and data.selections or {}
        local selComps    = (type(selections.components) == 'table') and selections.components or {}
        local selProps    = (type(selections.props)      == 'table') and selections.props      or {}

        local totalCost      = 0
        local purchasedItems = {}
        local newComponents  = {}
        local newProps       = {}
        local reject         = nil

        -- Components
        for slot, compDef in pairs(Components) do
            local sel   = selComps[slot]
            local saved = savedComponents[slot] or Config.DefaultComponents[slot] or {}

            local drawable = sel and tonumber(sel.drawable)
            local texture  = sel and tonumber(sel.texture)
            local palette  = sel and tonumber(sel.palette) or 0

            if drawable == nil then
                newComponents[slot] = saved
            else
                drawable = math.max(0, drawable)
                texture  = math.max(0, texture or 0)

                -- Sadece GERÇEKTEN DEĞİŞEN slot'lar mağaza/blacklist kontrolünden
                -- geçer (x_barber'daki doğru desenin aynısı). Client her zaman
                -- TÜM karakter durumunu gönderir (bkz. GetCurrentClothingState),
                -- bu kontrol "changed"den ÖNCE çalışırsa oyuncunun zaten üzerinde
                -- duran ama bu mağazanın satmadığı bir kategori (ör. mask) hiç
                -- dokunulmamış olsa bile TÜM satın almayı bloke ederdi.
                local changed = (drawable ~= saved.drawable or texture ~= saved.texture)

                if changed and not isAdminPurchase and not isAdmin then
                    if not ShopAllowsCategory(shopDef.type, slot) then
                        reject = ('Mağaza "%s" kategorisi satmıyor.'):format(slot)
                        break
                    end
                    local blEntry = CheckBlacklist(slot, drawable, shopDef.type, false)
                    if blEntry then
                        reject = ('Yasaklı parça: %s (%s)'):format(slot, blEntry.reason)
                        LogClothingAction({
                            action      = 'blacklist_rejected',
                            actorCharId = charId,
                            actorName   = GetCharacterName(source),
                            details     = { slot = slot, drawable = drawable, reason = blEntry.reason },
                        })
                        break
                    end
                end

                local price = 0
                if changed and not isAdminPurchase then
                    price     = GetFinalPrice(slot, shopDef.type)
                    totalCost = totalCost + price
                end

                newComponents[slot] = { drawable = drawable, texture = texture, palette = palette }

                if changed and price > 0 then
                    purchasedItems[#purchasedItems + 1] = {
                        category      = slot,
                        componentType = 'component',
                        componentId   = compDef.componentId,
                        drawable      = drawable,
                        texture       = texture,
                        palette       = palette,
                        price         = price,
                    }
                end
            end
        end

        if reject then SendErrorMessage(source, reject) return end

        -- Props
        for slot, propDef in pairs(Props) do
            local sel   = selProps[slot]
            local saved = savedProps[slot] or Config.DefaultProps[slot] or {}

            local drawable = sel and tonumber(sel.drawable)
            local texture  = sel and tonumber(sel.texture) or 0

            if drawable == nil then
                newProps[slot] = saved
            else
                drawable = math.max(-1, drawable)
                texture  = math.max(0, texture)

                -- bkz. components döngüsündeki aynı not: yalnız DEĞİŞEN prop'lar
                -- mağaza/blacklist kontrolünden geçer.
                local changed = (drawable ~= saved.drawable or texture ~= saved.texture)

                if changed and drawable >= 0 and not isAdminPurchase and not isAdmin then
                    if not ShopAllowsCategory(shopDef.type, slot) then
                        reject = ('Mağaza "%s" kategorisi satmıyor.'):format(slot)
                        break
                    end
                    local blEntry = CheckBlacklist(slot, drawable, shopDef.type, false)
                    if blEntry then
                        reject = ('Yasaklı parça: %s (%s)'):format(slot, blEntry.reason)
                        break
                    end
                end

                local price = 0
                if changed and drawable >= 0 and not isAdminPurchase then
                    price     = GetFinalPrice(slot, shopDef.type)
                    totalCost = totalCost + price
                end

                newProps[slot] = { drawable = drawable, texture = texture }

                if changed and price > 0 then
                    purchasedItems[#purchasedItems + 1] = {
                        category      = slot,
                        componentType = 'prop',
                        propId        = propDef.propId,
                        drawable      = drawable,
                        texture       = texture,
                        price         = price,
                    }
                end
            end
        end

        if reject then SendErrorMessage(source, reject) return end

        -- ── Economy check ──────────────────────────────────────────────────────
        if totalCost > 0 then
            local balance = GetBalance(charId, source)
            if balance < totalCost then
                SendErrorMessage(source, ('Yetersiz bakiye. Gerekli: $%d'):format(totalCost))
                return
            end
        end

        -- ── Deduct money ───────────────────────────────────────────────────────
        if totalCost > 0 then
            local deducted = DeductMoney(charId, totalCost, 'clothing_purchase:' .. (data.shopId or 'admin'), source)
            if not deducted then
                SendErrorMessage(source, 'Ödeme işlemi başarısız.')
                return
            end
        end

        -- ── Save to SQL ────────────────────────────────────────────────────────
        local outfitName = (type(data.outfitName) == 'string' and #data.outfitName > 0) and data.outfitName or nil

        SaveCharacterClothing(charId, newComponents, newProps, {
            source      = isAdminPurchase and 'admin' or 'store_purchase',
            reason      = outfitName or 'shop_purchase',
            actorSource = source,
        }, function(ok, normComps, normProps)
            if not ok then
                -- Refund on SQL failure
                if totalCost > 0 then
                    RefundMoney(charId, totalCost, 'clothing_purchase_refund:' .. (data.shopId or 'admin'), source)
                end
                LogClothingAction({
                    action      = 'sql_save_failed',
                    actorCharId = charId,
                    actorName   = GetCharacterName(source),
                    details     = { shopId = data.shopId, totalCost = totalCost, refunded = totalCost > 0 },
                })
                SendErrorMessage(source, 'Kıyafet kaydedilemedi' .. (totalCost > 0 and ', ödemen iade edildi.' or '.'))
                return
            end

            -- Log purchase items
            LogPurchaseItems(charId, data.shopId or 'admin', purchasedItems)

            -- Save as outfit if name given
            if outfitName then
                SaveOutfit(charId, outfitName, normComps, normProps, {})
            end

            -- Apply to client
            TriggerClientEvent('x_clothing:client:applyFinalClothing', source, normComps, normProps)
            TriggerClientEvent('x_clothing:client:purchaseConfirmed', source, {
                totalCost  = totalCost,
                outfitName = outfitName,
            })

            -- Destroy session after successful purchase
            if not isAdminPurchase then
                DestroyShopSession(source)
            end

            LogClothingAction({
                action      = 'clothing_purchase_saved',
                actorCharId = charId,
                actorName   = GetCharacterName(source),
                details     = {
                    shopId    = data.shopId,
                    totalCost = totalCost,
                    itemCount = #purchasedItems,
                },
            })
        end)
    end)
end)

-- ── Close shop ────────────────────────────────────────────────────────────────

RegisterNetEvent('x_clothing:server:closeShop', function()
    DestroyShopSession(source)
end)

-- ── Cleanup on disconnect ─────────────────────────────────────────────────────

AddEventHandler('playerDropped', function()
    purchaseCooldowns[source] = nil
end)
