-- x_vehicle - Vehicle position persistence, parking restore, GPS locate engine
--
-- Ayrı bir ActiveVehicles cache'i YOK: spawn olan araçlar zaten VehicleState
-- (server/state.lua) içinde netId -> entry olarak tutuluyor. Bu dosya o
-- entry'lere pozisyon alanları ekler (coords, heading, dimension,
-- ownerCharacterId, positionDirty, lastSavedAt, lastCheckedAt) ve onun
-- üzerinden çalışır — iki paralel cache'in birbirinden sapması riski yok.
--
-- Pozisyon her zaman server'ın kendi GetEntityCoords okumasından gelir
-- (NetworkGetEntityFromNetworkId(netId) üzerinden). Client round-trip yok.

VehicleParking = {}

local retryQueue = {}
local saveLocks  = {}  -- uid -> true (aynı araç için eşzamanlı save engeli)

local SAVE_SQL = [[INSERT INTO vehicle_parking
    (vehicle_uid, plate, coords_x, coords_y, coords_z, heading, dimension,
     parking_type, engine_health, body_health, tank_health, fuel_level, dirt_level,
     is_spawned, save_reason, last_saved_at, updated_at)
  VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,NOW(),NOW())
  ON DUPLICATE KEY UPDATE
    plate = VALUES(plate), coords_x = VALUES(coords_x), coords_y = VALUES(coords_y),
    coords_z = VALUES(coords_z), heading = VALUES(heading), dimension = VALUES(dimension),
    parking_type = VALUES(parking_type), engine_health = VALUES(engine_health),
    body_health = VALUES(body_health), tank_health = VALUES(tank_health),
    fuel_level = VALUES(fuel_level), dirt_level = VALUES(dirt_level),
    is_spawned = VALUES(is_spawned), save_reason = VALUES(save_reason),
    last_saved_at = NOW(), updated_at = NOW()]]

local VALID_SAVE_REASONS = {
    interval = true, park_command = true, despawn = true, player_disconnect = true,
    resource_stop = true, admin = true, spawn_update = true, fallback = true,
}

-- ── Validation ───────────────────────────────────────────────────────────

local function isFiniteNumber(n)
    return type(n) == 'number' and n == n and n ~= math.huge and n ~= -math.huge
end

function IsValidVehiclePosition(coords)
    if type(coords) ~= 'vector3' and type(coords) ~= 'table' then return false end
    local x, y, z = coords.x, coords.y, coords.z
    if not (isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z)) then return false end
    if z < Config.VehiclePosition.MinZ or z > Config.VehiclePosition.MaxZ then return false end
    return true
end

-- ── Server-authoritative capture ────────────────────────────────────────

local function captureVehiclePosition(netId)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    return {
        coords    = GetEntityCoords(veh),
        heading   = GetEntityHeading(veh),
        dimension = GetEntityRoutingBucket(veh),
    }
end

local function isVehicleOccupied(netId)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false end
    return GetVehicleNumberOfPassengers(veh) > 0 or GetPedInVehicleSeat(veh, -1) ~= 0
end

-- ── Retry queue ──────────────────────────────────────────────────────────

local function enqueueRetry(uid, saveData, reason)
    if #retryQueue >= Config.VehiclePosition.MaxRetryQueueSize then
        print(('[x_vehicle] UYARI: araç pozisyon retry queue limiti doldu (%d), en eski kayıt atılıyor.'):format(Config.VehiclePosition.MaxRetryQueueSize))
        table.remove(retryQueue, 1)
    end
    retryQueue[#retryQueue + 1] = { uid = uid, saveData = saveData, reason = reason, attempts = 0 }
end

-- ── Düşük seviye SQL yazıcı (retry queue de bunu kullanır) ───────────────

local function writeParkingRow(uid, saveData, reason, cb)
    if not IsValidVehiclePosition(saveData.coords) then
        LogVehiclePositionAction({
            action = 'invalid_position_rejected', vehicleUid = uid, plate = saveData.plate,
            details = { reason = reason },
        })
        if cb then cb(false) end
        return
    end

    local coords = saveData.coords
    MySQL.insert(SAVE_SQL, {
        uid, saveData.plate,
        coords.x, coords.y, coords.z, saveData.heading or 0.0, saveData.dimension or 0,
        saveData.parkingType or 'world',
        saveData.engineHealth, saveData.bodyHealth, saveData.tankHealth,
        saveData.fuelLevel, saveData.dirtLevel,
        saveData.isSpawned and 1 or 0,
        reason,
    }, function(result)
        local ok = result ~= nil
        if ok then
            MySQL.update(
                'UPDATE vehicle_registry SET last_position = ?, last_saved_at = NOW() WHERE id = ?',
                {
                    json.encode({ x = coords.x, y = coords.y, z = coords.z, heading = saveData.heading or 0.0, dimension = saveData.dimension or 0 }),
                    uid,
                }
            )
            LogVehiclePositionAction({
                action      = 'vehicle_position_saved',
                vehicleUid  = uid,
                plate       = saveData.plate,
                newPosition = { x = coords.x, y = coords.y, z = coords.z, heading = saveData.heading },
                details     = { reason = reason },
            })
        else
            LogVehiclePositionAction({
                action = 'vehicle_position_save_failed', vehicleUid = uid, plate = saveData.plate,
                details = { reason = reason },
            })
            enqueueRetry(uid, saveData, reason)
        end
        if cb then cb(ok) end
    end)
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
                    writeParkingRow(entry.uid, entry.saveData, entry.reason)
                else
                    print(('[x_vehicle] HATA: vehicle_uid=%s pozisyonu 5 denemeden sonra kaydedilemedi, atlanıyor.'):format(tostring(entry.uid)))
                end
            end
        end
    end
end)

-- ── Yüksek seviye: canlı veriden yakala + kaydet ─────────────────────────

-- VehicleParking.SaveVehiclePosition(uid, reason, actorSource?, cb?)
-- Entity world'deyse server-authoritative okur (netId üzerinden); değilse
-- cache'teki son bilinen pozisyonu kullanır. İkisi de yoksa başarısız döner.
function VehicleParking.SaveVehiclePosition(uid, reason, actorSource, cb)
    reason = VALID_SAVE_REASONS[reason] and reason or 'interval'

    if saveLocks[uid] then
        if cb then cb(false) end
        return false
    end

    local entry = VehicleState.GetByUid(uid)
    if not entry then
        if cb then cb(false) end
        return false
    end

    saveLocks[uid] = true

    local netId = VehicleState.GetNetId(uid)
    local live  = netId and captureVehiclePosition(netId)

    local coords, heading, dimension, isSpawned
    if live then
        coords, heading, dimension, isSpawned = live.coords, live.heading, live.dimension, true
    elseif entry.coords then
        coords, heading, dimension, isSpawned = entry.coords, entry.heading, entry.dimension, false
    else
        saveLocks[uid] = nil
        if cb then cb(false) end
        return false
    end

    local state = entry.state or {}
    local saveData = {
        coords       = coords,
        heading      = heading,
        dimension    = dimension,
        plate        = entry.plate,
        engineHealth = state.engineHealth,
        bodyHealth   = state.bodyHealth,
        tankHealth   = state.tankHealth,
        fuelLevel    = state.fuel,
        dirtLevel    = state.dirt,
        isSpawned    = isSpawned,
        parkingType  = 'world',
    }

    entry.coords, entry.heading, entry.dimension = coords, heading, dimension
    entry.positionDirty = false
    entry.lastSavedAt    = os.time()

    writeParkingRow(uid, saveData, reason, function(ok)
        saveLocks[uid] = nil
        if cb then cb(ok) end
    end)
    return true
end

-- SetVehicleLastPosition(uid, positionData, reason, actorSource?, cb?)
-- positionData = { coords, heading, dimension? }. Canlı entity OKUMAZ —
-- admin override/reset için doğrudan SQL'e yazar.
function VehicleParking.SetVehicleLastPosition(uid, positionData, reason, actorSource, cb)
    reason = VALID_SAVE_REASONS[reason] and reason or 'admin'
    if type(positionData) ~= 'table' or not IsValidVehiclePosition(positionData.coords) then
        if cb then cb(false) end
        return false
    end

    local entry = VehicleState.GetByUid(uid)
    local plate = entry and entry.plate
    if not plate then
        local row = VehicleRegistry.GetByUid(uid)
        plate = row and row.plate
    end

    local saveData = {
        coords      = positionData.coords,
        heading     = positionData.heading or 0.0,
        dimension   = positionData.dimension or 0,
        plate       = plate,
        isSpawned   = entry ~= nil,
        parkingType = 'world',
    }
    if entry then
        local state = entry.state or {}
        saveData.engineHealth, saveData.bodyHealth, saveData.tankHealth = state.engineHealth, state.bodyHealth, state.tankHealth
        saveData.fuelLevel, saveData.dirtLevel = state.fuel, state.dirt
        entry.coords, entry.heading, entry.dimension = saveData.coords, saveData.heading, saveData.dimension
        entry.positionDirty = false
    end

    writeParkingRow(uid, saveData, reason, cb)
    return true
end

-- ── Okuma ────────────────────────────────────────────────────────────────

-- LoadVehicleParkingPosition(uid) — ham vehicle_parking satırı, fallback YOK.
function VehicleParking.LoadVehicleParkingPosition(uid)
    return MySQL.single.await('SELECT * FROM vehicle_parking WHERE vehicle_uid = ?', { uid })
end

-- GetVehicleLastPosition(uid) — tam fallback zinciri:
-- canlı cache -> vehicle_parking -> vehicle_registry.last_position -> nil
-- Döner: { coords (vector3), heading, dimension, source = 'live'|'parking'|'registry' }
function VehicleParking.GetVehicleLastPosition(uid)
    local entry = VehicleState.GetByUid(uid)
    if entry and entry.coords then
        return { coords = entry.coords, heading = entry.heading or 0.0, dimension = entry.dimension or 0, source = 'live' }
    end

    local park = VehicleParking.LoadVehicleParkingPosition(uid)
    if park then
        return {
            coords    = vector3(tonumber(park.coords_x), tonumber(park.coords_y), tonumber(park.coords_z)),
            heading   = tonumber(park.heading) or 0.0,
            dimension = tonumber(park.dimension) or 0,
            source    = 'parking',
        }
    end

    if Config.VehiclePosition.FallbackToRegistryLastPosition then
        local row = VehicleRegistry.GetByUid(uid)
        if row and row.last_position then
            local ok, data = pcall(json.decode, row.last_position)
            if ok and data and data.x then
                return {
                    coords    = vector3(tonumber(data.x), tonumber(data.y), tonumber(data.z)),
                    heading   = tonumber(data.heading) or 0.0,
                    dimension = tonumber(data.dimension) or 0,
                    source    = 'registry',
                }
            end
        end
    end

    return nil
end

-- ── Dirty / batch flush ──────────────────────────────────────────────────

-- MarkVehiclePositionDirty(uid, stateData?) — dışarıdan tetiklenebilir.
function VehicleParking.MarkVehiclePositionDirty(uid, stateData)
    local entry = VehicleState.GetByUid(uid)
    if not entry then return false end
    if type(stateData) == 'table' then
        if stateData.coords    then entry.coords    = stateData.coords end
        if stateData.heading   then entry.heading   = stateData.heading end
        if stateData.dimension then entry.dimension = stateData.dimension end
    end
    entry.positionDirty = true
    return true
end

function VehicleParking.FlushDirtyVehiclePositions(reason)
    reason = VALID_SAVE_REASONS[reason] and reason or 'interval'
    local count = 0
    for _, entry in pairs(VehicleState.All()) do
        if entry.positionDirty then
            VehicleParking.SaveVehiclePosition(entry.uid, reason)
            count = count + 1
        end
    end
    if count > 0 and Config.VehiclePosition.Debug then
        print(('[x_vehicle] Batch flush: %d araç pozisyonu (%s)'):format(count, reason))
    end
    return count
end

-- ── Periyodik kontrol (dirty işaretleme) + batch flush thread'leri ───────

local function checkVehiclePosition(netId, entry)
    local live = captureVehiclePosition(netId)
    if not live then return end

    local occupied = isVehicleOccupied(netId)
    if occupied and not Config.VehiclePosition.SaveOccupiedVehicles then return end
    if not occupied and not Config.VehiclePosition.SaveUnoccupiedVehicles then return end

    entry.lastCheckedAt = os.time()

    local moved = true
    if entry.coords then
        local dist = #(live.coords - entry.coords)
        local headingDelta = math.abs(live.heading - (entry.heading or 0.0))
        if headingDelta > 180.0 then headingDelta = 360.0 - headingDelta end
        moved = dist >= Config.VehiclePosition.MinMoveDistance
             or headingDelta >= Config.VehiclePosition.MinHeadingChange
             or live.dimension ~= entry.dimension
    end

    entry.coords    = live.coords
    entry.heading   = live.heading
    entry.dimension = live.dimension

    if moved then
        entry.positionDirty = true
    end
end

CreateThread(function()
    while true do
        Wait(Config.VehiclePosition.SaveIntervalSeconds * 1000)
        if Config.VehiclePosition.Enabled then
            for netId, entry in pairs(VehicleState.All()) do
                checkVehiclePosition(netId, entry)
            end
        end
    end
end)

CreateThread(function()
    while true do
        Wait(Config.VehiclePosition.BatchFlushIntervalSeconds * 1000)
        if Config.VehiclePosition.Enabled then
            VehicleParking.FlushDirtyVehiclePositions('interval')
        end
    end
end)

-- ── Spawn/despawn entegrasyonu (server/spawn.lua çağırır) ────────────────

-- RegisterActiveVehicle(uid, netId, spawnedBySource)
-- VehicleState.Register'DAN SONRA çağrılır. Entry'ye pozisyon alanlarını
-- ekler ve vehicle_registry'nin is_spawned/active_net_id/current_dimension
-- bookkeeping'ini günceller.
function VehicleParking.RegisterActiveVehicle(uid, netId, spawnedBySource)
    local entry = VehicleState.Get(netId)
    if not entry then return false end

    local row = VehicleRegistry.GetByUid(uid)
    local ownerCharId = (row and row.owner_type == 'character') and row.owner_id or nil
    local live = captureVehiclePosition(netId)

    entry.ownerCharacterId = ownerCharId
    entry.coords           = live and live.coords or nil
    entry.heading          = live and live.heading or 0.0
    entry.dimension        = live and live.dimension or 0
    entry.positionDirty    = false
    entry.lastSavedAt      = os.time()
    entry.lastCheckedAt    = os.time()

    MySQL.update(
        'UPDATE vehicle_registry SET is_spawned = 1, spawned_by_character_id = ?, active_net_id = ?, current_dimension = ? WHERE id = ?',
        { VehicleBridge.GetCharacterId(spawnedBySource), netId, entry.dimension, uid }
    )
    return true
end

-- UnregisterActiveVehicle(uid, reason)
-- VehicleState.Remove'DAN ÖNCE çağrılır (entity hâlâ varken son pozisyon
-- yakalanır), sonra registry bookkeeping'ini temizler. Park/despawn/disconnect
-- akışlarının ortak çıkış noktası.
function VehicleParking.UnregisterActiveVehicle(uid, reason)
    reason = VALID_SAVE_REASONS[reason] and reason or 'despawn'

    local shouldSave = Config.VehiclePosition.Enabled and (
        (reason == 'despawn'           and Config.VehiclePosition.SaveOnDespawn)
        or (reason == 'park_command'      and Config.VehiclePosition.SaveOnPark)
        or (reason == 'player_disconnect' and Config.VehiclePosition.SaveOnPlayerDropped)
        or reason == 'admin'
    )
    if shouldSave then
        VehicleParking.SaveVehiclePosition(uid, reason)
    end

    MySQL.update(
        'UPDATE vehicle_registry SET is_spawned = 0, spawned_by_character_id = NULL, active_net_id = NULL WHERE id = ?',
        { uid }
    )
    return true
end

-- SetVehicleSpawnedState(uid, isSpawned, netId?) — registry bookkeeping'i
-- register/unregister akışı dışında doğrudan ayarlamak için ince bir setter.
function VehicleParking.SetVehicleSpawnedState(uid, isSpawned, netId)
    MySQL.update(
        'UPDATE vehicle_registry SET is_spawned = ?, active_net_id = ? WHERE id = ?',
        { isSpawned and 1 or 0, (isSpawned and netId) or nil, uid }
    )
    return true
end

-- ── Oyuncu çıkışı ────────────────────────────────────────────────────────
-- Sadece bu karakterin sahip olduğu / spawn ettiği araçlar kaydedilir
-- (config ile tüm yakın araçlara genişletilebilir, ama varsayılan budur —
-- gereksiz yere her aktif aracı taramak istemiyoruz).

AddEventHandler('playerDropped', function()
    local source = source
    if not Config.VehiclePosition.Enabled or not Config.VehiclePosition.SaveOnPlayerDropped then return end

    local charId = VehicleBridge.GetCharacterId(source)
    if not charId then return end

    for _, entry in pairs(VehicleState.All()) do
        if entry.ownerCharacterId == charId or entry.spawnedBy == charId then
            VehicleParking.SaveVehiclePosition(entry.uid, 'player_disconnect', source)
        end
    end
end)

-- ── Resource restart / stop ──────────────────────────────────────────────

-- Restart sonrası hiçbir araç gerçekten spawn değil; crash sonrası SQL'de
-- kalmış olabilecek stale is_spawned bayraklarını temizle.
AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    MySQL.update('UPDATE vehicle_registry SET is_spawned = 0, spawned_by_character_id = NULL, active_net_id = NULL WHERE is_spawned = 1')
end)

-- Resource stop: tüm aktif araçları paralel flush et (sıralı await yerine —
-- N aracı tek tek beklemek yerine hepsini aynı anda atıp tamamlanmasını bekle).
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if not Config.VehiclePosition.Enabled or not Config.VehiclePosition.SaveOnResourceStop then return end

    local entries = {}
    for netId, entry in pairs(VehicleState.All()) do
        entries[#entries + 1] = { uid = entry.uid, netId = netId, entry = entry }
    end

    local total = #entries
    if total == 0 then
        print('[x_vehicle] Resource durduruluyor: aktif araç yok.')
        return
    end

    local completed, succeeded = 0, 0

    for _, item in ipairs(entries) do
        CreateThread(function()
            local live = captureVehiclePosition(item.netId)
            local coords, heading, dimension
            if live then
                coords, heading, dimension = live.coords, live.heading, live.dimension
            elseif item.entry.coords then
                coords, heading, dimension = item.entry.coords, item.entry.heading, item.entry.dimension
            end

            if coords and IsValidVehiclePosition(coords) then
                local state = item.entry.state or {}
                local ok = pcall(function()
                    MySQL.insert.await(SAVE_SQL, {
                        item.uid, item.entry.plate,
                        coords.x, coords.y, coords.z, heading or 0.0, dimension or 0,
                        'world',
                        state.engineHealth, state.bodyHealth, state.tankHealth, state.fuel, state.dirt,
                        1, 'resource_stop',
                    })
                end)
                if ok then succeeded = succeeded + 1 end
            end
            completed = completed + 1
        end)
    end

    local waited = 0
    while completed < total and waited < 5000 do
        Wait(50)
        waited = waited + 50
    end

    print(('[x_vehicle] Resource durduruluyor: %d/%d araç pozisyonu kaydedildi.'):format(succeeded, total))
    LogVehiclePositionAction({
        action  = 'vehicle_position_flush',
        details = { reason = 'resource_stop', saved = succeeded, total = total },
    })
end)
