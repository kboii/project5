-- ════════════════════════════════════════════════════════════════════════
-- x_police - Client saha durumları: kelepçe animasyonu + kontrol kilidi,
-- yakalama (escort attach), araca oturtma/indirme, hapis bölgesi uygulaması.
-- Durum kararları SERVER'dan gelir; burası yalnız uygular.
-- ════════════════════════════════════════════════════════════════════════

local isCuffed   = false
local escortedBy = nil    -- officer serverId | nil
local jailData   = nil    -- { x, y, z, radius } | nil

-- ── Kelepçe ──────────────────────────────────────────────────────────────────

local CUFF_DICT, CUFF_ANIM = 'mp_arresting', 'idle'

local function loadAnimDict(dict)
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local deadline = GetGameTimer() + 5000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < deadline do Wait(10) end
    return HasAnimDictLoaded(dict)
end

RegisterNetEvent('x_police:client:setCuffed', function(state)
    isCuffed = state and true or false
    local ped = PlayerPedId()

    if isCuffed then
        if loadAnimDict(CUFF_DICT) then
            TaskPlayAnim(ped, CUFF_DICT, CUFF_ANIM, 8.0, -8.0, -1, 49, 0, false, false, false)
        end
        SetEnableHandcuffs(ped, true)
        SetPedCanPlayGestureAnims(ped, false)
    else
        ClearPedTasks(ped)
        SetEnableHandcuffs(ped, false)
        SetPedCanPlayGestureAnims(ped, true)
    end
end)

-- Kelepçeliyken kontrol kilidi + animasyonun düşmemesi
CreateThread(function()
    while true do
        if isCuffed then
            local ped = PlayerPedId()

            DisableControlAction(0, 24, true)   -- saldırı
            DisableControlAction(0, 25, true)   -- nişan
            DisableControlAction(0, 21, true)   -- sprint
            DisableControlAction(0, 22, true)   -- zıplama
            DisableControlAction(0, 44, true)   -- siper
            DisableControlAction(0, 37, true)   -- silah çarkı
            DisableControlAction(0, 140, true)  -- yumruk
            DisableControlAction(0, 141, true)
            DisableControlAction(0, 142, true)
            DisableControlAction(0, 75, true)   -- araçtan inme
            DisableControlAction(27, 75, true)

            if not IsPedInAnyVehicle(ped, false)
                and not IsEntityPlayingAnim(ped, CUFF_DICT, CUFF_ANIM, 3) then
                if loadAnimDict(CUFF_DICT) then
                    TaskPlayAnim(ped, CUFF_DICT, CUFF_ANIM, 8.0, -8.0, -1, 49, 0, false, false, false)
                end
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

-- ── Yakalama (escort) ────────────────────────────────────────────────────────

RegisterNetEvent('x_police:client:setEscort', function(officerServerId)
    local ped = PlayerPedId()
    escortedBy = officerServerId

    if officerServerId then
        local officerPed = GetPlayerPed(GetPlayerFromServerId(officerServerId))
        if officerPed and officerPed ~= 0 then
            AttachEntityToEntity(ped, officerPed, 11816,
                0.45, 0.45, 0.0, 0.0, 0.0, 0.0,
                false, false, false, false, 2, true)
        end
    else
        DetachEntity(ped, true, false)
    end
end)

-- ── Araca oturt / indir ──────────────────────────────────────────────────────

RegisterNetEvent('x_police:client:seatNearestVehicle', function(maxDist)
    local ped = PlayerPedId()
    if escortedBy then
        DetachEntity(ped, true, false)
        escortedBy = nil
    end

    local coords = GetEntityCoords(ped)
    local vehicle = GetClosestVehicle(coords.x, coords.y, coords.z, maxDist or 8.0, 0, 71)
    if not vehicle or vehicle == 0 then return end

    -- İlk boş arka koltuk; yoksa ön yolcu
    for _, seat in ipairs({ 1, 2, 0 }) do
        if IsVehicleSeatFree(vehicle, seat) then
            TaskWarpPedIntoVehicle(ped, vehicle, seat)
            return
        end
    end
end)

RegisterNetEvent('x_police:client:unseatFromVehicle', function()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then
        local vehicle = GetVehiclePedIsIn(ped, false)
        TaskLeaveVehicle(ped, vehicle, 16)
    end
end)

-- ── Hapis bölgesi ────────────────────────────────────────────────────────────

RegisterNetEvent('x_police:client:jailState', function(isJailed, data)
    local ped = PlayerPedId()

    if isJailed then
        jailData = data
        DoScreenFadeOut(400); Wait(450)
        SetEntityCoords(ped, data.x, data.y, data.z, false, false, false, false)
        Wait(150); DoScreenFadeIn(400)
    else
        jailData = nil
        DoScreenFadeOut(400); Wait(450)
        SetEntityCoords(ped, data.x, data.y, data.z, false, false, false, false)
        Wait(150); DoScreenFadeIn(400)
    end
end)

-- Bölge dışına çıkanı geri al (basit v1 kaçış engeli)
CreateThread(function()
    while true do
        if jailData then
            local ped = PlayerPedId()
            local dist = #(GetEntityCoords(ped) - vector3(jailData.x, jailData.y, jailData.z))
            if dist > (jailData.radius or 150.0) then
                SetEntityCoords(ped, jailData.x, jailData.y, jailData.z, false, false, false, false)
                pcall(function()
                    exports['x_notify']:Notify('Cezaevi alanından çıkamazsın.', 'error', 3000)
                end)
            end
            Wait(2000)
        else
            Wait(2000)
        end
    end
end)

-- Reconnect hapis kontrolü: karakter yüklenmesi asenkron olduğundan
-- kademeli sorgu (10/30/60 sn) — hapiste değilse hiçbir etkisi yok.
CreateThread(function()
    for _, delay in ipairs({ 10000, 20000, 30000 }) do
        Wait(delay)
        if jailData then return end
        TriggerServerEvent('x_police:server:checkJailState')
    end
end)
