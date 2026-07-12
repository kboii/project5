-- x_animations - Kontrol yönetimi

local controlsActive = false
local currentDef     = nil

-- GTA V kontrol ID'leri
local WEAPON_FIRE  = 24
local WEAPON_AIM   = 25
local ATTACK2      = 69
local ATTACK       = 263

local function disableThread(def)
    CreateThread(function()
        while controlsActive do
            local ped = PlayerPedId()

            -- Eller yukarı / kneel: silah kontrollerini engelle
            if def.syncType == 'handsup' or def.syncType == 'kneel' then
                DisableControlAction(0, WEAPON_FIRE, true)
                DisableControlAction(0, WEAPON_AIM,  true)
                DisableControlAction(0, ATTACK2,     true)
                DisableControlAction(0, ATTACK,      true)
            end

            -- cancellable = false: hareket engelle
            if def.cancellable == false then
                DisableControlAction(0, 30, true)  -- Move LR
                DisableControlAction(0, 31, true)  -- Move UD
                DisableControlAction(0, 36, true)  -- Duck
                DisableControlAction(0, 71, true)  -- Sprint
            end

            Wait(0)
        end
    end)
end

function SetupControls(def)
    controlsActive = true
    currentDef     = def
    disableThread(def)
end

function ClearControls()
    controlsActive = false
    currentDef     = nil
end

-- Cancel key: RegisterKeyMapping ile kayıt (connect sonrası aktif olur)
RegisterCommand('x_animations_cancel', function()
    if not IsAnimationPlaying() then return end
    TriggerServerEvent('x_animations:server:stop')
    StopLocalAnimation()
end, false)

RegisterKeyMapping('x_animations_cancel', 'Animasyonu iptal et', 'keyboard', Config.CancelKey)
