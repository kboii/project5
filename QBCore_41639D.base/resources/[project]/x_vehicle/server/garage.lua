-- x_vehicle - Garage
-- Park/son-pozisyon mantığı server/parking.lua'ya taşındı (VehicleParking
-- namespace'i orada tanımlanıyor — burada TEKRAR tanımlanmamalı, parking.lua
-- bu dosyadan önce yüklendiği için üzerine yazılır).

VehicleGarage = {}

-- Garaj: karakter araclarini listele
function VehicleGarage.GetCharacterVehicles(charId)
    local rows = VehicleRegistry.GetByOwner('character', charId)
    if not rows then return {} end
    local result = {}
    for _, row in ipairs(rows) do
        local stateTable = VehicleDefs.NormalizeState(row.state_json)
        local insStatus  = VehicleInsurance.IsValid(row.id)
        table.insert(result, {
            uid       = row.id,
            model     = row.model,
            plate     = row.plate,
            vin       = row.vin,
            fuel      = stateTable.fuel,
            mileage   = stateTable.mileage,
            locked    = stateTable.locked,
            isSpawned = VehicleState.GetByUid(row.id) ~= nil,
            impounded = row.is_impounded == 1,
            stolen    = row.is_stolen == 1,
            insured   = insStatus,
        })
    end
    return result
end
