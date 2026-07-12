-- x_faction - Bölge (territory) dünya bildirimi
-- Faz 3: TÜM bölgeler (görünürlükten bağımsız — kullanıcı kararı: "her
-- kullanıcı için popup çıkmalı") client'a broadcast edilir; bir oyuncu bölge
-- sınırına (Config.Territory.DefaultRadius, ~3-4 sokak) girdiğinde x_notify
-- ile bildirim çıkar. Panel/ekran verisindeki visibility filtresi burada
-- UYGULANMAZ — o yalnız panel/ekran görünürlüğünü etkiler, dünya bildirimini
-- etkilemez (bilinçli tasarım — server/territory.lua'daki netShape hiçbir
-- gizli veri taşımaz, yalnız id/factionLabel/label/zoneType/koordinat/radius).
--
-- ZAMAN BAZLI COOLDOWN YOK (kullanıcı kararı): bölgeden çıkıp tekrar giren
-- oyuncu HER SEFERİNDE bildirimi yeniden görür. Spam koruması yalnız
-- insideState'in kendisi — sürekli içeride kalındığı sürece (false→true
-- geçişi olmadığı sürece) tekrar tetiklenmez.

local territories = {}   -- id -> { factionId, factionLabel, label, zoneType, x, y, z, radius }
local insideState = {}   -- [territoryId] = true/false

RegisterNetEvent('x_faction:client:syncTerritories', function(list)
    if type(list) ~= 'table' then return end
    territories = {}
    for _, t in ipairs(list) do
        territories[t.id] = t
    end
end)

RegisterNetEvent('x_faction:client:upsertTerritory', function(t)
    if type(t) ~= 'table' or not t.id then return end
    territories[t.id] = t
end)

RegisterNetEvent('x_faction:client:removeTerritory', function(territoryId)
    territoryId = tonumber(territoryId)
    territories[territoryId] = nil
    insideState[territoryId] = nil
end)

local function notifyEnter(t)
    pcall(function()
        exports['x_notify']:Notify(
            ('Burası %s\'e ait hood bölgesi, fear RP yapmaktan çekinmeyin.'):format(t.factionLabel or 'bilinmeyen bir örgüt'),
            'warning', 6000)
    end)
end

CreateThread(function()
    while true do
        local myCoords = GetEntityCoords(PlayerPedId())

        for id, t in pairs(territories) do
            local isInside = #(myCoords - vector3(t.x, t.y, t.z)) <= (t.radius or Config.Territory.DefaultRadius)
            if isInside and not insideState[id] then
                notifyEnter(t)
            end
            insideState[id] = isInside
        end

        Wait(1000)
    end
end)
