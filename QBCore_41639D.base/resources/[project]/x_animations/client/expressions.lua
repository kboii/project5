-- x_animations - Yüz ifadesi uygulama

local currentExpression = nil

local function loadDict(dict)
    RequestAnimDict(dict)
    local ticks = 0
    while not HasAnimDictLoaded(dict) do
        Wait(100)
        ticks = ticks + 1
        if ticks > Config.DictLoadTimeout then return false end
    end
    return true
end

function ApplyExpression(exprName)
    if not exprName then
        ResetExpression()
        return
    end
    local def = Expressions[exprName]
    if not def then return end
    currentExpression = exprName
    CreateThread(function()
        if loadDict(def.dict) then
            SetFacialIdleAnimOverride(PlayerPedId(), def.anim, def.dict)
        end
    end)
end

function ResetExpression()
    currentExpression = nil
    ClearFacialIdleAnimOverride(PlayerPedId())
end

function GetCurrentExpression()
    return currentExpression
end

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    ResetExpression()
end)

exports('ApplyExpression', ApplyExpression)
