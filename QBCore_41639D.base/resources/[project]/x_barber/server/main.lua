-- x_barber - Server main
-- Spawn restore burada TETİKLENMEZ (client henüz multichar/spawn akışında
-- olabilir) — sadece cache pre-warm yapılır. Asıl uygulama client'ın kendi
-- isteğiyle olur (bkz. client/barber.lua + x_barber:server:requestCurrentBarber).
-- Bu, x_clothing'de "spawn flash" bug'ından sonra benimsenen aynı desendir.

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local charId = player.PlayerData.citizenid
    if not charId then return end
    LoadCharacterBarber(charId, function() end)
end)

-- ── Resource restart re-apply ─────────────────────────────────────────────────
-- x_barber restart olduğunda online oyuncuların saç/sakal'ı kaybolmasın diye
-- SQL'den tekrar gönderilir.

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    SetTimeout(2000, function()
        local ok, QBCore = pcall(function() return exports['qb-core']:GetCoreObject() end)
        if not ok or not QBCore then return end

        for _, player in pairs(QBCore.Functions.GetPlayers()) do
            local src    = tonumber(player)
            local Player = QBCore.Functions.GetPlayer(src)
            if Player then
                local charId = Player.PlayerData.citizenid
                if charId then
                    local capturedSrc = src
                    LoadCharacterBarber(charId, function(state)
                        if state and GetPlayerName(capturedSrc) then
                            TriggerClientEvent('x_barber:client:applyFinalBarber', capturedSrc, state)
                        end
                    end)
                end
            end
        end
    end)
end)

-- ── Exportlar ─────────────────────────────────────────────────────────────────

exports('CreateDefaultBarberForCharacter', CreateDefaultBarberForCharacter)
exports('LoadCharacterBarber',             LoadCharacterBarber)
exports('SaveCharacterBarber',             SaveCharacterBarber)
exports('ApplySavedBarber',                ApplySavedBarber)
exports('GetCurrentBarber',                GetCurrentBarber)
exports('RestoreLastValidBarber',          RestoreLastValidBarber)
exports('ResetCharacterBarber',            ResetCharacterBarber)
exports('CalculateBarberPrice',            CalculateBarberPrice)
exports('IsBarberValueBlacklisted',        IsBarberValueBlacklisted)

exports('OpenBarberShop', function(source, shopId)
    DoOpenBarberShop(source, shopId)
end)
