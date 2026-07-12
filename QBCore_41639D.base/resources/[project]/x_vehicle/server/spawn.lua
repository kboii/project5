-- x_vehicle - Spawn / Despawn

VehicleSpawn = {}

-- uid -> dimension: Spawn() çağrısı ile spawnCallback arasındaki async
-- boşlukta hedef dimension'ı taşır (client netId döndürene kadar uygulanamaz).
local pendingDimension = {}

-- Aracı spawn et: kayıttan model/state/mods alır, client'a gönderir
function VehicleSpawn.Spawn(source, uid, spawnCoords, spawnHeading, skipAccessCheck, spawnDimension)
    local row = VehicleRegistry.GetByUid(uid)
    if not row then return false, 'araç bulunamadı' end
    if not row.is_active or row.is_active == 0 then return false, 'araç aktif değil' end
    if row.is_impounded and row.is_impounded ~= 0 then return false, 'araç poundda' end

    -- Zaten spawn'lanmış mı?
    if VehicleState.GetByUid(uid) then return false, 'araç zaten çağrılmış' end

    -- Erişim kontrolü (admin bypass destekli)
    if not skipAccessCheck then
        if not VehicleKeys.HasAccess(source, uid) then
            local charId = VehicleBridge.GetCharacterId(source)
            if not (row.owner_type == 'character' and tostring(row.owner_id) == tostring(charId)) then
                return false, 'bu araca erişim yetkiniz yok'
            end
        end
    end

    local stateTable = VehicleDefs.NormalizeState(row.state_json)
    local modsTable  = VehicleDefs.NormalizeMods(row.mods_json)

    -- Spawn anında araç her zaman kilitsiz açılır
    stateTable.locked = false

    -- Kalıcı hasar kapalıysa (Config.EnablePersistentDamage=false) araç her
    -- zaman tam sağlıkla/temiz spawn olur. DB'deki kayıt DEĞİŞMEZ — sadece bu
    -- spawn anında client'a gönderilen değer override edilir; oyuncu sürmeye
    -- başlayınca periyodik state senkronu zaten yeni (sağlıklı) değeri yazar.
    if not Config.EnablePersistentDamage then
        stateTable.engineHealth = Config.DefaultEngineHealth
        stateTable.bodyHealth   = Config.DefaultBodyHealth
        stateTable.tankHealth   = Config.DefaultTankHealth
        stateTable.dirt         = 0.0
    end

    local heading = spawnHeading or 0.0
    pendingDimension[uid] = spawnDimension or 0

    TriggerClientEvent('x_vehicle:spawnVehicle', source, {
        uid     = uid,
        model   = row.model,
        plate   = row.plate,
        state   = stateTable,
        mods    = modsTable,
        coords  = spawnCoords and { x = spawnCoords.x, y = spawnCoords.y, z = spawnCoords.z } or nil,
        heading = heading,
    })
    return true, nil
end

-- Client spawn callback: netId döner
RegisterNetEvent('x_vehicle:spawnCallback', function(uid, netId)
    local source = source
    if not uid or not netId then return end

    local row = VehicleRegistry.GetByUid(uid)
    if not row then return end

    local stateTable = VehicleDefs.NormalizeState(row.state_json)
    local modsTable  = VehicleDefs.NormalizeMods(row.mods_json)
    local charId     = VehicleBridge.GetCharacterId(source)
    local name       = VehicleBridge.GetCharacterName(source)

    stateTable.locked = false
    VehicleState.Register(netId, uid, row.plate, row.model, stateTable, modsTable, charId)

    -- Bekleyen dimension varsa uygula (vehicle_parking/registry'den restore edilmiş olabilir)
    local dimension = pendingDimension[uid]
    pendingDimension[uid] = nil
    if dimension and dimension ~= 0 then
        local veh = NetworkGetEntityFromNetworkId(netId)
        if veh and veh ~= 0 then
            SetEntityRoutingBucket(veh, dimension)
        end
    end

    -- Pozisyon takibini başlat (VehicleParking, server/parking.lua)
    if Config.VehiclePosition.Enabled then
        VehicleParking.RegisterActiveVehicle(uid, netId, source)
    end

    VehicleLog.Spawn({
        vehicleUid   = uid,
        actorCharId  = charId,
        actorName    = name,
        actorLicense = VehicleBridge.GetPlayerLicense(source),
        details      = { netId = netId, plate = row.plate },
    })

    -- Spawn sonrası kilit durumunu uid ile bildir
    TriggerClientEvent('x_vehicle:setLockState', source, uid, false)
end)

-- Despawn
function VehicleSpawn.Despawn(source, uid)
    local entry = VehicleState.GetByUid(uid)
    if not entry then return false, 'araç aktif değil' end

    local row = VehicleRegistry.GetByUid(uid)
    if row then
        -- Erişim kontrolü
        if source then
            if not VehicleKeys.HasAccess(source, uid) then
                local charId = VehicleBridge.GetCharacterId(source)
                if not (row.owner_type == 'character' and tostring(row.owner_id) == tostring(charId)) then
                    return false, 'bu araca erişim yetkiniz yok'
                end
            end
        end
    end

    local netId = VehicleState.GetNetId(uid)
    -- State kaydet
    if entry.dirty then
        VehicleRegistry.SaveState(uid, entry.state, entry.mods)
    end

    -- Pozisyonu kaydet + registry bookkeeping'i temizle (entity silinmeden önce)
    if Config.VehiclePosition.Enabled then
        VehicleParking.UnregisterActiveVehicle(uid, 'despawn')
    end

    -- Client'a despawn komutu
    TriggerClientEvent('x_vehicle:despawnVehicle', -1, netId)

    local charId = source and VehicleBridge.GetCharacterId(source) or nil
    VehicleLog.Despawn({
        vehicleUid   = uid,
        actorCharId  = charId,
        actorName    = source and VehicleBridge.GetCharacterName(source) or 'system',
        actorLicense = source and VehicleBridge.GetPlayerLicense(source) or nil,
        details      = { netId = netId },
    })

    VehicleState.Remove(netId)
    return true, nil
end

-- Client'tan gelen state güncellemesi (fuel, mileage, damage vb.)
RegisterNetEvent('x_vehicle:updateState', function(netId, newState)
    local source = source
    -- Güvenlik: sadece sürücü gönderebilir
    local entry = VehicleState.Get(netId)
    if not entry then return end
    -- Temel validasyon
    if type(newState) ~= 'table' then return end
    newState.fuel         = math.max(0, math.min(100, tonumber(newState.fuel)         or entry.state.fuel))
    newState.engineHealth = math.max(0, math.min(1000, tonumber(newState.engineHealth) or entry.state.engineHealth))
    newState.bodyHealth   = math.max(0, math.min(1000, tonumber(newState.bodyHealth)   or entry.state.bodyHealth))
    newState.tankHealth   = math.max(0, math.min(1000, tonumber(newState.tankHealth)   or entry.state.tankHealth))
    newState.mileage      = math.max(0, tonumber(newState.mileage) or entry.state.mileage)
    newState.locked       = newState.locked ~= false
    newState.engineOn     = newState.engineOn == true
    newState.dirt         = math.max(0, math.min(15, tonumber(newState.dirt) or 0))
    newState.extras       = type(newState.extras) == 'table' and newState.extras or {}
    VehicleState.UpdateState(netId, newState)
end)

-- Mod güncellemesi
RegisterNetEvent('x_vehicle:updateMods', function(netId, newMods)
    local entry = VehicleState.Get(netId)
    if not entry then return end
    if type(newMods) ~= 'table' then return end
    VehicleState.UpdateMods(netId, newMods)
end)