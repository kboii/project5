-- x_tattoo - Server main
-- Boot: katalog SQL'den yüklenir (shops.lua kendi onResourceStart'ında
-- shop zone'larını ayrıca yükler). Spawn restore burada TETİKLENMEZ (client
-- henüz multichar/spawn akışında olabilir) — sadece cache pre-warm yapılır.
-- Asıl uygulama client'ın kendi isteğiyle olur (bkz. client/tattoo.lua +
-- x_tattoo:server:requestCurrentTattoos) — x_barber'daki "spawn flash"
-- bug'ından sonra benimsenen aynı desen.

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    LoadTattooCatalog()
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local charId = player.PlayerData.citizenid
    if not charId then return end
    LoadCharacterTattoos(charId, function() end)
end)

-- ── Resource restart re-apply ─────────────────────────────────────────────────
-- x_tattoo restart olduğunda online oyuncuların dövmeleri client tarafında
-- da sıfırlanır (client script'i de yeniden yüklenir) — SQL'den tekrar
-- gönderilmezse decoration'lar boş kalır.

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    SetTimeout(2000, function()
        local ok, QBCore = pcall(function() return exports['qb-core']:GetCoreObject() end)
        if not ok or not QBCore then return end

        for _, player in pairs(QBCore.Functions.GetPlayers()) do
            local src = tonumber(player)
            local Player = QBCore.Functions.GetPlayer(src)
            if Player then
                local charId = Player.PlayerData.citizenid
                if charId then
                    local capturedSrc = src
                    LoadCharacterTattoos(charId, function(list)
                        if GetPlayerName(capturedSrc) then
                            TriggerClientEvent('x_tattoo:client:applyFinalTattoos', capturedSrc, list)
                        end
                    end)
                end
            end
        end
    end)
end)

-- ── Exportlar ─────────────────────────────────────────────────────────────────

exports('OpenTattooShop', function(source, shopId)
    DoOpenTattooShop(source, shopId)
end)

exports('GetTattooCatalog', function(shopId, cb)
    -- shopId şu an filtreleme için kullanılmıyor (tüm shop'lar aynı katalogu
    -- paylaşıyor) — imza ileride shop-özel katalog ihtiyacı çıkarsa genişler.
    cb(GetFullCatalog())
end)

exports('GetCharacterTattoos', function(characterId, cb)
    LoadCharacterTattoos(characterId, cb)
end)

exports('ApplyCharacterTattoos', function(source)
    ApplyCharacterTattoos(source)
end)

exports('RefreshTattooAppearance', function(source)
    ApplyCharacterTattoos(source)
end)

exports('PurchaseTattoo', function(source, tattooKey, shopId, paymentMethod)
    TriggerEvent('x_tattoo:server:purchaseTattoo', { tattooKey = tattooKey, shopId = shopId, paymentMethod = paymentMethod })
end)

exports('RemoveTattoo', function(source, characterTattooId, paymentMethod)
    local charId = GetCharacterId(source)
    if not charId then return end
    RemoveCharacterTattoo(charId, characterTattooId, function(ok, removedOrErr)
        if ok then ApplyCharacterTattoos(source) end
    end)
end)

exports('RemoveTattooByZone', function(source, bodyZone, paymentMethod)
    local charId = GetCharacterId(source)
    if not charId then return end
    RemoveTattoosByZone(charId, bodyZone, function(ok)
        if ok then ApplyCharacterTattoos(source) end
    end)
end)

exports('AdminAddTattoo', function(characterId, tattooKey, adminSource, reason, cb)
    if not reason or reason == '' then if cb then cb(false, 'reason_required') end return end
    local entry = GetTattooByKey(tattooKey)
    if not entry then if cb then cb(false, 'invalid_tattoo') end return end

    AddCharacterTattoo(characterId, entry, { source = 'admin', actorSource = adminSource }, function(ok, item)
        if ok then
            LogAdminTattooAction('admin_add_tattoo', GetPlayerLicense(adminSource), GetCharacterId(adminSource), GetCharacterName(adminSource), characterId, entry.id, reason)
        end
        if cb then cb(ok, item) end
    end)
end)

exports('AdminRemoveTattoo', function(characterId, characterTattooId, adminSource, reason, cb)
    if not reason or reason == '' then if cb then cb(false, 'reason_required') end return end
    RemoveCharacterTattoo(characterId, characterTattooId, function(ok, removedOrErr)
        if ok then
            LogAdminTattooAction('admin_remove_tattoo', GetPlayerLicense(adminSource), GetCharacterId(adminSource), GetCharacterName(adminSource), characterId, removedOrErr.tattooId, reason)
        end
        if cb then cb(ok, removedOrErr) end
    end)
end)

exports('AdminClearAllTattoos', function(characterId, adminSource, reason, cb)
    if not reason or reason == '' then if cb then cb(false, 'reason_required') end return end
    ClearAllCharacterTattoos(characterId, function(ok, removedCount)
        if ok then
            LogAdminTattooAction('admin_clear_all_tattoos', GetPlayerLicense(adminSource), GetCharacterId(adminSource), GetCharacterName(adminSource), characterId, nil, reason, { removedCount = removedCount })
        end
        if cb then cb(ok, removedCount) end
    end)
end)

if Config.Debug then
    print('[x_tattoo] hazır.')
end
