-- x_barber - Client barber apply + spawn restore
-- Zamanlama x_clothing'deki "spawn flash" bug'ı sonrası benimsenen desenle
-- birebir aynı: 2s + 6s, spawn sistemi (project-spawn) sabit noktasını
-- uyguladıktan SONRA. Sunucu tarafı (server/main.lua) burada PUSH yapmaz,
-- sadece cache'i ısıtır — asıl uygulama bu istekle gelir.

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    SetTimeout(2000, function()
        TriggerServerEvent('x_barber:server:requestCurrentBarber')
    end)
    SetTimeout(6000, function()
        TriggerServerEvent('x_barber:server:requestCurrentBarber')
    end)
end)

-- ── Server-onaylı final uygulama (satın alma sonrası / spawn restore) ───────

RegisterNetEvent('x_barber:client:applyFinalBarber', function(barberState)
    ApplyFullBarber(barberState)
    SetSnapshotFromData(barberState)
end)

-- ── Preview uygulama (kamera/main tarafından kategori değişiminde tetiklenebilir) ──

RegisterNetEvent('x_barber:client:applyPreview', function(barberState)
    ApplyFullBarber(barberState)
end)

RegisterNetEvent('x_barber:client:revertPreview', function()
    RevertToSnapshot()
end)
