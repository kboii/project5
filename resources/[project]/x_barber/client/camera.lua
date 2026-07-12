-- x_barber - Smooth preset camera sistemi + freecam entegrasyonu
-- Preset'ler arası smooth geçiş yapan scripted camera, artık F tuşuyla
-- açılan freecam'e de (client/freecam.lua) pause/resume ile bağlı —
-- x_clothing'in kamera mimarisiyle aynı mantık.

local barberCam               = nil
local currentFocus             = 'head_front'
local camTargetOffset          = nil
local camTargetFov             = nil
local camTargetHeadingOffset   = 0.0
local camCurrentPos            = nil
local camCurrentFov            = nil
local camCurrentHeadingOffset  = 0.0
local camThreadActive          = false
local barberCamFrozen          = false  -- true while freecam owns rendering

-- Ped'in heading'ine göre offset'i dünya koordinatına çevirir.
-- offset.x = sağ(+)/sol(-), offset.y = ileri(-)/geri(+), offset.z = yukarı.
local function calcCamPos(ped, headingOffset, offset)
    local pedCoords = GetEntityCoords(ped)
    local heading   = GetEntityHeading(ped) + (headingOffset or 0.0)
    local rad       = math.rad(heading)

    local fwdX, fwdY     = -math.sin(rad), math.cos(rad)
    local rightX, rightY =  math.cos(rad), math.sin(rad)

    return vector3(
        pedCoords.x + (offset.x * rightX) - (offset.y * fwdX),
        pedCoords.y + (offset.x * rightY) - (offset.y * fwdY),
        pedCoords.z + offset.z
    )
end

local function lerp(a, b, t) return a + (b - a) * t end

local function lerpVec(a, b, t)
    return vector3(lerp(a.x, b.x, t), lerp(a.y, b.y, t), lerp(a.z, b.z, t))
end

local function startSmoothThread()
    if camThreadActive then return end
    camThreadActive = true
    CreateThread(function()
        while camThreadActive and barberCam do
            local ped = PlayerPedId()

            if barberCamFrozen then
                -- barberCam freecam render ederken devre dışı — ped'i son
                -- kamera pozisyonuna baksın diye çevirmeye devam et.
                local pedPos = GetEntityCoords(ped)
                local angle  = math.deg(math.atan(camCurrentPos.x - pedPos.x, camCurrentPos.y - pedPos.y))
                SetEntityHeading(ped, angle)
            else
                local t = Config.CameraSmoothing

                camCurrentHeadingOffset = lerp(camCurrentHeadingOffset, camTargetHeadingOffset, t)
                local targetPos = calcCamPos(ped, camCurrentHeadingOffset, camTargetOffset)
                camCurrentPos = lerpVec(camCurrentPos, targetPos, t)
                camCurrentFov = lerp(camCurrentFov, camTargetFov, t)

                SetCamCoord(barberCam, camCurrentPos.x, camCurrentPos.y, camCurrentPos.z)
                SetCamFov(barberCam, camCurrentFov)

                local pedCoords = GetEntityCoords(ped)
                PointCamAtCoord(barberCam, pedCoords.x, pedCoords.y, pedCoords.z + 0.62)
            end

            Wait(0)
        end
    end)
end

-- ── Dışa açık fonksiyonlar ────────────────────────────────────────────────────

function CreateBarberCamera()
    local ped    = PlayerPedId()
    local preset = Config.CameraPresets['head_front']
    currentFocus = 'head_front'
    barberCamFrozen = false

    camTargetOffset         = preset.offset
    camTargetFov            = preset.fov
    camTargetHeadingOffset  = preset.headingOffset

    local startPos = calcCamPos(ped, preset.headingOffset, preset.offset)
    camCurrentPos           = startPos
    camCurrentFov           = preset.fov
    camCurrentHeadingOffset = preset.headingOffset

    barberCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(barberCam, startPos.x, startPos.y, startPos.z)
    SetCamFov(barberCam, preset.fov)

    local pedCoords = GetEntityCoords(ped)
    PointCamAtCoord(barberCam, pedCoords.x, pedCoords.y, pedCoords.z + 0.62)

    RenderScriptCams(true, false, 0, true, false)
    FreezeEntityPosition(ped, true)
    TaskTurnPedToFaceCoord(ped, startPos.x, startPos.y, startPos.z, -1)

    startSmoothThread()
end

function DestroyBarberCamera()
    camThreadActive = false
    if barberCam then
        RenderScriptCams(false, true, 500, true, false)
        DestroyCam(barberCam, false)
        barberCam = nil
    end

    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    ClearPedTasks(ped)
end

-- Kategori değişince çağrılır (client/main.lua'nın NUI callback'i tetikler).
--
-- Freecam aktif veya park edilmişse (kullanıcı F ile özel bir açı ayarladıysa)
-- BU FONKSİYON HİÇBİR ŞEY YAPMAZ — kategori değişimi kamerayı zorla preset
-- konumuna atmamalı, kullanıcı freecam'i kendi elleriyle kapatana (F) veya
-- mağazadan çıkana (closeUI, TerminateFreecam'i doğrudan çağırır) kadar
-- konumu korunur. Freecam kapalıyken davranış eskisiyle birebir aynı.
function SetCameraFocus(focusName)
    if IsFreecamEngaged() then return end

    local preset = Config.CameraPresets[focusName]
    if not preset then return end

    currentFocus            = focusName
    camTargetOffset         = preset.offset
    camTargetFov            = preset.fov
    camTargetHeadingOffset  = preset.headingOffset
    barberCamFrozen         = false
end

RegisterNetEvent('x_barber:client:setCameraFocus', function(focusName)
    SetCameraFocus(focusName)
end)

-- ── Freecam entegrasyonu ──────────────────────────────────────────────────────

function PauseBarberCamera()
    if barberCam then
        SetCamActive(barberCam, false)
        barberCamFrozen = true
    end
end

function ResumeBarberCamera()
    if barberCam then
        SetCamActive(barberCam, true)
        RenderScriptCams(true, false, 0, true, false)
    end
end
