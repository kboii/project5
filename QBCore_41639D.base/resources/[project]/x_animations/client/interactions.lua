-- x_animations - Carry / Drag client logic

local isCarrying   = false
local isBeingCarried = false
local isDragging   = false
local isBeingDragged = false
local interactTarget = nil  -- attach edilen ped entity

-- ----------------------------------------------------------------
-- Carry
-- ----------------------------------------------------------------

local function loadCarryAnim(ped)
    local dict = 'anim@heists@box_carry@'
    RequestAnimDict(dict)
    local t = 0
    while not HasAnimDictLoaded(dict) do
        Wait(100); t = t + 1
        if t > 20 then return end
    end
    TaskPlayAnim(ped, dict, 'idle', 3.0, -4.0, -1, 49, 0, false, false, false)
    RemoveAnimDict(dict)
end

RegisterNetEvent('x_animations:client:startCarry', function(targetNetId)
    local targetPlayer = GetPlayerFromServerId(targetNetId)
    if targetPlayer == -1 then return end
    local targetPed = GetPlayerPed(targetPlayer)
    if not targetPed or targetPed == 0 then return end

    isCarrying   = true
    interactTarget = targetPed
    local carrier = PlayerPedId()

    loadCarryAnim(carrier)

    -- Hedefi taşıyıcıya bağla (pelvis üstü, sağ omuz hizası)
    AttachEntityToEntity(
        targetPed, carrier,
        GetPedBoneIndex(carrier, AnimBones.rightShoulder),
        0.35, 0.35, 0.85,
        0.0, 0.0, 0.0,
        true, true, false, true, 1, true
    )
end)

RegisterNetEvent('x_animations:client:beingCarried', function(carrierNetId)
    isBeingCarried = true
    local carrierPlayer = GetPlayerFromServerId(carrierNetId)
    if carrierPlayer == -1 then return end
    local carrierPed = GetPlayerPed(carrierPlayer)
    -- Carrier attach işlemi karşı tarafın startCarry eventi yapar,
    -- burada sadece animasyon oynayalım
    local ped = PlayerPedId()
    SetEntityInvincible(ped, false)
    -- Taşınan için basit idle (GTA fizik hallet)
end)

RegisterNetEvent('x_animations:client:stopCarry', function()
    if interactTarget and DoesEntityExist(interactTarget) then
        DetachEntity(interactTarget, true, true)
    end
    isCarrying     = false
    interactTarget = nil
    ClearPedTasks(PlayerPedId())
end)

RegisterNetEvent('x_animations:client:stopBeingCarried', function()
    isBeingCarried = false
    ClearPedTasks(PlayerPedId())
end)

-- ----------------------------------------------------------------
-- Drag
-- ----------------------------------------------------------------

local function loadDragAnim(ped)
    TaskGoStraightToCoord(ped, 0, 0, 0, 1.0, -1, 0.0, 0.1)
    ClearPedTasks(ped)
end

RegisterNetEvent('x_animations:client:startDrag', function(targetNetId)
    local targetPlayer = GetPlayerFromServerId(targetNetId)
    if targetPlayer == -1 then return end
    local targetPed = GetPlayerPed(targetPlayer)
    if not targetPed or targetPed == 0 then return end

    isDragging     = true
    interactTarget = targetPed
    local dragger  = PlayerPedId()

    -- Hedefi sürükleyenin arkasına bağla
    AttachEntityToEntity(
        targetPed, dragger,
        GetPedBoneIndex(dragger, AnimBones.pelvis),
        0.0, -1.0, 0.0,
        0.0, 0.0, 0.0,
        true, true, false, true, 1, true
    )
end)

RegisterNetEvent('x_animations:client:beingDragged', function(draggerNetId)
    isBeingDragged = true
    local ped = PlayerPedId()
    -- Sürüklenen için ragdoll/injured benzeri duruş
    SetPedToRagdoll(ped, 5000, 5000, 0, true, true, false)
end)

RegisterNetEvent('x_animations:client:stopDrag', function()
    if interactTarget and DoesEntityExist(interactTarget) then
        DetachEntity(interactTarget, true, true)
    end
    isDragging     = false
    interactTarget = nil
    ClearPedTasks(PlayerPedId())
end)

RegisterNetEvent('x_animations:client:stopBeingDragged', function()
    isBeingDragged = false
    ClearPedTasks(PlayerPedId())
end)

-- Carry request bildirimi
RegisterNetEvent('x_animations:client:carryRequest', function(carrierNetId, carrierName)
    TriggerEvent('chat:addMessage', {
        color = { 255, 200, 100 },
        args  = { '[Animasyon]',
            carrierName .. ' sizi taşımak istiyor. /acceptcarry ile kabul edin.' }
    })
end)

-- ----------------------------------------------------------------
-- Exports
-- ----------------------------------------------------------------

function IsInInteraction()
    return isCarrying or isBeingCarried or isDragging or isBeingDragged
end
