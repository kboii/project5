-- x_vehicle - Impound

VehicleImpound = {}

function VehicleImpound.Impound(uid, actorData, reason, fee, lotName)
    local row = VehicleRegistry.GetByUid(uid)
    if not row then return false, 'araç bulunamadı' end
    if row.is_impounded and row.is_impounded ~= 0 then return false, 'araç zaten poundda' end

    local lot = Config.ImpoundLots[lotName or 'main'] or Config.ImpoundLots['main']
    local finalFee = fee or Config.DefaultImpoundFee

    MySQL.update.await('UPDATE vehicle_registry SET is_impounded = 1 WHERE id = ?', { uid })
    MySQL.insert.await(
        [[INSERT INTO vehicle_impounds (vehicle_uid, reason, impound_fee, impounded_by_char_id, lot_name)
          VALUES (?,?,?,?,?)]],
        { uid, reason or 'belirtilmedi', finalFee, actorData and actorData.charId or nil, lot and lot.label or 'Ana Pound' }
    )

    VehicleLog.Impound({
        vehicleUid   = uid,
        actorCharId  = actorData and actorData.charId,
        actorName    = actorData and actorData.name,
        actorLicense = actorData and actorData.license,
        details      = { reason = reason, fee = finalFee, lot = lotName },
    })
    return true, nil
end

function VehicleImpound.Release(uid, payerSource, actorData)
    local row = VehicleRegistry.GetByUid(uid)
    if not row then return false, 'araç bulunamadı' end
    if row.is_impounded ~= 1 then return false, 'araç poundda değil' end

    local impRow = MySQL.single.await(
        'SELECT * FROM vehicle_impounds WHERE vehicle_uid = ? AND released_at IS NULL ORDER BY impounded_at DESC LIMIT 1',
        { uid }
    )
    if not impRow then return false, 'impound kaydı bulunamadı' end

    local fee = tonumber(impRow.impound_fee) or 0
    if fee > 0 and payerSource then
        local charId = VehicleBridge.GetCharacterId(payerSource)
        if charId then
            local paid = VehicleBridge.RemoveBankMoney(tostring(charId), fee, 'impound_fee')
            if not paid then return false, 'yetersiz bakiye (ücret: $' .. fee .. ')' end
        end
    end

    MySQL.update.await('UPDATE vehicle_registry SET is_impounded = 0 WHERE id = ?', { uid })
    MySQL.update.await(
        'UPDATE vehicle_impounds SET released_at = NOW(), released_by_char_id = ? WHERE id = ?',
        { actorData and actorData.charId or nil, impRow.id }
    )

    VehicleLog.ReleaseImpound({
        vehicleUid   = uid,
        actorCharId  = actorData and actorData.charId,
        actorName    = actorData and actorData.name,
        actorLicense = actorData and actorData.license,
        details      = { fee = fee },
    })
    return true, nil
end

function VehicleImpound.GetStatus(uid)
    local row = VehicleRegistry.GetByUid(uid)
    if not row then return nil end
    if row.is_impounded ~= 1 then return { impounded = false } end
    local impRow = MySQL.single.await(
        'SELECT * FROM vehicle_impounds WHERE vehicle_uid = ? AND released_at IS NULL ORDER BY impounded_at DESC LIMIT 1',
        { uid }
    )
    return {
        impounded = true,
        fee       = impRow and tonumber(impRow.impound_fee) or Config.DefaultImpoundFee,
        reason    = impRow and impRow.reason or '',
        lot       = impRow and impRow.lot_name or '',
        since     = impRow and impRow.impounded_at or '',
    }
end