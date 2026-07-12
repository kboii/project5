-- x_position - Core position engine
-- Cache + dirty-state + batch save. See exported functions at the bottom.

-- PositionCache[source] = {
--   characterId, coords, heading, dimension, interiorId,
--   lastVehicleId, lastVehicleSeat, isDead,
--   dirty, lastSavedAt, lastCheckedAt
-- }
-- Global (no `local`) — read by server/commands.lua and server/main.lua.
PositionCache = {}

local retryQueue = {}

-- [source] = { coords = {x,y,z}, heading } — client'ın periyodik raporundan
-- gelen son değer. Sadece server-side ped çözülemediğinde fallback olarak
-- okunur; reportPosition event'i bunu set etmek dışında hiçbir şeyi tetiklemez.
lastClientPosition = {}

local SAVE_SQL = [[INSERT INTO character_positions
    (character_id, coords_x, coords_y, coords_z, heading, dimension,
     interior_id, last_vehicle_id, last_vehicle_seat, is_dead,
     save_reason, last_saved_at, updated_at)
  VALUES (?,?,?,?,?,?,?,?,?,?,?,NOW(),NOW())
  ON DUPLICATE KEY UPDATE
    coords_x = VALUES(coords_x), coords_y = VALUES(coords_y), coords_z = VALUES(coords_z),
    heading = VALUES(heading), dimension = VALUES(dimension),
    interior_id = VALUES(interior_id), last_vehicle_id = VALUES(last_vehicle_id),
    last_vehicle_seat = VALUES(last_vehicle_seat), is_dead = VALUES(is_dead),
    save_reason = VALUES(save_reason), last_saved_at = NOW(), updated_at = NOW()]]

local VALID_SAVE_REASONS = {
    interval = true, disconnect = true, resource_stop = true, command = true,
    character_switch = true, admin = true, spawn_update = true, fallback = true,
}

-- ── Validation ───────────────────────────────────────────────────────────────

local function isFiniteNumber(n)
    return type(n) == 'number' and n == n and n ~= math.huge and n ~= -math.huge
end

local function isInBlacklistedZone(coords)
    for _, zone in ipairs(Config.BlacklistedZones) do
        if coords.x >= zone.min.x and coords.x <= zone.max.x
        and coords.y >= zone.min.y and coords.y <= zone.max.y
        and coords.z >= zone.min.z and coords.z <= zone.max.z then
            return true
        end
    end
    return false
end

-- coords: vector3 veya {x=,y=,z=} şeklinde tablo kabul eder.
function IsValidPosition(coords)
    if type(coords) ~= 'vector3' and type(coords) ~= 'table' then return false end
    local x, y, z = coords.x, coords.y, coords.z
    if not (isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z)) then return false end
    if z < Config.MinZ or z > Config.MaxZ then return false end
    if isInBlacklistedZone(coords) then return false end
    return true
end

-- ── Erişim kapısı ────────────────────────────────────────────────────────────
-- Otomatik kayıt yollarının (interval/disconnect/resource_stop) hepsi buradan
-- geçer. Admin komutları (forcesavepos/setlastpos/resetpos) bilinçli bir
-- override olduğu için bu kapıyı atlar.

function CanSavePosition(source)
    if not GetPlayerName(source) then return false end
    if IsPlayerInCharacterSelect(source) then return false end
    if IsPlayerSpectating(source) then return false end
    if not Config.SaveWhenJailed and IsPlayerAdminJailed(source) then return false end
    if not Config.SaveWhenDead and IsPlayerDead(source) then return false end
    return true
end

-- ── Server-authoritative capture ────────────────────────────────────────────

-- Server-side ped çözülemediğinde (örn. geçiş anı) client'ın en son raporladığı
-- konuma düşer. Asla doğrudan güvenilmez, IsValidPosition ile doğrulanır.
-- NOT: global (local değil) — server/main.lua'nın playerDropped handler'ı
-- disconnect anında CANLI konum yakalayabilmek için buna doğrudan erişir.
function captureServerPosition(source)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then
        local fb = lastClientPosition[source]
        if fb and IsValidPosition(fb.coords) then
            return {
                coords          = vector3(fb.coords.x, fb.coords.y, fb.coords.z),
                heading         = tonumber(fb.heading) or 0.0,
                dimension       = GetPlayerRoutingBucket(source),
                interiorId      = nil,
                lastVehicleId   = nil,
                lastVehicleSeat = nil,
                isDead          = IsPlayerDead(source),
            }
        end
        return nil
    end

    local coords  = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    local bucket  = GetPlayerRoutingBucket(source)

    local vehicleId, vehicleSeat = nil, nil
    if Config.SaveWhenInVehicle then
        local veh = GetVehiclePedIsIn(ped, false)
        if veh and veh ~= 0 then
            local netId = NetworkGetNetworkIdFromEntity(veh)
            vehicleId = GetVehiclePersistentId(netId)
            local maxSeats = GetVehicleMaxNumberOfPassengers(veh) or 0
            for seat = -1, maxSeats - 1 do
                if GetPedInVehicleSeat(veh, seat) == ped then
                    vehicleSeat = seat
                    break
                end
            end
        end
    end

    return {
        coords          = coords,
        heading         = heading,
        dimension       = bucket,
        interiorId      = nil, -- ileride interior sistemi besleyecek
        lastVehicleId   = vehicleId,
        lastVehicleSeat = vehicleSeat,
        isDead          = IsPlayerDead(source),
    }
end

local function cacheToPositionData(cache)
    return {
        coords          = cache.coords,
        heading         = cache.heading,
        dimension       = cache.dimension,
        interiorId      = cache.interiorId,
        lastVehicleId   = cache.lastVehicleId,
        lastVehicleSeat = cache.lastVehicleSeat,
        isDead          = cache.isDead,
    }
end

local function shouldMarkDirty(cache, fresh)
    if not cache.coords then return true end
    local dist = #(fresh.coords - cache.coords)
    if dist >= Config.MinMoveDistance then return true end

    local headingDelta = math.abs((fresh.heading or 0.0) - (cache.heading or 0.0))
    if headingDelta > 180.0 then headingDelta = 360.0 - headingDelta end
    if headingDelta >= Config.MinHeadingChange then return true end

    if fresh.lastVehicleId ~= cache.lastVehicleId then return true end
    if fresh.isDead ~= cache.isDead then return true end
    return false
end

-- ── Retry queue ──────────────────────────────────────────────────────────────

local function enqueueRetry(characterId, positionData, reason)
    if #retryQueue >= Config.MaxRetryQueueSize then
        print(('[x_position] UYARI: retry queue limiti doldu (%d), en eski kayıt atılıyor.'):format(Config.MaxRetryQueueSize))
        table.remove(retryQueue, 1)
    end
    retryQueue[#retryQueue + 1] = { characterId = characterId, positionData = positionData, reason = reason, attempts = 0 }
end

CreateThread(function()
    while true do
        Wait(15000)
        if #retryQueue > 0 then
            local pending = retryQueue
            retryQueue = {}
            for _, entry in ipairs(pending) do
                entry.attempts = entry.attempts + 1
                if entry.attempts <= 5 then
                    SaveCharacterPosition(entry.characterId, entry.positionData, entry.reason)
                else
                    print(('[x_position] HATA: character_id=%s için pozisyon 5 denemeden sonra kaydedilemedi, atlanıyor.'):format(tostring(entry.characterId)))
                end
            end
        end
    end
end)

-- ── SQL save / load ──────────────────────────────────────────────────────────

-- SaveCharacterPosition(characterId, positionData, reason, cb?)
-- positionData = { coords, heading, dimension, interiorId, lastVehicleId, lastVehicleSeat, isDead }
function SaveCharacterPosition(characterId, positionData, reason, cb)
    if not characterId or type(positionData) ~= 'table' then
        if cb then cb(false) end
        return
    end

    reason = VALID_SAVE_REASONS[reason] and reason or 'interval'

    if not IsValidPosition(positionData.coords) then
        LogPositionAction({ action = 'invalid_position_rejected', targetCharId = characterId, reason = reason })
        if cb then cb(false) end
        return
    end

    local coords = positionData.coords
    MySQL.insert(SAVE_SQL, {
        characterId,
        coords.x, coords.y, coords.z,
        positionData.heading or 0.0,
        positionData.dimension or 0,
        positionData.interiorId,
        positionData.lastVehicleId,
        positionData.lastVehicleSeat,
        positionData.isDead and 1 or 0,
        reason,
    }, function(result)
        local ok = result ~= nil
        if ok then
            local isRoutine = (reason == 'interval' or reason == 'spawn_update')
            if Config.LogRoutineSaves or not isRoutine then
                LogPositionAction({
                    action       = 'position_saved',
                    targetCharId = characterId,
                    newPosition  = { x = coords.x, y = coords.y, z = coords.z, heading = positionData.heading },
                    reason       = reason,
                })
            end
        else
            LogPositionAction({ action = 'position_save_failed', targetCharId = characterId, reason = reason })
            enqueueRetry(characterId, positionData, reason)
        end
        if cb then cb(ok) end
    end)
end

-- LoadCharacterPosition(characterId, cb) — cb(positionData | nil)
function LoadCharacterPosition(characterId, cb)
    MySQL.single(
        'SELECT * FROM character_positions WHERE character_id = ?',
        { characterId },
        function(row)
            if not row then cb(nil) return end
            cb({
                coords = vector3(tonumber(row.coords_x), tonumber(row.coords_y), tonumber(row.coords_z)),
                heading         = tonumber(row.heading) or 0.0,
                dimension       = tonumber(row.dimension) or 0,
                interiorId      = row.interior_id,
                lastVehicleId   = row.last_vehicle_id,
                lastVehicleSeat = row.last_vehicle_seat,
                isDead          = row.is_dead == 1,
            })
        end
    )
end

function GetLastSavedPosition(characterId, cb)
    LoadCharacterPosition(characterId, cb)
end

-- ── Periodic check (cache freshness + dirty flag) ───────────────────────────

function CheckAndUpdatePosition(source)
    local cache = PositionCache[source]
    if not cache then return end
    if not GetPlayerName(source) then PositionCache[source] = nil return end

    if not CanSavePosition(source) then
        cache.lastCheckedAt = os.time()
        return
    end

    local fresh = captureServerPosition(source)
    if not fresh then return end

    local moved = shouldMarkDirty(cache, fresh)

    cache.coords          = fresh.coords
    cache.heading         = fresh.heading
    cache.dimension       = fresh.dimension
    cache.interiorId      = fresh.interiorId
    cache.lastVehicleId   = fresh.lastVehicleId
    cache.lastVehicleSeat = fresh.lastVehicleSeat
    cache.isDead          = fresh.isDead
    cache.lastCheckedAt   = os.time()

    if moved then
        cache.dirty = true
        if not Config.UseBatchSave then
            FlushPosition(source, 'interval')
        end
    end
end

CreateThread(function()
    while true do
        Wait(Config.SaveIntervalSeconds * 1000)
        for src in pairs(PositionCache) do
            CheckAndUpdatePosition(src)
        end
    end
end)

-- ── Flush (single + batch) ───────────────────────────────────────────────────

function FlushPosition(source, reason)
    local cache = PositionCache[source]
    if not cache then return end

    SaveCharacterPosition(cache.characterId, cacheToPositionData(cache), reason, function(ok)
        if ok then
            cache.dirty       = false
            cache.lastSavedAt = os.time()
        end
    end)
end

function FlushAllDirty(reason)
    local count = 0
    for src, cache in pairs(PositionCache) do
        if cache.dirty then
            FlushPosition(src, reason)
            count = count + 1
        end
    end
    if count > 0 and Config.Debug then
        print(('[x_position] Batch flush: %d karakter (%s)'):format(count, reason))
    end
end

CreateThread(function()
    while true do
        Wait(Config.BatchFlushIntervalSeconds * 1000)
        if Config.UseBatchSave then
            FlushAllDirty('interval')
        end
    end
end)

-- Resource stop gibi anlarda async callback'lerin yetişme garantisi yoktur;
-- bu yüzden burada senkron (.await) SQL kullanılır. N oyuncuyu sırayla await
-- etmek yerine (N * sorgu gecikmesi) her save'i ayrı thread'de paralel atıp
-- hepsinin bitmesini bekliyoruz (~max sorgu gecikmesi) — restart sırasında
-- FiveM'in resource'u zorla kapatmadan önce flush'ın yetişme şansını artırır.
function ForceFlushAllPositions(reason)
    reason = VALID_SAVE_REASONS[reason] and reason or 'resource_stop'

    -- Oyuncular bu senaryoda (resource restart) hâlâ tam bağlı — ped her zaman
    -- resolve edilebilir olmalı, bu yüzden cache'e güvenmek yerine her biri
    -- için CANLI konumu yakalıyoruz (sadece o başarısız olursa cache'e düşüyoruz).
    local entries = {}
    for source, cache in pairs(PositionCache) do
        local positionData = captureServerPosition(source) or cacheToPositionData(cache)
        if IsValidPosition(positionData.coords) then
            entries[#entries + 1] = { characterId = cache.characterId, positionData = positionData }
        end
    end

    local total = #entries
    if total == 0 then
        LogPositionAction({ action = 'resource_stop_flush', reason = reason, newPosition = { savedCount = 0 } })
        return 0
    end

    local completed, succeeded = 0, 0

    for _, entry in ipairs(entries) do
        CreateThread(function()
            local coords = entry.positionData.coords
            local ok = pcall(function()
                MySQL.insert.await(SAVE_SQL, {
                    entry.characterId,
                    coords.x, coords.y, coords.z,
                    entry.positionData.heading or 0.0,
                    entry.positionData.dimension or 0,
                    entry.positionData.interiorId,
                    entry.positionData.lastVehicleId,
                    entry.positionData.lastVehicleSeat,
                    entry.positionData.isDead and 1 or 0,
                    reason,
                })
            end)
            if ok then succeeded = succeeded + 1 end
            completed = completed + 1
        end)
    end

    local waited = 0
    while completed < total and waited < 5000 do
        Wait(50)
        waited = waited + 50
    end

    LogPositionAction({ action = 'resource_stop_flush', reason = reason, newPosition = { savedCount = succeeded, total = total } })
    return succeeded
end

-- ── Tracking-only start (SQL'den yükleme/teleport YOK) ──────────────────────
-- StartTrackingPosition(source)
-- Oyuncunun zaten bulunduğu (örn. spawn sisteminin sabit bir noktaya
-- ışınladığı) konumdan cache'i başlatır. SQL'den hiçbir şey okumaz, kimseyi
-- ışınlamaz — sadece "bundan sonra bu oyuncunun pozisyonunu takip et" der.
-- Kullanım yerleri: (1) sabit-nokta spawn seçimi (ApplyLastPosition'ın aksine
-- eski kaydı geri getirmeden takibi başlatır), (2) x_position resource
-- restart sonrası zaten oyunda olan oyuncuları yeniden cache'e almak (onları
-- SQL'deki eski konuma geri ışınlamadan).
function StartTrackingPosition(source)
    local charId = GetCharacterId(source)
    if not charId then return false end

    local existing = PositionCache[source]
    if existing and existing.characterId == charId then return true end

    local live = captureServerPosition(source)
    if not live or not IsValidPosition(live.coords) then return false end

    SetPlayerRoutingBucket(source, live.dimension)

    PositionCache[source] = {
        characterId     = charId,
        coords          = live.coords,
        heading         = live.heading,
        dimension       = live.dimension,
        interiorId      = live.interiorId,
        lastVehicleId   = live.lastVehicleId,
        lastVehicleSeat = live.lastVehicleSeat,
        isDead          = live.isDead,
        dirty           = false,
        lastSavedAt     = os.time(),
        lastCheckedAt   = os.time(),
    }

    SaveCharacterPosition(charId, live, 'spawn_update')
    return true
end

-- ── Spawn restore (SQL'den yükle + ışınla) ──────────────────────────────────

-- ApplyLastPosition(source, cb?)
-- 1. character_id alınır. 2. SQL'den kayıt aranır. 3-5. kayıt yok/geçersizse
-- fallback (mümkünse oyuncunun zaten bulunduğu canlı konum, değilse Config.FallbackSpawn).
-- 6. routing bucket uygulanır. 7. client'a teleport gönderilir. 8. cache kurulur.
function ApplyLastPosition(source, cb)
    local charId = GetCharacterId(source)
    if not charId then
        if cb then cb(false) end
        return
    end

    -- Zaten bu karakter için restore edilmişse (örn. ikinci güvenlik çağrısı),
    -- tekrar SQL'e gitmeden son bilinen cache'i yeniden gönder.
    local existing = PositionCache[source]
    if existing and existing.characterId == charId then
        TriggerClientEvent('x_position:client:applyPosition', source, existing.coords, existing.heading)
        if cb then cb(true) end
        return
    end

    LoadCharacterPosition(charId, function(saved)
        local finalCoords, finalHeading, finalDimension
        local shouldTeleport = true

        if saved and IsValidPosition(saved.coords) then
            finalCoords    = saved.coords
            finalHeading   = saved.heading
            finalDimension = saved.dimension

            -- Restore başarılı: satırı aynı koordinatlarla yeniden damgala.
            SaveCharacterPosition(charId, {
                coords = finalCoords, heading = finalHeading, dimension = finalDimension,
                interiorId = saved.interiorId, lastVehicleId = nil, lastVehicleSeat = nil, isDead = false,
            }, 'spawn_update')

            LogPositionAction({
                action       = 'position_restored',
                targetCharId = charId,
                newPosition  = { x = finalCoords.x, y = finalCoords.y, z = finalCoords.z, heading = finalHeading },
                reason       = 'login',
            })
        else
            -- Kayıt yok (yeni karakter) ya da bozuk. Oyuncu zaten bir yerde
            -- duruyorsa (örn. mevcut spawn sistemi tarafından konumlandırıldıysa)
            -- onu tekrar ışınlamadan o pozisyonu ilk kayıt olarak kullan.
            local live = captureServerPosition(source)
            if live and IsValidPosition(live.coords) then
                finalCoords    = live.coords
                finalHeading   = live.heading
                finalDimension = live.dimension
                shouldTeleport = false
            else
                finalCoords    = vector3(Config.FallbackSpawn.x, Config.FallbackSpawn.y, Config.FallbackSpawn.z)
                finalHeading   = Config.FallbackSpawn.w
                finalDimension = 0
            end

            SaveCharacterPosition(charId, {
                coords = finalCoords, heading = finalHeading, dimension = finalDimension,
                interiorId = nil, lastVehicleId = nil, lastVehicleSeat = nil, isDead = false,
            }, 'fallback')

            LogPositionAction({ action = 'position_loaded', targetCharId = charId, reason = 'fallback' })
        end

        SetPlayerRoutingBucket(source, finalDimension)

        PositionCache[source] = {
            characterId     = charId,
            coords          = finalCoords,
            heading         = finalHeading,
            dimension       = finalDimension,
            interiorId      = saved and saved.interiorId or nil,
            lastVehicleId   = nil,
            lastVehicleSeat = nil,
            isDead          = false,
            dirty           = false,
            lastSavedAt     = os.time(),
            lastCheckedAt   = os.time(),
        }

        if shouldTeleport then
            TriggerClientEvent('x_position:client:applyPosition', source, finalCoords, finalHeading)
        end

        if cb then cb(true) end
    end)
end

-- ── Diğer exportlar ──────────────────────────────────────────────────────────

-- SavePosition(source, reason, cb?) — kaynağın GÜNCEL canlı pozisyonunu yakalayıp kaydeder.
function SavePosition(source, reason, cb)
    local cache = PositionCache[source]
    if not cache then
        if cb then cb(false) end
        return false
    end
    reason = reason or 'command'

    local fresh = captureServerPosition(source) or cacheToPositionData(cache)

    SaveCharacterPosition(cache.characterId, fresh, reason, function(ok)
        if ok then
            cache.coords          = fresh.coords
            cache.heading         = fresh.heading
            cache.dimension       = fresh.dimension
            cache.lastVehicleId   = fresh.lastVehicleId
            cache.lastVehicleSeat = fresh.lastVehicleSeat
            cache.isDead          = fresh.isDead
            cache.dirty           = false
            cache.lastSavedAt     = os.time()
        end
        if cb then cb(ok) end
    end)
    return true
end

function GetCachedPosition(source)
    return PositionCache[source]
end

-- ResetCharacterPosition(characterId, cb?) — SQL'i fallback spawn'a yazar,
-- online ise cache'i de günceller (canlı ışınlama çağıran tarafın işidir).
function ResetCharacterPosition(characterId, cb)
    local coords  = vector3(Config.FallbackSpawn.x, Config.FallbackSpawn.y, Config.FallbackSpawn.z)
    local heading = Config.FallbackSpawn.w

    SaveCharacterPosition(characterId, {
        coords = coords, heading = heading, dimension = 0,
        interiorId = nil, lastVehicleId = nil, lastVehicleSeat = nil, isDead = false,
    }, 'admin', function(ok)
        if ok then
            for _, cache in pairs(PositionCache) do
                if cache.characterId == characterId then
                    cache.coords      = coords
                    cache.heading     = heading
                    cache.dimension   = 0
                    cache.dirty       = false
                    cache.lastSavedAt = os.time()
                end
            end
            LogPositionAction({ action = 'position_reset', targetCharId = characterId, reason = 'admin' })
        end
        if cb then cb(ok) end
    end)
end
