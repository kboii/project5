-- x_vehicle - Main server (event'ler, exports, bootstrap)

-- Araç girişinde bilgi göster
RegisterNetEvent('x_vehicle:requestVehicleInfo', function(plate)
    local source = source
    local cleanPlate = string.upper(plate:gsub('%s+', ''))
    if Config.Debug then print('[x_vehicle] requestVehicleInfo plate=' .. cleanPlate) end

    local row = VehicleRegistry.GetByPlate(cleanPlate)
    if not row then
        if Config.Debug then print('[x_vehicle] requestVehicleInfo: plaka DB\'de yok: ' .. cleanPlate) end
        return
    end

    local state = VehicleDefs.NormalizeState(row.state_json)

    local ownerName = 'Bilinmiyor'
    if row.owner_type == 'character' then
        local charRow = MySQL.single.await('SELECT charinfo FROM players WHERE citizenid = ? LIMIT 1', { row.owner_id })
        if charRow and charRow.charinfo then
            local ok, info = pcall(json.decode, charRow.charinfo)
            if ok and info then
                ownerName = (info.firstname or '') .. ' ' .. (info.lastname or '')
                ownerName = ownerName:match('^%s*(.-)%s*$')
            end
        end
    elseif row.owner_type == 'faction' then
        ownerName = 'Faction #' .. row.owner_id
    elseif row.owner_type == 'business' then
        ownerName = 'İşletme #' .. row.owner_id
    elseif row.owner_type == 'government' then
        ownerName = 'Devlet'
    elseif row.owner_type == 'system' then
        ownerName = 'Sistem'
    end

    -- Canlı state varsa (araç aktif) kilit durumunu oradan al
    local liveEntry = VehicleState.GetByUid(row.id)
    local isLocked  = liveEntry and liveEntry.state.locked or state.locked or false

    if Config.Debug then print('[x_vehicle] showVehicleInfo -> src=' .. source .. ' model=' .. row.model .. ' owner=' .. ownerName) end

    TriggerClientEvent('x_vehicle:showVehicleInfo', source, {
        model        = row.model,
        plate        = row.plate,
        mileage      = state.mileage or 0,
        engineHealth = state.engineHealth or 1000,
        bodyHealth   = state.bodyHealth or 1000,
        ownerName    = ownerName,
        locked       = isLocked,
        forSale      = false,
        salePrice    = 0,
    })
end)

-- Sigorta süresi dolmuşları temizle (her 10 dakikada)
CreateThread(function()
    while true do
        Wait(600000)
        VehicleInsurance.ExpireOld()
    end
end)

-- QBCore player loaded
AddEventHandler('QBCore:Server:PlayerLoaded', function(player)
    local src    = player.PlayerData.source
    local charId = player.PlayerData.citizenid
    if not charId then return end
    -- Anahtarsız ama DB'de kayıtlı anahtarları olan araçlar için item yeniden ver
    if Config.UseKeysAsItems then
        CreateThread(function()
            local keys = MySQL.query.await(
                'SELECT vk.vehicle_uid, vr.plate FROM vehicle_keys vk JOIN vehicle_registry vr ON vr.id = vk.vehicle_uid WHERE vk.char_id = ? AND vk.is_active = 1 AND vr.is_active = 1',
                { tostring(charId) }
            )
            if not keys then return end
            for _, k in ipairs(keys) do
                -- item yoksa ver
                if not VehicleBridge.HasKeyItem(src, k.vehicle_uid) then
                    VehicleBridge.GiveKeyItem(src, k.vehicle_uid, k.plate)
                end
            end
        end)
    end
end)

-- Exports --

exports('RegisterVehicle', function(params)
    local uid, err, plate, vin = VehicleRegistry.Register(params)
    return uid, err, plate, vin
end)

exports('GetVehicleByUid', function(uid)
    return VehicleRegistry.GetByUid(uid)
end)

exports('GetVehicleByPlate', function(plate)
    return VehicleRegistry.GetByPlate(plate)
end)

exports('GetVehicleByVin', function(vin)
    return VehicleRegistry.GetByVin(vin)
end)

exports('GetCharacterVehicles', function(charId)
    return VehicleGarage.GetCharacterVehicles(charId)
end)

exports('SpawnVehicle', function(source, uid, coords, heading)
    return VehicleSpawn.Spawn(source, uid, coords, heading)
end)

exports('DespawnVehicle', function(source, uid)
    return VehicleSpawn.Despawn(source, uid)
end)

exports('TransferVehicle', function(uid, toOwnerType, toOwnerId, transferType, actorData, price)
    return VehicleOwnership.Transfer(uid, toOwnerType, toOwnerId, transferType, actorData, price)
end)

exports('GiveVehicleKey', function(source, uid, grantedBySource)
    return VehicleKeys.Give(source, uid, grantedBySource)
end)

exports('RevokeVehicleKey', function(targetCharId, uid, revokedBySource)
    VehicleKeys.Revoke(targetCharId, uid, revokedBySource)
end)

exports('HasVehicleAccess', function(source, uid)
    return VehicleKeys.HasAccess(source, uid)
end)

exports('GetVehicleKeys', function(uid)
    return VehicleKeys.GetAll(uid)
end)

exports('ImpoundVehicle', function(uid, actorData, reason, fee, lot)
    return VehicleImpound.Impound(uid, actorData, reason, fee, lot)
end)

exports('ReleaseFromImpound', function(uid, payerSource, actorData)
    return VehicleImpound.Release(uid, payerSource, actorData)
end)

exports('GetImpoundStatus', function(uid)
    return VehicleImpound.GetStatus(uid)
end)

exports('CreateInsurance', function(uid, ownerCharId, coverageType, payerSource)
    return VehicleInsurance.Create(uid, ownerCharId, coverageType, payerSource)
end)

exports('IsVehicleInsured', function(uid)
    return VehicleInsurance.IsValid(uid)
end)

exports('GetActiveVehicleState', function(netId)
    return VehicleState.Get(netId)
end)

exports('GetActiveVehicleByUid', function(uid)
    return VehicleState.GetByUid(uid)
end)

exports('GetNetIdByUid', function(uid)
    local netId = VehicleState.GetNetId(uid)
    if not netId then return nil end
    -- Savunma amaçlı ikinci kontrol: entityRemoved hook'u (server/state.lua)
    -- normalde bunu zaten temizler, ama bir yarış durumunda yetişemezse,
    -- netId'nin hâlâ GERÇEK bir entity'ye karşılık geldiğini burada tekrar
    -- doğruluyoruz. FiveM network ID'leri silinen entity'lerden sonra
    -- yeniden kullanılabildiği için, bu kontrol olmadan tamamen alakasız
    -- bir entity (ped, başka araç) döndürülebilir.
    -- NOT: NetworkDoesEntityExistWithNetworkId CLIENT-ONLY bir native'dir —
    -- server tarafında DoesEntityExist(NetworkGetEntityFromNetworkId(netId))
    -- kombinasyonu kullanılır (bu kod server_scripts altında çalışıyor).
    if not DoesEntityExist(NetworkGetEntityFromNetworkId(netId)) then
        VehicleState.Remove(netId)
        return nil
    end
    return netId
end)

exports('ChangePlate', function(uid, newPlate, actorData)
    return VehicleRegistry.ChangePlate(uid, newPlate, actorData)
end)

exports('SetVehicleStolen', function(uid, isStolen, actorData)
    VehicleRegistry.SetStolen(uid, isStolen, actorData)
end)

exports('GetOwnershipHistory', function(uid)
    return VehicleOwnership.GetHistory(uid)
end)

exports('GetVehicleByOwner', function(ownerType, ownerId)
    return VehicleRegistry.GetByOwner(ownerType, ownerId)
end)

-- Vehicle Position Persistence / Parking / GPS Locate --

exports('SaveVehiclePosition', function(uid, reason, actorSource, cb)
    return VehicleParking.SaveVehiclePosition(uid, reason, actorSource, cb)
end)

exports('LoadVehicleParkingPosition', function(uid)
    return VehicleParking.LoadVehicleParkingPosition(uid)
end)

exports('GetVehicleLastPosition', function(uid)
    return VehicleParking.GetVehicleLastPosition(uid)
end)

exports('SetVehicleLastPosition', function(uid, positionData, reason, actorSource, cb)
    return VehicleParking.SetVehicleLastPosition(uid, positionData, reason, actorSource, cb)
end)

exports('MarkVehiclePositionDirty', function(uid, stateData)
    return VehicleParking.MarkVehiclePositionDirty(uid, stateData)
end)

exports('FlushDirtyVehiclePositions', function(reason)
    return VehicleParking.FlushDirtyVehiclePositions(reason)
end)

exports('LocateOwnedVehicle', function(source, plate)
    return LocateOwnedVehicle(source, plate)
end)

exports('SetVehicleSpawnedState', function(uid, isSpawned, netId)
    return VehicleParking.SetVehicleSpawnedState(uid, isSpawned, netId)
end)

exports('RegisterActiveVehicle', function(uid, netId, spawnedBySource)
    return VehicleParking.RegisterActiveVehicle(uid, netId, spawnedBySource)
end)

exports('UnregisterActiveVehicle', function(uid, reason)
    return VehicleParking.UnregisterActiveVehicle(uid, reason)
end)

-- Motor calistir/durdur yetki kontrolü — client kendi başına "benim aracım"
-- diyemez (bagaj/torpido ile AYNI desen, VehicleKeys.HasAccess). Anahtarı
-- olmayan biri sürücü koltuğuna oturup Y'ye basınca motoru açabiliyordu,
-- bu istismar burada kapatıldı.
RegisterNetEvent('x_vehicle:requestEngineToggle', function(uid)
    local source = source
    if not VehicleKeys.HasAccess(source, uid) then
        TriggerClientEvent('x_vehicle:engineToggleDenied', source)
        return
    end
    TriggerClientEvent('x_vehicle:engineToggleGranted', source, uid)
end)

-- Bagaj aç (server event)
RegisterNetEvent('x_vehicle:openTrunkServer', function(uid, plate, grid)
    local source = source
    if not VehicleKeys.HasAccess(source, uid) then return end
    VehicleBridge.OpenTrunk(source, uid, plate, grid)
end)

-- Torpido aç (server event)
RegisterNetEvent('x_vehicle:openGloveboxServer', function(uid, plate, grid)
    local source = source
    if not VehicleKeys.HasAccess(source, uid) then return end
    VehicleBridge.OpenGlovebox(source, uid, plate, grid)
end)