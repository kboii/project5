-- x_animations - Yürüyüş stili uygulama

local currentWalkStyle = nil

local function loadAndApply(clipset)
    RequestAnimSet(clipset)
    local ticks = 0
    while not HasAnimSetLoaded(clipset) do
        Wait(100)
        ticks = ticks + 1
        if ticks > Config.DictLoadTimeout then return end
    end
    SetPedMovementClipset(PlayerPedId(), clipset, 0.25)
end

function ApplyWalkStyle(styleName)
    if not styleName then
        ResetWalkStyle()
        return
    end
    local def = WalkStyles[styleName]
    if not def then return end
    currentWalkStyle = styleName
    CreateThread(function()
        loadAndApply(def.clipset)
    end)
end

function ResetWalkStyle()
    currentWalkStyle = nil
    ResetPedMovementClipset(PlayerPedId(), 0.25)
end

function GetCurrentWalkStyle()
    return currentWalkStyle
end

-- Resource stop
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    ResetWalkStyle()
end)

exports('ApplyWalkstyle', ApplyWalkStyle)
