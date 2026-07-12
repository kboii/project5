-- x_vehicle - Registry (plate/VIN uretimi + kayit)

VehicleRegistry = {}

local function generatePlate()
    local chars = 'ABCDEFGHJKLMNPRSTUVWXYZ'
    local digits = '0123456789'
    local prefix = Config.PlatePrefix
    local result = prefix
    for i = 1, 3 do
        local idx = math.random(1, #chars)
        result = result .. string.sub(chars, idx, idx)
    end
    for i = 1, 3 do
        local idx = math.random(1, #digits)
        result = result .. string.sub(digits, idx, idx)
    end
    return result
end

local function generateVin()
    local chars = 'ABCDEFGHJKLMNPRSTUVWXYZ0123456789'
    local prefix = Config.VinPrefix
    local result = prefix
    for i = 1, 17 - #prefix do
        local idx = math.random(1, #chars)
        result = result .. string.sub(chars, idx, idx)
    end
    return result
end

local function isPlateAvailable(plate)
    local row = MySQL.single.await('SELECT id FROM vehicle_registry WHERE plate = ? LIMIT 1', { plate })
    return row == nil
end

local function isVinAvailable(vin)
    local row = MySQL.single.await('SELECT id FROM vehicle_registry WHERE vin = ? LIMIT 1', { vin })
    return row == nil
end

local function generateUniquePlate()
    for _ = 1, 20 do
        local plate = generatePlate()
        if isPlateAvailable(plate) then return plate end
    end
    return nil
end

local function generateUniqueVin()
    for _ = 1, 20 do
        local vin = generateVin()
        if isVinAvailable(vin) then return vin end
    end
    return nil
end

-- Yeni araç kaydet. ownerType: 'character'|'faction'|'business'|'government'|'system'
function VehicleRegistry.Register(params)
    -- params: model, ownerType, ownerId (charId/factionId/etc), actorCharId, actorName,
    --   actorLicense, customPlate, customVin, color1/color2 (opsiyonel, GTA renk index'i —
    --   verilmezse aracın kendi varsayılan boyası kalır, SetVehicleColours hiç çağrılmaz)
    if not params.model then return nil, 'model gerekli' end
    if not VehicleDefs.ValidOwnerType(params.ownerType or '') then return nil, 'gecersiz ownerType' end

    local plate = params.customPlate
    if plate then
        if not isPlateAvailable(plate) then return nil, 'plaka zaten kullanımda' end
    else
        plate = generateUniquePlate()
        if not plate then return nil, 'plaka üretilemedi' end
    end

    local vin = params.customVin
    if vin then
        if not isVinAvailable(vin) then return nil, 'VIN zaten kullanımda' end
    else
        vin = generateUniqueVin()
        if not vin then return nil, 'VIN üretilemedi' end
    end

    local defaultState = VehicleDefs.NormalizeState(nil)
    if params.color1 then
        defaultState.color1 = tonumber(params.color1)
        defaultState.color2 = tonumber(params.color2) or defaultState.color1
    end
    local uid = MySQL.insert.await(
        [[INSERT INTO vehicle_registry
            (model, plate, vin, owner_type, owner_id, state_json, mods_json, is_active)
          VALUES (?,?,?,?,?,?,?,1)]],
        {
            string.lower(params.model),
            plate,
            vin,
            params.ownerType,
            tostring(params.ownerId or 'system'),
            json.encode(defaultState),
            json.encode({}),
        }
    )
    if not uid then return nil, 'DB insert başarısız' end

    -- Sahiplik geçmişi
    MySQL.insert(
        [[INSERT INTO vehicle_ownership_history (vehicle_uid, from_owner_id, from_owner_type, to_owner_id, to_owner_type, transfer_type, actor_char_id)
          VALUES (?,NULL,NULL,?,?,?,?)]],
        { uid, tostring(params.ownerId or 'system'), params.ownerType, 'register', params.actorCharId }
    )

    VehicleLog.Register({
        vehicleUid   = uid,
        actorCharId  = params.actorCharId,
        actorName    = params.actorName,
        actorLicense = params.actorLicense,
        details      = { model = params.model, plate = plate, vin = vin, ownerType = params.ownerType, ownerId = params.ownerId },
    })

    return uid, nil, plate, vin
end

-- UID'den tam kayıt getir
function VehicleRegistry.GetByUid(uid)
    return MySQL.single.await('SELECT * FROM vehicle_registry WHERE id = ?', { uid })
end

-- Plakadan kayıt getir
function VehicleRegistry.GetByPlate(plate)
    return MySQL.single.await('SELECT * FROM vehicle_registry WHERE plate = ?', { plate })
end

-- VIN'den kayıt getir
function VehicleRegistry.GetByVin(vin)
    return MySQL.single.await('SELECT * FROM vehicle_registry WHERE vin = ?', { vin })
end

-- Sahibe göre araç listesi
function VehicleRegistry.GetByOwner(ownerType, ownerId)
    return MySQL.query.await(
        'SELECT * FROM vehicle_registry WHERE owner_type = ? AND owner_id = ? AND is_active = 1',
        { ownerType, tostring(ownerId) }
    )
end

-- Plaka değiştir
function VehicleRegistry.ChangePlate(uid, newPlate, actorData)
    if not isPlateAvailable(newPlate) then return false, 'plaka kullanımda' end
    local row = VehicleRegistry.GetByUid(uid)
    if not row then return false, 'araç bulunamadı' end
    MySQL.update.await('UPDATE vehicle_registry SET plate = ? WHERE id = ?', { newPlate, uid })
    VehicleLog.PlateChange({
        vehicleUid   = uid,
        actorCharId  = actorData and actorData.charId,
        actorName    = actorData and actorData.name,
        actorLicense = actorData and actorData.license,
        details      = { oldPlate = row.plate, newPlate = newPlate },
    })
    return true, nil
end

-- VIN değiştir (sadece admin)
function VehicleRegistry.ChangeVin(uid, newVin, actorData)
    if not isVinAvailable(newVin) then return false, 'VIN kullanımda' end
    local row = VehicleRegistry.GetByUid(uid)
    if not row then return false, 'araç bulunamadı' end
    MySQL.update.await('UPDATE vehicle_registry SET vin = ? WHERE id = ?', { newVin, uid })
    VehicleLog.VinChange({
        vehicleUid   = uid,
        actorCharId  = actorData and actorData.charId,
        actorName    = actorData and actorData.name,
        actorLicense = actorData and actorData.license,
        details      = { oldVin = row.vin, newVin = newVin },
    })
    return true
end

-- Çalıntı işaretle / kaldır
function VehicleRegistry.SetStolen(uid, isStolen, actorData)
    local val = isStolen and 1 or 0
    MySQL.update('UPDATE vehicle_registry SET is_stolen = ? WHERE id = ?', { val, uid })
    if isStolen then
        VehicleLog.MarkStolen({
            vehicleUid   = uid,
            actorCharId  = actorData and actorData.charId,
            actorName    = actorData and actorData.name,
            actorLicense = actorData and actorData.license,
            details      = {},
        })
    end
end

-- State JSON kaydet
function VehicleRegistry.SaveState(uid, stateTable, modsTable)
    MySQL.update(
        'UPDATE vehicle_registry SET state_json = ?, mods_json = ?, updated_at = NOW() WHERE id = ?',
        { json.encode(stateTable), modsTable and json.encode(modsTable) or nil, uid }
    )
end