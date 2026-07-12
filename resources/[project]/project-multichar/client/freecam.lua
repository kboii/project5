-- ─────────────────────────────────────────────────────────────────────────────
-- Appearance Freecam — Bounded freecam module for the appearance editor
-- ─────────────────────────────────────────────────────────────────────────────

AppearanceFreecam = {
    active                  = false,
    cam                     = nil,
    position                = vector3(0.0, 0.0, 0.0),
    rotation                = { pitch = 0.0, yaw = 0.0, roll = 0.0 },
    speed                   = 0.08,
    fov                     = 55.0,
    maxDistanceFromCharacter = 6.0,
    minDistanceFromCharacter = 0.25,
    characterPosition        = vector3(0.0, 0.0, 0.0),
    threadRunning            = false,
    inputBlocked             = false,
}

-- ─── Helpers ─────────────────────────────────────────────────────────────────

local function DrawDebugText(x, y, text)
    SetTextFont(0)
    SetTextScale(0.0, 0.32)
    SetTextColour(255, 230, 50, 220)
    SetTextOutline()
    SetTextEntry("STRING")
    AddTextComponentString(text)
    DrawText(x, y)
end

function RotationToDirection(rot)
    local pitch = math.rad(rot.pitch)
    local yaw   = math.rad(rot.yaw)
    return vector3(
        -math.sin(yaw) * math.cos(pitch),
         math.cos(yaw) * math.cos(pitch),
         math.sin(pitch)
    )
end

function GetRightVectorFromYaw(yaw)
    local rad = math.rad(yaw + 90.0)
    return vector3(-math.sin(rad), math.cos(rad), 0.0)
end

-- Kameranın şu an baktığı konumdan hedefe yaw hesapla (sadece preset için)
local function CalcYawToTarget(camPos, targetPos)
    local dx = targetPos.x - camPos.x
    local dy = targetPos.y - camPos.y
    return math.deg(math.atan(-dx, dy))
end

local function CalcPitchToTarget(camPos, targetPos)
    local dx  = targetPos.x - camPos.x
    local dy  = targetPos.y - camPos.y
    local dz  = targetPos.z - camPos.z
    local hd  = math.sqrt(dx*dx + dy*dy)
    return math.deg(math.atan(dz, hd))
end

-- ─── Open ─────────────────────────────────────────────────────────────────────

function OpenAppearanceFreecam(targetPed)
    if AppearanceFreecam.active then return end

    targetPed = (targetPed and DoesEntityExist(targetPed)) and targetPed or PlayerPedId()
    local pedCoords = GetEntityCoords(targetPed)

    AppearanceFreecam.characterPosition    = pedCoords
    AppearanceFreecam.maxDistanceFromCharacter = Config.AppearanceFreecam.maxDistanceFromCharacter
    AppearanceFreecam.minDistanceFromCharacter = Config.AppearanceFreecam.minDistanceFromCharacter
    AppearanceFreecam.speed                = Config.AppearanceFreecam.defaultSpeed
    AppearanceFreecam.fov                  = Config.AppearanceFreecam.defaultFov
    AppearanceFreecam.inputBlocked         = false

    -- Freeze & hide player ped
    if Config.AppearanceFreecam.freezePlayer then
        FreezeEntityPosition(PlayerPedId(), true)
    end
    if Config.AppearanceFreecam.hideRadar then
        DisplayRadar(false)
    end
    SetNuiFocus(true, true)
    if Config.AppearanceFreecam.keepNuiInput then
        SetNuiFocusKeepInput(true)
    end

    -- Başlangıç pozisyonu: karakterin önü (forward direction) + biraz yukarı
    local heading = GetEntityHeading(targetPed)
    local hr      = math.rad(heading)
    local fwdX    = -math.sin(hr)
    local fwdY    =  math.cos(hr)

    local startPos = vector3(
        pedCoords.x + fwdX * 2.5,
        pedCoords.y + fwdY * 2.5,
        pedCoords.z + 0.5
    )

    -- Başlangıçta karaktere bak (sadece başlangıç rotasyonu)
    local startYaw   = CalcYawToTarget(startPos, vector3(pedCoords.x, pedCoords.y, pedCoords.z + 0.5))
    local startPitch = CalcPitchToTarget(startPos, vector3(pedCoords.x, pedCoords.y, pedCoords.z + 0.5))

    AppearanceFreecam.position          = startPos
    AppearanceFreecam.rotation.pitch    = startPitch
    AppearanceFreecam.rotation.yaw      = startYaw
    AppearanceFreecam.rotation.roll     = 0.0

    -- Script camera
    local cam = CreateCam("DEFAULT_SCRIPTED_CAMERA", true)
    SetCamCoord(cam, startPos.x, startPos.y, startPos.z)
    SetCamRot(cam, startPitch, 0.0, startYaw, 2)
    SetCamFov(cam, AppearanceFreecam.fov)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 500, true, true)

    AppearanceFreecam.cam    = cam
    AppearanceFreecam.active = true

    print("[AppearanceFreecam] Appearance freecam opened")
    StartAppearanceFreecamThread()
end

-- ─── Close ────────────────────────────────────────────────────────────────────

function CloseAppearanceFreecam()
    if not AppearanceFreecam.active then return end

    AppearanceFreecam.active      = false
    AppearanceFreecam.threadRunning = false

    RenderScriptCams(false, true, 500, true, true)
    Wait(100)

    if AppearanceFreecam.cam then
        DestroyCam(AppearanceFreecam.cam, false)
        AppearanceFreecam.cam = nil
    end

    FreezeEntityPosition(PlayerPedId(), false)
    DisplayRadar(true)
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)

    AppearanceFreecam.inputBlocked = false

    print("[AppearanceFreecam] Appearance freecam closed")
end

-- ─── Reset ────────────────────────────────────────────────────────────────────

function ResetAppearanceFreecam()
    if not AppearanceFreecam.active then return end

    local pedCoords = AppearanceFreecam.characterPosition
    local ped       = PlayerPedId()
    local heading   = GetEntityHeading(ped)
    local hr        = math.rad(heading)
    local fwdX      = -math.sin(hr)
    local fwdY      =  math.cos(hr)

    local resetPos = vector3(
        pedCoords.x + fwdX * 2.5,
        pedCoords.y + fwdY * 2.5,
        pedCoords.z + 0.5
    )

    AppearanceFreecam.position       = resetPos
    AppearanceFreecam.rotation.pitch = CalcPitchToTarget(resetPos, vector3(pedCoords.x, pedCoords.y, pedCoords.z + 0.5))
    AppearanceFreecam.rotation.yaw   = CalcYawToTarget(resetPos, vector3(pedCoords.x, pedCoords.y, pedCoords.z + 0.5))
    AppearanceFreecam.fov            = Config.AppearanceFreecam.defaultFov
    AppearanceFreecam.speed          = Config.AppearanceFreecam.defaultSpeed

    print("[AppearanceFreecam] Camera reset to default position")
end

-- ─── Presets ──────────────────────────────────────────────────────────────────

function SetAppearanceFreecamPreset(presetName)
    if not AppearanceFreecam.active then return end

    -- Her preset için karakter pozisyonunu güncelle
    local ped = (previewPed and DoesEntityExist(previewPed)) and previewPed or PlayerPedId()
    local pedCoords = GetEntityCoords(ped)
    AppearanceFreecam.characterPosition = pedCoords

    local heading = GetEntityHeading(ped)
    local hr  = math.rad(heading)
    local fwdX = -math.sin(hr)
    local fwdY =  math.cos(hr)
    local rgtX =  math.cos(hr)
    local rgtY =  math.sin(hr)

    local newPos, newPitch, newFov

    if presetName == 'face' then
        newPos   = vector3(pedCoords.x + fwdX * 1.2,  pedCoords.y + fwdY * 1.2,  pedCoords.z + 0.65)
        newPitch = -5.0
        newFov   = 30.0

    elseif presetName == 'back' then
        -- Kamera karakterin ARKASINA gider, sırt görünür
        newPos   = vector3(pedCoords.x - fwdX * 2.0,  pedCoords.y - fwdY * 2.0,  pedCoords.z + 0.3)
        newPitch = -5.0
        newFov   = 45.0

    elseif presetName == 'left' then
        newPos   = vector3(pedCoords.x - rgtX * 2.0,  pedCoords.y - rgtY * 2.0,  pedCoords.z + 0.3)
        newPitch = -5.0
        newFov   = 45.0

    elseif presetName == 'right' then
        newPos   = vector3(pedCoords.x + rgtX * 2.0,  pedCoords.y + rgtY * 2.0,  pedCoords.z + 0.3)
        newPitch = -5.0
        newFov   = 45.0

    elseif presetName == 'fullbody' then
        newPos   = vector3(pedCoords.x + fwdX * 3.0,  pedCoords.y + fwdY * 3.0,  pedCoords.z + 0.3)
        newPitch = -8.0
        newFov   = 55.0

    elseif presetName == 'shoes' then
        newPos   = vector3(pedCoords.x + fwdX * 1.2,  pedCoords.y + fwdY * 1.2,  pedCoords.z + 0.2)
        newPitch = -35.0
        newFov   = 35.0

    else
        return
    end

    -- Preset sonrası kamera karaktere bakacak şekilde başlar,
    -- sonra freecam devralır — artık otomatik kilitlenmez.
    local newYaw = CalcYawToTarget(newPos, vector3(pedCoords.x, pedCoords.y, pedCoords.z + 0.5))

    AppearanceFreecam.position       = newPos
    AppearanceFreecam.rotation.pitch = newPitch
    AppearanceFreecam.rotation.yaw   = newYaw
    AppearanceFreecam.fov            = newFov or AppearanceFreecam.fov

    print("[AppearanceFreecam] Preset applied: " .. presetName)
    -- Thread kendi update loop'unda pozisyonu uygulayacak
end

-- ─── Thread ───────────────────────────────────────────────────────────────────

function StartAppearanceFreecamThread()
    if AppearanceFreecam.threadRunning then return end
    AppearanceFreecam.threadRunning = true

    print("[AppearanceFreecam] Appearance freecam thread running")

    CreateThread(function()
        while AppearanceFreecam.active do
            -- Tüm gameplay kontrollerini devre dışı bırak
            DisableAllControlActions(0)

            if not AppearanceFreecam.inputBlocked then

                -- ── Mouse look ──────────────────────────────────────────────
                local mouseX = GetDisabledControlNormal(0, 1) * Config.AppearanceFreecam.mouseSensitivity
                local mouseY = GetDisabledControlNormal(0, 2) * Config.AppearanceFreecam.mouseSensitivity

                AppearanceFreecam.rotation.yaw   = AppearanceFreecam.rotation.yaw   - mouseX
                AppearanceFreecam.rotation.pitch  = AppearanceFreecam.rotation.pitch  - mouseY

                -- Pitch clamp
                AppearanceFreecam.rotation.pitch = math.max(
                    Config.AppearanceFreecam.pitchMin,
                    math.min(Config.AppearanceFreecam.pitchMax, AppearanceFreecam.rotation.pitch)
                )

                -- ── Movement ────────────────────────────────────────────────
                local fwd = RotationToDirection(AppearanceFreecam.rotation)
                local rgt = GetRightVectorFromYaw(AppearanceFreecam.rotation.yaw)
                local up  = vector3(0.0, 0.0, 1.0)

                local mX, mY, mZ = 0.0, 0.0, 0.0

                if IsDisabledControlPressed(0, 32) then  -- W ileri
                    mX = mX + fwd.x; mY = mY + fwd.y; mZ = mZ + fwd.z
                end
                if IsDisabledControlPressed(0, 33) then  -- S geri
                    mX = mX - fwd.x; mY = mY - fwd.y; mZ = mZ - fwd.z
                end
                if IsDisabledControlPressed(0, 34) then  -- A sol strafe
                    mX = mX - rgt.x; mY = mY - rgt.y
                end
                if IsDisabledControlPressed(0, 35) then  -- D sağ strafe
                    mX = mX + rgt.x; mY = mY + rgt.y
                end
                if IsDisabledControlPressed(0, 44) then  -- Q aşağı
                    mZ = mZ - 1.0
                end
                if IsDisabledControlPressed(0, 38) then  -- E yukarı
                    mZ = mZ + 1.0
                end

                -- ── Speed ───────────────────────────────────────────────────
                local spd = AppearanceFreecam.speed
                if IsDisabledControlPressed(0, 21) then  -- Shift hızlı
                    spd = spd * Config.AppearanceFreecam.fastMultiplier
                end
                if IsDisabledControlPressed(0, 36) then  -- Ctrl yavaş
                    spd = spd * Config.AppearanceFreecam.slowMultiplier
                end

                -- ── Yeni pozisyon ────────────────────────────────────────────
                local curPos = AppearanceFreecam.position
                local newPos = vector3(
                    curPos.x + mX * spd,
                    curPos.y + mY * spd,
                    curPos.z + mZ * spd
                )

                -- ── Distance clamp ───────────────────────────────────────────
                local charPos = AppearanceFreecam.characterPosition
                local dist    = #(newPos - charPos)

                if dist > AppearanceFreecam.maxDistanceFromCharacter then
                    local dir = (newPos - charPos) / dist
                    newPos = charPos + dir * AppearanceFreecam.maxDistanceFromCharacter
                    print("[AppearanceFreecam] Max distance clamp triggered")
                elseif dist < AppearanceFreecam.minDistanceFromCharacter then
                    local rawDist = #(newPos - charPos)
                    if rawDist > 0.001 then
                        local dir = (newPos - charPos) / rawDist
                        newPos = charPos + dir * AppearanceFreecam.minDistanceFromCharacter
                    end
                end

                AppearanceFreecam.position = newPos

                -- ── FOV — mouse wheel ────────────────────────────────────────
                if IsDisabledControlJustPressed(0, 15) then  -- Wheel up: zoom in
                    AppearanceFreecam.fov = math.max(Config.AppearanceFreecam.minFov, AppearanceFreecam.fov - 3.0)
                end
                if IsDisabledControlJustPressed(0, 14) then  -- Wheel down: zoom out
                    AppearanceFreecam.fov = math.min(Config.AppearanceFreecam.maxFov, AppearanceFreecam.fov + 3.0)
                end

                -- ── R: reset ─────────────────────────────────────────────────
                if IsDisabledControlJustPressed(0, 45) then
                    ResetAppearanceFreecam()
                end

            end -- inputBlocked

            -- ── Kamerayı uygula (her frame, inputBlocked'dan bağımsız) ──────
            if AppearanceFreecam.cam then
                local p = AppearanceFreecam.position
                local r = AppearanceFreecam.rotation
                SetCamCoord(AppearanceFreecam.cam, p.x, p.y, p.z)
                SetCamRot(AppearanceFreecam.cam, r.pitch, 0.0, r.yaw, 2)
                SetCamFov(AppearanceFreecam.cam, AppearanceFreecam.fov)
            end

            -- ── Debug overlay ────────────────────────────────────────────────
            if Config.AppearanceFreecam.showDebug then
                local p    = AppearanceFreecam.position
                local r    = AppearanceFreecam.rotation
                local dist = #(p - AppearanceFreecam.characterPosition)
                DrawDebugText(0.01, 0.05, "[FreeCam] ACTIVE")
                DrawDebugText(0.01, 0.08, ("Pos:   %.2f  %.2f  %.2f"):format(p.x, p.y, p.z))
                DrawDebugText(0.01, 0.11, ("Pitch: %.2f   Yaw: %.2f"):format(r.pitch, r.yaw))
                DrawDebugText(0.01, 0.14, ("Speed: %.3f   FOV: %.1f"):format(AppearanceFreecam.speed, AppearanceFreecam.fov))
                DrawDebugText(0.01, 0.17, ("Dist:  %.2f / %.2f"):format(dist, AppearanceFreecam.maxDistanceFromCharacter))
                DrawDebugText(0.01, 0.20, ("Blocked: %s"):format(tostring(AppearanceFreecam.inputBlocked)))
            end

            Wait(0)
        end

        AppearanceFreecam.threadRunning = false
        print("[AppearanceFreecam] Appearance freecam thread stopped")
    end)
end

function StopAppearanceFreecamThread()
    AppearanceFreecam.active = false
    -- Thread bir sonraki Wait(0)'da durur
end

-- ─── NUI Callbacks ───────────────────────────────────────────────────────────

RegisterNUICallback('appearanceFreecam:setInputBlocked', function(data, cb)
    AppearanceFreecam.inputBlocked = data.blocked == true
    cb({})
end)

RegisterNUICallback('appearanceFreecam:reset', function(data, cb)
    ResetAppearanceFreecam()
    cb({})
end)

RegisterNUICallback('appearanceFreecam:setFov', function(data, cb)
    if data.fov then
        AppearanceFreecam.fov = math.max(
            Config.AppearanceFreecam.minFov,
            math.min(Config.AppearanceFreecam.maxFov, tonumber(data.fov))
        )
    end
    cb({})
end)

RegisterNUICallback('appearanceFreecam:setSpeed', function(data, cb)
    if data.speed then
        AppearanceFreecam.speed = tonumber(data.speed)
    end
    cb({})
end)

RegisterNUICallback('appearanceFreecam:preset', function(data, cb)
    if data.preset then
        SetAppearanceFreecamPreset(data.preset)
    end
    cb({})
end)

RegisterNUICallback('appearanceFreecam:close', function(data, cb)
    CloseAppearanceFreecam()
    cb({})
end)
