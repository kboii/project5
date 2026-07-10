-- x_barber - CamHunt-style freecam
-- x_clothing'in freecam sistemiyle birebir aynı mantık (bkz. x_clothing/
-- client/freecam.lua) — sadece PauseBarberCamera/ResumeBarberCamera'ya ve
-- x_ui'nin 'barber' app'ine bağlanıyor.
-- Toggle with F key or the NUI panel button.
-- WASD = move, Q/E = down/up, Mouse = look, Scroll = speed.
--
-- "Park" model: pressing F stops the movement loop but the freecam camera object
-- stays alive as the GTA rendering cam.  Position/rotation are NEVER transferred
-- to another camera object, so HDG cannot change.
-- TerminateFreecam() destroys it for real (called on category select / shop close).

local freecamActive = false   -- true only while the movement loop is running
local freecam       = nil     -- non-nil while the cam object exists (active OR parked)
local fcSpeed       = 1.5

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- ── Movement loop ─────────────────────────────────────────────────────────────
-- Extracted so it can be (re)started without re-creating the cam object.

local function StartFreecamLoop()
    CreateThread(function()
        local lastUpdate = 0
        while freecamActive do
            DisableControlAction(0, 199, true)
            DisableControlAction(0, 200, true)
            DisableControlAction(0, 24,  true)
            DisableControlAction(0, 25,  true)

            if IsControlJustPressed(0, 23) then
                DeactivateFreecam()
                return
            end

            local rot = GetCamRot(freecam, 2)
            local rZ  = math.rad(rot.z)
            local rX  = math.rad(rot.x)
            local s   = fcSpeed * 0.07

            local fX  = -math.sin(rZ) * math.cos(rX)
            local fY  =  math.cos(rZ) * math.cos(rX)
            local fZ  =  math.sin(rX)
            local sX  =  math.cos(rZ)
            local sY  =  math.sin(rZ)

            local dx, dy, dz = 0.0, 0.0, 0.0
            if IsControlPressed(0, 32) then dx=dx+fX*s; dy=dy+fY*s; dz=dz+fZ*s end
            if IsControlPressed(0, 33) then dx=dx-fX*s; dy=dy-fY*s; dz=dz-fZ*s end
            if IsControlPressed(0, 34) then dx=dx-sX*s; dy=dy-sY*s             end
            if IsControlPressed(0, 35) then dx=dx+sX*s; dy=dy+sY*s             end
            if IsControlPressed(0, 44) then dz=dz-s*0.6                        end
            if IsControlPressed(0, 38) then dz=dz+s*0.6                        end

            local pos = GetCamCoord(freecam)
            SetCamCoord(freecam, pos.x + dx, pos.y + dy, pos.z + dz)

            local mx = GetDisabledControlNormal(0, 1)
            local my = GetDisabledControlNormal(0, 2)
            local nr = GetCamRot(freecam, 2)
            SetCamRot(freecam,
                clamp(nr.x - my * 5.0, -89.0, 89.0),
                0.0,
                nr.z - mx * 5.0,
                2)

            if IsDisabledControlJustPressed(0, 241) then
                fcSpeed = clamp(fcSpeed + 0.25, 0.1, 15.0)
                exports['x_ui']:SendAppMessage('barber', { type = 'freecamSpeedUpdate', speed = fcSpeed })
            end
            if IsDisabledControlJustPressed(0, 242) then
                fcSpeed = clamp(fcSpeed - 0.25, 0.1, 15.0)
                exports['x_ui']:SendAppMessage('barber', { type = 'freecamSpeedUpdate', speed = fcSpeed })
            end

            local now = GetGameTimer()
            if now - lastUpdate > 100 then
                lastUpdate = now
                local p  = GetCamCoord(freecam)
                local r2 = GetCamRot(freecam, 2)
                exports['x_ui']:SendAppMessage('barber', {
                    type = 'freecamCoords',
                    x    = ('%.1f'):format(p.x),
                    y    = ('%.1f'):format(p.y),
                    z    = ('%.1f'):format(p.z),
                    hdg  = ('%.0f'):format((r2.z % 360.0 + 360.0) % 360.0),
                })
            end

            Wait(0)
        end
    end)
end

-- ── Activate ──────────────────────────────────────────────────────────────────

function ActivateFreecam()
    if freecamActive then return end
    freecamActive = true

    if freecam then
        -- Freecam is parked — same cam object, just restart the movement loop.
        -- Position and rotation are untouched; the user sees exactly where they left it.
        exports['x_ui']:SetFocus(false, false)
        exports['x_ui']:SendAppMessage('barber', { type = 'freecamActivated', speed = fcSpeed })
        StartFreecamLoop()
        return
    end

    -- First open: create the cam at the current rendering cam's position.
    local startPos = { x = 0.0, y = 0.0, z = 5.0 }
    local startRot = { x = -10.0, y = 0.0, z = 0.0 }
    local rc = GetRenderingCam()
    if rc ~= -1 then
        local p = GetCamCoord(rc)
        local r = GetCamRot(rc, 2)
        startPos = { x = p.x, y = p.y, z = p.z }
        startRot = { x = r.x, y = r.y, z = r.z }
    else
        local ped = PlayerPedId()
        local pp  = GetEntityCoords(ped)
        local hdg = GetEntityHeading(ped)
        startPos = { x = pp.x - 3.0 * math.sin(math.rad(hdg)), y = pp.y + 3.0 * math.cos(math.rad(hdg)), z = pp.z + 1.5 }
        startRot = { x = -10.0, y = 0.0, z = hdg + 180.0 }
    end

    PauseBarberCamera()

    freecam = CreateCam('DEFAULT_SCRIPTED_CAMERA', false)
    SetCamCoord(freecam, startPos.x, startPos.y, startPos.z)
    SetCamRot(freecam, startRot.x, startRot.y, startRot.z, 2)
    SetCamFov(freecam, 60.0)
    SetCamActive(freecam, true)
    RenderScriptCams(true, false, 0, true, false)

    exports['x_ui']:SetFocus(false, false)
    exports['x_ui']:SendAppMessage('barber', { type = 'freecamActivated', speed = fcSpeed })
    StartFreecamLoop()
end

-- ── Deactivate (park) ─────────────────────────────────────────────────────────
-- Stops movement.  The cam object stays alive as the rendering cam.
-- HDG and position do not change at all.

function DeactivateFreecam()
    if not freecamActive and not freecam then return end
    freecamActive = false
    exports['x_ui']:SetFocus(true, true)
    exports['x_ui']:SendAppMessage('barber', { type = 'freecamDeactivated' })
end

-- freecam nesnesi var mı (aktif VEYA park edilmiş) — camera.lua bunu kategori
-- değişiminde kamerayı zorla preset'e atmamak için kontrol ediyor.
function IsFreecamEngaged()
    return freecam ~= nil
end

-- ── Terminate (real destroy) ──────────────────────────────────────────────────
-- Destroys the freecam and switches rendering back to the barber camera.
-- Returns the freecam's last world position so the caller can seed the
-- barber cam's lerp start point (avoiding a visible position jump).
-- Called from SetCameraFocus (category select) and closeUI (shop close).

function TerminateFreecam()
    freecamActive = false
    if not freecam then return nil end

    local lastPos = GetCamCoord(freecam)
    SetCamActive(freecam, false)
    DestroyCam(freecam, false)
    freecam = nil

    ResumeBarberCamera()
    return lastPos
end

-- ── Reset to in-front-of-ped ──────────────────────────────────────────────────

local function ResetFreecam()
    if not freecamActive or not freecam then return end
    local ped = PlayerPedId()
    local pp  = GetEntityCoords(ped)
    local hdg = GetEntityHeading(ped)
    local rad = math.rad(hdg)
    SetCamCoord(freecam, pp.x - 3.0 * math.sin(rad), pp.y + 3.0 * math.cos(rad), pp.z + 1.5)
    SetCamRot(freecam, -10.0, 0.0, hdg + 180.0, 2)
end

-- ── NUI Callbacks ─────────────────────────────────────────────────────────────
-- main.lua'nın da eklediği aynı paylaşılan tabloya kaydolur (bkz. main.lua'daki
-- 'or {}' notu — fxmanifest sırasına bağlı kalmamak için savunmacı başlatma).

NuiCallbacks = NuiCallbacks or {}

NuiCallbacks.freecamToggle = function(_, cb)
    if freecamActive then DeactivateFreecam(); cb({ active = false })
    else                  ActivateFreecam();   cb({ active = true  }) end
end

NuiCallbacks.freecamSetSpeed = function(data, cb)
    fcSpeed = clamp(tonumber(data.speed) or fcSpeed, 0.1, 15.0)
    cb({ speed = fcSpeed })
end

NuiCallbacks.freecamReset = function(_, cb)
    ResetFreecam()
    cb({ ok = true })
end
