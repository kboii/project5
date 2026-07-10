-- x_vehicle - Client vehicle (state gönderme loopу)

local lastStateSent = {}
local MIN_FUEL_DIFF    = 1.0

CreateThread(function()
    local interval = (Config.SaveIntervalSeconds or 60) * 1000
    while true do
        Wait(interval)
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh and veh ~= 0 and IsPedInAnyVehicle(ped, false) then
            local netId = NetworkGetNetworkIdFromEntity(veh)
            local state = {
                fuel         = GetVehicleFuelLevel(veh),
                engineHealth = GetVehicleEngineHealth(veh),
                bodyHealth   = GetVehicleBodyHealth(veh),
                tankHealth   = GetVehiclePetrolTankHealth(veh),
                locked       = GetVehicleDoorLockStatus(veh) == 2,
                engineOn     = GetIsVehicleEngineRunning(veh),
                dirt         = GetVehicleDirtLevel(veh),
                mileage      = GetClientMileage(netId),
                extras       = {},
            }
            local last = lastStateSent[netId]
            if last then
                local fuelDiff    = math.abs(state.fuel - (last.fuel or 0))
                local mileageDiff = math.abs(state.mileage - (last.mileage or 0))
                if fuelDiff < MIN_FUEL_DIFF and mileageDiff < 50.0 then
                    goto continue
                end
            end
            lastStateSent[netId] = { fuel = state.fuel, mileage = state.mileage }
            TriggerServerEvent('x_vehicle:updateState', netId, state)
            ::continue::
        end
    end
end)