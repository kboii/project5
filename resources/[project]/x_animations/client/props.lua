-- x_animations - Prop attach / cleanup

local attachedProps = {}  -- { entity, ... }

local function waitForModel(model, timeout)
    RequestModel(model)
    local ticks = 0
    while not HasModelLoaded(model) do
        Wait(100)
        ticks = ticks + 1
        if ticks >= timeout then return false end
    end
    return true
end

-- Tek prop olustur ve pede birlestir
local function createAndAttach(ped, propDef)
    local model = GetHashKey(propDef.model)
    if not waitForModel(model, Config.PropLoadTimeout) then
        print('[x_animations] Prop model yuklenemedi: ' .. propDef.model)
        SetModelAsNoLongerNeeded(model)
        return nil
    end
    local obj = CreateObject(model, 0, 0, 0, true, true, false)
    SetEntityAsMissionEntity(obj, true, true)

    local off = propDef.offset   or { x=0, y=0, z=0 }
    local rot = propDef.rotation or { x=0, y=0, z=0 }
    local boneIdx = GetPedBoneIndex(ped, propDef.bone or AnimBones.rightHand)

    AttachEntityToEntity(obj, ped, boneIdx,
        off.x, off.y, off.z,
        rot.x, rot.y, rot.z,
        true, true, false, true, 1, true)

    SetModelAsNoLongerNeeded(model)
    return obj
end

-- Animasyon tanimindaki prop(lar)i birlestir
function AttachAnimationProps(animDef)
    ClearAnimationProps()

    -- Tek prop veya cok prop
    local defs = {}
    if animDef.props then
        defs = animDef.props
    elseif animDef.prop then
        defs = { animDef.prop }
    end

    local ped = PlayerPedId()
    for _, propDef in ipairs(defs) do
        local obj = createAndAttach(ped, propDef)
        if obj then attachedProps[#attachedProps + 1] = obj end
    end
end

-- Tum prop'lari sil
function ClearAnimationProps()
    for _, obj in ipairs(attachedProps) do
        if DoesEntityExist(obj) then
            DetachEntity(obj, true, true)
            DeleteObject(obj)
        end
    end
    attachedProps = {}
end

-- Resource stop → temizlik
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    ClearAnimationProps()
end)

-- Client export
exports('AttachAnimationProps', AttachAnimationProps)
exports('ClearAnimationProps',  ClearAnimationProps)
