-- x_admin/client/admin.lua

local spectating = false
local specTarget = nil

-- ── /getcar [id] — hedefin aracını yanına çek ────────────────────
RegisterNetEvent('x_admin:client:getcar', function(netId)
    local veh = NetToVeh(netId)
    -- DoesEntityExist tek başına yeterli değil: FiveM network ID'leri silinen
    -- entity'lerden sonra yeniden kullanılabildiği için, bu netId artık alakasız
    -- bir entity'ye (bir NPC ped, başka bir araç) karşılık geliyor olabilir.
    -- Server tarafı da bunu artık ayrıca doğruluyor (bkz. x_vehicle
    -- GetNetIdByUid), burası ikinci bir güvenlik katmanı.
    if not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then
        TriggerEvent('chat:addMessage', { args = { '[Admin]', 'Araç artık aktif değil (yok edilmiş/despawn olmuş olabilir).' } })
        return
    end

    -- Araç üzerinde kontrol iste
    local t = 0
    while not NetworkHasControlOfEntity(veh) do
        NetworkRequestControlOfEntity(veh)
        Wait(100)
        t = t + 100
        if t > 3000 then break end
    end

    local ped     = PlayerPedId()
    local coords  = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    local rad     = math.rad(heading)

    -- Sağ tarafa 5m
    local tx = coords.x + math.sin(-rad + math.pi / 2) * 5.0
    local ty = coords.y + math.cos(-rad + math.pi / 2) * 5.0

    SetEntityCoords(veh, tx, ty, coords.z, false, false, false, false)
    SetEntityHeading(veh, heading)
end)

-- ── /spectate [id] ───────────────────────────────────────────────
RegisterNetEvent('x_admin:client:spectate', function(targetServerId)
    local myPed = PlayerPedId()

    if targetServerId == false then
        if spectating then
            NetworkSetInSpectatorMode(false, myPed)
            DoScreenFadeIn(400)
            FreezeEntityPosition(myPed, false)
            SetEntityVisible(myPed, true, false)
            spectating = false
            specTarget = nil
        end
        return
    end

    local tPlayer = GetPlayerFromServerId(targetServerId)
    if tPlayer == -1 then return end
    local tPed = GetPlayerPed(tPlayer)
    if not tPed or tPed == 0 then return end

    DoScreenFadeOut(400)
    Wait(400)
    local tc = GetEntityCoords(tPed)
    SetEntityCoords(myPed, tc.x, tc.y, tc.z + 2.0, false, false, false, false)
    Wait(300)
    SetEntityVisible(myPed, false, false)
    FreezeEntityPosition(myPed, true)
    NetworkSetInSpectatorMode(true, GetPlayerPed(tPlayer))
    DoScreenFadeIn(400)
    spectating = true
    specTarget = targetServerId
end)

CreateThread(function()
    while true do
        if spectating and specTarget then
            local tPlayer = GetPlayerFromServerId(specTarget)
            if tPlayer ~= -1 then
                local tPed = GetPlayerPed(tPlayer)
                if tPed and tPed ~= 0 then
                    NetworkSetInSpectatorMode(true, tPed)
                end
            end
        end
        Wait(1000)
    end
end)
