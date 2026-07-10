-- ─────────────────────────────────────────────────────────────────────────────
-- Appearance Camera — Smooth preset camera for the character appearance screen
-- ─────────────────────────────────────────────────────────────────────────────

AppearanceCamera = {
    active          = false,
    cam             = nil,
    targetPed       = nil,
    characterPos    = vector3(0.0, 0.0, 0.0),
    pedHeading      = 0.0,
    originalHeading = 0.0,
    currentFocus    = 'fullbody',
    _abortFlag      = nil,
    _camTarget      = vector3(0.0, 0.0, 0.0),
    _camFov         = 45.0,
}

-- ── Category → focus map ──────────────────────────────────────────────────────

local categoryCameraMap = {
    -- Yüz grubu
    heritage    = 'face',
    face        = 'face',
    nose        = 'face',
    eyes        = 'face',
    jaw         = 'face',
    skin        = 'face',
    makeup      = 'face',
    beard       = 'face',
    eyebrows    = 'face',
    overlays    = 'face',
    -- Saç
    hair        = 'hair',
    -- Üst vücut
    tops        = 'upperbody',
    undershirt  = 'upperbody',
    body        = 'upperbody',
    torso       = 'upperbody',
    arms        = 'upperbody',
    armor       = 'upperbody',
    accessories = 'upperbody',
    bags        = 'upperbody',
    clothes     = 'upperbody',
    -- Alt vücut
    pants       = 'lowerbody',
    legs        = 'lowerbody',
    -- Ayakkabı
    shoes       = 'shoes',
    -- Tam vücut
    props       = 'fullbody',
    outfit      = 'fullbody',
    fullbody    = 'fullbody',
}

-- ── Math helpers ──────────────────────────────────────────────────────────────

local function SmoothStep(t)
    return t * t * (3.0 - 2.0 * t)
end

local function LerpFloat(a, b, t)
    return a + (b - a) * t
end

local function LerpVector3(a, b, t)
    return vector3(
        a.x + (b.x - a.x) * t,
        a.y + (b.y - a.y) * t,
        a.z + (b.z - a.z) * t
    )
end

-- ── Local-space offset → world position ──────────────────────────────────────
-- offset.x = ped'in sağ yönü, offset.y = ped'in ileri yönü, offset.z = yukarı

local function LocalToWorld(pedPos, heading, offset)
    local hr   = math.rad(heading)
    local fwdX = -math.sin(hr)
    local fwdY =  math.cos(hr)
    local rgtX =  math.cos(hr)
    local rgtY =  math.sin(hr)
    return vector3(
        pedPos.x + rgtX * offset.x + fwdX * offset.y,
        pedPos.y + rgtY * offset.x + fwdY * offset.y,
        pedPos.z + offset.z
    )
end

-- ── Open ──────────────────────────────────────────────────────────────────────

function OpenAppearanceCamera(targetPed)
    if AppearanceCamera.active then return end

    targetPed = (targetPed and DoesEntityExist(targetPed)) and targetPed or PlayerPedId()

    local pedPos   = GetEntityCoords(targetPed)
    local origHead = GetEntityHeading(targetPed)
    local pedHead  = Config.AppearanceCamera.pedHeading

    AppearanceCamera.targetPed      = targetPed
    AppearanceCamera.characterPos   = pedPos
    AppearanceCamera.pedHeading     = pedHead
    AppearanceCamera.originalHeading = origHead
    AppearanceCamera.currentFocus   = 'fullbody'
    AppearanceCamera._abortFlag     = nil

    -- Ped'i kameraya karşı döndür ve sabitle
    SetEntityHeading(targetPed, pedHead)
    FreezeEntityPosition(targetPed, true)

    -- Fullbody preset
    local preset  = Config.AppearanceCamera.presets.fullbody
    local camPos  = LocalToWorld(pedPos, pedHead, preset.offset)
    local camTgt  = LocalToWorld(pedPos, pedHead, preset.targetOffset)

    AppearanceCamera._camTarget = camTgt
    AppearanceCamera._camFov    = preset.fov

    local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, camPos.x, camPos.y, camPos.z)
    PointCamAtCoord(cam, camTgt.x, camTgt.y, camTgt.z)
    SetCamFov(cam, preset.fov)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 500, true, true)

    AppearanceCamera.cam    = cam
    AppearanceCamera.active = true

    print('[AppearanceCamera] Açıldı — ped heading: ' .. pedHead)
end

-- ── Close ─────────────────────────────────────────────────────────────────────

function CloseAppearanceCamera()
    if not AppearanceCamera.active then return end

    -- Geçiş animasyonunu durdur
    if AppearanceCamera._abortFlag then
        AppearanceCamera._abortFlag.active = true
        AppearanceCamera._abortFlag = nil
    end

    AppearanceCamera.active = false

    RenderScriptCams(false, true, 500, true, true)
    Wait(100)

    if AppearanceCamera.cam then
        DestroyCam(AppearanceCamera.cam, false)
        AppearanceCamera.cam = nil
    end

    -- Preview ped'i unfreeze et
    if AppearanceCamera.targetPed and DoesEntityExist(AppearanceCamera.targetPed) then
        FreezeEntityPosition(AppearanceCamera.targetPed, false)
    end
    AppearanceCamera.targetPed = nil

    print('[AppearanceCamera] Kapatıldı')
end

-- ── Focus / Smooth transition ─────────────────────────────────────────────────

function SetAppearanceCameraFocus(focusName)
    if not AppearanceCamera.active then return end

    local preset = Config.AppearanceCamera.presets[focusName]
    if not preset then
        focusName = 'fullbody'
        preset    = Config.AppearanceCamera.presets.fullbody
    end

    if AppearanceCamera.currentFocus == focusName then return end

    -- Aktif geçişi durdur
    if AppearanceCamera._abortFlag then
        AppearanceCamera._abortFlag.active = true
    end

    local abort = { active = false }
    AppearanceCamera._abortFlag = abort

    AppearanceCamera.currentFocus = focusName

    local pedPos  = AppearanceCamera.characterPos
    local heading = AppearanceCamera.pedHeading

    -- Başlangıç: kameranın şu anki gerçek pozisyonu, izlenen hedef
    local startPos    = GetCamCoord(AppearanceCamera.cam)
    local startTarget = AppearanceCamera._camTarget
    local startFov    = AppearanceCamera._camFov

    -- Bitiş: yeni preset değerleri
    local endPos    = LocalToWorld(pedPos, heading, preset.offset)
    local endTarget = LocalToWorld(pedPos, heading, preset.targetOffset)
    local endFov    = preset.fov

    local duration  = Config.AppearanceCamera.transitionTime / 1000.0

    CreateThread(function()
        local startTime = GetGameTimer()

        while AppearanceCamera.active and not abort.active do
            local elapsed = (GetGameTimer() - startTime) / 1000.0
            local t       = math.min(elapsed / duration, 1.0)
            local eased   = SmoothStep(t)

            local curPos    = LerpVector3(startPos,    endPos,    eased)
            local curTarget = LerpVector3(startTarget, endTarget, eased)
            local curFov    = LerpFloat(startFov, endFov, eased)

            if AppearanceCamera.cam then
                SetCamCoord(AppearanceCamera.cam, curPos.x, curPos.y, curPos.z)
                PointCamAtCoord(AppearanceCamera.cam, curTarget.x, curTarget.y, curTarget.z)
                SetCamFov(AppearanceCamera.cam, curFov)

                -- Sonraki geçiş için mevcut durumu kaydet
                AppearanceCamera._camTarget = curTarget
                AppearanceCamera._camFov    = curFov
            end

            if t >= 1.0 then break end
            Wait(0)
        end
    end)

    print('[AppearanceCamera] Focus: ' .. focusName)
end

-- ── NUI Callbacks ─────────────────────────────────────────────────────────────

RegisterNUICallback('appearance:categoryChanged', function(data, cb)
    local category = data.category or 'fullbody'
    local focus    = categoryCameraMap[category] or 'fullbody'
    SetAppearanceCameraFocus(focus)
    cb({ ok = true })
end)

RegisterNUICallback('appearanceCamera:close', function(data, cb)
    CloseAppearanceCamera()
    -- Preview pedi de temizle (step1'e geri dönüşte)
    if previewPed and DoesEntityExist(previewPed) then
        DeleteEntity(previewPed)
        previewPed = nil
    end
    cb({})
end)
