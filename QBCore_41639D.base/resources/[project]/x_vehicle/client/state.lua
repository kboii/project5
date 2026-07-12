-- x_vehicle - Client state (mileage tracker)

local mileageBuffer = {}  -- netId -> { lastCoords, total }

CreateThread(function()
    while true do
        Wait(1000)
        local ped = PlayerPedId()
        if not IsPedInAnyVehicle(ped, false) then goto skip end
        local veh = GetVehiclePedIsIn(ped, false)
        if not veh or veh == 0 then goto skip end
        if GetPedInVehicleSeat(veh, -1) ~= ped then goto skip end  -- sadece sürücü sayar

        local netId  = NetworkGetNetworkIdFromEntity(veh)
        local coords = GetEntityCoords(veh)
        local buf    = mileageBuffer[netId]
        if not buf then
            mileageBuffer[netId] = { lastCoords = coords, total = 0 }
            goto skip
        end

        local dist = #(coords - buf.lastCoords)
        if dist > Config.MileageUpdateDistance then
            buf.total      = buf.total + dist
            buf.lastCoords = coords
            -- Yakıt tüketimi
            if Config.EnableFuel then
                local fuelUse = (dist / 1000.0) * Config.FuelConsumptionPerKm
                local curFuel = GetVehicleFuelLevel(veh)
                local newFuel = math.max(0, curFuel - fuelUse)
                SetVehicleFuelLevel(veh, newFuel)
            end
        end
        ::skip::
    end
end)

-- Mileage değerini state objesine enjekte et (vehicle.lua okuyor)
function GetClientMileage(netId)
    return mileageBuffer[netId] and mileageBuffer[netId].total or 0
end

-- Spawn sırasında DB'den gelen mileage'ı yükle
function InitMileageBuffer(netId, initialMileage)
    mileageBuffer[netId] = { lastCoords = GetEntityCoords(PlayerPedId()), total = initialMileage or 0 }
end