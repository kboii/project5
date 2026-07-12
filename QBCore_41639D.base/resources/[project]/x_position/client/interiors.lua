-- x_position - qb-interior (k4mb1 shell) hızlı kurulum aracı
-- Yalnızca admin aracı: /tpinterior bir shell spawn edip içine ışınlar,
-- /rminterior temizler. qb-interior YOKSA veya export patlarsa pcall ile
-- yakalanır — crash olmaz, server'a temiz başarısız bildirimi döner.

local spawnedObjects = nil  -- o an spawn edilmiş shell'in objeleri (varsa)

local function despawnCurrent()
    if not spawnedObjects then return end
    local objects = spawnedObjects
    spawnedObjects = nil
    pcall(function()
        exports['qb-interior']:DespawnInterior(objects, function() end)
    end)
end

RegisterNetEvent('x_position:client:spawnInterior', function(key, exportName)
    if GetResourceState('qb-interior') ~= 'started' then
        TriggerServerEvent('x_position:server:interiorFeedback', false, "qb-interior resource'u çalışmıyor.")
        return
    end

    despawnCurrent()  -- önceki spawn kalmasın (harita çöpü)

    local spawn = GetEntityCoords(PlayerPedId())
    local ok, result = pcall(function()
        return exports['qb-interior'][exportName](exports['qb-interior'], spawn)
    end)

    if not ok or type(result) ~= 'table' or not result[1] then
        TriggerServerEvent('x_position:server:interiorFeedback', false, 'Shell oluşturulamadı (qb-interior hatası).')
        return
    end

    spawnedObjects = result[1]
    TriggerServerEvent('x_position:server:interiorFeedback', true,
        ('"%s" içine ışınlandın. Konumu /bizpoint ile kaydetmeyi unutma. Çıkmak için: /rminterior'):format(key))
end)

RegisterNetEvent('x_position:client:despawnInterior', function()
    if not spawnedObjects then
        TriggerServerEvent('x_position:server:interiorFeedback', false, 'Şu anda spawn edilmiş bir iç mekan yok.')
        return
    end
    despawnCurrent()
    TriggerServerEvent('x_position:server:interiorFeedback', true, 'İç mekan temizlendi.')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    despawnCurrent()
end)
