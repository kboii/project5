-- x_vehicle - Ownership (sahiplik & transfer)

VehicleOwnership = {}

-- Sahiplik devret
function VehicleOwnership.Transfer(uid, toOwnerType, toOwnerId, transferType, actorData, price)
    if not VehicleDefs.ValidOwnerType(toOwnerType) then return false, 'gecersiz ownerType' end
    local row = VehicleRegistry.GetByUid(uid)
    if not row then return false, 'araç bulunamadı' end
    if row.is_impounded == 1 then return false, 'araç poundda, transfer yapılamaz' end

    -- Ücret ödemesi
    if price and price > 0 then
        if toOwnerType == 'character' then
            local paid = VehicleBridge.RemoveBankMoney(tostring(toOwnerId), price, 'vehicle_purchase')
            if not paid then return false, 'yetersiz bakiye' end
            if row.owner_type == 'character' then
                VehicleBridge.AddBankMoney(tostring(row.owner_id), price, 'vehicle_sale')
            end
        end
    end

    MySQL.update.await(
        'UPDATE vehicle_registry SET owner_type = ?, owner_id = ?, updated_at = NOW() WHERE id = ?',
        { toOwnerType, tostring(toOwnerId), uid }
    )

    MySQL.insert(
        [[INSERT INTO vehicle_ownership_history
            (vehicle_uid, from_owner_id, from_owner_type, to_owner_id, to_owner_type, transfer_type, price, actor_char_id)
          VALUES (?,?,?,?,?,?,?,?)]],
        { uid, tostring(row.owner_id), row.owner_type, tostring(toOwnerId), toOwnerType, transferType or 'transfer', price or 0, actorData and actorData.charId }
    )

    VehicleLog.Transfer({
        vehicleUid   = uid,
        actorCharId  = actorData and actorData.charId,
        actorName    = actorData and actorData.name,
        actorLicense = actorData and actorData.license,
        details      = {
            fromOwnerType = row.owner_type, fromOwnerId = row.owner_id,
            toOwnerType   = toOwnerType,    toOwnerId   = tostring(toOwnerId),
            transferType  = transferType,   price       = price,
        },
    })

    return true, nil
end

-- Sahiplik geçmişini getir
function VehicleOwnership.GetHistory(uid)
    return MySQL.query.await(
        'SELECT * FROM vehicle_ownership_history WHERE vehicle_uid = ? ORDER BY transferred_at DESC LIMIT 50',
        { uid }
    )
end

-- Karakterin sahip olduğu araçlar
function VehicleOwnership.GetCharacterVehicles(charId)
    return VehicleRegistry.GetByOwner('character', charId)
end