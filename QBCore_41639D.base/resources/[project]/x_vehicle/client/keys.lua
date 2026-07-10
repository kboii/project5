-- x_vehicle - Client keys (kilit kontrol, proximity, animasyon)

local lockCooldown = false

-- Yakın aracı bul
local function getNearestVehicle(maxDist)
    local ped    = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local veh    = GetClosestVehicle(coords.x, coords.y, coords.z, maxDist, 0, 71)
    if veh and veh ~= 0 and DoesEntityExist(veh) then
        return veh
    end
    return nil
end

-- Kilit sesini çal
local function playLockSound(locked)
    if locked then
        PlaySoundFrontend(-1, 'Remote_Control_Fob', 'PI_Menu_Sounds', true)
    else
        PlaySoundFrontend(-1, 'Remote_Control_Fob', 'PI_Menu_Sounds', true)
    end
end

-- Kilit toggle client event alındı
RegisterNetEvent('x_vehicle:toggleLock', function(uid)
    if lockCooldown then return end
    lockCooldown = true
    Citizen.SetTimeout(800, function() lockCooldown = false end)

    -- spawnedVehicles main.lua'da tanımlı
    -- Burada sadece lock animasyonu / sesi
    playLockSound(true)
end)