-- x_tattoo - Smooth preset camera sistemi
-- x_barber/client/camera.lua ile BİREBİR aynı mimari (freecam entegrasyonu
-- HARİÇ — x_tattoo'da freecam yok, tattoo shop'ta zone sekmesi değiştirmek
-- yeterli oluyor). Presetler body_zone anahtarlıdır (Config.CameraPresets).

local tattooCam                = nil
local currentFocus              = 'torso'
local camTargetOffset           = nil
local camTargetFov              = nil
local camTargetHeadingOffset    = 0.0
local camCurrentPos             = nil
local camCurrentFov             = nil
local camCurrentHeadingOffset   = 0.0
local camThreadActive           = false

-- Ped'in heading'ine göre offset'i dünya koordinatına çevirir.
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
        while camThreadActive and tattooCam do
            local ped = PlayerPedId()
            local t = Config.CameraSmoothing

            camCurrentHeadingOffset = lerp(camCurrentHeadingOffset, camTargetHeadingOffset, t)
            local targetPos = calcCamPos(ped, camCurrentHeadingOffset, camTargetOffset)
            camCurrentPos = lerpVec(camCurrentPos, targetPos, t)
            camCurrentFov = lerp(camCurrentFov, camTargetFov, t)

            SetCamCoord(tattooCam, camCurrentPos.x, camCurrentPos.y, camCurrentPos.z)
            SetCamFov(tattooCam, camCurrentFov)

            local pedCoords = GetEntityCoords(ped)
            PointCamAtCoord(tattooCam, pedCoords.x, pedCoords.y, pedCoords.z + 0.62)

            Wait(0)
        end
    end)
end

function CreateTattooCamera()
    local ped    = PlayerPedId()
    local preset = Config.CameraPresets['torso']
    currentFocus = 'torso'

    camTargetOffset        = preset.offset
    camTargetFov           = preset.fov
    camTargetHeadingOffset = preset.headingOffset

    local startPos = calcCamPos(ped, preset.headingOffset, preset.offset)
    camCurrentPos           = startPos
    camCurrentFov           = preset.fov
    camCurrentHeadingOffset = preset.headingOffset

    tattooCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(tattooCam, startPos.x, startPos.y, startPos.z)
    SetCamFov(tattooCam, preset.fov)

    local pedCoords = GetEntityCoords(ped)
    PointCamAtCoord(tattooCam, pedCoords.x, pedCoords.y, pedCoords.z + 0.62)

    RenderScriptCams(true, false, 0, true, false)
    FreezeEntityPosition(ped, true)
    TaskTurnPedToFaceCoord(ped, startPos.x, startPos.y, startPos.z, -1)

    startSmoothThread()
end

function DestroyTattooCamera()
    camThreadActive = false
    if tattooCam then
        RenderScriptCams(false, true, 500, true, false)
        DestroyCam(tattooCam, false)
        tattooCam = nil
    end

    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    ClearPedTasks(ped)
end

-- body_zone değişince çağrılır (client/main.lua'nın NUI callback'i tetikler).
function SetCameraFocus(bodyZone)
    local preset = Config.CameraPresets[bodyZone]
    if not preset then return end

    currentFocus            = bodyZone
    camTargetOffset         = preset.offset
    camTargetFov            = preset.fov
    camTargetHeadingOffset  = preset.headingOffset
end

RegisterNetEvent('x_tattoo:client:setCameraFocus', function(bodyZone)
    SetCameraFocus(bodyZone)
end)
