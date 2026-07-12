-- x_vehicle - GPS Locate (sadece araç sahibi)
-- /arackonum [plate], /vehgps [plate] (alias)

local lastLocateAt = {}  -- source -> os.time() (rate limit)

local function normalizePlate(plate)
    return string.upper((plate or ''):gsub('%s+', ''))
end

-- LocateOwnedVehicle(source, plate) -> (ok: bool, message: string)
function LocateOwnedVehicle(source, plate)
    if not Config.VehiclePosition.Enabled then
        return false, 'Bu sistem şu an kapalı.'
    end

    local now = os.time()
    if lastLocateAt[source] and (now - lastLocateAt[source]) < Config.VehiclePosition.LocateCooldownSeconds then
        LogVehiclePositionAction({
            action       = 'exploit_attempt',
            actorCharId  = VehicleBridge.GetCharacterId(source),
            actorName    = VehicleBridge.GetCharacterName(source),
            actorLicense = VehicleBridge.GetPlayerLicense(source),
            details      = { reason = 'locate_rate_limit', plate = plate },
        })
        return false, 'Çok hızlı, biraz bekle.'
    end
    lastLocateAt[source] = now

    local cleanPlate = normalizePlate(plate)
    if cleanPlate == '' then return false, 'Kullanım: /arackonum [plaka]' end

    local row = VehicleRegistry.GetByPlate(cleanPlate)
    if not row then
        return false, 'Bu plakada kayıtlı bir araç bulunamadı.'
    end

    local charId = VehicleBridge.GetCharacterId(source)
    if not charId then return false, 'Karakter yüklenmedi.' end

    local isOwner = row.owner_type == 'character' and tostring(row.owner_id) == tostring(charId)
    local hasKeyAccess = Config.VehiclePosition.AllowLocateWithKeys and VehicleKeys.HasAccess(source, row.id)

    if Config.VehiclePosition.AllowLocateOnlyOwnedVehicles and not isOwner and not hasKeyAccess then
        LogVehiclePositionAction({
            action       = 'vehicle_location_denied_not_owner',
            vehicleUid   = row.id,
            plate        = cleanPlate,
            actorCharId  = charId,
            actorName    = VehicleBridge.GetCharacterName(source),
            actorLicense = VehicleBridge.GetPlayerLicense(source),
        })
        return false, 'Bu araç sana ait değil.'
    end

    -- Impound'daysa konum yerine pound lokasyonu (varsa)
    if row.is_impounded == 1 then
        local imp = VehicleImpound.GetStatus(row.id)
        local lot = imp and imp.lot and Config.ImpoundLots[imp.lot]
        if lot then
            TriggerClientEvent('x_vehicle:client:setVehicleWaypoint', source, {
                plate = cleanPlate, x = lot.x, y = lot.y, z = lot.z, label = lot.label .. ' (Pound)',
            })
            return true, ('Araç pound\'da: %s. Konum GPS\'te işaretlendi.'):format(lot.label)
        end
        return false, 'Araç pound\'da.'
    end

    local pos = VehicleParking.GetVehicleLastPosition(row.id)
    if not pos then
        return false, 'Bu aracın kayıtlı konumu bulunamadı.'
    end

    if Config.VehiclePosition.MaxLocateDistance then
        local ped = GetPlayerPed(source)
        if ped and ped ~= 0 then
            local myCoords = GetEntityCoords(ped)
            if #(myCoords - pos.coords) > Config.VehiclePosition.MaxLocateDistance then
                return false, 'Araç GPS menzili dışında.'
            end
        end
    end

    TriggerClientEvent('x_vehicle:client:setVehicleWaypoint', source, {
        plate = cleanPlate, x = pos.coords.x, y = pos.coords.y, z = pos.coords.z, label = row.model,
    })

    LogVehiclePositionAction({
        action       = 'vehicle_location_marked',
        vehicleUid   = row.id,
        plate        = cleanPlate,
        actorCharId  = charId,
        actorName    = VehicleBridge.GetCharacterName(source),
        actorLicense = VehicleBridge.GetPlayerLicense(source),
        newPosition  = { x = pos.coords.x, y = pos.coords.y, z = pos.coords.z },
        details      = { positionSource = pos.source },
    })

    return true, ('Araç konumu GPS\'te işaretlendi: %s'):format(cleanPlate)
end

local function handleLocateCommand(source, args)
    local plate = args[1]
    if not plate then
        VehicleBridge.SendChatMessage(source, 'error', 'Kullanım: /arackonum [plaka]')
        return
    end
    local ok, message = LocateOwnedVehicle(source, plate)
    VehicleBridge.SendChatMessage(source, ok and 'success' or 'error', message)
end

RegisterCommand('arackonum', function(source, args, _) handleLocateCommand(source, args) end, false)
RegisterCommand('vehgps',    function(source, args, _) handleLocateCommand(source, args) end, false)

AddEventHandler('playerDropped', function()
    lastLocateAt[source] = nil
end)
