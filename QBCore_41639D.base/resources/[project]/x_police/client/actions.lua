-- ════════════════════════════════════════════════════════════════════════
-- x_police - Police Action menüsü client köprüsü
-- Menü YALNIZ server komutundan açılır (openPa). Client'ın tek katkısı:
-- memurun yakınındaki/içindeki aracın netId'sini toplamak — server bu
-- netId'yi her aksiyonda varlık+mesafe+plaka açısından YENİDEN doğrular.
-- ════════════════════════════════════════════════════════════════════════

local paOpen = false

local function findNearbyVehicleNetId()
    local ped = PlayerPedId()

    -- İçindeysen: o araç
    if IsPedInAnyVehicle(ped, false) then
        local veh = GetVehiclePedIsIn(ped, false)
        if veh and veh ~= 0 then return VehToNet(veh) end
    end

    local c = GetEntityCoords(ped)
    local veh = GetClosestVehicle(c.x, c.y, c.z, Config.PoliceActions.VehicleRadius, 0, 71)
    if veh and veh ~= 0 and DoesEntityExist(veh) then
        return VehToNet(veh)
    end
    return nil
end

RegisterNetEvent('x_police:client:openPa', function(data)
    if paOpen then return end
    paOpen = true
    exports['x_ui']:OpenApp('paction', {
        type    = 'open',
        officer = data.officer,
        perms   = data.perms,
    })
    -- İlk hedef listesi: yakın araç netId'siyle birlikte iste
    TriggerServerEvent('x_police:server:paAction', 'getTargets', {
        vehicleNetId = findNearbyVehicleNetId(),
    })
end)

function ClosePaMenu()
    if not paOpen then return end
    paOpen = false
    exports['x_ui']:CloseApp('paction')
end

RegisterNetEvent('x_police:client:forceClosePa', ClosePaMenu)

RegisterNetEvent('x_police:client:paData', function(payload)
    if not paOpen then return end
    payload = payload or {}
    payload.type = 'paData'
    exports['x_ui']:SendAppMessage('paction', payload)
end)

-- NUI event yönlendirmesi client/main.lua'daki HandleNuiCallback'ten gelir
-- (x_ui tek export'a dispatch eder; 'pa:' önekli eventler buraya düşer).
function HandlePaNuiEvent(event, data)
    if event == 'pa:close' then
        ClosePaMenu()
        return
    end
    if event == 'pa:action' then
        -- Menüden yeni hedef taraması istenirse aracı yeniden topla
        if data and data.action == 'getTargets' then
            data.payload = data.payload or {}
            data.payload.vehicleNetId = findNearbyVehicleNetId()
        end
        TriggerServerEvent('x_police:server:paAction', data and data.action, data and data.payload)
        return
    end
end

-- Görev bırakılınca menü kapansın
RegisterNetEvent('x_police:client:dutyState', function(isOnDuty)
    if not isOnDuty then ClosePaMenu() end
end)
