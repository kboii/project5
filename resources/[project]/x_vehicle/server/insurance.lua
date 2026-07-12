-- x_vehicle - Insurance

VehicleInsurance = {}

local function generatePolicyNumber()
    local chars = 'ABCDEFGHJKLMNPRSTUVWXYZ0123456789'
    local result = 'POL-'
    for i = 1, 10 do
        local idx = math.random(1, #chars)
        result = result .. string.sub(chars, idx, idx)
    end
    return result
end

function VehicleInsurance.Create(uid, ownerCharId, coverageType, payerSource)
    if not Config.EnableInsurance then return false, 'sigorta devre dışı' end
    local row = VehicleRegistry.GetByUid(uid)
    if not row then return false, 'araç bulunamadı' end

    local fee = Config.InsuranceFees[coverageType]
    if not fee then return false, 'geçersiz sigorta türü' end

    if payerSource then
        local charId = VehicleBridge.GetCharacterId(payerSource)
        if charId then
            local paid = VehicleBridge.RemoveBankMoney(tostring(charId), fee, 'insurance_fee')
            if not paid then return false, 'yetersiz bakiye (ücret: $' .. fee .. ')' end
        end
    end

    local policyNo = generatePolicyNumber()
    local days = Config.InsuranceDays

    MySQL.insert.await(
        [[INSERT INTO vehicle_insurance
            (vehicle_uid, policy_number, owner_char_id, coverage_type, premium_paid, expires_at)
          VALUES (?,?,?,?,?, DATE_ADD(NOW(), INTERVAL ? DAY))]],
        { uid, policyNo, tostring(ownerCharId), coverageType, fee, days }
    )
    MySQL.update.await('UPDATE vehicle_registry SET is_insured = 1 WHERE id = ?', { uid })

    VehicleLog.InsuranceCreate({
        vehicleUid  = uid,
        actorCharId = tostring(ownerCharId),
        details     = { policyNo = policyNo, coverage = coverageType, fee = fee, days = days },
    })
    return true, policyNo
end

function VehicleInsurance.GetActive(uid)
    return MySQL.single.await(
        [[SELECT * FROM vehicle_insurance
          WHERE vehicle_uid = ? AND is_active = 1 AND expires_at > NOW()
          ORDER BY expires_at DESC LIMIT 1]],
        { uid }
    )
end

function VehicleInsurance.IsValid(uid)
    local row = VehicleInsurance.GetActive(uid)
    return row ~= nil
end

-- Süresi dolmuş poliçeleri kapat (periyodik çağrılır)
function VehicleInsurance.ExpireOld()
    local expired = MySQL.query.await(
        'SELECT vehicle_uid FROM vehicle_insurance WHERE is_active = 1 AND expires_at <= NOW()'
    )
    if not expired or #expired == 0 then return end
    for _, r in ipairs(expired) do
        MySQL.update('UPDATE vehicle_insurance SET is_active = 0 WHERE vehicle_uid = ? AND expires_at <= NOW()', { r.vehicle_uid })
        MySQL.update('UPDATE vehicle_registry SET is_insured = 0 WHERE id = ? AND NOT EXISTS (SELECT 1 FROM vehicle_insurance WHERE vehicle_uid = ? AND is_active = 1 AND expires_at > NOW())', { r.vehicle_uid, r.vehicle_uid })
        VehicleLog.InsuranceExpire({ vehicleUid = r.vehicle_uid, details = {} })
    end
end