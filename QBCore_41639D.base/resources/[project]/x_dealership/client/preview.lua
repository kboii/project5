-- x_dealership - Showroom denetleyicisi (tamamen client-local)
-- JG tarzı deneyim: panel açılır açılmaz seçili araç sahnede görünür.
--
-- İKİ sergi yeri modu var:
--   1. OTOMATİK (varsayılan, admin hiçbir şey ayarlamazsa): oyuncunun o anki
--      konumunun ~6 m önü, kamera OYUNCUNUN GÖZ HİZASINDA durur.
--   2. SABİT (admin /dlrpoint [id] preview ile bir nokta tanımladıysa — örn.
--      dağ tepesi gibi interaction noktasından uzak, özel bir sergi alanı):
--      o nokta kullanılır, kamera OYUNCUNUN DEĞİL o noktanın yanına
--      "ışınlanır" (oyuncu fiziksel olarak yerinde donmuş kalır, sadece
--      script kamerası farklı bir sahneyi gösterir).
--
-- Araç yavaşça döner. Oyuncu gezinme boyunca hareketsiz tutulur (frozen) —
-- hem sahne bozulmaz hem server'ın mesafe doğrulaması hep geçer.
--
-- Araç AĞA YAYILMAZ (networked=false): diğer oyuncular ne aracı ne kamerayı
-- görür; registry'ye asla girmez, kalıcıya çevrilemez.

local showroomActive  = false
local previewVehicle  = nil
local previewModelLoading = false
local showroomCam     = nil
local anchor          = nil    -- { x, y, z, heading } sergi noktası
local fixedAnchorMode  = false -- true ise anchor admin'in sabit noktası (kamera oraya taşınır)
local spinPaused      = false
local selectedColorGtaIndex = nil -- UI'den seçilen renk (GTA index, server doğrulamış) — model değişse de kalıcı

-- ── Sergi noktası: oyuncunun önü, zemine oturtulmuş (OTOMATİK mod) ──────────

local function computeAnchor()
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    local rad = math.rad(heading)
    -- Oyuncunun baktığı yönde 6 m ileri
    local fx = pos.x - math.sin(rad) * 6.0
    local fy = pos.y + math.cos(rad) * 6.0

    -- GEÇİCİ TEŞHİS: hangi native'in patladığını bulmak için pcall'lu.
    local z = pos.z
    local ok, found, groundZ = pcall(GetGroundZFor_3dCoord, fx, fy, pos.z + 5.0, false)
    if not ok then
        print('[x_dealership][DEBUG] GetGroundZFor_3dCoord PATLADI: ' .. tostring(found))
    elseif found then
        z = groundZ
    end

    return { x = fx, y = fy, z = z, heading = heading + 150.0 }  -- 3/4 açıyla dursun
end

-- ── Kamera ────────────────────────────────────────────────────────────────────

local function createShowroomCam()
    if showroomCam then return end

    -- GEÇİCİ TEŞHİS: her native ayrı pcall'lu, hangisi patlarsa adı yazılır.
    local ok, err

    ok, showroomCam = pcall(CreateCam, 'DEFAULT_SCRIPTED_CAMERA', true)
    if not ok then print('[x_dealership][DEBUG] CreateCam PATLADI: ' .. tostring(showroomCam)); showroomCam = nil; return end

    if fixedAnchorMode then
        -- SABİT mod: kamera oyuncunun değil, sergi noktasının yanına
        -- konumlanır (anchor.heading'in tersi yönünde ~5 m geride, biraz
        -- yukarıda) — araç zaten sürekli döndüğü için hangi açıdan
        -- bakıldığı önemli değil.
        local rad = math.rad(anchor.heading)
        local camX = anchor.x + math.sin(rad) * 5.0
        local camY = anchor.y - math.cos(rad) * 5.0
        local camZ = anchor.z + 1.7
        ok, err = pcall(SetCamCoord, showroomCam, camX, camY, camZ)
        if not ok then print('[x_dealership][DEBUG] SetCamCoord(sabit) PATLADI: ' .. tostring(err)) end
    else
        -- OTOMATİK mod: kamera oyuncunun göz hizasında.
        local pos = GetEntityCoords(PlayerPedId())
        ok, err = pcall(SetCamCoord, showroomCam, pos.x, pos.y, pos.z + 1.2)
        if not ok then print('[x_dealership][DEBUG] SetCamCoord PATLADI: ' .. tostring(err)) end
    end

    ok, err = pcall(PointCamAtCoord, showroomCam, anchor.x, anchor.y, anchor.z + 0.4)
    if not ok then print('[x_dealership][DEBUG] PointCamAtCoord PATLADI: ' .. tostring(err)) end

    ok, err = pcall(SetCamFov, showroomCam, 45.0)
    if not ok then print('[x_dealership][DEBUG] SetCamFov PATLADI: ' .. tostring(err)) end

    ok, err = pcall(SetCamActive, showroomCam, true)
    if not ok then print('[x_dealership][DEBUG] SetCamActive PATLADI: ' .. tostring(err)) end

    ok, err = pcall(RenderScriptCams, true, true, 600, true, true)
    if not ok then print('[x_dealership][DEBUG] RenderScriptCams PATLADI: ' .. tostring(err)) end
end

local function destroyShowroomCam()
    if not showroomCam then return end
    RenderScriptCams(false, true, 600, true, true)
    DestroyCam(showroomCam, false)
    showroomCam = nil
end

-- ── Araç ──────────────────────────────────────────────────────────────────────

local function deletePreview()
    if previewVehicle and DoesEntityExist(previewVehicle) then
        DeleteEntity(previewVehicle)
    end
    previewVehicle = nil
end

-- Model performans istatistikleri (yalnız model hash'inden, spawn gerekmeden
-- de çalışır ama zaten yüklü). Bar değerleri 0-1 normalize + ham sayılar.
local function sendVehicleStats(model, hash)
    -- GEÇİCİ TEŞHİS: bunlar en az kullanılan native'ler, her biri ayrı
    -- pcall'lu — hangisi patlarsa isim+hata konsola yazılır, diğerleri
    -- 0 ile devam eder (tek native'in patlaması tüm barı çökertmesin).
    local function safeCall(name, fn, ...)
        local ok, result = pcall(fn, ...)
        if not ok then
            print(('[x_dealership][DEBUG] %s PATLADI: %s'):format(name, tostring(result)))
            return 0
        end
        return result
    end

    local maxSpeedMs = safeCall('GetVehicleModelEstimatedMaxSpeed', GetVehicleModelEstimatedMaxSpeed, hash)
    local accel      = safeCall('GetVehicleModelAcceleration', GetVehicleModelAcceleration, hash)
    local braking    = safeCall('GetVehicleModelMaxBraking', GetVehicleModelMaxBraking, hash)
    local traction   = safeCall('GetVehicleModelMaxTraction', GetVehicleModelMaxTraction, hash)

    local kmh = math.floor(maxSpeedMs * 3.6 + 0.5)
    local function clamp01(v) return math.max(0.05, math.min(1.0, v)) end

    exports['x_ui']:SendAppMessage('dealership', {
        type  = 'vehicleStats',
        model = model,
        stats = {
            speedKmh = kmh,
            speed    = clamp01(kmh / 250.0),
            accel    = clamp01(accel / 0.55),
            braking  = clamp01(braking / 1.2),
            traction = clamp01((traction - 1.5) / 1.7),
        },
    })
end

RegisterNetEvent('x_dealership:client:showPreview', function(data)
    if type(data) ~= 'table' or not data.model then return end
    if not showroomActive or not anchor then
        -- Beklenmedik durum (panel açık değilken onay geldi) — F8'de iz bırak.
        print('[x_dealership] showPreview geldi ama showroom aktif değil (model=' .. tostring(data.model) .. ')')
        return
    end
    if previewModelLoading then return end

    local model = data.model
    local hash = joaat(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then
        pcall(function()
            exports['x_notify']:Notify('Bu aracın modeli yüklenemedi.', 'error', 3000)
        end)
        return
    end

    previewModelLoading = true
    CreateThread(function()
        RequestModel(hash)
        local deadline = GetGameTimer() + 10000
        while not HasModelLoaded(hash) and GetGameTimer() < deadline do
            Wait(50)
        end

        if not HasModelLoaded(hash) or not showroomActive then
            previewModelLoading = false
            SetModelAsNoLongerNeeded(hash)
            return
        end

        deletePreview()

        -- networked=false → tamamen yerel. GEÇİCİ TEŞHİS: pcall'lu.
        local okCreate, veh = pcall(CreateVehicle, hash, anchor.x, anchor.y, anchor.z, anchor.heading, false, false)
        previewModelLoading = false

        if not okCreate then
            print('[x_dealership][DEBUG] CreateVehicle PATLADI: ' .. tostring(veh))
            SetModelAsNoLongerNeeded(hash)
            return
        end
        if not veh or veh == 0 then
            SetModelAsNoLongerNeeded(hash)
            return
        end
        previewVehicle = veh

        local function safeNative(name, fn, ...)
            local ok, err = pcall(fn, ...)
            if not ok then print(('[x_dealership][DEBUG] %s PATLADI: %s'):format(name, tostring(err))) end
        end
        safeNative('SetEntityAsMissionEntity', SetEntityAsMissionEntity, veh, true, true)
        safeNative('SetEntityInvincible', SetEntityInvincible, veh, true)
        safeNative('SetVehicleDoorsLocked', SetVehicleDoorsLocked, veh, 2)
        safeNative('SetVehicleUndriveable', SetVehicleUndriveable, veh, true)
        safeNative('SetVehicleEngineOn', SetVehicleEngineOn, veh, false, true, true)
        safeNative('SetVehicleOnGroundProperly', SetVehicleOnGroundProperly, veh)
        -- ÖNEMLİ: çarpışma AÇIK kalmalı — kapatılırsa yer çekimini durduran
        -- hiçbir şey kalmıyor ve araç zeminin altına düşüyor. Dönüş için
        -- kilit açmaya da gerek yok: FreezeEntityPosition=true olsa bile
        -- SetEntityHeading elle çağrıldığında normal çalışır (fizik motorunun
        -- ürettiği hareketi durduruyor, scriptin doğrudan yazdığı dönüşü değil).
        safeNative('FreezeEntityPosition', FreezeEntityPosition, veh, true)

        -- Daha önce bir renk seçilmişse (model değişse bile) yeni araca da uygula.
        if selectedColorGtaIndex then
            safeNative('SetVehicleColours', SetVehicleColours, veh, selectedColorGtaIndex, selectedColorGtaIndex)
        end

        sendVehicleStats(model, hash)
        SetModelAsNoLongerNeeded(hash)
    end)
end)

-- client/main.lua çağırır: NUI'den seçilen renk (server zaten Config.Colors'a
-- göre doğrulayıp gtaIndex'e çevirmiştir — burada ham index kabul edilir).
function SetPreviewColor(gtaIndex)
    selectedColorGtaIndex = gtaIndex
    if previewVehicle and DoesEntityExist(previewVehicle) then
        pcall(SetVehicleColours, previewVehicle, gtaIndex, gtaIndex)
    end
end

-- ── Showroom yaşam döngüsü (client/main.lua çağırır) ─────────────────────────

-- fixedPoint: server'dan gelen { x, y, z, heading } (admin /dlrpoint [id]
-- preview ile ayarladıysa) veya nil (ayarlamadıysa — otomatik moda düşer).
function EnterShowroom(fixedPoint)
    if showroomActive then return end
    showroomActive = true

    if fixedPoint and fixedPoint.x then
        fixedAnchorMode = true
        anchor = { x = fixedPoint.x, y = fixedPoint.y, z = fixedPoint.z, heading = fixedPoint.heading or 0.0 }
    else
        fixedAnchorMode = false
        anchor = computeAnchor()
    end

    local ped = PlayerPedId()
    FreezeEntityPosition(ped, true)
    createShowroomCam()

    -- Yavaş dönüş: tur ~45 sn (60 fps'te kare başına 0.13°) — sakin, premium.
    CreateThread(function()
        while showroomActive do
            if previewVehicle and DoesEntityExist(previewVehicle) and not spinPaused then
                SetEntityHeading(previewVehicle, GetEntityHeading(previewVehicle) + 0.13)
            end
            Wait(0)
        end
    end)
end

function ExitShowroom()
    if not showroomActive then return end
    showroomActive = false
    deletePreview()
    destroyShowroomCam()
    FreezeEntityPosition(PlayerPedId(), false)
    anchor = nil
    fixedAnchorMode = false
    selectedColorGtaIndex = nil
end

-- Eski ad — client/main.lua kapanışta çağırıyor.
function ClearDealershipPreview()
    ExitShowroom()
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    ExitShowroom()
end)
