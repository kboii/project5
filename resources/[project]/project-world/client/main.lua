-- Frame 0'dan itibaren NPC araç ve yaya popülasyonunu sıfırla
CreateThread(function()
    while true do
        SetVehicleDensityMultiplierThisFrame(0.0)
        SetPedDensityMultiplierThisFrame(0.0)
        SetRandomVehicleDensityMultiplierThisFrame(0.0)
        SetParkedVehicleDensityMultiplierThisFrame(0.0)
        SetScenarioPedDensityMultiplierThisFrame(0.0, 0.0)
        SetGarbageTrucks(false)
        SetRandomBoats(false)
        SetCreateRandomCops(false)
        SetCreateRandomCopsNotOnScenarios(false)
        SetCreateRandomCopsOnScenarios(false)
        Wait(0)
    end
end)

-- Spawn sırasında mevcut NPC araçlarını temizle
AddEventHandler('onClientResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    Wait(2000)
    local vehicles = GetGamePool('CVehicle')
    for _, v in ipairs(vehicles) do
        if DoesEntityExist(v) and not IsEntityAttachedToEntity(v, PlayerPedId()) then
            local isPlayerVehicle = false
            for i = 0, 32 do
                local ped = GetPlayerPed(i)
                if DoesEntityExist(ped) then
                    if GetVehiclePedIsIn(ped, false) == v then
                        isPlayerVehicle = true
                        break
                    end
                end
            end
            if not isPlayerVehicle then
                SetEntityAsMissionEntity(v, true, true)
                DeleteVehicle(v)
            end
        end
    end
end)
