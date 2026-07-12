-- x_bank - ATM prop spawn/despawn + qb-target entegrasyonu
-- x_clothing/x_barber'daki dinamik-zone senkronizasyon deseninin aynısı
-- (tam liste sync + tekil add/remove olayları), ama burada haritada zaten var
-- olan bir konum yerine gerçek bir prop spawn ediliyor (admin haritanın HER
-- YERİNE koyabiliyor, orada hazır bir ATM modeli olmayabilir).

local spawnedAtms = {}  -- atmId -> entity handle

-- client/atmeditor.lua'nın canlı önizleme için mevcut spawn edilmiş prop'a
-- erişmesi gerekiyor — spawnedAtms local olduğu için bu erişimci fonksiyon eklendi.
function GetSpawnedAtmEntity(atmId)
    return spawnedAtms[tonumber(atmId)]
end

local function requestModel(model)
    local hash = type(model) == 'string' and GetHashKey(model) or model
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local waited = 0
    while not HasModelLoaded(hash) and waited < 5000 do
        Wait(50)
        waited = waited + 50
    end
    return HasModelLoaded(hash) and hash or nil
end

local function addAtmTarget(entity, atmId)
    if not Config.UseTarget then return end
    exports['qb-target']:AddTargetEntity(entity, {
        options = {
            {
                icon   = 'fas fa-university',
                label  = 'Bankacılık İşlemleri',
                action = function()
                    TriggerServerEvent('x_bank:server:requestOpenAtm', atmId)
                end,
            },
        },
        distance = Config.ATMTargetDistance,
    })
end

local function spawnAtm(def)
    if spawnedAtms[def.id] then return end

    local hash = requestModel(def.model or Config.ATMModel)
    if not hash then
        if Config.Debug then print(('[x_bank] ATM #%s model yüklenemedi: %s'):format(tostring(def.id), tostring(def.model))) end
        return
    end

    local entity = CreateObjectNoOffset(hash, def.coords.x, def.coords.y, def.coords.z, false, false, false)
    SetEntityHeading(entity, def.heading or 0.0)
    PlaceObjectOnGroundProperly(entity)
    FreezeEntityPosition(entity, true)
    SetEntityInvincible(entity, true)
    SetModelAsNoLongerNeeded(hash)

    spawnedAtms[def.id] = entity
    addAtmTarget(entity, def.id)
end

local function despawnAtm(atmId)
    local entity = spawnedAtms[atmId]
    if not entity then return end
    if Config.UseTarget then
        pcall(function() exports['qb-target']:RemoveTargetEntity(entity) end)
    end
    if DoesEntityExist(entity) then DeleteEntity(entity) end
    spawnedAtms[atmId] = nil
end

local function toVec(coords)
    return vector3(coords.x, coords.y, coords.z)
end

RegisterNetEvent('x_bank:client:syncAtms', function(atms)
    if type(atms) ~= 'table' then return end
    local incoming = {}
    for _, def in ipairs(atms) do
        incoming[def.id] = true
        if not spawnedAtms[def.id] then
            spawnAtm({ id = def.id, label = def.label, coords = toVec(def.coords), heading = def.heading, model = def.model })
        end
    end
    -- Artık listede olmayan (silinmiş/deaktive) ATM'leri despawn et.
    for atmId in pairs(spawnedAtms) do
        if not incoming[atmId] then despawnAtm(atmId) end
    end
end)

RegisterNetEvent('x_bank:client:addAtm', function(def)
    spawnAtm({ id = def.id, label = def.label, coords = toVec(def.coords), heading = def.heading, model = def.model })
end)

RegisterNetEvent('x_bank:client:removeAtm', function(atmId)
    despawnAtm(atmId)
end)

CreateThread(function()
    Wait(2000)
    TriggerServerEvent('x_bank:server:requestAtms')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for atmId in pairs(spawnedAtms) do despawnAtm(atmId) end
end)
