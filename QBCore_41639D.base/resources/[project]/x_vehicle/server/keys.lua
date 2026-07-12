-- x_vehicle - Keys (anahtar yonetimi, 2 katman: DB + envanter)

VehicleKeys = {}

-- DB katmani: karakter bir araca erisim hakkina sahip mi?
function VehicleKeys.HasDBKey(charId, vehicleUid)
    local row = MySQL.single.await(
        'SELECT id FROM vehicle_keys WHERE vehicle_uid = ? AND char_id = ? AND is_active = 1 LIMIT 1',
        { vehicleUid, tostring(charId) }
    )
    return row ~= nil
end

-- DB anahtari ekle
function VehicleKeys.GiveDBKey(charId, vehicleUid, grantedBy)
    if VehicleKeys.HasDBKey(charId, vehicleUid) then return true end
    MySQL.insert.await(
        [[INSERT IGNORE INTO vehicle_keys (vehicle_uid, char_id, granted_by_char_id, is_active)
          VALUES (?,?,?,1)]],
        { vehicleUid, tostring(charId), grantedBy and tostring(grantedBy) or nil }
    )
    return true
end

-- DB anahtarini kaldır
function VehicleKeys.RevokeDBKey(charId, vehicleUid)
    MySQL.update.await(
        'UPDATE vehicle_keys SET is_active = 0 WHERE vehicle_uid = ? AND char_id = ?',
        { vehicleUid, tostring(charId) }
    )
end

-- Araç sahibine otomatik anahtar ver (kayıt anında çağrılır)
function VehicleKeys.GiveOwnerKey(charId, vehicleUid, source)
    VehicleKeys.GiveDBKey(charId, vehicleUid, charId)
    if source then
        local row = VehicleRegistry.GetByUid(vehicleUid)
        local plate = row and row.plate or 'BILINMIYOR'
        VehicleBridge.GiveKeyItem(source, vehicleUid, plate)
    end
end

-- Oyuncu anahtara sahip mi? (DB + envanter her ikisini kontrol eder)
function VehicleKeys.HasAccess(source, vehicleUid)
    local charId = VehicleBridge.GetCharacterId(source)
    if not charId then return false end
    if VehicleKeys.HasDBKey(charId, vehicleUid) then return true end
    -- Envanter katmanı (item)
    if Config.UseKeysAsItems then
        return VehicleBridge.HasKeyItem(source, vehicleUid)
    end
    return false
end

-- Oyuncuya anahtar ver (DB + item)
function VehicleKeys.Give(source, vehicleUid, grantedBySource)
    local charId = VehicleBridge.GetCharacterId(source)
    if not charId then return false, 'karakter bulunamadı' end
    local row = VehicleRegistry.GetByUid(vehicleUid)
    if not row then return false, 'araç bulunamadı' end
    local grantedCharId = grantedBySource and VehicleBridge.GetCharacterId(grantedBySource) or nil
    VehicleKeys.GiveDBKey(charId, vehicleUid, grantedCharId)
    VehicleBridge.GiveKeyItem(source, vehicleUid, row.plate)
    VehicleLog.KeyGiven({
        vehicleUid   = vehicleUid,
        actorCharId  = grantedCharId,
        actorName    = grantedBySource and VehicleBridge.GetCharacterName(grantedBySource) or 'system',
        actorLicense = grantedBySource and VehicleBridge.GetPlayerLicense(grantedBySource) or nil,
        details      = { targetCharId = charId },
    })
    return true, nil
end

-- Anahtarı geri al (DB + item)
function VehicleKeys.Revoke(targetCharId, vehicleUid, revokedBySource)
    VehicleKeys.RevokeDBKey(targetCharId, vehicleUid)
    -- Envanter: oyuncu online ise item kaldır
    for _, src in ipairs(GetPlayers()) do
        local cid = VehicleBridge.GetCharacterId(tonumber(src))
        if tostring(cid) == tostring(targetCharId) then
            VehicleBridge.RemoveKeyItem(tonumber(src), vehicleUid)
            break
        end
    end
    VehicleLog.KeyRevoked({
        vehicleUid   = vehicleUid,
        actorCharId  = revokedBySource and VehicleBridge.GetCharacterId(revokedBySource) or nil,
        actorName    = revokedBySource and VehicleBridge.GetCharacterName(revokedBySource) or 'system',
        actorLicense = revokedBySource and VehicleBridge.GetPlayerLicense(revokedBySource) or nil,
        details      = { targetCharId = targetCharId },
    })
end

-- Araçtaki tüm anahtarları listele
function VehicleKeys.GetAll(vehicleUid)
    return MySQL.query.await(
        'SELECT * FROM vehicle_keys WHERE vehicle_uid = ? AND is_active = 1',
        { vehicleUid }
    )
end

-- Tüm anahtarları iptal et (araç transfer/imha anında)
function VehicleKeys.RevokeAll(vehicleUid)
    MySQL.update.await('UPDATE vehicle_keys SET is_active = 0 WHERE vehicle_uid = ?', { vehicleUid })
end