-- x_vehicle - Server logs
-- Artık x_core'un merkezi system_logs tablosuna yazan ince bir sarmalayıcı.
-- VehicleLog.* çağrı yerleri değişmedi; sadece hedef tablo vehicle_action_logs
-- yerine x_core'un system_logs'u oldu (vehicle_action_logs bozulmadan kalır,
-- geçmiş veri korunur, sadece yeni yazma buradan durdu).

VehicleLog = {}

local function writeLog(action, data)
    local details = {}
    for k, v in pairs(data.details or {}) do details[k] = v end
    details.vehicleUid = data.vehicleUid
    if data.ip then details.ip = data.ip end

    exports['x_core']:LogAction('x_vehicle', {
        action       = action,
        actorLicense = data.actorLicense,
        actorCharId  = data.actorCharId,
        actorName    = data.actorName,
        details      = details,
    })

    if Config.Debug then
        print(string.format('[x_vehicle] LOG %s | uid=%s actor=%s(%s)',
            action, tostring(data.vehicleUid), tostring(data.actorName), tostring(data.actorCharId)))
    end
end

function VehicleLog.Register(data)
    writeLog('register', data)
end

function VehicleLog.Spawn(data)
    writeLog('spawn', data)
end

function VehicleLog.Despawn(data)
    writeLog('despawn', data)
end

function VehicleLog.PlateChange(data)
    writeLog('plate_change', data)
end

function VehicleLog.VinChange(data)
    writeLog('vin_change', data)
end

function VehicleLog.Transfer(data)
    writeLog('transfer', data)
end

function VehicleLog.Impound(data)
    writeLog('impound', data)
end

function VehicleLog.ReleaseImpound(data)
    writeLog('release_impound', data)
end

function VehicleLog.InsuranceCreate(data)
    writeLog('insurance_create', data)
end

function VehicleLog.InsuranceExpire(data)
    writeLog('insurance_expire', data)
end

function VehicleLog.MarkStolen(data)
    writeLog('mark_stolen', data)
end

function VehicleLog.KeyGiven(data)
    writeLog('key_given', data)
end

function VehicleLog.KeyRevoked(data)
    writeLog('key_revoked', data)
end

function VehicleLog.AdminAction(data)
    writeLog('admin_action', data)
end

function VehicleLog.StateSave(data)
    -- sadece debug modda logla, cok sık cağrılır
    if Config.Debug then
        writeLog('state_save', data)
    end
end

-- ── Pozisyon logları ─────────────────────────────────────────────────────────
-- vehicle_action_logs'tan farklı şema (plate + old/new_position diff alanları
-- var) kullandığı için writeLog()'u paylaşmıyordu; x_core'da da aynı şekilde
-- details içine gömülerek tek system_logs'a akıyor.
function LogVehiclePositionAction(params)
    -- params: action, vehicleUid, plate, actorLicense, actorCharId, actorName,
    --         oldPosition (table/nil), newPosition (table/nil), details (table/nil)
    local details = {}
    for k, v in pairs(params.details or {}) do details[k] = v end
    details.vehicleUid = params.vehicleUid
    details.plate      = params.plate

    exports['x_core']:LogAction('x_vehicle', {
        action       = params.action or 'unknown',
        actorLicense = params.actorLicense,
        actorCharId  = params.actorCharId,
        actorName    = params.actorName,
        oldState     = params.oldPosition,
        newState     = params.newPosition,
        details      = details,
    })

    if Config.VehiclePosition.Debug then
        print(string.format('[x_vehicle] POSLOG %s | uid=%s plate=%s',
            tostring(params.action), tostring(params.vehicleUid), tostring(params.plate)))
    end
end
