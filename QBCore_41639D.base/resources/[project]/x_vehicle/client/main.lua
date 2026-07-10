-- x_vehicle - Client main

local spawnedVehicles = {}  -- uid -> { netId, vehicle (entity handle) }
local engineStarting  = false
local engineHintId    = nil
local vehicleEngineOn = {}  -- uid -> bool (bizim takip ettigimiz motor durumu)

local function getOurVehicleUid(veh)
    local netId = NetworkGetNetworkIdFromEntity(veh)
    for uid, entry in pairs(spawnedVehicles) do
        if entry.netId == netId then return uid end
    end
    return nil
end

-- Araç spawn et (server'dan gelir)
RegisterNetEvent('x_vehicle:spawnVehicle', function(data)
    CreateThread(function()
        local model = GetHashKey(data.model)
        RequestModel(model)
        local timeout = 0
        while not HasModelLoaded(model) do
            Wait(100)
            timeout = timeout + 1
            if timeout > 50 then
                print('[x_vehicle] Model yuklenemedi: ' .. data.model)
                return
            end
        end

        local ped = PlayerPedId()
        local playerCoords = GetEntityCoords(ped)
        local playerHeading = GetEntityHeading(ped)
        local spawnHeading = data.heading or playerHeading

        local rad = math.rad(playerHeading)
        local c = data.coords or {
            x = playerCoords.x + (-math.sin(rad) * 5.0),
            y = playerCoords.y + (math.cos(rad) * 5.0),
            z = playerCoords.z,
        }

        local veh = CreateVehicle(model, c.x, c.y, c.z + 1.0, spawnHeading, true, false)

        while not DoesEntityExist(veh) do Wait(0) end

        -- Entity kontrolünü al
        NetworkRequestControlOfEntity(veh)
        local tick = 0
        while not NetworkHasControlOfEntity(veh) do
            Wait(100)
            tick = tick + 1
            if tick > 20 then break end
        end

        SetVehicleOnGroundProperly(veh)
        SetEntityAsMissionEntity(veh, true, true)

        local netId = NetworkGetNetworkIdFromEntity(veh)
        SetNetworkIdCanMigrate(netId, true)

        SetVehicleNumberPlateText(veh, data.plate)
        SetVehicleDoorsLocked(veh, 1)

        -- Motor durumunu DB'den yukle (varsayilan: kapali, Y ile baslatilir)
        local savedEngineOn = data.state and data.state.engineOn or false
        vehicleEngineOn[data.uid] = savedEngineOn
        SetVehicleEngineOn(veh, savedEngineOn, true, true)

        if data.state then
            SetVehicleEngineHealth(veh, data.state.engineHealth or 1000.0)
            SetVehicleBodyHealth(veh, data.state.bodyHealth or 1000.0)
            SetVehiclePetrolTankHealth(veh, data.state.tankHealth or 1000.0)
            SetVehicleDirtLevel(veh, data.state.dirt or 0.0)
            -- color1 yoksa (çoğu araç — hiç renk seçilmeden kaydedilmiş)
            -- SetVehicleColours hiç çağrılmaz, araç modelin kendi varsayılan
            -- boyasıyla spawn olur (mevcut davranış değişmez).
            if data.state.color1 then
                SetVehicleColours(veh, data.state.color1, data.state.color2 or data.state.color1)
            end
        end

        if data.mods and next(data.mods) then
            SetVehicleModKit(veh, 0)
            for modType, modIndex in pairs(data.mods) do
                local mt = tonumber(modType)
                if mt then SetVehicleMod(veh, mt, tonumber(modIndex) or -1, false) end
            end
        end

        SetModelAsNoLongerNeeded(model)
        spawnedVehicles[data.uid] = { netId = netId, vehicle = veh }
        -- DB'den gelen mileage'ı buffer'a yükle (sıfırdan başlamaması için)
        local initMileage = (data.state and data.state.mileage) or 0
        InitMileageBuffer(netId, initMileage)
        TriggerServerEvent('x_vehicle:spawnCallback', data.uid, netId)
    end)
end)

-- Araç despawn
RegisterNetEvent('x_vehicle:despawnVehicle', function(netId)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if veh and veh ~= 0 and DoesEntityExist(veh) then
        DeleteVehicle(veh)
    end
    for uid, entry in pairs(spawnedVehicles) do
        if entry.netId == netId then
            vehicleEngineOn[uid] = nil
            spawnedVehicles[uid] = nil
            break
        end
    end
end)

-- Kilit durumu güncelle
RegisterNetEvent('x_vehicle:setLockState', function(uid, locked)
    local entry = spawnedVehicles[uid]
    if not entry then return end
    local veh = entry.vehicle
    if not veh or not DoesEntityExist(veh) then return end
    SetVehicleDoorsLocked(veh, locked and 2 or 1)
end)

-- Tamir
RegisterNetEvent('x_vehicle:repairVehicle', function(netId)
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 then return end
    SetVehicleFixed(veh)
    SetVehicleEngineHealth(veh, 1000.0)
    SetVehicleBodyHealth(veh, 1000.0)
    SetVehiclePetrolTankHealth(veh, 1000.0)
    WashDecalsFromVehicle(veh, 1.0)
end)

-- Yakıt ayarla
RegisterNetEvent('x_vehicle:setFuel', function(netId, amount)
    -- LegacyFuel veya ox_fuel entegrasyonu için placeholder
    -- exports['LegacyFuel']:SetFuel(NetworkGetEntityFromNetworkId(netId), amount)
end)

-- Kilit toggle (client-side)
RegisterNetEvent('x_vehicle:toggleLock', function(uid)
    local entry = spawnedVehicles[uid]
    if not entry then return end
    local veh = entry.vehicle
    if not veh or not DoesEntityExist(veh) then return end
    local current = GetVehicleDoorLockStatus(veh)
    local newLock = (current ~= 2) and 2 or 1
    SetVehicleDoorsLocked(veh, newLock)
end)

-- En yakın sisteme kayıtlı aracı bul ve server'a bildir
RegisterNetEvent('x_vehicle:requestNearestVehicle', function()
    local ped      = PlayerPedId()
    local myCoords = GetEntityCoords(ped)
    local bestNetId = nil
    local bestDist  = Config.LockDistance

    for uid, entry in pairs(spawnedVehicles) do
        local veh = entry.vehicle
        if veh and DoesEntityExist(veh) then
            local dist = #(myCoords - GetEntityCoords(veh))
            if dist < bestDist then
                bestDist  = dist
                bestNetId = entry.netId
            end
        end
    end

    TriggerServerEvent('x_vehicle:nearestVehicleCallback', bestNetId)
end)

-- Bagaj aç
RegisterNetEvent('x_vehicle:openTrunk', function(uid, plate)
    -- Proximity check
    local entry = spawnedVehicles[uid]
    if not entry then return end
    local veh = entry.vehicle
    if not veh or not DoesEntityExist(veh) then return end
    local dist = #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(veh))
    if dist > Config.KeyUseDistance * 2 then return end
    local class = GetVehicleClass(veh)
    local grid  = VehicleDefs.GetTrunkGrid(class)
    TriggerServerEvent('x_vehicle:openTrunkServer', uid, plate, grid)
end)

RegisterNetEvent('x_vehicle:openGlovebox', function(uid, plate)
    local entry = spawnedVehicles[uid]
    if not entry then return end
    local veh = entry.vehicle
    if not veh or not DoesEntityExist(veh) then return end
    local class = GetVehicleClass(veh)
    local grid  = VehicleDefs.GetGloveboxGrid(class)
    TriggerServerEvent('x_vehicle:openGloveboxServer', uid, plate, grid)
end)

-- UID verilmeden /parkcar: sürücü koltuğundaki aracı otomatik tespit et
RegisterNetEvent('x_vehicle:requestCurrentVehiclePark', function()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then
        TriggerServerEvent('x_vehicle:currentVehicleParkCallback', nil)
        return
    end
    local uid = getOurVehicleUid(veh)
    TriggerServerEvent('x_vehicle:currentVehicleParkCallback', uid)
end)

-- Araç girişi tespiti ve bilgi gösterimi
local lastVehicle = nil
CreateThread(function()
    while true do
        Wait(500)
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and veh ~= lastVehicle then
            lastVehicle = veh
            local plate = GetVehicleNumberPlateText(veh)
            if plate and plate ~= '' then
                TriggerServerEvent('x_vehicle:requestVehicleInfo', plate)
            end
            -- Motor kapali bizim aracimizsa hint goster
            if not engineStarting then
                local entryUid = getOurVehicleUid(veh)
                if entryUid and not vehicleEngineOn[entryUid] then
                    pcall(function()
                        engineHintId = exports['x_notify']:Notify('[Y] Motor çalıştır', 'warning')
                    end)
                end
            end
        elseif veh == 0 then
            lastVehicle = nil
            if engineHintId then
                pcall(function() exports['x_notify']:NotifyHide(engineHintId) end)
                engineHintId = nil
            end
        end
    end
end)

-- Motor kapali + bizim aracimiz -> her frame gaz/fren disable et
CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped and not engineStarting then
            local uid = getOurVehicleUid(veh)
            if uid and not vehicleEngineOn[uid] then
                SetVehicleEngineOn(veh, false, true, true)
                DisableControlAction(0, 71, true)
                Wait(0)
            else
                Wait(100)
            end
        else
            Wait(100)
        end
    end
end)

-- Y tusu: motor calistir
-- ÖNEMLİ: anahtar/sahiplik kontrolü SERVER'da yapılır (VehicleKeys.HasAccess,
-- bagaj/torpido açmayla AYNI desen) — önceden bu tamamen client-side'dı,
-- yani sürücü koltuğuna oturan HERKES (anahtarı olmasa bile) Y'ye basıp
-- motoru açabiliyordu. Artık istek önce server'a gidiyor, izin gelmeden
-- motora hiç dokunulmuyor.
RegisterCommand('x_vehicle_startengine', function()
    if engineStarting then return end
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return end
    local veh = GetVehiclePedIsIn(ped, false)
    if GetPedInVehicleSeat(veh, -1) ~= ped then return end

    local uid = getOurVehicleUid(veh)
    if not uid then
        -- x_vehicle'ın spawn ettiği/takip ettiği bir araç değil (ör. başka bir
        -- kaynaktan gelen araç) — sessizce hiçbir şey olmaması "Y'ye basıyorum
        -- ama tepki yok" izlenimi veriyordu, artık en azından bilgilendiriyoruz.
        pcall(function() exports['x_notify']:Notify('Bu araç motor sistemine kayıtlı değil.', 'error', 2500) end)
        return
    end

    TriggerServerEvent('x_vehicle:requestEngineToggle', uid)
end, false)

RegisterKeyMapping('x_vehicle_startengine', 'Motor çalıştır', 'keyboard', 'Y')

RegisterNetEvent('x_vehicle:engineToggleDenied', function()
    pcall(function() exports['x_notify']:Notify('Bu aracın anahtarı sende yok.', 'error', 2500) end)
end)

-- Server yetkiyi onayladı — asıl motor toggle mantığı (önceden komutun
-- gövdesiydi) burada, uid client'ın istediğiyle AYNI mı diye tekrar
-- doğrulandıktan sonra çalışır (round-trip sırasında araçtan inmiş/başka
-- araca geçmiş olabilir).
RegisterNetEvent('x_vehicle:engineToggleGranted', function(uid)
    if engineStarting then return end
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return end
    local veh = GetVehiclePedIsIn(ped, false)
    if GetPedInVehicleSeat(veh, -1) ~= ped then return end
    if getOurVehicleUid(veh) ~= uid then return end

    if vehicleEngineOn[uid] then
        -- Motor ACIK → kapat
        vehicleEngineOn[uid] = false
        SetVehicleEngineOn(veh, false, true, true)
        pcall(function() exports['x_notify']:Notify('Motor Kapatıldı.', 'warning', 2000) end)
    else
        -- Motor KAPALI → calistir
        engineStarting       = true
        vehicleEngineOn[uid] = true

        if engineHintId then
            pcall(function() exports['x_notify']:NotifyHide(engineHintId) end)
            engineHintId = nil
        end

        CreateThread(function()
            local notifyId = nil
            pcall(function() notifyId = exports['x_notify']:Notify('Motor Açılıyor...', 'warning') end)
            Wait(2500)

            -- Önceki bildirimi kapat, sonuca göre yeni bildirim aç
            pcall(function() exports['x_notify']:NotifyHide(notifyId) end)

            -- Araç bu sürede yok olduysa temizle
            if not DoesEntityExist(veh) then
                vehicleEngineOn[uid] = false
                engineStarting = false
                return
            end

            -- Motor gecikme SONUNDA gerçekten açılır. instantly=TRUE kullanılır
            -- (review: instantly=false'ta GTA'nın kontak/marş animasyonu birkaç
            -- kare sürüyor; hemen ardından aynı tick'te GetIsVehicleEngineRunning
            -- kontrol edilince HER ZAMAN false dönüyordu — motor pratikte hiçbir
            -- zaman "başarılı" sayılmıyor, her denemede "Motor çalışmadı" hatası
            -- çıkıyordu. instantly=true motoru anında gerçekten açık duruma
            -- getirir, kontrol artık güvenilir şekilde true döner).
            SetVehicleEngineOn(veh, true, true, true)

            if GetIsVehicleEngineRunning(veh) then
                -- Motor gerçekten çalıştı
                pcall(function() exports['x_notify']:Notify('Motor Açıldı.', 'success', 2000) end)
            else
                -- Motor çalışmadı: durumu geri al, oyuncu tekrar deneyebilsin
                vehicleEngineOn[uid] = false
                pcall(function() exports['x_notify']:Notify('Motor çalışmadı.', 'error', 2000) end)
            end

            Wait(2000)
            engineStarting = false
        end)
    end
end)

-- Server'dan gelen araç bilgisini chat'e yaz
RegisterNetEvent('x_vehicle:showVehicleInfo', function(info)
    local modelDisplay = info.model:sub(1,1):upper() .. info.model:sub(2)
    local lockText     = info.locked and '[Kilitli]' or '[Kilidin Acik]'
    TriggerEvent('chat:addMessage', {
        color = { 100, 200, 255 },
        args  = { '[Arac]', string.format('%s | %.0f km | Motor: %.0f%% | %s',
            modelDisplay, info.mileage / 1000, (info.engineHealth / 1000) * 100, lockText) }
    })
    TriggerEvent('chat:addMessage', {
        color = { 100, 200, 255 },
        args  = { '[Arac]', string.format('Sahip: %s | Kasa: %.0f%% | Plaka: %s',
            info.ownerName, (info.bodyHealth / 1000) * 100, info.plate) }
    })
    if info.forSale and info.salePrice and info.salePrice > 0 then
        TriggerEvent('chat:addMessage', {
            color = { 100, 255, 100 },
            args  = { '[Arac]', string.format('Satilik: $%d', info.salePrice) }
        })
    end
end)