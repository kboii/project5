-- x_property - Giriş/çıkış + kilit + instancing + kurtarma
-- Bu dosya sistemin güvenlik açısından en kritik parçasıdır. Dört katman:
--
--   1. GİRİŞ: mesafe + CanEnter (kilit/permission/statü) → routing bucket →
--      property_inside satırı (UPSERT) → client'a interior payload'ı.
--   2. ÇIKIŞ: KOŞULSUZ ve satır-güdümlü — client'ın gönderdiği hiçbir veriye
--      bakılmaz, "neredeysen oradan çıkarsın". Statü/kilit çıkışı ASLA
--      kapatmaz (suspend içerideki oyuncuyu hapsedemez).
--   3. RELOG KURTARMA: project-spawn "Son Konum" dalı x_position'ın async
--      restore'uyla YARIŞIR (client/main.lua:93-95 OnPlayerLoaded'ı beklemeden
--      tetikler) — bu yüzden kurtarma yerleşme-farkındalıdır: oyuncunun gerçek
--      konum+bucket'ı oturana kadar bekler, sonra karar verir (evde devam VEYA
--      satırı sessizce sil — sabit spawn seçimi gasp edilmez).
--   4. WATCHDOG (güvenlik ağı): ölüm→hastane respawn'ı, /gethere, /jail,
--      /tppos gibi bucket'a dokunmayan ışınlamalar oyuncuyu "bucket'ta ama
--      evde değil" bırakır — periyodik tarama bu tutarsızlıkları sıfırlar.

PropAccess = PropAccess or {}

-- Runtime occupancy: source -> { propertyId, charId, entrance = {x,y,z,heading} }
-- DB property_inside = kalıcı kaynak (relog/crash kurtarması); bu map canlı
-- oturumun hızlı yolu. playerDropped map'i siler, DB satırını BIRAKIR.
local insideBySource = {}
local entering = {}          -- [source] = true (giriş latch'i)
local lastEnterAt = {}       -- [source] = GetGameTimer()
local recovering = {}        -- [source] = true (relog kurtarma izleyicisi aktif)

local entryLogCooldowns = {} -- [source .. ':' .. propId] = lastLogTime

-- ── Yardımcılar ───────────────────────────────────────────────────────────────

local function logEntryExit(source, propertyId, action)
    if not Config.Entry.LogEntryExit then return end
    local key = source .. ':' .. propertyId
    local now = GetGameTimer()
    if entryLogCooldowns[key] and (now - entryLogCooldowns[key]) < (Config.Entry.EntryLogCooldownSeconds * 1000) then
        return
    end
    entryLogCooldowns[key] = now
    PropLog({ logType = 'action', propertyId = propertyId, action = action, actorSource = source })
end

local function entryBlocked(def)
    if def.status == 'inactive' and Config.Entry.BlockWhenInactive then return true end
    if def.status == 'suspended' and Config.Entry.BlockWhenSuspended then return true end
    return false
end

function PropAccess.IsInside(source)
    return insideBySource[source] ~= nil
end

function PropAccess.InsideInfo(source)
    return insideBySource[source]
end

-- ── CanEnter (spec 4/5/9 kuralları) ──────────────────────────────────────────
-- Kilitli DEĞİLSE herkes girebilir (açık kapı). Kilitliyse owner veya
-- enter_property yetkili aktif resident. inactive/suspended config'e göre kapalı.
-- Dönüş: true | false, Türkçe sebep
function PropAccess.CanEnter(characterId, def)
    if not def then return false, 'Geçersiz mülk.' end
    if entryBlocked(def) then return false, 'Bu mülk şu anda kapalı.' end
    if def.interiorType == 'none' then return false, 'Bu mülkün girilebilir bir iç mekânı yok.' end
    if not Prop.InteriorAnchorOf(def) then
        return false, 'Bu mülkün iç noktası tanımlı değil. Bir yetkiliye bildir.'
    end
    if def.isLocked then
        if not PropResidents.HasPermission(characterId, def.id, 'enter_property') then
            return false, 'Kapı kilitli.'
        end
    end
    return true, nil
end

-- ── Giriş ─────────────────────────────────────────────────────────────────────

local function buildEnterPayload(def)
    local anchor = Prop.InteriorAnchorOf(def)
    local payload = {
        propertyId = def.id,
        x = anchor.x, y = anchor.y, z = anchor.z, heading = anchor.heading,
    }
    if def.interiorId then
        local shellDef = Config.InteriorShells[def.interiorId]
        if shellDef then payload.shellExport = shellDef.export end
    end
    return payload
end

function PropAccess.TryEnter(source, propertyId)
    local def = Prop.Get(propertyId)
    if not def then
        SendChatMessage(source, 'error', 'Geçersiz mülk.')
        return
    end

    local charId = GetCharacterId(source)
    if not charId then return end

    -- Latch + cooldown: E spam'i iç içe shell spawn'ları ve çift bucket set
    -- üretmesin (review bulgusu N3).
    if entering[source] or insideBySource[source] then return end
    local now = GetGameTimer()
    if lastEnterAt[source] and (now - lastEnterAt[source]) < (Config.Entry.EnterCooldownSeconds * 1000) then
        return
    end
    lastEnterAt[source] = now

    local okNear, nearErr = Prop.IsNearPoint(source, def, 'entrance')
    if not okNear then
        if nearErr == 'too_far' then
            PropLogSuspicious(source, 'remote_entry', def.id, {})
        end
        SendChatMessage(source, 'error', 'Çok uzaktasın.')
        return
    end

    local okEnter, denyMsg = PropAccess.CanEnter(charId, def)
    if not okEnter then
        SendChatMessage(source, 'error', denyMsg or 'Bu eve erişim yetkin yok.')
        return
    end

    entering[source] = true

    -- Girişteki DIŞ konum snapshot'ı: çıkış/tahliye/kurtarma hep buraya döner.
    local e = def.points.entrance
    local entrance = { x = e.x, y = e.y, z = e.z, heading = e.heading or 0.0 }

    -- Kalıcı occupancy ÖNCE yazılır (UPSERT — kirli durumdan sonra re-enter
    -- duplicate-key atmasın): yazılamazsa giriş İPTAL (kurtarmasız içeri girme yok).
    local ok = pcall(function()
        MySQL.insert.await(
            [[INSERT INTO property_inside (character_id, property_id, entrance_x, entrance_y, entrance_z, entrance_heading)
              VALUES (?,?,?,?,?,?)
              ON DUPLICATE KEY UPDATE property_id = VALUES(property_id),
                entrance_x = VALUES(entrance_x), entrance_y = VALUES(entrance_y),
                entrance_z = VALUES(entrance_z), entrance_heading = VALUES(entrance_heading),
                entered_at = NOW()]],
            { charId, def.id, entrance.x, entrance.y, entrance.z, entrance.heading })
    end)
    if not ok then
        entering[source] = nil
        SendChatMessage(source, 'error', 'Giriş kaydı oluşturulamadı. Tekrar dene.')
        return
    end

    insideBySource[source] = { propertyId = def.id, charId = charId, entrance = entrance }

    -- Bucket client ışınlanmadan ÖNCE set edilir (vardığında izole dünyada olsun).
    local bucket = Prop.BucketOf(def)
    if bucket ~= 0 then
        SetPlayerRoutingBucket(source, bucket)
        pcall(function() SetRoutingBucketPopulationEnabled(bucket, false) end)
    end

    TriggerClientEvent('x_property:client:enterInterior', source, buildEnterPayload(def))
    logEntryExit(source, def.id, 'property_entered')

    -- Latch emniyeti: client onayı (enterConfirmed/enterFailed) hiç gelmezse
    -- 15 sn sonra latch kendiliğinden açılır (deadlock olmaz; watchdog da
    -- entering'li oyuncuları atladığından süresiz kilit tehlikeliydi).
    CreateThread(function()
        Wait(15000)
        entering[source] = nil
    end)
end

RegisterNetEvent('x_property:server:tryEnter', function(propertyId)
    PropAccess.TryEnter(source, tonumber(propertyId))
end)

-- Client giriş akışını TAMAMLADI (shell spawn dahil) → latch açılır.
RegisterNetEvent('x_property:server:enterConfirmed', function()
    entering[source] = nil
end)

-- Shell spawn BAŞARISIZ (timeout/hata) → giriş tamamen geri alınır: bucket 0
-- + entrance'a geri + satır sil. Düz-teleport fallback auto-anchor'da YASAK
-- (z-altı void — review bulgusu C4).
RegisterNetEvent('x_property:server:enterFailed', function()
    local src = source
    entering[src] = nil
    local info = insideBySource[src]
    if not info then return end
    PropAccess.Eject(src, 'Shell yüklenemedi — girişten geri alındın.')
    PropLog({
        logType = 'action', propertyId = info.propertyId, action = 'enter_failed_rollback',
        actorSource = src,
    })
end)

-- ── Çıkış (KOŞULSUZ, satır-güdümlü) ──────────────────────────────────────────
-- Client'tan gelen argümana bakılmaz: içindeysen oradan çıkarsın. Statü/kilit/
-- permission çıkışı kapatmaz. Doğrulama yalnız "gerçekten interior bölgesinde
-- misin" (anchor yarıçapı) — serbest ışınlanma aracı olmasın.

function PropAccess.TryExit(source)
    local info = insideBySource[source]
    if not info then
        -- Map yok ama DB satırı olabilir (x_property restart'ı sonrası) —
        -- kurtarma süpürmesi halleder; burada sessiz.
        return
    end

    local def = Prop.Get(info.propertyId)
    local anchor = def and Prop.InteriorAnchorOf(def) or nil
    if anchor then
        local pcoords = GetEntityCoords(GetPlayerPed(source))
        if #(pcoords - vector3(anchor.x, anchor.y, anchor.z)) > Config.Bucket.InteriorRadius then
            PropLogSuspicious(source, 'remote_exit_attempt', info.propertyId, {})
            SendChatMessage(source, 'error', 'Çok uzaktasın.')
            return
        end
    end
    -- def/anchor yoksa (mülk silinmiş/interior bozulmuş) çıkış YİNE yapılır —
    -- oyuncu içeride hapsedilmez; entrance snapshot'ı satırda zaten var.

    PropAccess.Eject(source, nil)
    logEntryExit(source, info.propertyId, 'property_exited')
end

RegisterNetEvent('x_property:server:tryExit', function()
    PropAccess.TryExit(source)
end)

-- Ortak tahliye: bucket 0 + entrance'a ışınla + satır sil + konum damgası.
-- message nil ise sessiz (normal çıkış); doluysa x_notify'a düşer.
function PropAccess.Eject(source, message)
    local info = insideBySource[source]
    if not info then return end
    insideBySource[source] = nil

    SetPlayerRoutingBucket(source, 0)
    MySQL.update('DELETE FROM property_inside WHERE character_id = ?', { info.charId })

    TriggerClientEvent('x_property:client:exitInterior', source, {
        x = info.entrance.x, y = info.entrance.y, z = info.entrance.z,
        heading = info.entrance.heading, message = message,
    })

    -- Çıkış sonrası crash'te "Son Konum" interior içini göstermesin.
    CreateThread(function()
        Wait(1500)  -- client teleport'unun oturması için kısa pay
        StampPosition(source, 'property_exit')
    end)
end

-- Admin işlemleri öncesi zorunlu tahliye (delete/suspend/interior/point
-- değişimi — review bulgusu C5). Dönüş: tahliye edilen oyuncu sayısı.
function PropAccess.EjectOccupants(propertyId, message)
    propertyId = tonumber(propertyId)
    local count = 0
    for src, info in pairs(insideBySource) do
        if info.propertyId == propertyId then
            PropAccess.Eject(src, message or 'Mülkte yönetimsel işlem yapılıyor — dışarı alındın.')
            count = count + 1
        end
    end
    return count
end

-- ── Relog kurtarma (yerleşme-farkındalı) ─────────────────────────────────────
-- Karar ancak oyuncunun konumu OTURDUKTAN sonra verilir:
--   (a) mülk bucket'ında + anchor yakınında → evde DEVAM (occupancy yeniden
--       kurulur, shell yeniden spawn edilir) — restart sonrası korunma.
--   (b) bucket 0 + anchor'dan uzak → sabit spawn seçti; satır SESSİZCE silinir.
--   (c) zaman aşımı / belirsiz → güvenli varsayılan: entrance'a tahliye.

local function startRecoveryWatcher(src, charId, row)
    if recovering[src] then return end
    recovering[src] = true

    CreateThread(function()
        local def = Prop.Get(row.property_id)
        local entrance = {
            x = row.entrance_x, y = row.entrance_y, z = row.entrance_z,
            heading = row.entrance_heading or 0.0,
        }

        -- Mülk artık yoksa: satırı sil, oyuncu neredeyse orada kalsın; bucket
        -- kalıntısı varsa sıfırla.
        if not def then
            MySQL.update('DELETE FROM property_inside WHERE character_id = ?', { charId })
            if (GetPlayerRoutingBucket(src) or 0) >= Config.Bucket.Base then
                SetPlayerRoutingBucket(src, 0)
                TriggerClientEvent('x_property:client:exitInterior', src, {
                    x = entrance.x, y = entrance.y, z = entrance.z,
                    heading = entrance.heading, message = 'Kaldığın mülk artık mevcut değil.',
                })
            end
            recovering[src] = nil
            return
        end

        local anchor = Prop.InteriorAnchorOf(def)
        local expectedBucket = Prop.BucketOf(def)
        local decided = false

        for _ = 1, 6 do  -- ~12 sn: x_position'ın async restore'una yeterli pay
            Wait(2000)
            if not GetPlayerName(src) then recovering[src] = nil return end
            if GetCharacterId(src) ~= charId then recovering[src] = nil return end

            -- x_position cache'i kurulduysa spawn akışı yerleşmiştir.
            local settled = false
            pcall(function()
                settled = exports['x_position']:GetCachedPosition(src) ~= nil
            end)

            local ped = GetPlayerPed(src)
            local coords = ped and ped ~= 0 and GetEntityCoords(ped) or nil
            local bucket = GetPlayerRoutingBucket(src) or 0

            if coords and anchor then
                local nearAnchor = #(coords - vector3(anchor.x, anchor.y, anchor.z)) <= Config.Bucket.InteriorRadius

                if nearAnchor and bucket == expectedBucket then
                    -- (a) Evde devam: occupancy yeniden kur + shell yeniden spawn.
                    insideBySource[src] = { propertyId = def.id, charId = charId, entrance = entrance }
                    if expectedBucket ~= 0 then
                        pcall(function() SetRoutingBucketPopulationEnabled(expectedBucket, false) end)
                    end
                    TriggerClientEvent('x_property:client:enterInterior', src, buildEnterPayload(def))
                    decided = true
                    break
                elseif settled and not nearAnchor and bucket < Config.Bucket.Base then
                    -- (b) Sabit spawn / başka yer: kurtarma müdahale etmez.
                    MySQL.update('DELETE FROM property_inside WHERE character_id = ?', { charId })
                    decided = true
                    break
                end
                -- Belirsiz (henüz yerleşmedi / bucket-koordinat uyumsuz): beklemeye devam.
            end
        end

        if not decided and GetPlayerName(src) then
            -- (c) Güvenli varsayılan: entrance'a tahliye.
            insideBySource[src] = { propertyId = def.id, charId = charId, entrance = entrance }
            PropAccess.Eject(src, 'Ev dışına alındın.')
        end
        recovering[src] = nil
    end)
end

AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src = player and player.PlayerData and player.PlayerData.source
    local charId = player and player.PlayerData and player.PlayerData.citizenid
    if not src or not charId then return end

    local row = MySQL.single.await('SELECT * FROM property_inside WHERE character_id = ?', { charId })
    if not row then return end
    startRecoveryWatcher(src, charId, row)
end)

-- ── Watchdog (güvenlik ağı) ──────────────────────────────────────────────────
-- Ölüm→hastane respawn'ı (qb-ambulancejob client-side resurrect, bucket'a
-- DOKUNAMAZ), /gethere, /jail, /tppos: hepsi "içeride görünüyor ama başka
-- yerde" veya "bucket'ta ama satırsız" tutarsızlıkları üretir. Tek periyodik
-- tarama hepsini kapatır.

CreateThread(function()
    while true do
        Wait((Config.Bucket.WatchdogIntervalSeconds or 15) * 1000)

        for _, srcStr in ipairs(GetPlayers()) do
            local src = tonumber(srcStr)
            if src and not entering[src] and not recovering[src] then
                local bucket = GetPlayerRoutingBucket(src) or 0
                local info = insideBySource[src]

                if info then
                    local def = Prop.Get(info.propertyId)
                    local anchor = def and Prop.InteriorAnchorOf(def) or nil
                    local ped = GetPlayerPed(src)
                    local coords = ped and ped ~= 0 and GetEntityCoords(ped) or nil

                    if not def or not anchor then
                        -- Mülk/interior yok olmuş: dışarı al.
                        PropAccess.Eject(src, 'Kaldığın mülk artık mevcut değil.')
                    elseif coords and #(coords - vector3(anchor.x, anchor.y, anchor.z)) > Config.Bucket.InteriorRadius then
                        -- İçeride kayıtlı ama fiziken başka yerde (ölüm/admin tp):
                        -- occupancy düşürülür, bucket sıfırlanır; oyuncu OLDUĞU
                        -- YERDE bırakılır (hastanedeyse hastanede kalır).
                        insideBySource[src] = nil
                        MySQL.update('DELETE FROM property_inside WHERE character_id = ?', { info.charId })
                        if bucket ~= 0 then SetPlayerRoutingBucket(src, 0) end
                        TriggerClientEvent('x_property:client:clearInterior', src)
                        PropLog({
                            logType = 'action', propertyId = info.propertyId,
                            action = 'occupancy_watchdog_cleared', actorSource = src,
                        })
                    end
                elseif bucket >= Config.Bucket.Base and IsPlayerLoaded(src) then
                    -- Satırsız property bucket'ı (x_position'ın 50000+ dimension
                    -- restore'u dahil) → sıfırla, döngü kırılır.
                    SetPlayerRoutingBucket(src, 0)
                    TriggerClientEvent('x_property:client:clearInterior', src)
                end
            end
        end
    end
end)

-- ── Yaşam döngüsü ─────────────────────────────────────────────────────────────

AddEventHandler('playerDropped', function()
    local src = source
    -- DB satırı BIRAKILIR (relog kurtarmasının kaynağı) — sadece runtime izler.
    insideBySource[src] = nil
    entering[src] = nil
    lastEnterAt[src] = nil
    recovering[src] = nil
    for key in pairs(entryLogCooldowns) do
        if key:match('^' .. src .. ':') then entryLogCooldowns[key] = nil end
    end
end)

-- Resource stop: SetPlayerRoutingBucket YALNIZ server'da çalışır — client
-- kendi bucket'ını sıfırlayamaz; tahliye burada yapılmak ZORUNDA (bulgu C6).
-- Client event'ine GÜVENİLMEZ (bizim client handler'ımız da ölüyor) — ışınlama
-- server-side SetEntityCoords ile yapılır (OneSync).
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src, info in pairs(insideBySource) do
        pcall(function()
            SetPlayerRoutingBucket(src, 0)
            local ped = GetPlayerPed(src)
            if ped and ped ~= 0 then
                SetEntityCoords(ped, info.entrance.x, info.entrance.y, info.entrance.z, false, false, false, false)
            end
            MySQL.update('DELETE FROM property_inside WHERE character_id = ?', { info.charId })
        end)
    end
    insideBySource = {}
end)

-- Resource start süpürmesi: crash-restart'ta stop handler hiç koşmamış
-- olabilir — online oyuncuların satırları kurtarma izleyicisine verilir.
CreateThread(function()
    Wait(3000)  -- Prop.LoadAll'ın bitmesi için pay (main.lua boot sırası)
    for _, srcStr in ipairs(GetPlayers()) do
        local src = tonumber(srcStr)
        local charId = src and GetCharacterId(src) or nil
        if charId then
            local row = MySQL.single.await('SELECT * FROM property_inside WHERE character_id = ?', { charId })
            if row then startRecoveryWatcher(src, charId, row) end
        end
    end
end)
