-- x_clothing - Dynamic clothing shop zones
-- /kiyafetnokta oluştur [isim]  — admin: creates a zone at current position
-- /kiyafetnokta sil [id]        — admin: deactivates a zone
-- Zones persist in clothing_shop_zones table and are injected into Config.Shops
-- so the server-side distance check in server/shops.lua works automatically.

local dynamicZones = {}  -- shopId → def (server runtime copy)
local zonesLoaded  = false  -- true once the DB load in onResourceStart completes
local pendingRequesters = {}  -- [source]=true — 'requestShopZones' geldiğinde henüz yüklenmemişse kuyruklanır

local function buildDef(row)
    return {
        id     = row.shop_id,
        label  = row.label,
        type   = row.shop_type,
        coords = vector3(row.coords_x, row.coords_y, row.coords_z),
        radius = row.radius or 3.0,
    }
end

local function injectZone(def)
    for i = #Config.Shops, 1, -1 do
        if Config.Shops[i].id == def.id then
            table.remove(Config.Shops, i)
            break
        end
    end
    Config.Shops[#Config.Shops + 1] = def
    dynamicZones[def.id] = def
end

local function ejectZone(shopId)
    for i = #Config.Shops, 1, -1 do
        if Config.Shops[i].id == shopId then
            table.remove(Config.Shops, i)
            break
        end
    end
    dynamicZones[shopId] = nil
end

-- Serialize for net events (vector3 → plain table for safe msgpack transport)
local function toNet(def)
    return {
        id     = def.id,
        label  = def.label,
        type   = def.type,
        coords = { x = def.coords.x, y = def.coords.y, z = def.coords.z },
        radius = def.radius,
    }
end

local function allNetDefs()
    local list = {}
    for _, def in pairs(dynamicZones) do
        list[#list + 1] = toNet(def)
    end
    return list
end

-- ── DB load on start ──────────────────────────────────────────────────────────

-- Bir satırın işlenmesi (buildDef -> vector3/json vb.) hata FIRLATIRSA
-- (ör. bozuk/NULL bir kolon) eskiden TÜM yükleme callback'i orada patlayıp
-- zonesLoaded SONSUZA KADAR false kalıyordu — bu da restart sonrası TÜM
-- oyuncuların blip'lerinin sessizce kaybolmasına yol açan asıl sebepti (tek
-- satır hatası bütün sistemi kilitliyordu). Artık her satır kendi pcall'ında;
-- biri patlarsa sadece o satır atlanır, geri kalanı yüklenmeye devam eder.
local function loadZonesFromDb()
    MySQL.query('SELECT * FROM clothing_shop_zones WHERE is_active = 1', {}, function(rows)
        rows = rows or {}
        local okCount, failCount = 0, 0
        for _, row in ipairs(rows) do
            local ok, err = pcall(function() injectZone(buildDef(row)) end)
            if ok then okCount = okCount + 1
            else
                failCount = failCount + 1
                print(('^1[x_clothing] UYARI: bozuk dinamik kıyafet noktası satırı atlandı (shop_id=%s): %s^0')
                    :format(tostring(row.shop_id), tostring(err)))
            end
        end

        zonesLoaded = true
        -- Restart senaryosunu kapsamak için o an bağlı HERKESE gönder.
        TriggerClientEvent('x_clothing:client:syncShopZones', -1, allNetDefs())
        -- 'requestShopZones' bu yükleme bitmeden önce gelip kuyruğa alınmış
        -- oyunculara da AYRICA gönder (yukarıdaki -1 broadcast onları zaten
        -- kapsıyor olabilir ama tekilinde göndermek zararsız, garanti eder).
        for src in pairs(pendingRequesters) do
            TriggerClientEvent('x_clothing:client:syncShopZones', src, allNetDefs())
        end
        pendingRequesters = {}

        if okCount > 0 then
            print(('[x_clothing] %d dinamik kıyafet noktası yüklendi.'):format(okCount))
        end
    end)
end

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    loadZonesFromDb()
end)

-- ── Sync to player on login ───────────────────────────────────────────────────
-- Only send if zones are already loaded from DB.
-- If still loading, the onResourceStart broadcast (above) will cover them.

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src = player.PlayerData.source
    if not zonesLoaded then
        pendingRequesters[src] = true
        return
    end
    TriggerClientEvent('x_clothing:client:syncShopZones', src, allNetDefs())
end)

-- Fallback: client can request the list any time (e.g. after resource restart)
RegisterNetEvent('x_clothing:server:requestShopZones', function()
    local src = source
    if not zonesLoaded then
        -- Henüz yükleniyor — kuyruğa al, yükleme bitince (loadZonesFromDb)
        -- kendisine AYRICA gönderilecek. Artık sessizce kaybolmuyor.
        pendingRequesters[src] = true
        return
    end
    TriggerClientEvent('x_clothing:client:syncShopZones', src, allNetDefs())
end)

-- ── Admin command ─────────────────────────────────────────────────────────────

RegisterCommand('kiyafetnokta', function(source, args)
    if not HasAdminPermission(source, 'aclothing') then
        SendErrorMessage(source, 'Bu komutu kullanma yetkin yok.')
        return
    end

    local sub = (args[1] or ''):lower()
    -- Accept both ASCII 'olustur' and UTF-8 'oluştur' (\197\159 = ş)
    local isCreate = (sub == 'olustur') or (sub == 'olu\197\159tur')

    if isCreate then
        local name = (#args > 1)
            and table.concat(args, ' ', 2):match('^%s*(.-)%s*$')
            or  'Kıyafet Noktası'

        local ped    = GetPlayerPed(source)
        local coords = GetEntityCoords(ped)
        local shopId = ('dynamic_%d'):format(math.floor(GetGameTimer()))

        MySQL.insert(
            'INSERT INTO clothing_shop_zones (shop_id, label, shop_type, coords_x, coords_y, coords_z, radius, is_active) VALUES (?,?,?,?,?,?,?,1)',
            { shopId, name, 'clothing_premium', coords.x, coords.y, coords.z, 3.0 },
            function(insertId)
                if not insertId then
                    SendErrorMessage(source, 'Nokta kaydedilemedi (DB hatası).')
                    return
                end
                local def = {
                    id     = shopId,
                    label  = name,
                    type   = 'clothing_premium',
                    coords = coords,
                    radius = 3.0,
                }
                injectZone(def)
                TriggerClientEvent('x_clothing:client:addShopZone', -1, toNet(def))
                SendSystemMessage(source, ('"%s" kıyafet noktası oluşturuldu. ID: %s'):format(name, shopId))
            end
        )

    elseif sub == 'sil' then
        local shopId = args[2]
        if not shopId then
            SendErrorMessage(source, 'Kullanım: /kiyafetnokta sil [id]')
            return
        end

        MySQL.execute(
            'UPDATE clothing_shop_zones SET is_active = 0 WHERE shop_id = ?',
            { shopId },
            function(affected)
                if not affected or affected < 1 then
                    SendErrorMessage(source, 'Nokta bulunamadı: ' .. shopId)
                    return
                end
                ejectZone(shopId)
                TriggerClientEvent('x_clothing:client:removeShopZone', -1, shopId)
                SendSystemMessage(source, 'Kıyafet noktası silindi: ' .. shopId)
            end
        )

    else
        SendErrorMessage(source, 'Kullanım:  /kiyafetnokta oluştur [isim]  |  /kiyafetnokta sil [id]')
    end
end, false)
