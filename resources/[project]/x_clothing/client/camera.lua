-- x_clothing - Smooth preset camera system
-- Positions camera in front of the ped and moves smoothly between focus areas.

local clothingCam       = nil
local currentFocus      = 'full_body'
local camTargetOffset   = nil
local camTargetFov      = nil
local camCurrentPos     = nil
local camThread         = nil
local clothingCamFrozen = false  -- true while freecam owns rendering

-- ── Internal helpers ──────────────────────────────────────────────────────────

local function lerp(a, b, t)
    return a + (b - a) * t
end

local function lerpVec(a, b, t)
    return { x = lerp(a.x, b.x, t), y = lerp(a.y, b.y, t), z = lerp(a.z, b.z, t) }
end

local function calcCamPos(ped, headingOffset, offset)
    local pedCoords  = GetEntityCoords(ped)
    local pedHeading = GetEntityHeading(ped) + headingOffset
    local rad = math.rad(pedHeading)
    local wx  = pedCoords.x + offset.x * math.cos(rad) - offset.y * math.sin(rad)
    local wy  = pedCoords.y + offset.x * math.sin(rad) + offset.y * math.cos(rad)
    local wz  = pedCoords.z + offset.z
    return { x = wx, y = wy, z = wz }
end

-- ── Create / destroy ──────────────────────────────────────────────────────────

function CreateClothingCamera()
    if clothingCam then return end

    local ped    = PlayerPedId()
    local preset = Config.CameraPresets['full_body']
    local pos    = calcCamPos(ped, preset.headingOffset, preset.offset)

    clothingCam       = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    camCurrentPos     = pos
    camTargetOffset   = preset.offset
    camTargetFov      = preset.fov
    currentFocus      = 'full_body'
    clothingCamFrozen = false

    SetCamCoord(clothingCam, pos.x, pos.y, pos.z)
    SetCamFov(clothingCam, preset.fov)

    local pedCoords = GetEntityCoords(ped)
    PointCamAtCoord(clothingCam, pedCoords.x, pedCoords.y, pedCoords.z + 0.2)

    RenderScriptCams(true, false, 0, true, false)
    FreezeEntityPosition(ped, true)
    TaskTurnPedToFaceCoord(ped, pos.x, pos.y, pos.z, -1)

    StartCamSmoothThread()
end

function DestroyClothingCamera()
    if clothingCam then
        RenderScriptCams(false, true, 500, true, false)
        DestroyCam(clothingCam, false)
        clothingCam = nil
    end
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    ClearPedTasks(ped)
end

-- ── Focus change ──────────────────────────────────────────────────────────────

-- Called when the user selects a category tab.
--
-- Freecam aktif veya park edilmişse (kullanıcı F ile özel bir açı
-- ayarladıysa) BU FONKSİYON HİÇBİR ŞEY YAPMAZ — kategori değişimi kamerayı
-- zorla preset konumuna atmamalı, kullanıcı freecam'i kendi elleriyle
-- kapatana (F) veya mağazadan çıkana (closeUI, TerminateFreecam'i doğrudan
-- çağırır) kadar konumu korunur. Freecam kapalıyken davranış eskisiyle
-- birebir aynı.
function SetCameraFocus(focusName)
    if IsFreecamEngaged() then return end

    local preset = Config.CameraPresets[focusName] or Config.CameraPresets['full_body']
    currentFocus            = focusName
    camTargetOffset         = preset.offset
    camTargetFov            = preset.fov
    camTargetHeadingOffset  = preset.headingOffset or 0.0
    clothingCamFrozen       = false
end

-- ── Freecam integration ───────────────────────────────────────────────────────

function PauseClothingCamera()
    if clothingCam then
        SetCamActive(clothingCam, false)
        clothingCamFrozen = true
    end
end

function ResumeClothingCamera()
    if clothingCam then
        SetCamActive(clothingCam, true)
        RenderScriptCams(true, false, 0, true, false)
    end
end

-- ── Smooth update thread ──────────────────────────────────────────────────────

function StartCamSmoothThread()
    if camThread then return end
    camThread = true

    CreateThread(function()
        local currentFov           = Config.CameraPresets['full_body'].fov
        local currentHeadingOffset = 0.0
        camTargetHeadingOffset     = 0.0

        while clothingCam do
            local ped    = PlayerPedId()
            local preset = Config.CameraPresets[currentFocus] or Config.CameraPresets['full_body']

            if clothingCamFrozen then
                -- clothingCam is deactivated while freecam renders.
                -- Keep ped facing the last known clothing cam position.
                local pedPos = GetEntityCoords(ped)
                local angle  = math.deg(math.atan(camCurrentPos.x - pedPos.x, camCurrentPos.y - pedPos.y))
                SetEntityHeading(ped, angle)
            else
                local t = Config.CameraSmoothing

                currentHeadingOffset = lerp(currentHeadingOffset, camTargetHeadingOffset or 0.0, t)

                local targetPos = calcCamPos(ped, currentHeadingOffset, camTargetOffset or preset.offset)
                camCurrentPos   = lerpVec(camCurrentPos, targetPos, t)
                currentFov      = lerp(currentFov, camTargetFov or preset.fov, t)

                SetCamCoord(clothingCam, camCurrentPos.x, camCurrentPos.y, camCurrentPos.z)
                SetCamFov(clothingCam, currentFov)

                local focusZ = preset.offset.z - 0.15
                local pedPos = GetEntityCoords(ped)
                PointCamAtCoord(clothingCam, pedPos.x, pedPos.y, pedPos.z + focusZ + 0.15)

                local pedVec = GetEntityCoords(ped)
                local angle  = math.deg(math.atan(camCurrentPos.x - pedVec.x, camCurrentPos.y - pedVec.y))
                SetEntityHeading(ped, angle)
            end

            Wait(0)
        end
        camThread = nil
    end)
end
