-- x_tattoo - Client dövme apply + spawn restore
-- Zamanlama x_barber/client/barber.lua'daki desenle BİREBİR aynı: 2s + 6s,
-- spawn sistemi (project-spawn) sabit noktasını uyguladıktan SONRA. Sunucu
-- tarafı (server/main.lua) burada PUSH yapmaz, sadece cache'i ısıtır — asıl
-- uygulama bu istekle gelir.
--
-- KRİTİK: GTA'nın ClearPedDecorations/SetPedDecoration çifti "tek dövme sil"
-- desteklemez — TÜM aktif liste HER uygulamada sıfırdan basılır (bkz. plan).
-- collection/overlay server'dan STRING olarak gelir (network üzerinden
-- runtime string) — GetHashKey ile joaat hash'ine çevrilir (backtick literal
-- SADECE derleme-zamanı sabitler için çalışır, burada işe yaramaz).

function ApplyFullTattoos(list)
    local ped = PlayerPedId()
    ClearPedDecorations(ped)
    for _, item in ipairs(list or {}) do
        if item.collection and item.overlay then
            SetPedDecoration(ped, GetHashKey(item.collection), GetHashKey(item.overlay))
        end
    end
end

AddEventHandler('QBCore:Client:OnPlayerLoaded', function()
    SetTimeout(2000, function()
        TriggerServerEvent('x_tattoo:server:requestCurrentTattoos')
    end)
    SetTimeout(6000, function()
        TriggerServerEvent('x_tattoo:server:requestCurrentTattoos')
    end)
end)

-- ── Server-onaylı final uygulama (satın alma/kaldırma sonrası / spawn restore) ──

RegisterNetEvent('x_tattoo:client:applyFinalTattoos', function(list)
    ApplyFullTattoos(list)
    SetTattooSnapshot(list)
end)
