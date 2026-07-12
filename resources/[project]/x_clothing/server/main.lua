-- x_clothing - Server main
-- Handles spawn restore, resource-restart re-apply, and outfit event routing.

-- ── Spawn restore ─────────────────────────────────────────────────────────────
-- Clothing is applied by the CLIENT side (requestCurrentClothing at 5s + 8s).
-- The server only warms the cache here so the first client request is instant.

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local charId = player.PlayerData.citizenid
    if not charId then return end
    -- Pre-load into cache; client will request the data when spawn is fully settled.
    LoadCharacterClothing(charId, function() end)
end)

-- ── Resource restart re-apply ─────────────────────────────────────────────────
-- When this resource is started/restarted while players are online, push their
-- stored clothing back to the client so it isn't lost.

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    SetTimeout(2000, function()
        local QBCore = exports['qb-core']:GetCoreObject()
        if not QBCore then return end

        for _, player in pairs(QBCore.Functions.GetPlayers()) do
            local src    = tonumber(player)
            local Player = QBCore.Functions.GetPlayer(src)
            if Player then
                local charId = Player.PlayerData.citizenid
                if charId then
                    local capturedSrc = src
                    LoadCharacterClothing(charId, function(components, props)
                        if components and GetPlayerName(capturedSrc) then
                            TriggerClientEvent('x_clothing:client:applyFinalClothing', capturedSrc, components, props)
                        end
                    end)
                end
            end
        end
    end)
end)

-- ── Client-side clothing request (fallback) ───────────────────────────────────

RegisterNetEvent('x_clothing:server:requestCurrentClothing', function()
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end

    LoadCharacterClothing(charId, function(components, props)
        if components then
            TriggerClientEvent('x_clothing:client:applyFinalClothing', source, components, props)
        end
    end)
end)

-- ── Outfit CRUD events ────────────────────────────────────────────────────────

RegisterNetEvent('x_clothing:server:saveOutfit', function(outfitName)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end

    if type(outfitName) ~= 'string' or #outfitName < 1 or #outfitName > 64 then
        SendErrorMessage(source, 'Geçersiz outfit ismi.')
        return
    end

    GetCurrentClothing(charId, function(components, props)
        SaveOutfit(charId, outfitName, components, props, {}, function(ok, id)
            if ok then
                SendSystemMessage(source, ('Outfit "%s" kaydedildi.'):format(outfitName))
                GetCharacterOutfits(charId, function(outfits)
                    TriggerClientEvent('x_clothing:client:loadOutfits', source, outfits)
                end)
                LogClothingAction({
                    action      = 'outfit_saved',
                    actorCharId = charId,
                    actorName   = GetCharacterName(source),
                    details     = { outfitId = id, name = outfitName },
                })
            else
                SendErrorMessage(source, 'Outfit limit dolu. Önce bir outfit sil.')
            end
        end)
    end)
end)

RegisterNetEvent('x_clothing:server:loadOutfit', function(outfitId)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end

    if Config.RequireWardrobeForOutfitChange and not IsPlayerNearWardrobe(source) then
        SendErrorMessage(source, 'Kıyafet değiştirmek için bir gardırop noktasına git.')
        return
    end

    LoadOutfit(source, tonumber(outfitId), function(ok, name)
        if ok then
            SendSystemMessage(source, ('Outfit "%s" giyildi.'):format(tostring(name)))
            GetCharacterOutfits(charId, function(outfits)
                TriggerClientEvent('x_clothing:client:loadOutfits', source, outfits)
            end)
        else
            SendErrorMessage(source, 'Outfit bulunamadı.')
        end
    end)
end)

RegisterNetEvent('x_clothing:server:deleteOutfit', function(outfitId)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end

    DeleteOutfit(charId, tonumber(outfitId), function(ok)
        if ok then
            SendSystemMessage(source, 'Outfit silindi.')
            GetCharacterOutfits(charId, function(outfits)
                TriggerClientEvent('x_clothing:client:loadOutfits', source, outfits)
            end)
        else
            SendErrorMessage(source, 'Outfit bulunamadı.')
        end
    end)
end)

RegisterNetEvent('x_clothing:server:renameOutfit', function(outfitId, newName)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end

    if type(newName) ~= 'string' or #newName < 1 or #newName > 64 then
        SendErrorMessage(source, 'Geçersiz outfit ismi.')
        return
    end

    RenameOutfit(charId, tonumber(outfitId), newName, function(ok)
        if ok then
            SendSystemMessage(source, ('Outfit "%s" olarak yeniden adlandırıldı.'):format(newName))
            GetCharacterOutfits(charId, function(outfits)
                TriggerClientEvent('x_clothing:client:loadOutfits', source, outfits)
            end)
        else
            SendErrorMessage(source, 'Outfit bulunamadı.')
        end
    end)
end)

RegisterNetEvent('x_clothing:server:toggleFavoriteOutfit', function(outfitId)
    local source = source
    local charId = GetCharacterId(source)
    if not charId then return end

    ToggleOutfitFavorite(charId, tonumber(outfitId), function(ok)
        if ok then
            GetCharacterOutfits(charId, function(outfits)
                TriggerClientEvent('x_clothing:client:loadOutfits', source, outfits)
            end)
        end
    end)
end)

-- ── Exports ───────────────────────────────────────────────────────────────────

exports('ApplySavedClothing',      ApplySavedClothing)
exports('GetCharacterClothing',    GetCurrentClothing)
exports('SaveCharacterClothing',   SaveCharacterClothing)
exports('SaveCharacterClothingFromRawIndices', SaveCharacterClothingFromRawIndices)
exports('LoadCharacterClothing',   LoadCharacterClothing)
exports('ResetCharacterClothing',  ResetCharacterClothing)
exports('RestoreLastValidClothing',RestoreLastValidClothing)
exports('SaveOutfit',              SaveOutfit)
exports('LoadOutfit',              LoadOutfit)
exports('DeleteOutfit',            DeleteOutfit)
exports('RenameOutfit',            RenameOutfit)
exports('GetCharacterOutfits',     GetCharacterOutfits)
exports('IsClothingBlacklisted',   CheckBlacklist)
exports('CalculateClothingPrice',  GetFinalPrice)
exports('CreateShopSession',       CreateShopSession)

exports('OpenClothingShop', function(source, shopId)
    local shopDef = GetShopDef(shopId)
    if not shopDef then return end
    local charId = GetCharacterId(source)
    if not charId then return end

    LoadCharacterClothing(charId, function(components, props)
        local balance  = GetBalance(charId, source)
        local prices   = {}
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
        end)
    end)
end)
