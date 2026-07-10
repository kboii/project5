-- x_bank - Banka şubesi blip + qb-target zone entegrasyonu
-- ATM'lerden farkı: bir prop spawn edilmiyor (şubeler haritada zaten var olan
-- bina/lokasyonlara karşılık geliyor), sadece qb-target'ın AddCircleZone'una
-- bağlı bir etkileşim alanı + opsiyonel blip kuruluyor.

local activeBranches = {}  -- branchId -> { def, zoneName, blip }

local function zoneNameFor(branchId)
    return ('x_bank_branch_%s'):format(branchId)
end

local function createBlip(def)
    if not def.blipEnabled then return nil end
    local blip = AddBlipForCoord(def.coords.x, def.coords.y, def.coords.z)
    SetBlipSprite(blip, def.blipSprite or 108)
    SetBlipScale(blip, 0.8)
    SetBlipColour(blip, def.blipColor or 2)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(def.label)
    EndTextCommandSetBlipName(blip)
    return blip
end

local function spawnBranch(def)
    if activeBranches[def.id] then return end

    local zoneName = zoneNameFor(def.id)
    exports['qb-target']:AddCircleZone(zoneName, def.coords, def.radius or Config.Branches.DefaultRadius, {
        name    = zoneName,
        debugPoly = false,
        useZ    = true,
    }, {
        options = {
            {
                icon   = 'fas fa-university',
                label  = 'Bankacılık İşlemleri',
                action = function()
                    TriggerServerEvent('x_bank:server:requestOpenBranch', def.id)
                end,
            },
        },
        distance = Config.Branches.TargetDistance,
    })

    local blip = createBlip(def)
    activeBranches[def.id] = { def = def, zoneName = zoneName, blip = blip }
end

local function despawnBranch(branchId)
    local entry = activeBranches[branchId]
    if not entry then return end
    pcall(function() exports['qb-target']:RemoveZone(entry.zoneName) end)
    if entry.blip then RemoveBlip(entry.blip) end
    activeBranches[branchId] = nil
end

local function toVec(coords)
    return vector3(coords.x, coords.y, coords.z)
end

local function normalizeDef(def)
    return {
        id = def.id, label = def.label, coords = toVec(def.coords), heading = def.heading,
        radius = def.radius, blipEnabled = def.blipEnabled, blipSprite = def.blipSprite, blipColor = def.blipColor,
    }
end

RegisterNetEvent('x_bank:client:syncBranches', function(branches)
    if type(branches) ~= 'table' then return end
    local incoming = {}
    for _, def in ipairs(branches) do
        incoming[def.id] = true
        if not activeBranches[def.id] then
            spawnBranch(normalizeDef(def))
        end
    end
    for branchId in pairs(activeBranches) do
        if not incoming[branchId] then despawnBranch(branchId) end
    end
end)

RegisterNetEvent('x_bank:client:addBranch', function(def)
    spawnBranch(normalizeDef(def))
end)

RegisterNetEvent('x_bank:client:removeBranch', function(branchId)
    despawnBranch(branchId)
end)

CreateThread(function()
    Wait(2000)
    TriggerServerEvent('x_bank:server:requestBranches')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for branchId in pairs(activeBranches) do despawnBranch(branchId) end
end)
